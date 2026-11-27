// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalDialogs.h"

#include <QApplication>
#include <QDir>
#include <QFileDialog>
#include <QFileInfo>
#include <QPointer>

#include <algorithm>
#include <memory>

#include "Application.h"
#include "BuildConfig.h"
#include "DesktopServices.h"
#include "FileIgnoreProxy.h"
#include "FileSystem.h"
#include "InstanceCopyPrefs.h"
#include "InstanceCopyTask.h"
#include "InstanceList.h"
#include "MMCZip.h"
#include "Markdown.h"
#include "OrbitalBridge.h"
#include "OrbitalTasks.h"
#include "StringUtils.h"
#include "archive/ExportToZipTask.h"
#include "icons/IconList.h"
#include "icons/IconUtils.h"
#include "java/download/ArchiveDownloadTask.h"
#include "java/download/ManifestDownloadTask.h"
#include "java/download/SymlinkTask.h"
#include "java/JavaMetadata.h"
#include "meta/Index.h"
#include "minecraft/MinecraftInstance.h"
#include "minecraft/PackProfile.h"
#include "minecraft/ShortcutUtils.h"
#include "minecraft/WorldList.h"
#include "minecraft/auth/AccountList.h"
#include "modplatform/flame/FlamePackExportTask.h"
#include "modplatform/modrinth/ModrinthPackExportTask.h"
#include "tasks/SequentialTask.h"
#include "ui/MainWindow.h"
#include "ui/java/VersionList.h"

void SaveIcon(BaseInstance* m_instance);   // ExportInstanceDialog.cpp: puts a custom icon next to the instance files

static QVariantList pairOf(const QVariant& a, const QVariant& b)
{
    QVariantList l;
    l << a << b;
    return l;
}

OrbitalDialogs::OrbitalDialogs(OrbitalBridge* bridge, MainWindow* window, QObject* parent)
    : QObject(parent), m_bridge(bridge), m_window(window), m_tasks(bridge->tasks())
{
    connect(APPLICATION->icons(), &IconList::iconUpdated, this, &OrbitalDialogs::iconsChanged);
}

BaseInstance* OrbitalDialogs::inst(const QString& id) const
{
    return APPLICATION->instances()->getInstanceById(id);
}

void OrbitalDialogs::toast(const QString& text, bool error) const
{
    emit m_bridge->toast(text, error);
}

// ------------------------------------------------------------------------------------------------
// icons

QVariantList OrbitalDialogs::icons() const
{
    QVariantList out;
    auto list = APPLICATION->icons();
    for (int i = 0; i < list->rowCount(); i++) {
        const auto idx = list->index(i);
        const auto key = list->data(idx, Qt::UserRole).toString();
        const MMCIcon* icon = list->icon(key);
        if (!icon)
            continue;
        const bool builtin = icon->isBuiltIn();
        const QString& name = icon->name();
        QString cat = "custom";
        if (builtin)
            cat = name.endsWith("_legacy", Qt::CaseInsensitive) ? "legacy" : "modern";
        else if (name.startsWith("curseforge_", Qt::CaseInsensitive) || name.startsWith("modrinth_", Qt::CaseInsensitive) ||
                 name.startsWith("ftb_", Qt::CaseInsensitive) || name.startsWith("technic_", Qt::CaseInsensitive) ||
                 name.startsWith("atl_", Qt::CaseInsensitive))
            cat = "modpacks";
        out << QVariantMap{ { "key", key },
                            { "name", list->data(idx, Qt::DisplayRole).toString() },
                            { "cat", cat },
                            { "removable", list->iconFileExists(key) } };
    }
    return out;
}

void OrbitalDialogs::addIcons()
{
    const auto files = QFileDialog::getOpenFileNames(m_window, tr("Select Icons"), QString(), tr("Icons %1").arg(IconUtils::getIconFilter()));
    if (!files.isEmpty())
        APPLICATION->icons()->installIcons(files);
}

bool OrbitalDialogs::removeIcon(const QString& key)
{
    if (!APPLICATION->icons()->iconFileExists(key))
        return false;
    if (APPLICATION->icons()->trashIcon(key))
        return true;
    return APPLICATION->icons()->deleteIcon(key);
}

void OrbitalDialogs::openIconFolder(const QString& key)
{
    DesktopServices::openPath(APPLICATION->icons()->iconDirectory(key), true);
}

// ------------------------------------------------------------------------------------------------
// export

namespace {
std::shared_ptr<FileIgnoreProxy> makeProxy(BaseInstance* instance, bool pack)
{
    auto proxy = std::make_shared<FileIgnoreProxy>(instance->instanceRoot(), nullptr);
    const auto prefix = QDir(instance->instanceRoot()).relativeFilePath(instance->gameRoot());
    for (auto path : { "logs", "crash-reports", ".cache", ".fabric", ".quilt" })
        proxy->ignoreFilesWithPath().insert(FS::PathCombine(prefix, path));
    proxy->ignoreFilesWithName().append({ ".DS_Store", "thumbs.db", "Thumbs.db" });
    if (pack) {
        proxy->ignoreFilesWithSuffix().append(".pw.toml");
        if (auto mc = dynamic_cast<MinecraftInstance*>(instance)) {
            const QDir root(instance->instanceRoot());
            for (auto model : mc->resourceLists()) {
                if (!model || !model->indexDir().exists() || model->dir() == model->indexDir())
                    continue;
                proxy->ignoreFilesWithPath().insert(root.relativeFilePath(model->indexDir().absolutePath()));
            }
        }
    }
    proxy->loadBlockedPathsFromFile(FS::PathCombine(instance->instanceRoot(), ".packignore"));
    return proxy;
}
}  // namespace

QVariantMap OrbitalDialogs::exportInfo(const QString& id, const QString& format) const
{
    auto instance = inst(id);
    if (!instance)
        return { { "ok", false }, { "error", tr("That instance is gone.") } };
    const bool pack = format != "zip";
    auto mc = dynamic_cast<MinecraftInstance*>(instance);
    if (pack && !mc)
        return { { "ok", false }, { "error", tr("This instance can't be exported as a modpack.") } };
    if (format == "flame") {
        if (auto cmp = mc->getPackProfile()->getComponent("net.minecraft");
            cmp && cmp->getVersionFile() && cmp->getVersionFile()->type == "snapshot")
            return { { "ok", false }, { "error", tr("Snapshots are currently not supported by CurseForge modpacks.") } };
    }

    QVariantMap m{ { "ok", true }, { "name", instance->name() } };
    auto s = instance->settings();
    m["pack"] = pack;
    m["savedName"] = s->get("ExportName").toString();
    m["version"] = s->get("ExportVersion").toString();
    m["optional"] = s->get("ExportOptionalFiles").toBool();
    m["summary"] = s->get("ExportSummary").toString();
    m["author"] = s->get("ExportAuthor").toString();
    const int ram = s->get("ExportRecommendedRAM").toInt();
    m["ram"] = ram;
    m["defaultRam"] = qMin(s->get("MaxMemAlloc").toInt(), 1024 * 12);

    auto proxy = makeProxy(instance, pack);
    const QDir root(instance->instanceRoot());
    // packs: the game folder's contents. zip: the instance folder, with the game folder opened up one level
    QList<QDir> dirs{ QDir(pack ? instance->gameRoot() : instance->instanceRoot()) };
    QVariantList entries;
    QStringList covered;
    for (int d = 0; d < dirs.size(); d++) {
        const auto infos = dirs[d].entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden, QDir::DirsFirst | QDir::IgnoreCase | QDir::Name);
        for (const auto& fi : infos) {
            const auto rel = root.relativeFilePath(fi.absoluteFilePath());
            const bool blocked = proxy->blockedPaths().covers(rel);
            if (proxy->filterFile(fi) && !blocked)
                continue;   // always left out (logs, caches, ...)
            if (!pack && d == 0 && fi.isDir() && fi.absoluteFilePath() == QFileInfo(instance->gameRoot()).absoluteFilePath() &&
                fi.absoluteFilePath() != QFileInfo(instance->instanceRoot()).absoluteFilePath()) {
                dirs << QDir(fi.absoluteFilePath());
                continue;
            }
            entries << QVariantMap{ { "path", rel }, { "name", fi.fileName() }, { "dir", fi.isDir() }, { "checked", !blocked } };
            covered << rel;
        }
    }
    m["entries"] = entries;

    // blocked paths that are deeper than the checklist (or outside it) stay editable as text
    QStringList extra;
    for (const auto& b : proxy->blockedPaths().toStringList()) {
        bool top = false;
        for (const auto& c : covered)
            if (b == c) { top = true; break; }
        if (!top)
            extra << b;
    }
    m["extra"] = extra.join('\n');
    return m;
}

bool OrbitalDialogs::startExport(const QString& id, const QString& format, const QVariantMap& opts)
{
    auto instance = inst(id);
    if (!instance)
        return false;
    const bool pack = format != "zip";
    auto mc = dynamic_cast<MinecraftInstance*>(instance);
    if (pack && !mc)
        return false;

    QStringList blocked = opts.value("excluded").toStringList();
    for (const auto& line : opts.value("extra").toString().split('\n', Qt::SkipEmptyParts)) {
        const auto t = line.trimmed();
        if (!t.isEmpty() && !blocked.contains(t))
            blocked << t;
    }
    auto proxy = makeProxy(instance, pack);
    proxy->setBlockedPaths(blocked);
    proxy->saveBlockedPathsToFile(FS::PathCombine(instance->instanceRoot(), ".packignore"));

    const QString version = opts.value("version").toString();
    const bool optional = opts.value("optional").toBool();
    const QString summary = opts.value("summary").toString();
    const QString author = opts.value("author").toString();
    const int ram = opts.value("ram").toInt();
    const QString typedName = opts.value("name").toString();
    if (pack) {
        auto s = instance->settings();
        s->set("ExportName", typedName);
        s->set("ExportVersion", version);
        s->set("ExportOptionalFiles", optional);
        if (format == "mrpack")
            s->set("ExportSummary", summary);
        else {
            s->set("ExportAuthor", author);
            if (ram > 0)
                s->set("ExportRecommendedRAM", ram);
            else
                s->reset("ExportRecommendedRAM");
        }
        if (format == "mrpack" && version.isEmpty()) {
            toast(tr("A version is required for a Modrinth pack."), true);
            return false;
        }
    }

    const QString name = typedName.isEmpty() ? instance->name() : typedName;
    const QString filename = FS::RemoveInvalidFilenameChars(name);
    QString output;
    if (format == "mrpack") {
        output = QFileDialog::getSaveFileName(m_window, tr("Export %1").arg(name), FS::PathCombine(QDir::homePath(), filename + ".mrpack"),
                                              tr("Modrinth pack") + " (*.mrpack *.zip)");
        if (!output.isEmpty() && !(output.endsWith(".zip") || output.endsWith(".mrpack")))
            output.append(".mrpack");
    } else {
        output = QFileDialog::getSaveFileName(m_window, tr("Export %1").arg(name), FS::PathCombine(QDir::homePath(), filename + ".zip"),
                                              (format == "flame" ? tr("CurseForge pack") : tr("Zip")) + " (*.zip)");
        if (!output.isEmpty() && !output.endsWith(".zip"))
            output.append(".zip");
    }
    if (output.isEmpty())
        return false;

    const auto filter = [proxy](const QFileInfo& fi) { return proxy->filterFile(fi); };
    const auto title = tr("Exporting %1").arg(name);
    auto done = [this, output](bool ok, const QString&) {
        if (ok)
            toast(tr("Exported to %1").arg(QFileInfo(output).fileName()), false);
    };

    if (format == "mrpack") {
        m_tasks->run(new ModrinthPackExportTask(name, version, summary, optional, mc, output, filter), title, done);
    } else if (format == "flame") {
        FlamePackExportOptions o{};
        o.name = name;
        o.version = version;
        o.author = author;
        o.optionalFiles = optional;
        o.instance = mc;
        o.output = output;
        o.filter = filter;
        o.recommendedRAM = ram > 0 ? ram : 0;
        m_tasks->run(new FlamePackExportTask(std::move(o)), title, done);
    } else {
        SaveIcon(instance);
        QFileInfoList files;
        if (!MMCZip::collectFileListRecursively(instance->instanceRoot(), nullptr, &files, filter)) {
            toast(tr("Unable to export instance"), true);
            return false;
        }
        m_tasks->run(makeShared<MMCZip::ExportToZipTask>(output, instance->instanceRoot(), files, "", true), title, done);
    }
    return true;
}

// ------------------------------------------------------------------------------------------------
// shortcut

QVariantMap OrbitalDialogs::copyInfo(const QString& id) const
{
    auto instance = inst(id);
    if (!instance)
        return { { "ok", false } };
    const auto fs = FS::statFS(instance->instanceRoot()).fsType;
    QVariantList groups;
    groups.push_back(QVariant::fromValue(pairOf("", tr("No group"))));
    for (const auto& g : APPLICATION->instances()->getGroups())
        groups.push_back(QVariant::fromValue(pairOf(g, g)));
    return { { "ok", true },
             { "name", tr("%1 (copy)").arg(instance->name()) },
             { "group", APPLICATION->instances()->getInstanceGroup(id) },
             { "groups", groups },
             { "iconKey", instance->iconKey() },
             { "cloneSupported", FS::canCloneOnFS(fs) },
             { "linkSupported", FS::canLinkOnFS(fs) },
#ifdef Q_OS_WIN
             { "symNote", true }
#else
             { "symNote", false }
#endif
    };
}

bool OrbitalDialogs::copyInstance(const QString& id, const QVariantMap& o)
{
    auto instance = inst(id);
    const auto name = o.value("name").toString().trimmed();
    if (!instance || name.isEmpty())
        return false;
    InstanceCopyPrefs prefs;
    prefs.enableCopySaves(o.value("saves", true).toBool());
    prefs.enableKeepPlaytime(o.value("playtime", true).toBool());
    prefs.enableCopyGameOptions(o.value("options", true).toBool());
    prefs.enableCopyResourcePacks(o.value("resourcepacks", true).toBool());
    prefs.enableCopyShaderPacks(o.value("shaders", true).toBool());
    prefs.enableCopyServers(o.value("servers", true).toBool());
    prefs.enableCopyMods(o.value("mods", true).toBool());
    prefs.enableCopyScreenshots(o.value("screenshots", true).toBool());
    const auto link = o.value("link").toString();
    prefs.enableUseClone(link == "clone");
    prefs.enableUseHardLinks(link == "hard");
    prefs.enableUseSymLinks(link == "sym");
    prefs.enableLinkRecursively(link == "sym" && o.value("recursive").toBool());
    prefs.enableDontLinkSaves((link == "hard" || link == "sym") && o.value("dontLinkSaves").toBool());

    auto task = new InstanceCopyTask(instance, prefs);
    task->setName(name);
    task->setGroup(o.value("group").toString());
    task->setIcon(o.value("icon").toString().isEmpty() ? instance->iconKey() : o.value("icon").toString());
    m_tasks->run(APPLICATION->instances()->wrapInstanceTask(task), tr("Copying %1").arg(instance->name()));
    return true;
}

QVariantMap OrbitalDialogs::shortcutInfo(const QString& id) const
{
    auto instance = inst(id);
    if (!instance)
        return { { "ok", false } };
    QVariantMap m{ { "ok", true }, { "name", instance->name() }, { "iconKey", instance->iconKey() } };

    QVariantList targets;
    if (!DesktopServices::isFlatpak()) {
        if (!FS::getDesktopDir().isEmpty())
            targets.push_back(QVariant::fromValue(pairOf("desktop", tr("Desktop"))));
        if (!FS::getApplicationsDir().isEmpty())
            targets.push_back(QVariant::fromValue(pairOf("applications", tr("Applications menu"))));
    }
    targets.push_back(QVariant::fromValue(pairOf("other", tr("Somewhere else…"))));
    m["targets"] = targets;

    QVariantList worlds;
    bool quick = false;
    if (auto mc = dynamic_cast<MinecraftInstance*>(instance)) {
        quick = mc->traits().contains("feature:is_quick_play_singleplayer");
        if (quick) {
            auto list = mc->worldList();
            list->update();
            for (const auto& w : list->allWorlds())
                worlds.push_back(QVariant::fromValue(pairOf(w.name(), tr("%1 [%2]").arg(w.name(), w.gameType().toTranslatedString()))));
        }
    }
    m["worlds"] = worlds;
    m["worldsSupported"] = quick && !worlds.isEmpty();

    QVariantList accounts;
    auto list = APPLICATION->accounts();
    for (int i = 0; i < list->count(); i++) {
        auto a = list->at(i);
        accounts.push_back(QVariant::fromValue(pairOf(a->profileName(), a->isInUse() ? tr("%1 (in use)").arg(a->profileName()) : a->profileName())));
    }
    m["accounts"] = accounts;
    m["defaultAccount"] = list->defaultAccount() ? list->defaultAccount()->profileName() : QString();
    return m;
}

bool OrbitalDialogs::createShortcut(const QString& id, const QVariantMap& opts)
{
    auto instance = inst(id);
    if (!instance)
        return false;
    const auto kind = opts.value("kind").toString();
    QString targetString = tr("instance");
    QStringList extra;
    QString suffix;
    if (kind == "world" && !opts.value("world").toString().isEmpty()) {
        targetString = tr("world");
        extra = { "--world", opts.value("world").toString() };
        suffix = tr(" - %1").arg(opts.value("world").toString());
    } else if (kind == "server" && !opts.value("server").toString().isEmpty()) {
        targetString = tr("server");
        extra = { "--server", opts.value("server").toString() };
        suffix = tr(" - Server %1").arg(opts.value("server").toString());
    }
    if (!opts.value("account").toString().isEmpty())
        extra.append({ "--profile", opts.value("account").toString() });

    auto name = opts.value("name").toString().trimmed();
    if (name.isEmpty())
        name = instance->name() + suffix;

    const auto t = opts.value("target").toString();
    const auto target = t == "desktop" ? ShortcutTarget::Desktop : t == "applications" ? ShortcutTarget::Applications : ShortcutTarget::Other;
    QPointer<OrbitalBridge> bridge(m_bridge);
    ShortcutUtils::Shortcut args{ instance, name, targetString, nullptr, extra, opts.value("icon").toString(), target };
    args.notify = [bridge](const QString& text, bool error) {
        if (bridge)
            emit bridge->toast(text, error);
    };
    if (target == ShortcutTarget::Desktop)
        return ShortcutUtils::createInstanceShortcutOnDesktop(args);
    if (target == ShortcutTarget::Applications)
        return ShortcutUtils::createInstanceShortcutInApplications(args);
    return ShortcutUtils::createInstanceShortcutInOther(args);
}

// ------------------------------------------------------------------------------------------------
// Java downloader

QVariantList OrbitalDialogs::javaVendors() const
{
    return { pairOf("net.minecraft.java", tr("Mojang")), pairOf("net.adoptium.java", tr("Adoptium")),
             pairOf("com.azul.java", tr("Azul Zulu")), pairOf("com.ibm.java", tr("IBM Semeru")) };
}

namespace {
QString javaLabel(QString major)
{
    return major.startsWith("java") ? "Java " + major.mid(4) : major;
}
}  // namespace

void OrbitalDialogs::loadJavaMajors(const QString& vendor, bool force)
{
    auto list = APPLICATION->metadataIndex()->get(vendor);
    if (!list) {
        emit javaMajorsLoaded(vendor, {}, tr("This vendor isn't available."));
        return;
    }
    QPointer<OrbitalDialogs> self(this);
    auto finish = [self, vendor, list](bool ok) {
        if (!self)
            return;
        QVariantList out;
        QStringList recommended;
        if (auto mojang = APPLICATION->metadataIndex()->get("net.minecraft.java"); mojang && mojang->isLoaded())
            for (auto v : mojang->versions())
                recommended << v->version();
        auto versions = list->versions();
        std::sort(versions.begin(), versions.end(), [](const Meta::Version::Ptr& a, const Meta::Version::Ptr& b) {
            return a->version().mid(4).toInt() > b->version().mid(4).toInt();
        });
        for (auto v : versions)
            out << QVariantMap{ { "id", v->version() }, { "label", javaLabel(v->version()) }, { "recommended", recommended.contains(v->version()) } };
        emit self->javaMajorsLoaded(vendor, out, ok || !out.isEmpty() ? QString() : tr("Couldn't load the Java version lists."));
    };
    if (!force && list->isLoaded()) {
        // make sure Mojang's list (for the "recommended" flag) is there too
        finish(true);
        return;
    }
    auto task = list->getLoadTask(force);
    if (!task) {
        finish(true);
        return;
    }
    connect(task.get(), &Task::finished, this, [task, finish] { finish(task->wasSuccessful()); });
    if (!task->isRunning())
        task->start();
}

void OrbitalDialogs::loadJavaBuilds(const QString& vendor, const QString& major, bool force)
{
    auto list = APPLICATION->metadataIndex()->get(vendor);
    auto version = list ? list->getVersion(major) : nullptr;
    if (!version) {
        emit javaBuildsLoaded(vendor, major, {}, tr("No builds for that version."));
        return;
    }
    auto builds = new Java::VersionList(version, this);
    QPointer<OrbitalDialogs> self(this);
    auto finish = [self, vendor, major, version, builds](bool ok) {
        if (!self) {
            builds->deleteLater();
            return;
        }
        builds->sortVersions();
        self->m_builds.clear();
        self->m_buildsFor = version;
        QVariantList out;
        for (int i = 0; i < builds->count(); i++) {
            auto meta = std::dynamic_pointer_cast<Java::Metadata>(builds->at(i));
            if (!meta)
                continue;
            out << QVariantMap{ { "index", self->m_builds.size() },
                                { "name", meta->name() },
                                { "type", meta->packageType },
                                { "vendor", meta->vendor },
                                { "version", meta->version.toString() },
                                { "time", meta->releaseTime.toString("yyyy-MM-dd") } };
            self->m_builds << meta;
        }
        builds->deleteLater();
        emit self->javaBuildsLoaded(vendor, major, out, ok || !out.isEmpty() ? QString() : tr("Couldn't load the Java build list."));
    };
    if (!force && builds->isLoaded()) {
        finish(true);
        return;
    }
    auto task = builds->getLoadTask(force);
    if (!task) {
        finish(true);
        return;
    }
    connect(task.get(), &Task::finished, this, [task, finish] { finish(task->wasSuccessful()); });
    if (!task->isRunning())
        task->start();
}

bool OrbitalDialogs::installJava(const QString&, const QString&, int build)
{
    if (build < 0 || build >= m_builds.size())
        return false;
    auto meta = m_builds.at(build);
    const auto finalPath = FS::PathCombine(APPLICATION->javaPath(), meta->m_name);
    Task::Ptr task;
    switch (meta->downloadType) {
        case Java::DownloadType::Manifest:
            task = makeShared<Java::ManifestDownloadTask>(meta->url, finalPath, meta->checksumType, meta->checksumHash);
            break;
        case Java::DownloadType::Archive:
            task = makeShared<Java::ArchiveDownloadTask>(meta->url, finalPath, meta->checksumType, meta->checksumHash);
            break;
        case Java::DownloadType::Unknown:
            toast(tr("Could not determine Java download type!"), true);
            return false;
    }
#if defined(Q_OS_MACOS)
    auto seq = makeShared<SequentialTask>(tr("Install Java"));
    seq->addTask(task);
    seq->addTask(makeShared<Java::SymlinkTask>(finalPath));
    task = seq;
#endif
    QPointer<OrbitalDialogs> self(this);
    m_tasks->run(task, tr("Installing Java %1").arg(meta->name()), [self, finalPath](bool ok, const QString&) {
        if (!ok)
            FS::deletePath(finalPath);   // don't leave a half-written runtime behind
        if (self && ok)
            emit self->javaInstalled();
    });
    return true;
}

// ------------------------------------------------------------------------------------------------
// about

QVariantMap OrbitalDialogs::aboutInfo() const
{
    QVariantMap m;
    m["name"] = BuildConfig.LAUNCHER_DISPLAYNAME;
    m["version"] = BuildConfig.printableVersionString();
    m["platform"] = BuildConfig.BUILD_PLATFORM;
    m["commit"] = BuildConfig.GIT_COMMIT;
    m["buildDate"] = BuildConfig.BUILD_DATE;
    m["channel"] = BuildConfig.VERSION_CHANNEL;
    m["url"] = BuildConfig.LAUNCHER_GIT;
    m["copyright"] = BuildConfig.LAUNCHER_COPYRIGHT;

    QFile credits(":/documents/credits.html");
    if (credits.open(QIODevice::ReadOnly)) {
        const QString text = QString::fromUtf8(credits.readAll());
        m["credits"] = StringUtils::htmlListPatch(text.arg(tr("Prism Launcher Developers"), tr("MultiMC Developers"), tr("With special thanks to"),
                                                           tr("%1 Developers").arg(BuildConfig.LAUNCHER_DISPLAYNAME)));
    }
    QFile license(":/documents/COPYING.md");
    if (license.open(QIODevice::ReadOnly))
        m["license"] = StringUtils::htmlListPatch(markdownToHTML(license.readAll()));
    return m;
}
