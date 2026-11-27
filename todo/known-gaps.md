# Known gaps and bugs

- [ ] `hubApi.javaProblem` is a stub
- [ ] MCEdit / per-world datapacks
- [ ] CurseForge dependency changelog
- [ ] Edit component JSON opens an external editor
- [ ] Legacy FTB import still uses the classic dialog
- [ ] ATL share codes
- [x] Ely.by accounts without a skin now get a generated Steve/Alex avatar
- [ ] Controller untested on real hardware
- [ ] C++ blocking dialog paths (launch prompts, memory warnings, rename, mod toggle, copy, delete) not exercised end to end
- [ ] Offline-name validation (3-16 letters, numbers, underscore) vs. classic behaviour: confirm it matches

## Left open after the B/D pass
- Default Steve/Alex head was drawn from an unclipped texture (image providers ignore sourceClipRect); fixed by serving a cropped head. A real-skin account was not re-checked this pass.
- Component JSON editor (OrbitalHub.editComponent) and the legacy FTB import page still open classic windows.
- Application.cpp updater/migration boxes stay QMessageBox (they run before the shell exists).
- Classic-only MainWindow boxes (group rename/delete, add-to-PATH on macOS, delete-running instance) are not reachable from Orbital, which has its own prompts.
- Import-link errors and the "Install modpack" confirmation now go through toast / askConfirm in Orbital mode.
