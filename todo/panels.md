# Panels: replace classic popups with in-window Orbital UI

Goal: nothing opens as a separate window except OS file pickers and browser sign-in.

## In progress
- [~] New instance form gaps (import_ftb and other pages that still fall back to the classic dialog)
- [~] Icon picker
- [~] Export dialogs (zip, Modrinth mrpack, CurseForge)
- [~] Create shortcut
- [~] Java installer ("Download Java" in Settings > Java)
- [~] About and News
- [~] Optional-mods and blocked-mods dialogs in the modpack install flow

## Todo
- [ ] Skin manager (pairs with 3D skin preview, see features.md)
- [ ] Profile setup (first Microsoft sign-in)
- [ ] Updater and migration boxes in Application.cpp
- [ ] "No index file" confirmations in pack creation tasks
- [ ] Shortcut creation error boxes (ShortcutUtils)
- [ ] Classic-only instance pages that still open a Widgets window: edit component JSON (opens external editor), legacy FTB
- [ ] Copy instance: full options form (currently default options only)
- [ ] Remember-my-choice checkbox for the rename-folder question (dropped in Orbital)
- [ ] "View log" button on the crash toast
- [ ] Mod conflicts / dependency prompts shown as an inline panel rather than a choose dialog
- [ ] Controller-friendly text entry (on-screen keyboard for names, search, paths)

## Stays native (by design)
- OS file and folder pickers
- Microsoft / Ely.by browser sign-in
- The Crash Assistant window shown by some modpacks (their own Java window, can't be restyled)

## Done
- [x] Kill Minecraft confirmation
- [x] Delete, rename, copy instance prompts
- [x] Launch prompts (no account, account picker, offline name, demo, re-authenticate, memory warnings)
- [x] Mod toggle / dependency choices, similar-modpack choice
- [x] Instance pages and console open inside the hub; accounts open Orbital Settings
- [x] Classic dialogs that remain are restyled with an Orbital stylesheet

## Migrated in this pass (B)
- [x] Profile setup (player name) is an in-shell prompt loop with availability check (OrbitalPrompts::profileSetup); untested against Mojang
- [x] "No index file" confirmations (Flame, Modrinth) use askConfirm
- [x] Rename-folder question has remember-my-choice options (askChoice: yes / no / always / never)
- [x] Copy instance: full options sheet (CopySheet.qml: name, group, icon, what to bring, copy / reflink / hard / symbolic links)
- [x] Optional-mods lists (Flame, Modrinth) use ChecklistSheet; blocked-mods (Flame, FTB, ATL) use BlockedModsSheet with file watching and hash matching (untested end to end)
- [x] "View log" button on the crash toast
- [x] Mod conflict / dependency choices keep using askChoice (in-window dialog); judged sufficient, no separate inline panel

## Still classic / left on purpose (D audit)
- [ ] Edit component JSON (opens the external editor) and the legacy FTB import page: not done
- [ ] Application.cpp updater and migration boxes: run before any shell exists, so they stay QMessageBox
- [ ] Shortcut-creation error boxes in ShortcutUtils (the sheet reports failure via toast, library-level boxes remain)
- [ ] MainWindow group rename/delete, add-to-PATH, import-URL error boxes and OrbitalSettings 238-250 / 732: remaining QMessageBox/QInputDialog sites, not converted
- [ ] On-screen keyboard for controller text entry: not done
- [ ] Empty states for every panel: not audited

## Reduced motion
- [x] Audited: ungated animations (Btn, CoverArt, ToolTipLite, TaskDock spinners, ServerList pulse, Library nav slide) now follow theme.motion

## D audit result (this pass)
- Reachable from Orbital and converted: import-link errors and the Install modpack question (MainWindow), rename-folder, profile setup, blocked/optional mods, No-index-file, copy instance.
- OrbitalSettings (~238-250, ~732) and ShortcutUtils already route through askConfirm / notify / waitForTask in Orbital mode; the QMessageBox/ProgressDialog code there is the classic fallback only.
- Still classic: component JSON editor, legacy FTB import, Application.cpp updater/migration boxes.
