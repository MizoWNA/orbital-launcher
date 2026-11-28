// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalView.h"

#include <QCoreApplication>
#include <QApplication>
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
#include <algorithm>

#include "OrbitalBridge.h"
#include "OrbitalDialogs.h"
#include "OrbitalGamepad.h"
#include "OrbitalHub.h"
#include "ui/MainWindow.h"
#include "OrbitalImageProvider.h"
#include "OrbitalMedia.h"
#include "OrbitalPrefs.h"
#include "OrbitalSettings.h"
#include "OrbitalCrash.h"
#include "OrbitalSkins.h"
#include "OrbitalStorage.h"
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

    // Bundled builds (AppImage) ship Qt's QML modules next to the binary
    for (const char* rel : { "/qml", "/../qml", "/../../qml" }) {
        const QString dir = QCoreApplication::applicationDirPath() + rel;
        if (QFileInfo::exists(dir + "/QtQuick"))
            engine()->addImportPath(QDir::cleanPath(dir));
    }
    engine()->addImageProvider("orbital", new OrbitalImageProvider());
    auto ctx = rootContext();
    ctx->setContextProperty("bridge", m_bridge);
    ctx->setContextProperty("catalog", m_bridge->catalogObject());
    ctx->setContextProperty("prefs", OrbitalPrefs::instance());
    ctx->setContextProperty("orbitalTasks", m_bridge->tasks());
    ctx->setContextProperty("media", new OrbitalMedia(m_bridge, this));
    ctx->setContextProperty("orbitalSettings", new OrbitalSettings(this, this));
    ctx->setContextProperty("orbitalStorage", new OrbitalStorage(m_bridge->tasks(), this));
    ctx->setContextProperty("crashApi", new OrbitalCrash(m_bridge, this));
    ctx->setContextProperty("skinsApi", new OrbitalSkins(m_bridge->tasks(), window, this));
    ctx->setContextProperty("dialogsApi", new OrbitalDialogs(m_bridge, window, this));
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

void OrbitalView::frameStats(const QString& label)
{
    auto v = m_frameMs;
    auto r = m_renderMs;
    m_frameMs.clear();
    m_renderMs.clear();
    m_lastFrameNs = 0;
    if (v.isEmpty()) {
        qInfo().noquote() << "FRAMES" << label << "n=0";
        return;
    }
    std::sort(v.begin(), v.end());
    std::sort(r.begin(), r.end());
    double sum = 0;
    int late = 0, drops = 0;
    for (double x : v) {
        sum += x;
        if (x > 20.0) late++;
        if (x > 33.0) drops++;
    }
    auto pct = [](const QVector<double>& a, double p) { return a[qMin<int>(a.size() - 1, int(a.size() * p))]; };
    qInfo().noquote() << QString("FRAMES %1 n=%2 avg=%3ms p50=%4 p95=%5 p99=%6 max=%7 >20ms=%8 >33ms=%9 | submit(before->swapped) p50=%10 p95=%11 max=%12")
                             .arg(label).arg(v.size()).arg(sum / v.size(), 0, 'f', 1).arg(pct(v, .5), 0, 'f', 1).arg(pct(v, .95), 0, 'f', 1)
                             .arg(pct(v, .99), 0, 'f', 1).arg(v.last(), 0, 'f', 1).arg(late).arg(drops)
                             .arg(pct(r, .5), 0, 'f', 1).arg(pct(r, .95), 0, 'f', 1).arg(r.last(), 0, 'f', 1);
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

void OrbitalView::snapWindows(const QString& prefix)
{
    if (m_devDir.isEmpty())
        return;
    int n = 0;
    for (auto w : QApplication::topLevelWidgets()) {
        if (!w->isVisible() || w == window())
            continue;
        w->grab().save(QDir(m_devDir).filePath(QString("%1-%2.png").arg(prefix).arg(n++)), "PNG");
    }
}

// Development only: evaluates <dir>/app-cmd.js in the shell's root context whenever the file changes,
// so the UI can be driven and snapshotted while it runs against real data.
void OrbitalView::setupDevHook(const QString& dir)
{
    m_devDir = dir;
    m_frameClock.start();
    connect(quickWindow(), &QQuickWindow::beforeRendering, this, [this] { m_renderStartNs = m_frameClock.nsecsElapsed(); }, Qt::DirectConnection);
    connect(quickWindow(), &QQuickWindow::afterRendering, this, [this] {
        const qint64 now = m_frameClock.nsecsElapsed();
        if (m_lastFrameNs)
            m_frameMs.append((now - m_lastFrameNs) / 1e6);
        m_renderMs.append((now - m_renderStartNs) / 1e6);
        m_lastFrameNs = now;
    }, Qt::DirectConnection);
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
