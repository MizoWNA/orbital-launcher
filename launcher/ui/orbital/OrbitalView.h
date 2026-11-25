// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QQuickWidget>

class MainWindow;
class OrbitalBridge;

/**
 * Hosts the Orbital QML shell inside the classic MainWindow. The window keeps running underneath
 * so every existing action and dialog stays available to the bridge.
 */
class OrbitalView : public QQuickWidget {
    Q_OBJECT
   public:
    explicit OrbitalView(MainWindow* window, QWidget* parent = nullptr);

    OrbitalBridge* bridge() const { return m_bridge; }

    /** Must run before the first QQuickWidget exists: picks the Basic controls style. */
    static void prepareEngine();

    /** Dev hook (ORBITAL_DEV_DIR set): save a frame of the shell as <dir>/<name>. */
    Q_INVOKABLE void snap(const QString& name);
    // dev hook: press and release a key in the scene, as if typed (key = Qt.Key_*, text for printable keys)
    Q_INVOKABLE void key(int key, int modifiers = 0, const QString& text = QString());

   private:
    void setupDevHook(const QString& dir);

    OrbitalBridge* m_bridge;
    QString m_devDir;
};
