// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalImageProvider.h"

#include <QIcon>

#include "Application.h"
#include "InstanceList.h"
#include "OrbitalResourceModel.h"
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
