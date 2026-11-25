// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalMedia.h"

#include <QApplication>
#include <QClipboard>
#include <QDateTime>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonObject>
#include <QMimeData>
#include <QPointer>
#include <QRegularExpression>
#include <QTimer>
#include <QUrl>

#include "Application.h"
#include "BuildConfig.h"
#include "FileSystem.h"
#include "OrbitalBridge.h"
#include "OrbitalTasks.h"
#include "minecraft/launch/MinecraftTarget.h"
#include "net/NetJob.h"
#include "screenshots/ImgurAlbumCreation.h"
#include "screenshots/ImgurUpload.h"
#include "tasks/SequentialTask.h"
#include "ui/pages/instance/McClient.h"
#include "ui/pages/instance/McResolver.h"

namespace {
// MOTDs are either a plain string or a chat component tree
void flattenChat(const QJsonValue& v, QString& out)
{
    if (v.isString()) {
        out += v.toString();
    } else if (v.isArray()) {
        for (const auto& e : v.toArray())
            flattenChat(e, out);
    } else if (v.isObject()) {
        const auto o = v.toObject();
        out += o.value("text").toString();
        flattenChat(o.value("extra"), out);
    }
}

QString humanSize(qint64 bytes)
{
    if (bytes < 1024)
        return QString("%1 B").arg(bytes);
    if (bytes < 1024 * 1024)
        return QString("%1 KB").arg(bytes / 1024.0, 0, 'f', 0);
    return QString("%1 MB").arg(bytes / 1048576.0, 0, 'f', 1);
}
}  // namespace

OrbitalMedia::OrbitalMedia(OrbitalBridge* bridge, QObject* parent) : QObject(parent), m_bridge(bridge) {}

void OrbitalMedia::ping(const QString& key, const QString& address)
{
    const auto target = MinecraftTarget::parse(address, false);
    auto offline = [this, key] {
        QVariantMap m;
        m["online"] = false;
        emit pinged(key, m);
    };
    if (target.address.isEmpty()) {
        QTimer::singleShot(0, this, offline);
        return;
    }
    auto* resolver = new McResolver(nullptr, target.address, target.port);
    auto done = std::make_shared<bool>(false);
    // one result per ping, whichever of success / failure / timeout comes first
    auto finishOffline = [this, key, done] {
        if (*done)
            return;
        *done = true;
        QVariantMap m;
        m["online"] = false;
        emit pinged(key, m);
    };
    connect(resolver, &McResolver::failed, this, [finishOffline](QString) { finishOffline(); });
    connect(resolver, &McResolver::finished, resolver, &QObject::deleteLater);
    connect(resolver, &McResolver::succeeded, this, [this, key, target, done, finishOffline](QString ip, int port) {
        auto* client = new McClient(nullptr, target.address, ip, static_cast<uint16_t>(port));
        auto clock = std::make_shared<QElapsedTimer>();
        clock->start();
        connect(client, &McClient::succeeded, this, [this, key, done, clock](QJsonObject data) {
            if (*done)
                return;
            *done = true;
            QVariantMap m;
            m["online"] = true;
            m["ping"] = static_cast<int>(clock->elapsed());
            const auto players = data.value("players").toObject();
            m["players"] = players.value("online").toInt();
            m["max"] = players.value("max").toInt();
            QStringList names;
            for (const auto& p : players.value("sample").toArray())
                names << p.toObject().value("name").toString();
            m["sample"] = names;
            QString motd;
            flattenChat(data.value("description"), motd);
            static const QRegularExpression codes("\xC2\xA7.|§.");
            motd.remove(codes);
            m["motd"] = motd.trimmed();
            m["version"] = data.value("version").toObject().value("name").toString().remove(codes);
            m["favicon"] = data.value("favicon").toString();
            emit pinged(key, m);
        });
        connect(client, &McClient::failed, this, [finishOffline](QString) { finishOffline(); });
        connect(client, &McClient::finished, client, &QObject::deleteLater);
        QTimer::singleShot(10000, client, [finishOffline] { finishOffline(); });
        client->getStatusData();
    });
    resolver->ping();
    QTimer::singleShot(10000, this, [finishOffline] { finishOffline(); });
}

QVariantMap OrbitalMedia::imageInfo(const QString& path) const
{
    QVariantMap m;
    const QFileInfo f(path);
    const QSize s = QImageReader(path).size();
    m["width"] = s.width();
    m["height"] = s.height();
    m["resolution"] = s.isValid() ? QString("%1 × %2").arg(s.width()).arg(s.height()) : QString();
    m["size"] = f.size();
    m["sizeText"] = humanSize(f.size());
    m["date"] = f.lastModified().toMSecsSinceEpoch();
    m["dateText"] = f.lastModified().toString("d MMM yyyy, HH:mm");
    return m;
}

QString OrbitalMedia::renameScreenshot(const QString& path, const QString& newBaseName)
{
    const QFileInfo f(path);
    QString base = newBaseName.trimmed();
    base.remove(QRegularExpression("[/\\\\:*?\"<>|]"));
    if (base.isEmpty() || !f.exists())
        return {};
    const QString suffix = f.suffix();
    const QString target = f.absoluteDir().filePath(suffix.isEmpty() ? base : base + "." + suffix);
    if (target == f.absoluteFilePath())
        return path;
    if (QFileInfo::exists(target)) {
        emit m_bridge->toast(tr("A file with that name already exists"), true);
        return {};
    }
    if (!QFile::rename(path, target)) {
        emit m_bridge->toast(tr("Couldn't rename that screenshot"), true);
        return {};
    }
    emit m_bridge->screenshotsChanged();
    return target;
}

void OrbitalMedia::copyFiles(const QStringList& paths)
{
    if (paths.isEmpty())
        return;
    QList<QUrl> urls;
    for (const auto& p : paths)
        urls << QUrl::fromLocalFile(p);
    auto* mime = new QMimeData();
    mime->setUrls(urls);
    QApplication::clipboard()->setMimeData(mime);
    emit m_bridge->toast(paths.size() > 1 ? tr("Copied %1 files").arg(paths.size()) : tr("Copied the file"), false);
}

QString OrbitalMedia::imgurHost() const
{
    return QUrl(BuildConfig.IMGUR_BASE_URL).host();
}

QString OrbitalMedia::fileUrl(const QString& path) const
{
    return QUrl::fromLocalFile(path).toString();
}

void OrbitalMedia::copyText(const QString& text)
{
    QApplication::clipboard()->setText(text);
}

void OrbitalMedia::uploadImgur(const QStringList& paths)
{
    if (paths.isEmpty())
        return;
    QList<ScreenShot::Ptr> shots;
    auto job = NetJob::Ptr(new NetJob("Screenshot Upload", APPLICATION->network()));
    for (const auto& p : paths) {
        auto shot = std::make_shared<ScreenShot>(QFileInfo(p));
        shots << shot;
        job->addNetAction(ImgurUpload::make(shot));
    }
    const QString title = paths.size() > 1 ? tr("Uploading %1 screenshots to Imgur").arg(paths.size()) : tr("Uploading screenshot to Imgur");
    QPointer<OrbitalMedia> self(this);

    if (shots.size() == 1) {
        auto shot = shots.first();
        m_bridge->tasks()->run(job, title, [self, shot](bool ok, const QString& err) {
            if (!self)
                return;
            const bool good = ok && !shot->m_url.isEmpty();
            if (good)
                QApplication::clipboard()->setText(shot->m_url);
            emit self->uploadFinished(good, good ? shot->m_url : QString(), good ? QString() : (err.isEmpty() ? tr("Imgur returned no link") : err));
        });
        return;
    }
    auto result = std::make_shared<ImgurAlbumCreation::Result>();
    auto albumJob = NetJob::Ptr(new NetJob("Imgur Album Creation", APPLICATION->network()));
    albumJob->addNetAction(ImgurAlbumCreation::make(result, shots));
    auto seq = makeShared<SequentialTask>();
    seq->addTask(job);
    seq->addTask(albumJob);
    m_bridge->tasks()->run(seq, title, [self, result](bool ok, const QString& err) {
        if (!self)
            return;
        const bool good = ok && !result->id.isEmpty();
        const QString link = good ? QString("https://imgur.com/a/%1").arg(result->id) : QString();
        if (good)
            QApplication::clipboard()->setText(link);
        emit self->uploadFinished(good, link, good ? QString() : (err.isEmpty() ? tr("Unknown error") : err));
    });
}
