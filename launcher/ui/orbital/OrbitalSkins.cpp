// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalSkins.h"

#include <QDesktopServices>
#include <QDir>
#include <QFileDialog>
#include <QFileInfo>
#include <QJsonDocument>
#include <QMimeDatabase>
#include <QPainter>
#include <QPointer>
#include <QUrl>

#include "Application.h"
#include "DesktopServices.h"
#include "FileSystem.h"
#include "OrbitalTasks.h"
#include "minecraft/auth/AccountList.h"
#include "minecraft/auth/Parsers.h"
#include "minecraft/skins/CapeChange.h"
#include "minecraft/skins/SkinDelete.h"
#include "minecraft/skins/SkinList.h"
#include "minecraft/skins/SkinModel.h"
#include "minecraft/skins/SkinUpload.h"
#include "net/Download.h"
#include "net/NetJob.h"
#include "settings/SettingsObject.h"
#include "tasks/Task.h"
#include "ui/MainWindow.h"

// ------------------------------------------------------------------------------------------------
// image helpers

QImage OrbitalSkins::normalizedSkin(const QImage& raw)
{
    if (raw.isNull() || raw.width() < 64)
        return {};
    QImage img = raw.convertToFormat(QImage::Format_ARGB32);
    // HD skins (128x128 ...) are scaled down onto the 64 grid so the viewer only ever deals with one layout
    const int f = img.width() / 64;
    if (f > 1)
        img = img.scaled(64, img.height() / f, Qt::IgnoreAspectRatio, Qt::FastTransformation);
    if (img.width() != 64 || (img.height() != 32 && img.height() != 64))
        return {};
    if (img.height() == 32) {
        QImage out(64, 64, QImage::Format_ARGB32);
        out.fill(Qt::transparent);
        QPainter p(&out);
        p.drawImage(0, 0, img);
        // the old format only has one leg and one arm: mirror them over to the left side
        struct R { int x, y, ox, oy, w, h; };
        static const R faces[] = {
            { 4, 16, 16, 32, 4, 4 },  { 8, 16, 16, 32, 4, 4 },   { 0, 20, 24, 32, 4, 12 },   { 4, 20, 16, 32, 4, 12 },
            { 8, 20, 8, 32, 4, 12 },  { 12, 20, 16, 32, 4, 12 }, { 44, 16, -8, 32, 4, 4 },   { 48, 16, -8, 32, 4, 4 },
            { 40, 20, 0, 32, 4, 12 }, { 44, 20, -8, 32, 4, 12 }, { 48, 20, -16, 32, 4, 12 }, { 52, 20, -8, 32, 4, 12 },
        };
        for (const auto& r : faces)
            p.drawImage(r.x + r.ox, r.y + r.oy, out.copy(r.x, r.y, r.w, r.h).mirrored(true, false));
        p.end();
        img = out;
        // some old skins have a solid hat area: treat it as empty
        bool anyTransparent = false;
        for (int y = 0; y < 16 && !anyTransparent; y++)
            for (int x = 32; x < 64; x++)
                if (qAlpha(raw.scaled(64, 32).pixel(x, y)) < 128) { anyTransparent = true; break; }
        if (!anyTransparent) {
            for (int y = 0; y < 16; y++)
                for (int x = 32; x < 64; x++)
                    img.setPixel(x, y, 0);
        }
    }
    // the base layers are always opaque
    static const QRect opaque[] = { { 0, 0, 32, 16 }, { 0, 16, 64, 16 }, { 16, 48, 32, 16 } };
    for (const auto& r : opaque)
        for (int y = r.top(); y <= r.bottom(); y++) {
            auto* line = reinterpret_cast<QRgb*>(img.scanLine(y));
            for (int x = r.left(); x <= r.right(); x++)
                line[x] = qRgba(qRed(line[x]), qGreen(line[x]), qBlue(line[x]), 255);
        }
    return img;
}

QImage OrbitalSkins::normalizedCape(const QImage& raw)
{
    if (raw.isNull() || raw.width() < 22)
        return {};
    // capes are 64x32 (or an integer multiple, or the old 22x17 layout): bring them to 64x32
    QImage img = raw.convertToFormat(QImage::Format_ARGB32);
    if (img.width() % 64 == 0 && img.height() * 2 == img.width())
        return img.scaled(64, 32, Qt::IgnoreAspectRatio, Qt::FastTransformation);
    QImage out(64, 32, QImage::Format_ARGB32);
    out.fill(Qt::transparent);
    QPainter p(&out);
    p.drawImage(0, 0, img.copy(0, 0, qMin(64, img.width()), qMin(32, img.height())));
    return out;
}

static void fillBox(QPainter& p, int u, int v, int w, int h, int d, const QColor& c)
{
    p.fillRect(u + d, v, w * 2, d, c);            // top + bottom
    p.fillRect(u, v + d, d * 2 + w * 2, h, c);    // the four sides
}

QImage OrbitalSkins::defaultSkin(bool slim)
{
    // Generic stand-ins (not the game's own artwork): a classic-shaped and a slim-shaped player in plain colours.
    QImage img(64, 64, QImage::Format_ARGB32);
    img.fill(Qt::transparent);
    QPainter p(&img);
    const QColor skin = slim ? QColor("#e8b890") : QColor("#c58c64");
    const QColor hair = slim ? QColor("#d8803a") : QColor("#4a3220");
    const QColor shirt = slim ? QColor("#6aa84f") : QColor("#2fb5c5");
    const QColor pants = slim ? QColor("#6b4a2f") : QColor("#3a4ea8");
    const QColor shoe = QColor("#555a66");
    const int aw = slim ? 3 : 4;
    fillBox(p, 0, 0, 8, 8, 8, skin);                // head
    p.fillRect(8, 0, 16, 8, hair);                  // hair on top and bottom
    p.fillRect(0, 8, 32, 2, hair);                  // fringe on every side
    p.fillRect(24, 8, 8, 8, hair);                  // back of the head
    p.fillRect(0, 10, 8, 2, hair);                  // sideburns
    p.fillRect(16, 10, 8, 2, hair);
    {   // the front of the head (8,8 .. 16,16), pixel by pixel: hair, brow, eyes, nose, mouth
        static const char* rows[8] = { "HHHHHHHH", "HHHHHHHH", "HSSSSSSH", "SSSSSSSS", "SWBSSBWS", "SSSNNSSS", "SSMMMMSS", "SSSSSSSS" };
        const QColor eyeWhite("#f2f2f2"), eyeBlue("#3b4cc0"), nose = skin.darker(125), mouth("#8a4b3b");
        for (int y = 0; y < 8; y++)
            for (int x = 0; x < 8; x++) {
                QColor c = skin;
                switch (rows[y][x]) {
                    case 'H': c = hair; break;
                    case 'W': c = eyeWhite; break;
                    case 'B': c = eyeBlue; break;
                    case 'N': c = nose; break;
                    case 'M': c = mouth; break;
                    default: break;
                }
                p.fillRect(8 + x, 8 + y, 1, 1, c);
            }
    }
    fillBox(p, 16, 16, 8, 12, 4, shirt);            // body
    fillBox(p, 40, 16, aw, 12, 4, skin);            // right arm
    p.fillRect(40, 20, aw * 2 + 8, 4, shirt);
    p.fillRect(44, 16, aw * 2, 4, shirt);
    fillBox(p, 32, 48, aw, 12, 4, skin);            // left arm
    p.fillRect(32, 52, aw * 2 + 8, 4, shirt);
    p.fillRect(36, 48, aw * 2, 4, shirt);
    fillBox(p, 0, 16, 4, 12, 4, pants);             // right leg
    p.fillRect(0, 28, 16, 4, shoe);
    fillBox(p, 16, 48, 4, 12, 4, pants);            // left leg
    p.fillRect(16, 60, 16, 4, shoe);
    p.end();
    return img;
}

bool OrbitalSkins::defaultIsSlim(const QString& profileId)
{
    // same rule as the game: (msb ^ lsb) folded to 32 bits, odd -> the slim default
    const QString id = QString(profileId).remove('-');
    if (id.size() != 32)
        return false;
    bool a = false, b = false;
    const quint64 msb = id.left(16).toULongLong(&a, 16);
    const quint64 lsb = id.mid(16).toULongLong(&b, 16);
    if (!a || !b)
        return false;
    const quint64 h = msb ^ lsb;
    return (quint32(h >> 32) ^ quint32(h & 0xffffffff)) & 1;
}

QImage OrbitalSkins::accountSkin(const QString& key, bool* isDefault)
{
    if (isDefault)
        *isDefault = true;
    auto accounts = APPLICATION->accounts();
    for (int i = 0; i < accounts->count(); i++) {
        auto a = accounts->at(i);
        if (a->profileId() != key && QString::number(i) != key)
            continue;
        QImage img;
        const auto& s = a->accountData()->minecraftProfile.skin;
        if (!s.data.isEmpty() && img.loadFromData(s.data, "PNG")) {
            img = normalizedSkin(img);
            if (!img.isNull()) {
                if (isDefault)
                    *isDefault = false;
                return img;
            }
        }
        if (a->accountType() == AccountType::Ely && !a->profileName().isEmpty()) {
            const QString cached = QDir(APPLICATION->dataRoot()).filePath("orbital-skins/ely-" + a->profileName() + ".png");
            if (img.load(cached)) {
                img = normalizedSkin(img);
                if (!img.isNull()) {
                    if (isDefault)
                        *isDefault = false;
                    return img;
                }
            }
        }
        return defaultSkin(defaultIsSlim(a->profileId()));
    }
    return defaultSkin(false);
}

// ------------------------------------------------------------------------------------------------

OrbitalSkins::OrbitalSkins(OrbitalTasks* tasks, MainWindow* window, QObject* parent) : QObject(parent), m_tasks(tasks), m_window(window) {}

void OrbitalSkins::bump()
{
    m_rev++;
    m_list.reset();   // reloaded from disk on next use
    emit changed();
}

MinecraftAccountPtr OrbitalSkins::accountAt(int index) const
{
    auto list = APPLICATION->accounts();
    return index >= 0 && index < list->count() ? list->at(index) : MinecraftAccountPtr();
}

QString OrbitalSkins::capesDir() const
{
    return FS::PathCombine(APPLICATION->settings()->get("SkinsDir").toString(), "capes");
}

SkinList* OrbitalSkins::listFor(int account)
{
    auto a = accountAt(account);
    if (!a)
        return nullptr;
    const QString who = a->internalId();
    if (!m_list || m_listAccount != who) {
        m_list.reset(new SkinList(nullptr, APPLICATION->settings()->get("SkinsDir").toString(), a));
        m_listAccount = who;
    }
    return m_list.get();
}

static QString skinUrl(const QString& path, int rev)
{
    return QString("image://orbital/skin/file/%1/%2").arg(QString::number(rev), QString::fromUtf8(QUrl::toPercentEncoding(path)));
}

QVariantMap OrbitalSkins::info(int account)
{
    auto a = accountAt(account);
    if (!a)
        return {};
    const auto kind = a->accountType();
    auto& profile = a->accountData()->minecraftProfile;
    QVariantMap m;
    m["index"] = account;
    m["name"] = a->profileName().isEmpty() ? a->displayName() : a->profileName();
    m["kind"] = kind == AccountType::Ely ? "ely" : kind == AccountType::Offline ? "offline" : "msa";
    m["canUpload"] = kind == AccountType::MSA;
    m["slim"] = profile.skin.variant.toUpper() == "SLIM" || (profile.skin.data.isEmpty() && OrbitalSkins::defaultIsSlim(a->profileId()));
    m["capeId"] = profile.currentCape;
    bool isDefault = false;
    accountSkin(QString::number(account), &isDefault);
    m["isDefault"] = isDefault;
    m["skinUrl"] = QString("image://orbital/skin/acc/%1/%2").arg(m_rev).arg(account);

    QVariantList capes;
    QString capeUrl;
    for (const auto& c : profile.capes) {
        const QString path = FS::PathCombine(capesDir(), c.id + ".png");
        const bool have = QFileInfo::exists(path);
        QVariantMap cm{ { "id", c.id }, { "alias", c.alias }, { "url", have ? QString("image://orbital/skin/cape/%1/%2").arg(m_rev).arg(QString::fromUtf8(QUrl::toPercentEncoding(path))) : QString() } };
        if (c.id == profile.currentCape && have)
            capeUrl = cm["url"].toString();
        capes << cm;
    }
    m["capes"] = capes;
    m["capeUrl"] = capeUrl;
    if (kind == AccountType::Offline)
        m["note"] = tr("Offline accounts have no skin on any server. The game shows a default player for them.");
    else if (kind == AccountType::Ely)
        m["note"] = tr("Ely.by skins are changed on the Ely.by website. Open it, pick a skin, then refresh here.");
    return m;
}

QVariantList OrbitalSkins::library(int account)
{
    QVariantList out;
    auto list = listFor(account);
    if (!list)
        return out;
    auto a = accountAt(account);
    const bool wearing = a && a->accountType() == AccountType::MSA && !a->accountData()->minecraftProfile.skin.url.isEmpty();
    const int active = wearing ? list->getSelectedAccountSkin() : -1;
    for (int i = 0; i < list->rowCount(); i++) {
        const QString name = list->data(list->index(i), Qt::UserRole).toString();
        const SkinModel* s = list->skin(name);
        if (!s)
            continue;
        out << QVariantMap{ { "key", name },
                            { "name", name },
                            { "url", skinUrl(s->getPath(), m_rev) },
                            { "slim", s->getModel() == SkinModel::SLIM },
                            { "capeId", s->getCapeId() },
                            { "active", i == active } };
    }
    return out;
}

void OrbitalSkins::openFolder()
{
    DesktopServices::openPath(APPLICATION->settings()->get("SkinsDir").toString(), true);
}

void OrbitalSkins::openElySkins()
{
    DesktopServices::openUrl(QUrl("https://ely.by/skins"));
}

void OrbitalSkins::refreshRemote(int account)
{
    auto a = accountAt(account);
    if (!a)
        return;
    if (a->accountType() == AccountType::MSA) {
        APPLICATION->accounts()->requestRefresh(a->internalId());
        return;
    }
    if (a->accountType() != AccountType::Ely || a->profileName().isEmpty())
        return;
    const QString name = a->profileName();
    const QString dir = QDir(APPLICATION->dataRoot()).filePath("orbital-skins");
    FS::ensureFolderPathExists(dir);
    auto [dl, out] = Net::Download::makeByteArray(QUrl(QString("https://skinsystem.ely.by/skins/%1.png").arg(name)));
    QPointer<OrbitalSkins> self(this);
    auto bytes = std::shared_ptr<QByteArray>(out, [dl = dl](QByteArray*) {});   // owned by the download
    NetJob::Ptr job{ new NetJob(tr("Fetch Ely.by skin"), APPLICATION->network()) };
    job->setAskRetry(false);
    job->addNetAction(dl);
    const QString dest = QDir(dir).filePath("ely-" + name + ".png");
    m_tasks->run(job, tr("Fetch Ely.by skin"), [self, bytes, dest](bool ok, const QString&) {
        if (!self)
            return;
        QImage img;
        if (ok && img.loadFromData(*bytes) && !OrbitalSkins::normalizedSkin(img).isNull())
            img.save(dest, "PNG");
        self->bump();   // (no skin on the Ely.by server: the preview keeps the default player)
    });
}

// ---- library edits

QString OrbitalSkins::addFile()
{
    const auto filter = QMimeDatabase().mimeTypeForName("image/png").filterString();
    const QString path = QFileDialog::getOpenFileName(m_window, tr("Select Skin Texture"), QString(), filter);
    if (path.isEmpty())
        return {};
    auto list = m_list.get();
    if (!list) {
        list = new SkinList(nullptr, APPLICATION->settings()->get("SkinsDir").toString(), APPLICATION->accounts()->at(0));
        m_list.reset(list);
    }
    SkinModel check(path);
    if (!check.isValid()) {
        emit message(tr("Skin images must be 64x64 or 64x32 pixel PNG files."), true);
        return {};
    }
    const auto err = list->installSkin(path, {});
    if (!err.isEmpty()) {
        emit message(err, true);
        return {};
    }
    bump();
    const QString key = QFileInfo(path).completeBaseName();
    emit added(key);
    return key;
}

void OrbitalSkins::addUrl(int account, const QString& urlText)
{
    const QUrl url(urlText.trimmed());
    if (!url.isValid() || url.scheme().left(4) != "http") {
        emit message(tr("That doesn't look like a link to a skin image."), true);
        return;
    }
    auto list = listFor(account);
    if (!list)
        return;
    QString file = url.fileName();
    if (file.isEmpty())
        file = "skin";
    if (QFileInfo(file).suffix().isEmpty())
        file += ".png";
    const QString path = FS::PathCombine(list->getDir(), file);
    NetJob::Ptr job{ new NetJob(tr("Download skin"), APPLICATION->network()) };
    job->setAskRetry(false);
    job->addNetAction(Net::Download::makeFile(url, path));
    QPointer<OrbitalSkins> self(this);
    m_tasks->run(job, tr("Download skin"), [self, path, account](bool ok, const QString&) {
        if (!self)
            return;
        SkinModel s(path);
        if (!ok || !s.isValid()) {
            QFile::remove(path);
            emit self->message(ok ? tr("Skin images must be 64x64 or 64x32 pixel PNG files.") : tr("Unable to download that skin."), true);
            return;
        }
        self->bump();
        emit self->added(QFileInfo(path).completeBaseName());
    });
}

void OrbitalSkins::addUser(int account, const QString& nameText)
{
    const QString user = nameText.trimmed();
    static const QRegularExpression ok("^[A-Za-z0-9_]{1,16}$");
    if (!ok.match(user).hasMatch()) {
        emit message(tr("Enter a Minecraft username (letters, numbers and underscores)."), true);
        return;
    }
    auto list = listFor(account);
    if (!list)
        return;
    const QString path = FS::PathCombine(list->getDir(), user + ".png");
    auto [getUUID, uuidOut] = Net::Download::makeByteArray(QUrl("https://api.minecraftservices.com/minecraft/profile/lookup/name/" + user));
    NetJob::Ptr job1{ new NetJob(tr("Look up player"), APPLICATION->network(), 1) };
    job1->setAskRetry(false);
    job1->addNetAction(getUUID);
    QPointer<OrbitalSkins> self(this);
    auto uuidBytes = std::shared_ptr<QByteArray>(uuidOut, [d = getUUID](QByteArray*) {});
    m_tasks->run(job1, tr("Look up player"), [self, uuidBytes, user, path, account](bool ok, const QString&) {
        if (!self)
            return;
        const auto id = QJsonDocument::fromJson(*uuidBytes).object()["id"].toString();
        if (!ok || id.isEmpty()) {
            emit self->message(tr("No player called %1 was found.").arg(user), true);
            return;
        }
        auto [getProfile, profileOut] = Net::Download::makeByteArray(QUrl("https://sessionserver.mojang.com/session/minecraft/profile/" + id));
        NetJob::Ptr job2{ new NetJob(tr("Fetch player profile"), APPLICATION->network(), 1) };
        job2->setAskRetry(false);
        job2->addNetAction(getProfile);
        auto profBytes = std::shared_ptr<QByteArray>(profileOut, [d = getProfile](QByteArray*) {});
        self->m_tasks->run(job2, tr("Fetch player profile"), [self, profBytes, user, path, account](bool ok2, const QString&) {
            if (!self)
                return;
            MinecraftProfile prof;
            if (!ok2 || !Parsers::parseMinecraftProfileMojang(*profBytes, prof) || prof.skin.url.isEmpty()) {
                emit self->message(tr("Couldn't read the skin of %1.").arg(user), true);
                return;
            }
            NetJob::Ptr job3{ new NetJob(tr("Download skin"), APPLICATION->network(), 1) };
            job3->setAskRetry(false);
            job3->addNetAction(Net::Download::makeFile(QUrl(prof.skin.url), path));
            const bool slim = prof.skin.variant.toUpper() == "SLIM";
            const QString skinUrl = prof.skin.url;
            self->m_tasks->run(job3, tr("Download skin"), [self, path, slim, skinUrl, account](bool ok3, const QString&) {
                if (!self)
                    return;
                SkinModel s(path);
                if (!ok3 || !s.isValid()) {
                    QFile::remove(path);
                    emit self->message(tr("Couldn't download that skin."), true);
                    return;
                }
                s.setModel(slim ? SkinModel::SLIM : SkinModel::CLASSIC);
                s.setURL(skinUrl);
                if (auto l = self->listFor(account))
                    l->updateSkin(&s);
                self->bump();   // (updateSkin saved the index; the list reloads from disk)
                emit self->added(QFileInfo(path).completeBaseName());
            });
        });
    });
}

bool OrbitalSkins::renameSkin(int account, const QString& key, const QString& newName)
{
    auto list = listFor(account);
    if (!list || newName.trimmed().isEmpty() || newName.contains('/') || newName.contains('\\'))
        return false;
    const int idx = list->getSkinIndex(key);
    if (idx < 0)
        return false;
    if (!list->setData(list->index(idx), newName.trimmed(), Qt::EditRole)) {
        emit message(tr("A skin with that name already exists."), true);
        return false;
    }
    bump();
    return true;
}

bool OrbitalSkins::deleteSkin(int account, const QString& key)
{
    auto list = listFor(account);
    if (!list)
        return false;
    const int idx = list->getSkinIndex(key);
    if (idx >= 0 && idx == list->getSelectedAccountSkin()) {
        emit message(tr("That skin is the one this account is wearing."), true);
        return false;
    }
    const bool ok = list->deleteSkin(key, true) || list->deleteSkin(key, false);
    if (ok)
        bump();
    return ok;
}

void OrbitalSkins::setSkinModel(int account, const QString& key, bool slim)
{
    if (auto list = listFor(account))
        if (auto s = list->skin(key)) {
            s->setModel(slim ? SkinModel::SLIM : SkinModel::CLASSIC);
            list->save();
            bump();
        }
}

void OrbitalSkins::setSkinCape(int account, const QString& key, const QString& capeId)
{
    if (auto list = listFor(account))
        if (auto s = list->skin(key)) {
            s->setCapeId(capeId);
            list->save();
            bump();
        }
}

// ---- account changes

void OrbitalSkins::apply(int account, const QString& key, bool slim, const QString& capeId)
{
    auto a = accountAt(account);
    auto list = listFor(account);
    if (!a || !list || a->accountType() != AccountType::MSA)
        return;
    auto skin = list->skin(key);
    if (!skin || !QFileInfo::exists(skin->getPath())) {
        emit message(tr("That skin file no longer exists."), true);
        return;
    }
    skin->setModel(slim ? SkinModel::SLIM : SkinModel::CLASSIC);
    skin->setCapeId(capeId);
    NetJob::Ptr job{ new NetJob(tr("Change skin"), APPLICATION->network(), 1) };
    job->addNetAction(SkinUpload::make(a->accessToken(), skin->getPath(), skin->getModelString()));
    if (capeId != a->accountData()->minecraftProfile.currentCape)
        job->addNetAction(CapeChange::make(a->accessToken(), capeId));
    job->addTask(a->refresh().staticCast<Task>());
    QPointer<OrbitalSkins> self(this);
    const QString skinKey = key;
    m_tasks->run(job, tr("Change skin"), [self, account, skinKey](bool ok, const QString& err) {
        if (!self)
            return;
        if (ok) {
            if (auto l = self->listFor(account))
                if (auto s = l->skin(skinKey)) {
                    s->setURL(self->accountAt(account)->accountData()->minecraftProfile.skin.url);
                    l->save();
                }
            emit self->message(tr("Skin changed."), false);
        } else {
            emit self->message(tr("Couldn't change the skin: %1").arg(err.isEmpty() ? tr("the request failed") : err), true);
        }
        self->bump();
        emit self->applied(account, ok);
    });
}

void OrbitalSkins::reset(int account)
{
    auto a = accountAt(account);
    if (!a || a->accountType() != AccountType::MSA)
        return;
    NetJob::Ptr job{ new NetJob(tr("Reset skin"), APPLICATION->network(), 1) };
    job->addNetAction(SkinDelete::make(a->accessToken()));
    job->addTask(a->refresh().staticCast<Task>());
    QPointer<OrbitalSkins> self(this);
    m_tasks->run(job, tr("Reset skin"), [self, account](bool ok, const QString&) {
        if (!self)
            return;
        emit self->message(ok ? tr("Skin reset to the default.") : tr("Couldn't reset the skin."), !ok);
        self->bump();
        emit self->applied(account, ok);
    });
}
