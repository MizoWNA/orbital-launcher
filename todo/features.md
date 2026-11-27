# Features

## Shared mod storage (stops duplicate mod jars across instances)
- [x] Content-addressed store (SHA-256), hardlink > reflink > copy fallback, probed per volume pair (symlinks deliberately not used)
- [x] Opt-in setting, off by default
- [x] "Preview savings", "Deduplicate now", "Clean up unused" in Settings > Storage, run as cancellable background tasks
- [x] Overwrite-safe file copy (never writes through a shared hardlink)
- [ ] Run a full dedupe through the UI on a same-volume throwaway instance set, incl. cancel
- [x] Modpack installs adopt every mod into the store after they finish (new -> store entry, known -> link); setting is now ON by default
- [x] Pre-seed from the store: use the pack's exact file list (Modrinth hashes, CurseForge project/file ids) to link known mods instead of downloading, then verify the hash
- [x] Show "downloads avoided" in Settings > Storage
- [ ] Count reflink savings in the stats; bound the per-instance preview list
- [ ] Windows: rename over a file the game has open (kept as copy, untested)
- [ ] Verify on Windows (NTFS hardlinks) and macOS (APFS clones)
- [ ] Safe handling of mod updates, enable/disable renames, instance copy/export/delete
- [ ] Also dedupe resource packs, shader packs, libraries and assets (?)
- [ ] Show per-instance "shared" badge in the hub mod list

## Crash doctor
See [crash-doctor.md](crash-doctor.md).

## 3D skin preview
- [x] Rotatable 3D player model in the account popover and Settings > Accounts
- [x] Skin manager as a native panel (SkinSheet.qml: upload, change model, cape picker)
- [x] Works for Microsoft, Ely.by and offline accounts (default Steve/Alex head is a pre-cropped 8x8 face from the image provider, "skin/head")

## Jump back in (fast boot into the last world)
- [ ] Decide scope (?): memory snapshots are not feasible. Realistic plan:
  - [ ] "Continue" button launching straight into the last world (quick-play flags, MC 1.20+)
  - [ ] Pre-warmed Java: pre-resolve libraries, assets and the JVM before Play is pressed
  - [ ] Optional companion mod for one loader/version that skips splash/intro work and reports boot time
  - [ ] Show a boot timeline (where the time goes) after each launch

## Library and instances
- [ ] Per-instance playlists/collections beyond folders
- [ ] Drag to reorder tiles
- [ ] Instance health badge (outdated mods, missing Java, low memory)
- [ ] Backups: one-click world and instance snapshots with restore
- [ ] Compare two instances (mod diff)
- [ ] Mod profiles: switch a mod set on/off per instance quickly

## Discover
- [ ] Dependency changelogs for CurseForge
- [ ] Share codes for ATLauncher packs
- [ ] "Because you play X" recommendations
- [ ] Offline cache of browsed pages

## Worlds
- [ ] MCEdit-like world tools and per-world datapacks
- [ ] World thumbnails from latest screenshot

## Servers and screenshots
- [ ] Server status polling in the background with favourites
- [ ] Screenshot albums and quick share

## Platform
- [ ] Packaging and first-run onboarding for Orbital as the default UI
- [ ] Linux, Windows and macOS test matrix for every new feature
