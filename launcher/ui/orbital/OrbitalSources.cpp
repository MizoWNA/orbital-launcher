// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalSources.h"

#include <QDir>
#include <QFileDialog>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>
#include <algorithm>

#include "Application.h"
#include "BuildConfig.h"
#include "FileSystem.h"
#include "InstanceImportTask.h"
#include "InstanceList.h"
#include "Markdown.h"
#include "OrbitalTasks.h"
#include "icons/IconList.h"
#include "meta/Index.h"
#include "meta/VersionList.h"
#include "minecraft/VanillaInstanceCreationTask.h"
#include "modplatform/ftb/FTBPackInstallTask.h"
#include "modplatform/import_ftb/PackInstallTask.h"
#include "modplatform/technic/SingleZipPackInstallTask.h"
#include "modplatform/technic/SolderPackInstallTask.h"
#include "modplatform/technic/SolderPackManifest.h"
#include "net/ApiDownload.h"
#include "net/Download.h"
#include "settings/SettingsObject.h"
#include "ui/MainWindow.h"
#include "ui/pages/modplatform/atlauncher/AtlListModel.h"
#include "ui/pages/modplatform/atlauncher/AtlOptionalModDialog.h"
#include "ui/pages/modplatform/ftb/FtbListModel.h"
#include "ui/pages/modplatform/import_ftb/ListModel.h"
#include "ui/pages/modplatform/technic/TechnicModel.h"

// Answers the ATL installer's blocking questions through the Discover UI.
class AtlSupport : public ATLauncher::UserInteractionSupport {
   public:
    explicit AtlSupport(OrbitalSources* owner) : m_owner(owner) {}
    std::optional<QList<QString>> chooseOptionalMods(const ATLauncher::PackVersion& version, QList<ATLauncher::VersionMod> mods) override
    {
        return m_owner->askOptionalMods(version, mods);
    }
    QString chooseVersion(Meta::VersionList::Ptr vlist, QString minecraftVersion) override
    {
        vlist->waitToLoad();
        Meta::Version::Ptr pick;
        for (const auto& v : vlist->versions()) {
            if (!minecraftVersion.isEmpty()) {
                const auto& reqs = v->requiredSet();
                auto it = std::find_if(reqs.begin(), reqs.end(), [](const Meta::Require& r) { return r.uid == "net.minecraft"; });
                if (it == reqs.end() || it->equalsVersion != minecraftVersion)
                    continue;
            }
            if (!pick)
                pick = v;
            if (v->isRecommended()) {
                pick = v;
                break;
            }
        }
        return pick ? pick->descriptor() : QString();
    }
    void displayMessage(QString message) override { emit m_owner->message(message, false); }

   private:
    OrbitalSources* m_owner;
};

namespace {
QString stripHtml(QString s)
{
    s.replace(QRegularExpression("<br\\s*/?>", QRegularExpression::CaseInsensitiveOption), " ");
    s.remove(QRegularExpression("<[^>]*>"));
    return s.simplified();
}

QString loaderUid(const QString& loader)
{
    if (loader == "forge")
        return "net.minecraftforge";
    if (loader == "neoforge")
        return "net.neoforged";
    if (loader == "fabric")
        return "net.fabricmc.fabric-loader";
    if (loader == "quilt")
        return "org.quiltmc.quilt-loader";
    if (loader == "liteloader")
        return "com.mumfrey.liteloader";
    return {};
}

QVariantMap versionMap(int index, const QString& name, const QString& mc = {})
{
    return { { "index", index },
             { "name", name },
             { "number", name },
             { "type", "release" },
             { "date", "" },
             { "mcVersions", mc.isEmpty() ? QStringList() : QStringList{ mc } },
             { "loaders", QStringList() },
             { "fileName", "" },
             { "display", name },
             { "changelog", "" },
             { "downloadable", true } };
}
}  // namespace

OrbitalSources::OrbitalSources(OrbitalTasks* tasks, QWidget* dialogParent, QObject* parent)
    : QObject(parent), m_tasks(tasks), m_dialogParent(dialogParent)
{
    m_rebuildTimer.setSingleShot(true);
    m_rebuildTimer.setInterval(150);
    connect(&m_rebuildTimer, &QTimer::timeout, this, &OrbitalSources::rebuild);
}

OrbitalSources::~OrbitalSources() = default;

QString OrbitalSources::lastGroup() const
{
    return APPLICATION->settings()->get("LastUsedGroupForNewInstance").toString();
}

void OrbitalSources::rememberGroup(const QString& group)
{
    APPLICATION->settings()->set("LastUsedGroupForNewInstance", group);
}

void OrbitalSources::keepJob(Task::Ptr job)
{
    m_jobs.append(job);
    auto raw = job.get();
    connect(raw, &Task::finished, this, [this, raw] {
        for (int i = 0; i < m_jobs.size(); i++)
            if (m_jobs[i].get() == raw) {
                m_jobs.takeAt(i)->deleteLater();
                break;
            }
    });
    job->start();
}

QVariantList OrbitalSources::sortMethods(const QString& source) const
{
    if (source == "atl")
        return { QVariantMap{ { "index", 0 }, { "label", "Popular" } }, QVariantMap{ { "index", 1 }, { "label", "Name" } } };
    if (source == "ftb")
        return { QVariantMap{ { "index", 0 }, { "label", "Installs" } }, QVariantMap{ { "index", 1 }, { "label", "Plays" } },
                 QVariantMap{ { "index", 2 }, { "label", "Last updated" } }, QVariantMap{ { "index", 3 }, { "label", "Name" } } };
    return {};
}

void OrbitalSources::ensureModels()
{
    auto watch = [this](QAbstractItemModel* m) {
        connect(m, &QAbstractItemModel::rowsInserted, this, [this] { m_rebuildTimer.start(); });
        connect(m, &QAbstractItemModel::modelReset, this, [this] { m_rebuildTimer.start(); });
    };
    if (!m_atl) {
        m_atl = new Atl::ListModel(this);
        watch(m_atl);
    }
    if (!m_ftb) {
        m_ftb = new Ftb::ListModel(this);
        watch(m_ftb);
    }
    if (!m_technic) {
        m_technic = new Technic::ListModel(this);
        watch(m_technic);
    }
    if (!m_ftbApp) {
        m_ftbApp = new FTBImportAPP::ListModel(this);
        watch(m_ftbApp);
    }
}

void OrbitalSources::search(const QString& query, const QString&, const QString& source, int sortIndex, const QString&)
{
    ensureModels();
    m_query = query.trimmed();
    m_source = source;
    m_sort = sortIndex;
    m_error.clear();
    if (source == "atl" && !m_atlRequested) {
        m_atlRequested = true;
        m_atl->request();
    } else if (source == "ftb" && !m_ftbRequested) {
        m_ftbRequested = true;
        m_ftb->request();
    } else if (source == "ftbapp" && !m_ftbAppRequested) {
        m_ftbAppRequested = true;
        m_ftbApp->update();
    } else if (source == "technic") {
        m_technic->searchWithTerm(m_query);
    }
    m_loading = (source == "atl" && m_atl->rowCount({}) == 0) || (source == "ftb" && m_ftb->rowCount({}) == 0) ||
                (source == "technic" && m_technic->rowCount({}) == 0);
    rebuild();
    // the list models give no completion signal; stop showing the spinner if nothing arrives
    if (m_loading)
        QTimer::singleShot(8000, this, [this] {
            if (m_loading) {
                m_loading = false;
                emit resultsChanged();
            }
        });
}

void OrbitalSources::rebuild()
{
    QVariantList out;
    const auto matches = [this](const QString& name) { return m_query.isEmpty() || name.contains(m_query, Qt::CaseInsensitive); };
    if (m_source == "atl" && m_atl) {
        QList<ATLauncher::IndexedPack> packs;
        for (int i = 0; i < m_atl->rowCount({}); i++)
            packs << m_atl->data(m_atl->index(i), Qt::UserRole).value<ATLauncher::IndexedPack>();
        if (m_sort == 1)
            std::sort(packs.begin(), packs.end(), [](const auto& a, const auto& b) { return a.name.compare(b.name, Qt::CaseInsensitive) < 0; });
        else
            std::sort(packs.begin(), packs.end(), [](const auto& a, const auto& b) { return a.position < b.position; });
        for (const auto& p : packs) {
            if (!matches(p.name))
                continue;
            const auto id = p.safeName;
            out << QVariantMap{ { "key", "atl:" + id },
                                { "provider", "atl" },
                                { "id", id },
                                { "slug", id },
                                { "name", p.name },
                                { "description", stripHtml(p.description) },
                                { "author", "ATLauncher" },
                                { "iconUrl", QString(BuildConfig.ATL_DOWNLOAD_SERVER_URL + "launcher/images/%1").arg(p.safeName) },
                                { "website", "" },
                                { "kind", "modpack" } };
        }
    } else if (m_source == "ftb" && m_ftb) {
        QList<FTB::Modpack> packs;
        for (int i = 0; i < m_ftb->rowCount({}); i++)
            packs << m_ftb->data(m_ftb->index(i), Qt::UserRole).value<FTB::Modpack>();
        std::sort(packs.begin(), packs.end(), [this](const auto& a, const auto& b) {
            switch (m_sort) {
                case 1:
                    return a.plays > b.plays;
                case 2:
                    return a.updated > b.updated;
                case 3:
                    return a.name.compare(b.name, Qt::CaseInsensitive) < 0;
                default:
                    return a.installs > b.installs;
            }
        });
        for (const auto& p : packs) {
            if (!matches(p.name))
                continue;
            QString icon;
            for (const auto& a : p.art)
                if (a.type == "square")
                    icon = a.url;
            QString cover;
            for (const auto& a : p.art)
                if (a.type == "splash")
                    cover = a.url;
            if (cover.isEmpty())
                for (const auto& a : p.art)
                    if (a.type != "square" && a.type != "logo" && cover.isEmpty())
                        cover = a.url;
            QStringList authors;
            for (const auto& a : p.authors)
                authors << a.name;
            out << QVariantMap{ { "coverUrl", cover }, { "coverThumb", cover }, { "key", "ftb:" + QString::number(p.id) },
                                { "provider", "ftb" },
                                { "id", QString::number(p.id) },
                                { "slug", p.safeName },
                                { "name", p.name },
                                { "description", p.synopsis },
                                { "author", authors.join(", ") },
                                { "iconUrl", icon },
                                { "website", "" },
                                { "downloads", p.installs },
                                { "kind", "modpack" } };
        }
    } else if (m_source == "technic" && m_technic) {
        for (int i = 0; i < m_technic->rowCount({}); i++) {
            auto p = m_technic->data(m_technic->index(i), Qt::UserRole).value<Technic::Modpack>();
            if (p.broken)
                continue;
            if (!m_technicPacks.contains(p.slug))
                m_technicPacks.insert(p.slug, p);
            out << QVariantMap{ { "key", "technic:" + p.slug },
                                { "provider", "technic" },
                                { "id", p.slug },
                                { "slug", p.slug },
                                { "name", p.name },
                                { "description", "" },
                                { "author", "" },
                                { "iconUrl", p.logoName == "null" ? QString() : p.logoUrl },
                                { "website", "" },
                                { "kind", "modpack" } };
        }
    } else if (m_source == "ftbapp" && m_ftbApp) {
        for (int i = 0; i < m_ftbApp->rowCount({}); i++) {
            auto p = m_ftbApp->data(m_ftbApp->index(i), Qt::UserRole).value<FTBImportAPP::Modpack>();
            if (!matches(p.name))
                continue;
            const auto iconPath = FS::PathCombine(p.path, "folder.jpg");
            out << QVariantMap{ { "key", "ftbapp:" + QString::number(i) },
                                { "provider", "ftbapp" },
                                { "id", QString::number(i) },
                                { "slug", "" },
                                { "name", p.name },
                                { "description", QString("%1  ·  Minecraft %2").arg(p.version, p.mcVersion) },
                                { "author", "FTB App" },
                                { "iconUrl", QFileInfo::exists(iconPath) ? QUrl::fromLocalFile(iconPath).toString() : QString() },
                                { "website", "" },
                                { "kind", "modpack" } };
        }
    }
    if (!out.isEmpty())
        m_loading = false;
    m_results = out;
    emit resultsChanged();
}

void OrbitalSources::browseFtbApp()
{
    ensureModels();
    const auto dir = QFileDialog::getExistingDirectory(m_dialogParent, tr("Select the FTB App instances folder"), m_ftbApp->getUserPath(),
                                                       QFileDialog::ShowDirsOnly);
    if (!dir.isEmpty()) {
        m_ftbApp->setPath(dir);
        m_ftbAppRequested = true;
    }
}

// ------------------------------------------------------------------------------------------------
// details & versions

void OrbitalSources::fetchTechnicMeta(const QString& slug, std::function<void()> then)
{
    auto it = m_technicPacks.find(slug);
    if (it == m_technicPacks.end())
        return;
    if (it->metadataLoaded) {
        then();
        return;
    }
    auto netJob = makeShared<NetJob>(QString("Technic::PackMeta(%1)").arg(slug), APPLICATION->network());
    auto [action, response] = Net::ApiDownload::makeByteArray(
        QString("%1modpack/%2?build=%3").arg(BuildConfig.TECHNIC_API_BASE_URL, slug, BuildConfig.TECHNIC_API_BUILD));
    netJob->addNetAction(action);
    connect(netJob.get(), &NetJob::succeeded, this, [this, response, slug, then] {
        const QByteArray data = *response;
        auto it = m_technicPacks.find(slug);
        if (it == m_technicPacks.end())
            return;
        const auto obj = QJsonDocument::fromJson(data).object();
        auto& cur = *it;
        if (obj["url"].isString()) {
            cur.url = obj["url"].toString();
        } else if (obj["solder"].isString()) {
            cur.url = obj["solder"].toString();
            cur.isSolder = true;
            while (cur.url.endsWith('/'))
                cur.url.chop(1);
        } else {
            emit message(tr("Technic didn't return a download for %1.").arg(cur.name), true);
            return;
        }
        cur.minecraftVersion = obj["minecraft"].toString();
        cur.websiteUrl = obj["platformUrl"].toString();
        cur.author = obj["user"].toString();
        cur.description = obj["description"].toString();
        cur.currentVersion = obj["version"].toString();
        cur.metadataLoaded = true;
        then();
    });
    connect(netJob.get(), &NetJob::failed, this, [this](const QString& reason) { emit message(tr("Technic: %1").arg(reason), true); });
    keepJob(netJob);
}

void OrbitalSources::loadDetails(const QString& key)
{
    const auto provider = key.section(':', 0, 0);
    const auto id = key.section(':', 1);
    QVariantMap map;
    if (provider == "atl" && m_atl) {
        for (int i = 0; i < m_atl->rowCount({}); i++) {
            auto p = m_atl->data(m_atl->index(i), Qt::UserRole).value<ATLauncher::IndexedPack>();
            if (p.safeName != id)
                continue;
            map = { { "key", key }, { "provider", "atl" }, { "name", p.name }, { "author", "ATLauncher" }, { "kind", "modpack" },
                    { "body", QString(p.description).replace("\n", "<br>") } };
            QStringList versions;
            for (const auto& v : p.versions)
                versions << v.minecraft;
            versions.removeDuplicates();
            map.insert("mcVersions", versions);
            map.insert("website", QString("https://atlauncher.com/pack/%1").arg(QString(p.safeName).remove(".png")));
        }
    } else if (provider == "ftb" && m_ftb) {
        for (int i = 0; i < m_ftb->rowCount({}); i++) {
            auto p = m_ftb->data(m_ftb->index(i), Qt::UserRole).value<FTB::Modpack>();
            if (QString::number(p.id) != id)
                continue;
            QStringList authors, tags;
            for (const auto& a : p.authors)
                authors << a.name;
            for (const auto& t : p.tags)
                tags << t.name;
            QVariantList gallery;
            for (const auto& a : p.art)
                if (a.type != "square" && a.type != "logo")
                    gallery << QVariantMap{ { "url", a.url }, { "title", a.type } };
            map = { { "key", key }, { "provider", "ftb" }, { "name", p.name }, { "author", authors.join(", ") }, { "kind", "modpack" },
                    { "body", markdownToHTML(p.description.toUtf8()) }, { "categories", tags }, { "gallery", gallery },
                    { "downloads", p.installs }, { "plays", p.plays },
                    { "website", QString("https://www.feed-the-beast.com/modpacks/%1").arg(p.id) } };
        }
    } else if (provider == "technic") {
        fetchTechnicMeta(id, [this, key, id] {
            const auto p = m_technicPacks.value(id);
            QString body = p.description;
            emit detailsLoaded(key, { { "key", key }, { "provider", "technic" }, { "name", p.name }, { "author", p.author }, { "kind", "modpack" },
                                      { "body", body }, { "website", p.websiteUrl },
                                      { "mcVersions", p.minecraftVersion.isEmpty() ? QStringList() : QStringList{ p.minecraftVersion } } });
        });
        return;
    } else if (provider == "ftbapp" && m_ftbApp) {
        const int row = id.toInt();
        if (row >= 0 && row < m_ftbApp->rowCount({})) {
            auto p = m_ftbApp->data(m_ftbApp->index(row), Qt::UserRole).value<FTBImportAPP::Modpack>();
            map = { { "key", key }, { "provider", "ftbapp" }, { "name", p.name }, { "author", "FTB App" }, { "kind", "modpack" },
                    { "body", tr("An instance from your FTB App at <code>%1</code>. It is copied into a new instance here; the FTB App copy is left alone.").arg(p.path.toHtmlEscaped()) },
                    { "mcVersions", QStringList{ p.mcVersion } } };
        }
    }
    if (!map.isEmpty())
        emit detailsLoaded(key, map);
}

void OrbitalSources::loadVersions(const QString& key, const QString&)
{
    const auto provider = key.section(':', 0, 0);
    const auto id = key.section(':', 1);
    QVariantList out;
    if (provider == "atl" && m_atl) {
        for (int i = 0; i < m_atl->rowCount({}); i++) {
            auto p = m_atl->data(m_atl->index(i), Qt::UserRole).value<ATLauncher::IndexedPack>();
            if (p.safeName != id)
                continue;
            for (int v = 0; v < p.versions.size(); v++)
                out << versionMap(v, p.versions[v].version, p.versions[v].minecraft);
        }
    } else if (provider == "ftb" && m_ftb) {
        for (int i = 0; i < m_ftb->rowCount({}); i++) {
            auto p = m_ftb->data(m_ftb->index(i), Qt::UserRole).value<FTB::Modpack>();
            if (QString::number(p.id) != id)
                continue;
            int n = 0;
            for (auto v = p.versions.size(); v--;) {  // newest first
                auto m = versionMap(n++, p.versions[v].name);
                m.insert("type", p.versions[v].type.toLower());
                out << m;
            }
        }
    } else if (provider == "technic") {
        fetchTechnicMeta(id, [this, key, id] {
            auto finish = [this, key, id] {
                const auto p = m_technicPacks.value(id);
                QVariantList list;
                if (!p.isSolder || p.versions.isEmpty()) {
                    list << versionMap(0, p.currentVersion, p.minecraftVersion);
                } else {
                    int n = 0;
                    for (auto i = p.versions.size(); i--;)
                        list << versionMap(n++, p.versions[i], p.minecraftVersion);
                }
                emit versionsLoaded(key, list);
            };
            auto& cur = m_technicPacks[id];
            if (!cur.isSolder || cur.versionsLoaded) {
                finish();
                return;
            }
            auto netJob = makeShared<NetJob>(QString("Technic::SolderMeta(%1)").arg(cur.name), APPLICATION->network());
            auto [action, response] = Net::ApiDownload::makeByteArray(QUrl(QString("%1/modpack/%2").arg(cur.url, cur.slug)));
            netJob->addNetAction(action);
            connect(netJob.get(), &NetJob::succeeded, this, [this, response, id, finish] {
                auto& cur = m_technicPacks[id];
                cur.versionsLoaded = true;
                TechnicSolder::Pack pack;
                auto obj = QJsonDocument::fromJson(*response).object();
                try {
                    TechnicSolder::loadPack(pack, obj);
                    cur.recommended = pack.recommended;
                    cur.versions = pack.builds;
                } catch (const JSONValidationError&) {
                    cur.versions = { cur.currentVersion };
                }
                finish();
            });
            connect(netJob.get(), &NetJob::failed, this, [this, id, finish](const QString&) {
                auto& cur = m_technicPacks[id];
                cur.versionsLoaded = true;
                cur.versions = { cur.currentVersion };
                finish();
            });
            keepJob(netJob);
        });
        return;
    } else if (provider == "ftbapp") {
        out << versionMap(0, tr("Copy of the FTB App instance"));
    }
    emit versionsLoaded(key, out);
}

// ------------------------------------------------------------------------------------------------
// installing

void OrbitalSources::runTask(InstanceTask* task, const QString& name, const QString& version, const QString& group, const QString& title,
                             const QString& icon, const QString& logoUrl, const QString& logoName)
{
    InstanceName iname(name, version);
    task->setName(iname);
    task->setGroup(group);
    rememberGroup(group);
    task->setIcon(icon.isEmpty() ? "default" : icon);
    auto start = [this, task, title] { m_tasks->run(APPLICATION->instances()->wrapInstanceTask(task), title); };
    if (!icon.isEmpty() || logoUrl.isEmpty()) {
        start();
        return;
    }
    // no icon chosen: use the pack's logo
    auto suffix = QFileInfo(QUrl(logoUrl).path()).suffix().toLower();
    if (suffix.isEmpty())
        suffix = "png";
    const auto iconName = QString("%1.%2").arg(logoName, suffix);
    const auto tmpDir = FS::PathCombine(APPLICATION->dataRoot(), "cache", "orbital");
    QDir().mkpath(tmpDir);
    const auto tmpPath = FS::PathCombine(tmpDir, iconName);
    auto job = makeShared<NetJob>("Orbital pack logo", APPLICATION->network());
    job->addNetAction(Net::Download::makeFile(QUrl(logoUrl), tmpPath));
    connect(job.get(), &Task::finished, this, [task, iconName, tmpPath, start] {
        if (QFileInfo::exists(tmpPath)) {
            APPLICATION->icons()->installIcon(tmpPath, iconName);
            task->setIcon(iconName.left(iconName.lastIndexOf('.')));
        }
        start();
    });
    keepJob(job);
}

void OrbitalSources::installPack(const QString& key, int versionIndex, const QString& name, const QString& group, const QString& icon)
{
    ensureModels();
    const auto provider = key.section(':', 0, 0);
    const auto id = key.section(':', 1);
    const auto title = tr("Installing %1").arg(name);
    if (provider == "atl") {
        for (int i = 0; i < m_atl->rowCount({}); i++) {
            auto p = m_atl->data(m_atl->index(i), Qt::UserRole).value<ATLauncher::IndexedPack>();
            if (p.safeName != id)
                continue;
            const int vi = versionIndex >= 0 && versionIndex < p.versions.size() ? versionIndex : 0;
            const auto version = p.versions[vi].version;
            auto task = new ATLauncher::PackInstallTask(new AtlSupport(this), p.name, version);
            runTask(task, name.isEmpty() ? p.name : name, version, group, title, icon,
                    QString(BuildConfig.ATL_DOWNLOAD_SERVER_URL + "launcher/images/%1").arg(p.safeName),
                    "atl_" + p.safeName.left(p.safeName.lastIndexOf('.')));
            return;
        }
    } else if (provider == "ftb") {
        for (int i = 0; i < m_ftb->rowCount({}); i++) {
            auto p = m_ftb->data(m_ftb->index(i), Qt::UserRole).value<FTB::Modpack>();
            if (QString::number(p.id) != id)
                continue;
            QStringList names;  // newest first, matching loadVersions
            for (auto v = p.versions.size(); v--;)
                names << p.versions[v].name;
            const auto version = names.value(versionIndex >= 0 ? versionIndex : 0);
            QString logo;
            for (const auto& a : p.art)
                if (a.type == "square")
                    logo = a.url;
            auto task = new FTB::PackInstallTask(p, version, m_dialogParent);
            runTask(task, name.isEmpty() ? p.name : name, version, group, title, icon, logo, "ftb_" + p.safeName);
            return;
        }
    } else if (provider == "technic") {
        auto cur = m_technicPacks.value(id);
        if (!cur.metadataLoaded) {
            emit message(tr("Still loading %1, try again in a moment.").arg(cur.name), true);
            return;
        }
        QString version = cur.currentVersion;
        if (cur.isSolder && !cur.versions.isEmpty()) {
            QStringList newestFirst;
            for (auto i = cur.versions.size(); i--;)
                newestFirst << cur.versions[i];
            version = newestFirst.value(versionIndex >= 0 ? versionIndex : 0, cur.recommended);
        }
        InstanceTask* task;
        if (!cur.isSolder)
            task = new Technic::SingleZipPackInstallTask(cur.url, cur.minecraftVersion);
        else
            task = new Technic::SolderPackInstallTask(APPLICATION->network(), cur.url, cur.slug, version, cur.minecraftVersion);
        runTask(task, name.isEmpty() ? cur.name : name, version, group, title, icon, cur.logoName == "null" ? QString() : cur.logoUrl,
                "technic_" + cur.logoName.left(cur.logoName.lastIndexOf('.')));
        return;
    } else if (provider == "ftbapp") {
        const int row = id.toInt();
        if (row < 0 || row >= m_ftbApp->rowCount({}))
            return;
        auto p = m_ftbApp->data(m_ftbApp->index(row), Qt::UserRole).value<FTBImportAPP::Modpack>();
        auto task = new FTBImportAPP::PackInstallTask(p);
        QString iconKey = icon;
        const auto iconPath = FS::PathCombine(p.path, "folder.jpg");
        if (icon.isEmpty() && QFileInfo::exists(iconPath)) {
            const auto iconName = QString("ftb_%1_%2.jpg").arg(p.name, QString::number(p.id));
            APPLICATION->icons()->installIcon(iconPath, iconName);
            iconKey = iconName.left(iconName.lastIndexOf('.'));
        }
        runTask(task, name.isEmpty() ? p.name : name, "", group, title, iconKey, "", "");
        return;
    }
    emit message(tr("Couldn't find that pack any more."), true);
}

// ------------------------------------------------------------------------------------------------
// ATL optional mods

std::optional<QList<QString>> OrbitalSources::askOptionalMods(const ATLauncher::PackVersion& version, const QList<ATLauncher::VersionMod>& mods)
{
    delete m_optModel;
    m_optMods = mods;
    m_optModel = new AtlOptionalModListModel(m_dialogParent, version, mods);
    emit atlOptionalMods(version.version, optionalModsList());
    QEventLoop loop;
    m_optLoop = &loop;
    m_optOk = false;
    loop.exec();
    m_optLoop = nullptr;
    std::optional<QList<QString>> result;
    if (m_optOk)
        result = m_optModel->getResult();
    m_optModel->deleteLater();
    m_optModel = nullptr;
    return result;
}

QVariantList OrbitalSources::optionalModsList() const
{
    QVariantList out;
    if (!m_optModel)
        return out;
    for (int i = 0; i < m_optMods.size(); i++) {
        const auto& m = m_optMods[i];
        out << QVariantMap{ { "row", i },
                            { "name", m.name },
                            { "description", m.description },
                            { "group", m.group },
                            { "recommended", m.recommended },
                            { "hidden", m.effectively_hidden },
                            { "checked", m_optModel->data(m_optModel->index(i, 0), Qt::CheckStateRole).toInt() == Qt::Checked } };
    }
    return out;
}

void OrbitalSources::atlToggleOptional(int row)
{
    if (!m_optModel)
        return;
    m_optModel->setData(m_optModel->index(row, 0), QVariant(), Qt::CheckStateRole);
    emit atlOptionalMods(QString(), optionalModsList());
}

void OrbitalSources::atlSelectRecommended()
{
    if (!m_optModel)
        return;
    m_optModel->selectRecommended();
    emit atlOptionalMods(QString(), optionalModsList());
}

void OrbitalSources::atlClearOptional()
{
    if (!m_optModel)
        return;
    m_optModel->clearAll();
    emit atlOptionalMods(QString(), optionalModsList());
}

void OrbitalSources::atlOptionalDone(bool ok)
{
    m_optOk = ok;
    if (m_optLoop)
        m_optLoop->quit();
}

// ------------------------------------------------------------------------------------------------
// vanilla + loaders

void OrbitalSources::loadMcVersions(bool force)
{
    auto vlist = APPLICATION->metadataIndex()->get("net.minecraft");
    auto fill = [this, vlist] {
        QList<Meta::Version::Ptr> list = vlist->versions();
        std::sort(list.begin(), list.end(), [](const auto& a, const auto& b) { return a->rawTime() > b->rawTime(); });
        m_mcVersions.clear();
        for (const auto& v : list)
            m_mcVersions << QVariantMap{ { "version", v->version() },
                                         { "type", v->type() },
                                         { "date", v->time().toString(Qt::ISODate) },
                                         { "recommended", v->isRecommended() } };
        m_mcLoading = false;
        emit mcVersionsChanged();
    };
    if (vlist->isLoaded() && !force && !vlist->versions().isEmpty()) {
        fill();
        return;
    }
    m_mcLoading = true;
    emit mcVersionsChanged();
    m_mcTask = vlist->getLoadTask(force);
    connect(m_mcTask.get(), &Task::finished, this, fill);
    connect(m_mcTask.get(), &Task::failed, this, [this](const QString& reason) { emit message(tr("Couldn't load Minecraft versions: %1").arg(reason), true); });
    if (!m_mcTask->isRunning())
        m_mcTask->start();
}

void OrbitalSources::loadLoaderVersions(const QString& loader, const QString& mcVersion)
{
    const auto uid = loaderUid(loader);
    if (uid.isEmpty()) {
        emit loaderVersionsLoaded(loader, mcVersion, {});
        return;
    }
    auto vlist = APPLICATION->metadataIndex()->get(uid);
    auto fill = [this, vlist, loader, mcVersion] {
        QVariantList out;
        QList<Meta::Version::Ptr> list = vlist->versions();
        std::sort(list.begin(), list.end(), [](const auto& a, const auto& b) { return a->rawTime() > b->rawTime(); });
        const bool fabricLike = loader == "fabric" || loader == "quilt";
        for (const auto& v : list) {
            if (!fabricLike) {
                const auto& reqs = v->requiredSet();
                auto it = std::find_if(reqs.begin(), reqs.end(), [](const Meta::Require& r) { return r.uid == "net.minecraft"; });
                if (it == reqs.end() || it->equalsVersion != mcVersion)
                    continue;
            }
            out << QVariantMap{ { "version", v->version() }, { "type", v->type() }, { "recommended", v->isRecommended() },
                                { "date", v->time().toString(Qt::ISODate) } };
        }
        emit loaderVersionsLoaded(loader, mcVersion, out);
    };
    if (vlist->isLoaded() && !vlist->versions().isEmpty()) {
        fill();
        return;
    }
    auto task = vlist->getLoadTask();
    m_loaderTasks.append(task);
    connect(task.get(), &Task::finished, this, [this, task, fill] {
        fill();
        m_loaderTasks.removeOne(task);
    });
    if (!task->isRunning())
        task->start();
}

void OrbitalSources::createInstance(const QString& name, const QString& group, const QString& icon, const QString& mcVersion,
                                    const QString& loader, const QString& loaderVersion)
{
    auto mc = APPLICATION->metadataIndex()->get("net.minecraft")->getVersion(mcVersion);
    if (!mc) {
        emit message(tr("Minecraft %1 isn't in the version list.").arg(mcVersion), true);
        return;
    }
    InstanceTask* task;
    const auto uid = loaderUid(loader);
    if (!uid.isEmpty() && !loaderVersion.isEmpty()) {
        auto lv = APPLICATION->metadataIndex()->get(uid)->getVersion(loaderVersion);
        if (!lv) {
            emit message(tr("That %1 version isn't in the list.").arg(loader), true);
            return;
        }
        task = new VanillaCreationTask(mc, uid, lv);
    } else {
        task = new VanillaCreationTask(mc);
    }
    InstanceName iname(mcVersion, "");
    iname.setName(name.isEmpty() ? mcVersion : name);
    task->setName(iname);
    task->setGroup(group);
    task->setIcon(icon.isEmpty() ? "default" : icon);
    rememberGroup(group);
    m_tasks->run(APPLICATION->instances()->wrapInstanceTask(task), tr("Creating %1").arg(name.isEmpty() ? mcVersion : name));
}

// ------------------------------------------------------------------------------------------------
// import

QString OrbitalSources::pickImportFile()
{
    return QFileDialog::getOpenFileName(m_dialogParent, tr("Choose a modpack"), QDir::homePath(),
                                        tr("Modpacks and instances (*.zip *.mrpack *.jar);;All files (*)"));
}

QString OrbitalSources::importSuggestedName(const QString& source) const
{
    const auto s = source.trimmed();
    if (s.isEmpty())
        return {};
    QUrl url = QUrl::fromUserInput(s);
    if (QFileInfo::exists(s))
        return QFileInfo(s).completeBaseName();
    return QFileInfo(url.path()).completeBaseName();
}

bool OrbitalSources::importPack(const QString& source, const QString& name, const QString& group, const QString& icon)
{
    const auto s = source.trimmed();
    if (s.isEmpty())
        return false;
    QUrl url = QFileInfo::exists(s) ? QUrl::fromLocalFile(s) : QUrl::fromUserInput(s);
    if (!url.isValid())
        return false;
    if (!url.isLocalFile() && url.scheme() != "http" && url.scheme() != "https") {
        // curseforge:// and launcher links go through the launcher's own URL handler
        if (auto mw = qobject_cast<MainWindow*>(m_dialogParent))
            mw->processURLs({ url });
        return true;
    }
    if (url.isLocalFile() && !QFileInfo::exists(url.toLocalFile())) {
        emit message(tr("%1 doesn't exist.").arg(s), true);
        return false;
    }
    auto task = new InstanceImportTask(url, m_dialogParent, {});
    const auto base = importSuggestedName(s);
    InstanceName iname(base, "");
    iname.setName(name.isEmpty() ? base : name);
    task->setName(iname);
    task->setGroup(group);
    task->setIcon(icon.isEmpty() ? "default" : icon);
    rememberGroup(group);
    m_tasks->run(APPLICATION->instances()->wrapInstanceTask(task), tr("Importing %1").arg(name.isEmpty() ? base : name));
    return true;
}

// ------------------------------------------------------------------------------------------------

QVariantList OrbitalSources::icons() const
{
    QVariantList out;
    auto list = APPLICATION->icons();
    for (int i = 0; i < list->rowCount(); i++) {
        const auto idx = list->index(i);
        out << QVariantMap{ { "key", list->data(idx, Qt::UserRole).toString() }, { "name", list->data(idx, Qt::DisplayRole).toString() } };
    }
    return out;
}
