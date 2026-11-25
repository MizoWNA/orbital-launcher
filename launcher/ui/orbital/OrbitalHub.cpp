// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalHub.h"

#include <QApplication>
#include <QClipboard>
#include <QDateTime>
#include <QDir>
#include <QFileDialog>
#include <QFileInfo>
#include <QLocale>
#include <QQmlEngine>

#include <GZip.h>

#include "Application.h"
#include "DesktopServices.h"
#include "FileSystem.h"
#include "InstanceList.h"
#include "minecraft/VersionFilterData.h"
#include "Json.h"
#include "MMCZip.h"
#include "OrbitalResourceModel.h"
#include "OrbitalTasks.h"
#include "ResourceDownloadTask.h"
#include "archive/ExportToZipTask.h"
#include "launch/LaunchTask.h"
#include "launch/LogModel.h"
#include "meta/Index.h"
#include "meta/VersionList.h"
#include "minecraft/Component.h"
#include "minecraft/MinecraftInstance.h"
#include "minecraft/PackProfile.h"
#include "minecraft/World.h"
#include "minecraft/WorldList.h"
#include "minecraft/auth/AccountList.h"
#include "minecraft/mod/ModFolderModel.h"
#include "minecraft/mod/ResourceFolderModel.h"
#include "minecraft/mod/TexturePackFolderModel.h"
#include "minecraft/mod/ModFolderModel.h"
#include "modplatform/EnsureMetadataTask.h"
#include "modplatform/ModIndex.h"
#include "modplatform/flame/FlameCheckUpdate.h"
#include "modplatform/modrinth/ModrinthCheckUpdate.h"
#include "net/NetJob.h"
#include "net/PasteUpload.h"
#include "settings/SettingsObject.h"
#include "tasks/ConcurrentTask.h"
#include "tasks/SequentialTask.h"

// ------------------------------------------------------------------------------------------------
// OrbitalLogModel

OrbitalLogModel::OrbitalLogModel(BaseInstance* inst, QObject* parent) : QAbstractListModel(parent), m_inst(inst)
{
    if (!inst)
        return;
    connect(inst, &BaseInstance::launchTaskChanged, this, [this](LaunchTask* t) { attach(t); });
    attach(inst->getLaunchTask());
}

void OrbitalLogModel::attach(LaunchTask* task)
{
    beginResetModel();
    if (m_source)
        m_source->disconnect(this);
    m_source = task ? task->getLogModel() : shared_qobject_ptr<LogModel>();
    if (m_source) {
        m_source->suspend(!m_tracking);
        connect(m_source.get(), &QAbstractItemModel::rowsAboutToBeInserted, this,
                [this](const QModelIndex&, int first, int last) { beginInsertRows({}, first, last); });
        connect(m_source.get(), &QAbstractItemModel::rowsInserted, this, [this] {
            endInsertRows();
            emit countChanged();
        });
        connect(m_source.get(), &QAbstractItemModel::rowsAboutToBeRemoved, this,
                [this](const QModelIndex&, int first, int last) { beginRemoveRows({}, first, last); });
        connect(m_source.get(), &QAbstractItemModel::rowsRemoved, this, [this] {
            endRemoveRows();
            emit countChanged();
        });
        connect(m_source.get(), &QAbstractItemModel::modelAboutToBeReset, this, [this] { beginResetModel(); });
        connect(m_source.get(), &QAbstractItemModel::modelReset, this, [this] {
            endResetModel();
            emit countChanged();
        });
    }
    endResetModel();
    emit attachedChanged();
    emit countChanged();
}

int OrbitalLogModel::rowCount(const QModelIndex& parent) const
{
    return parent.isValid() || !m_source ? 0 : m_source->rowCount();
}

QVariant OrbitalLogModel::data(const QModelIndex& index, int role) const
{
    if (!m_source || !index.isValid())
        return {};
    if (role == TextRole)
        return m_source->data(m_source->index(index.row()), Qt::DisplayRole);
    if (role == LevelRole) {
        switch (static_cast<MessageLevel::Enum>(m_source->data(m_source->index(index.row()), LogModel::LevelRole).toInt())) {
            case MessageLevel::StdErr:
            case MessageLevel::Error:
                return "error";
            case MessageLevel::Fatal:
                return "fatal";
            case MessageLevel::Warning:
                return "warn";
            case MessageLevel::Launcher:
                return "launcher";
            case MessageLevel::Debug:
            case MessageLevel::Trace:
                return "debug";
            default:
                return "info";
        }
    }
    return {};
}

QHash<int, QByteArray> OrbitalLogModel::roleNames() const
{
    return { { TextRole, "line" }, { LevelRole, "level" } };
}

bool OrbitalLogModel::tracking() const
{
    return m_tracking;
}

void OrbitalLogModel::setTracking(bool on)
{
    if (on == m_tracking)
        return;
    m_tracking = on;
    if (m_source)
        m_source->suspend(!on);
    emit trackingChanged();
}

int OrbitalLogModel::find(const QString& needle, int from, bool reverse) const
{
    const int n = rowCount();
    if (needle.isEmpty() || n == 0)
        return -1;
    for (int i = 0; i < n; i++) {
        const int r = reverse ? ((from - i) % n + n) % n : (from + i) % n;
        if (m_source->data(m_source->index(r), Qt::DisplayRole).toString().contains(needle, Qt::CaseInsensitive))
            return r;
    }
    return -1;
}

QString OrbitalLogModel::plainText() const
{
    return m_source ? m_source->toPlainText() : QString();
}

void OrbitalLogModel::clear()
{
    if (m_source)
        m_source->clear();
}

void OrbitalLogModel::copyAll()
{
    if (m_source)
        QApplication::clipboard()->setText(m_source->toPlainText());
}

// ------------------------------------------------------------------------------------------------
// update checking

struct UpdateJob {
    QString id, kind;
    QPointer<ResourceFolderModel> model;
    MinecraftInstance* inst = nullptr;
    QList<Resource*> candidates;
    QList<Resource*> modrinth, flame, retry;
    std::vector<Version> versions;
    QList<ModPlatform::ModLoaderType> loaders;
    shared_qobject_ptr<ModrinthCheckUpdate> mrCheck;
    shared_qobject_ptr<FlameCheckUpdate> flCheck;
    QList<std::tuple<Resource*, QString>> failed;
    QList<ResourceDownloadTask::Ptr> downloads;  // parallel to `items`
    QVariantList items;
};

OrbitalHub::OrbitalHub(OrbitalTasks* tasks, QWidget* dialogParent, QObject* parent)
    : QObject(parent), m_tasks(tasks), m_dialogParent(dialogParent)
{}

OrbitalHub::~OrbitalHub() = default;

BaseInstance* OrbitalHub::inst(const QString& id) const
{
    return APPLICATION->instances()->getInstanceById(id);
}

MinecraftInstance* OrbitalHub::mcInst(const QString& id) const
{
    return dynamic_cast<MinecraftInstance*>(inst(id));
}

bool OrbitalHub::hasKind(const QString& id, const QString& kind) const
{
    auto mi = mcInst(id);
    if (!mi)
        return false;
    if (kind == "nilmods")
        return mi->nilModList() && mi->nilModList()->dir().exists();
    if (kind == "texturepacks")
        return mi->texturePackList() && mi->texturePackList()->dir().exists();
    if (kind == "coremods") {
        auto profile = mi->getPackProfile();
        auto mc = profile ? profile->getComponent("net.minecraft") : nullptr;
        return profile && profile->getComponent("net.minecraftforge") && mc && mc->m_loaded &&
               mc->getReleaseDateTime() < g_VersionFilterData.legacyCutoffDate;
    }
    return true;
}

QString OrbitalHub::folderPath(const QString& id, const QString& kind) const
{
    auto m = OrbitalResourceModel::folderModelFor(mcInst(id), kind);
    return m ? m->dir().absolutePath() : QString();
}

void OrbitalHub::checkUpdates(const QString& id, const QString& kind)
{
    auto mi = mcInst(id);
    auto model = OrbitalResourceModel::folderModelFor(mi, kind);
    if (!mi || !model) {
        emit updatesChecked(id, kind, {}, {}, tr("This instance can't hold that content."));
        return;
    }
    if (m_checking) {
        emit message(tr("An update check is already running."), true);
        return;
    }
    if (APPLICATION->settings()->get("ModMetadataDisabled").toBool()) {
        emit updatesChecked(id, kind, {}, {}, tr("Updates are unavailable while metadata is disabled in the launcher settings."));
        return;
    }
    if (kind == "mods" && !mi->getPackProfile()->getModLoaders().has_value()) {
        emit updatesChecked(id, kind, {}, {}, tr("Install a mod loader first (Version tab), then check for updates."));
        return;
    }

    auto job = std::make_shared<UpdateJob>();
    job->id = id;
    job->kind = kind;
    job->model = model;
    job->inst = mi;
    job->candidates = model->allResources();
    job->loaders = mi->getPackProfile()->getModLoadersList();
    job->versions = { mi->getPackProfile()->getComponent("net.minecraft")->getVersion() };
    m_jobs.insert(id + "/" + kind, job);
    m_checking = true;
    emit checkingUpdatesChanged();
    ensureMetadata(job);
}

void OrbitalHub::ensureMetadata(std::shared_ptr<UpdateJob> job)
{
    QList<Resource*> none;
    for (auto* r : job->candidates) {
        if (r->status() != ResourceStatus::NoMetadata) {
            if (r->metadata()) {
                if (r->metadata()->provider == ModPlatform::ResourceProvider::MODRINTH)
                    job->modrinth.push_back(r);
                else
                    job->flame.push_back(r);
            }
        } else if (r->type() != ResourceType::FOLDER) {
            none.push_back(r);
        }
    }
    if (none.isEmpty()) {
        runChecks(job);
        return;
    }

    // Same as the classic dialog: look the files up on Modrinth first, then CurseForge for what is left.
    auto seq = makeShared<SequentialTask>(tr("Looking up your files"));
    auto first = makeShared<EnsureMetadataTask>(none, job->model->indexDir(), ModPlatform::ResourceProvider::MODRINTH);
    connect(first.get(), &EnsureMetadataTask::metadataReady, this, [job](Resource* r) { job->modrinth.push_back(r); });
    connect(first.get(), &EnsureMetadataTask::metadataFailed, this, [job](Resource* r) { job->retry.push_back(r); });
    if (first->getHashingTask())
        seq->addTask(first->getHashingTask());
    seq->addTask(first);
    m_tasks->run(seq, tr("Looking up %1 files").arg(none.size()), [this, job](bool ok, const QString&) {
        if (!ok) {
            m_checking = false;
            emit checkingUpdatesChanged();
            emit updatesChecked(job->id, job->kind, {}, {}, tr("Cancelled."));
            return;
        }
        if (job->retry.isEmpty()) {
            runChecks(job);
            return;
        }
        auto second = makeShared<EnsureMetadataTask>(job->retry, job->model->indexDir(), ModPlatform::ResourceProvider::FLAME);
        auto seq2 = makeShared<SequentialTask>(tr("Looking up your files"));
        QList<Resource*> pending = job->retry;
        job->retry.clear();
        connect(second.get(), &EnsureMetadataTask::metadataReady, this, [job](Resource* r) { job->flame.push_back(r); });
        connect(second.get(), &EnsureMetadataTask::metadataFailed, this, [job](Resource* r) {
            job->failed.append({ r, tr("Not found on Modrinth or CurseForge") });
        });
        if (second->getHashingTask())
            seq2->addTask(second->getHashingTask());
        seq2->addTask(second);
        m_tasks->run(seq2, tr("Looking for %1 more files").arg(pending.size()), [this, job](bool, const QString&) { runChecks(job); });
    });
}

void OrbitalHub::runChecks(std::shared_ptr<UpdateJob> job)
{
    auto seq = makeShared<SequentialTask>(tr("Checking for updates"));
    if (!job->modrinth.isEmpty()) {
        job->mrCheck.reset(new ModrinthCheckUpdate(job->modrinth, job->versions, job->loaders, job->model));
        connect(job->mrCheck.get(), &CheckUpdateTask::checkFailed, this,
                [job](Resource* r, const QString& reason, const QUrl&) { job->failed.append({ r, reason }); });
        seq->addTask(job->mrCheck);
    }
    if (!job->flame.isEmpty()) {
        job->flCheck.reset(new FlameCheckUpdate(job->flame, job->versions, job->loaders, job->model));
        connect(job->flCheck.get(), &CheckUpdateTask::checkFailed, this,
                [job](Resource* r, const QString& reason, const QUrl&) { job->failed.append({ r, reason }); });
        seq->addTask(job->flCheck);
    }
    if (!job->mrCheck && !job->flCheck) {
        finishChecks(job);
        return;
    }
    m_tasks->run(seq, tr("Checking for updates"), [this, job](bool ok, const QString& err) {
        if (!ok) {
            m_checking = false;
            emit checkingUpdatesChanged();
            emit updatesChecked(job->id, job->kind, {}, {}, err.isEmpty() ? tr("Cancelled.") : err);
            return;
        }
        finishChecks(job);
    });
}

void OrbitalHub::finishChecks(std::shared_ptr<UpdateJob> job)
{
    auto add = [job](std::vector<CheckUpdateTask::Update>&& updates) {
        for (auto& u : updates) {
            QVariantMap m;
            m["name"] = u.name;
            m["oldVersion"] = u.oldVersion;
            m["newVersion"] = u.newVersion;
            m["versionType"] = u.newVersionType.has_value() ? u.newVersionType.value().toString() : QString();
            m["changelog"] = u.changelog;
            m["provider"] = u.provider == ModPlatform::ResourceProvider::FLAME ? "CurseForge" : "Modrinth";
            m["checked"] = u.enabled;
            job->items << m;
            job->downloads << u.download;
        }
    };
    if (job->mrCheck)
        add(std::move(job->mrCheck->getUpdates()));
    if (job->flCheck)
        add(std::move(job->flCheck->getUpdates()));

    QVariantList failed;
    for (const auto& [r, reason] : job->failed)
        failed << QVariantMap{ { "name", r->name() }, { "reason", reason } };
    m_checking = false;
    emit checkingUpdatesChanged();
    emit updatesChecked(job->id, job->kind, job->items, failed, QString());
}

void OrbitalHub::applyUpdates(const QString& id, const QString& kind, const QVariantList& picked)
{
    auto job = m_jobs.value(id + "/" + kind);
    if (!job || picked.isEmpty())
        return;
    auto tasks = makeShared<ConcurrentTask>("Download updates", APPLICATION->settings()->get("NumberOfConcurrentDownloads").toInt());
    int n = 0;
    for (const auto& v : picked) {
        const int i = v.toInt();
        if (i >= 0 && i < job->downloads.size() && job->downloads[i]) {
            tasks->addTask(job->downloads[i]);
            n++;
        }
    }
    if (!n)
        return;
    QPointer<ResourceFolderModel> guard(job->model);
    m_tasks->run(tasks, n == 1 ? tr("Updating 1 file") : tr("Updating %1 files").arg(n), [this, guard, id, kind, job](bool ok, const QString& err) {
        if (guard)
            guard->update();
        job->items.clear();
        job->downloads.clear();
        emit updatesApplied(id, kind, ok, err);
    });
}

// ------------------------------------------------------------------------------------------------
// components

void OrbitalHub::watchProfile(MinecraftInstance* mi)
{
    auto profile = mi->getPackProfile();
    if (!profile || m_watched.contains(profile))
        return;
    m_watched.insert(profile);
    const QString id = mi->id();
    auto poke = [this, id] { QTimer::singleShot(0, this, [this, id] { emit componentsChanged(id); }); };
    connect(profile, &QAbstractItemModel::dataChanged, this, poke);
    connect(profile, &QAbstractItemModel::rowsInserted, this, poke);
    connect(profile, &QAbstractItemModel::rowsRemoved, this, poke);
    connect(profile, &QAbstractItemModel::modelReset, this, poke);
    connect(profile, &QAbstractItemModel::layoutChanged, this, poke);
    connect(profile, &QObject::destroyed, this, [this, profile] { m_watched.remove(profile); });
}

QVariantList OrbitalHub::components(const QString& id)
{
    QVariantList out;
    auto mi = mcInst(id);
    if (!mi)
        return out;
    watchProfile(mi);
    auto profile = mi->getPackProfile();
    for (int n = 0; n < profile->rowCount(); n++) {
        auto c = profile->getComponent(n);
        if (!c)
            continue;
        const auto sev = c->getProblemSeverity();
        QStringList problems;
        for (const auto& p : c->getProblems())
            problems << ((p.m_severity == ProblemSeverity::Error ? tr("Error: ") : p.m_severity == ProblemSeverity::Warning ? tr("Warning: ") : QString()) +
                         p.m_description);
        QVariantMap m;
        m["uid"] = c->getID();
        m["name"] = c->getName();
        m["version"] = c->getVersion();
        m["cachedVersion"] = c->m_cachedVersion;
        m["important"] = c->getID() == "net.minecraft";
        m["custom"] = c->isCustom();
        m["enabled"] = c->isEnabled();
        m["canDisable"] = c->canBeDisabled();
        m["severity"] = sev == ProblemSeverity::Error ? "error" : sev == ProblemSeverity::Warning ? "warning" : "";
        m["problems"] = problems;
        m["removable"] = c->isRemovable();
        m["moveable"] = c->isMoveable();
        m["changeable"] = c->isVersionChangeable(false);
        m["customizable"] = c->isCustomizable();
        m["revertible"] = c->isRevertible();
        m["loader"] = c->isKnownModloader();
        out << m;
    }
    return out;
}

void OrbitalHub::loadVersions(const QString& id, const QString& uid)
{
    auto mi = mcInst(id);
    if (!mi)
        return;
    auto profile = mi->getPackProfile();
    Meta::VersionList::Ptr list;
    if (auto c = profile->getComponent(uid))
        list = c->getVersionList();
    if (!list)
        list = APPLICATION->metadataIndex()->get(uid);
    if (!list) {
        emit versionsLoaded(id, uid, {});
        return;
    }
    const QString mc = profile->getComponentVersion("net.minecraft");
    const QString current = profile->getComponentVersion(uid);
    // LWJGL: recommend the version the Minecraft version asks for, like the classic dialog does
    QString lwjglRec;
    if (uid == "org.lwjgl" || uid == "org.lwjgl3") {
        if (auto m = profile->getComponent("net.minecraft")) {
            auto it = std::find_if(m->m_cachedRequires.cbegin(), m->m_cachedRequires.cend(), [uid](const Meta::Require& r) { return r.uid == uid; });
            if (it != m->m_cachedRequires.cend())
                lwjglRec = !it->equalsVersion.isEmpty() ? it->equalsVersion : it->suggests;
        }
    }
    auto fill = [this, id, uid, list, mc, current, lwjglRec] {
        QList<Meta::Version::Ptr> all = list->versions();
        std::sort(all.begin(), all.end(), [](const auto& a, const auto& b) { return a->rawTime() > b->rawTime(); });
        auto matches = [&mc](const Meta::Version::Ptr& v) {
            for (const auto& r : v->requiredSet())
                if (r.uid == "net.minecraft")
                    return r.equalsVersion == mc;
            return false;
        };
        const bool anyMatch = std::any_of(all.begin(), all.end(), matches);  // "exact if present", like the classic filter
        QVariantList out;
        for (const auto& v : all) {
            if (anyMatch && !matches(v))
                continue;
            out << QVariantMap{ { "version", v->version() },
                                { "type", v->type() },
                                { "recommended", v->isRecommended() || (!lwjglRec.isEmpty() && v->version() == lwjglRec) },
                                { "date", v->time().toString(Qt::ISODate) },
                                { "current", v->version() == current } };
        }
        emit versionsLoaded(id, uid, out);
    };
    if (list->isLoaded() && !list->versions().isEmpty()) {
        fill();
        return;
    }
    auto task = list->getLoadTask();
    connect(task.get(), &Task::finished, this, [task, fill] { fill(); });
    connect(task.get(), &Task::failed, this, [this](const QString& r) { emit message(tr("Couldn't load versions: %1").arg(r), true); });
    if (!task->isRunning())
        task->start();
}

bool OrbitalHub::setComponentVersion(const QString& id, const QString& uid, const QString& version)
{
    auto mi = mcInst(id);
    if (!mi)
        return false;
    bool important = false;
    if (uid == "net.minecraft") {
        important = true;
        auto s = mi->settings();
        if (APPLICATION->settings()->get("AutomaticJavaSwitch").toBool() && s->get("AutomaticJava").toBool() && s->get("OverrideJavaLocation").toBool()) {
            s->set("OverrideJavaLocation", false);
            s->set("JavaPath", "");
        }
    }
    auto profile = mi->getPackProfile();
    const bool ok = profile->setComponentVersion(uid, version, important);
    profile->resolve(Net::Mode::Online);
    emit componentsChanged(id);
    return ok;
}

bool OrbitalHub::setComponentEnabled(const QString& id, const QString& uid, bool on)
{
    auto mi = mcInst(id);
    auto c = mi ? mi->getPackProfile()->getComponent(uid) : nullptr;
    if (!c)
        return false;
    const bool ok = c->setEnabled(on);
    emit componentsChanged(id);
    return ok;
}

bool OrbitalHub::removeComponent(const QString& id, const QString& uid)
{
    auto mi = mcInst(id);
    if (!mi)
        return false;
    const bool ok = mi->getPackProfile()->remove(uid);
    mi->getPackProfile()->reload(Net::Mode::Online);
    emit componentsChanged(id);
    if (!ok)
        emit message(tr("Couldn't remove that component"), true);
    return ok;
}

void OrbitalHub::moveComponent(const QString& id, const QString& uid, int delta)
{
    auto mi = mcInst(id);
    if (!mi)
        return;
    auto profile = mi->getPackProfile();
    for (int n = 0; n < profile->rowCount(); n++) {
        auto c = profile->getComponent(n);
        if (c && c->getID() == uid) {
            try {
                profile->move(n, delta < 0 ? PackProfile::MoveUp : PackProfile::MoveDown);
            } catch (const Exception& e) {
                emit message(e.cause(), true);
            }
            break;
        }
    }
    emit componentsChanged(id);
}

bool OrbitalHub::customizeComponent(const QString& id, const QString& uid)
{
    auto mi = mcInst(id);
    if (!mi)
        return false;
    auto profile = mi->getPackProfile();
    for (int n = 0; n < profile->rowCount(); n++) {
        auto c = profile->getComponent(n);
        if (c && c->getID() == uid) {
            if (!c->getVersionFile()) {
                emit message(tr("That component hasn't finished loading yet."), true);
                return false;
            }
            const bool ok = profile->customize(n);
            emit componentsChanged(id);
            return ok;
        }
    }
    return false;
}

bool OrbitalHub::revertComponent(const QString& id, const QString& uid)
{
    auto mi = mcInst(id);
    if (!mi)
        return false;
    auto profile = mi->getPackProfile();
    for (int n = 0; n < profile->rowCount(); n++) {
        auto c = profile->getComponent(n);
        if (c && c->getID() == uid) {
            const bool ok = profile->revertToBase(n);
            emit componentsChanged(id);
            return ok;
        }
    }
    return false;
}

void OrbitalHub::editComponent(const QString& id, const QString& uid)
{
    auto mi = mcInst(id);
    auto c = mi ? mi->getPackProfile()->getComponent(uid) : nullptr;
    if (!c)
        return;
    const auto file = c->getFilename();
    if (!QFileInfo::exists(file)) {
        emit message(tr("That component has no file to edit."), true);
        return;
    }
    DesktopServices::openPath(file, false);
}

QString OrbitalHub::reloadComponents(const QString& id)
{
    auto mi = mcInst(id);
    if (!mi)
        return tr("No such instance");
    try {
        auto result = mi->getPackProfile()->reload(Net::Mode::Online);
        emit componentsChanged(id);
        return result ? QString() : result.error;
    } catch (const Exception& e) {
        return e.cause();
    }
}

void OrbitalHub::downloadAll(const QString& id)
{
    auto mi = mcInst(id);
    if (!mi)
        return;
    if (!APPLICATION->accounts()->anyAccountIsValid()) {
        emit message(tr("Add a Microsoft account first; Minecraft can't be downloaded without one."), true);
        return;
    }
    auto updateTasks = mi->createUpdateTask();
    if (updateTasks.isEmpty()) {
        emit message(tr("Everything is already downloaded."), false);
        return;
    }
    auto seq = makeShared<SequentialTask>();
    for (auto t : updateTasks)
        seq->addTask(t);
    m_tasks->run(seq, tr("Downloading files for %1").arg(mi->name()), [this, id](bool ok, const QString& err) {
        emit componentsChanged(id);
        if (!ok)
            emit message(err, true);
    });
}

bool OrbitalHub::addEmptyComponent(const QString& id, const QString& uid, const QString& name)
{
    auto mi = mcInst(id);
    if (!mi || uid.trimmed().isEmpty())
        return false;
    auto profile = mi->getPackProfile();
    for (int n = 0; n < profile->rowCount(); n++)
        if (auto c = profile->getComponent(n); c && c->getID() == uid) {
            emit message(tr("A component with that identifier already exists."), true);
            return false;
        }
    const bool ok = profile->installEmpty(uid.trimmed(), name.trimmed().isEmpty() ? uid.trimmed() : name.trimmed());
    emit componentsChanged(id);
    return ok;
}

void OrbitalHub::addFiles(const QString& id, const QString& what)
{
    auto mi = mcInst(id);
    if (!mi)
        return;
    auto profile = mi->getPackProfile();
    const QString dir = APPLICATION->settings()->get("CentralModsDir").toString();
    if (what == "jarmod") {
        auto list = QFileDialog::getOpenFileNames(m_dialogParent, tr("Select jar mods"), dir, tr("Minecraft.jar mods") + " (*.zip *.jar)");
        if (!list.isEmpty())
            profile->installJarMods(list);
    } else if (what == "replacejar") {
        auto f = QFileDialog::getOpenFileName(m_dialogParent, tr("Select jar"), dir, tr("Minecraft.jar replacement") + " (*.jar)");
        if (!f.isEmpty())
            profile->installCustomJar(f);
    } else if (what == "components") {
        auto list = QFileDialog::getOpenFileNames(m_dialogParent, tr("Select components"), dir, tr("Components") + " (*.json)");
        if (!list.isEmpty() && !profile->installComponents(list))
            emit message(tr("Some components could not be imported. Check the logs for details."), true);
    } else if (what == "agents") {
        auto list = QFileDialog::getOpenFileNames(m_dialogParent, tr("Select agents"), dir, tr("Java agents") + " (*.jar)");
        if (!list.isEmpty())
            profile->installAgents(list);
    }
    emit componentsChanged(id);
}

QVariantList OrbitalHub::loaderChoices(const QString& id) const
{
    Q_UNUSED(id)
    return { QVariantMap{ { "uid", "net.neoforged" }, { "name", "NeoForge" } },
             QVariantMap{ { "uid", "net.minecraftforge" }, { "name", "Forge" } },
             QVariantMap{ { "uid", "net.fabricmc.fabric-loader" }, { "name", "Fabric" } },
             QVariantMap{ { "uid", "org.quiltmc.quilt-loader" }, { "name", "Quilt" } },
             QVariantMap{ { "uid", "com.mumfrey.liteloader" }, { "name", "LiteLoader" } } };
}

// ------------------------------------------------------------------------------------------------
// logs

QObject* OrbitalHub::logModel(const QString& id)
{
    auto i = inst(id);
    if (!i)
        return nullptr;
    auto m = new OrbitalLogModel(i);
    QQmlEngine::setObjectOwnership(m, QQmlEngine::JavaScriptOwnership);
    return m;
}

QString OrbitalHub::logPath(const QString& id, const QString& rel) const
{
    auto mi = mcInst(id);
    if (!mi)
        return {};
    // `rel` is "<search dir name>/<file>"; refuse anything that climbs out of the instance
    const QString abs = QDir::cleanPath(FS::PathCombine(mi->gameRoot(), rel));
    return abs.startsWith(QDir::cleanPath(mi->gameRoot()) + "/") ? abs : QString();
}

QVariantList OrbitalHub::logFiles(const QString& id) const
{
    QVariantList out;
    auto mi = mcInst(id);
    if (!mi)
        return out;
    QDir root(mi->gameRoot());
    for (const QString& searchPath : mi->getLogFileSearchPaths()) {
        QDir dir(searchPath);
        QStringList filters{ "*.log", "*.log.gz" };
        if (QDir::cleanPath(searchPath) != QDir::cleanPath(FS::PathCombine(mi->gameRoot(), "logs")))
            filters.append("*.txt");
        for (const auto& fi : dir.entryInfoList(filters, QDir::Files | QDir::Readable, QDir::Time)) {
            out << QVariantMap{ { "rel", root.relativeFilePath(fi.absoluteFilePath()) },
                                { "name", fi.fileName() },
                                { "folder", QFileInfo(fi.absolutePath()).fileName() == QFileInfo(mi->gameRoot()).fileName() ? QString() : QFileInfo(fi.absolutePath()).fileName() },
                                { "size", QLocale().formattedDataSize(fi.size()) },
                                { "modified", fi.lastModified().toMSecsSinceEpoch() } };
        }
    }
    return out;
}

QStringList OrbitalHub::readLogFile(const QString& id, const QString& rel) const
{
    const auto path = logPath(id, rel);
    if (path.isEmpty())
        return {};
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return {};
    QByteArray bytes;
    if (path.endsWith(".gz")) {
        QByteArray all = file.readAll();
        if (!GZip::unzip(all, bytes))
            return { tr("Couldn't decompress this log.") };
    } else {
        bytes = file.readAll();
    }
    auto lines = QString::fromUtf8(bytes).split('\n');
    constexpr int maxLines = 30000;
    if (lines.size() > maxLines)
        lines = QStringList{ tr("... %1 earlier lines not shown ...").arg(lines.size() - maxLines) } + lines.mid(lines.size() - maxLines);
    for (auto& l : lines)
        if (l.endsWith('\r'))
            l.chop(1);
    return lines;
}

bool OrbitalHub::deleteLogFile(const QString& id, const QString& rel)
{
    const auto path = logPath(id, rel);
    return !path.isEmpty() && FS::trash(path);
}

void OrbitalHub::openLogFolder(const QString& id)
{
    if (auto mi = mcInst(id)) {
        const auto p = FS::PathCombine(mi->gameRoot(), "logs");
        QDir().mkpath(p);
        DesktopServices::openPath(p, true);
    }
}

QString OrbitalHub::pasteService() const
{
    auto type = static_cast<PasteUpload::PasteType>(APPLICATION->settings()->get("PastebinType").toInt());
    auto base = APPLICATION->settings()->get("PastebinCustomAPIBase").toString();
    if (base.isEmpty())
        base = PasteUpload::PasteTypes[type].defaultBase;
    return QUrl(base).host();
}

void OrbitalHub::uploadText(const QString& title, const QString& text)
{
    upload(title, text);
}

void OrbitalHub::uploadLogFile(const QString& id, const QString& rel)
{
    upload(rel, readLogFile(id, rel).join('\n'));
}

void OrbitalHub::upload(const QString& title, const QString& text)
{
    auto type = static_cast<PasteUpload::PasteType>(APPLICATION->settings()->get("PastebinType").toInt());
    auto base = APPLICATION->settings()->get("PastebinCustomAPIBase").toString();
    if (base.isEmpty())
        base = PasteUpload::PasteTypes[type].defaultBase;
    QString body = text;
    constexpr int maxLines = 25000;  // mclo.gs' limit
    if (base == "https://api.mclo.gs") {
        auto lines = body.split('\n');
        if (lines.size() > maxLines)
            body = (lines.mid(0, 10000) + QStringList{ "", "---- middle of the log omitted to fit mclo.gs' size limit ----", "" } + lines.mid(lines.size() - 14900)).join('\n');
    }
    auto job = NetJob::Ptr(new NetJob("Log Upload", APPLICATION->network()));
    auto* paste = new PasteUpload(body, base, type);
    job->addNetAction(Net::NetRequest::Ptr(paste));
    m_tasks->run(job, tr("Uploading %1").arg(title), [this, title, paste](bool ok, const QString& err) {
        // `paste` is owned by the job, which the tracker keeps alive until this callback has run
        if (ok && !paste->pasteLink().isEmpty()) {
            emit pasteUploaded(title, paste->pasteLink(), QString());
        } else {
            emit pasteUploaded(title, QString(), err.isEmpty() ? tr("The service didn't return a link.") : err);
        }
    });
}

void OrbitalHub::copyText(const QString& text)
{
    QApplication::clipboard()->setText(text);
}

// ------------------------------------------------------------------------------------------------
// worlds

namespace {
int worldIndex(WorldList* list, const QString& folder)
{
    if (list->allWorlds().isEmpty())
        list->update();  // the list is filled lazily; nothing may have asked for it yet
    const auto& all = list->allWorlds();
    for (int n = 0; n < all.size(); n++)
        if (all[n].folderName() == folder)
            return n;
    return -1;
}
}  // namespace

bool OrbitalHub::renameWorld(const QString& id, const QString& folder, const QString& name)
{
    auto mi = mcInst(id);
    if (!mi || name.trimmed().isEmpty())
        return false;
    auto list = mi->worldList();
    const int n = worldIndex(list, folder);
    if (n < 0)
        return false;
    list->stopWatching();
    const bool ok = (*list)[n].rename(name.trimmed());
    list->startWatching();
    list->update();
    emit worldsChanged(id);
    return ok;
}

bool OrbitalHub::copyWorld(const QString& id, const QString& folder, const QString& name)
{
    auto mi = mcInst(id);
    if (!mi || name.trimmed().isEmpty())
        return false;
    auto list = mi->worldList();
    const int n = worldIndex(list, folder);
    if (n < 0)
        return false;
    const bool ok = (*list)[n].install(list->dir().absolutePath(), name.trimmed());
    list->update();
    emit worldsChanged(id);
    return ok;
}

bool OrbitalHub::resetWorldIcon(const QString& id, const QString& folder)
{
    auto mi = mcInst(id);
    if (!mi)
        return false;
    auto list = mi->worldList();
    const int n = worldIndex(list, folder);
    if (n < 0)
        return false;
    const bool ok = list->resetIcon(n);
    list->update();
    emit worldsChanged(id);
    return ok;
}

void OrbitalHub::addWorlds(const QString& id)
{
    auto mi = mcInst(id);
    if (!mi)
        return;
    const auto files = QFileDialog::getOpenFileNames(m_dialogParent, tr("Select Minecraft world zips"), QString(), tr("Minecraft World Zip File") + " (*.zip)");
    if (files.isEmpty())
        return;
    auto list = mi->worldList();
    list->stopWatching();
    for (const auto& f : files)
        list->installWorld(QFileInfo(f));
    list->startWatching();
    list->update();
    emit worldsChanged(id);
}

void OrbitalHub::addWorldFolder(const QString& id)
{
    auto mi = mcInst(id);
    if (!mi)
        return;
    const auto dir = QFileDialog::getExistingDirectory(m_dialogParent, tr("Select a world folder"));
    if (dir.isEmpty())
        return;
    auto list = mi->worldList();
    list->stopWatching();
    list->installWorld(QFileInfo(dir));
    list->startWatching();
    list->update();
    emit worldsChanged(id);
}

static void zipWorld(OrbitalTasks* tasks, OrbitalHub* hub, MinecraftInstance* mi, const QString& folder, const QString& out, const QString& title)
{
    const QString root = FS::PathCombine(mi->worldList()->dir().absolutePath(), folder);
    QFileInfoList files;
    if (!MMCZip::collectFileListRecursively(root, QString(), &files, [](const QFileInfo& f) { return f.fileName() == "session.lock"; })) {
        emit hub->message(OrbitalHub::tr("Couldn't read that world's files."), true);
        return;
    }
    auto task = new MMCZip::ExportToZipTask(out, root, files, folder);
    tasks->run(task, title, [hub, out](bool ok, const QString& err) {
        emit hub->message(ok ? OrbitalHub::tr("Saved %1").arg(QFileInfo(out).fileName()) : err, !ok);
    });
}

void OrbitalHub::exportWorld(const QString& id, const QString& folder)
{
    auto mi = mcInst(id);
    if (!mi)
        return;
    const auto out = QFileDialog::getSaveFileName(m_dialogParent, tr("Export world"), QDir::home().filePath(folder + ".zip"), tr("Zip file") + " (*.zip)");
    if (!out.isEmpty())
        zipWorld(m_tasks, this, mi, folder, out, tr("Exporting %1").arg(folder));
}

void OrbitalHub::backupWorld(const QString& id, const QString& folder)
{
    auto mi = mcInst(id);
    if (!mi)
        return;
    const QString dir = FS::PathCombine(mi->instanceRoot(), "world-backups");
    QDir().mkpath(dir);
    const auto out = FS::PathCombine(dir, QString("%1 %2.zip").arg(folder, QDateTime::currentDateTime().toString("yyyy-MM-dd hh-mm-ss")));
    zipWorld(m_tasks, this, mi, folder, out, tr("Backing up %1").arg(folder));
}

bool OrbitalHub::quickPlaySingleplayer(const QString& id) const
{
    auto mi = mcInst(id);
    return mi && mi->traits().contains("feature:is_quick_play_singleplayer");
}

// ------------------------------------------------------------------------------------------------
// settings

void OrbitalHub::resetSettings(const QString& id, const QStringList& keys)
{
    auto i = inst(id);
    if (!i)
        return;
    for (const auto& k : keys)
        if (i->settings()->contains(k))
            i->settings()->reset(k);
}

QVariantList OrbitalHub::envVars(const QString& id) const
{
    QVariantList out;
    auto i = inst(id);
    if (!i)
        return out;
    const auto map = Json::toMap(i->settings()->get("Env").toString());
    for (auto it = map.begin(); it != map.end(); ++it)
        out << QVariantMap{ { "key", it.key() }, { "value", it.value().toString() } };
    return out;
}

void OrbitalHub::setEnvVars(const QString& id, const QVariantList& vars)
{
    auto i = inst(id);
    if (!i)
        return;
    QVariantMap map;
    for (const auto& v : vars) {
        const auto m = v.toMap();
        if (!m["key"].toString().isEmpty())
            map[m["key"].toString()] = m["value"].toString();
    }
    i->settings()->set("Env", Json::fromMap(map));
}

int OrbitalHub::instanceAccount(const QString& id) const
{
    auto i = inst(id);
    return i ? APPLICATION->accounts()->findAccountByProfileId(i->settings()->get("InstanceAccountId").toString()) : -1;
}

void OrbitalHub::setInstanceAccount(const QString& id, int index)
{
    auto i = inst(id);
    auto list = APPLICATION->accounts();
    if (!i || index < 0 || index >= list->count())
        return;
    if (auto a = list->at(index))
        i->settings()->set("InstanceAccountId", a->profileId());
}

namespace {
const QList<ModPlatform::ModLoaderType>& allLoaders()
{
    static const QList<ModPlatform::ModLoaderType> l = { ModPlatform::NeoForge, ModPlatform::Forge,         ModPlatform::Fabric, ModPlatform::Quilt,
                                                         ModPlatform::LiteLoader, ModPlatform::Babric,     ModPlatform::BTA,    ModPlatform::LegacyFabric,
                                                         ModPlatform::Ornithe,    ModPlatform::Rift };
    return l;
}
QString loaderLabel(ModPlatform::ModLoaderType t)
{
    switch (t) {
        case ModPlatform::NeoForge: return "NeoForge";
        case ModPlatform::Forge: return "Forge";
        case ModPlatform::Fabric: return "Fabric";
        case ModPlatform::Quilt: return "Quilt";
        case ModPlatform::LiteLoader: return "LiteLoader";
        case ModPlatform::Babric: return "Babric";
        case ModPlatform::BTA: return "BTA (Babric)";
        case ModPlatform::LegacyFabric: return "Legacy Fabric";
        case ModPlatform::Ornithe: return "Ornithe";
        case ModPlatform::Rift: return "Rift";
        default: return QString();
    }
}
}  // namespace

QVariantList OrbitalHub::downloadLoaders(const QString& id) const
{
    QVariantList out;
    auto mi = mcInst(id);
    if (!mi)
        return out;
    const auto s = mi->settings();
    const bool over = s->get("OverrideModDownloadLoaders").toBool();
    const auto chosen = Json::toStringList(s->get("ModDownloadLoaders").toString());
    const auto supported = mi->getPackProfile()->getSupportedModLoaders().value_or(ModPlatform::ModLoaderTypes(0));
    for (auto t : allLoaders()) {
        const bool on = over ? chosen.contains(getModLoaderAsString(t)) : bool(supported & t);
        out << QVariantMap{ { "key", getModLoaderAsString(t) }, { "label", loaderLabel(t) }, { "on", on } };
    }
    return out;
}

void OrbitalHub::setDownloadLoaders(const QString& id, const QStringList& keys)
{
    auto i = inst(id);
    if (!i)
        return;
    i->settings()->set("OverrideModDownloadLoaders", true);
    i->settings()->set("ModDownloadLoaders", Json::fromStringList(keys));
}

QString OrbitalHub::browseFile(const QString& title, const QString& current) const
{
    return QFileDialog::getOpenFileName(m_dialogParent, title, current);
}

QString OrbitalHub::browseFolder(const QString& title, const QString& current) const
{
    return QFileDialog::getExistingDirectory(m_dialogParent, title, current);
}

QString OrbitalHub::javaProblem(const QString& id) const
{
    Q_UNUSED(id)
    return {};
}
