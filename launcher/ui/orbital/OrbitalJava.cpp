// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalJava.h"

#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTimer>
#include <algorithm>

#include "Application.h"
#include "BaseInstance.h"
#include "BuildConfig.h"
#include "FileSystem.h"
#include "InstanceList.h"
#include "OrbitalTasks.h"
#include "SysInfo.h"
#include "java/JavaMetadata.h"
#include "java/JavaUtils.h"
#include "java/download/ArchiveDownloadTask.h"
#include "java/download/ManifestDownloadTask.h"
#include "java/download/SymlinkTask.h"
#include "meta/Index.h"
#include "meta/Version.h"
#include "meta/VersionList.h"
#include "minecraft/VersionFile.h"
#include "net/Mode.h"
#include "tasks/SequentialTask.h"

namespace {

QString mcVersionOf(BaseInstance* inst)
{
    QFile pack(FS::PathCombine(inst->instanceRoot(), "mmc-pack.json"));
    if (!pack.open(QIODevice::ReadOnly))
        return {};
    const auto comps = QJsonDocument::fromJson(pack.readAll()).object().value("components").toArray();
    for (const auto& c : comps) {
        const auto o = c.toObject();
        if (o.value("uid").toString() != "net.minecraft")
            continue;
        auto v = o.value("version").toString();
        return v.isEmpty() ? o.value("cachedVersion").toString() : v;
    }
    return {};
}

// Puts the Java runtime a Minecraft version needs into the shared library. Mirrors the download half
// of the AutoInstallJava launch step, but runs ahead of time and isn't tied to a launch.
class JavaProvisionTask : public Task {
   public:
    explicit JavaProvisionTask(QString mcVersion) : m_mc(std::move(mcVersion)), m_arch(SysInfo::getSupportedJavaArchitecture()) {}

    bool canAbort() const override { return true; }
    bool abort() override
    {
        if (m_cur && m_cur->canAbort())
            m_cur->abort();
        emitAborted();
        return true;
    }

   protected:
    void executeTask() override
    {
        setStatus(QObject::tr("Checking which Java Minecraft %1 needs").arg(m_mc));
        const auto req = OrbitalJava::requirementFor(m_mc);
        if (req.known()) {
            useRequirement(req);
            return;
        }
        m_cur = APPLICATION->metadataIndex()->loadVersion("net.minecraft", m_mc, Net::Mode::Online);
        connect(m_cur.get(), &Task::finished, this, [this] {
            OrbitalJava::Requirement r;
            auto v = APPLICATION->metadataIndex()->get("net.minecraft", m_mc);
            if (v && v->data()) {
                r.name = v->data()->compatibleJavaName;
                r.majors = v->data()->compatibleJavaMajors;
            }
            if (!r.known()) {
                emitFailed(QObject::tr("Minecraft %1 doesn't say which Java it needs").arg(m_mc));
                return;
            }
            useRequirement(r);
        });
        m_cur->start();
    }

   private:
    void useRequirement(const OrbitalJava::Requirement& r)
    {
        m_name = r.name;
        m_majors = r.majors;
        if (OrbitalJava::isInstalled(m_name)) {
            emitSucceeded();  // already in the library
            return;
        }
        setStatus(QObject::tr("Finding Java %1").arg(m_majors.first()));
        auto list = APPLICATION->metadataIndex()->get("net.minecraft.java");
        if (list->isLoaded()) {
            tryNext();
            return;
        }
        m_cur = list->getLoadTask();
        connect(m_cur.get(), &Task::succeeded, this, [this] { tryNext(); });
        connect(m_cur.get(), &Task::failed, this, [this](QString why) { emitFailed(why); });
        if (!m_cur->isRunning())
            m_cur->start();
    }

    void tryNext()
    {
        if (!isRunning())
            return;
        if (m_idx >= m_majors.size()) {
            emitFailed(QObject::tr("No %1 build for this system (%2)").arg(m_name, m_arch));
            return;
        }
        const int major = m_majors.at(m_idx++);
        auto ver = APPLICATION->metadataIndex()->get("net.minecraft.java")->getVersion(QString("java%1").arg(major));
        if (!ver) {
            tryNext();
            return;
        }
        if (ver->isLoaded()) {
            download(ver);
            return;
        }
        m_cur = APPLICATION->metadataIndex()->loadVersion("net.minecraft.java", ver->version(), Net::Mode::Online);
        connect(m_cur.get(), &Task::succeeded, this, [this, ver] { download(ver); });
        connect(m_cur.get(), &Task::failed, this, [this] { tryNext(); });
        m_cur->start();
    }

    void download(const Meta::Version::Ptr& ver)
    {
        if (!isRunning())
            return;
        if (!ver->data()) {
            tryNext();
            return;
        }
        for (const auto& java : ver->data()->runtimes) {
            if (java->runtimeOS != m_arch || java->name() != m_name)
                continue;
            const auto finalPath = QDir(APPLICATION->javaPath()).absoluteFilePath(java->m_name);
            // start from a clean folder and mark it until the download completes
            FS::deletePath(finalPath);
            QDir().mkpath(finalPath);
            {
                QFile marker(OrbitalJava::incompleteMarker(m_name));
                if (marker.open(QIODevice::WriteOnly))
                    marker.write("downloading\n");
            }
            switch (java->downloadType) {
                case Java::DownloadType::Manifest:
                    m_cur = makeShared<Java::ManifestDownloadTask>(java->url, finalPath, java->checksumType, java->checksumHash);
                    break;
                case Java::DownloadType::Archive:
                    m_cur = makeShared<Java::ArchiveDownloadTask>(java->url, finalPath, java->checksumType, java->checksumHash);
                    break;
                case Java::DownloadType::Unknown:
                    tryNext();
                    return;
            }
#if defined(Q_OS_MACOS)
            auto seq = makeShared<SequentialTask>(QObject::tr("Install Java"));
            seq->addTask(m_cur);
            seq->addTask(makeShared<Java::SymlinkTask>(finalPath));
            m_cur = seq;
#endif
            setStatus(QObject::tr("Installing Java %1").arg(java->version.toString()));
            connect(m_cur.get(), &Task::progress, this, [this](qint64 cur, qint64 total) { setProgress(cur, total); });
            connect(m_cur.get(), &Task::succeeded, this, [this, finalPath] {
                QFile::remove(OrbitalJava::incompleteMarker(m_name));
                if (OrbitalJava::isInstalled(m_name)) {
                    emitSucceeded();
                } else {
                    FS::deletePath(finalPath);
                    tryNext();
                }
            });
            connect(m_cur.get(), &Task::failed, this, [this, finalPath] {
                FS::deletePath(finalPath);
                tryNext();
            });
            connect(m_cur.get(), &Task::aborted, this, [finalPath] { FS::deletePath(finalPath); });
            m_cur->start();
            return;
        }
        tryNext();
    }

    QString m_mc;
    QString m_arch;
    QString m_name;
    QList<int> m_majors;
    int m_idx = 0;
    Task::Ptr m_cur;
};

}  // namespace

OrbitalJava::OrbitalJava(OrbitalTasks* tasks, QObject* parent) : QObject(parent), m_tasks(tasks)
{
    auto list = APPLICATION->instances();
    for (int i = 0; i < list->count(); i++)
        m_knownIds.insert(list->at(i)->id());
    cleanPartialRuntimes();
    connect(list, &InstanceList::instancesChanged, this, &OrbitalJava::onInstancesChanged);
    connect(list, &QAbstractItemModel::rowsInserted, this, &OrbitalJava::onInstancesChanged);
    // give startup some room before touching the network
    QTimer::singleShot(8000, this, &OrbitalJava::warmRecent);
}

bool OrbitalJava::enabled()
{
    auto s = APPLICATION->settings();
    return BuildConfig.JAVA_DOWNLOADER_ENABLED && s->get("AutomaticJavaSwitch").toBool() && s->get("AutomaticJavaDownload").toBool() &&
           !SysInfo::getSupportedJavaArchitecture().isEmpty();
}

bool OrbitalJava::usesManualJava(BaseInstance* inst)
{
    auto s = inst->settings();
    if (!s->contains("AutomaticJava"))
        return true;  // not a Minecraft instance
    return s->get("OverrideJavaLocation").toBool() && !s->get("AutomaticJava").toBool() &&
           !FS::ResolveExecutable(s->get("JavaPath").toString()).isEmpty();
}

QString OrbitalJava::runtimeBinary(const QString& runtimeName)
{
    return QDir(APPLICATION->javaPath()).absoluteFilePath(FS::PathCombine(runtimeName, "bin", JavaUtils::javaExecutable));
}

QString OrbitalJava::incompleteMarker(const QString& runtimeName)
{
    return QDir(APPLICATION->javaPath()).absoluteFilePath(FS::PathCombine(runtimeName, ".orbital-incomplete"));
}

bool OrbitalJava::isInstalled(const QString& runtimeName)
{
    return QFileInfo::exists(runtimeBinary(runtimeName)) && !QFileInfo::exists(incompleteMarker(runtimeName));
}

void OrbitalJava::cleanPartialRuntimes()
{
    // leftovers from a download that never finished: remove them so they're fetched again cleanly
    QDir dir(APPLICATION->javaPath());
    for (const auto& name : dir.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        if (QFileInfo::exists(incompleteMarker(name))) {
            qWarning() << "Orbital: removing partially downloaded Java runtime" << name;
            FS::deletePath(dir.absoluteFilePath(name));
        }
    }
}

OrbitalJava::Requirement OrbitalJava::requirementFor(const QString& mcVersion)
{
    Requirement r;
    if (mcVersion.isEmpty())
        return r;
    QFile f(FS::PathCombine(APPLICATION->dataRoot(), "meta", "net.minecraft", mcVersion + ".json"));
    if (!f.open(QIODevice::ReadOnly))
        return r;
    const auto o = QJsonDocument::fromJson(f.readAll()).object();
    r.name = o.value("compatibleJavaName").toString();
    for (const auto& m : o.value("compatibleJavaMajors").toArray())
        r.majors.append(m.toInt());
    return r;
}

QVariantMap OrbitalJava::statusFor(BaseInstance* inst, const QString& mcVersion) const
{
    const auto req = requirementFor(mcVersion);
    QVariantMap m;
    m["major"] = req.majors.value(0);
    m["runtime"] = req.name;
    QString state;
    if (!enabled())
        state = "off";
    else if (usesManualJava(inst))
        state = "manual";
    else if (m_installing.contains("mc:" + mcVersion) || (req.known() && m_installing.contains(req.name)))
        state = "installing";
    else if (!req.known())
        state = "unknown";
    else
        state = isInstalled(req.name) ? "ready" : "missing";
    m["state"] = state;
    return m;
}

void OrbitalJava::ensure(const QString& instanceId)
{
    if (auto inst = APPLICATION->instances()->getInstanceById(instanceId))
        ensureFor(inst, mcVersionOf(inst));
}

void OrbitalJava::ensureFor(BaseInstance* inst, const QString& mcVersion)
{
    if (!inst || mcVersion.isEmpty() || !enabled() || usesManualJava(inst))
        return;
    const auto req = requirementFor(mcVersion);
    if (req.known() && isInstalled(req.name))
        return;
    const auto key = req.known() ? req.name : "mc:" + mcVersion;
    const auto id = inst->id();
    if (m_installing.contains(key)) {
        m_installing[key].insert(id);
        return;
    }
    m_installing.insert(key, { id });
    emit changed(id);

    const auto title = req.known() ? tr("Java %1 for %2").arg(req.majors.first()).arg(inst->name()) : tr("Java for %1").arg(inst->name());
    m_queue.append({ key, mcVersion, title });
    runNext();
}

bool OrbitalJava::isInstalling(const QString& instanceId) const
{
    for (const auto& ids : m_installing)
        if (ids.contains(instanceId))
            return true;
    return false;
}

void OrbitalJava::whenReady(const QString& instanceId, std::function<void()> fn)
{
    m_waiters[instanceId].append(std::move(fn));
}

void OrbitalJava::runNext()
{
    if (m_busy || m_queue.isEmpty())
        return;
    const auto job = m_queue.takeFirst();
    m_busy = true;
    // one at a time, so two instances needing the same runtime never write the same folder at once
    m_tasks->run(makeShared<JavaProvisionTask>(job.mcVersion), job.title, [this, key = job.key](bool ok, const QString& error) {
        if (!ok)
            qWarning() << "Orbital: Java provisioning failed:" << error << "(the launch step will retry)";
        m_busy = false;
        const auto ids = m_installing.take(key);
        for (const auto& id : ids) {
            emit changed(id);
            for (const auto& fn : m_waiters.take(id))
                fn();
        }
        runNext();
    });
}

void OrbitalJava::onInstancesChanged()
{
    auto list = APPLICATION->instances();
    QSet<QString> now;
    for (int i = 0; i < list->count(); i++)
        now.insert(list->at(i)->id());
    const auto added = now - m_knownIds;
    m_knownIds = now;
    // a freshly installed or imported instance: fetch its Java while the user looks around
    for (const auto& id : added)
        QTimer::singleShot(1500, this, [this, id] { ensure(id); });
}

void OrbitalJava::warmRecent()
{
    auto list = APPLICATION->instances();
    QList<BaseInstance*> insts;
    for (int i = 0; i < list->count(); i++)
        insts.append(list->at(i));
    std::sort(insts.begin(), insts.end(), [](BaseInstance* a, BaseInstance* b) { return a->lastLaunch() > b->lastLaunch(); });
    const auto cutoff = QDateTime::currentMSecsSinceEpoch() - qint64(30) * 24 * 3600 * 1000;
    int n = 0;
    for (auto inst : insts) {
        if (n >= 5 || inst->lastLaunch() < cutoff)
            break;
        ensureFor(inst, mcVersionOf(inst));
        n++;
    }
}
