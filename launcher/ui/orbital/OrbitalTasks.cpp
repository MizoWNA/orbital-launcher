// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalTasks.h"

#include <QTimer>

OrbitalTasks::OrbitalTasks(QObject* parent) : QAbstractListModel(parent) {}

int OrbitalTasks::run(Task* task, const QString& title, std::function<void(bool, const QString&)> onDone)
{
    return track(task, Task::Ptr(), title, std::move(onDone));
}

int OrbitalTasks::run(Task::Ptr task, const QString& title, std::function<void(bool, const QString&)> onDone)
{
    return track(task.get(), task, title, std::move(onDone));
}

int OrbitalTasks::watch(Task* task, const QString& title)
{
    return track(task, Task::Ptr(), title, {}, false);
}

int OrbitalTasks::track(Task* task, Task::Ptr owner, const QString& title, std::function<void(bool, const QString&)> onDone, bool takeOwnership)
{
    if (!task)
        return -1;
    const int id = m_nextId++;
    const int row = static_cast<int>(m_items.size());
    beginInsertRows({}, row, row);
    m_items.append(Item{ id, task, owner, title, {}, 0, 0, "running", {} });
    endInsertRows();
    emit countChanged();

    auto changed = [this, id] {
        const int r = rowOf(id);
        if (r >= 0) {
            emit dataChanged(index(r), index(r));
            emit progressChanged();
        }
    };
    connect(task, &Task::progress, this, [this, id, changed](qint64 cur, qint64 tot) {
        const int r = rowOf(id);
        if (r < 0)
            return;
        m_items[r].current = cur;
        m_items[r].total = tot;
        changed();
    });
    connect(task, &Task::status, this, [this, id, changed](QString s) {
        const int r = rowOf(id);
        if (r < 0)
            return;
        m_items[r].status = s;
        changed();
    });
    connect(task, &Task::abortStatusChanged, this, changed);

    const bool owned = !owner && takeOwnership;
    auto done = std::make_shared<std::function<void(bool, const QString&)>>(std::move(onDone));
    connect(task, &Task::succeeded, this, [this, id, done, task, owned] {
        finish(id, "succeeded", {});
        if (*done)
            (*done)(true, {});
        if (owned)
            task->deleteLater();
    });
    connect(task, &Task::failed, this, [this, id, done, task, owned](QString reason) {
        finish(id, "failed", reason);
        if (*done)
            (*done)(false, reason);
        if (owned)
            task->deleteLater();
    });
    connect(task, &Task::aborted, this, [this, id, done, task, owned] {
        finish(id, "aborted", tr("Cancelled"));
        if (*done)
            (*done)(false, tr("Cancelled"));
        if (owned)
            task->deleteLater();
    });

    // start on the next loop iteration so callers can finish wiring their own signals first
    QTimer::singleShot(0, task, [task] {
        // only a task nobody has started yet; a running or already finished one (a launch step, say) must be left alone
        if (task->getState() == Task::State::Inactive)
            task->start();
    });
    return id;
}

void OrbitalTasks::finish(int id, const QString& state, const QString& error)
{
    const int r = rowOf(id);
    if (r < 0)
        return;
    m_items[r].state = state;
    m_items[r].error = error;
    m_items[r].task = nullptr;
    emit dataChanged(index(r), index(r));
    emit countChanged();
    emit progressChanged();
    emit taskFinished(m_items[r].title, state == "succeeded", error);
    // successful tasks fade from the dock on their own, failures stay until dismissed
    if (state == "succeeded")
        QTimer::singleShot(4000, this, [this, id] { dismiss(id); });
}

void OrbitalTasks::abort(int id)
{
    const int r = rowOf(id);
    if (r >= 0 && m_items[r].task)
        m_items[r].task->abort();
}

void OrbitalTasks::dismiss(int id)
{
    const int r = rowOf(id);
    if (r < 0 || m_items[r].state == "running")
        return;
    beginRemoveRows({}, r, r);
    m_items.removeAt(r);
    endRemoveRows();
    emit countChanged();
    emit progressChanged();
}

int OrbitalTasks::rowOf(int id) const
{
    for (int i = 0; i < m_items.size(); i++)
        if (m_items[i].id == id)
            return i;
    return -1;
}

int OrbitalTasks::rowCount(const QModelIndex& parent) const
{
    return parent.isValid() ? 0 : static_cast<int>(m_items.size());
}

int OrbitalTasks::activeCount() const
{
    int n = 0;
    for (const auto& it : m_items)
        n += it.state == "running" ? 1 : 0;
    return n;
}

double OrbitalTasks::overallProgress() const
{
    qint64 cur = 0, tot = 0;
    for (const auto& it : m_items) {
        if (it.state != "running" || it.total <= 0)
            continue;
        cur += it.current;
        tot += it.total;
    }
    return tot > 0 ? double(cur) / double(tot) : -1.0;
}

QVariant OrbitalTasks::data(const QModelIndex& idx, int role) const
{
    if (!idx.isValid() || idx.row() >= m_items.size())
        return {};
    const auto& it = m_items.at(idx.row());
    switch (role) {
        case TitleRole:
            return it.title;
        case StatusRole:
            return it.status;
        case ProgressRole:
            return it.state != "running" ? 1.0 : (it.total > 0 ? double(it.current) / double(it.total) : 0.0);
        case IndeterminateRole:
            return it.state == "running" && it.total <= 0;
        case StateRole:
            return it.state;
        case ErrorRole:
            return it.error;
        case CanAbortRole:
            return it.task && it.task->canAbort();
        case IdRole:
            return it.id;
        default:
            return {};
    }
}

QHash<int, QByteArray> OrbitalTasks::roleNames() const
{
    return { { TitleRole, "title" },     { StatusRole, "status" }, { ProgressRole, "progress" }, { IndeterminateRole, "indeterminate" },
             { StateRole, "state" },     { ErrorRole, "error" },   { CanAbortRole, "canAbort" }, { IdRole, "taskId" } };
}
