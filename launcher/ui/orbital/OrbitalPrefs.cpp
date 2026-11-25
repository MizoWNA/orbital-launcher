// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalPrefs.h"

#include <QDir>
#include <QJsonDocument>

#include "Application.h"
#include "FileSystem.h"

namespace {
OrbitalPrefs* s_instance = nullptr;
}

OrbitalPrefs::OrbitalPrefs(const QString& path, QObject* parent) : QObject(parent), m_path(path)
{
    QFile f(m_path);
    if (f.open(QIODevice::ReadOnly)) {
        auto doc = QJsonDocument::fromJson(f.readAll());
        if (doc.isObject())
            m_root = doc.object();
    }
    s_instance = this;
}

OrbitalPrefs* OrbitalPrefs::instance()
{
    if (!s_instance)
        new OrbitalPrefs(FS::PathCombine(APPLICATION->dataRoot(), "orbital.json"), APPLICATION);
    return s_instance;
}

bool OrbitalPrefs::orbitalEnabled()
{
    if (qEnvironmentVariableIsSet("ORBITAL_CLASSIC_UI"))
        return false;
    return instance()->get("enabled", true).toBool();
}

QVariant OrbitalPrefs::get(const QString& key, const QVariant& fallback) const
{
    auto global = m_root.value("global").toObject();
    if (!global.contains(key))
        return fallback;
    return global.value(key).toVariant();
}

void OrbitalPrefs::set(const QString& key, const QVariant& value)
{
    auto global = m_root.value("global").toObject();
    auto json = QJsonValue::fromVariant(value);
    if (global.value(key) == json)
        return;
    global.insert(key, json);
    m_root.insert("global", global);
    save();
    emit changed(key);
}

QVariant OrbitalPrefs::instanceValue(const QString& instanceId, const QString& key, const QVariant& fallback) const
{
    auto inst = m_root.value("instances").toObject().value(instanceId).toObject();
    if (!inst.contains(key))
        return fallback;
    return inst.value(key).toVariant();
}

void OrbitalPrefs::setInstanceValue(const QString& instanceId, const QString& key, const QVariant& value)
{
    auto all = m_root.value("instances").toObject();
    auto inst = all.value(instanceId).toObject();
    if (!value.isValid() || value.isNull())
        inst.remove(key);
    else
        inst.insert(key, QJsonValue::fromVariant(value));
    all.insert(instanceId, inst);
    m_root.insert("instances", all);
    save();
    emit instanceChanged(instanceId, key);
}

void OrbitalPrefs::renameInstance(const QString& from, const QString& to)
{
    auto all = m_root.value("instances").toObject();
    if (!all.contains(from))
        return;
    all.insert(to, all.value(from));
    all.remove(from);
    m_root.insert("instances", all);
    save();
}

void OrbitalPrefs::save() const
{
    QDir().mkpath(QFileInfo(m_path).absolutePath());
    FS::write(m_path, QJsonDocument(m_root).toJson(QJsonDocument::Indented));
}
