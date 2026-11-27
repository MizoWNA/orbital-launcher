// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QImage>
#include <QObject>
#include <QVariantList>
#include <QVariantMap>
#include <memory>

#include "minecraft/auth/MinecraftAccount.h"

class MainWindow;
class OrbitalTasks;
class SkinList;

/**
 * Back end of the native skin manager and of the 3D skin preview. Everything is non-blocking:
 * uploads and downloads run as tracked tasks (task pill), results come back as signals.
 *
 * The preview never needs the account to have a skin: when there is none (offline accounts,
 * Ely.by without a skin, nothing fetched yet) the image provider hands out a generated
 * Steve-style / Alex-style default, picked from the profile id like the game does.
 */
class OrbitalSkins : public QObject {
    Q_OBJECT
    Q_PROPERTY(int rev READ rev NOTIFY changed)
   public:
    OrbitalSkins(OrbitalTasks* tasks, MainWindow* window, QObject* parent = nullptr);

    int rev() const { return m_rev; }

    // ---- shared with the image provider (skin/... and cape/... ids)
    /** 64x64 ARGB skin; legacy 64x32 skins are expanded and HD skins scaled down. */
    static QImage normalizedSkin(const QImage& raw);
    static QImage normalizedCape(const QImage& raw);
    static QImage defaultSkin(bool slim);
    static bool defaultIsSlim(const QString& profileId);
    /** Skin of the account at index (or by profile id), normalized; the generated default when it has none. */
    static QImage accountSkin(const QString& key, bool* isDefault = nullptr);

    // ---- account view
    // {index, name, kind: msa|ely|offline, canUpload, slim, capeId, skinUrl, capeUrl, capes: [{id, alias, url}], note}
    Q_INVOKABLE QVariantMap info(int account);
    // local library: [{key, name, url, slim, capeId, active}]
    Q_INVOKABLE QVariantList library(int account);
    Q_INVOKABLE void openFolder();
    Q_INVOKABLE void openElySkins();
    Q_INVOKABLE void refreshRemote(int account);

    // ---- library edits
    Q_INVOKABLE QString addFile();                                  // OS file picker, returns the new key or ""
    Q_INVOKABLE void addUrl(int account, const QString& url);       // download a PNG
    Q_INVOKABLE void addUser(int account, const QString& name);     // copy another player's skin
    Q_INVOKABLE bool renameSkin(int account, const QString& key, const QString& newName);
    Q_INVOKABLE bool deleteSkin(int account, const QString& key);
    Q_INVOKABLE void setSkinModel(int account, const QString& key, bool slim);
    Q_INVOKABLE void setSkinCape(int account, const QString& key, const QString& capeId);

    // ---- account changes (Microsoft only)
    Q_INVOKABLE void apply(int account, const QString& key, bool slim, const QString& capeId);
    Q_INVOKABLE void reset(int account);

   signals:
    void changed();
    void message(const QString& text, bool error);
    void applied(int account, bool ok);
    void added(const QString& key);

   private:
    MinecraftAccountPtr accountAt(int index) const;
    SkinList* listFor(int account);
    QString capesDir() const;
    void bump();

    OrbitalTasks* m_tasks;
    MainWindow* m_window;
    std::unique_ptr<SkinList> m_list;
    QString m_listAccount;
    int m_rev = 0;
};
