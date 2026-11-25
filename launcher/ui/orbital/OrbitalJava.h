// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QHash>
#include <functional>
#include <QList>
#include <QObject>
#include <QSet>
#include <QVariantMap>

class BaseInstance;
class OrbitalTasks;

/**
 * Seamless Java: every instance gets the Java runtime it needs ahead of time, so Play never stalls
 * on a download. Runtimes live in one shared library (APPLICATION->javaPath(), one folder per Mojang
 * runtime name, e.g. "java-runtime-delta"), so packs on the same Minecraft generation reuse them.
 *
 * Provisioning runs silently through OrbitalTasks (the task pill) when an instance is created or
 * imported, and at startup for recently played instances. The classic AutoInstallJava launch step
 * stays in place as the fallback and points the instance at the runtime when it launches.
 *
 * Only active when the global "AutomaticJavaSwitch" and "AutomaticJavaDownload" settings are on,
 * the build has the Java downloader, and the instance doesn't use a Java path the user picked.
 */
class OrbitalJava : public QObject {
    Q_OBJECT
   public:
    OrbitalJava(OrbitalTasks* tasks, QObject* parent = nullptr);

    struct Requirement {
        QString name;          // Mojang runtime name, e.g. "java-runtime-delta"
        QList<int> majors;     // compatible major versions, preferred first
        bool known() const { return !name.isEmpty() && !majors.isEmpty(); }
    };

    static bool enabled();
    static bool usesManualJava(BaseInstance* inst);
    static QString runtimeBinary(const QString& runtimeName);
    // a runtime folder counts only once its download finished: we drop a marker in while it's being
    // written, so a download cut short (app quit, crash) is never mistaken for a working Java
    static QString incompleteMarker(const QString& runtimeName);
    static bool isInstalled(const QString& runtimeName);
    // from the cached Minecraft metadata; empty when that version's meta isn't cached yet
    static Requirement requirementFor(const QString& mcVersion);

    // {major, runtime, state: "ready" | "installing" | "missing" | "manual" | "off" | "unknown"}
    QVariantMap statusFor(BaseInstance* inst, const QString& mcVersion) const;

    // queue a silent download of the instance's runtime if it isn't in the library yet
    Q_INVOKABLE void ensure(const QString& instanceId);
    bool isInstalling(const QString& instanceId) const;
    // run fn once the instance's runtime download finishes (whether it worked or not)
    void whenReady(const QString& instanceId, std::function<void()> fn);
    void ensureFor(BaseInstance* inst, const QString& mcVersion);

   signals:
    void changed(const QString& instanceId);

   private:
    void cleanPartialRuntimes();
    void onInstancesChanged();
    void warmRecent();
    void runNext();

    struct Job {
        QString key;
        QString mcVersion;
        QString title;
    };
    OrbitalTasks* m_tasks;
    QList<Job> m_queue;
    QHash<QString, QList<std::function<void()>>> m_waiters;  // instance id -> callbacks
    bool m_busy = false;
    QSet<QString> m_knownIds;
    QHash<QString, QSet<QString>> m_installing;  // runtime name (or "mc:<version>" before it's known) -> waiting instance ids
};
