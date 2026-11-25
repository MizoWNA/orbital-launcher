// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalResourceModel.h"

#include <QUrl>

#include "DesktopServices.h"
#include "minecraft/MinecraftInstance.h"
#include "minecraft/mod/DataPackFolderModel.h"
#include "minecraft/mod/Mod.h"
#include "minecraft/mod/ModFolderModel.h"
#include "minecraft/mod/ResourceFolderModel.h"
#include "minecraft/mod/ResourcePackFolderModel.h"
#include "minecraft/mod/ShaderPackFolderModel.h"
#include "minecraft/mod/TexturePackFolderModel.h"

ResourceFolderModel* OrbitalResourceModel::folderModelFor(MinecraftInstance* inst, const QString& kind)
{
    if (!inst)
        return nullptr;
    if (kind == "mods")
        return inst->loaderModList();
    if (kind == "coremods")
        return inst->coreModList();
    if (kind == "nilmods")
        return inst->nilModList();
    if (kind == "resourcepacks")
        return inst->resourcePackList();
    if (kind == "texturepacks")
        return inst->texturePackList();
    if (kind == "shaderpacks")
        return inst->shaderPackList();
    if (kind == "datapacks")
        return inst->dataPackList();
    return nullptr;
}

OrbitalResourceModel::OrbitalResourceModel(MinecraftInstance* inst, const QString& kind, QObject* parent)
    : QAbstractListModel(parent), m_inst(inst), m_kind(kind)
{
    m_model = folderModelFor(inst, kind);
    if (!m_model)
        return;
    auto reset = [this] { rebuild(); };
    connect(m_model, &QAbstractItemModel::modelReset, this, reset);
    connect(m_model, &QAbstractItemModel::rowsInserted, this, reset);
    connect(m_model, &QAbstractItemModel::rowsRemoved, this, reset);
    connect(m_model, &QAbstractItemModel::layoutChanged, this, reset);
    connect(m_model, &QAbstractItemModel::dataChanged, this, [this](const QModelIndex& tl, const QModelIndex& br) {
        Q_UNUSED(tl)
        Q_UNUSED(br)
        if (!m_rows.isEmpty())
            emit dataChanged(index(0), index(static_cast<int>(m_rows.size()) - 1));
        emit countChanged();
    });
    connect(m_model, &ResourceFolderModel::updateFinished, this, [this] {
        m_loading = false;
        emit loadingChanged();
        rebuild();
    });
    rebuild();
    refresh();
}

void OrbitalResourceModel::refresh()
{
    if (!m_model)
        return;
    m_loading = true;
    emit loadingChanged();
    m_model->update();
}

void OrbitalResourceModel::rebuild()
{
    beginResetModel();
    m_rows.clear();
    if (m_model) {
        const auto needle = m_filter.trimmed();
        for (int r = 0; r < m_model->rowCount(); r++) {
            if (!needle.isEmpty()) {
                const auto& res = m_model->at(r);
                if (!res.name().contains(needle, Qt::CaseInsensitive) && !res.fileinfo().fileName().contains(needle, Qt::CaseInsensitive))
                    continue;
            }
            m_rows.append(r);
        }
    }
    endResetModel();
    emit countChanged();
}

int OrbitalResourceModel::sourceRow(int row) const
{
    return row >= 0 && row < m_rows.size() ? m_rows.at(row) : -1;
}

int OrbitalResourceModel::rowCount(const QModelIndex& parent) const
{
    return parent.isValid() ? 0 : static_cast<int>(m_rows.size());
}

int OrbitalResourceModel::enabledCount() const
{
    if (!m_model)
        return 0;
    int n = 0;
    for (int r = 0; r < m_model->rowCount(); r++)
        n += m_model->at(r).enabled() ? 1 : 0;
    return n;
}

void OrbitalResourceModel::setFilter(const QString& f)
{
    if (f == m_filter)
        return;
    m_filter = f;
    emit filterChanged();
    rebuild();
}

QVariant OrbitalResourceModel::data(const QModelIndex& idx, int role) const
{
    const int src = sourceRow(idx.row());
    if (!m_model || src < 0 || src >= m_model->rowCount())
        return {};
    const auto& res = m_model->at(src);
    const auto* mod = dynamic_cast<const Mod*>(&res);
    switch (role) {
        case NameRole:
            return res.name();
        case FileNameRole:
            return res.fileinfo().fileName();
        case VersionRole:
            return mod ? mod->version() : QString();
        case DescriptionRole:
            return mod ? mod->description() : QString();
        case AuthorsRole:
            return mod ? mod->authors().join(", ") : QString();
        case ProviderRole:
            return res.provider();
        case EnabledRole:
            return res.enabled();
        case SizeRole:
            return res.sizeStr();
        case DateRole:
            return res.dateTimeChanged();
        case IconUrlRole:
            return QString("image://orbital/mod/%1/%2/%3")
                .arg(QString::fromUtf8(QUrl::toPercentEncoding(m_inst ? m_inst->id() : QString())), m_kind,
                     QString::fromUtf8(QUrl::toPercentEncoding(res.internalId())));
        case HomepageRole:
            return res.homepage();
        case InternalIdRole:
            return res.internalId();
        case IssuesRole:
            return res.issues().join("\n");
        default:
            return {};
    }
}

QHash<int, QByteArray> OrbitalResourceModel::roleNames() const
{
    return {
        { NameRole, "name" },
        { FileNameRole, "fileName" },
        { VersionRole, "version" },
        { DescriptionRole, "description" },
        { AuthorsRole, "authors" },
        { ProviderRole, "provider" },
        { EnabledRole, "active" },
        { SizeRole, "size" },
        { DateRole, "date" },
        { IconUrlRole, "iconUrl" },
        { HomepageRole, "homepage" },
        { InternalIdRole, "internalId" },
        { IssuesRole, "issues" },
    };
}

void OrbitalResourceModel::setEnabled(int row, bool enabled)
{
    const int src = sourceRow(row);
    if (!m_model || src < 0)
        return;
    m_model->setResourceEnabled({ m_model->index(src, 0) }, enabled ? EnableAction::ENABLE : EnableAction::DISABLE);
}

void OrbitalResourceModel::remove(int row)
{
    const int src = sourceRow(row);
    if (!m_model || src < 0)
        return;
    m_model->deleteResources({ m_model->index(src, 0) });
}

void OrbitalResourceModel::openFolder()
{
    if (m_model)
        DesktopServices::openPath(m_model->dir().absolutePath(), true);
}

void OrbitalResourceModel::openHomepage(int row)
{
    const int src = sourceRow(row);
    if (!m_model || src < 0)
        return;
    const auto url = m_model->at(src).homepage();
    if (!url.isEmpty())
        DesktopServices::openUrl(QUrl(url));
}
