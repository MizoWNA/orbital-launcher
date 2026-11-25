// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QAbstractListModel>
#include <QHash>
#include <QPointer>
#include <QSet>
#include <QTimer>
#include <QVariant>

#include <memory>

#include "QObjectPtr.h"
#include "tasks/Task.h"

class BaseInstance;
class MinecraftInstance;
class OrbitalTasks;
class PackProfile;
class QWidget;
class LogModel;
class ResourceFolderModel;
struct UpdateJob;

/**
 * The live Minecraft log of one instance, as a flat list for QML. It follows the instance's launch
 * task: a new launch swaps in that run's LogModel, the same one the classic Minecraft Log page shows.
 */
class OrbitalLogModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(bool attached READ attached NOTIFY attachedChanged)
    Q_PROPERTY(bool tracking READ tracking WRITE setTracking NOTIFY trackingChanged)
   public:
    enum Roles { TextRole = Qt::UserRole + 1, LevelRole };
    OrbitalLogModel(BaseInstance* inst, QObject* parent = nullptr);

    int rowCount(const QModelIndex& parent = {}) const override;
    QVariant data(const QModelIndex& index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;
    int count() const { return rowCount(); }
    bool attached() const { return m_source != nullptr; }
    bool tracking() const;
    void setTracking(bool on);

    /** Next row at/after (or before) `from` whose text contains `needle`, wrapping; -1 if none. */
    Q_INVOKABLE int find(const QString& needle, int from, bool reverse) const;
    Q_INVOKABLE QString plainText() const;
    Q_INVOKABLE void clear();
    Q_INVOKABLE void copyAll();

   signals:
    void countChanged();
    void attachedChanged();
    void trackingChanged();

   private:
    void attach(class LaunchTask* task);

    QPointer<BaseInstance> m_inst;
    shared_qobject_ptr<LogModel> m_source;
    bool m_tracking = true;
};

/**
 * Everything the instance hub needs beyond OrbitalBridge: native update checks for installed content,
 * the full component (version) editor, logs, worlds and the per-instance settings the classic
 * Settings page offers. All calls take an instance id.
 */
class OrbitalHub : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool checkingUpdates READ checkingUpdates NOTIFY checkingUpdatesChanged)
   public:
    OrbitalHub(OrbitalTasks* tasks, QWidget* dialogParent, QObject* parent = nullptr);
    ~OrbitalHub() override;

    bool checkingUpdates() const { return m_checking; }

    // ---- installed content: updates
    /** Find newer versions of an instance's mods / packs. Result arrives as updatesChecked. */
    Q_INVOKABLE void checkUpdates(const QString& id, const QString& kind);
    /** Download the picked updates (indexes into the last updatesChecked list). */
    Q_INVOKABLE void applyUpdates(const QString& id, const QString& kind, const QVariantList& picked);
    Q_INVOKABLE bool hasKind(const QString& id, const QString& kind) const;
    Q_INVOKABLE QString folderPath(const QString& id, const QString& kind) const;

    // ---- version / components
    Q_INVOKABLE QVariantList components(const QString& id);
    Q_INVOKABLE void loadVersions(const QString& id, const QString& uid);
    Q_INVOKABLE bool setComponentVersion(const QString& id, const QString& uid, const QString& version);
    Q_INVOKABLE bool setComponentEnabled(const QString& id, const QString& uid, bool on);
    Q_INVOKABLE bool removeComponent(const QString& id, const QString& uid);
    Q_INVOKABLE void moveComponent(const QString& id, const QString& uid, int delta);
    Q_INVOKABLE bool customizeComponent(const QString& id, const QString& uid);
    Q_INVOKABLE bool revertComponent(const QString& id, const QString& uid);
    Q_INVOKABLE void editComponent(const QString& id, const QString& uid);
    Q_INVOKABLE QString reloadComponents(const QString& id);
    Q_INVOKABLE void downloadAll(const QString& id);
    Q_INVOKABLE bool addEmptyComponent(const QString& id, const QString& uid, const QString& name);
    Q_INVOKABLE void addFiles(const QString& id, const QString& what);  // jarmod | replacejar | components | agents
    Q_INVOKABLE QVariantList loaderChoices(const QString& id) const;     // installable loaders for this Minecraft

    // ---- logs
    Q_INVOKABLE QObject* logModel(const QString& id);
    Q_INVOKABLE QVariantList logFiles(const QString& id) const;
    Q_INVOKABLE QStringList readLogFile(const QString& id, const QString& rel) const;
    Q_INVOKABLE bool deleteLogFile(const QString& id, const QString& rel);
    Q_INVOKABLE void openLogFolder(const QString& id);
    /** Upload text (or, with `rel`, a log file) to the configured paste service; result via pasteUploaded. */
    Q_INVOKABLE QString pasteService() const;
    Q_INVOKABLE void uploadText(const QString& title, const QString& text);
    Q_INVOKABLE void uploadLogFile(const QString& id, const QString& rel);
    Q_INVOKABLE void copyText(const QString& text);

    // ---- worlds
    Q_INVOKABLE bool renameWorld(const QString& id, const QString& folder, const QString& name);
    Q_INVOKABLE bool copyWorld(const QString& id, const QString& folder, const QString& name);
    Q_INVOKABLE bool resetWorldIcon(const QString& id, const QString& folder);
    Q_INVOKABLE void addWorlds(const QString& id);
    Q_INVOKABLE void addWorldFolder(const QString& id);
    Q_INVOKABLE void exportWorld(const QString& id, const QString& folder);
    Q_INVOKABLE void backupWorld(const QString& id, const QString& folder);
    Q_INVOKABLE bool quickPlaySingleplayer(const QString& id) const;

    // ---- per-instance settings
    Q_INVOKABLE void resetSettings(const QString& id, const QStringList& keys);
    Q_INVOKABLE QVariantList envVars(const QString& id) const;
    Q_INVOKABLE void setEnvVars(const QString& id, const QVariantList& vars);
    Q_INVOKABLE int instanceAccount(const QString& id) const;  // index into bridge.accounts, -1 if none
    Q_INVOKABLE void setInstanceAccount(const QString& id, int index);
    Q_INVOKABLE QVariantList downloadLoaders(const QString& id) const;  // [{key,label,on}] effective set
    Q_INVOKABLE void setDownloadLoaders(const QString& id, const QStringList& keys);
    Q_INVOKABLE QString browseFile(const QString& title, const QString& current) const;
    Q_INVOKABLE QString browseFolder(const QString& title, const QString& current) const;
    Q_INVOKABLE QString javaProblem(const QString& id) const;

   signals:
    void checkingUpdatesChanged();
    void updatesChecked(const QString& id, const QString& kind, const QVariantList& items, const QVariantList& failed, const QString& error);
    void updatesApplied(const QString& id, const QString& kind, bool ok, const QString& error);
    void componentsChanged(const QString& id);
    void versionsLoaded(const QString& id, const QString& uid, const QVariantList& versions);
    void worldsChanged(const QString& id);
    void pasteUploaded(const QString& title, const QString& url, const QString& error);
    void message(const QString& text, bool error);

   private:
    BaseInstance* inst(const QString& id) const;
    MinecraftInstance* mcInst(const QString& id) const;
    void watchProfile(MinecraftInstance* mi);
    void ensureMetadata(std::shared_ptr<UpdateJob> job);
    void runChecks(std::shared_ptr<UpdateJob> job);
    void finishChecks(std::shared_ptr<UpdateJob> job);
    void upload(const QString& title, const QString& text);
    QString logPath(const QString& id, const QString& rel) const;

    OrbitalTasks* m_tasks;
    QWidget* m_dialogParent;
    bool m_checking = false;
    QHash<QString, std::shared_ptr<UpdateJob>> m_jobs;  // by "id/kind"
    QSet<PackProfile*> m_watched;
};
