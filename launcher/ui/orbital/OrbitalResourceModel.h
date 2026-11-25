// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QAbstractListModel>
#include <QPointer>

class MinecraftInstance;
class ResourceFolderModel;

/**
 * Role-based view of one of an instance's ResourceFolderModels (mods, resource packs, shaders...)
 * so QML ListViews can show it. Edits go straight to the underlying folder model, so the
 * classic instance window and Orbital always agree.
 */
class OrbitalResourceModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(int enabledCount READ enabledCount NOTIFY countChanged)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged)
    Q_PROPERTY(QString kind READ kind CONSTANT)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)

   public:
    enum Roles {
        NameRole = Qt::UserRole + 1,
        FileNameRole,
        VersionRole,
        DescriptionRole,
        AuthorsRole,
        ProviderRole,
        EnabledRole,
        SizeRole,
        DateRole,
        IconUrlRole,
        HomepageRole,
        InternalIdRole,
        IssuesRole,
    };

    OrbitalResourceModel(MinecraftInstance* inst, const QString& kind, QObject* parent = nullptr);

    static ResourceFolderModel* folderModelFor(MinecraftInstance* inst, const QString& kind);

    int rowCount(const QModelIndex& parent = {}) const override;
    QVariant data(const QModelIndex& index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const { return rowCount(); }
    int enabledCount() const;
    QString filter() const { return m_filter; }
    void setFilter(const QString& f);
    QString kind() const { return m_kind; }
    bool loading() const { return m_loading; }

    Q_INVOKABLE void setEnabled(int row, bool enabled);
    Q_INVOKABLE void remove(int row);
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void openFolder();
    Q_INVOKABLE void openHomepage(int row);

   signals:
    void countChanged();
    void filterChanged();
    void loadingChanged();

   private:
    void rebuild();
    int sourceRow(int row) const;

    QPointer<ResourceFolderModel> m_model;
    MinecraftInstance* m_inst = nullptr;
    QString m_kind;
    QString m_filter;
    QList<int> m_rows;  // visible rows -> source rows
    bool m_loading = false;
};
