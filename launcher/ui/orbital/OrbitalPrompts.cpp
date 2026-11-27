// SPDX-License-Identifier: GPL-3.0-only
#include "OrbitalPrompts.h"

#include <QFileInfo>
#include <QVariantMap>

#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>

#include "Application.h"
#include "minecraft/auth/MinecraftAccount.h"
#include "net/Download.h"
#include "net/RawHeaderProxy.h"
#include "net/Upload.h"
#include "OrbitalBridge.h"
#include "ui/dialogs/BlockedModsDialog.h"
#include "ui/pages/modplatform/OptionalModDialog.h"

bool OrbitalPrompts::optionalMods(QWidget* parent, const QStringList& mods, QStringList* selected)
{
    if (auto* shell = APPLICATION->orbitalBridge()) {
        QVariantList items;
        for (const auto& m : mods)
            items << QVariantMap{ { "key", m }, { "label", QFileInfo(m).fileName() }, { "note", QFileInfo(m).path() == "." ? QString() : QFileInfo(m).path() }, { "on", false } };
        return shell->askChecklist(QObject::tr("Optional files"), QObject::tr("This pack has optional files. Pick the ones you want; the rest are installed disabled."), items,
                                   QObject::tr("Continue"), selected);
    }
    OptionalModDialog dialog(parent, mods);
    if (dialog.exec() == QDialog::Rejected)
        return false;
    *selected = dialog.getResult();
    return true;
}

bool OrbitalPrompts::blockedMods(QWidget* parent, const QString& title, const QString& text, QList<BlockedMod>& mods, const QString& hashType)
{
    if (auto* shell = APPLICATION->orbitalBridge())
        return shell->askBlockedMods(title, text, mods, hashType);
    BlockedModsDialog dialog(parent, title, text, mods, hashType);
    dialog.setModal(true);
    return dialog.exec() != 0;
}

bool OrbitalPrompts::profileSetup(const MinecraftAccountPtr& account)
{
    auto* shell = APPLICATION->orbitalBridge();
    if (!shell)
        return false;
    static const QRegularExpression valid("^[A-Za-z0-9_]{3,16}$");
    auto headers = [&] {
        return QList<Net::HeaderPair>{ { "Content-Type", "application/json" },
                                       { "Accept", "application/json" },
                                       { "Authorization", QString("Bearer %1").arg(account->accessToken()).toUtf8() } };
    };
    QString label = QObject::tr("Your Microsoft account has no Minecraft profile yet. Pick the player name you want (3-16 letters, numbers or underscores).");
    QString name;
    for (;;) {
        bool accepted = false;
        name = shell->askPrompt(QObject::tr("Choose your player name"), label, name, QObject::tr("Check name"), &accepted).trimmed();
        if (!accepted)
            return false;
        if (!valid.match(name).hasMatch()) {
            label = QObject::tr("That name isn't valid. Use 3-16 letters, numbers or underscores.");
            continue;
        }
        // is it free?
        {
            auto [task, response] = Net::Download::makeByteArray(QUrl(QString("https://api.minecraftservices.com/minecraft/profile/name/%1/available").arg(name)));
            task->addHeaderProxy(std::make_unique<Net::RawHeaderProxy>(headers()));
            task->setNetwork(APPLICATION->network());
            task->start();
            shell->waitForTask(task.get(), QObject::tr("Checking the name"));
            if (task->error() != QNetworkReply::NoError) {
                label = QObject::tr("Couldn't check whether the name is free. Check your connection and try again.");
                continue;
            }
            const auto status = QJsonDocument::fromJson(*response).object().value("status").toString("INVALID");
            if (status == "DUPLICATE") {
                label = QObject::tr("%1 is already taken. Try another name.").arg(name);
                continue;
            }
            if (status == "NOT_ALLOWED") {
                label = QObject::tr("%1 is not allowed. Try another name.").arg(name);
                continue;
            }
            if (status != "AVAILABLE") {
                label = QObject::tr("Unexpected answer from Minecraft services: %1").arg(status);
                continue;
            }
        }
        if (!shell->askConfirm(QObject::tr("Use %1?").arg(name), QObject::tr("%1 is free. Your player name can't be changed again for 30 days.").arg(name), QObject::tr("Use this name")))
            continue;
        // reserve it
        {
            auto [task, response] = Net::Upload::makeByteArray(QUrl("https://api.minecraftservices.com/minecraft/profile"), QString("{\"profileName\":\"%1\"}").arg(name).toUtf8());
            task->addHeaderProxy(std::make_unique<Net::RawHeaderProxy>(headers()));
            task->setNetwork(APPLICATION->network());
            task->start();
            shell->waitForTask(task.get(), QObject::tr("Creating your profile"));
            if (task->error() == QNetworkReply::NoError)
                return true;
            const auto msg = QJsonDocument::fromJson(*response).object().value("errorMessage").toString();
            label = QObject::tr("Minecraft services refused the name (HTTP %1)%2").arg(task->replyStatusCode()).arg(msg.isEmpty() ? QString() : ": " + msg);
        }
    }
}
