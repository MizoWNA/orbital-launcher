# Input and polish

## Keyboard and controller
- [x] Down on a tile focuses Play/Manage buttons, second Down opens the hub
- [x] SDL3 gamepad mapped to synthetic keys (D-pad, A/B, X, Y, Start, L1/R1, L2/R2)
- [ ] Test on real controller hardware (PS5, Xbox, Switch Pro), hot-plug and glyph switching
- [x] On-screen keyboard for text fields (OnScreenKeyboard.qml; a Field opens it on Enter when a controller is in use; untested on real hardware)
- [ ] Rumble/haptics hooks (optional)
- [ ] Focus never gets lost after dialogs and sheets close (audit every panel)

## Visual
- [ ] Default Steve head when the account has no skin
- [ ] Empty states for every panel
- [ ] Theme variants and accent per instance
- [ ] Sound effects for navigation (optional, off by default)
- [ ] Localisation pass for all new strings

## Accessibility
- [ ] Reduced motion honoured everywhere
- [ ] Font scale and high-contrast mode
- [ ] Screen reader labels

## Reduced motion / empty states (audit)
- [x] Animations in Btn, CoverArt, ToolTipLite, TaskDock, ServerList and Library follow theme.motion
- [x] Accounts popover shows an empty state; News, Hub tabs and the Library already had one
- [ ] Not every panel has been checked for an empty state (Discover results, Screenshots, Servers, hub Worlds/Mods with zero items, icon sheet)
- [ ] Main.qml fades and the shader backdrop were not audited for theme.motion
