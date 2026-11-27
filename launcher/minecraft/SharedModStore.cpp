// SPDX-License-Identifier: GPL-3.0-only
#include "SharedModStore.h"

#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QEventLoop>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QHash>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QtConcurrent>
#include <QMap>
#include <QMutex>
#include <QSet>
#include <QStorageInfo>
#include <QUuid>
#include <filesystem>

#include "FileSystem.h"
#include "StringUtils.h"

namespace fs = std::filesystem;

namespace SharedModStore {

namespace {
fs::path P(const QString& s)
{
    return fs::path(StringUtils::toStdString(s));
}
QString volumeKey(const QString& dir)
{
    QStorageInfo si(dir);
    return si.rootPath() + "|" + QString::fromLatin1(si.device());
}
bool sharedSuffix(const QString& name)
{
    const auto n = name.toLower();
    return n.endsWith(".jar") || n.endsWith(".zip") || n.endsWith(".litemod") || n.endsWith(".disabled") || n.endsWith(".jar.disabled");
}
QString tmpName(const QString& beside)
{
    return beside + ".orbital-" + QUuid::createUuid().toString(QUuid::Id128).left(8) + ".tmp";
}
bool sameFile(const QString& a, const QString& b)
{
    std::error_code ec;
    return fs::equivalent(P(a), P(b), ec) && !ec;
}
// Create `dst` as a link of `src`; returns true only if dst then exists with the same size.
bool makeLink(const QString& src, const QString& dst, Method m)
{
    std::error_code ec;
    if (m == Method::Hardlink) {
        fs::create_hard_link(P(src), P(dst), ec);
        if (ec)
            return false;
        return sameFile(src, dst);
    }
    if (m == Method::Reflink) {
        if (!FS::clone_file(src, dst, ec) || ec) {
            std::error_code ign;
            fs::remove(P(dst), ign);
            return false;
        }
        return QFileInfo(src).size() == QFileInfo(dst).size();
    }
    return false;
}
struct HashKey {
    QString path;
    qint64 size, mtime;
    bool operator<(const HashKey& o) const { return std::tie(path, size, mtime) < std::tie(o.path, o.size, o.mtime); }
};
QMutex s_mutex;
QMap<QString, Method> s_probed;
struct Digests {
    QString sha256, sha1;
};
QMap<HashKey, Digests> s_hashes;  // reuse between preview and apply (same path, size and mtime)

// One pass over the file: SHA-256 plus (cheaply) SHA-1, and SHA-512 when asked for.
bool hashStream(const QString& path, const std::atomic_bool* cancel, QString* sha256, QString* sha1, QString* sha512 = nullptr)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly))
        return false;
    QCryptographicHash h256(QCryptographicHash::Sha256), h1(QCryptographicHash::Sha1), h512(QCryptographicHash::Sha512);
    while (!f.atEnd()) {
        if (cancel && cancel->load())
            return false;
        const auto buf = f.read(1 << 20);
        if (buf.isEmpty() && f.error() != QFileDevice::NoError)
            return false;
        h256.addData(buf);
        h1.addData(buf);
        if (sha512)
            h512.addData(buf);
    }
    if (sha256)
        *sha256 = QString::fromLatin1(h256.result().toHex());
    if (sha1)
        *sha1 = QString::fromLatin1(h1.result().toHex());
    if (sha512)
        *sha512 = QString::fromLatin1(h512.result().toHex());
    return true;
}

QString cachedHash(const QString& path, const std::atomic_bool* cancel, qint64* hashedBytes = nullptr, QString* sha1Out = nullptr)
{
    QFileInfo fi(path);
    HashKey k{ fi.absoluteFilePath(), fi.size(), fi.lastModified().toMSecsSinceEpoch() };
    {
        QMutexLocker l(&s_mutex);
        auto it = s_hashes.constFind(k);
        if (it != s_hashes.constEnd()) {
            if (sha1Out)
                *sha1Out = it.value().sha1;
            return it.value().sha256;
        }
    }
    QString h, h1;
    if (!hashStream(path, cancel, &h, &h1))
        h.clear();
    // a file that changed while hashing is never trusted
    QFileInfo after(path);
    if (h.isEmpty() || after.size() != k.size || after.lastModified().toMSecsSinceEpoch() != k.mtime)
        return {};
    if (hashedBytes)
        *hashedBytes += k.size;
    QMutexLocker l(&s_mutex);
    if (s_hashes.size() > 200000)
        s_hashes.clear();
    s_hashes.insert(k, { h, h1 });
    if (sha1Out)
        *sha1Out = h1;
    return h;
}

// ---- identity index ----------------------------------------------------------------------------
struct Index {
    bool loaded = false, dirty = false;
    QHash<QString, QString> map;  // key -> "<sha256>|<size>"
};
QHash<QString, Index> s_index;  // per store dir, guarded by s_mutex

QString indexFile(const QString& storeDir)
{
    return QDir(storeDir).filePath("index.json");
}
Index& loadedIndex(const QString& storeDir)  // s_mutex must be held
{
    auto& ix = s_index[storeDir];
    if (!ix.loaded) {
        ix.loaded = true;
        QFile f(indexFile(storeDir));
        if (f.open(QIODevice::ReadOnly)) {
            const auto doc = QJsonDocument::fromJson(f.readAll());  // a damaged file just means an empty index
            const auto keys = doc.object().value("keys").toObject();
            for (auto it = keys.begin(); it != keys.end(); ++it)
                if (it.value().isString())
                    ix.map.insert(it.key(), it.value().toString());
        }
    }
    return ix;
}
void indexPut(const QString& storeDir, const QString& key, const QString& sha256, qint64 size)
{
    if (key.isEmpty() || sha256.isEmpty())
        return;
    QMutexLocker l(&s_mutex);
    auto& ix = loadedIndex(storeDir);
    const auto v = sha256 + "|" + QString::number(size);
    auto it = ix.map.find(key);
    if (it == ix.map.end() || *it != v) {
        ix.map.insert(key, v);
        ix.dirty = true;
    }
}
void indexFlush(const QString& storeDir)
{
    QJsonObject keys;
    {
        QMutexLocker l(&s_mutex);
        auto& ix = loadedIndex(storeDir);
        if (!ix.dirty)
            return;
        for (auto it = ix.map.begin(); it != ix.map.end(); ++it)
            keys.insert(it.key(), it.value());
        ix.dirty = false;
    }
    QDir().mkpath(storeDir);
    QSaveFile f(indexFile(storeDir));  // atomic: temp file + rename
    if (f.open(QIODevice::WriteOnly)) {
        f.write(QJsonDocument(QJsonObject{ { "v", 1 }, { "keys", keys } }).toJson(QJsonDocument::Compact));
        if (!f.commit()) {
            QMutexLocker l(&s_mutex);
            s_index[storeDir].dirty = true;
        }
    }
}
QString savingsFile(const QString& storeDir)
{
    return QDir(storeDir).filePath("savings.json");
}
void addSavings(const QString& storeDir, qint64 files, qint64 bytes)
{
    QMutexLocker l(&s_mutex);  // also serialises the read-modify-write
    qint64 f0 = 0, b0 = 0;
    QFile in(savingsFile(storeDir));
    if (in.open(QIODevice::ReadOnly)) {
        const auto o = QJsonDocument::fromJson(in.readAll()).object();
        f0 = static_cast<qint64>(o.value("files").toDouble());
        b0 = static_cast<qint64>(o.value("bytes").toDouble());
        in.close();
    }
    QSaveFile out(savingsFile(storeDir));
    if (out.open(QIODevice::WriteOnly)) {
        out.write(QJsonDocument(QJsonObject{ { "files", static_cast<double>(f0 + files) }, { "bytes", static_cast<double>(b0 + bytes) } })
                      .toJson(QJsonDocument::Compact));
        out.commit();
    }
}
}  // namespace

QString methodName(Method m)
{
    switch (m) {
        case Method::Hardlink:
            return "hardlinks";
        case Method::Reflink:
            return "reflinks";
        default:
            return "copies";
    }
}

Method probe(const QString& storeDir, const QString& dir)
{
    const auto key = volumeKey(storeDir) + "->" + volumeKey(dir);
    {
        QMutexLocker l(&s_mutex);
        if (s_probed.contains(key))
            return s_probed.value(key);
    }
    Method result = Method::Copy;
    QDir().mkpath(storeDir);
    const auto id = QUuid::createUuid().toString(QUuid::Id128).left(8);
    const auto a = QDir(dir).filePath(".orbital-probe-" + id);
    const auto b = QDir(storeDir).filePath(".orbital-probe-" + id);
    QFile f(a);
    if (f.open(QIODevice::WriteOnly)) {
        f.write("orbital shared storage probe");
        f.close();
        if (makeLink(a, b, Method::Hardlink))
            result = Method::Hardlink;
        else if (makeLink(a, b, Method::Reflink))
            result = Method::Reflink;
    }
    std::error_code ec;
    fs::remove(P(a), ec);
    fs::remove(P(b), ec);
    QMutexLocker l(&s_mutex);
    s_probed.insert(key, result);
    return result;
}

QString hashFile(const QString& path, const std::atomic_bool* cancel)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly))
        return {};
    QCryptographicHash h(QCryptographicHash::Sha256);
    QByteArray buf;
    while (!f.atEnd()) {
        if (cancel && cancel->load())
            return {};
        buf = f.read(1 << 20);
        if (buf.isEmpty() && f.error() != QFileDevice::NoError)
            return {};
        h.addData(buf);
    }
    return QString::fromLatin1(h.result().toHex());
}

QString entryPath(const QString& storeDir, const QString& hash)
{
    return QDir(storeDir).filePath(hash.left(2) + "/" + hash + ".dat");
}

AdoptResult adopt(const QString& storeDir, const QString& file, Method method, const QString& knownHash)
{
    AdoptResult r;
    QFileInfo fi(file);
    if (method == Method::Copy || !fi.isFile() || fi.isSymLink()) {
        return r;  // Skipped: nothing to gain, nothing touched
    }
    r.size = fi.size();
    const auto mtime = fi.lastModified();
    r.hash = knownHash.isEmpty() ? cachedHash(file, nullptr) : knownHash;
    if (r.hash.isEmpty()) {
        r.status = AdoptResult::Failed;
        r.error = "could not read or hash the file";
        return r;
    }
    QFileInfo again(file);
    if (again.size() != r.size || again.lastModified() != mtime) {
        r.status = AdoptResult::Skipped;  // in use / changing: leave it
        return r;
    }

    const auto entry = entryPath(storeDir, r.hash);
    QDir().mkpath(QFileInfo(entry).absolutePath());
    if (QFileInfo::exists(entry)) {
        if (sameFile(entry, file)) {
            r.status = AdoptResult::AlreadyShared;
            return r;
        }
        if (QFileInfo(entry).size() != r.size) {
            r.status = AdoptResult::Failed;  // corrupt store entry: never trust or touch it
            r.error = "store entry has the wrong size";
            return r;
        }
    } else if (method == Method::Hardlink) {
        // the store entry is simply a second name for this very file (atomic; EEXIST if we lost a race)
        std::error_code ec;
        fs::create_hard_link(P(file), P(entry), ec);
        if (ec && !QFileInfo::exists(entry)) {
            r.status = AdoptResult::Failed;
            r.error = QString::fromStdString(ec.message());
            return r;
        }
        if (sameFile(entry, file)) {
            r.status = AdoptResult::Linked;
            return r;
        }
    } else {
        const auto tmp = tmpName(entry);
        if (!makeLink(file, tmp, method)) {
            r.status = AdoptResult::Failed;
            r.error = "could not clone into the store";
            return r;
        }
        std::error_code ec;
        fs::rename(P(tmp), P(entry), ec);
        if (ec) {
            fs::remove(P(tmp), ec);
            r.status = AdoptResult::Failed;
            return r;
        }
        r.status = AdoptResult::Linked;  // the original stays a normal file; it is the store entry that is the clone
        return r;
    }

    // entry exists with identical content (same hash, same size): swap the instance file for a link to it
    const auto tmp = tmpName(file);
    if (!makeLink(entry, tmp, method)) {
        r.status = AdoptResult::Failed;
        r.error = "could not create the link";
        std::error_code ec;
        fs::remove(P(tmp), ec);
        return r;
    }
    std::error_code ec;
    fs::rename(P(tmp), P(file), ec);  // atomic replace; fails (and keeps the original) if something holds the file open on Windows
    if (ec || !QFileInfo(file).isFile() || QFileInfo(file).size() != r.size) {
        std::error_code ign;
        fs::remove(P(tmp), ign);
        r.status = QFileInfo(file).isFile() ? AdoptResult::Skipped : AdoptResult::Failed;
        r.error = ec ? QString::fromStdString(ec.message()) : QString("verification failed");
        return r;
    }
    r.status = AdoptResult::Linked;
    return r;
}

Preview scan(const QString& storeDir, const QVector<Root>& roots, const std::atomic_bool& cancel, const Progress& progress)
{
    Preview out;
    // sizes already in the store: a lone file with such a size may still match an entry
    QSet<qint64> storeSizes;
    {
        QDirIterator it(storeDir, { "*.dat" }, QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            it.next();
            storeSizes.insert(it.fileInfo().size());
        }
    }
    QVector<Candidate> all;
    QMap<qint64, int> sizeCount;
    for (const auto& root : roots) {
        if (cancel)
            return out;
        QDirIterator it(root.dir, QDir::Files | QDir::NoSymLinks | QDir::Hidden, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            it.next();
            const auto fi = it.fileInfo();
            if (!sharedSuffix(fi.fileName()) || fi.size() < 1024 || fi.fileName().endsWith(".tmp"))
                continue;
            all.append({ fi.absoluteFilePath(), root.owner, fi.size(), {}, false });
            sizeCount[fi.size()]++;
        }
    }
    out.filesScanned = all.size();
    QVector<Candidate*> work;
    for (auto& c : all)
        if (sizeCount.value(c.size) > 1 || storeSizes.contains(c.size))
            work.append(&c);
    qint64 done = 0;
    for (auto* c : work) {
        if (cancel)
            return out;
        c->hash = cachedHash(c->path, &cancel, &out.bytesHashed);
        if (progress)
            progress(++done, work.size(), QFileInfo(c->path).fileName());
    }
    // group by hash; a file is "already shared" when it is the same inode as the store entry
    QMap<QString, QVector<Candidate*>> groups;
    for (auto* c : work)
        if (!c->hash.isEmpty())
            groups[c->hash].append(c);
    for (auto it = groups.begin(); it != groups.end(); ++it) {
        const auto entry = entryPath(storeDir, it.key());
        const bool haveEntry = QFileInfo::exists(entry);
        QVector<Candidate*> pending;
        for (auto* c : it.value()) {
            if (haveEntry && sameFile(entry, c->path))
                c->shared = true;
            else
                pending.append(c);
        }
        // without an entry the first file becomes it (costs nothing), the rest are the saving
        const int skip = haveEntry ? 0 : 1;
        if (!haveEntry && pending.size() < 2)
            continue;
        for (int i = 0; i < pending.size(); i++) {
            out.toLink.append(*pending[i]);
            if (i >= skip || haveEntry)
                out.bytesSaved += pending[i]->size;
        }
    }
    return out;
}

QString lookup(const QString& storeDir, const QStringList& keys)
{
    QStringList stale;
    QString found;
    {
        QMutexLocker l(&s_mutex);
        auto& ix = loadedIndex(storeDir);
        for (const auto& k : keys) {
            const auto v = ix.map.value(k);
            if (v.isEmpty())
                continue;
            const auto parts = v.split('|');
            const auto entry = parts.size() == 2 ? entryPath(storeDir, parts[0]) : QString();
            if (!entry.isEmpty() && QFileInfo(entry).isFile() && QFileInfo(entry).size() == parts[1].toLongLong()) {
                found = entry;
                break;
            }
            stale << k;
        }
        for (const auto& k : stale) {
            ix.map.remove(k);
            ix.dirty = true;
        }
    }
    if (!stale.isEmpty())
        indexFlush(storeDir);
    return found;
}

bool materialize(const QString& storeDir, const QString& entry, const QString& dest, const QString& expectedSha1, const QString& expectedSha512,
                 qint64* size)
{
    // the entry's file name is its SHA-256: that is what the placed file must hash to
    const auto want = QFileInfo(entry).completeBaseName();
    if (want.size() != 64 || !QFileInfo(entry).isFile() || QFileInfo(entry).isSymLink())
        return false;
    const auto destDir = QFileInfo(dest).absolutePath();
    if (!QDir().mkpath(destDir))
        return false;
    const auto method = probe(storeDir, destDir);
    const auto tmp = tmpName(dest);
    std::error_code ec;
    bool placed = makeLink(entry, tmp, method);
    if (!placed && method != Method::Copy)
        placed = makeLink(entry, tmp, method == Method::Hardlink ? Method::Reflink : Method::Hardlink);
    if (!placed) {
        fs::remove(P(tmp), ec);
        placed = QFile::copy(entry, tmp);
    }
    auto fail = [&] {
        std::error_code e;
        fs::remove(P(tmp), e);  // removes only the temp name; the store entry's data lives on under its own name
        return false;
    };
    if (!placed)
        return fail();
    QString s256, s1, s512;
    if (!hashStream(tmp, nullptr, &s256, &s1, expectedSha512.isEmpty() ? nullptr : &s512))
        return fail();
    if (s256 != want)
        return fail();
    if (!expectedSha1.isEmpty() && s1.compare(expectedSha1, Qt::CaseInsensitive) != 0)
        return fail();
    if (!expectedSha512.isEmpty() && s512.compare(expectedSha512, Qt::CaseInsensitive) != 0)
        return fail();
    const auto sz = QFileInfo(tmp).size();
    fs::rename(P(tmp), P(dest), ec);
    if (ec)
        return fail();
    if (size)
        *size = sz;
    return true;
}

QVector<bool> prefill(const QString& storeDir, const QVector<Request>& reqs, const std::atomic_bool* cancel)
{
    QVector<bool> out(reqs.size(), false);
    qint64 files = 0, bytes = 0;
    for (int i = 0; i < reqs.size(); i++) {
        if (cancel && cancel->load())
            break;
        const auto& r = reqs[i];
        if (r.dest.isEmpty() || QFileInfo::exists(r.dest))
            continue;  // never overwrite what is already there
        QStringList keys = r.keys;
        if (!r.sha512.isEmpty())
            keys.prepend("sha512:" + r.sha512.toLower());
        if (!r.sha1.isEmpty())
            keys.prepend("sha1:" + r.sha1.toLower());
        const auto entry = lookup(storeDir, keys);
        if (entry.isEmpty())
            continue;
        qint64 size = 0;
        if (materialize(storeDir, entry, r.dest, r.sha1, r.sha512, &size)) {
            out[i] = true;
            files++;
            bytes += size;
        } else {
            qWarning() << "SharedModStore: could not reuse" << entry << "for" << r.dest << "- downloading instead";
        }
    }
    if (files > 0) {
        addSavings(storeDir, files, bytes);
        qInfo() << "SharedModStore: reused" << files << "files from the store, avoided downloading" << bytes << "bytes";
    }
    return out;
}

void learn(const QString& storeDir, const QVector<Request>& reqs)
{
    for (const auto& r : reqs) {
        if (!QFileInfo(r.dest).isFile())
            continue;
        QString s256, s1, s512;
        if (!hashStream(r.dest, nullptr, &s256, &s1, r.sha512.isEmpty() ? nullptr : &s512))
            continue;
        const auto size = QFileInfo(r.dest).size();
        const auto method = probe(storeDir, QFileInfo(r.dest).absolutePath());
        if (method == Method::Copy)
            continue;  // nothing is stored on volumes that cannot link, so there is nothing to index
        const auto res = adopt(storeDir, r.dest, method, s256);
        if (res.status != AdoptResult::Linked && res.status != AdoptResult::AlreadyShared)
            continue;
        indexPut(storeDir, "sha1:" + s1, s256, size);
        // platform ids / foreign digests are only trusted when the file itself proves them
        const bool ok1 = !r.sha1.isEmpty() && s1.compare(r.sha1, Qt::CaseInsensitive) == 0;
        const bool ok512 = !r.sha512.isEmpty() && s512.compare(r.sha512, Qt::CaseInsensitive) == 0;
        if (ok512)
            indexPut(storeDir, "sha512:" + s512, s256, size);
        if (ok1 || ok512)
            for (const auto& k : r.keys)
                indexPut(storeDir, k, s256, size);
    }
    indexFlush(storeDir);
}

namespace {
template <typename T>
T pump(std::function<T()> work)
{
    QFutureWatcher<T> w;
    QEventLoop loop;
    QObject::connect(&w, &QFutureWatcher<T>::finished, &loop, &QEventLoop::quit);
    w.setFuture(QtConcurrent::run(work));
    if (!w.isFinished())
        loop.exec();
    return w.result();
}
}  // namespace

QVector<bool> prefillPumping(const QString& storeDir, const QVector<Request>& reqs)
{
    if (reqs.isEmpty())
        return {};
    return pump<QVector<bool>>([storeDir, reqs] { return prefill(storeDir, reqs); });
}

void learnPumping(const QString& storeDir, const QVector<Request>& reqs)
{
    if (reqs.isEmpty())
        return;
    (void)pump<bool>([storeDir, reqs] {
        learn(storeDir, reqs);
        return true;
    });
}

Savings savings(const QString& storeDir)
{
    QMutexLocker l(&s_mutex);
    QFile in(savingsFile(storeDir));
    Savings s;
    if (in.open(QIODevice::ReadOnly)) {
        const auto o = QJsonDocument::fromJson(in.readAll()).object();
        s.files = static_cast<qint64>(o.value("files").toDouble());
        s.bytes = static_cast<qint64>(o.value("bytes").toDouble());
    }
    return s;
}

Stats stats(const QString& storeDir)
{
    Stats s;
    QDirIterator it(storeDir, { "*.dat" }, QDir::Files, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        it.next();
        const auto size = it.fileInfo().size();
        std::error_code ec;
        const auto links = fs::hard_link_count(P(it.filePath()), ec);
        s.entries++;
        s.storeBytes += size;
        if (ec)
            continue;
        if (links <= 1) {
            s.unusedEntries++;
            s.unusedBytes += size;
        } else if (links > 2) {
            s.savedBytes += size * static_cast<qint64>(links - 2);
        }
    }
    return s;
}

qint64 cleanup(const QString& storeDir, qint64* removed)
{
    qint64 freed = 0, n = 0;
    QDirIterator it(storeDir, { "*.dat" }, QDir::Files, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        it.next();
        std::error_code ec;
        // re-checked right before deleting; an entry some instance still links to has a count above 1
        if (fs::hard_link_count(P(it.filePath()), ec) == 1 && !ec) {
            const auto size = it.fileInfo().size();
            if (fs::remove(P(it.filePath()), ec) && !ec) {
                freed += size;
                n++;
            }
        }
    }
    if (removed)
        *removed = n;
    return freed;
}

int adoptTree(const QString& storeDir, const QStringList& dirs, const std::atomic_bool* cancel)
{
    int shared = 0;
    for (const auto& dir : dirs) {
        if (!QFileInfo(dir).isDir())
            continue;
        const auto method = probe(storeDir, dir);
        if (method == Method::Copy)
            continue;  // nothing to gain on this volume
        QDirIterator it(dir, QDir::Files | QDir::NoSymLinks, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            if (cancel && cancel->load())
                return shared;
            const auto path = it.next();
            if (!sharedSuffix(it.fileName()) || it.fileInfo().size() < 1024)
                continue;
            QString sha1;
            cachedHash(path, cancel, nullptr, &sha1);  // computed together with the SHA-256; adopt() reuses it
            const auto r = adopt(storeDir, path, method);
            if (r.status == AdoptResult::Linked || r.status == AdoptResult::AlreadyShared) {
                shared++;
                if (!sha1.isEmpty())
                    indexPut(storeDir, "sha1:" + sha1, r.hash, r.size);
            }
        }
    }
    indexFlush(storeDir);
    return shared;
}

}  // namespace SharedModStore
