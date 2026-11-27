// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QFileSystemWatcher>
#include <QObject>
#include <QSet>
#include <QVariantMap>

#include "tasks/ConcurrentTask.h"
#include "ui/dialogs/BlockedModsDialog.h"  // BlockedMod

/**
 * The matching half of BlockedModsDialog without any widgets: watches the downloads folders, hashes
 * what shows up and marks the blocked mods it finds. The in-window sheet shows its state.
 */
class OrbitalBlockedMods : public QObject {
    Q_OBJECT
   public:
    OrbitalBlockedMods(QList<BlockedMod>& mods, const QString& hashType, QObject* parent = nullptr);
    QVariantMap state() const;
    void openAll(bool missingOnly);
    void openOne(int i);
    void addFolder(const QString& dir);
    void addFile(const QString& path);
    void start();   // set up the watches + first scan (deferred so OS permission prompts show after the sheet)

   signals:
    void changed();

   private:
    void directoryChanged(const QString& path);
    void watchPath(const QString& path, bool recursive);
    void scanPaths();
    void scanPath(const QString& path, bool startTask);
    void runHashTask();
    void buildHashTask(const QString& path);
    void checkMatchHash(const QString& hash, const QString& path);
    bool checkValidPath(const QString& path);
    void validateMatchedMods();

    QList<BlockedMod>& m_mods;
    QFileSystemWatcher m_watcher;
    shared_qobject_ptr<ConcurrentTask> m_hashingTask;
    QSet<QString> m_pending;
    bool m_rehash = false;
    QString m_hashType;
};
