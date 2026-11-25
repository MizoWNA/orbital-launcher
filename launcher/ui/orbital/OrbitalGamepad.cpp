// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalGamepad.h"

#include <QApplication>
#include <QDebug>
#include <QKeyEvent>
#include <QQuickWidget>
#include <QQuickWindow>
#include <QTimer>
#include <QWidget>

#include "OrbitalPrefs.h"

#if __has_include(<SDL3/SDL.h>)
#define ORBITAL_HAVE_SDL3
#include <SDL3/SDL.h>
#endif

namespace {
constexpr int kPollActiveMs = 8;      // ~120 Hz while the launcher is in front
constexpr int kPollIdleMs = 250;      // just keep hot-plug and SDL's queue moving otherwise
constexpr int kRepeatDelayMs = 360;   // held direction: first repeat
constexpr int kRepeatRateMs = 85;     // then one step every
constexpr int kStickPress = 16000;    // of 32767
constexpr int kStickRelease = 9000;
constexpr int kTriggerPress = 20000;
constexpr int kTriggerRelease = 9000;

int keyFor(OrbitalGamepad::Button b)
{
    switch (b) {
        case OrbitalGamepad::Up: return Qt::Key_Up;
        case OrbitalGamepad::Down: return Qt::Key_Down;
        case OrbitalGamepad::Left: return Qt::Key_Left;
        case OrbitalGamepad::Right: return Qt::Key_Right;
        case OrbitalGamepad::Confirm: return Qt::Key_Return;
        case OrbitalGamepad::Back: return Qt::Key_Escape;
        case OrbitalGamepad::North: return Qt::Key_Slash;
        case OrbitalGamepad::West: return Qt::Key_Delete;
        case OrbitalGamepad::Menu: return Qt::Key_Menu;
        case OrbitalGamepad::L1: return Qt::Key_Q;
        case OrbitalGamepad::R1: return Qt::Key_E;
        case OrbitalGamepad::L2: return Qt::Key_PageUp;
        case OrbitalGamepad::R2: return Qt::Key_PageDown;
        case OrbitalGamepad::ButtonCount: break;
    }
    return 0;
}

bool isArrow(OrbitalGamepad::Button b)
{
    return b == OrbitalGamepad::Up || b == OrbitalGamepad::Down || b == OrbitalGamepad::Left || b == OrbitalGamepad::Right;
}
}  // namespace

OrbitalGamepad::OrbitalGamepad(QObject* parent) : QObject(parent)
{
    m_enabled = OrbitalPrefs::instance()->get("gamepad", true).toBool();
    connect(OrbitalPrefs::instance(), &OrbitalPrefs::changed, this, [this](const QString& key) {
        if (key == "gamepad")
            setEnabled(OrbitalPrefs::instance()->get("gamepad", true).toBool());
    });

    m_repeatTimer = new QTimer(this);
    m_repeatTimer->setSingleShot(true);
    connect(m_repeatTimer, &QTimer::timeout, this, &OrbitalGamepad::repeat);

    // any real keyboard or mouse input switches the hints back to keyboard glyphs
    qApp->installEventFilter(this);

#ifdef ORBITAL_HAVE_SDL3
    SDL_SetHint(SDL_HINT_NO_SIGNAL_HANDLERS, "1");  // Qt owns SIGINT/SIGTERM
    SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1");  // we gate on Qt's focus ourselves
    if (!SDL_InitSubSystem(SDL_INIT_GAMEPAD)) {
        qWarning() << "Orbital: controller support unavailable:" << SDL_GetError();
        return;
    }
    m_available = true;
    m_pollTimer = new QTimer(this);
    m_pollTimer->setTimerType(Qt::PreciseTimer);
    connect(m_pollTimer, &QTimer::timeout, this, &OrbitalGamepad::poll);
    auto retime = [this] {
        const bool active = m_enabled && qApp->applicationState() == Qt::ApplicationActive;
        m_pollTimer->start(active ? kPollActiveMs : kPollIdleMs);
        if (!active)
            releaseAll();
    };
    connect(qApp, &QGuiApplication::applicationStateChanged, this, retime);
    connect(this, &OrbitalGamepad::enabledChanged, this, retime);
    retime();
#endif
}

OrbitalGamepad::~OrbitalGamepad()
{
#ifdef ORBITAL_HAVE_SDL3
    if (m_available) {
        for (void* pad : std::as_const(m_pads))
            SDL_CloseGamepad(static_cast<SDL_Gamepad*>(pad));
        m_pads.clear();
        SDL_QuitSubSystem(SDL_INIT_GAMEPAD);
    }
#endif
}

void OrbitalGamepad::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    if (!on) {
        releaseAll();
        setUsingPad(false);
    }
    emit enabledChanged();
}

void OrbitalGamepad::setUsingPad(bool on)
{
    if (on == m_usingPad)
        return;
    m_usingPad = on;
    emit usingPadChanged();
}

void OrbitalGamepad::releaseAll()
{
    m_repeatTimer->stop();
    m_repeatButton = ButtonCount;
    m_stickDir = ButtonCount;
    m_rawX = m_rawY = 0;
    for (bool& h : m_held)
        h = false;
}

void OrbitalGamepad::refreshPadInfo(quint32 id)
{
#ifdef ORBITAL_HAVE_SDL3
    QString name, style = "xbox";
    if (auto pad = static_cast<SDL_Gamepad*>(m_pads.value(id))) {
        name = QString::fromUtf8(SDL_GetGamepadName(pad));
        switch (SDL_GetGamepadType(pad)) {
            case SDL_GAMEPAD_TYPE_PS3:
            case SDL_GAMEPAD_TYPE_PS4:
            case SDL_GAMEPAD_TYPE_PS5:
                style = "playstation";
                break;
            case SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_PRO:
            case SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_LEFT:
            case SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_RIGHT:
            case SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_PAIR:
                style = "nintendo";
                break;
            default:
                break;
        }
    }
    m_current = id;
    if (name != m_name || style != m_style) {
        m_name = name;
        m_style = style;
        emit padChanged();
    }
#else
    Q_UNUSED(id)
#endif
}

void OrbitalGamepad::poll()
{
#ifdef ORBITAL_HAVE_SDL3
    const bool live = m_enabled && qApp->applicationState() == Qt::ApplicationActive;
    SDL_Event e;
    while (SDL_PollEvent(&e)) {
        switch (e.type) {
            case SDL_EVENT_GAMEPAD_ADDED: {
                const quint32 id = e.gdevice.which;
                if (!m_pads.contains(id))
                    if (SDL_Gamepad* pad = SDL_OpenGamepad(id)) {
                        m_pads.insert(id, pad);
                        refreshPadInfo(id);
                        if (m_pads.size() == 1)
                            emit padChanged();  // connected flips
                    }
                break;
            }
            case SDL_EVENT_GAMEPAD_REMOVED: {
                const quint32 id = e.gdevice.which;
                if (void* pad = m_pads.take(id)) {
                    SDL_CloseGamepad(static_cast<SDL_Gamepad*>(pad));
                    if (id == m_current)
                        releaseAll();
                    if (m_pads.isEmpty()) {
                        m_name.clear();
                        setUsingPad(false);
                        emit padChanged();
                    } else if (id == m_current) {
                        refreshPadInfo(m_pads.constBegin().key());
                    }
                }
                break;
            }
            case SDL_EVENT_GAMEPAD_BUTTON_DOWN:
            case SDL_EVENT_GAMEPAD_BUTTON_UP: {
                if (!live)
                    break;
                const bool down = e.type == SDL_EVENT_GAMEPAD_BUTTON_DOWN;
                if (down && e.gbutton.which != m_current)
                    refreshPadInfo(e.gbutton.which);
                const bool nintendo = m_style == "nintendo";  // A sits on the east face there
                Button b = ButtonCount;
                switch (e.gbutton.button) {
                    case SDL_GAMEPAD_BUTTON_DPAD_UP: b = Up; break;
                    case SDL_GAMEPAD_BUTTON_DPAD_DOWN: b = Down; break;
                    case SDL_GAMEPAD_BUTTON_DPAD_LEFT: b = Left; break;
                    case SDL_GAMEPAD_BUTTON_DPAD_RIGHT: b = Right; break;
                    case SDL_GAMEPAD_BUTTON_SOUTH: b = nintendo ? Back : Confirm; break;
                    case SDL_GAMEPAD_BUTTON_EAST: b = nintendo ? Confirm : Back; break;
                    case SDL_GAMEPAD_BUTTON_NORTH: b = North; break;
                    case SDL_GAMEPAD_BUTTON_WEST: b = West; break;
                    case SDL_GAMEPAD_BUTTON_START: b = Menu; break;
                    case SDL_GAMEPAD_BUTTON_LEFT_SHOULDER: b = L1; break;
                    case SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER: b = R1; break;
                    default: break;
                }
                if (b != ButtonCount)
                    press(b, down);
                break;
            }
            case SDL_EVENT_GAMEPAD_AXIS_MOTION:
                if (live && e.gaxis.which == m_current)
                    updateAxis(e.gaxis.axis, e.gaxis.value);
                else if (live && qAbs(int(e.gaxis.value)) > kStickPress) {
                    refreshPadInfo(e.gaxis.which);  // another pad took over
                    updateAxis(e.gaxis.axis, e.gaxis.value);
                }
                break;
            default:
                break;
        }
    }
#endif
}

void OrbitalGamepad::updateAxis(int axis, int value)
{
#ifdef ORBITAL_HAVE_SDL3
    if (axis == SDL_GAMEPAD_AXIS_LEFT_TRIGGER || axis == SDL_GAMEPAD_AXIS_RIGHT_TRIGGER) {
        const Button b = axis == SDL_GAMEPAD_AXIS_LEFT_TRIGGER ? L2 : R2;
        if (!m_held[b] && value > kTriggerPress)
            press(b, true);
        else if (m_held[b] && value < kTriggerRelease)
            press(b, false);
        return;
    }
    if (axis == SDL_GAMEPAD_AXIS_LEFTX)
        m_rawX = value;
    else if (axis == SDL_GAMEPAD_AXIS_LEFTY)
        m_rawY = value;
    else
        return;

    // one direction at a time (the dominant axis), with hysteresis so a resting stick never jitters
    Button want = m_stickDir;
    const int ax = qAbs(m_rawX), ay = qAbs(m_rawY);
    auto along = [&](Button b) { return (b == Left || b == Right) ? ax : ay; };
    if (want != ButtonCount && along(want) < kStickRelease)
        want = ButtonCount;
    if (want == ButtonCount && qMax(ax, ay) > kStickPress)
        want = ax >= ay ? (m_rawX < 0 ? Left : Right) : (m_rawY < 0 ? Up : Down);
    if (want != m_stickDir) {
        if (m_stickDir != ButtonCount)
            press(m_stickDir, false);
        m_stickDir = want;
        if (want != ButtonCount)
            press(want, true);
    }
#else
    Q_UNUSED(axis)
    Q_UNUSED(value)
#endif
}

void OrbitalGamepad::simulate(const QString& button, bool down)
{
    static const QHash<QString, Button> names = {
        { "up", Up },         { "down", Down },   { "left", Left }, { "right", Right }, { "confirm", Confirm },
        { "back", Back },     { "north", North }, { "west", West }, { "menu", Menu },   { "l1", L1 },
        { "r1", R1 },         { "l2", L2 },       { "r2", R2 },
    };
    if (names.contains(button))
        press(names.value(button), down, true);
}

void OrbitalGamepad::press(Button b, bool down, bool force)
{
    if (!force && !m_enabled)
        return;
    if (m_held[b] == down)
        return;
    m_held[b] = down;
    setUsingPad(true);
    sendKey(b, down, false);
    if (isArrow(b)) {
        if (down) {
            m_repeatButton = b;
            m_repeatTimer->start(kRepeatDelayMs);
        } else if (m_repeatButton == b) {
            m_repeatTimer->stop();
            m_repeatButton = ButtonCount;
        }
    }
}

void OrbitalGamepad::repeat()
{
    if (m_repeatButton == ButtonCount || !m_held[m_repeatButton])
        return;
    sendKey(m_repeatButton, true, true);
    m_repeatTimer->start(kRepeatRateMs);
}

void OrbitalGamepad::sendKey(Button b, bool down, bool autoRepeat)
{
    // whatever has keyboard focus gets it: the Orbital scene, or a classic dialog opened from it
    QWidget* target = QApplication::activePopupWidget();
    if (!target)
        target = QApplication::focusWidget();
    if (!target)
        target = QApplication::activeWindow();
    if (!target)
        target = m_view;
    if (!target)
        return;
    QObject* receiver = target;
    if (auto quick = qobject_cast<QQuickWidget*>(target))
        receiver = quick->quickWindow();
    // no text: a focused text field ignores the key and lets it bubble up to navigation
    QKeyEvent ev(down ? QEvent::KeyPress : QEvent::KeyRelease, keyFor(b), Qt::NoModifier, QString(), autoRepeat);
    QCoreApplication::sendEvent(receiver, &ev);
}

bool OrbitalGamepad::eventFilter(QObject* watched, QEvent* event)
{
    if (m_usingPad && event->spontaneous()) {
        switch (event->type()) {
            case QEvent::KeyPress:
            case QEvent::MouseButtonPress:
            case QEvent::Wheel:
            case QEvent::TouchBegin:
                setUsingPad(false);
                break;
            default:
                break;
        }
    }
    return QObject::eventFilter(watched, event);
}
