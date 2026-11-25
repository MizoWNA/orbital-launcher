// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalCatalog.h"

#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QFileInfo>
#include <QStandardPaths>
#include <QUrl>

#include "Application.h"
#include "DesktopServices.h"
#include "FileSystem.h"
#include "InstanceImportTask.h"
#include "InstanceList.h"
#include "Markdown.h"
#include "OrbitalResourceModel.h"
#include "OrbitalSources.h"
#include "OrbitalTasks.h"
#include "ResourceDownloadTask.h"
#include "icons/IconList.h"
#include "minecraft/MinecraftInstance.h"
#include "minecraft/PackProfile.h"
#include "minecraft/mod/ModFolderModel.h"
#include "minecraft/mod/tasks/GetModDependenciesTask.h"
#include "net/Download.h"
#include "net/NetJob.h"
#include "settings/SettingsObject.h"
#include "tasks/ConcurrentTask.h"

namespace {
QString providerName(ModPlatform::ResourceProvider p)
{
    return p == ModPlatform::ResourceProvider::FLAME ? "curseforge" : "modrinth";
}

QString folderKind(const QString& kind)
{
    if (kind == "mod")
        return "mods";
    if (kind == "resourcepack")
        return "resourcepacks";
    if (kind == "shaderpack")
        return "shaderpacks";
    if (kind == "datapack")
        return "datapacks";
    return kind;
}
}  // namespace

OrbitalCatalog::OrbitalCatalog(OrbitalTasks* tasks, QWidget* dialogParent, QObject* parent)
    : QObject(parent), m_tasks(tasks), m_dialogParent(dialogParent)
{
    m_sources = new OrbitalSources(tasks, dialogParent, this);
}

QObject* OrbitalCatalog::sources() const
{
    return m_sources;
}

void OrbitalCatalog::setFilters(const QVariantMap& filters)
{
    m_filters = filters;
}

void OrbitalCatalog::loadCategories(const QString& source, const QString& kind)
{
    auto emitList = [this, source, kind](const QList<ModPlatform::Category>& cats) {
        QVariantList out;
        for (const auto& c : cats)
            out << QVariantMap{ { "id", c.id }, { "name", c.name } };
        std::sort(out.begin(), out.end(), [](const QVariant& a, const QVariant& b) { return a.toMap()["name"].toString() < b.toMap()["name"].toString(); });
        emit categoriesLoaded(source, kind, out);
    };
    if (source == "curseforge") {
        auto [job, response] = FlameAPI::getCategories(typeFor(kind));
        connect(job.get(), &Task::succeeded, this, [response, emitList] { emitList(FlameAPI::loadModCategories(*response)); });
        runJob(job);
    } else {
        const QString type = kind == "modpack" ? "modpack" : kind == "resourcepack" ? "resourcepack" : kind == "shaderpack" ? "shader" : "mod";
        auto [job, response] = ModrinthAPI::getModCategories();
        connect(job.get(), &Task::succeeded, this, [response, emitList, type] { emitList(ModrinthAPI::loadCategories(*response, type)); });
        runJob(job);
    }
}

QStringList OrbitalCatalog::installedKeys(const QString& instanceId, const QString& kind) const
{
    QStringList out;
    auto inst = dynamic_cast<MinecraftInstance*>(APPLICATION->instances()->getInstanceById(instanceId));
    auto model = OrbitalResourceModel::folderModelFor(inst, folderKind(kind));
    if (!model)
        return out;
    for (auto r : model->allResources()) {
        auto meta = r->metadata();
        if (meta && meta->isValid())
            out << providerName(meta->provider) + ":" + meta->project_id.toString();
    }
    return out;
}

ResourceAPI* OrbitalCatalog::api(ModPlatform::ResourceProvider p)
{
    if (p == ModPlatform::ResourceProvider::FLAME)
        return &m_flame;
    return &m_modrinth;
}

ModPlatform::ResourceType OrbitalCatalog::typeFor(const QString& kind)
{
    if (kind == "mod")
        return ModPlatform::ResourceType::Mod;
    if (kind == "resourcepack")
        return ModPlatform::ResourceType::ResourcePack;
    if (kind == "shaderpack")
        return ModPlatform::ResourceType::ShaderPack;
    if (kind == "datapack")
        return ModPlatform::ResourceType::DataPack;
    return ModPlatform::ResourceType::Modpack;
}

QString OrbitalCatalog::keyFor(const ModPlatform::IndexedPack& p)
{
    return providerName(p.provider) + ":" + p.addonId.toString();
}

void OrbitalCatalog::runJob(Task::Ptr job)
{
    if (!job)
        return;
    m_jobs.append(job);
    auto raw = job.get();
    connect(raw, &Task::finished, this, [this, raw] {
        for (int i = 0; i < m_jobs.size(); i++) {
            if (m_jobs[i].get() == raw) {
                auto keep = m_jobs.takeAt(i);
                keep->deleteLater();
                // the shared pointer drops here; deleteLater keeps the object alive until the event loop
                break;
            }
        }
    });
    job->start();
}

QVariantList OrbitalCatalog::sortMethods(const QString& source) const
{
    QVariantList out;
    const auto methods = source == "curseforge" ? m_flame.getSortingMethods() : m_modrinth.getSortingMethods();
    for (int i = 0; i < methods.size(); i++)
        out << QVariantMap{ { "index", i }, { "name", methods[i].name }, { "label", methods[i].readable_name } };
    return out;
}

QVariantMap OrbitalCatalog::packToMap(const ModPlatform::IndexedPack& p) const
{
    QStringList authors;
    for (const auto& a : p.authors)
        authors << a.name;
    return {
        { "key", keyFor(p) },
        { "provider", providerName(p.provider) },
        { "id", p.addonId.toString() },
        { "slug", p.slug },
        { "name", p.name },
        { "description", p.description },
        { "author", authors.join(", ") },
        { "iconUrl", p.logoUrl },
        { "coverUrl", p.coverUrl },
        { "coverThumb", p.coverThumb },
        { "website", p.websiteUrl },
        { "kind", m_packKind.value(keyFor(p), m_kind) },
    };
}

QVariantMap OrbitalCatalog::versionToMap(const ModPlatform::IndexedVersion& v, int index) const
{
    QStringList loaders;
    for (auto l : ModPlatform::modLoaderTypesToList(v.loaders))
        loaders << ModPlatform::getModLoaderAsString(l);
    return {
        { "index", index },
        { "name", v.version },
        { "number", v.version_number },
        { "type", v.version_type.toString() },
        { "date", v.date },
        { "mcVersions", v.mcVersion },
        { "loaders", loaders },
        { "fileName", v.fileName },
        { "display", v.getVersionDisplayString() },
        { "changelog", v.changelog },
        { "downloadable", !v.downloadUrl.isEmpty() },
    };
}

void OrbitalCatalog::search(const QString& query, const QString& kind, const QString& source, int sortIndex, const QString& instanceId)
{
    m_query = query.trimmed();
    m_kind = kind.isEmpty() ? "modpack" : kind;
    m_source = source == "curseforge" ? "curseforge" : "modrinth";
    m_sortIndex = sortIndex;
    m_instanceId = instanceId;
    m_offset = 0;
    m_results.clear();
    m_hasMore = false;
    m_error.clear();
    emit resultsChanged();
    runSearch();
}

void OrbitalCatalog::loadMore()
{
    if (m_loading || !m_hasMore)
        return;
    m_offset = static_cast<int>(m_results.size());
    runSearch();
}

void OrbitalCatalog::runSearch()
{
    const int serial = ++m_searchSerial;
    const auto provider = m_source == "curseforge" ? ModPlatform::ResourceProvider::FLAME : ModPlatform::ResourceProvider::MODRINTH;

    ResourceAPI::SearchArgs args;
    args.type = typeFor(m_kind);
    args.offset = m_offset;
    if (!m_query.isEmpty())
        args.search = QString::fromUtf8(QUrl::toPercentEncoding(m_query));
    const auto methods = api(provider)->getSortingMethods();
    if (m_sortIndex >= 0 && m_sortIndex < methods.size())
        args.sorting = methods[m_sortIndex];

    const auto mcFilter = m_filters.value("mcVersion").toString();
    if (!mcFilter.isEmpty() && m_kind != "shaderpack")
        args.versions = std::vector<Version>{ Version(mcFilter) };
    const auto loaderFilter = m_filters.value("loader").toString();
    if (m_kind == "datapack" && provider == ModPlatform::ResourceProvider::MODRINTH) {
        args.loaders = ModPlatform::ModLoaderTypes(ModPlatform::DataPack);
    } else if (!loaderFilter.isEmpty() && (m_kind == "mod" || m_kind == "modpack")) {
        const auto l = ModPlatform::getModLoaderFromString(loaderFilter);
        if (l != ModPlatform::None)
            args.loaders = ModPlatform::ModLoaderTypes(l);
    }
    const auto cats = m_filters.value("categories").toStringList();
    if (!cats.isEmpty())
        args.categoryIds = cats;
    const auto side = m_filters.value("side").toString();
    if (side == "client")
        args.side = ModPlatform::Side::ClientSide;
    else if (side == "server")
        args.side = ModPlatform::Side::ServerSide;
    args.openSource = m_filters.value("openSource").toBool();

    const QString kind = m_kind;
    ResourceAPI::Callback<QList<ModPlatform::IndexedPack::Ptr>> cb;
    cb.on_succeed = [this, serial, kind](QList<ModPlatform::IndexedPack::Ptr>& list) {
        if (serial != m_searchSerial)
            return;
        for (const auto& p : list) {
            const auto key = keyFor(*p);
            m_packs.insert(key, p);
            m_packKind.insert(key, kind);
            m_results << packToMap(*p);
        }
        m_hasMore = list.size() >= 25;
        m_loading = false;
        emit loadingChanged();
        emit resultsChanged();
    };
    cb.on_fail = [this, serial](const QString& reason, int) {
        if (serial != m_searchSerial)
            return;
        m_error = reason;
        m_loading = false;
        m_hasMore = false;
        emit loadingChanged();
        emit resultsChanged();
    };
    cb.on_abort = [this, serial] {
        if (serial != m_searchSerial)
            return;
        m_loading = false;
        emit loadingChanged();
    };

    m_loading = true;
    emit loadingChanged();
    auto job = api(provider)->searchProjects(std::move(args), std::move(cb));
    if (!job) {
        m_loading = false;
        m_error = tr("This source can't search for that kind of content.");
        emit loadingChanged();
        emit resultsChanged();
        return;
    }
    runJob(job);
}

void OrbitalCatalog::loadDetails(const QString& key)
{
    auto pack = m_packs.value(key);
    if (!pack)
        return;
    loadExtras(key);
    auto emitDetails = [this, key](const ModPlatform::IndexedPack& p) {
        auto map = packToMap(p);
        const auto& e = p.extraData;
        const bool markdown = p.provider == ModPlatform::ResourceProvider::MODRINTH;
        map.insert("body", markdown ? markdownToHTML(e.body) : e.body);
        map.insert("issuesUrl", e.issuesUrl);
        map.insert("sourceUrl", e.sourceUrl);
        map.insert("wikiUrl", e.wikiUrl);
        map.insert("discordUrl", e.discordUrl);
        map.insert("status", e.status);
        QVariantList donate;
        for (const auto& d : e.donate)
            donate << QVariantMap{ { "platform", d.platform }, { "url", d.url } };
        map.insert("donate", donate);
        emit detailsLoaded(key, map);
    };
    if (pack->extraDataLoaded && !pack->extraData.body.isEmpty()) {
        emitDetails(*pack);
        return;
    }
    ResourceAPI::Callback<ModPlatform::IndexedPack::Ptr> cb;
    cb.on_succeed = [emitDetails](ModPlatform::IndexedPack::Ptr& p) { emitDetails(*p); };
    cb.on_fail = [emitDetails, pack](const QString&, int) { emitDetails(*pack); };
    cb.on_abort = [] {};
    runJob(api(pack->provider)->getProjectInfo({ pack }, std::move(cb), false));
}

void OrbitalCatalog::loadExtras(const QString& key)
{
    auto pack = m_packs.value(key);
    if (!pack)
        return;
    auto [job, response] = api(pack->provider)->getProject(pack->addonId.toString(), false);
    const bool flame = pack->provider == ModPlatform::ResourceProvider::FLAME;
    connect(job.get(), &Task::succeeded, this, [this, key, response, flame] {
        auto root = QJsonDocument::fromJson(*response).object();
        const auto o = flame ? root["data"].toObject() : root;
        QVariantMap extra;
        QVariantList gallery;
        if (flame) {
            for (const auto& s : o["screenshots"].toArray()) {
                const auto so = s.toObject();
                gallery << QVariantMap{ { "url", so["url"].toString() }, { "title", so["title"].toString() }, { "description", so["description"].toString() } };
            }
            extra.insert("downloads", o["downloadCount"].toVariant());
            extra.insert("updated", o["dateModified"].toString());
            QStringList cats;
            for (const auto& cat : o["categories"].toArray())
                cats << cat.toObject()["name"].toString();
            extra.insert("categories", cats);
            QStringList mcs;
            for (const auto& f : o["latestFilesIndexes"].toArray()) {
                const auto v = f.toObject()["gameVersion"].toString();
                if (!v.isEmpty() && !mcs.contains(v))
                    mcs << v;
            }
            extra.insert("mcVersions", mcs);
        } else {
            for (const auto& s : o["gallery"].toArray()) {
                const auto so = s.toObject();
                gallery << QVariantMap{ { "url", so["url"].toString() }, { "title", so["title"].toString() },
                                        { "description", so["description"].toString() }, { "featured", so["featured"].toBool() } };
            }
            extra.insert("downloads", o["downloads"].toVariant());
            extra.insert("followers", o["followers"].toVariant());
            extra.insert("updated", o["updated"].toString());
            extra.insert("license", o["license"].toObject()["name"].toString());
            QStringList cats, mcs, loaders;
            for (const auto& v : o["categories"].toArray())
                cats << v.toString();
            for (const auto& v : o["game_versions"].toArray())
                mcs << v.toString();
            for (const auto& v : o["loaders"].toArray())
                loaders << v.toString();
            extra.insert("categories", cats);
            extra.insert("mcVersions", mcs);
            extra.insert("loaders", loaders);
            extra.insert("clientSide", o["client_side"].toString());
            extra.insert("serverSide", o["server_side"].toString());
        }
        extra.insert("gallery", gallery);
        emit detailsExtra(key, extra);
    });
    runJob(job);
}

void OrbitalCatalog::withVersions(ModPlatform::IndexedPack::Ptr pack,
                                  const QString& kind,
                                  MinecraftInstance* inst,
                                  std::function<void(const QVector<ModPlatform::IndexedVersion>&)> then)
{
    ResourceAPI::VersionSearchArgs args;
    args.pack = pack;
    args.resourceType = typeFor(kind);
    args.includeChangelog = kind == "modpack";
    if (inst && kind != "modpack") {
        auto profile = inst->getPackProfile();
        const auto mc = profile->getComponentVersion("net.minecraft");
        if (!mc.isEmpty() && kind != "shaderpack")
            args.mcVersions = std::vector<Version>{ Version(mc) };
        if (kind == "mod") {
            if (auto loaders = profile->getSupportedModLoaders(); loaders.has_value())
                args.loaders = loaders.value();
        } else if (kind == "datapack" && pack->provider == ModPlatform::ResourceProvider::MODRINTH) {
            args.loaders = ModPlatform::ModLoaderTypes(ModPlatform::DataPack);
        }
    }
    ResourceAPI::Callback<QVector<ModPlatform::IndexedVersion>> cb;
    cb.on_succeed = [pack, then](QVector<ModPlatform::IndexedVersion>& versions) {
        pack->versions = QList<ModPlatform::IndexedVersion>(versions.begin(), versions.end());
        pack->versionsLoaded = true;
        then(versions);
    };
    cb.on_fail = [this, then, pack](const QString& reason, int) {
        emit message(tr("Couldn't load versions for %1: %2").arg(pack->name, reason), true);
        then({});
    };
    cb.on_abort = [then] { then({}); };
    runJob(api(pack->provider)->getProjectVersions(std::move(args), std::move(cb)));
}

void OrbitalCatalog::loadVersions(const QString& key, const QString& instanceId)
{
    auto pack = m_packs.value(key);
    if (!pack)
        return;
    const auto kind = m_packKind.value(key, "modpack");
    auto inst = dynamic_cast<MinecraftInstance*>(APPLICATION->instances()->getInstanceById(instanceId));
    withVersions(pack, kind, inst, [this, key](const QVector<ModPlatform::IndexedVersion>& versions) {
        QVariantList out;
        for (int i = 0; i < versions.size(); i++)
            out << versionToMap(versions[i], i);
        emit versionsLoaded(key, out);
    });
}

void OrbitalCatalog::install(const QString& key, int versionIndex, const QString& instanceId)
{
    auto pack = m_packs.value(key);
    if (!pack)
        return;
    const auto kind = m_packKind.value(key, "modpack");
    auto inst = dynamic_cast<MinecraftInstance*>(APPLICATION->instances()->getInstanceById(instanceId));
    if (kind != "modpack" && !inst) {
        emit message(tr("Pick an instance to install %1 into first.").arg(pack->name), true);
        return;
    }

    auto go = [this, pack, kind, inst](const ModPlatform::IndexedVersion& v) {
        if (v.downloadUrl.isEmpty()) {
            emit message(tr("%1's author has disabled third-party downloads. Opening its page instead.").arg(pack->name), true);
            if (!pack->websiteUrl.isEmpty())
                DesktopServices::openUrl(QUrl(pack->websiteUrl));
            return;
        }
        if (kind == "modpack")
            installModpack(pack, v);
        else
            installResource(pack, v, inst, kind);
    };

    if (pack->versionsLoaded && versionIndex >= 0 && versionIndex < pack->versions.size()) {
        go(pack->versions[versionIndex]);
        return;
    }
    withVersions(pack, kind, inst, [this, pack, go, versionIndex](const QVector<ModPlatform::IndexedVersion>& versions) {
        if (versions.isEmpty()) {
            emit message(tr("No compatible version of %1 was found.").arg(pack->name), true);
            return;
        }
        if (versionIndex >= 0 && versionIndex < versions.size()) {
            go(versions[versionIndex]);
            return;
        }
        // best match: newest release, else newest anything
        for (const auto& v : versions) {
            if (v.version_type == ModPlatform::IndexedVersionType::Release) {
                go(v);
                return;
            }
        }
        go(versions.first());
    });
}

void OrbitalCatalog::installPack(const QString& key, int versionIndex, const QString& name, const QString& group, const QString& icon)
{
    auto pack = m_packs.value(key);
    if (!pack)
        return;
    auto go = [this, pack, name, group, icon](const ModPlatform::IndexedVersion& v) {
        if (v.downloadUrl.isEmpty()) {
            emit message(tr("%1's author has disabled third-party downloads. Opening its page instead.").arg(pack->name), true);
            if (!pack->websiteUrl.isEmpty())
                DesktopServices::openUrl(QUrl(pack->websiteUrl));
            return;
        }
        installModpack(pack, v, name, group, icon);
    };
    if (pack->versionsLoaded && versionIndex >= 0 && versionIndex < pack->versions.size()) {
        go(pack->versions[versionIndex]);
        return;
    }
    withVersions(pack, "modpack", nullptr, [this, pack, go, versionIndex](const QVector<ModPlatform::IndexedVersion>& versions) {
        if (versions.isEmpty()) {
            emit message(tr("No downloadable version of %1 was found.").arg(pack->name), true);
            return;
        }
        go(versionIndex >= 0 && versionIndex < versions.size() ? versions[versionIndex] : versions.first());
    });
}

void OrbitalCatalog::installModpack(ModPlatform::IndexedPack::Ptr pack, const ModPlatform::IndexedVersion& version, QString nameOverride,
                                    QString group, QString icon)
{
    QMap<QString, QString> extra;
    extra.insert("pack_id", pack->addonId.toString());
    extra.insert("pack_version_id", version.fileId.toString());

    auto task = new InstanceImportTask(QUrl(version.downloadUrl), m_dialogParent, std::move(extra));
    InstanceName name(pack->name, version.version);
    if (!nameOverride.isEmpty())
        name.setName(nameOverride);
    task->setName(name);
    if (group.isNull())
        group = APPLICATION->settings()->get("LastUsedGroupForNewInstance").toString();
    else
        APPLICATION->settings()->set("LastUsedGroupForNewInstance", group);
    task->setGroup(group);
    task->setIcon(icon.isEmpty() ? "default" : icon);

    const QString title = tr("Installing %1").arg(pack->name);
    auto start = [this, task, title] { m_tasks->run(APPLICATION->instances()->wrapInstanceTask(task), title); };

    if (pack->logoUrl.isEmpty() || !icon.isEmpty()) {
        start();
        return;
    }
    // Fetch the pack logo first so the new instance gets it as its icon.
    auto suffix = QFileInfo(QUrl(pack->logoUrl).path()).suffix().toLower();
    if (suffix.isEmpty())
        suffix = "png";
    const auto iconName = QString("%1_%2.%3").arg(providerName(pack->provider), pack->slug.isEmpty() ? pack->addonId.toString() : pack->slug, suffix);
    const auto tmpDir = FS::PathCombine(APPLICATION->dataRoot(), "cache", "orbital");
    QDir().mkpath(tmpDir);
    const auto tmpPath = FS::PathCombine(tmpDir, iconName);
    auto job = makeShared<NetJob>("Orbital pack logo", APPLICATION->network());
    job->addNetAction(Net::Download::makeFile(QUrl(pack->logoUrl), tmpPath));
    connect(job.get(), &Task::finished, this, [task, iconName, tmpPath, start] {
        if (QFileInfo::exists(tmpPath)) {
            APPLICATION->icons()->installIcon(tmpPath, iconName);
            task->setIcon(iconName.left(iconName.lastIndexOf('.')));
        }
        start();
    });
    runJob(job);
}

void OrbitalCatalog::installResource(ModPlatform::IndexedPack::Ptr pack,
                                     const ModPlatform::IndexedVersion& version,
                                     MinecraftInstance* inst,
                                     const QString& kind)
{
    auto model = OrbitalResourceModel::folderModelFor(inst, folderKind(kind));
    if (!model) {
        emit message(tr("%1 can't hold that kind of content.").arg(inst->name()), true);
        return;
    }
    const QString instId = inst->id();
    auto download = [this, model, instId](const QList<std::pair<ModPlatform::IndexedPack::Ptr, ModPlatform::IndexedVersion>>& items,
                                          const QString& title) {
        auto all = makeShared<ConcurrentTask>(title, APPLICATION->settings()->get("NumberOfConcurrentDownloads").toInt());
        for (const auto& [p, v] : items)
            all->addTask(makeShared<ResourceDownloadTask>(p, v, model));
        QPointer<ResourceFolderModel> guard(model);
        m_tasks->run(all, title, [guard](bool, const QString&) {
            if (guard)
                guard->update();
        });
    };

    const QString title = tr("Installing %1").arg(pack->name);
    auto mods = dynamic_cast<ModFolderModel*>(model);
    if (kind != "mod" || !mods) {
        download({ { pack, version } }, title);
        return;
    }

    // Mods: resolve required dependencies first, the same way the classic download dialog does.
    auto selected = std::make_shared<GetModDependenciesTask::PackDependency>(pack, version);
    auto deps = makeShared<GetModDependenciesTask>(inst, mods, QList<std::shared_ptr<GetModDependenciesTask::PackDependency>>{ selected });
    auto rawDeps = deps.get();
    m_tasks->run(deps, tr("Resolving dependencies for %1").arg(pack->name), [this, rawDeps, deps, pack, version, title, download](bool ok, const QString& err) {
        QList<std::pair<ModPlatform::IndexedPack::Ptr, ModPlatform::IndexedVersion>> items{ { pack, version } };
        if (ok) {
            for (const auto& d : rawDeps->getDependecies())
                if (d && d->pack)
                    items.append({ d->pack, d->version });
        } else {
            emit message(tr("Couldn't resolve dependencies for %1 (%2), installing it alone.").arg(pack->name, err), true);
        }
        download(items, items.size() > 1 ? tr("%1 + %n dependencies", "", static_cast<int>(items.size() - 1)).arg(pack->name) : title);
    });
}

void OrbitalCatalog::checkPackUpdate(const QString& instanceId)
{
    auto inst = APPLICATION->instances()->getInstanceById(instanceId);
    if (!inst || !inst->isManagedPack())
        return;
    const auto type = inst->getManagedPackType();
    if (type != "modrinth" && type != "flame")
        return;
    auto pack = std::make_shared<ModPlatform::IndexedPack>();
    pack->addonId = inst->getManagedPackID();
    pack->provider = type == "flame" ? ModPlatform::ResourceProvider::FLAME : ModPlatform::ResourceProvider::MODRINTH;
    pack->name = inst->getManagedPackName();
    const auto key = keyFor(*pack);
    m_packs.insert(key, pack);
    m_packKind.insert(key, "modpack");
    const auto currentId = inst->getManagedPackVersionID();
    const auto currentName = inst->getManagedPackVersionName();

    withVersions(pack, "modpack", nullptr, [this, instanceId, key, currentId, currentName](const QVector<ModPlatform::IndexedVersion>& versions) {
        QVariantMap info{ { "key", key }, { "available", false }, { "current", currentName } };
        if (!versions.isEmpty()) {
            const auto& latest = versions.first();
            int behind = 0;
            for (const auto& v : versions) {
                if (v.fileId.toString() == currentId)
                    break;
                behind++;
            }
            info.insert("available", latest.fileId.toString() != currentId);
            info.insert("latest", latest.version);
            info.insert("latestNumber", latest.version_number);
            info.insert("date", latest.date);
            info.insert("changelog", latest.changelog);
            info.insert("behind", behind >= versions.size() ? -1 : behind);
            QVariantList list;
            for (int i = 0; i < versions.size(); i++)
                list << versionToMap(versions[i], i);
            info.insert("versions", list);
        }
        emit packUpdateChecked(instanceId, info);
    });
}

void OrbitalCatalog::updatePack(const QString& instanceId)
{
    updatePackTo(instanceId, 0);
}

void OrbitalCatalog::updatePackTo(const QString& instanceId, int versionIndex)
{
    auto inst = APPLICATION->instances()->getInstanceById(instanceId);
    if (!inst || !inst->isManagedPack())
        return;
    const auto key = QString("%1:%2").arg(inst->getManagedPackType() == "flame" ? "curseforge" : "modrinth", inst->getManagedPackID());
    auto pack = m_packs.value(key);
    if (!pack || !pack->versionsLoaded || pack->versions.isEmpty()) {
        emit message(tr("Check for updates first."), true);
        return;
    }
    if (versionIndex < 0 || versionIndex >= pack->versions.size()) {
        emit message(tr("That version isn't available."), true);
        return;
    }
    const auto version = pack->versions.at(versionIndex);
    if (version.downloadUrl.isEmpty()) {
        emit message(tr("This pack's author has disabled third-party downloads for that version; get it from the pack's own page."), true);
        return;
    }

    QMap<QString, QString> extra;
    extra.insert("pack_id", inst->getManagedPackID());
    extra.insert("pack_version_id", version.fileId.toString());
    extra.insert("original_instance_id", inst->id());
    auto task = new InstanceImportTask(QUrl(version.downloadUrl), m_dialogParent, std::move(extra));
    InstanceName name(inst->getManagedPackName(), version.version);
    name.setName(inst->name().replace(inst->getManagedPackVersionName(), version.version));
    task->setName(name);
    task->setGroup(APPLICATION->instances()->getInstanceGroup(inst->id()));
    task->setIcon(inst->iconKey());
    task->setConfirmUpdate(false);
    m_tasks->run(APPLICATION->instances()->wrapInstanceTask(task), tr("Updating %1 to %2").arg(inst->name(), version.version));
}
