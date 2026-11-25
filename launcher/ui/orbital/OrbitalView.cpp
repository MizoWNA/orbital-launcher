// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalView.h"

#include <QCoreApplication>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QKeyEvent>
#include <QQuickWindow>
#include <QQmlExpression>
#include <QTimer>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickStyle>

#include "OrbitalBridge.h"
#include "OrbitalGamepad.h"
#include "OrbitalHub.h"
#include "ui/MainWindow.h"
#include "OrbitalImageProvider.h"
#include "OrbitalMedia.h"
#include "OrbitalPrefs.h"
#include "OrbitalSettings.h"
#include "OrbitalTasks.h"

// Q_INIT_RESOURCE has to be expanded outside any namespace.
static void initOrbitalResources()
{
    Q_INIT_RESOURCE(orbital);
}

void OrbitalView::prepareEngine()
{
    static bool done = false;
    if (done)
        return;
    done = true;
    initOrbitalResources();
    QQuickStyle::setStyle("Basic");
}

OrbitalView::OrbitalView(MainWindow* window, QWidget* parent) : QQuickWidget(parent)
{
    prepareEngine();
    m_bridge = new OrbitalBridge(window, this);

    setResizeMode(QQuickWidget::SizeRootObjectToView);
    setClearColor(QColor("#0b0d12"));
    setFocusPolicy(Qt::StrongFocus);
    setAttribute(Qt::WA_AcceptTouchEvents);

    engine()->addImageProvider("orbital", new OrbitalImageProvider());
    auto ctx = rootContext();
    ctx->setContextProperty("bridge", m_bridge);
    ctx->setContextProperty("catalog", m_bridge->catalogObject());
    ctx->setContextProperty("prefs", OrbitalPrefs::instance());
    ctx->setContextProperty("orbitalTasks", m_bridge->tasks());
    ctx->setContextProperty("media", new OrbitalMedia(m_bridge, this));
    ctx->setContextProperty("orbitalSettings", new OrbitalSettings(this, this));
    ctx->setContextProperty("hubApi", new OrbitalHub(m_bridge->tasks(), window, this));
    auto pad = new OrbitalGamepad(this);
    pad->setFallbackView(this);
    ctx->setContextProperty("gamepad", pad);

    connect(this, &QQuickWidget::statusChanged, this, [this](QQuickWidget::Status s) {
        if (s == QQuickWidget::Error)
            for (const auto& e : errors())
                qCritical() << "Orbital QML:" << e.toString();
    });
    setSource(QUrl("qrc:/orbital/Main.qml"));

    if (qEnvironmentVariableIsSet("ORBITAL_DEV_DIR"))
        setupDevHook(qEnvironmentVariable("ORBITAL_DEV_DIR"));
}

void OrbitalView::key(int key, int modifiers, const QString& text)
{
    auto target = quickWindow();
    const auto mods = Qt::KeyboardModifiers(modifiers);
    QKeyEvent press(QEvent::KeyPress, key, mods, text);
    QKeyEvent release(QEvent::KeyRelease, key, mods, text);
    QCoreApplication::sendEvent(target, &press);
    QCoreApplication::sendEvent(target, &release);
}

void OrbitalView::snap(const QString& name)
{
    if (m_devDir.isEmpty())
        return;
    // write then rename, so a script waiting for the file never reads (or kills us mid-way through) half a PNG
    const QString path = QDir(m_devDir).filePath(QFileInfo(name).fileName());
    const QString part = path + ".part";
    if (grabFramebuffer().save(part, "PNG")) {
        QFile::remove(path);
        QFile::rename(part, path);
    }
}

// Development only: evaluates <dir>/app-cmd.js in the shell's root context whenever the file changes,
// so the UI can be driven and snapshotted while it runs against real data.
void OrbitalView::setupDevHook(const QString& dir)
{
    m_devDir = dir;
    QDir().mkpath(dir);
    rootContext()->setContextProperty("win", this);
    rootContext()->setContextProperty("main", rootObject());
    auto timer = new QTimer(this);
    auto last = std::make_shared<QByteArray>();
    connect(timer, &QTimer::timeout, this, [this, last] {
        QFile f(QDir(m_devDir).filePath("app-cmd.js"));
        if (!f.open(QIODevice::ReadOnly))
            return;
        const auto code = f.readAll();
        if (code == *last)
            return;
        *last = code;
        if (!rootObject())
            return;
        QQmlExpression expr(qmlContext(rootObject()), rootObject(), QString::fromUtf8(code));
        expr.evaluate();
        if (expr.hasError())
            qWarning() << "Orbital dev cmd:" << expr.error().toString();
    });
    timer->start(600);
}
