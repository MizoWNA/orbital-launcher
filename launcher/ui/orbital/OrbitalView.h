// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QElapsedTimer>
#include <QQuickWidget>
#include <QVector>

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
    Q_INVOKABLE void snapWindows(const QString& prefix);   // dev only: grabs every other visible top-level widget
    // dev hook: press and release a key in the scene, as if typed (key = Qt.Key_*, text for printable keys)
    // dev hook: logs frame-interval stats since the last call under `label`, then resets
    Q_INVOKABLE void frameStats(const QString& label);
    Q_INVOKABLE void key(int key, int modifiers = 0, const QString& text = QString());

   private:
    void setupDevHook(const QString& dir);

    OrbitalBridge* m_bridge;
    QString m_devDir;
    QElapsedTimer m_frameClock;
    QVector<double> m_frameMs;
    QVector<double> m_renderMs;
    qint64 m_lastFrameNs = 0;
    qint64 m_renderStartNs = 0;
};
