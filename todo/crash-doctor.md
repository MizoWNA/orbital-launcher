# Crash doctor

Replaces the classic game-log window. When the game stops with an error, the launcher opens the instance hub and shows a native crash screen on top of the Logs tab. (Currently it opens Logs and shows a toast.)

## Phase 1: screen
- [ ] Detect abnormal exit, exit code, last crash report file, latest.log tail
- [ ] Plain-language summary of the cause with the evidence lines highlighted
- [ ] Buttons: Open log, Copy log, Upload log, Open crash report, Open instance folder

## Phase 2: diagnosis rules
- [ ] Out of memory: suggest memory value based on mods count and system RAM
- [ ] Wrong Java version: pick the right runtime, or install it
- [ ] Mod X crashed / mixin failure: name the mod, offer disable or update
- [ ] Missing dependency: offer to install it
- [ ] Mod loader version mismatch and duplicate mods
- [ ] GPU/driver issues (OpenGL errors), with hints
- [ ] Corrupt or missing libraries/assets: offer re-download
- [ ] Known issues database (JSON, updatable) matched by regex on the log

## Phase 3: one-click fixes
- [ ] Apply fix, relaunch, and report whether the crash recurred
- [ ] Undo for every fix
- [ ] Bisect helper: disable half the mods automatically to find the culprit

## Related
- [ ] Hub Logs tab: show it earlier in the tab order or add a visible Console button
- [ ] Crash history per instance
