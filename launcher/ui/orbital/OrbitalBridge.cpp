// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalBridge.h"

#include <QApplication>
#include <QClipboard>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QEventLoop>
#include <QTimer>
#include <QFileDialog>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlEngine>
#include <QStandardPaths>

#include <sstream>

#include <io/stream_reader.h>
#include <io/stream_writer.h>
#include <tag_compound.h>
#include <tag_list.h>
#include <tag_primitive.h>
#include <tag_string.h>

#include "Application.h"
#include "BuildConfig.h"
#include "DesktopServices.h"
#include "FileSystem.h"
#include "HardwareInfo.h"
#include "InstanceDirUpdate.h"
#include "InstanceList.h"
#include "MMCTime.h"
#include "OrbitalCatalog.h"
#include "OrbitalJava.h"
#include "OrbitalBlockedMods.h"
#include "OrbitalPrefs.h"
#include "OrbitalResourceModel.h"
#include "OrbitalTasks.h"
#include "ProblemProvider.h"
#include "icons/IconList.h"
#include "InstanceImportTask.h"
#include "minecraft/MinecraftInstance.h"
#include "minecraft/PackProfile.h"
#include "minecraft/World.h"
#include "minecraft/WorldList.h"
#include "minecraft/auth/AccountList.h"
#include "minecraft/launch/MinecraftTarget.h"
#include "modplatform/flame/FlameAPI.h"
#include "modplatform/modrinth/ModrinthAPI.h"
#include "net/Download.h"
#include "net/NetJob.h"
#include "news/NewsChecker.h"
#include "settings/Setting.h"
#include "settings/SettingsObject.h"
#include "ui/MainWindow.h"
#include "ui/pages/instance/ServerPingTask.h"

namespace {
QString fileUrl(const QString& path)
{
    return path.isEmpty() ? QString() : QUrl::fromLocalFile(path).toString();
}

QStringList imageFilters()
{
    return { "*.png", "*.jpg", "*.jpeg", "*.webp", "*.bmp" };
}

QString bannerPath(const QString& instId)
{
    return FS::PathCombine(APPLICATION->dataRoot(), "cache/orbital/banners", instId + ".img");
}

QString logoPath(const QString& instId)
{
    return FS::PathCombine(APPLICATION->dataRoot(), "cache/orbital/logos", instId + ".img");
}

struct ServerEntry {
    QString name;
    QString address;
    QByteArray icon;
    int acceptTextures = -1;  // -1 = ask
};

QString serversDat(BaseInstance* inst)
{
    return FS::PathCombine(inst->gameRoot(), "servers.dat");
}

QList<ServerEntry> readServers(BaseInstance* inst)
{
    QList<ServerEntry> out;
    if (!inst)
        return out;
    try {
        QByteArray input = FS::read(serversDat(inst));
        std::istringstream in(std::string(input.constData(), input.size()));
        auto pair = nbt::io::read_compound(in);
        if (!pair.second)
            return out;
        auto& list = pair.second->at("servers").as<nbt::tag_list>();
        for (auto it = list.begin(); it != list.end(); it++) {
            auto& s = (*it).as<nbt::tag_compound>();
            ServerEntry e;
            e.address = QString::fromStdString(std::string(s["ip"]));
            e.name = QString::fromStdString(std::string(s["name"]));
            if (s.has_key("icon"))
                e.icon = QByteArray::fromBase64(QByteArray::fromStdString(std::string(s["icon"])));
            if (s.has_key("acceptTextures", nbt::tag_type::Byte))
                e.acceptTextures = s["acceptTextures"].as<nbt::tag_byte>().get() ? 1 : 0;
            out.append(e);
        }
    } catch (...) {
    }
    return out;
}

bool writeServers(BaseInstance* inst, const QList<ServerEntry>& servers)
{
    try {
        nbt::tag_compound root;
        nbt::tag_list list;
        for (const auto& s : servers) {
            nbt::tag_compound c;
            c.insert("name", s.name.trimmed().toStdString());
            c.insert("ip", s.address.trimmed().toStdString());
            if (!s.icon.isEmpty())
                c.insert("icon", s.icon.toBase64().toStdString());
            if (s.acceptTextures >= 0)
                c.insert("acceptTextures", nbt::tag_byte(s.acceptTextures == 1));
            list.push_back(std::move(c));
        }
        root.insert("servers", nbt::value(std::move(list)));
        std::ostringstream out;
        nbt::io::write_tag("", root, out);
        const auto str = out.str();
        if (!FS::ensureFilePathExists(serversDat(inst)))
            return false;
        FS::write(serversDat(inst), QByteArray(str.data(), static_cast<qsizetype>(str.size())));
        return true;
    } catch (...) {
        return false;
    }
}
}  // namespace

OrbitalBridge::OrbitalBridge(MainWindow* window, QObject* parent) : QObject(parent), m_window(window)
{
    m_syncSelectionTimer.setSingleShot(true);
    m_syncSelectionTimer.setInterval(3000);
    connect(&m_syncSelectionTimer, &QTimer::timeout, this, [this] { APPLICATION->settings()->set("SelectedInstance", m_selectedId); });
    m_tasks = new OrbitalTasks(this);
    m_catalog = new OrbitalCatalog(m_tasks, window, this);
    m_java = new OrbitalJava(m_tasks, this);
    connect(m_java, &OrbitalJava::changed, this, &OrbitalBridge::scheduleRebuild);

    m_rebuildTimer.setSingleShot(true);
    m_rebuildTimer.setInterval(120);
    connect(&m_rebuildTimer, &QTimer::timeout, this, &OrbitalBridge::rebuild);

    auto list = APPLICATION->instances();
    connect(list, &QAbstractItemModel::dataChanged, this, &OrbitalBridge::scheduleRebuild);
    connect(list, &QAbstractItemModel::rowsInserted, this, &OrbitalBridge::scheduleRebuild);
    connect(list, &QAbstractItemModel::rowsRemoved, this, &OrbitalBridge::scheduleRebuild);
    connect(list, &QAbstractItemModel::modelReset, this, &OrbitalBridge::scheduleRebuild);
    connect(list, &QAbstractItemModel::layoutChanged, this, &OrbitalBridge::scheduleRebuild);
    connect(list, &InstanceList::instancesChanged, this, &OrbitalBridge::scheduleRebuild);
    connect(list, &InstanceList::groupsChanged, this, &OrbitalBridge::scheduleRebuild);
    connect(list, &InstanceList::instanceSelectRequest, this, [this](QString id) {
        m_selectedId = id;
        emit selectedIdChanged();
    });
    connect(APPLICATION->icons(), &IconList::iconUpdated, this, &OrbitalBridge::scheduleRebuild);
    connect(OrbitalPrefs::instance(), &OrbitalPrefs::instanceChanged, this, &OrbitalBridge::scheduleRebuild);

    auto accounts = APPLICATION->accounts();
    connect(accounts, &AccountList::listChanged, this, &OrbitalBridge::accountsChanged);
    connect(accounts, &AccountList::defaultAccountChanged, this, &OrbitalBridge::accountsChanged);
    connect(accounts, &QAbstractItemModel::dataChanged, this, &OrbitalBridge::accountsChanged);

    if (m_window->m_newsChecker)
        connect(m_window->m_newsChecker.get(), &NewsChecker::newsLoaded, this, &OrbitalBridge::newsChanged);

    m_selectedId = APPLICATION->settings()->get("SelectedInstance").toString();
    rebuild();
}

QObject* OrbitalBridge::tasksObject() const
{
    return m_tasks;
}
QObject* OrbitalBridge::catalogObject() const
{
    return m_catalog;
}
QString OrbitalBridge::version() const
{
    return QString("%1 %2").arg(BuildConfig.LAUNCHER_DISPLAYNAME, BuildConfig.printableVersionString());
}
QString OrbitalBridge::launcherName() const
{
    return BuildConfig.LAUNCHER_DISPLAYNAME;
}
bool OrbitalBridge::updaterEnabled() const
{
    return APPLICATION->updaterEnabled();
}
int OrbitalBridge::systemMemoryMB() const
{
    return static_cast<int>(HardwareInfo::totalRamMiB());
}
bool OrbitalBridge::canUndoTrash() const
{
    return APPLICATION->instances()->trashedSomething();
}

BaseInstance* OrbitalBridge::inst(const QString& id) const
{
    return APPLICATION->instances()->getInstanceById(id);
}
MinecraftInstance* OrbitalBridge::mcInst(const QString& id) const
{
    return dynamic_cast<MinecraftInstance*>(inst(id));
}

void OrbitalBridge::ensureJava(const QString& id)
{
    m_java->ensure(id);
}

void OrbitalBridge::scheduleRebuild()
{
    m_rebuildTimer.start();
}

void OrbitalBridge::rebuild()
{
    QVariantList out;
    auto list = APPLICATION->instances();
    for (int i = 0; i < list->count(); i++) {
        if (auto instance = list->at(i))
            out << buildInstance(instance);
    }
    m_instances = out;
    emit instancesChanged();
}

QStringList OrbitalBridge::groups() const
{
    auto g = APPLICATION->instances()->getGroups();
    g.removeAll(QString());
    g.sort(Qt::CaseInsensitive);
    return g;
}

QString OrbitalBridge::heroFor(BaseInstance* instance) const
{
    Q_UNUSED(instance)
    return {};
}

QVariantMap OrbitalBridge::buildInstance(BaseInstance* instance) const
{
    const auto id = instance->id();
    auto prefs = OrbitalPrefs::instance();
    QVariantMap m;
    m["id"] = id;
    m["name"] = instance->name();
    m["group"] = APPLICATION->instances()->getInstanceGroup(id);
    m["iconKey"] = instance->iconKey();
    m["iconUrl"] = QString("image://orbital/icon/%1").arg(QString::fromUtf8(QUrl::toPercentEncoding(instance->iconKey())));
    m["typeName"] = instance->typeName();
    m["playtime"] = static_cast<qint64>(instance->totalTimePlayed());
    m["lastLaunch"] = instance->lastLaunch();
    m["running"] = instance->isRunning();
    m["canLaunch"] = instance->canLaunch();
    m["crashed"] = instance->hasCrashed();
    m["managed"] = instance->isManagedPack();
    m["packType"] = instance->getManagedPackType();
    m["packName"] = instance->getManagedPackName();
    m["packVersion"] = instance->getManagedPackVersionName();
    m["notes"] = instance->notes();
    m["pinned"] = prefs->instanceValue(id, "pinned", false).toBool();

    QString loader = "Vanilla", loaderVersion, mc;
    if (auto mci = dynamic_cast<MinecraftInstance*>(instance)) {
        // Read versions from mmc-pack.json rather than the PackProfile: loading a profile starts
        // tasks, and the classic window may already have one in flight for this instance.
        QHash<QString, QString> versions;
        QFile pack(FS::PathCombine(instance->instanceRoot(), "mmc-pack.json"));
        if (pack.open(QIODevice::ReadOnly)) {
            const auto comps = QJsonDocument::fromJson(pack.readAll()).object().value("components").toArray();
            for (const auto& c : comps) {
                const auto o = c.toObject();
                auto v = o.value("version").toString();
                if (v.isEmpty())
                    v = o.value("cachedVersion").toString();
                versions.insert(o.value("uid").toString(), v);
            }
        }
        mc = versions.value("net.minecraft");
        static const QList<QPair<QString, QString>> loaders = { { "net.neoforged", "NeoForge" },
                                                                { "net.minecraftforge", "Forge" },
                                                                { "net.fabricmc.fabric-loader", "Fabric" },
                                                                { "org.quiltmc.quilt-loader", "Quilt" },
                                                                { "com.mumfrey.liteloader", "LiteLoader" } };
        for (const auto& [uid, label] : loaders) {
            if (versions.contains(uid)) {
                loader = label;
                loaderVersion = versions.value(uid);
                break;
            }
        }
        // cheap counts straight from disk; the full models load lazily in the hub
        int mods = 0;
        QDir modsDir(mci->modsRoot());
        for (const auto& f : modsDir.entryInfoList(QDir::Files)) {
            const auto suffix = f.suffix().toLower();
            if (suffix == "jar" || suffix == "zip" || suffix == "litemod")
                mods++;
        }
        m["modCount"] = mods;
    } else {
        m["modCount"] = 0;
    }
    m["mcVersion"] = mc;
    m["java"] = m_java->statusFor(instance, mc);
    m["loader"] = loader;
    m["loaderVersion"] = loaderVersion;

    QDir saves(FS::PathCombine(instance->gameRoot(), "saves"));
    const auto worlds = saves.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Time);
    m["worldCount"] = static_cast<int>(worlds.size());
    m["lastWorld"] = worlds.isEmpty() ? QString() : worlds.first().fileName();

    QDir shots(FS::PathCombine(instance->gameRoot(), "screenshots"));
    const auto shotFiles = shots.entryInfoList(imageFilters(), QDir::Files, QDir::Time);
    m["screenshotCount"] = static_cast<int>(shotFiles.size());
    m["latestScreenshotDate"] = shotFiles.isEmpty() ? 0 : shotFiles.first().lastModified().toMSecsSinceEpoch();

    // tile cover: the pack's own logo. A file-based icon is one (imported packs install their logo
    // as the instance icon); built-in icons like "flame" or "bee" aren't, so fall back to the
    // project logo fetched from the platform.
    QString cover;
    if (const auto* icon = APPLICATION->icons()->icon(instance->iconKey()); icon && !icon->isBuiltIn())
        cover = icon->getFilePath();
    if (cover.isEmpty() && QFileInfo::exists(logoPath(id)))
        cover = logoPath(id);
    m["cover"] = fileUrl(cover);

    // hero background: user pick > latest screenshot > modpack banner > generated panorama
    QString hero, heroSource;
    const auto custom = prefs->instanceValue(id, "hero").toString();
    if (!custom.isEmpty() && QFileInfo::exists(custom)) {
        hero = custom;
        heroSource = "custom";
    } else if (!shotFiles.isEmpty()) {
        hero = shotFiles.first().absoluteFilePath();
        heroSource = "screenshot";
    } else if (instance->isManagedPack() && QFileInfo::exists(bannerPath(id))) {
        hero = bannerPath(id);
        heroSource = "banner";
    }
    const bool wantBanner = heroSource.isEmpty() && !QFileInfo::exists(bannerPath(id));
    const bool wantLogo = cover.isEmpty();
    if (instance->isManagedPack() && (wantBanner || wantLogo))
        const_cast<OrbitalBridge*>(this)->requestBanner(instance);
    m["hero"] = fileUrl(hero);
    m["heroSource"] = heroSource;

    static const QStringList biomes = { "plains", "meadow", "cherry", "snow", "desert", "jungle", "ocean", "sky", "nether", "end" };
    const auto h = qHash(id);
    QVariantMap scene;
    scene["biome"] = prefs->instanceValue(id, "biome", biomes.at(static_cast<int>(h % biomes.size()))).toString();
    scene["time"] = prefs->instanceValue(id, "time", (h >> 5) % 4 == 0 ? "dusk" : "day").toString();
    scene["seed"] = static_cast<int>(h % 997) + 1;
    m["scene"] = scene;
    return m;
}

void OrbitalBridge::requestBanner(BaseInstance* instance) const
{
    const auto id = instance->id();
    if (m_bannerRequested.contains(id))
        return;
    m_bannerRequested.insert(id);
    const auto type = instance->getManagedPackType();
    const auto packId = instance->getManagedPackID();
    if (packId.isEmpty() || (type != "modrinth" && type != "flame"))
        return;

    static ModrinthAPI modrinth;
    static FlameAPI flame;
    ResourceAPI* api = type == "flame" ? static_cast<ResourceAPI*>(&flame) : &modrinth;
    auto [job, response] = api->getProject(packId, false);
    if (!job)
        return;
    auto self = const_cast<OrbitalBridge*>(this);
    connect(job.get(), &Task::succeeded, self, [self, id, type, response, job] {
        Q_UNUSED(job)
        auto doc = QJsonDocument::fromJson(*response);
        QString url;
        if (type == "flame") {
            const auto shots = doc.object().value("data").toObject().value("screenshots").toArray();
            if (!shots.isEmpty())
                url = shots.first().toObject().value("url").toString();
        } else {
            const auto gallery = doc.object().value("gallery").toArray();
            for (const auto& g : gallery)
                if (g.toObject().value("featured").toBool())
                    url = g.toObject().value("url").toString();
            if (url.isEmpty() && !gallery.isEmpty())
                url = gallery.first().toObject().value("url").toString();
        }
        QString logo;
        if (type == "flame")
            logo = doc.object().value("data").toObject().value("logo").toObject().value("url").toString();
        else
            logo = doc.object().value("icon_url").toString();

        auto dl = makeShared<NetJob>("Orbital pack art", APPLICATION->network());
        if (!url.isEmpty() && !QFileInfo::exists(bannerPath(id))) {
            QDir().mkpath(QFileInfo(bannerPath(id)).absolutePath());
            dl->addNetAction(Net::Download::makeFile(QUrl(url), bannerPath(id)));
        }
        if (!logo.isEmpty() && !QFileInfo::exists(logoPath(id))) {
            QDir().mkpath(QFileInfo(logoPath(id)).absolutePath());
            dl->addNetAction(Net::Download::makeFile(QUrl(logo), logoPath(id)));
        }
        if (dl->size() == 0)
            return;
        connect(dl.get(), &Task::finished, self, [self, id, dl] {
            Q_UNUSED(dl)
            self->scheduleRebuild();
            emit self->heroChanged(id);
        });
        dl->start();
    });
    job->start();
}

QVariantMap OrbitalBridge::instance(const QString& id) const
{
    auto i = inst(id);
    return i ? buildInstance(i) : QVariantMap();
}

bool OrbitalBridge::selectInClassic(const QString& id)
{
    if (!inst(id))
        return false;
    m_window->setSelectedInstanceById(id);
    return m_window->m_selectedInstance && m_window->m_selectedInstance->id() == id;
}

void OrbitalBridge::select(const QString& id)
{
    if (id == m_selectedId)
        return;
    m_selectedId = id;
    // Mirroring the focus into the classic window's selection froze the UI for up to a second on big modpacks.
    // Actions that need it call selectInClassic() themselves, so only remember the choice here.
    m_syncSelectionTimer.start();
    emit selectedIdChanged();
}

void OrbitalBridge::withJava(const QString& id, std::function<void()> launchFn)
{
    // the runtime is still downloading: launching now would make the launch step fetch it again
    // into the same folder, so start the game the moment it lands instead
    if (m_java->isInstalling(id)) {
        emit toast(tr("Starting as soon as Java finishes downloading"), false);
        m_java->whenReady(id, std::move(launchFn));
        return;
    }
    launchFn();
}

void OrbitalBridge::launch(const QString& id, const QString& mode)
{
    auto i = inst(id);
    if (!i || i->isRunning())
        return;
    const auto m = mode == "offline" ? LaunchMode::Offline : mode == "demo" ? LaunchMode::Demo : LaunchMode::Normal;
    withJava(id, [i, m] { APPLICATION->launch(i, m); });
}

void OrbitalBridge::launchWithAccount(const QString& id, int accountIndex)
{
    auto i = inst(id);
    auto accounts = APPLICATION->accounts();
    if (!i || accountIndex < 0 || accountIndex >= accounts->count())
        return;
    auto account = accounts->at(accountIndex);
    withJava(id, [i, account] { APPLICATION->launch(i, LaunchMode::Normal, nullptr, account); });
}

void OrbitalBridge::launchToServer(const QString& id, const QString& address)
{
    if (auto i = inst(id))
        withJava(id, [i, address] {
            APPLICATION->launch(i, LaunchMode::Normal, std::make_shared<MinecraftTarget>(MinecraftTarget::parse(address, false)));
        });
}

void OrbitalBridge::launchToWorld(const QString& id, const QString& worldFolder)
{
    if (auto i = inst(id))
        withJava(id, [i, worldFolder] {
            APPLICATION->launch(i, LaunchMode::Normal, std::make_shared<MinecraftTarget>(MinecraftTarget::parse(worldFolder, true)));
        });
}

void OrbitalBridge::kill(const QString& id)
{
    if (auto i = inst(id); i && i->isRunning())
        APPLICATION->kill(i, true);  // the shell asks in its own dialog first
}

void OrbitalBridge::edit(const QString& id, const QString& page)
{
    if (auto i = inst(id))
        APPLICATION->showInstanceWindow(i, page);
}

void OrbitalBridge::openFolder(const QString& id, const QString& sub)
{
    auto i = inst(id);
    if (!i)
        return;
    QString path = sub.isEmpty() ? i->instanceRoot() : FS::PathCombine(i->gameRoot(), sub);
    if (!QFileInfo::exists(path))
        QDir().mkpath(path);
    DesktopServices::openPath(path, true);
}

bool OrbitalBridge::rename(const QString& id, const QString& newName)
{
    auto i = inst(id);
    const auto name = newName.trimmed();
    if (!i || name.isEmpty() || name == i->name())
        return false;
    const auto oldName = i->name();
    i->setName(name);
    if (auto newRoot = askToUpdateInstanceDirName(i, oldName, name, m_window); !newRoot.isEmpty()) {
        const auto newId = QFileInfo(newRoot).fileName();
        const auto group = APPLICATION->instances()->getInstanceGroup(id);
        const bool syncGroup = !group.isEmpty() && id != newId;
        if (syncGroup)
            APPLICATION->instances()->setInstanceGroup(id, QString());
        m_window->refreshInstances();
        OrbitalPrefs::instance()->renameInstance(id, newId);
        if (syncGroup)
            APPLICATION->instances()->setInstanceGroup(newId, group);
        select(newId);
    }
    scheduleRebuild();
    return true;
}

void OrbitalBridge::changeIcon(const QString& id)
{
    if (inst(id))
        emit sheetRequested("icon", id, QString());
}

void OrbitalBridge::setIcon(const QString& id, const QString& iconKey)
{
    if (auto i = inst(id))
        i->setIconKey(iconKey);
    scheduleRebuild();
}

void OrbitalBridge::setGroup(const QString& id, const QString& group)
{
    if (inst(id))
        APPLICATION->instances()->setInstanceGroup(id, group.trimmed());
    scheduleRebuild();
}

void OrbitalBridge::renameGroup(const QString& from, const QString& to)
{
    if (from.isEmpty())
        return;
    if (to.trimmed().isEmpty())
        APPLICATION->instances()->deleteGroup(from);
    else
        APPLICATION->instances()->renameGroup(from, to.trimmed());
    scheduleRebuild();
}

void OrbitalBridge::copy(const QString& id)
{
    if (inst(id))
        emit sheetRequested("copy", id, QString());
}

void OrbitalBridge::exportInstance(const QString& id, const QString& format)
{
    if (inst(id))
        emit sheetRequested("export", id, format);
}

void OrbitalBridge::createShortcut(const QString& id)
{
    if (inst(id))
        emit sheetRequested("shortcut", id, QString());
}

void OrbitalBridge::remove(const QString& id)
{
    if (selectInClassic(id))
        m_window->deleteSelectedInstanceConfirmed();   // the shell already confirmed
    scheduleRebuild();
}

void OrbitalBridge::undoTrash()
{
    m_window->undoTrashInstance();
    scheduleRebuild();
}

void OrbitalBridge::addInstance(const QString& page)
{
    handleAddInstance(QString(), {}, page);
}

void OrbitalBridge::handleAddInstance(const QString& url, const QMap<QString, QString>& extra, const QString& page)
{
    if (url.isEmpty()) {
        emit sheetRequested("create", QString(), page);
        return;
    }
    // a pack file that was dropped / opened: import it right away under its own name
    auto task = new InstanceImportTask(QUrl::fromLocalFile(url), m_window, QMap<QString, QString>(extra));
    const auto base = QFileInfo(url).completeBaseName();
    InstanceName iname(base, "");
    iname.setName(base);
    task->setName(iname);
    task->setGroup(APPLICATION->settings()->get("LastUsedGroupForNewInstance").toString());
    task->setIcon("default");
    m_tasks->run(APPLICATION->instances()->wrapInstanceTask(task), tr("Importing %1").arg(base));
}

void OrbitalBridge::importFile()
{
    const auto files = QFileDialog::getOpenFileUrls(m_window, tr("Import"), QUrl::fromLocalFile(QDir::homePath()),
                                                    tr("Instances and packs (*.zip *.mrpack *.jar *.litemod);;All files (*)"));
    if (!files.isEmpty())
        m_window->processURLs(files);
}

void OrbitalBridge::importUrls(const QVariantList& urls)
{
    QList<QUrl> list;
    for (const auto& u : urls)
        list << (u.canConvert<QUrl>() ? u.toUrl() : QUrl::fromUserInput(u.toString()));
    if (!list.isEmpty())
        m_window->processURLs(list);
}

void OrbitalBridge::pickHeroImage(const QString& id)
{
    auto i = inst(id);
    if (!i)
        return;
    const auto file = QFileDialog::getOpenFileName(m_window, tr("Choose a background for %1").arg(i->name()),
                                                   QStandardPaths::writableLocation(QStandardPaths::PicturesLocation),
                                                   tr("Images (*.png *.jpg *.jpeg *.webp *.bmp)"));
    if (file.isEmpty())
        return;
    const auto dir = FS::PathCombine(APPLICATION->dataRoot(), "orbital", "heroes");
    QDir().mkpath(dir);
    const auto target = FS::PathCombine(dir, QString("%1.%2").arg(id, QFileInfo(file).suffix().toLower()));
    QFile::remove(target);
    QFile::copy(file, target);
    OrbitalPrefs::instance()->setInstanceValue(id, "hero", target);
    emit heroChanged(id);
}

void OrbitalBridge::clearHeroImage(const QString& id)
{
    OrbitalPrefs::instance()->setInstanceValue(id, "hero", QVariant());
    emit heroChanged(id);
}

void OrbitalBridge::setScreenshotAsHero(const QString& id, const QString& path)
{
    OrbitalPrefs::instance()->setInstanceValue(id, "hero", path);
    emit heroChanged(id);
    emit toast(tr("Background updated"), false);
}

void OrbitalBridge::setPinned(const QString& id, bool pinned)
{
    OrbitalPrefs::instance()->setInstanceValue(id, "pinned", pinned ? QVariant(true) : QVariant());
}

void OrbitalBridge::resetPlaytime(const QString& id)
{
    if (auto i = inst(id))
        i->resetTimePlayed();
    scheduleRebuild();
}

QObject* OrbitalBridge::resourceModel(const QString& id, const QString& kind)
{
    auto m = new OrbitalResourceModel(mcInst(id), kind);
    QQmlEngine::setObjectOwnership(m, QQmlEngine::JavaScriptOwnership);
    return m;
}

QVariantList OrbitalBridge::worlds(const QString& id)
{
    QVariantList out;
    auto mi = mcInst(id);
    if (!mi)
        return out;
    auto list = mi->worldList();
    list->update();
    auto worlds = list->allWorlds();
    std::sort(worlds.begin(), worlds.end(), [](const World& a, const World& b) { return a.lastPlayed() > b.lastPlayed(); });
    for (const auto& w : worlds) {
        if (!w.isValid())
            continue;
        QVariantMap m;
        m["folder"] = w.folderName();
        m["name"] = w.name();
        m["lastPlayed"] = w.lastPlayed().toMSecsSinceEpoch();
        m["gameMode"] = w.gameType().toTranslatedString();
        m["seed"] = QString::number(w.seed());
        m["size"] = w.bytes() > 0 ? QLocale().formattedDataSize(w.bytes()) : QString();
        m["iconUrl"] = w.iconFile().isEmpty() ? QString() : fileUrl(w.iconFile());
        out << m;
    }
    return out;
}

bool OrbitalBridge::deleteWorld(const QString& id, const QString& folder)
{
    auto mi = mcInst(id);
    if (!mi)
        return false;
    auto list = mi->worldList();
    const auto& worlds = list->allWorlds();
    for (int n = 0; n < worlds.size(); n++) {
        if (worlds[n].folderName() == folder) {
            const bool ok = list->deleteWorld(n);
            emit worldsChanged(id);
            scheduleRebuild();
            return ok;
        }
    }
    return false;
}

QVariantList OrbitalBridge::servers(const QString& id) const
{
    QVariantList out;
    for (const auto& s : readServers(inst(id))) {
        QVariantMap m;
        m["name"] = s.name;
        m["address"] = s.address;
        m["icon"] = s.icon.isEmpty() ? QString() : QString("data:image/png;base64,%1").arg(QString::fromLatin1(s.icon.toBase64()));
        out << m;
    }
    return out;
}

bool OrbitalBridge::addServer(const QString& id, const QString& name, const QString& address)
{
    auto i = inst(id);
    if (!i || address.trimmed().isEmpty())
        return false;
    auto list = readServers(i);
    list.append({ name.trimmed().isEmpty() ? address.trimmed() : name.trimmed(), address.trimmed(), {}, -1 });
    const bool ok = writeServers(i, list);
    emit serversChanged(id);
    return ok;
}

bool OrbitalBridge::editServer(const QString& id, int index, const QString& name, const QString& address)
{
    auto i = inst(id);
    auto list = readServers(i);
    if (!i || index < 0 || index >= list.size())
        return false;
    list[index].name = name;
    list[index].address = address;
    const bool ok = writeServers(i, list);
    emit serversChanged(id);
    return ok;
}

bool OrbitalBridge::removeServer(const QString& id, int index)
{
    auto i = inst(id);
    auto list = readServers(i);
    if (!i || index < 0 || index >= list.size())
        return false;
    list.removeAt(index);
    const bool ok = writeServers(i, list);
    emit serversChanged(id);
    return ok;
}

bool OrbitalBridge::moveServer(const QString& id, int index, int delta)
{
    auto i = inst(id);
    auto list = readServers(i);
    const int to = index + delta;
    if (!i || index < 0 || index >= list.size() || to < 0 || to >= list.size())
        return false;
    list.move(index, to);
    const bool ok = writeServers(i, list);
    emit serversChanged(id);
    return ok;
}

void OrbitalBridge::pingServers(const QString& id)
{
    const auto list = readServers(inst(id));
    for (int n = 0; n < list.size(); n++) {
        auto target = MinecraftTarget::parse(list[n].address, false);
        auto task = new ServerPingTask(target.address, target.port);
        connect(task, &Task::finished, this, [this, id, n, task] {
            emit serverPinged(id, n, task->m_outputOnlinePlayers);
            task->deleteLater();
        });
        task->start();
    }
}

QVariantList OrbitalBridge::screenshots(const QString& id) const
{
    QVariantList out;
    auto i = inst(id);
    if (!i)
        return out;
    QDir dir(FS::PathCombine(i->gameRoot(), "screenshots"));
    for (const auto& f : dir.entryInfoList(imageFilters(), QDir::Files, QDir::Time)) {
        QVariantMap m;
        m["path"] = f.absoluteFilePath();
        m["url"] = fileUrl(f.absoluteFilePath());
        m["name"] = f.fileName();
        m["date"] = f.lastModified().toMSecsSinceEpoch();
        m["instanceId"] = id;
        m["instanceName"] = i->name();
        out << m;
    }
    return out;
}

QVariantList OrbitalBridge::allScreenshots() const
{
    QVariantList all;
    auto list = APPLICATION->instances();
    for (int n = 0; n < list->count(); n++)
        all.append(screenshots(list->at(n)->id()));
    std::sort(all.begin(), all.end(), [](const QVariant& a, const QVariant& b) { return a.toMap()["date"].toLongLong() > b.toMap()["date"].toLongLong(); });
    if (all.size() > 3000)
        all = all.mid(0, 3000);
    return all;
}

bool OrbitalBridge::deleteScreenshot(const QString& path)
{
    const bool ok = FS::trash(path) || QFile::remove(path);
    if (ok) {
        emit screenshotsChanged();
        scheduleRebuild();
    } else {
        emit toast(tr("Couldn't delete that screenshot"), true);
    }
    return ok;
}

void OrbitalBridge::openPath(const QString& path)
{
    DesktopServices::openPath(path, true);
}

void OrbitalBridge::openUrl(const QString& url)
{
    if (!url.isEmpty())
        DesktopServices::openUrl(QUrl(url));
}

void OrbitalBridge::copyImageToClipboard(const QString& path)
{
    QImage img(path);
    if (img.isNull()) {
        emit toast(tr("Couldn't read that image"), true);
        return;
    }
    QApplication::clipboard()->setImage(img);
    emit toast(tr("Copied to clipboard"), false);
}

QVariantList OrbitalBridge::components(const QString& id)
{
    QVariantList out;
    auto mi = mcInst(id);
    if (!mi)
        return out;
    auto profile = mi->getPackProfile();
    for (int n = 0; n < profile->rowCount(); n++) {
        auto c = profile->getComponent(static_cast<size_t>(n));
        if (!c)
            continue;
        const auto sev = c->getProblemSeverity();
        QVariantMap m;
        m["uid"] = c->getID();
        m["name"] = c->getName();
        m["version"] = c->getVersion();
        m["important"] = c->getID() == "net.minecraft";
        m["custom"] = c->isCustom();
        m["enabled"] = c->isEnabled();
        m["problem"] = sev == ProblemSeverity::Error ? tr("Error") : sev == ProblemSeverity::Warning ? tr("Warning") : QString();
        out << m;
    }
    return out;
}

QString OrbitalBridge::notes(const QString& id) const
{
    auto i = inst(id);
    return i ? i->notes() : QString();
}

void OrbitalBridge::setNotes(const QString& id, const QString& text)
{
    if (auto i = inst(id); i && i->notes() != text)
        i->setNotes(text);
}

// INI-backed settings can come back as text ("false", "512"); hand QML the setting's real type,
// or a stored "false" reads as true there
static QVariant typedSetting(const std::shared_ptr<Setting>& setting, QVariant v)
{
    if (!setting)
        return v;
    const QVariant d = setting->defValue();
    if (d.isValid() && v.isValid() && v.metaType() != d.metaType() && v.canConvert(d.metaType()))
        v.convert(d.metaType());
    return v;
}

QVariant OrbitalBridge::instanceSetting(const QString& id, const QString& key) const
{
    auto i = inst(id);
    if (!i || !i->settings()->contains(key))
        return {};
    return typedSetting(i->settings()->getSetting(key), i->settings()->get(key));
}

void OrbitalBridge::setInstanceSetting(const QString& id, const QString& key, const QVariant& value)
{
    auto i = inst(id);
    if (i && i->settings()->contains(key))
        i->settings()->set(key, value);
}

QVariant OrbitalBridge::globalSetting(const QString& key) const
{
    return APPLICATION->settings()->contains(key) ? APPLICATION->settings()->get(key) : QVariant();
}

void OrbitalBridge::setGlobalSetting(const QString& key, const QVariant& value)
{
    if (APPLICATION->settings()->contains(key))
        APPLICATION->settings()->set(key, value);
}

void OrbitalBridge::browseJava(const QString& id)
{
    auto i = inst(id);
    if (!i)
        return;
    const auto file = QFileDialog::getOpenFileName(m_window, tr("Choose a Java executable"), i->settings()->get("JavaPath").toString());
    if (file.isEmpty())
        return;
    i->settings()->set("OverrideJavaLocation", true);
    i->settings()->set("JavaPath", file);
}

QVariantList OrbitalBridge::accounts() const
{
    QVariantList out;
    auto list = APPLICATION->accounts();
    auto def = list->defaultAccount();
    for (int n = 0; n < list->count(); n++) {
        auto a = list->at(n);
        QVariantMap m;
        m["index"] = n;
        m["name"] = a->profileName().isEmpty() ? a->displayName() : a->profileName();
        m["type"] = a->typeString();
        const auto kind = a->accountType();
        m["typeLabel"] = kind == AccountType::Ely ? QStringLiteral("Ely.by") : kind == AccountType::Offline ? QStringLiteral("Offline") : QStringLiteral("Microsoft");
        // the launcher only keeps the skin it fetched; Ely.by accounts without one fall back to the skin server
        m["hasFace"] = !a->getFace(8, 8).isNull();
        m["remoteSkin"] = kind == AccountType::Ely && !a->profileName().isEmpty()
                              ? QString("https://skinsystem.ely.by/skins/%1.png").arg(a->profileName()) : QString();
        m["profileId"] = a->profileId();
        m["faceUrl"] = a->profileId().isEmpty() ? QString() : QString("image://orbital/face/%1").arg(a->profileId());
        m["isDefault"] = def && def == a;
        const auto st = a->accountState();
        m["valid"] = st != AccountState::Expired && st != AccountState::Errored && st != AccountState::Gone && st != AccountState::Disabled;
        out << m;
    }
    return out;
}

QVariantMap OrbitalBridge::defaultAccount() const
{
    const auto all = accounts();
    for (const auto& a : all)
        if (a.toMap()["isDefault"].toBool())
            return a.toMap();
    return {};
}

void OrbitalBridge::setDefaultAccount(int index)
{
    auto list = APPLICATION->accounts();
    if (index >= 0 && index < list->count())
        list->setDefaultAccount(list->at(index));
}

void OrbitalBridge::manageAccounts()
{
    APPLICATION->ShowGlobalSettings(m_window, "accounts");
}

void OrbitalBridge::manageSkins()
{
    // the skin manager is an in-window sheet now (default account, or the first one)
    const auto def = defaultAccount();
    emit sheetRequested("skins", QString(), QString::number(def.contains("index") ? def["index"].toInt() : 0));
}

QVariantList OrbitalBridge::news() const
{
    QVariantList out;
    if (!m_window->m_newsChecker)
        return out;
    for (const auto& e : m_window->m_newsChecker->getNewsEntries())
        out << QVariantMap{ { "title", e->title }, { "link", e->link }, { "content", e->content } };
    return out;
}

void OrbitalBridge::reloadNews()
{
    if (m_window->m_newsChecker)
        m_window->m_newsChecker->reloadNews();
}

void OrbitalBridge::openSettings(const QString& page)
{
    APPLICATION->ShowGlobalSettings(m_window, page);
}

void OrbitalBridge::openLauncherFolder(const QString& which)
{
    if (which == "root")
        m_window->on_actionViewLauncherRootFolder_triggered();
    else if (which == "instances")
        m_window->on_actionViewInstanceFolder_triggered();
    else if (which == "mods")
        m_window->on_actionViewCentralModsFolder_triggered();
    else if (which == "icons")
        m_window->on_actionViewIconsFolder_triggered();
    else if (which == "logs")
        m_window->on_actionViewLogsFolder_triggered();
    else if (which == "java")
        m_window->on_actionViewJavaFolder_triggered();
    else if (which == "skins")
        m_window->on_actionViewSkinsFolder_triggered();
    else if (which == "themes")
        m_window->on_actionViewWidgetThemeFolder_triggered();
    else if (which == "catpacks")
        m_window->on_actionViewCatPackFolder_triggered();
}

void OrbitalBridge::checkForUpdates()
{
    m_window->checkForUpdates();
}

void OrbitalBridge::about()
{
    emit sheetRequested("about", QString(), QString());
}

void OrbitalBridge::openHelp(const QString& which)
{
    if (which == "wiki")
        m_window->on_actionOpenWiki_triggered();
    else if (which == "discord")
        m_window->on_actionDISCORD_triggered();
    else if (which == "bug")
        m_window->on_actionReportBug_triggered();
}

void OrbitalBridge::clearMetadata()
{
    m_window->on_actionClearMetadata_triggered();
}

void OrbitalBridge::setClassicUi(bool classic)
{
    OrbitalPrefs::instance()->set("enabled", !classic);
    emit classicUiRequested(classic);
}

QString OrbitalBridge::formatDuration(qint64 seconds) const
{
    return Time::prettifyDuration(seconds, true);
}

QString OrbitalBridge::formatRelative(qint64 ms) const
{
    if (ms <= 0)
        return tr("Never");
    const auto then = QDateTime::fromMSecsSinceEpoch(ms);
    const auto now = QDateTime::currentDateTime();
    const qint64 secs = then.secsTo(now);
    if (secs < 90)
        return tr("Just now");
    if (secs < 3600)
        return secs < 120 ? tr("A minute ago") : tr("%1 minutes ago").arg(secs / 60);
    if (then.date() == now.date())
        return tr("Today");
    const auto days = then.date().daysTo(now.date());
    if (days == 1)
        return tr("Yesterday");
    if (days < 7)
        return tr("%1 days ago").arg(days);
    if (days < 30)
        return days < 14 ? tr("Last week") : tr("%1 weeks ago").arg(days / 7);
    if (days < 365)
        return days < 60 ? tr("Last month") : tr("%1 months ago").arg(days / 30);
    return QLocale().toString(then.date(), QLocale::ShortFormat);
}

void OrbitalBridge::dialogAnswered(int id, bool ok, const QString& value)
{
    auto it = m_dialogs.find(id);
    if (it == m_dialogs.end() || it->done)
        return;
    it->done = true;
    it->ok = ok;
    it->value = value;
}

bool OrbitalBridge::runDialog(const QString& mode, const QString& title, const QString& body, const QString& okText, bool danger, QString* value)
{
    const int id = m_nextDialog++;
    m_dialogs.insert(id, {});
    emit dialogRequested(id, mode, title, body, okText, danger, value ? *value : QString());
    QEventLoop loop;
    QTimer poll;
    connect(&poll, &QTimer::timeout, &loop, [&] {
        if (m_dialogs.value(id).done)
            loop.quit();
    });
    poll.start(30);
    loop.exec();
    const auto r = m_dialogs.take(id);
    if (value)
        *value = r.value;
    return r.ok;
}

bool OrbitalBridge::askConfirm(const QString& title, const QString& body, const QString& okText, bool danger)
{
    return runDialog("confirm", title, body, okText, danger, nullptr);
}

QString OrbitalBridge::askPrompt(const QString& title, const QString& label, const QString& value, const QString& okText, bool* accepted)
{
    QString v = value;
    const bool ok = runDialog("prompt", title, label, okText, false, &v);
    if (accepted)
        *accepted = ok;
    return ok ? v : QString();
}

QString OrbitalBridge::askChoice(const QString& title, const QString& body, const QList<QPair<QString, QString>>& options)
{
    QJsonArray arr;
    for (const auto& o : options)
        arr.append(QJsonArray{ o.first, o.second });
    QString v = QString::fromUtf8(QJsonDocument(arr).toJson(QJsonDocument::Compact));
    return runDialog("choose", title, body, QString(), false, &v) ? v : QString();
}

bool OrbitalBridge::askChecklist(const QString& title, const QString& body, const QVariantList& items, const QString& okText, QStringList* selected)
{
    QString v = QString::fromUtf8(QJsonDocument(QJsonArray::fromVariantList(items)).toJson(QJsonDocument::Compact));
    const bool ok = runDialog("checklist", title, body, okText, false, &v);
    if (ok && selected) {
        selected->clear();
        for (const auto& k : QJsonDocument::fromJson(v.toUtf8()).array())
            selected->append(k.toString());
    }
    return ok;
}

bool OrbitalBridge::askBlockedMods(const QString& title, const QString& body, QList<BlockedMod>& mods, const QString& hashType)
{
    m_blocked = new OrbitalBlockedMods(mods, hashType, this);
    connect(m_blocked, &OrbitalBlockedMods::changed, this, &OrbitalBridge::blockedChanged);
    QString v;
    const bool ok = runDialog("blocked", title, body, QString(), false, &v);
    delete m_blocked;
    m_blocked = nullptr;
    return ok;
}

QVariantMap OrbitalBridge::blockedState() const { return m_blocked ? m_blocked->state() : QVariantMap{}; }
void OrbitalBridge::blockedStart() { if (m_blocked) m_blocked->start(); }
void OrbitalBridge::blockedOpen(int index) { if (m_blocked) m_blocked->openOne(index); }
void OrbitalBridge::blockedOpenMissing() { if (m_blocked) m_blocked->openAll(true); }
void OrbitalBridge::blockedAddFolder()
{
    if (m_blocked)
        m_blocked->addFolder(QFileDialog::getExistingDirectory(m_window, tr("Select the folder where you downloaded the mods"),
                                                               QStandardPaths::writableLocation(QStandardPaths::DownloadLocation), QFileDialog::ShowDirsOnly));
}
void OrbitalBridge::blockedAddFile()
{
    if (!m_blocked)
        return;
    for (const auto& f : QFileDialog::getOpenFileNames(m_window, tr("Pick the downloaded files")))
        m_blocked->addFile(f);
}

bool OrbitalBridge::waitForTask(Task* task, const QString& title)
{
    if (!task)
        return false;
    if (task->isFinished())
        return task->wasSuccessful();
    QEventLoop loop;
    connect(task, &Task::finished, &loop, &QEventLoop::quit);
    m_tasks->watch(task, title);   // shows in the task pill; the caller keeps ownership
    loop.exec();
    return task->wasSuccessful();
}
