// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QObject>
#include <QVariantList>
#include <QVariantMap>
#include <atomic>
#include <functional>

#include "minecraft/SharedModStore.h"

class OrbitalTasks;

/**
 * Settings > Storage: the shared mod store's numbers, a savings preview, "deduplicate now" and "clean up".
 * All disk work (hashing, linking) runs on a worker thread behind a cancellable OrbitalTasks pill.
 */
class OrbitalStorage : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QVariantMap info READ info NOTIFY infoChanged)
    Q_PROPERTY(QVariantMap preview READ preview NOTIFY previewChanged)

   public:
    explicit OrbitalStorage(OrbitalTasks* tasks, QObject* parent = nullptr);

    bool busy() const { return m_busy; }
    QVariantMap info() const { return m_info; }
    QVariantMap preview() const { return m_preview; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void runPreview();
    Q_INVOKABLE void deduplicate();
    Q_INVOKABLE void cleanup();

   signals:
    void busyChanged();
    void infoChanged();
    void previewChanged();
    void message(const QString& text, bool error);

   private:
    using Report = std::function<void(qint64, qint64, const QString&)>;
    using Work = std::function<QVariantMap(const std::atomic_bool&, const Report&)>;
    void start(const QString& title, Work work, std::function<void(const QVariantMap&)> done);
    QVector<SharedModStore::Root> roots() const;
    QVariantMap gatherInfo(const QVector<SharedModStore::Root>& roots) const;

    OrbitalTasks* m_tasks;
    bool m_busy = false;
    QVariantMap m_info, m_preview;
};
