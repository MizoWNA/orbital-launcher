// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QObject>
#include <QVariant>

#include "QObjectPtr.h"
#include "java/JavaChecker.h"

class QWidget;
class JavaInstallList;
class JavaChecker;

/**
 * Everything the native Settings tab needs from the launcher's global settings: typed get/set
 * with the same side effects the classic pages apply (themes, language, proxy, updater),
 * the theme/language/Java/account lists, and the file pickers and checks behind them.
 */
class OrbitalSettings : public QObject {
    Q_OBJECT
    Q_PROPERTY(int rev READ rev NOTIFY changed)
    Q_PROPERTY(bool updaterAvailable READ updaterAvailable CONSTANT)
    Q_PROPERTY(bool javaDownloader READ javaDownloader CONSTANT)
    Q_PROPERTY(bool msaAvailable READ msaAvailable CONSTANT)
    Q_PROPERTY(bool gameModeAvailable READ gameModeAvailable CONSTANT)
    Q_PROPERTY(bool mangoHudAvailable READ mangoHudAvailable CONSTANT)
    Q_PROPERTY(bool onLinux READ onLinux CONSTANT)
    Q_PROPERTY(QString detectedGlfw READ detectedGlfw CONSTANT)
    Q_PROPERTY(QString detectedOpenAl READ detectedOpenAl CONSTANT)
    Q_PROPERTY(QVariantList javaInstalls READ javaInstalls NOTIFY javaChanged)
    Q_PROPERTY(QVariantList managedJava READ managedJava NOTIFY javaChanged)
    Q_PROPERTY(bool javaLoading READ javaLoading NOTIFY javaChanged)

   public:
    explicit OrbitalSettings(QWidget* window, QObject* parent = nullptr);

    int rev() const { return m_rev; }
    bool updaterAvailable() const;
    bool javaDownloader() const;
    bool msaAvailable() const;
    bool gameModeAvailable() const;
    bool mangoHudAvailable() const;
    bool onLinux() const;
    QString detectedGlfw() const;
    QString detectedOpenAl() const;
    QVariantList javaInstalls() const;
    QVariantList managedJava() const;
    bool javaLoading() const;

    // ---- generic settings (same keys as the classic pages)
    Q_INVOKABLE QVariant get(const QString& key) const;
    Q_INVOKABLE void set(const QString& key, const QVariant& value);

    // ---- pickers
    Q_INVOKABLE QString browseFolder(const QString& title, const QString& current) const;
    Q_INVOKABLE QString browseFile(const QString& title, const QString& current) const;
    Q_INVOKABLE bool pickFolder(const QString& key, const QString& title);
    Q_INVOKABLE QString pickJava(const QString& current);
    Q_INVOKABLE QString pickExecutable(const QString& current);
    Q_INVOKABLE void openFolder(const QString& path) const;

    // ---- appearance / language
    Q_INVOKABLE QVariantMap themes();
    Q_INVOKABLE void reloadThemes();
    Q_INVOKABLE void openThemeFolder(const QString& which) const;
    Q_INVOKABLE QStringList consoleFonts() const;
    Q_INVOKABLE QVariantList logPreview() const;
    Q_INVOKABLE QString catPackPath() const;
    Q_INVOKABLE QVariantList languages() const;

    // ---- java
    Q_INVOKABLE void reloadJava();
    Q_INVOKABLE void testJava(const QString& path, const QString& args, int minMem, int maxMem, int permGen);
    Q_INVOKABLE void resolveJavaArgs(const QString& path, bool optimized, const QString& preset);
    Q_INVOKABLE QString jvmArgsProblem(const QString& args) const;
    Q_INVOKABLE QVariantList javaLibrary() const;
    Q_INVOKABLE bool removeJavaRuntime(const QString& name);
    Q_INVOKABLE void openJavaDownloader();
    Q_INVOKABLE bool removeManagedJava(const QString& path);

    // ---- accounts
    Q_INVOKABLE QVariantList accountList() const;
    Q_INVOKABLE void addMicrosoft();
    Q_INVOKABLE void addEly();
    Q_INVOKABLE void addOffline();
    Q_INVOKABLE void removeAccount(int index);
    Q_INVOKABLE void refreshAccount(int index);
    Q_INVOKABLE void setDefaultAccount(int index);
    Q_INVOKABLE void moveAccount(int index, int delta);
    Q_INVOKABLE void manageSkins(int index);

    // ---- minecraft / APIs / tools
    Q_INVOKABLE QVariantList envVars() const;
    Q_INVOKABLE void setEnvVars(const QVariantList& vars);
    Q_INVOKABLE QVariantList pasteTypes() const;
    Q_INVOKABLE void applyServerPreset(const QString& which);
    Q_INVOKABLE void fetchFlameKey();
    Q_INVOKABLE QString browseTool(const QString& which, const QString& current);
    Q_INVOKABLE QString checkTool(const QString& which, const QString& path);
    Q_INVOKABLE QString translationsUrl() const;
    Q_INVOKABLE QString metaDefault() const;
    Q_INVOKABLE QString resourceDefault() const;
    Q_INVOKABLE QString fmlDefault() const;
    Q_INVOKABLE QString userAgentDefault() const;

   signals:
    void changed();
    void javaChanged();
    void message(const QString& text, bool error);
    void javaTested(bool ok, const QString& text);
    void javaArgsResolved(const QString& args, const QString& warning);

   private:
    void touch();
    void applyProxy();
    void loadJava(JavaInstallList* list);
    static QVariantList javaRows(JavaInstallList* list);

    QWidget* m_window;
    JavaInstallList* m_managed = nullptr;
    int m_rev = 0;
    shared_qobject_ptr<JavaChecker> m_checker;
};
