// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalSettings.h"

#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileDialog>
#include <QFileInfo>
#include <QFontDatabase>
#include <QMessageBox>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>

#include "Application.h"
#include "BuildConfig.h"
#include "DesktopServices.h"
#include "FileSystem.h"
#include "Json.h"
#include "PineconeNetworkCheck.h"
#include "java/JavaInstallList.h"
#include "java/JavaPerformance.h"
#include "java/JavaUtils.h"
#include "minecraft/auth/AccountList.h"
#include "net/PasteUpload.h"
#include "net/flame/FetchFlameAPIKey.h"
#include "settings/Setting.h"
#include "settings/SettingsObject.h"
#include "tools/BaseProfiler.h"
#include "tools/MCEditTool.h"
#include "translations/TranslationsModel.h"
#include "ui/dialogs/ChooseOfflineNameDialog.h"
#include "ui/dialogs/ElyLoginDialog.h"
#include "ui/dialogs/MSALoginDialog.h"
#include "ui/dialogs/ProgressDialog.h"
#include "ui/orbital/OrbitalBridge.h"
#include "ui/dialogs/skins/SkinManageDialog.h"
#include "ui/java/InstallJavaDialog.h"
#include "ui/themes/CatPack.h"
#include "ui/themes/ITheme.h"
#include "ui/themes/ThemeManager.h"
#include "updater/ExternalUpdater.h"

OrbitalSettings::OrbitalSettings(QWidget* window, QObject* parent) : QObject(parent), m_window(window)
{
    auto list = APPLICATION->javalist();
    connect(list, &QAbstractItemModel::modelReset, this, &OrbitalSettings::javaChanged);
    if (BuildConfig.JAVA_DOWNLOADER_ENABLED) {
        m_managed = new JavaInstallList(this, true);
        connect(m_managed, &QAbstractItemModel::modelReset, this, &OrbitalSettings::javaChanged);
    }
}

void OrbitalSettings::touch()
{
    m_rev++;
    emit changed();
}

bool OrbitalSettings::updaterAvailable() const
{
    return APPLICATION->updater() != nullptr;
}

bool OrbitalSettings::javaDownloader() const
{
    return BuildConfig.JAVA_DOWNLOADER_ENABLED;
}

bool OrbitalSettings::msaAvailable() const
{
    return APPLICATION->capabilities() & Application::SupportsMSA;
}

bool OrbitalSettings::gameModeAvailable() const
{
    return APPLICATION->capabilities() & Application::SupportsGameMode;
}

bool OrbitalSettings::mangoHudAvailable() const
{
    return APPLICATION->capabilities() & Application::SupportsMangoHud;
}

bool OrbitalSettings::onLinux() const
{
#ifdef Q_OS_LINUX
    return true;
#else
    return false;
#endif
}

QString OrbitalSettings::detectedGlfw() const
{
    return APPLICATION->m_detectedGLFWPath;
}

QString OrbitalSettings::detectedOpenAl() const
{
    return APPLICATION->m_detectedOpenALPath;
}

// ---- generic settings

// INI-backed settings can come back as text ("false", "512"); hand QML the setting's real type,
// or a stored "false" reads as true there
static QVariant typedSetting(const std::shared_ptr<Setting>& setting, QVariant v)
{
    if (!setting)
        return v;
    const QVariant d = setting->defValue();
    if (d.isValid() && v.isValid() && v.metaType() != d.metaType() && v.canConvert(d.metaType()))
        v.convert(d.metaType());
    return v;
}

QVariant OrbitalSettings::get(const QString& key) const
{
    if (key == "updater.auto")
        return APPLICATION->updater() ? APPLICATION->updater()->getAutomaticallyChecksForUpdates() : false;
    if (key == "updater.hours")
        return APPLICATION->updater() ? int(APPLICATION->updater()->getUpdateCheckInterval() / 3600) : 0;
    auto s = APPLICATION->settings();
    return s->contains(key) ? typedSetting(s->getSetting(key), s->get(key)) : QVariant();
}

void OrbitalSettings::set(const QString& key, const QVariant& value)
{
    auto s = APPLICATION->settings();
    if (key == "updater.auto") {
        if (auto u = APPLICATION->updater())
            u->setAutomaticallyChecksForUpdates(value.toBool());
        touch();
        return;
    }
    if (key == "updater.hours") {
        if (auto u = APPLICATION->updater())
            u->setUpdateCheckInterval(value.toInt() * 3600);
        touch();
        return;
    }
    if (!s->contains(key))
        return;

    QVariant v = value;
    const auto cur = s->get(key);
    if (cur.isValid() && cur.typeId() != QMetaType::QVariantList && cur.typeId() != v.typeId())
        v.convert(cur.metaType());

    if (key == "Language") {
        auto tr = APPLICATION->translations();
        tr->selectLanguage(v.toString());
        tr->updateLanguage(v.toString());
        s->set(key, v);
    } else if (key == "UseSystemLocale") {
        APPLICATION->translations()->setUseSystemLocale(v.toBool());
    } else if (key == "IconTheme" || key == "ApplicationTheme") {
        if (cur != v) {
            s->set(key, v);
            APPLICATION->themeManager()->applyCurrentlySelectedTheme();
        }
    } else if (key == "BackgroundCat") {
        s->set(key, v);
        int idx = 0, n = 0;
        for (auto cat : APPLICATION->themeManager()->getValidCatPacks()) {
            if (cat->id() == v.toString())
                idx = n;
            n++;
        }
        APPLICATION->currentCatChanged(idx);
    } else if (key == "MetaURLOverride" || key == "ResourceURLOverride" || key == "LegacyFMLLibsURLOverride") {
        // Same clean-up the classic APIs page does: trailing slash, https unless it's localhost.
        QUrl url(v.toString().trimmed());
        if (!url.isEmpty() && !url.path().endsWith('/'))
            url.setPath(url.path() + '/');
        const bool local = url.host() == "localhost" || url.host() == "127.0.0.1" || url.host() == "::1";
        if (!url.isEmpty() && url.scheme() == "http" && !local)
            url.setScheme("https");
        s->set(key, url.toString());
    } else if (key == "JsonEditor") {
        QString editor = v.toString();
        if (!editor.isEmpty() && (!QFileInfo(editor).exists() || !QFileInfo(editor).isExecutable())) {
            const auto found = QStandardPaths::findExecutable(editor);
            if (!found.isEmpty())
                editor = found;
        }
        s->set(key, editor);
    } else {
        s->set(key, v);
    }

    if (key.startsWith("Proxy"))
        applyProxy();
    touch();
}

void OrbitalSettings::applyProxy()
{
    auto s = APPLICATION->settings();
    APPLICATION->updateProxySettings(s->get("ProxyType").toString(), s->get("ProxyAddr").toString(), s->get("ProxyPort").toInt(),
                                     s->get("ProxyUser").toString(), s->get("ProxyPass").toString());
}

// ---- pickers

QString OrbitalSettings::browseFolder(const QString& title, const QString& current) const
{
    const auto dir = QFileDialog::getExistingDirectory(m_window, title, current);
    return !dir.isEmpty() && QDir(dir).exists() ? FS::NormalizePath(dir) : QString();
}

QString OrbitalSettings::browseFile(const QString& title, const QString& current) const
{
    const auto file = QFileDialog::getOpenFileName(m_window, title, current);
    return file.isEmpty() ? QString() : FS::NormalizePath(file);
}

bool OrbitalSettings::pickFolder(const QString& key, const QString& title)
{
    auto s = APPLICATION->settings();
    const auto dir = browseFolder(title, s->get(key).toString());
    if (dir.isEmpty())
        return false;

    if (key == "InstanceDir") {
        if (auto* shell = APPLICATION->orbitalBridge()) {
            QString body;
            if (FS::checkProblemticPathJava(QDir(dir)))
                body = tr("This instance folder's path contains at least one '!'. Java is known to cause problems with that, so your instances (probably) won't start.");
            else if (DesktopServices::isFlatpak() && dir.startsWith("/run/user"))
                body = tr("This instance folder was only granted temporarily via Flatpak. After a restart the launcher might break because it will no longer have access to it.");
            if (!body.isEmpty() && !shell->askConfirm(tr("Use this folder?"), body, tr("Use anyway"), true))
                return false;
            set(key, dir);
            return true;
        }
        QMessageBox warning(m_window);
        warning.setStandardButtons(QMessageBox::Ok | QMessageBox::Cancel);
        if (FS::checkProblemticPathJava(QDir(dir))) {
            warning.setText(tr("You're trying to specify an instance folder whose path contains at least one '!'. "
                               "Java is known to cause problems if that is the case, your instances (probably) won't start!"));
            warning.setInformativeText(tr("Do you really want to use this path?"));
            if (warning.exec() != QMessageBox::Ok)
                return false;
        } else if (DesktopServices::isFlatpak() && dir.startsWith("/run/user")) {
            warning.setText(tr("You're trying to specify an instance folder which was granted temporarily via Flatpak. This is known to "
                               "cause problems. After a restart the launcher might break, because it will no longer have access to it."));
            warning.setInformativeText(tr("Do you want to proceed anyway?"));
            if (warning.exec() != QMessageBox::Ok)
                return false;
        }
    }
    set(key, dir);
    return true;
}

QString OrbitalSettings::pickJava(const QString& current)
{
    const auto path = browseFile(tr("Find Java executable"), current);
    if (path.isEmpty())
        return {};
    QFileInfo info(path);
    if (!info.exists() || !info.isExecutable()) {
        emit message(tr("That file isn't an executable"), true);
        return {};
    }
    return path;
}

QString OrbitalSettings::pickExecutable(const QString& current)
{
    const auto path = browseFile(tr("Text editor"), current.isEmpty() ? QStringLiteral("/usr/bin") : current);
    if (path.isEmpty())
        return {};
    if (!QFileInfo(path).exists() || !QFileInfo(path).isExecutable()) {
        emit message(tr("The file chosen does not seem to be an executable"), true);
        return {};
    }
    return path;
}

void OrbitalSettings::openFolder(const QString& path) const
{
    DesktopServices::openPath(path);
}

// ---- appearance / language

QVariantMap OrbitalSettings::themes()
{
    auto tm = APPLICATION->themeManager();
    QVariantList icons, apps, cats;
    for (auto t : tm->getValidIconThemes())
        icons << QVariantMap{ { "id", t->id() }, { "name", t->name() } };
    for (auto t : tm->getValidApplicationThemes())
        apps << QVariantMap{ { "id", t->id() }, { "name", t->name() }, { "tip", t->tooltip() } };
    for (auto c : tm->getValidCatPacks())
        cats << QVariantMap{ { "id", c->id() }, { "name", c->name() } };
    return { { "icons", icons }, { "apps", apps }, { "cats", cats } };
}

void OrbitalSettings::reloadThemes()
{
    APPLICATION->themeManager()->refresh();
    touch();
}

void OrbitalSettings::openThemeFolder(const QString& which) const
{
    auto tm = APPLICATION->themeManager();
    if (which == "icons")
        DesktopServices::openPath(tm->getIconThemesFolder().path());
    else if (which == "themes")
        DesktopServices::openPath(tm->getApplicationThemesFolder().path());
    else if (which == "catpacks")
        DesktopServices::openPath(tm->getCatPacksFolder().path());
}

QStringList OrbitalSettings::consoleFonts() const
{
    QStringList out;
    for (const auto& f : QFontDatabase::families())
        if (QFontDatabase::isFixedPitch(f))
            out << f;
    const auto cur = APPLICATION->settings()->get("ConsoleFont").toString();
    if (!cur.isEmpty() && !out.contains(cur))
        out.prepend(cur);
    return out;
}

QVariantList OrbitalSettings::logPreview() const
{
    const auto& colors = APPLICATION->themeManager()->getLogColors();
    auto line = [&](const QString& text, MessageLevel level) {
        const QColor fg = colors.foreground.value(level), bg = colors.background.value(level);
        return QVariantMap{ { "text", text }, { "fg", fg.isValid() ? fg.name() : QString() }, { "bg", bg.isValid() ? bg.name() : QString() } };
    };
    return { line(QString("%1 version: %2").arg(BuildConfig.LAUNCHER_DISPLAYNAME, BuildConfig.printableVersionString()), MessageLevel::Launcher),
             line(tr("[ERROR] A spooky error!"), MessageLevel::Error),
             line(tr("[INFO] A harmless message..."), MessageLevel::Info),
             line(tr("[WARN] A not so spooky warning."), MessageLevel::Warning),
             line(tr("[DEBUG] A secret debugging message..."), MessageLevel::Debug),
             line(tr("[FATAL] A terrifying fatal error!"), MessageLevel::Fatal) };
}

QString OrbitalSettings::catPackPath() const
{
    return APPLICATION->themeManager()->getCatPack();
}

QVariantList OrbitalSettings::languages() const
{
    QVariantList out;
    auto tr = APPLICATION->translations();
    for (int i = 0; i < tr->rowCount(); i++) {
        const auto name = tr->index(i, 0);
        out << QVariantMap{ { "key", tr->data(name, Qt::UserRole) },
                            { "name", tr->data(name, Qt::DisplayRole) },
                            { "done", tr->data(tr->index(i, 1), Qt::DisplayRole) } };
    }
    return out;
}

// ---- java

QVariantList OrbitalSettings::javaRows(JavaInstallList* list)
{
    QVariantList out;
    for (int i = 0; i < list->count(); i++) {
        if (auto j = std::dynamic_pointer_cast<JavaInstall>(list->at(i)))
            out << QVariantMap{ { "name", j->id.toString() }, { "arch", j->arch }, { "path", j->path }, { "is64", j->is_64bit } };
    }
    return out;
}

QVariantList OrbitalSettings::javaInstalls() const
{
    return javaRows(APPLICATION->javalist());
}

QVariantList OrbitalSettings::managedJava() const
{
    return m_managed ? javaRows(m_managed) : QVariantList();
}

bool OrbitalSettings::javaLoading() const
{
    return !APPLICATION->javalist()->isLoaded();
}

void OrbitalSettings::loadJava(JavaInstallList* list)
{
    list->getLoadTask(true);
    emit javaChanged();
}

void OrbitalSettings::reloadJava()
{
    if (JavaUtils::getJavaCheckPath().isEmpty()) {
        emit message(tr("Java checker library could not be found. Please check your installation."), true);
        return;
    }
    loadJava(APPLICATION->javalist());
    if (m_managed)
        loadJava(m_managed);
}

QString OrbitalSettings::jvmArgsProblem(const QString& args) const
{
    static const QRegularExpression s_mem("-Xm[sx]");
    static const QRegularExpression s_version("-version:.*");
    if (args.contains("-XX:PermSize=") || args.contains(s_mem) || args.contains("-XX-MaxHeapSize") || args.contains("-XX:InitialHeapSize"))
        return tr("Memory options like -Xmx belong in the Memory settings above, not in the JVM arguments.");
    if (args.contains(s_version))
        return tr("Passing -version to the JVM isn't allowed.");
    return {};
}

void OrbitalSettings::testJava(const QString& path, const QString& args, int minMem, int maxMem, int permGen)
{
    if (m_checker)
        return;
    if (const auto problem = jvmArgsProblem(args); !problem.isEmpty()) {
        emit javaTested(false, problem);
        return;
    }
    if (JavaUtils::getJavaCheckPath().isEmpty()) {
        emit javaTested(false, tr("Java checker library could not be found. Please check your installation."));
        return;
    }
    m_checker.reset(new JavaChecker(path, "", 0, 0, 0, 0));
    connect(m_checker.get(), &JavaChecker::checkFinished, this, [this, path, args, maxMem, permGen](const JavaChecker::Result& first) {
        if (first.validity != JavaChecker::Result::Validity::Valid) {
            emit javaTested(false, tr("That doesn't look like a working Java."));
            m_checker.reset();
            return;
        }
        const auto version = first.javaVersion.toString(), vendor = first.javaVendor, platform = first.realPlatform;
        m_checker.reset(new JavaChecker(path, args, maxMem, maxMem, first.javaVersion.requiresPermGen() ? permGen : 0, 0));
        connect(m_checker.get(), &JavaChecker::checkFinished, this, [this, version, vendor, platform](const JavaChecker::Result& r) {
            if (r.validity == JavaChecker::Result::Validity::Valid)
                emit javaTested(true, tr("Java %1 · %2 · %3").arg(version, vendor, platform));
            else
                emit javaTested(false, tr("Java runs, but not with these memory and argument settings.") +
                                           (r.errorLog.isEmpty() ? QString() : "\n" + r.errorLog.trimmed().left(240)));
            m_checker.reset();
        });
        m_checker->start();
    });
    m_checker->start();
    Q_UNUSED(minMem)
}

void OrbitalSettings::resolveJavaArgs(const QString& path, bool optimized, const QString& preset)
{
    auto checker = makeShared<JavaChecker>(path, QString(), 0, 0, 0, 0);
    connect(checker.get(), &JavaChecker::checkFinished, this, [this, checker, optimized, preset](const JavaChecker::Result& r) {
        if (r.validity != JavaChecker::Result::Validity::Valid) {
            emit javaArgsResolved(tr("Cannot determine"), tr("Set a valid Java path or launch the game first"));
            return;
        }
        QString warning;
        const auto args = JavaPerformance::getCompletePerformanceArgs(r.javaVersion, optimized, JavaPerformance::presetFromString(preset), &warning);
        emit javaArgsResolved(args.join(" "), warning);
    });
    checker->start();
}

void OrbitalSettings::openJavaDownloader()
{
    Java::InstallDialog dialog({}, nullptr, m_window);
    dialog.exec();
    if (m_managed)
        loadJava(m_managed);
}

bool OrbitalSettings::removeManagedJava(const QString& path)
{
    QDir dir(APPLICATION->javaPath());
    for (const auto& entry : dir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        if (path.startsWith(entry.canonicalFilePath())) {
            FS::deletePath(entry.canonicalFilePath());
            if (m_managed)
                loadJava(m_managed);
            return true;
        }
    }
    return false;
}

// Runtimes in the shared Java library (one folder per Mojang runtime). Sizes are computed on demand.
QVariantList OrbitalSettings::javaLibrary() const
{
    QVariantList out;
    const QDir root(APPLICATION->javaPath());
    for (const auto& entry : root.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
        qint64 size = 0;
        QDirIterator it(entry.absoluteFilePath(), QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            it.next();
            size += it.fileInfo().size();
        }
        QString version;
        QFile rel(entry.absoluteFilePath() + "/release");
        if (rel.open(QIODevice::ReadOnly)) {
            for (const auto& line : QString::fromUtf8(rel.readAll()).split('\n'))
                if (line.startsWith("JAVA_VERSION="))
                    version = line.mid(13).trimmed().remove('"');
        }
        out << QVariantMap{ { "name", entry.fileName() }, { "version", version }, { "size", size }, { "path", entry.absoluteFilePath() } };
    }
    return out;
}

bool OrbitalSettings::removeJavaRuntime(const QString& name)
{
    if (name.isEmpty() || name.contains('/') || name.startsWith('.'))
        return false;
    const QDir root(APPLICATION->javaPath());
    if (!root.exists(name))
        return false;
    const bool ok = FS::deletePath(root.absoluteFilePath(name));
    emit javaChanged();
    touch();
    return ok;
}

// ---- accounts

QVariantList OrbitalSettings::accountList() const
{
    QVariantList out;
    auto list = APPLICATION->accounts();
    auto def = list->defaultAccount();
    for (int n = 0; n < list->count(); n++) {
        auto a = list->at(n);
        QString kind = tr("Microsoft"), state;
        if (a->accountType() == AccountType::Offline)
            kind = tr("Offline");
        else if (a->accountType() == AccountType::Ely)
            kind = tr("Ely.by");
        switch (a->accountState()) {
            case AccountState::Online:
                state = tr("Ready");
                break;
            case AccountState::Offline:
                state = tr("Offline");
                break;
            case AccountState::Working:
                state = tr("Working");
                break;
            case AccountState::Errored:
                state = tr("Error");
                break;
            case AccountState::Expired:
                state = tr("Expired, sign in again");
                break;
            case AccountState::Disabled:
                state = tr("Disabled");
                break;
            case AccountState::Gone:
                state = tr("Gone");
                break;
            default:
                state = tr("Unchecked");
        }
        const bool bad = a->accountState() == AccountState::Expired || a->accountState() == AccountState::Errored ||
                         a->accountState() == AccountState::Gone || a->accountState() == AccountState::Disabled;
        out << QVariantMap{ { "index", n },
                            { "name", a->profileName().isEmpty() ? a->displayName() : a->profileName() },
                            { "kind", kind },
                            { "online", a->accountType() != AccountType::Offline },
                            { "state", state },
                            { "bad", bad },
                            { "busy", a->isActive() },
                            { "isDefault", def && def == a },
                            { "faceUrl", a->profileId().isEmpty() ? QString() : QString("image://orbital/face/%1").arg(a->profileId()) } };
    }
    return out;
}

static void adopt(MinecraftAccountPtr account)
{
    if (!account)
        return;
    auto list = APPLICATION->accounts();
    list->addAccount(account);
    if (list->count() == 1)
        list->setDefaultAccount(account);
}

void OrbitalSettings::addMicrosoft()
{
    adopt(MSALoginDialog::newAccount(m_window));
}

void OrbitalSettings::addEly()
{
    adopt(ElyLoginDialog::newAccount(m_window));
}

void OrbitalSettings::addOffline()
{
    if (!APPLICATION->accounts()->anyAccountIsValid()) {
        emit message(tr("Add a Microsoft account that owns Minecraft before adding an offline account."), true);
        return;
    }
    QString username;
    if (auto* shell = APPLICATION->orbitalBridge()) {
        static const QRegularExpression valid("^[A-Za-z0-9_]{3,16}$");
        QString label = tr("Choose your offline player name (3-16 letters, numbers or underscores).");
        for (;;) {
            bool ok = false;
            username = shell->askPrompt(tr("Add offline account"), label, username, tr("Add"), &ok);
            if (!ok)
                return;
            if (valid.match(username).hasMatch())
                break;
            label = tr("That name isn't valid. Use 3-16 letters, numbers or underscores.");
        }
    } else {
        ChooseOfflineNameDialog dialog(tr("Please enter your desired username to add your offline account."), m_window);
        if (dialog.exec() != QDialog::Accepted)
            return;
        username = dialog.getUsername();
    }
    if (auto account = MinecraftAccount::createOffline(username)) {
        account->login()->start();
        adopt(account);
    }
}

void OrbitalSettings::removeAccount(int index)
{
    auto list = APPLICATION->accounts();
    if (index >= 0 && index < list->count() && !list->at(index)->isActive())
        list->removeAccount(list->index(index));
}

void OrbitalSettings::refreshAccount(int index)
{
    auto list = APPLICATION->accounts();
    if (index >= 0 && index < list->count())
        list->requestRefresh(list->at(index)->internalId());
}

void OrbitalSettings::setDefaultAccount(int index)
{
    auto list = APPLICATION->accounts();
    list->setDefaultAccount(index >= 0 && index < list->count() ? list->at(index) : nullptr);
}

void OrbitalSettings::moveAccount(int index, int delta)
{
    auto list = APPLICATION->accounts();
    if (index >= 0 && index < list->count() && index + delta >= 0 && index + delta < list->count())
        list->moveAccount(list->index(index), delta);
}

void OrbitalSettings::manageSkins(int index)
{
    auto list = APPLICATION->accounts();
    if (index < 0 || index >= list->count())
        return;
    auto account = list->at(index);
    if (auto* shell = APPLICATION->orbitalBridge()) {
        emit shell->sheetRequested("skins", QString(), QString::number(index));
        return;
    }
    if (account->accountType() == AccountType::MSA) {
        SkinManageDialog dialog(m_window, account);
        dialog.exec();
    } else if (account->accountType() == AccountType::Ely) {
        DesktopServices::openUrl(QUrl("https://ely.by/skins"));
    }
}

// ---- minecraft / APIs / tools

QString OrbitalSettings::translationsUrl() const
{
    return BuildConfig.TRANSLATIONS_URL;
}

QVariantList OrbitalSettings::envVars() const
{
    QVariantList out;
    const auto map = Json::toMap(APPLICATION->settings()->get("Env").toString());
    for (auto it = map.begin(); it != map.end(); ++it)
        out << QVariantMap{ { "key", it.key() }, { "value", it.value().toString() } };
    return out;
}

void OrbitalSettings::setEnvVars(const QVariantList& vars)
{
    QVariantMap map;
    for (const auto& v : vars) {
        const auto m = v.toMap();
        if (!m["key"].toString().isEmpty())
            map[m["key"].toString()] = m["value"].toString();
    }
    APPLICATION->settings()->set("Env", Json::fromMap(map));
    touch();
}

QVariantList OrbitalSettings::pasteTypes() const
{
    QVariantList out;
    for (auto t : { PasteUpload::Mclogs, PasteUpload::NullPointer, PasteUpload::PasteGG, PasteUpload::Hastebin })
        out << QVariantMap{ { "value", int(t) }, { "name", PasteUpload::PasteTypes.at(t).name }, { "base", PasteUpload::PasteTypes.at(t).defaultBase } };
    return out;
}

void OrbitalSettings::applyServerPreset(const QString& which)
{
    using R = PineconeNetworkCheck::Result;
    const R key = which == "hosted" ? R::UsePrimary : which == "github" ? R::UseNewFallback : R::UseOldFallback;
    set("MetaURLOverride", PineconeNetworkCheck::metaUrls().value(key));
    set("LegacyFMLLibsURLOverride", PineconeNetworkCheck::fmlLibsUrls().value(key));
}

void OrbitalSettings::fetchFlameKey()
{
    FetchFlameAPIKey task{};
    connect(&task, &Task::succeeded, this, [this, &task] { set("FlameKeyOverride", task.result()); });
    if (auto* shell = APPLICATION->orbitalBridge()) {
        shell->waitForTask(&task, tr("Fetching CurseForge key"));   // pill + failure toast
        return;
    }
    connect(&task, &Task::failed, this, [this](const QString& reason) { emit message(tr("Could not fetch the CurseForge key: %1").arg(reason), true); });
    ProgressDialog dialog{ m_window };
    dialog.setSkipButton(true, tr("Abort"));
    dialog.execWithTask(&task);
}

QString OrbitalSettings::checkTool(const QString& which, const QString& path)
{
    QString error;
    bool ok = false;
    if (which == "mcedit")
        ok = APPLICATION->mcedit()->check(path, error);
    else if (auto p = APPLICATION->profilers().value(which))
        ok = p->check(path, &error);
    else
        return tr("Unknown tool");
    return ok ? QString() : (error.isEmpty() ? tr("That doesn't look right") : error);
}

QString OrbitalSettings::browseTool(const QString& which, const QString& current)
{
    QString path;
    if (which == "jvisualvm")
        path = browseFile(tr("VisualVM executable"), current);
    else
        path = browseFolder(which == "mcedit" ? tr("MCEdit folder") : tr("JProfiler folder"), current);
    if (path.isEmpty())
        return {};
    if (const auto err = checkTool(which, path); !err.isEmpty()) {
        emit message(err, true);
        return {};
    }
    return path;
}

QString OrbitalSettings::metaDefault() const
{
    return BuildConfig.META_URL;
}

QString OrbitalSettings::resourceDefault() const
{
    return BuildConfig.DEFAULT_RESOURCE_BASE;
}

QString OrbitalSettings::fmlDefault() const
{
    return BuildConfig.LEGACY_FMLLIBS_BASE_URL;
}

QString OrbitalSettings::userAgentDefault() const
{
    return BuildConfig.USER_AGENT;
}
