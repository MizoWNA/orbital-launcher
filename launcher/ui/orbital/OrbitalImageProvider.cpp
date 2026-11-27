// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalImageProvider.h"

#include <QPainter>

#include <QIcon>

#include "Application.h"
#include "InstanceList.h"
#include "OrbitalResourceModel.h"
#include "OrbitalSkins.h"
#include "icons/IconList.h"
#include "minecraft/auth/AccountList.h"
#include "minecraft/MinecraftInstance.h"
#include "minecraft/mod/ResourceFolderModel.h"

OrbitalImageProvider::OrbitalImageProvider() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}

static QPixmap fromVariant(const QVariant& v, const QSize& size)
{
    if (v.canConvert<QPixmap>()) {
        auto px = v.value<QPixmap>();
        if (!px.isNull())
            return px.scaled(size, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    }
    if (v.canConvert<QIcon>()) {
        auto icon = v.value<QIcon>();
        if (!icon.isNull())
            return icon.pixmap(size);
    }
    return {};
}

QPixmap OrbitalImageProvider::requestPixmap(const QString& id, QSize* size, const QSize& requestedSize)
{
    const QSize want = requestedSize.isValid() && requestedSize.width() > 0 ? requestedSize : QSize(128, 128);
    QPixmap result;

    const auto kind = id.section('/', 0, 0);
    const auto rest = id.section('/', 1);

    if (kind == "icon") {
        auto icon = APPLICATION->icons()->getIcon(QUrl::fromPercentEncoding(rest.toUtf8()));
        if (!icon.isNull())
            result = icon.pixmap(want);
    } else if (kind == "face") {
        auto accounts = APPLICATION->accounts();
        for (int i = 0; i < accounts->count(); i++) {
            auto acc = accounts->at(i);
            if (acc->profileId() == rest || QString::number(i) == rest) {
                result = acc->getFace(want.width(), want.height());
                break;
            }
        }
    } else if (kind == "skin") {
        // skin/<acc|file|cape|default>/<rev>/<key>: full 64x64 skin (or 64x32 cape) textures for the 3D preview and the skin manager
        const auto what = rest.section('/', 0, 0);
        const auto key = QUrl::fromPercentEncoding(rest.section('/', 2).toUtf8());
        QImage img;
        if (what == "acc") {
            img = OrbitalSkins::accountSkin(key);
        } else if (what == "file") {
            img = OrbitalSkins::normalizedSkin(QImage(key));
        } else if (what == "cape") {
            img = OrbitalSkins::normalizedCape(QImage(key));
        } else if (what == "default") {
            img = OrbitalSkins::defaultSkin(key == "slim");
        } else if (what == "head") {
            // skin/head/<rev>/<acc key>: just the face + hat layer, composited and enlarged with nearest-neighbour (for avatars)
            const auto full = OrbitalSkins::accountSkin(key);
            if (!full.isNull()) {
                QImage head(8, 8, QImage::Format_ARGB32);
                head.fill(Qt::transparent);
                QPainter hp(&head);
                hp.drawImage(0, 0, full.copy(8, 8, 8, 8));
                hp.drawImage(0, 0, full.copy(40, 8, 8, 8));
                hp.end();
                img = head.scaled(64, 64, Qt::IgnoreAspectRatio, Qt::FastTransformation);
            }
        }
        if (!img.isNull()) {
            if (size)
                *size = img.size();
            return QPixmap::fromImage(img);   // never rescaled: the viewer addresses texels
        }
    } else if (kind == "mod") {
        // mod/<instanceId>/<kind>/<internalId>
        const auto instId = QUrl::fromPercentEncoding(id.section('/', 1, 1).toUtf8());
        const auto resKind = id.section('/', 2, 2);
        const auto internalId = QUrl::fromPercentEncoding(id.section('/', 3).toUtf8());
        auto inst = dynamic_cast<MinecraftInstance*>(APPLICATION->instances()->getInstanceById(instId));
        if (auto model = OrbitalResourceModel::folderModelFor(inst, resKind)) {
            for (int row = 0; row < model->rowCount(); row++) {
                if (model->at(row).internalId() != internalId)
                    continue;
                result = fromVariant(model->data(model->index(row, ResourceFolderModel::NameColumn), Qt::DecorationRole), want);
                break;
            }
        }
    }

    if (result.isNull()) {
        result = QPixmap(1, 1);
        result.fill(Qt::transparent);
    }
    if (size)
        *size = result.size();
    return result;
}
