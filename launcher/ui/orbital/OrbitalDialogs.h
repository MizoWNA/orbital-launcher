// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QObject>
#include <QVariantList>
#include <QVariantMap>

#include "java/JavaMetadata.h"
#include "meta/VersionList.h"

class BaseInstance;
class MainWindow;
class OrbitalBridge;
class OrbitalTasks;

/**
 * Back end for the Orbital sheets that replace the classic popup windows: the icon picker, the
 * export dialogs, shortcut creation, the Java downloader and the About panel. Everything here is
 * non-blocking; progress goes through the task pill and results come back as signals / toasts.
 * (OS file pickers are still used where a file has to be chosen or saved.)
 */
class OrbitalDialogs : public QObject {
    Q_OBJECT
   public:
    OrbitalDialogs(OrbitalBridge* bridge, MainWindow* window, QObject* parent = nullptr);

    // ---- icon picker
    // [{key, name, cat: modern|legacy|modpacks|custom, removable}]
    Q_INVOKABLE QVariantList icons() const;
    Q_INVOKABLE void addIcons();
    Q_INVOKABLE bool removeIcon(const QString& key);
    Q_INVOKABLE void openIconFolder(const QString& key);

    // ---- export (format: zip | mrpack | flame)
    // {ok, error, name, version, summary, author, optional, ram, defaultRam, entries: [{path, name, dir, checked}], extra}
    Q_INVOKABLE QVariantMap exportInfo(const QString& id, const QString& format) const;
    // opts: {name, version, summary, author, optional, ram, excluded: [paths], extra: "one path per line"}
    Q_INVOKABLE bool startExport(const QString& id, const QString& format, const QVariantMap& opts);

    // ---- shortcut
    Q_INVOKABLE QVariantMap shortcutInfo(const QString& id) const;
    // opts: {target: desktop|applications|other, name, kind: instance|world|server, world, server, account, icon}
    Q_INVOKABLE bool createShortcut(const QString& id, const QVariantMap& opts);

    // ---- Copy instance
    Q_INVOKABLE QVariantMap copyInfo(const QString& id) const;
    // opts: {name, group, icon, saves, playtime, options, resourcepacks, shaders, servers, mods, screenshots,
    //        link: copy|clone|hard|sym, recursive, dontLinkSaves}
    Q_INVOKABLE bool copyInstance(const QString& id, const QVariantMap& opts);

    // ---- Java downloader
    Q_INVOKABLE QVariantList javaVendors() const;
    Q_INVOKABLE void loadJavaMajors(const QString& vendor, bool force = false);
    Q_INVOKABLE void loadJavaBuilds(const QString& vendor, const QString& major, bool force = false);
    Q_INVOKABLE bool installJava(const QString& vendor, const QString& major, int build);

    // ---- about
    Q_INVOKABLE QVariantMap aboutInfo() const;

   signals:
    void iconsChanged();
    // list: [{id, label, recommended}]; error is empty on success
    void javaMajorsLoaded(const QString& vendor, const QVariantList& list, const QString& error);
    // list: [{index, name, type, version, time}]
    void javaBuildsLoaded(const QString& vendor, const QString& major, const QVariantList& list, const QString& error);
    void javaInstalled();

   private:
    BaseInstance* inst(const QString& id) const;
    void toast(const QString& text, bool error) const;

    OrbitalBridge* m_bridge;
    MainWindow* m_window;
    OrbitalTasks* m_tasks;
    QList<Java::MetadataPtr> m_builds;
    Meta::Version::Ptr m_buildsFor;
};
