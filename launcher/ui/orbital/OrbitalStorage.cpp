// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalStorage.h"

#include <QDir>
#include <QLocale>
#include <QPointer>
#include <QSet>
#include <QStorageInfo>
#include <QtConcurrent>
#include <memory>

#include "Application.h"
#include "FileSystem.h"
#include "InstanceList.h"
#include "OrbitalTasks.h"
#include "minecraft/MinecraftInstance.h"
#include "tasks/Task.h"

namespace SMS = SharedModStore;

namespace {
QString storeDir()
{
    return FS::PathCombine(APPLICATION->dataRoot(), "shared-mods");
}
QString sz(qint64 b)
{
    return QLocale().formattedDataSize(b, 1, QLocale::DataSizeTraditionalFormat);
}

// A Task whose work happens on a pool thread; the task itself only relays progress and the result.
class BgTask : public Task {
    Q_OBJECT
   public:
    using Report = std::function<void(qint64, qint64, const QString&)>;
    using Work = std::function<QVariantMap(const std::atomic_bool&, const Report&)>;
    explicit BgTask(Work work) : m_work(std::move(work)) { setAbortable(true); }
    bool abort() override
    {
        m_cancel->store(true);  // the worker stops after the file it is on; it never leaves a half-linked file
        emitAborted();
        return true;
    }
    QVariantMap result;

   protected:
    void executeTask() override
    {
        QPointer<BgTask> self(this);
        auto cancel = m_cancel;
        auto work = m_work;
        (void)QtConcurrent::run([self, cancel, work] {
            Report rep = [self](qint64 cur, qint64 total, const QString& what) {
                QMetaObject::invokeMethod(
                    qApp,
                    [self, cur, total, what] {
                        if (!self)
                            return;
                        self->setProgress(cur, total);
                        self->setStatus(what);
                    },
                    Qt::QueuedConnection);
            };
            auto res = work(*cancel, rep);
            QMetaObject::invokeMethod(
                qApp,
                [self, res] {
                    if (!self || !self->isRunning())
                        return;
                    self->result = res;
                    if (res.contains("error"))
                        self->emitFailed(res.value("error").toString());
                    else
                        self->emitSucceeded();
                },
                Qt::QueuedConnection);
        });
    }

   private:
    std::shared_ptr<std::atomic_bool> m_cancel = std::make_shared<std::atomic_bool>(false);
    Work m_work;
};
}  // namespace

OrbitalStorage::OrbitalStorage(OrbitalTasks* tasks, QObject* parent) : QObject(parent), m_tasks(tasks) {}

QVector<SMS::Root> OrbitalStorage::roots() const
{
    // gathered on the GUI thread: instance objects aren't thread-safe
    QVector<SMS::Root> out;
    auto list = APPLICATION->instances();
    for (int i = 0; i < list->count(); i++) {
        auto mc = dynamic_cast<MinecraftInstance*>(list->at(i));
        if (!mc)
            continue;
        for (const auto& d : { mc->modsRoot(), mc->resourcePacksDir(), mc->shaderPacksDir() })
            if (QDir(d).exists())
                out.append({ mc->name(), d });
    }
    return out;
}

QVariantMap OrbitalStorage::gatherInfo(const QVector<SMS::Root>& rs) const
{
    const auto store = storeDir();
    QDir().mkpath(store);
    auto st = SMS::stats(store);
    const auto sv = SMS::savings(store);
    QVariantMap m{ { "path", store },
                   { "avoidedFiles", sv.files },
                   { "avoidedBytes", sv.bytes },
                   { "avoidedText", sz(sv.bytes) },
                   { "entries", st.entries },
                   { "storeBytes", st.storeBytes },
                   { "storeText", sz(st.storeBytes) },
                   { "savedBytes", st.savedBytes },
                   { "savedText", sz(st.savedBytes) },
                   { "unusedEntries", st.unusedEntries },
                   { "unusedBytes", st.unusedBytes },
                   { "unusedText", sz(st.unusedBytes) } };
    // one probe per volume the instances live on
    QSet<QString> seen;
    QVariantList vols;
    for (const auto& r : rs) {
        QStorageInfo si(r.dir);
        const auto key = si.rootPath() + si.device();
        if (seen.contains(key))
            continue;
        seen.insert(key);
        const auto method = SMS::probe(store, r.dir);
        QString text;
        if (method == SMS::Method::Hardlink)
            text = "Hardlinks: identical mods share one file on disk";
        else if (method == SMS::Method::Reflink)
            text = "Reflinks: identical mods share disk blocks";
        else
            text = "Normal copies: instances are on a different drive than the launcher data, so nothing can be shared here";
        vols.append(QVariantMap{ { "volume", si.displayName().isEmpty() ? si.rootPath() : si.rootPath() },
                                 { "method", SMS::methodName(method) },
                                 { "text", text },
                                 { "linked", method != SMS::Method::Copy } });
    }
    m["volumes"] = vols;
    m["loaded"] = true;
    return m;
}

void OrbitalStorage::start(const QString& title, Work work, std::function<void(const QVariantMap&)> done)
{
    if (m_busy)
        return;
    m_busy = true;
    emit busyChanged();
    auto bg = new BgTask(std::move(work));
    m_tasks->run(bg, title, [this, bg, done = std::move(done)](bool ok, const QString& err) {
        m_busy = false;
        emit busyChanged();
        if (!ok) {
            if (err != tr("Cancelled"))
                emit message(err, true);
            return;
        }
        done(bg->result);
    });
}

void OrbitalStorage::refresh()
{
    if (m_busy)
        return;
    const auto rs = roots();
    auto* self = this;
    QPointer<OrbitalStorage> guard(this);
    (void)QtConcurrent::run([self, guard, rs] {
        auto info = self->gatherInfo(rs);
        QMetaObject::invokeMethod(
            qApp,
            [guard, info] {
                if (!guard)
                    return;
                guard->m_info = info;
                emit guard->infoChanged();
            },
            Qt::QueuedConnection);
    });
}

void OrbitalStorage::runPreview()
{
    const auto rs = roots();
    start(
        tr("Checking for duplicate mods"),
        [rs](const std::atomic_bool& cancel, const Report& rep) {
            auto pv = SMS::scan(storeDir(), rs, cancel, rep);
            QMap<QString, QPair<qint64, qint64>> per;  // owner -> bytes, files
            for (const auto& c : pv.toLink) {
                per[c.owner].first += c.size;
                per[c.owner].second++;
            }
            QVariantList inst;
            for (auto it = per.begin(); it != per.end(); ++it)
                inst.append(QVariantMap{ { "name", it.key() }, { "bytes", it.value().first }, { "text", sz(it.value().first) }, { "files", it.value().second } });
            std::sort(inst.begin(), inst.end(), [](const QVariant& a, const QVariant& b) { return a.toMap()["bytes"].toLongLong() > b.toMap()["bytes"].toLongLong(); });
            return QVariantMap{ { "ready", true }, { "bytes", pv.bytesSaved }, { "text", sz(pv.bytesSaved) }, { "files", pv.toLink.size() },
                                { "scanned", pv.filesScanned }, { "instances", inst } };
        },
        [this](const QVariantMap& r) {
            m_preview = r;
            emit previewChanged();
        });
}

void OrbitalStorage::deduplicate()
{
    const auto rs = roots();
    start(
        tr("Sharing duplicate mods"),
        [rs](const std::atomic_bool& cancel, const Report& rep) {
            const auto store = storeDir();
            auto pv = SMS::scan(store, rs, cancel, [&](qint64 d, qint64 t, const QString& w) { rep(d, t * 2, w); });
            qint64 linked = 0, failed = 0, saved = 0, n = 0;
            for (const auto& c : pv.toLink) {
                if (cancel)
                    break;
                rep(pv.toLink.size() + (++n), pv.toLink.size() * 2, QFileInfo(c.path).fileName());
                const auto method = SMS::probe(store, QFileInfo(c.path).absolutePath());
                auto r = SMS::adopt(store, c.path, method, c.hash);
                if (r.status == SMS::AdoptResult::Linked) {
                    linked++;
                } else if (r.status == SMS::AdoptResult::Failed) {
                    failed++;
                }
            }
            auto after = SMS::stats(store);
            saved = after.savedBytes;
            return QVariantMap{ { "linked", linked }, { "failed", failed }, { "saved", saved } };
        },
        [this](const QVariantMap& r) {
            m_preview = {};
            emit previewChanged();
            emit message(tr("Shared %1 files; %2 failed and were left as normal copies").arg(r["linked"].toLongLong()).arg(r["failed"].toLongLong()),
                         r["failed"].toLongLong() > 0 && r["linked"].toLongLong() == 0);
            refresh();
        });
}

void OrbitalStorage::cleanup()
{
    start(
        tr("Cleaning up shared mod storage"),
        [](const std::atomic_bool&, const Report&) {
            qint64 n = 0;
            auto freed = SMS::cleanup(storeDir(), &n);
            return QVariantMap{ { "freed", freed }, { "n", n } };
        },
        [this](const QVariantMap& r) {
            emit message(tr("Removed %1 unused files, freed %2").arg(r["n"].toLongLong()).arg(sz(r["freed"].toLongLong())), false);
            refresh();
        });
}

#include "OrbitalStorage.moc"
