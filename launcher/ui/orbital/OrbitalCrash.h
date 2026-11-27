// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QHash>
#include <QObject>
#include <QVariantList>
#include <QVariantMap>
#include <functional>

class OrbitalBridge;
class MinecraftInstance;

/**
 * Crash doctor: when the game exits abnormally this reads the newest crash report and the end of
 * latest.log, matches them against the rules in :/orbital/crash-rules.json and produces a plain
 * language diagnosis with the evidence lines and safe one-click fixes. Every fix can be undone.
 */
class OrbitalCrash : public QObject {
    Q_OBJECT
   public:
    OrbitalCrash(OrbitalBridge* bridge, QObject* parent = nullptr);

    /** Latest diagnosis for the instance ({} when it hasn't crashed since the launcher started). */
    Q_INVOKABLE QVariantMap last(const QString& id) const;
    /** Re-read the crash report / log from disk (also what the "Check" button on a past crash does). */
    Q_INVOKABLE QVariantMap analyze(const QString& id, int exitCode = -1);
    Q_INVOKABLE void dismiss(const QString& id);
    Q_INVOKABLE QString fullText(const QString& id) const;  // diagnosis + report + log tail, for copy / upload

    Q_INVOKABLE void openReport(const QString& id);
    Q_INVOKABLE void openLog(const QString& id);
    Q_INVOKABLE void openInstanceFolder(const QString& id);

    /** {ok, message, token}. The token undoes it. */
    Q_INVOKABLE QVariantMap applyFix(const QString& id, const QString& fix, const QString& arg);
    Q_INVOKABLE QVariantMap undoFix(const QString& token);

   signals:
    void crashed(const QString& id);  // a new diagnosis is ready
    void changed(const QString& id);

   private:
    struct Undo {
        QString label;
        std::function<bool()> run;
    };
    struct Rule {
        QString id, title, summary;
        QStringList patterns, fixes;
    };
    void loadRules();
    MinecraftInstance* mcInst(const QString& id) const;
    QVariantMap diagnose(MinecraftInstance* mi, int exitCode) const;

    OrbitalBridge* m_bridge;
    QList<Rule> m_rules;
    QHash<QString, QVariantMap> m_last;
    QHash<QString, Undo> m_undo;
    QHash<QString, QString> m_reportPath, m_logPath;
    int m_nextToken = 1;
};
