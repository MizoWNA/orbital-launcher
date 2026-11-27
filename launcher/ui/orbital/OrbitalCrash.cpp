// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalCrash.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>

#include "Application.h"
#include "DesktopServices.h"
#include "FileSystem.h"
#include "HardwareInfo.h"
#include "InstanceList.h"
#include "OrbitalBridge.h"
#include "minecraft/MinecraftInstance.h"
#include "minecraft/mod/Mod.h"
#include "minecraft/mod/ModFolderModel.h"

namespace {
constexpr int kMatchLines = 4000;   // how much of the end of latest.log is searched
constexpr int kShowLines = 250;     // how much of it is shown
constexpr qint64 kMaxReport = 2 * 1024 * 1024;

QString readTail(const QString& path, int maxLines, qint64 maxBytes = 4 * 1024 * 1024)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly))
        return {};
    if (f.size() > maxBytes)
        f.seek(f.size() - maxBytes);
    auto lines = QString::fromUtf8(f.readAll()).split('\n');
    if (lines.size() > maxLines)
        lines = lines.mid(lines.size() - maxLines);
    for (auto& l : lines)
        if (l.endsWith('\r'))
            l.chop(1);
    return lines.join('\n');
}

QString newestFile(const QStringList& dirs, const QStringList& filters)
{
    QFileInfo best;
    for (const auto& d : dirs)
        for (const auto& fi : QDir(d).entryInfoList(filters, QDir::Files | QDir::Readable, QDir::Time))
            if (!best.exists() || fi.lastModified() > best.lastModified())
                best = fi;
    return best.exists() ? best.absoluteFilePath() : QString();
}

QString lineAround(const QString& text, qsizetype pos, qsizetype len)
{
    const auto s = text.lastIndexOf('\n', pos) + 1;
    auto e = text.indexOf('\n', pos + len);
    if (e < 0)
        e = text.size();
    return text.mid(s, qMin<qsizetype>(e - s, 300)).trimmed();
}

Mod* findMod(MinecraftInstance* mi, const QString& key)
{
    if (!mi || !mi->loaderModList() || key.trimmed().isEmpty())
        return nullptr;
    const QString k = key.trimmed().toLower();
    Mod* partial = nullptr;
    for (auto* r : mi->loaderModList()->allResources()) {
        auto* m = dynamic_cast<Mod*>(r);
        if (!m || !m->enabled())
            continue;
        if (m->mod_id().toLower() == k || m->name().toLower() == k || m->fileinfo().completeBaseName().toLower() == k)
            return m;
        if (!partial && (m->name().toLower().contains(k) || m->fileinfo().completeBaseName().toLower().contains(k)))
            partial = m;
    }
    return partial;
}
}  // namespace

OrbitalCrash::OrbitalCrash(OrbitalBridge* bridge, QObject* parent) : QObject(parent), m_bridge(bridge)
{
    loadRules();
    connect(bridge, &OrbitalBridge::crashed, this, [this](const QString& id, int code) {
        analyze(id, code);
        emit crashed(id);
    });
}

void OrbitalCrash::loadRules()
{
    QFile f(":/orbital/crash-rules.json");
    if (!f.open(QIODevice::ReadOnly))
        return;
    // a user-editable override next to the launcher data wins, so the table can be updated without a rebuild
    QFile custom(QDir(APPLICATION->dataRoot()).filePath("orbital-crash-rules.json"));
    auto doc = QJsonDocument::fromJson(custom.open(QIODevice::ReadOnly) ? custom.readAll() : f.readAll());
    if (!doc.isObject())
        doc = QJsonDocument::fromJson(f.readAll());
    for (const auto& v : doc.object().value("rules").toArray()) {
        const auto o = v.toObject();
        Rule r{ o.value("id").toString(), o.value("title").toString(), o.value("summary").toString(), {}, {} };
        for (const auto& p : o.value("patterns").toArray())
            r.patterns << p.toString();
        for (const auto& p : o.value("fixes").toArray())
            r.fixes << p.toString();
        if (!r.id.isEmpty())
            m_rules << r;
    }
}

MinecraftInstance* OrbitalCrash::mcInst(const QString& id) const
{
    return dynamic_cast<MinecraftInstance*>(APPLICATION->instances()->getInstanceById(id));
}

QVariantMap OrbitalCrash::last(const QString& id) const
{
    return m_last.value(id);
}

void OrbitalCrash::dismiss(const QString& id)
{
    if (m_last.remove(id) > 0)
        emit changed(id);
}

QVariantMap OrbitalCrash::analyze(const QString& id, int exitCode)
{
    auto mi = mcInst(id);
    if (!mi)
        return {};
    auto d = diagnose(mi, exitCode);
    m_last[id] = d;
    emit changed(id);
    return d;
}

QVariantMap OrbitalCrash::diagnose(MinecraftInstance* mi, int exitCode) const
{
    const QString root = mi->gameRoot();
    const QString reportPath = newestFile({ QDir(root).filePath("crash-reports") }, { "crash-*.txt" });
    const QString hsErr = newestFile({ root }, { "hs_err_pid*.log" });
    const QString logPath = QDir(root).filePath("logs/latest.log");
    auto* self = const_cast<OrbitalCrash*>(this);
    self->m_reportPath[mi->id()] = reportPath.isEmpty() ? hsErr : (hsErr.isEmpty() || QFileInfo(reportPath).lastModified() >= QFileInfo(hsErr).lastModified() ? reportPath : hsErr);
    self->m_logPath[mi->id()] = logPath;

    const QString report = readTail(self->m_reportPath[mi->id()], 6000, kMaxReport);
    const QString logTail = readTail(logPath, kMatchLines);
    const QString haystack = report + "\n" + logTail;

    QVariantMap out;
    out["id"] = mi->id();
    out["name"] = mi->name();
    out["exitCode"] = exitCode;
    out["when"] = QDateTime::currentMSecsSinceEpoch();
    out["reportPath"] = self->m_reportPath[mi->id()];
    out["reportName"] = QFileInfo(self->m_reportPath[mi->id()]).fileName();
    out["reportWhen"] = QFileInfo(self->m_reportPath[mi->id()]).lastModified().toMSecsSinceEpoch();
    out["hasLog"] = QFileInfo::exists(logPath);
    const auto tailLines = logTail.split('\n');
    out["tail"] = QStringList(tailLines.size() > kShowLines ? tailLines.mid(tailLines.size() - kShowLines) : tailLines);

    // the report's own one-line description ("Description: Exception in thread ...")
    static const QRegularExpression desc("^Description:\\s*(.+)$", QRegularExpression::MultilineOption);
    out["description"] = desc.match(report).hasMatch() ? desc.match(report).captured(1).trimmed() : QString();

    QVariantList causes;
    QSet<QString> modsSeen;
    for (const auto& rule : m_rules) {
        QStringList evidence;
        QString modKey;
        for (const auto& pat : rule.patterns) {
            QRegularExpression re(pat, QRegularExpression::MultilineOption);
            if (!re.isValid())
                continue;
            auto it = re.globalMatch(haystack);
            while (it.hasNext() && evidence.size() < 6) {
                auto m = it.next();
                const auto line = lineAround(haystack, m.capturedStart(), m.capturedLength());
                if (!evidence.contains(line))
                    evidence << line;
                if (modKey.isEmpty() && re.namedCaptureGroups().contains("mod"))
                    modKey = m.captured("mod");
            }
        }
        if (evidence.isEmpty())
            continue;
        QVariantMap c;
        c["id"] = rule.id;
        c["title"] = rule.title;
        c["summary"] = rule.summary;
        c["evidence"] = evidence;
        QVariantList fixes;
        Mod* culprit = rule.fixes.contains("disable_mod") ? findMod(mi, modKey) : nullptr;
        if (culprit && modsSeen.contains(culprit->fileinfo().fileName()))
            culprit = nullptr;
        for (const auto& fx : rule.fixes) {
            if (fx == "disable_mod") {
                if (culprit) {
                    modsSeen << culprit->fileinfo().fileName();
                    fixes << QVariantMap{ { "id", fx }, { "label", tr("Disable %1").arg(culprit->name()) }, { "arg", culprit->fileinfo().fileName() } };
                    c["mod"] = culprit->name();
                }
            } else if (fx == "memory") {
                fixes << QVariantMap{ { "id", fx }, { "label", tr("Give it more memory") }, { "arg", QString() } };
            } else if (fx == "java") {
                fixes << QVariantMap{ { "id", fx }, { "label", tr("Use the Java this version needs") }, { "arg", QString() } };
            } else if (fx == "redownload") {
                fixes << QVariantMap{ { "id", fx }, { "label", tr("Re-download game files") }, { "arg", QString() } };
            } else if (fx == "open_mods") {
                fixes << QVariantMap{ { "id", fx }, { "label", tr("Open Mods"), }, { "arg", QString() }, { "nav", true } };
            } else if (fx == "open_version") {
                fixes << QVariantMap{ { "id", fx }, { "label", tr("Open Version") }, { "arg", QString() }, { "nav", true } };
            }
        }
        c["fixes"] = fixes;
        causes << c;
        if (causes.size() >= 3)
            break;
    }
    out["causes"] = causes;
    out["abnormalOnly"] = causes.isEmpty();
    if (causes.isEmpty()) {
        out["fallbackTitle"] = exitCode > 0 ? tr("The game stopped with exit code %1").arg(exitCode) : tr("The game stopped unexpectedly");
        out["fallbackSummary"] = tr("No known cause matched. The log below ends where it stopped; the last errors are highlighted.");
    }
    return out;
}

QString OrbitalCrash::fullText(const QString& id) const
{
    const auto d = m_last.value(id);
    if (d.isEmpty())
        return {};
    QStringList out;
    out << QString("Instance: %1").arg(d.value("name").toString()) << QString("Exit code: %1").arg(d.value("exitCode").toInt());
    for (const auto& c : d.value("causes").toList()) {
        const auto m = c.toMap();
        out << QString("Diagnosis: %1").arg(m.value("title").toString());
        for (const auto& e : m.value("evidence").toStringList())
            out << "  " + e;
    }
    const auto rp = m_reportPath.value(id);
    if (!rp.isEmpty())
        out << QString() << "---- " + QFileInfo(rp).fileName() + " ----" << readTail(rp, 6000, kMaxReport);
    out << QString() << "---- latest.log (end) ----" << d.value("tail").toStringList();
    return out.join('\n');
}

void OrbitalCrash::openReport(const QString& id)
{
    const auto p = m_reportPath.value(id);
    if (!p.isEmpty())
        DesktopServices::openPath(p, false);
}

void OrbitalCrash::openLog(const QString& id)
{
    const auto p = m_logPath.value(id);
    if (!p.isEmpty() && QFileInfo::exists(p))
        DesktopServices::openPath(p, false);
}

void OrbitalCrash::openInstanceFolder(const QString& id)
{
    if (auto mi = mcInst(id))
        DesktopServices::openPath(mi->instanceRoot(), true);
}

QVariantMap OrbitalCrash::applyFix(const QString& id, const QString& fix, const QString& arg)
{
    auto mi = mcInst(id);
    if (!mi)
        return { { "ok", false }, { "message", tr("That instance no longer exists.") } };
    auto* s = mi->settings();
    auto done = [this](const QString& label, std::function<bool()> undo, const QString& msg) -> QVariantMap {
        const QString token = QString::number(m_nextToken++);
        m_undo.insert(token, Undo{ label, std::move(undo) });
        return { { "ok", true }, { "message", msg }, { "token", token } };
    };

    if (fix == "memory") {
        const bool oldOver = s->get("OverrideMemory").toBool();
        const int oldMax = s->get("MaxMemAlloc").toInt(), oldMin = s->get("MinMemAlloc").toInt();
        const int ram = static_cast<int>(HardwareInfo::totalRamMiB());
        int want = qMax(4096, (oldMax * 3 / 2 + 255) / 256 * 256);
        const int cap = qMax(2048, ram * 7 / 10 / 256 * 256);
        want = qMin(want, cap);
        if (want <= oldMax)
            return { { "ok", false }, { "message", tr("It already has about as much memory as this computer can spare (%1 MiB).").arg(oldMax) } };
        s->set("OverrideMemory", true);
        s->set("MaxMemAlloc", want);
        if (oldMin > want)
            s->set("MinMemAlloc", want);
        return done(tr("memory change"), [=, this]() {
            auto inst = mcInst(id);
            if (!inst)
                return false;
            inst->settings()->set("OverrideMemory", oldOver);
            inst->settings()->set("MaxMemAlloc", oldMax);
            inst->settings()->set("MinMemAlloc", oldMin);
            return true;
        }, tr("Memory raised from %1 to %2 MiB.").arg(oldMax).arg(want));
    }
    if (fix == "java") {
        const bool oldOver = s->get("OverrideJavaLocation").toBool();
        const QString oldPath = s->get("JavaPath").toString();
        const bool oldAuto = s->contains("AutomaticJava") ? s->get("AutomaticJava").toBool() : false;
        s->set("OverrideJavaLocation", false);
        s->set("JavaPath", "");
        if (s->contains("AutomaticJava"))
            s->set("AutomaticJava", true);
        m_bridge->ensureJava(id);
        return done(tr("Java change"), [=, this]() {
            auto inst = mcInst(id);
            if (!inst)
                return false;
            inst->settings()->set("OverrideJavaLocation", oldOver);
            inst->settings()->set("JavaPath", oldPath);
            if (inst->settings()->contains("AutomaticJava"))
                inst->settings()->set("AutomaticJava", oldAuto);
            return true;
        }, tr("This instance now picks the right Java by itself (downloading it if needed)."));
    }
    if (fix == "disable_mod") {
        auto* model = mi->loaderModList();
        Mod* target = nullptr;
        if (model)
            for (auto* r : model->allResources())
                if (r->fileinfo().fileName() == arg)
                    target = dynamic_cast<Mod*>(r);
        if (!target || !target->enabled())
            return { { "ok", false }, { "message", tr("Couldn't find that mod (it may already be disabled).") } };
        const QString name = target->name();
        model->setResourceEnabled({ model->index(model->allResources().indexOf(target), 0) }, EnableAction::DISABLE);
        return done(tr("disabling %1").arg(name), [=, this]() {
            auto inst = mcInst(id);
            auto* mdl = inst ? inst->loaderModList() : nullptr;
            if (!mdl)
                return false;
            for (auto* r : mdl->allResources()) {
                // disabled files get a ".disabled" suffix, so match on the base name
                if (r->fileinfo().fileName() == arg + ".disabled" || r->fileinfo().fileName() == arg) {
                    mdl->setResourceEnabled({ mdl->index(mdl->allResources().indexOf(r), 0) }, EnableAction::ENABLE);
                    return true;
                }
            }
            return false;
        }, tr("%1 is disabled. Play again to see if the crash is gone.").arg(name));
    }
    if (fix == "redownload") {
        // remove the damaged library/asset files named in the log so the launcher fetches them again on the next start
        QStringList removed;
        const auto d = m_last.value(id);
        static const QRegularExpression pathRe("(?:JAR manifest missing|Error opening zip file)\\s*:\\s*(.+)$");
        const QString dataRoot = QDir::cleanPath(APPLICATION->dataRoot());
        QList<QPair<QString, QString>> moved;
        for (const auto& c : d.value("causes").toList())
            for (const auto& e : c.toMap().value("evidence").toStringList()) {
                auto m = pathRe.match(e);
                if (!m.hasMatch())
                    continue;
                const QString p = QDir::cleanPath(m.captured(1).trimmed());
                if (!p.startsWith(dataRoot + "/") || !QFileInfo(p).isFile())
                    continue;
                const QString bak = p + ".orbital-bad";
                if (QFile::rename(p, bak)) {
                    moved << qMakePair(p, bak);
                    removed << QFileInfo(p).fileName();
                }
            }
        return done(tr("re-download"), [moved]() {
            bool ok = true;
            for (const auto& [orig, bak] : moved) {
                if (QFileInfo::exists(bak)) {
                    QFile::remove(orig);
                    ok &= QFile::rename(bak, orig);
                }
            }
            return ok;
        }, removed.isEmpty() ? tr("No damaged file was named in the log. The game verifies its files on every launch and fetches anything wrong.")
                             : tr("Removed %1 damaged file(s); they'll be downloaded again on the next launch.").arg(removed.size()));
    }
    return { { "ok", false }, { "message", tr("Unknown fix.") } };
}

QVariantMap OrbitalCrash::undoFix(const QString& token)
{
    auto it = m_undo.find(token);
    if (it == m_undo.end())
        return { { "ok", false }, { "message", tr("Nothing to undo.") } };
    auto u = it.value();
    m_undo.erase(it);
    const bool ok = u.run();
    return { { "ok", ok }, { "message", ok ? tr("Undone: %1.").arg(u.label) : tr("Couldn't undo %1.").arg(u.label) } };
}
