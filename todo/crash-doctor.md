# Crash doctor

Replaces the classic game-log window. When the game stops with an error, the launcher opens the instance hub and shows a native crash screen on top of the Logs tab. (Currently it opens Logs and shows a toast.)

## Phase 1: screen
- [x] Detect abnormal exit, exit code, last crash report file, latest.log tail
- [x] Plain-language summary of the cause with the evidence lines highlighted
- [x] Buttons: Open log, Copy log, Upload log, Open crash report, Open instance folder

## Phase 2: diagnosis rules
- [x] Out of memory: suggest memory value based on mods count and system RAM
- [x] Wrong Java version: pick the right runtime, or install it
- [x] Mod X crashed / mixin failure: name the mod, offer disable or update
- [x] Missing dependency: offer to install it
- [x] Mod loader version mismatch and duplicate mods
- [x] GPU/driver issues (OpenGL errors), with hints
- [x] Corrupt or missing libraries/assets: offer re-download
- [x] Known issues database (JSON, updatable) matched by regex on the log

## Phase 3: one-click fixes
- [ ] Apply fix, relaunch, and report whether the crash recurred
- [x] Undo for every fix
- [ ] Bisect helper: disable half the mods automatically to find the culprit

## Related
- [ ] Hub Logs tab: show it earlier in the tab order or add a visible Console button
- [ ] Crash history per instance

## Status (v1 shipped)
- Code: launcher/ui/orbital/OrbitalCrash.{h,cpp} (context property `crashApi`), rules in qml/crash-rules.json (a copy named orbital-crash-rules.json in the data dir overrides it), UI in qml/CrashDoctor.qml shown on top of the hub Logs tab, "View log" button on the crash toast (Toasts.qml actions).
- Exit code is passed from LauncherPartLaunch via a dynamic property on the LaunchTask, then LaunchController::onFailed emits OrbitalBridge::crashed.
- Missing-dependency and loader-mismatch only point at the Mods/Version tabs (no auto-install yet); memory fix is capped at 70% of RAM; "re-download" only renames damaged files named in the log (undoable).
- Not done: relaunch-and-report, bisect helper, crash history, dependency auto-install. Fixes were not exercised against real crashes (only the diagnosis screen was verified visually with a fake report). The toast button is mouse/touch only; the same screen opens automatically when "Show the console if the game crashes" is on.

## Status note
- Fixes and Undo have only been verified on the diagnosis screen with a fake crash report; they have not run against a real crash.
