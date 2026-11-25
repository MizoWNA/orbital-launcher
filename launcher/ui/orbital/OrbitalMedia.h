// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QObject>
#include <QVariantMap>

class OrbitalBridge;

/**
 * Server status pings (MOTD, version, players, favicon, latency) and the screenshot helpers
 * the classic ScreenshotsPage has: file info, rename, copy file(s), Imgur upload.
 * Registered to QML as `media`.
 */
class OrbitalMedia : public QObject {
    Q_OBJECT
   public:
    OrbitalMedia(OrbitalBridge* bridge, QObject* parent = nullptr);

    // ---- servers
    /** Ping `address`; emits pinged(key, status). status: online, players, max, motd, version, favicon, ping (ms), sample */
    Q_INVOKABLE void ping(const QString& key, const QString& address);

    // ---- screenshots
    /** {width, height, size (bytes), sizeText, resolution, date} */
    Q_INVOKABLE QVariantMap imageInfo(const QString& path) const;
    /** Rename (base name without extension). Returns the new path, or empty on failure (a toast explains). */
    Q_INVOKABLE QString renameScreenshot(const QString& path, const QString& newBaseName);
    Q_INVOKABLE void copyFiles(const QStringList& paths);
    /** Upload to Imgur (several become an album). Result arrives through uploadFinished. */
    Q_INVOKABLE void uploadImgur(const QStringList& paths);
    Q_INVOKABLE QString imgurHost() const;
    Q_INVOKABLE void copyText(const QString& text);
    Q_INVOKABLE QString fileUrl(const QString& path) const;

   signals:
    void pinged(const QString& key, const QVariantMap& status);
    void uploadFinished(bool ok, const QString& link, const QString& error);

   private:
    OrbitalBridge* m_bridge;
};
