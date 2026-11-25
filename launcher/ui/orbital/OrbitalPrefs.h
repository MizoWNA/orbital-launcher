// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QJsonObject>
#include <QObject>
#include <QVariantMap>

/**
 * Small JSON-backed store for Orbital UI state that has no home in Prism's settings:
 * appearance (accent, motion, blur, glyphs, tile size) and per-instance choices
 * such as which background the Library shows behind an instance.
 *
 * Lives at <data root>/orbital.json so it never collides with launcher or instance settings.
 */
class OrbitalPrefs : public QObject {
    Q_OBJECT
   public:
    explicit OrbitalPrefs(const QString& path, QObject* parent = nullptr);

    static OrbitalPrefs* instance();

    Q_INVOKABLE QVariant get(const QString& key, const QVariant& fallback = {}) const;
    Q_INVOKABLE void set(const QString& key, const QVariant& value);

    Q_INVOKABLE QVariant instanceValue(const QString& instanceId, const QString& key, const QVariant& fallback = {}) const;
    Q_INVOKABLE void setInstanceValue(const QString& instanceId, const QString& key, const QVariant& value);
    void renameInstance(const QString& from, const QString& to);

    /** Whether the Orbital UI replaces the classic main window. Read before MainWindow builds its widgets. */
    static bool orbitalEnabled();

   signals:
    void changed(const QString& key);
    void instanceChanged(const QString& instanceId, const QString& key);

   private:
    void save() const;

    QString m_path;
    QJsonObject m_root;
};
