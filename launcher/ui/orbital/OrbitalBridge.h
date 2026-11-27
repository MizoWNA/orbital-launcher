// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <memory>

#include <functional>

#include <QObject>
#include <QTimer>
#include <QTimer>
#include <QMap>
#include <QVariant>

class MainWindow;
class BaseInstance;
class MinecraftInstance;
class OrbitalTasks;
class Task;
class OrbitalCatalog;
class OrbitalJava;
class OrbitalBlockedMods;
struct BlockedMod;
class OrbitalPrefs;
class QQmlEngine;

/**
 * Everything the Orbital QML shell can ask the launcher to do. It talks to the core models
 * directly for the common paths (instances, accounts, worlds, servers, screenshots,
 * settings), and hands off to MainWindow's existing actions or classic dialogs for the rest.
 */
class OrbitalBridge : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList instances READ instances NOTIFY instancesChanged)
    Q_PROPERTY(QStringList groups READ groups NOTIFY instancesChanged)
    Q_PROPERTY(QString selectedId READ selectedId NOTIFY selectedIdChanged)
    Q_PROPERTY(QVariantList accounts READ accounts NOTIFY accountsChanged)
    Q_PROPERTY(QVariantMap defaultAccount READ defaultAccount NOTIFY accountsChanged)
    Q_PROPERTY(QVariantList news READ news NOTIFY newsChanged)
    Q_PROPERTY(QObject* tasks READ tasksObject CONSTANT)
    Q_PROPERTY(QObject* catalog READ catalogObject CONSTANT)
    Q_PROPERTY(QString version READ version CONSTANT)
    Q_PROPERTY(QString launcherName READ launcherName CONSTANT)
    Q_PROPERTY(bool updaterEnabled READ updaterEnabled CONSTANT)
    Q_PROPERTY(int systemMemoryMB READ systemMemoryMB CONSTANT)
    Q_PROPERTY(bool canUndoTrash READ canUndoTrash NOTIFY instancesChanged)

   public:
    OrbitalBridge(MainWindow* window, QObject* parent = nullptr);

    QVariantList instances() const { return m_instances; }
    QStringList groups() const;
    QString selectedId() const { return m_selectedId; }
    QVariantList accounts() const;
    QVariantMap defaultAccount() const;
    QVariantList news() const;
    QObject* tasksObject() const;
    QObject* catalogObject() const;
    OrbitalTasks* tasks() const { return m_tasks; }
    QString version() const;
    QString launcherName() const;
    bool updaterEnabled() const;
    int systemMemoryMB() const;
    bool canUndoTrash() const;

    // ---- instances
    Q_INVOKABLE QVariantMap instance(const QString& id) const;
    Q_INVOKABLE void select(const QString& id);
    // fetch the instance's Java runtime into the shared library now (no-op if it's there)
    Q_INVOKABLE void ensureJava(const QString& id);
    Q_INVOKABLE void launch(const QString& id, const QString& mode = "normal");
    Q_INVOKABLE void launchWithAccount(const QString& id, int accountIndex);
    Q_INVOKABLE void launchToServer(const QString& id, const QString& address);
    Q_INVOKABLE void launchToWorld(const QString& id, const QString& worldFolder);
    Q_INVOKABLE void kill(const QString& id);
    Q_INVOKABLE void edit(const QString& id, const QString& page = QString());
    Q_INVOKABLE void openFolder(const QString& id, const QString& sub = QString());
    Q_INVOKABLE bool rename(const QString& id, const QString& newName);
    Q_INVOKABLE void changeIcon(const QString& id);
    Q_INVOKABLE void setGroup(const QString& id, const QString& group);
    Q_INVOKABLE void renameGroup(const QString& from, const QString& to);
    Q_INVOKABLE void copy(const QString& id);
    Q_INVOKABLE void exportInstance(const QString& id, const QString& format);
    Q_INVOKABLE void createShortcut(const QString& id);
    Q_INVOKABLE void remove(const QString& id);
    Q_INVOKABLE void undoTrash();
    Q_INVOKABLE void addInstance(const QString& page = QString());
    /** Classic "add instance" entry points land here in Orbital mode: no URL opens the in-shell Discover / create views, a local pack file is imported straight away. */
    void handleAddInstance(const QString& url, const QMap<QString, QString>& extra, const QString& page);
    Q_INVOKABLE void setIcon(const QString& id, const QString& iconKey);
    Q_INVOKABLE void importFile();
    Q_INVOKABLE void importUrls(const QVariantList& urls);
    Q_INVOKABLE void pickHeroImage(const QString& id);
    Q_INVOKABLE void clearHeroImage(const QString& id);
    Q_INVOKABLE void setPinned(const QString& id, bool pinned);
    Q_INVOKABLE void resetPlaytime(const QString& id);

    // ---- per-instance content
    Q_INVOKABLE QObject* resourceModel(const QString& id, const QString& kind);
    Q_INVOKABLE QVariantList worlds(const QString& id);
    Q_INVOKABLE bool deleteWorld(const QString& id, const QString& folder);
    Q_INVOKABLE QVariantList servers(const QString& id) const;
    Q_INVOKABLE bool addServer(const QString& id, const QString& name, const QString& address);
    Q_INVOKABLE bool editServer(const QString& id, int index, const QString& name, const QString& address);
    Q_INVOKABLE bool removeServer(const QString& id, int index);
    Q_INVOKABLE bool moveServer(const QString& id, int index, int delta);
    Q_INVOKABLE void pingServers(const QString& id);
    Q_INVOKABLE QVariantList screenshots(const QString& id) const;
    Q_INVOKABLE QVariantList allScreenshots() const;
    Q_INVOKABLE bool deleteScreenshot(const QString& path);
    Q_INVOKABLE void openPath(const QString& path);
    Q_INVOKABLE void openUrl(const QString& url);
    Q_INVOKABLE void copyImageToClipboard(const QString& path);
    Q_INVOKABLE void setScreenshotAsHero(const QString& id, const QString& path);
    Q_INVOKABLE QVariantList components(const QString& id);
    Q_INVOKABLE QString notes(const QString& id) const;
    Q_INVOKABLE void setNotes(const QString& id, const QString& text);
    Q_INVOKABLE QVariant instanceSetting(const QString& id, const QString& key) const;
    Q_INVOKABLE void setInstanceSetting(const QString& id, const QString& key, const QVariant& value);
    Q_INVOKABLE QVariant globalSetting(const QString& key) const;
    Q_INVOKABLE void setGlobalSetting(const QString& key, const QVariant& value);
    Q_INVOKABLE void browseJava(const QString& id);

    // ---- accounts
    Q_INVOKABLE void setDefaultAccount(int index);
    Q_INVOKABLE void manageAccounts();
    Q_INVOKABLE void manageSkins();

    // ---- launcher
    Q_INVOKABLE void openSettings(const QString& page = QString());
    Q_INVOKABLE void openLauncherFolder(const QString& which);
    Q_INVOKABLE void checkForUpdates();
    Q_INVOKABLE void reloadNews();
    Q_INVOKABLE void about();
    Q_INVOKABLE void openHelp(const QString& which);
    Q_INVOKABLE void clearMetadata();
    Q_INVOKABLE void setClassicUi(bool classic);
    Q_INVOKABLE QString formatDuration(qint64 seconds) const;
    Q_INVOKABLE QString formatRelative(qint64 msecsSinceEpoch) const;
    Q_INVOKABLE void dialogAnswered(int id, bool ok, const QString& value);

    /** Blocking in-shell dialogs for legacy synchronous code paths (nested event loop, no widget popup). */
    bool askConfirm(const QString& title, const QString& body, const QString& okText, bool danger = false);
    QString askPrompt(const QString& title, const QString& label, const QString& value, const QString& okText, bool* accepted);
    /** Pick one of several options (key, label). Returns the key, or an empty string when cancelled. */
    QString askChoice(const QString& title, const QString& body, const QList<QPair<QString, QString>>& options);
    /** Checklist: items are {key, label, note, on}. Returns false when cancelled; `selected` gets the checked keys. */
    bool askChecklist(const QString& title, const QString& body, const QVariantList& items, const QString& okText, QStringList* selected);
    /** Blocked-mods helper: watches the downloads folders and marks mods as they appear. Returns false on cancel. */
    bool askBlockedMods(const QString& title, const QString& body, QList<BlockedMod>& mods, const QString& hashType);
    Q_INVOKABLE QVariantMap blockedState() const;
    Q_INVOKABLE void blockedStart();
    Q_INVOKABLE void blockedOpen(int index);
    Q_INVOKABLE void blockedOpenMissing();
    Q_INVOKABLE void blockedAddFolder();
    Q_INVOKABLE void blockedAddFile();
    /** Waits for a (tracked, possibly already running) task while showing it in the task pill. Returns true on success. */
    bool waitForTask(Task* task, const QString& title);

   signals:
    void blockedChanged();
    void dialogRequested(int id, const QString& mode, const QString& title, const QString& body, const QString& okText, bool danger, const QString& value);
    void instancesChanged();
    void selectedIdChanged();
    void accountsChanged();
    void newsChanged();
    void serverPinged(const QString& id, int index, int players);
    void serversChanged(const QString& id);
    void worldsChanged(const QString& id);
    void screenshotsChanged();
    void heroChanged(const QString& id);
    void toast(const QString& text, bool error);
    void classicUiRequested(bool classic);
    void hubRequested(const QString& id, const QString& tab);
    /** The game exited abnormally (exitCode is -1 when unknown). */
    void crashed(const QString& id, int exitCode);
    // in-shell sheets that replace classic dialogs: kind = icon | export | shortcut | about | news | java | create
    void sheetRequested(const QString& kind, const QString& id, const QString& arg);   // open an instance's hub inside the shell

   private:
    BaseInstance* inst(const QString& id) const;
    MinecraftInstance* mcInst(const QString& id) const;
    bool selectInClassic(const QString& id);
    struct DialogResult { bool done = false; bool ok = false; QString value; };
    QHash<int, DialogResult> m_dialogs;
    int m_nextDialog = 1;
    OrbitalBlockedMods* m_blocked = nullptr;
    bool runDialog(const QString& mode, const QString& title, const QString& body, const QString& okText, bool danger, QString* value);
    QVariantMap buildInstance(BaseInstance* instance) const;
    QString heroFor(BaseInstance* instance) const;
    void requestBanner(BaseInstance* instance) const;
    void withJava(const QString& id, std::function<void()> launchFn);
    void scheduleRebuild();
    void rebuild();

    MainWindow* m_window;
    OrbitalTasks* m_tasks;
    OrbitalCatalog* m_catalog;
    OrbitalJava* m_java;
    QVariantList m_instances;
    QString m_selectedId;
    QTimer m_syncSelectionTimer;   // persists the focused instance once the row has been still for a while
    QTimer m_rebuildTimer;
    mutable QSet<QString> m_bannerRequested;
};
