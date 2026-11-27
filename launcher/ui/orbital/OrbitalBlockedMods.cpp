// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalBlockedMods.h"

#include <QDesktopServices>
#include <QDirIterator>
#include <QFileInfo>
#include <QUrl>

#include "Application.h"
#include "modplatform/helpers/HashUtils.h"
#include "settings/SettingsObject.h"

OrbitalBlockedMods::OrbitalBlockedMods(QList<BlockedMod>& mods, const QString& hashType, QObject* parent)
    : QObject(parent), m_mods(mods), m_hashType(hashType)
{
    m_hashingTask = shared_qobject_ptr<ConcurrentTask>(
        new ConcurrentTask("MakeHashesTask", APPLICATION->settings()->get("NumberOfConcurrentTasks").toInt()));
    connect(m_hashingTask.get(), &Task::finished, this, [this] {
        if (m_rehash)
            runHashTask();
    });
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &OrbitalBlockedMods::directoryChanged);
}

void OrbitalBlockedMods::start()
{
    const auto s = APPLICATION->settings();
    watchPath(s->get("DownloadsDir").toString(), s->get("DownloadsDirWatchRecursive").toBool());
    watchPath(s->get("CentralModsDir").toString(), true);
    scanPaths();
    emit changed();
}

QVariantMap OrbitalBlockedMods::state() const
{
    QVariantList mods;
    bool all = true;
    for (const auto& m : m_mods) {
        mods << QVariantMap{ { "name", m.name }, { "url", m.websiteUrl }, { "matched", m.matched }, { "path", m.localPath }, { "disabled", m.disabled } };
        all = all && m.matched;
    }
    return { { "mods", mods }, { "watching", m_watcher.directories() }, { "all", all } };
}

void OrbitalBlockedMods::openAll(bool missingOnly)
{
    for (const auto& m : m_mods)
        if (!missingOnly || !m.matched)
            QDesktopServices::openUrl(QUrl(m.websiteUrl));
}

void OrbitalBlockedMods::openOne(int i)
{
    if (i >= 0 && i < m_mods.size())
        QDesktopServices::openUrl(QUrl(m_mods[i].websiteUrl));
}

void OrbitalBlockedMods::addFolder(const QString& dir)
{
    if (dir.isEmpty())
        return;
    m_watcher.addPath(dir);
    scanPath(dir, true);
    emit changed();
}

void OrbitalBlockedMods::addFile(const QString& path)
{
    m_pending.insert(path);
    m_watcher.addPath(QFileInfo(path).dir().absolutePath());
    runHashTask();
    emit changed();
}

void OrbitalBlockedMods::directoryChanged(const QString& path)
{
    validateMatchedMods();
    scanPath(path, true);
}

void OrbitalBlockedMods::watchPath(const QString& path, bool recursive)
{
    QFileInfo info(path);
    if (!info.isReadable())
        return;
    const auto canon = info.canonicalFilePath();
    if (m_watcher.directories().contains(canon))
        return;
    m_watcher.addPath(canon);
    if (!info.isDir() || !recursive)
        return;
    QDirIterator it(canon, QDir::Dirs | QDir::NoDotAndDotDot, QDirIterator::NoIteratorFlags);
    while (it.hasNext())
        watchPath(QDir(it.next()).canonicalPath(), recursive);
}

void OrbitalBlockedMods::scanPaths()
{
    for (const auto& dir : m_watcher.directories())
        scanPath(dir, false);
    runHashTask();
}

void OrbitalBlockedMods::scanPath(const QString& path, bool startTask)
{
    QDirIterator it(path, QDir::Files | QDir::Hidden, QDirIterator::NoIteratorFlags);
    while (it.hasNext()) {
        const QString file = it.next();
        if (checkValidPath(file))
            m_pending.insert(file);
    }
    if (startTask)
        runHashTask();
}

void OrbitalBlockedMods::buildHashTask(const QString& path)
{
    auto task = Hashing::createHasher(path, m_hashType);
    connect(task.get(), &Task::succeeded, this, [this, task, path] { checkMatchHash(task->getResult(), path); });
    m_hashingTask->addTask(task);
}

void OrbitalBlockedMods::checkMatchHash(const QString& hash, const QString& path)
{
    const auto downloadDir = QFileInfo(APPLICATION->settings()->get("DownloadsDir").toString()).absoluteFilePath();
    const auto moveFiles = APPLICATION->settings()->get("MoveModsFromDownloadsDir").toBool();
    for (auto& mod : m_mods) {
        if (mod.matched || mod.hash.compare(hash, Qt::CaseInsensitive) != 0)
            continue;
        mod.matched = true;
        mod.localPath = path;
        if (moveFiles)
            mod.move = QFileInfo(path).absoluteFilePath().startsWith(downloadDir);
        emit changed();
        break;
    }
}

bool OrbitalBlockedMods::checkValidPath(const QString& path)
{
    const QString filename = QFileInfo(path).fileName();
    auto lax = [](QString a, QString b) {
        for (QChar sep : { '-', '+', '.', '_' }) {
            a.replace(sep, ' ');
            b.replace(sep, ' ');
        }
        return a.toLower().simplified() == b.toLower().simplified();
    };
    const auto downloadDir = QFileInfo(APPLICATION->settings()->get("DownloadsDir").toString()).absoluteFilePath();
    const auto moveFiles = APPLICATION->settings()->get("MoveModsFromDownloadsDir").toBool();
    for (auto& mod : m_mods) {
        if (mod.name.compare(filename, Qt::CaseInsensitive) == 0) {
            if (!mod.matched && mod.hash.isEmpty()) {
                mod.matched = true;
                mod.localPath = path;
                if (moveFiles)
                    mod.move = QFileInfo(path).absoluteFilePath().startsWith(downloadDir);
                emit changed();
                return false;
            }
            return true;
        }
        if (lax(filename, mod.name))
            return true;
    }
    return false;
}

void OrbitalBlockedMods::validateMatchedMods()
{
    bool any = false;
    for (auto& mod : m_mods) {
        if (mod.matched && !QFileInfo(mod.localPath).isFile()) {
            mod.matched = false;
            mod.localPath.clear();
            any = true;
        }
    }
    if (any)
        emit changed();
}

void OrbitalBlockedMods::runHashTask()
{
    if (m_hashingTask->isRunning()) {
        m_rehash = true;
        return;
    }
    m_rehash = false;
    if (m_pending.isEmpty())
        return;
    for (const auto& p : std::as_const(m_pending))
        buildHashTask(p);
    m_pending.clear();
    m_hashingTask->start();
}
