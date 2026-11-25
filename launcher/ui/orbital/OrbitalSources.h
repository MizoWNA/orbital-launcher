// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QEventLoop>
#include <QHash>
#include <QObject>
#include <QTimer>
#include <QVariant>

#include <memory>
#include <optional>

#include "modplatform/atlauncher/ATLPackInstallTask.h"
#include "ui/pages/modplatform/technic/TechnicData.h"
#include "net/NetJob.h"
#include "tasks/Task.h"

class OrbitalTasks;
class QWidget;
class AtlOptionalModListModel;
class InstanceTask;
namespace Atl {
class ListModel;
}
namespace Ftb {
class ListModel;
}
namespace Technic {
class ListModel;
}
namespace FTBImportAPP {
class ListModel;
}
namespace FTB {
struct Modpack;
}

/**
 * Everything on the Discover tab that is not Modrinth/CurseForge: the non-API modpack sources
 * (ATLauncher, FTB, Technic, FTB App import), vanilla / loader instance creation, importing a
 * pack file or link, and the shared pieces of the "new instance" form (icons, groups).
 * Results use the same shape as OrbitalCatalog so the QML can treat both as one backend.
 */
class OrbitalSources : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList results READ results NOTIFY resultsChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY resultsChanged)
    Q_PROPERTY(bool hasMore READ hasMore NOTIFY resultsChanged)
    Q_PROPERTY(QString error READ error NOTIFY resultsChanged)
    Q_PROPERTY(QVariantList mcVersions READ mcVersions NOTIFY mcVersionsChanged)
    Q_PROPERTY(bool mcLoading READ mcLoading NOTIFY mcVersionsChanged)
    Q_PROPERTY(QString lastGroup READ lastGroup CONSTANT)

   public:
    OrbitalSources(OrbitalTasks* tasks, QWidget* dialogParent, QObject* parent = nullptr);
    ~OrbitalSources() override;

    QVariantList results() const { return m_results; }
    bool loading() const { return m_loading; }
    bool hasMore() const { return false; }
    QString error() const { return m_error; }
    QVariantList mcVersions() const { return m_mcVersions; }
    bool mcLoading() const { return m_mcLoading; }
    QString lastGroup() const;

    /** source: atl | ftb | technic | ftbapp */
    Q_INVOKABLE void search(const QString& query, const QString& kind, const QString& source, int sortIndex, const QString& instanceId);
    Q_INVOKABLE void loadMore() {}
    Q_INVOKABLE QVariantList sortMethods(const QString& source) const;
    Q_INVOKABLE void loadDetails(const QString& key);
    Q_INVOKABLE void loadVersions(const QString& key, const QString& instanceId);
    /** Creates the instance. name/group/icon come from the form; an empty icon means "use the pack logo". */
    Q_INVOKABLE void installPack(const QString& key, int versionIndex, const QString& name, const QString& group, const QString& icon);
    Q_INVOKABLE void browseFtbApp();

    // vanilla + loader
    Q_INVOKABLE void loadMcVersions(bool force = false);
    Q_INVOKABLE void loadLoaderVersions(const QString& loader, const QString& mcVersion);
    Q_INVOKABLE void createInstance(const QString& name, const QString& group, const QString& icon, const QString& mcVersion,
                                    const QString& loader, const QString& loaderVersion);

    // import
    Q_INVOKABLE QString pickImportFile();
    Q_INVOKABLE QString importSuggestedName(const QString& source) const;
    Q_INVOKABLE bool importPack(const QString& source, const QString& name, const QString& group, const QString& icon);

    // form helpers
    Q_INVOKABLE QVariantList icons() const;
    Q_INVOKABLE void rememberGroup(const QString& group);

    // ATLauncher optional mods (answers a blocking request from the install task)
    Q_INVOKABLE void atlToggleOptional(int row);
    Q_INVOKABLE void atlSelectRecommended();
    Q_INVOKABLE void atlClearOptional();
    Q_INVOKABLE void atlOptionalDone(bool ok);

   signals:
    void resultsChanged();
    void mcVersionsChanged();
    void detailsLoaded(const QString& key, const QVariantMap& details);
    void versionsLoaded(const QString& key, const QVariantList& versions);
    void loaderVersionsLoaded(const QString& loader, const QString& mcVersion, const QVariantList& versions);
    void message(const QString& text, bool error);
    void atlOptionalMods(const QString& packName, const QVariantList& mods);

   private:
    friend class AtlSupport;
    std::optional<QList<QString>> askOptionalMods(const ATLauncher::PackVersion& version, const QList<ATLauncher::VersionMod>& mods);
    QVariantList optionalModsList() const;
    void ensureModels();
    void rebuild();
    void runTask(InstanceTask* task, const QString& name, const QString& version, const QString& group, const QString& title,
                 const QString& icon, const QString& logoUrl, const QString& logoName);
    void fetchTechnicMeta(const QString& slug, std::function<void()> then);

    OrbitalTasks* m_tasks;
    QWidget* m_dialogParent;

    Atl::ListModel* m_atl = nullptr;
    Ftb::ListModel* m_ftb = nullptr;
    Technic::ListModel* m_technic = nullptr;
    FTBImportAPP::ListModel* m_ftbApp = nullptr;
    bool m_atlRequested = false, m_ftbRequested = false, m_ftbAppRequested = false;
    QTimer m_rebuildTimer;

    QString m_source = "atl", m_query;
    int m_sort = 0;
    QVariantList m_results;
    bool m_loading = false;
    QString m_error;
    QHash<QString, Technic::Modpack> m_technicPacks;  // slug -> pack with fetched metadata

    QVariantList m_mcVersions;
    bool m_mcLoading = false;
    Task::Ptr m_mcTask;
    QList<Task::Ptr> m_loaderTasks;

    // ATL optional mod prompt
    AtlOptionalModListModel* m_optModel = nullptr;
    QList<ATLauncher::VersionMod> m_optMods;
    QEventLoop* m_optLoop = nullptr;
    bool m_optOk = false;

    QList<Task::Ptr> m_jobs;
    void keepJob(Task::Ptr job);
};
