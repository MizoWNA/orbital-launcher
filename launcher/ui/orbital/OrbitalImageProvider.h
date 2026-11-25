// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QQuickImageProvider>

/**
 * Serves launcher-owned images to QML:
 *   image://orbital/icon/<iconKey>            instance icons from the IconList
 *   image://orbital/face/<profileId or "-">   Minecraft account heads
 *   image://orbital/mod/<instanceId>/<kind>/<internalId>   resource icons (mods, packs)
 */
class OrbitalImageProvider : public QQuickImageProvider {
   public:
    OrbitalImageProvider();
    QPixmap requestPixmap(const QString& id, QSize* size, const QSize& requestedSize) override;
};
