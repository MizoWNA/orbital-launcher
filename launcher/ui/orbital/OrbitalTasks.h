// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QAbstractListModel>
#include <QPointer>

#include "tasks/Task.h"

/**
 * The download / task dock. Any long-running Task started from Orbital is tracked here, so
 * progress shows up as a floating pill instead of a modal ProgressDialog.
 */
class OrbitalTasks : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(int activeCount READ activeCount NOTIFY countChanged)
    Q_PROPERTY(double overallProgress READ overallProgress NOTIFY progressChanged)

   public:
    enum Roles { TitleRole = Qt::UserRole + 1, StatusRole, ProgressRole, IndeterminateRole, StateRole, ErrorRole, CanAbortRole, IdRole };

    explicit OrbitalTasks(QObject* parent = nullptr);

    /** Track and start a task. Takes ownership of raw tasks (deleteLater when finished). */
    int run(Task* task, const QString& title, std::function<void(bool ok, const QString& error)> onDone = {});
    /** Track a task the caller keeps ownership of (never deleted here). */
    int watch(Task* task, const QString& title);
    int run(Task::Ptr task, const QString& title, std::function<void(bool ok, const QString& error)> onDone = {});

    int rowCount(const QModelIndex& parent = {}) const override;
    QVariant data(const QModelIndex& index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const { return static_cast<int>(m_items.size()); }
    int activeCount() const;
    double overallProgress() const;

    Q_INVOKABLE void abort(int id);
    Q_INVOKABLE void dismiss(int id);

   signals:
    void countChanged();
    void progressChanged();
    void taskFinished(const QString& title, bool ok, const QString& error);

   private:
    struct Item {
        int id;
        QPointer<Task> task;
        Task::Ptr owner;
        QString title;
        QString status;
        qint64 current = 0;
        qint64 total = 0;
        QString state = "running";  // running | succeeded | failed | aborted
        QString error;
    };
    int track(Task* task, Task::Ptr owner, const QString& title, std::function<void(bool, const QString&)> onDone, bool takeOwnership = true);
    int rowOf(int id) const;
    void finish(int id, const QString& state, const QString& error);

    QList<Item> m_items;
    int m_nextId = 1;
};
