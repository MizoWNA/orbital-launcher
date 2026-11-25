// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QHash>
#include <QObject>
#include <QVariant>

#include "modplatform/ModIndex.h"
#include "modplatform/ResourceType.h"
#include "modplatform/flame/FlameAPI.h"
#include "modplatform/modrinth/ModrinthAPI.h"
#include "tasks/Task.h"

class OrbitalTasks;
class MinecraftInstance;
class BaseInstance;
class QWidget;
class OrbitalSources;

/**
 * Native Discover backend: searches Modrinth and CurseForge for modpacks and resources,
 * loads project details / versions, and installs them (modpacks as new instances, resources
 * into a target instance with required dependencies). Also checks managed packs for updates.
 */
class OrbitalCatalog : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList results READ results NOTIFY resultsChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(bool hasMore READ hasMore NOTIFY resultsChanged)
    Q_PROPERTY(QString error READ error NOTIFY resultsChanged)
    Q_PROPERTY(QObject* sources READ sources CONSTANT)

   public:
    OrbitalCatalog(OrbitalTasks* tasks, QWidget* dialogParent, QObject* parent = nullptr);

    QVariantList results() const { return m_results; }
    bool loading() const { return m_loading; }
    bool hasMore() const { return m_hasMore; }
    QString error() const { return m_error; }
    QObject* sources() const;

    /** kind: modpack | mod | resourcepack | shaderpack | datapack ; source: modrinth | curseforge */
    Q_INVOKABLE void search(const QString& query, const QString& kind, const QString& source, int sortIndex, const QString& instanceId);
    Q_INVOKABLE void loadMore();
    /** mcVersion, loader (forge|neoforge|fabric|quilt|liteloader), categories (id list), side (client|server), openSource; applied by the next search() */
    Q_INVOKABLE void setFilters(const QVariantMap& filters);
    Q_INVOKABLE void loadCategories(const QString& source, const QString& kind);
    /** "provider:id" keys of projects already installed in the instance for that kind */
    Q_INVOKABLE QStringList installedKeys(const QString& instanceId, const QString& kind) const;
    Q_INVOKABLE QVariantList sortMethods(const QString& source) const;

    Q_INVOKABLE void loadDetails(const QString& key);
    Q_INVOKABLE void loadVersions(const QString& key, const QString& instanceId);
    /** versionIndex -1 = best match for the instance */
    Q_INVOKABLE void install(const QString& key, int versionIndex, const QString& instanceId);
    /** Modpack as a new instance with the name/group/icon from the form; empty icon = the pack's logo. */
    Q_INVOKABLE void installPack(const QString& key, int versionIndex, const QString& name, const QString& group, const QString& icon);

    Q_INVOKABLE void checkPackUpdate(const QString& instanceId);
    Q_INVOKABLE void updatePack(const QString& instanceId);
    Q_INVOKABLE void updatePackTo(const QString& instanceId, int versionIndex);

   signals:
    void resultsChanged();
    void loadingChanged();
    void detailsLoaded(const QString& key, const QVariantMap& details);
    void detailsExtra(const QString& key, const QVariantMap& extra);  // gallery, stats; arrives after detailsLoaded
    void categoriesLoaded(const QString& source, const QString& kind, const QVariantList& categories);
    void versionsLoaded(const QString& key, const QVariantList& versions);
    void packUpdateChecked(const QString& instanceId, const QVariantMap& info);
    void message(const QString& text, bool error);

   private:
    ResourceAPI* api(ModPlatform::ResourceProvider p);
    static ModPlatform::ResourceType typeFor(const QString& kind);
    static QString keyFor(const ModPlatform::IndexedPack& p);
    QVariantMap packToMap(const ModPlatform::IndexedPack& p) const;
    QVariantMap versionToMap(const ModPlatform::IndexedVersion& v, int index) const;
    void runSearch();
    void loadExtras(const QString& key);
    void runJob(Task::Ptr job);
    void installModpack(ModPlatform::IndexedPack::Ptr pack, const ModPlatform::IndexedVersion& version, QString name = {},
                        QString group = {}, QString icon = {});
    void installResource(ModPlatform::IndexedPack::Ptr pack, const ModPlatform::IndexedVersion& version, MinecraftInstance* inst,
                         const QString& kind);
    void withVersions(ModPlatform::IndexedPack::Ptr pack, const QString& kind, MinecraftInstance* inst,
                      std::function<void(const QVector<ModPlatform::IndexedVersion>&)> then);

    OrbitalTasks* m_tasks;
    QWidget* m_dialogParent;
    ModrinthAPI m_modrinth;
    FlameAPI m_flame;

    QHash<QString, ModPlatform::IndexedPack::Ptr> m_packs;
    QHash<QString, QString> m_packKind;  // key -> kind
    QList<Task::Ptr> m_jobs;

    // current search
    OrbitalSources* m_sources;
    QVariantMap m_filters;
    QString m_query, m_kind = "modpack", m_source = "modrinth", m_instanceId;
    int m_sortIndex = 0;
    int m_offset = 0;
    int m_searchSerial = 0;
    QVariantList m_results;
    bool m_loading = false;
    bool m_hasMore = false;
    QString m_error;
};
