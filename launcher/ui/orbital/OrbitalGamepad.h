// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QHash>
#include <QObject>
#include <QPointer>

class QTimer;
class QQuickWidget;

/**
 * Controller input for Orbital. Reads gamepads through SDL3 (when the build has it) and turns them
 * into the same key presses the keyboard uses, so every screen that works with arrows / Enter / Esc
 * works with a pad without knowing pads exist:
 *
 *   D-pad, left stick -> arrows (held: repeats)    confirm (✕ / A) -> Enter    back (○ / B) -> Esc
 *   north (△ / Y) -> "/" search                     west (□ / X) -> Delete      Start (☰) -> Menu (options)
 *   L1 / R1 -> Q / E (tabs)                          L2 / R2 -> Page Up / Page Down
 *
 * Nintendo pads swap confirm and back to match their labels (A on the right).
 * Input is only delivered while the launcher is the active application, so a pad used in-game
 * never drives the launcher behind it. `usingPad` tracks whether the last input came from a pad,
 * which the hint bar uses to show controller glyphs automatically.
 */
class OrbitalGamepad : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool connected READ connected NOTIFY padChanged)
    Q_PROPERTY(QString name READ name NOTIFY padChanged)
    Q_PROPERTY(QString style READ style NOTIFY padChanged)  // "xbox" | "playstation" | "nintendo"
    Q_PROPERTY(bool usingPad READ usingPad NOTIFY usingPadChanged)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
   public:
    explicit OrbitalGamepad(QObject* parent = nullptr);
    ~OrbitalGamepad() override;

    bool available() const { return m_available; }
    bool connected() const { return !m_pads.isEmpty(); }
    QString name() const { return m_name; }
    QString style() const { return m_style; }
    bool usingPad() const { return m_usingPad; }
    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    // where keys go when no widget has focus (e.g. the window isn't active and a test simulates input)
    void setFallbackView(QQuickWidget* view) { m_view = view; }

    // dev hook / tests: act as if a pad button went down or up ("confirm", "back", "up", "l1", ...)
    Q_INVOKABLE void simulate(const QString& button, bool down);

    enum Button { Up, Down, Left, Right, Confirm, Back, North, West, Menu, L1, R1, L2, R2, ButtonCount };

   signals:
    void padChanged();
    void usingPadChanged();
    void enabledChanged();

   protected:
    bool eventFilter(QObject* watched, QEvent* event) override;

   private:
    void poll();
    void press(Button b, bool down, bool force = false);
    void sendKey(Button b, bool down, bool autoRepeat);
    void repeat();
    void setUsingPad(bool on);
    void refreshPadInfo(quint32 id);
    void releaseAll();
    void updateAxis(int axis, int value);

    bool m_available = false;
    bool m_enabled = true;
    bool m_usingPad = false;
    QString m_name;
    QString m_style = "xbox";
    QHash<quint32, void*> m_pads;  // SDL joystick id -> SDL_Gamepad*
    bool m_held[ButtonCount] = {};
    int m_rawX = 0, m_rawY = 0;      // left stick of the pad in use
    Button m_stickDir = ButtonCount; // arrow the stick is holding, if any
    quint32 m_current = 0;           // pad that sent the last input (its type picks the glyphs)
    Button m_repeatButton = ButtonCount;
    QTimer* m_pollTimer = nullptr;
    QTimer* m_repeatTimer = nullptr;
    QPointer<QQuickWidget> m_view;
};
