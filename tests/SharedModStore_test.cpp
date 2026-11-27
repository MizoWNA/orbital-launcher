// SPDX-License-Identifier: GPL-3.0-only
#include <QCryptographicHash>
#include <QTemporaryDir>
#include <QTest>
#include <filesystem>

#include "minecraft/SharedModStore.h"

namespace SMS = SharedModStore;

class SharedModStoreTest : public QObject {
    Q_OBJECT

    static QString write(const QString& path, const QByteArray& data)
    {
        QDir().mkpath(QFileInfo(path).absolutePath());
        QFile f(path);
        if (!f.open(QIODevice::WriteOnly))
            return {};
        f.write(data);
        return path;
    }
    static QByteArray read(const QString& path)
    {
        QFile f(path);
        if (!f.open(QIODevice::ReadOnly))
            return {};
        return f.readAll();
    }

   private slots:
    void shareDeleteAndCleanup()
    {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const QString store = tmp.filePath("store");
        const QByteArray jar(5000, 'J');
        const auto a = write(tmp.filePath("A/mods/x.jar"), jar);
        const auto b = write(tmp.filePath("B/mods/renamed.jar"), jar);
        const auto c = write(tmp.filePath("C/mods/other.jar"), QByteArray(5000, 'K'));

        std::atomic_bool cancel{ false };
        auto pv = SMS::scan(store, { { "A", tmp.filePath("A/mods") }, { "B", tmp.filePath("B/mods") }, { "C", tmp.filePath("C/mods") } }, cancel);
        QCOMPARE(pv.toLink.size(), 2);  // A and B; the unique C is never touched
        QCOMPARE(pv.bytesSaved, qint64(5000));

        const auto method = SMS::probe(store, tmp.filePath("A/mods"));
        if (method == SMS::Method::Copy)
            QSKIP("no link support on this filesystem");
        for (const auto& cand : pv.toLink)
            QVERIFY(SMS::adopt(store, cand.path, method, cand.hash).status != SMS::AdoptResult::Failed);
        QCOMPARE(read(a), jar);
        QCOMPARE(read(b), jar);
        QCOMPARE(read(c), QByteArray(5000, 'K'));
        if (method == SMS::Method::Hardlink) {
            QVERIFY(std::filesystem::equivalent(a.toStdString(), b.toStdString()));
            QCOMPARE(SMS::stats(store).savedBytes, qint64(5000));
        }
        // second run finds nothing left to do
        QCOMPARE(SMS::scan(store, { { "A", tmp.filePath("A/mods") }, { "B", tmp.filePath("B/mods") } }, cancel).bytesSaved, qint64(0));

        // deleting from one instance leaves the other and the store entry intact; cleanup keeps used entries
        QVERIFY(QFile::remove(a));
        QCOMPARE(read(b), jar);
        qint64 n = 0;
        SMS::cleanup(store, &n);
        if (method == SMS::Method::Hardlink)
            QCOMPARE(n, qint64(0));
        QVERIFY(QFile::remove(b));
        SMS::cleanup(store, &n);
        QCOMPARE(SMS::stats(store).entries, qint64(0));
    }

    void replacingOneCopyLeavesOthers()
    {
        QTemporaryDir tmp;
        const QString store = tmp.filePath("store");
        const QByteArray jar(3000, 'Q');
        const auto a = write(tmp.filePath("A/mods/x.jar"), jar);
        const auto b = write(tmp.filePath("B/mods/x.jar"), jar);
        const auto m = SMS::probe(store, tmp.filePath("A/mods"));
        if (m == SMS::Method::Copy)
            QSKIP("no link support");
        SMS::adopt(store, a, m);
        SMS::adopt(store, b, m);
        // the supported way to change a file: replace it (remove + write), never write through
        QVERIFY(QFile::remove(a));
        write(a, QByteArray(3000, 'Z'));
        QCOMPARE(read(b), jar);
    }

    void prefillLearnAndVerify()
    {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const QString store = tmp.filePath("store");
        const QByteArray jar(5000, 'P');
        const auto sha1 = QString::fromLatin1(QCryptographicHash::hash(jar, QCryptographicHash::Sha1).toHex());
        const auto sha512 = QString::fromLatin1(QCryptographicHash::hash(jar, QCryptographicHash::Sha512).toHex());
        const auto src = write(tmp.filePath("A/mods/p.jar"), jar);
        if (SMS::probe(store, tmp.filePath("A/mods")) == SMS::Method::Copy)
            QSKIP("no link support");

        // learn from a "download": indexes sha1 (computed), plus id and sha512 because the file proves them
        SMS::learn(store, { { src, { "cf:1:2" }, sha1, sha512 } });
        QVERIFY(QFile::exists(QDir(store).filePath("index.json")));
        QVERIFY(!SMS::lookup(store, { "cf:1:2" }).isEmpty());
        QVERIFY(!SMS::lookup(store, { "sha512:" + sha512 }).isEmpty());

        // unproven claims are not indexed
        const auto other = write(tmp.filePath("A/mods/q.jar"), QByteArray(4000, 'Q'));
        SMS::learn(store, { { other, { "cf:9:9" }, QString(40, '0'), {} } });
        QVERIFY(SMS::lookup(store, { "cf:9:9" }).isEmpty());

        // prefill places a verified copy; unknown ids / existing destinations fall through to download
        const auto d1 = tmp.filePath("B/mods/p.jar"), d2 = tmp.filePath("B/mods/unknown.jar");
        auto res = SMS::prefill(store, { { d1, { "cf:1:2" }, sha1, {} }, { d2, { "cf:7:7" }, {}, {} }, { src, { "cf:1:2" }, {}, {} } });
        QCOMPARE(res, (QVector<bool>{ true, false, false }));
        QCOMPARE(read(d1), jar);
        QVERIFY(!QFile::exists(d2));
        QCOMPARE(SMS::savings(store).files, 1);
        QCOMPARE(SMS::savings(store).bytes, 5000);

        // wrong expected hash: placed file is removed again, nothing left behind
        const auto d3 = tmp.filePath("B/mods/wrong.jar");
        QCOMPARE(SMS::prefill(store, { { d3, { "cf:1:2" }, QString(40, 'a'), {} } }), QVector<bool>{ false });
        QVERIFY(!QFile::exists(d3));
        QCOMPARE(QDir(tmp.filePath("B/mods")).entryList(QDir::Files).size(), 1);

        // corrupted store entry (same size, different bytes): sha256 verification fails, fallback
        const auto entry = SMS::lookup(store, { "cf:1:2" });
        QVERIFY(QFile::remove(entry));
        write(entry, QByteArray(5000, 'X'));
        const auto d4 = tmp.filePath("B/mods/corrupt.jar");
        QCOMPARE(SMS::prefill(store, { { d4, { "cf:1:2" }, {}, {} } }), QVector<bool>{ false });
        QVERIFY(!QFile::exists(d4));

        // entry vanished: stale key is ignored
        QVERIFY(QFile::remove(entry));
        QVERIFY(SMS::lookup(store, { "cf:1:2" }).isEmpty());
    }
};

QTEST_GUILESS_MAIN(SharedModStoreTest)
#include "SharedModStore_test.moc"
