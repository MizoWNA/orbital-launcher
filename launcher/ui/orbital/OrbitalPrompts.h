// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QList>
#include <memory>
#include <QString>
#include <QStringList>
#include "minecraft/auth/MinecraftAccount.h"

class QWidget;
class MinecraftAccount;
struct BlockedMod;

/**
 * Modpack install questions. In Orbital they appear as in-window sheets (blocking the caller with a
 * nested event loop, like the other ask* helpers); in the classic UI they fall back to the widget dialogs.
 */
namespace OrbitalPrompts {
/** Which optional files to include. Returns false when the user cancelled. */
bool optionalMods(QWidget* parent, const QStringList& mods, QStringList* selected);
/** Files that can't be downloaded automatically. Returns false when the user cancelled. */
bool blockedMods(QWidget* parent, const QString& title, const QString& text, QList<BlockedMod>& mods, const QString& hashType = "sha1");
/** First sign-in with a Microsoft account that has no Minecraft profile yet: pick and reserve a name in the shell.
 *  Returns false when the user cancelled. Only call when an Orbital shell exists. */
bool profileSetup(const MinecraftAccountPtr& account);
}  // namespace OrbitalPrompts
