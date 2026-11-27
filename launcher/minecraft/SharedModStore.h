// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QString>
#include <QStringList>
#include <QVector>
#include <atomic>
#include <functional>

/**
 * Content-addressed storage so identical mod jars (and resource/shader packs) exist once on disk.
 * <store>/<hh>/<sha256>.dat is one more name for the very same data as the instance's file: an
 * instance file is "shared" when it is a hard link to its store entry (or, where hard links are
 * impossible but reflinks work, a copy-on-write clone). Where neither works the file is simply
 * left alone as a normal copy. Store files are never written to: a file is only ever replaced by
 * renaming a fully verified link over it, and deleting an instance file only removes its name.
 * Nothing in here touches the GUI; every call is safe from a worker thread.
 */
namespace SharedModStore {

enum class Method { Hardlink, Reflink, Copy };

QString methodName(Method m);

/// Which link method works between the store and files in `dir` (probed once per volume pair, cached).
Method probe(const QString& storeDir, const QString& dir);

/// Streamed SHA-256 (hex). Empty on read failure or cancel.
QString hashFile(const QString& path, const std::atomic_bool* cancel = nullptr);

QString entryPath(const QString& storeDir, const QString& hash);

struct AdoptResult {
    enum Status { Linked, AlreadyShared, Skipped, Failed } status = Skipped;
    QString hash;
    qint64 size = 0;
    QString error;
};
/// Make `file` share its content with the store (creating the store entry if it is the first copy).
/// On any problem the original file is left exactly as it was. `knownHash` skips rehashing.
AdoptResult adopt(const QString& storeDir, const QString& file, Method method, const QString& knownHash = {});

struct Candidate {
    QString path;
    QString owner;  // instance name
    qint64 size = 0;
    QString hash;
    bool shared = false;  // already linked to the store entry
};
struct Preview {
    QVector<Candidate> toLink;  // files that would be replaced by a link (or become the store entry)
    qint64 bytesSaved = 0;
    qint64 filesScanned = 0;
    qint64 bytesHashed = 0;
};
struct Root {
    QString owner;
    QString dir;
};
using Progress = std::function<void(qint64 done, qint64 total, const QString& what)>;
/// Hash duplicate candidates under `roots` (recursive; jar/zip/litemod/.disabled only, symlinks ignored).
Preview scan(const QString& storeDir, const QVector<Root>& roots, const std::atomic_bool& cancel, const Progress& progress = {});

struct Stats {
    qint64 entries = 0;
    qint64 storeBytes = 0;   // size of every entry in the store
    qint64 savedBytes = 0;   // bytes that would be duplicated without sharing
    qint64 unusedEntries = 0;
    qint64 unusedBytes = 0;  // entries only the store itself still points to
};
/// Adopt every shareable file under `dirs` (new content becomes the store entry, known content is linked to it).
/// Meant for a freshly installed modpack on a worker thread. Returns how many files ended up shared.
int adoptTree(const QString& storeDir, const QStringList& dirs, const std::atomic_bool* cancel = nullptr);

/**
 * Download avoidance. A persistent index (<store>/index.json) maps platform identities to store entries:
 *   "sha1:<hex>", "sha512:<hex>", "cf:<projectId>:<fileId>", "mr:<versionId>" -> sha256 (+ size).
 * Before downloading a known file, prefill() tries to place it from the store; every placed file is
 * re-hashed (SHA-256 against the store key, plus the expected sha1/sha512 when given) and removed again
 * on any mismatch, so the caller can simply download whatever prefill() reports as false.
 * After a download, learn() adopts the file and records its identities (only those the file proves).
 */
struct Request {
    QString dest;        // where the file must end up
    QStringList keys;    // identity keys, e.g. "cf:12:34"
    QString sha1;        // expected hex digests (optional); also used as lookup keys
    QString sha512;
};
/// Store entry for the first key that resolves to an existing entry of the recorded size; stale keys are pruned.
QString lookup(const QString& storeDir, const QStringList& keys);
/// Place `entry` at `dest` (hardlink > reflink > copy via a temp name), verify it, rename into place.
/// Returns false (and leaves nothing behind) on any problem. `size` receives the file size on success.
bool materialize(const QString& storeDir, const QString& entry, const QString& dest, const QString& expectedSha1 = {},
                 const QString& expectedSha512 = {}, qint64* size = nullptr);
/// For each request: lookup + materialize. result[i] is true when the file is in place and verified.
/// Records the savings counter. Plain file I/O; run it off the GUI thread (or use prefillPumping).
QVector<bool> prefill(const QString& storeDir, const QVector<Request>& reqs, const std::atomic_bool* cancel = nullptr);
/// Adopt the downloaded files and index their identities. Plain file I/O.
void learn(const QString& storeDir, const QVector<Request>& reqs);
/// Same as prefill/learn, but run on a worker thread while a local event loop keeps the caller's GUI alive.
QVector<bool> prefillPumping(const QString& storeDir, const QVector<Request>& reqs);
void learnPumping(const QString& storeDir, const QVector<Request>& reqs);

struct Savings {
    qint64 files = 0;
    qint64 bytes = 0;
};
Savings savings(const QString& storeDir);

Stats stats(const QString& storeDir);
/// Delete entries nobody links to any more (link count 1). Returns bytes freed.
qint64 cleanup(const QString& storeDir, qint64* removed = nullptr);

}  // namespace SharedModStore
