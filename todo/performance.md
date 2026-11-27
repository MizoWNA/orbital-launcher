# Performance and smoothness

Measure with the dev frame probe: `win.frameStats(label)` via `.claude-scratch/orbital-snap.sh` (real data) or `perf-snap.sh` (separate test data). Test on real data: small test data hides problems.

## Done
- [x] Idle-render and blur cost, half-resolution blur, baked scrims
- [x] Hub mod list stalls, pixel-art repaint
- [x] Tiles drawn once at fixed size and scaled (no per-frame re-layout of masked images)
- [x] Own per-frame easing for the tile row (steady speed regardless of key repeat)
- [x] Stopped mirroring focus into the classic window selection (was 1.5 s stalls on big modpacks)

## Todo
- [ ] First-use hitches (200-430 ms), suspected blur shader setup: pre-warm at startup
- [ ] Verify row scrolling feels smooth on the real machine; compare Debug vs Release
- [ ] Release build as the default dev binary (build-release)
- [ ] Startup time budget and a regression check script
- [ ] Move remaining synchronous bridge calls off the GUI thread (instance details, counts)
- [ ] Image decode: async and sized for all hero/screenshot sources
- [ ] 4K at 60 Hz budget check on integrated GPU
