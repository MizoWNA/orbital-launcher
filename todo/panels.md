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

## Not yet migrated (audit D not completed)
- Items B (profile setup, updater/migration boxes, 'No index file' confirmations, shortcut errors, copy-instance options, rename-folder remember choice, component JSON editor, legacy FTB import, mod conflict prompts) were not started; the QMessageBox/QInputDialog/ProgressDialog audit and the on-screen keyboard were not done.
- Empty states and a reduced-motion audit (E) were not done beyond the focus restore.
