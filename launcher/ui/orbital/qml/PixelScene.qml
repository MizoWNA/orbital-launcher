import QtQuick

// Procedural Minecraft-style pixel panorama. Used as the hero fallback and as tile art when an
// instance has no screenshot or banner. Ported from the mockup's paint().
Item {
    id: root
    property string biome: "plains"
    property string time: "day"     // day | dusk | night
    property int seed: 1
    property int cols: 80

    // The scene is blocks, so paint it at a few pixels per block into a small canvas and let the scene graph
    // scale that up (nearest neighbour keeps the blocks crisp). ~30x fewer pixels to rasterise and upload than
    // painting at screen size, and resizing the item (tile focus animation) no longer repaints anything.
    readonly property int ppb: width / Math.max(1, cols) > 14 ? 4 : 2
    readonly property int cw: Math.max(1, cols * ppb)
    readonly property int ch: width < 2 || height < 2 ? 1 : Math.max(1, Math.min(4 * cw, Math.round(cw * height / width)))

  Canvas {
    id: cv
    width: root.cw; height: root.ch
    visible: root.width >= 2 && root.height >= 2
    transformOrigin: Item.TopLeft
    transform: Scale { xScale: root.width / Math.max(1, root.cw); yScale: root.height / Math.max(1, root.ch) }
    renderTarget: Canvas.Image
    renderStrategy: Canvas.Immediate
    antialiasing: false
    smooth: false

    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    Connections {
        target: root
        function onBiomeChanged() { cv.requestPaint() }
        function onTimeChanged() { cv.requestPaint() }
        function onSeedChanged() { cv.requestPaint() }
        function onColsChanged() { cv.requestPaint() }
    }

    readonly property var pal: ({
        plains: { sky: ["#6fa8ff", "#cfe4ff"], top: "#62a83c", dirt: "#7b5636", stone: "#7d7f87", leaves: "#3d8a2c", trunk: "#6a4a2c", tree: .07 },
        meadow: { sky: ["#78b8ff", "#e2f1ff"], top: "#6dba45", dirt: "#7b5636", stone: "#7d7f87", leaves: "#58a83a", trunk: "#e4ddd0", tree: .05, flowers: true },
        cherry: { sky: ["#8ab8ff", "#f1e2f2"], top: "#74ba4c", dirt: "#7b5636", stone: "#80828a", leaves: "#f2a7cb", trunk: "#4d2f2b", tree: .09 },
        snow: { sky: ["#8db8ea", "#e8f1fb"], top: "#f3f7fc", dirt: "#7b5636", stone: "#8d929c", leaves: "#2d5e45", trunk: "#4a3420", tree: .07, spruce: true, far: "#c9d7ea", amp: .1 },
        desert: { sky: ["#7fbaf5", "#f5e3bd"], top: "#e6d39c", dirt: "#d9c283", stone: "#b99f68", dirtDepth: 5, cactus: .05, far: "#d9b98a", amp: .05 },
        jungle: { sky: ["#7fb0e8", "#d9f0e0"], top: "#4fb53a", dirt: "#6f4c2f", stone: "#767880", leaves: "#2b8a22", trunk: "#5a4128", tree: .16, tall: true, far: "#4f7d5a" },
        ocean: { sky: ["#6aaeff", "#d6ecff"], top: "#62a83c", sand: "#e8d9a0", dirt: "#7b5636", stone: "#7d7f87", water: "#2f6fd6", leaves: "#3d8a2c", trunk: "#6a4a2c", tree: .06 },
        nether: { sky: ["#1a0404", "#5a160d"], top: "#8a2c2c", dirt: "#6e2222", stone: "#5a1a1a", fixedSky: true, noSun: true, noClouds: true, base: .2, amp: .1, far: "#3a0c0a" },
        end: { sky: ["#07040e", "#1d1033"], top: "#e5e1a6", stone: "#cfc98f", fixedSky: true, noSun: true, noClouds: true, stars: true },
        sky: { sky: ["#5d9cff", "#cfe6ff"], top: "#62a83c", dirt: "#7b5636", stone: "#7d7f87", leaves: "#3d8a2c", trunk: "#6a4a2c" }
    })

    function rng(seed) {
        var s = (Math.imul(seed | 0, 2654435761) >>> 0) || 1
        return function () { s ^= s << 13; s >>>= 0; s ^= s >>> 17; s ^= s << 5; s >>>= 0; return s / 4294967296 }
    }
    function hexA(h) { var n = parseInt(h.slice(1), 16); return [n >> 16 & 255, n >> 8 & 255, n & 255] }
    function clamp(v, a, b) { return Math.max(a, Math.min(b, v)) }
    function rgbS(a) { return "rgb(" + a.map(function (v) { return clamp(Math.round(v), 0, 255) }).join(",") + ")" }
    function shade(h, f) { return rgbS(hexA(h).map(function (v) { return v * f })) }
    function mixA(a, b, t) { var A = hexA(a), B = hexA(b); return A.map(function (v, i) { return v + (B[i] - v) * t }) }

    onPaint: {
        var ctx = getContext("2d")
        var W = cv.width, H = cv.height
        if (root.width < 2 || root.height < 2 || W < 2 || H < 2) return
        ctx.reset()
        var B = W / cols, rows = Math.ceil(H / B)
        var r = rng(root.seed * 7919 + 17)
        var P = pal[root.biome] || pal.plains
        var T = P.fixedSky ? "fixed" : root.time
        var sky = T === "night" ? ["#050a1c", "#17264d"] : T === "dusk" ? ["#2c356e", "#f39a6b"] : P.sky
        var lf = T === "night" ? .42 : T === "dusk" ? .78 : 1
        var g = ctx.createLinearGradient(0, 0, 0, H); g.addColorStop(0, sky[0]); g.addColorStop(1, sky[1])
        ctx.fillStyle = g; ctx.fillRect(0, 0, W, H)
        function blk(x, y, c, f, lit) {
            if (f === undefined) f = 1
            if (lit === undefined) lit = lf
            ctx.fillStyle = shade(c, lit * f * (.9 + r() * .2))
            ctx.fillRect(Math.floor(x * B), Math.floor(y * B), Math.ceil(B), Math.ceil(B))
        }
        var i, x, y, k
        if (T === "night" || P.stars) {
            var n = Math.round(cols * rows * .025)
            for (i = 0; i < n; i++) {
                ctx.fillStyle = "rgba(255,255,255," + (.3 + r() * .6) + ")"
                var s = Math.max(1, Math.round(B * (r() < .15 ? .6 : .35)))
                ctx.fillRect(r() * W, r() * H * .7, s, s)
            }
        }
        if (!P.noSun) {
            var ss = Math.max(3, Math.round(cols / 16)), sx = Math.floor(cols * (.58 + r() * .25)), sy = T === "dusk" ? Math.floor(rows * .36) : Math.floor(rows * .1)
            var gx = (sx + ss / 2) * B, gy = (sy + ss / 2) * B
            var rg = ctx.createRadialGradient(gx, gy, 0, gx, gy, ss * B * 3.2)
            rg.addColorStop(0, T === "night" ? "rgba(200,215,255,.25)" : "rgba(255,230,160,.45)"); rg.addColorStop(1, "rgba(255,255,255,0)")
            ctx.fillStyle = rg; ctx.fillRect(0, 0, W, H)
            ctx.fillStyle = T === "night" ? "#e8ecf4" : T === "dusk" ? "#ffc46b" : "#fff3c2"; ctx.fillRect(sx * B, sy * B, ss * B, ss * B)
        }
        if (!P.noClouds && T !== "night") {
            for (k = 0; k < 4; k++) {
                var cx = Math.floor(r() * cols), cy = Math.floor(r() * rows * .28) + 1, len = 4 + Math.floor(r() * Math.max(4, cols / 8))
                ctx.fillStyle = T === "dusk" ? "rgba(255,214,200,.55)" : "rgba(255,255,255,.82)"
                ctx.fillRect(cx * B, cy * B, len * B, B); ctx.fillRect((cx + 2) * B, (cy - 1) * B, Math.max(0, len - 4) * B, B)
            }
        }
        function tree(x, top) {
            var th = (P.tall ? 5 : 3) + Math.floor(r() * 2)
            for (var i = 1; i <= th; i++) blk(x, top - i, P.trunk)
            var ty = top - th
            if (P.spruce) {
                [0, 1, 1, 2, 2, 1].forEach(function (w, k) { for (var dx = -w; dx <= w; dx++) blk(x + dx, ty - 3 + k, P.leaves) })
            } else {
                var R = P.tall ? 3 : 2
                for (var dy = -R; dy <= 1; dy++) for (var dx = -R; dx <= R; dx++) {
                    if (Math.abs(dx) === R && (dy === -R || dy === 1)) continue
                    if (r() < .07) continue
                    blk(x + dx, ty + dy, P.leaves, dy < 0 ? 1.06 : .9)
                }
            }
        }
        if (root.biome === "sky") {
            function isle(cx, ty, half, f) {
                for (var L = 0; L <= half + 2; L++) {
                    var hw = L < 2 ? half : half - (L - 1); if (hw < 0) break
                    for (var dx = -hw; dx <= hw; dx++) blk(cx + dx, ty + L, L === 0 ? P.top : L < 3 ? P.dirt : P.stone, f)
                }
            }
            isle(Math.floor(cols * .78), Math.floor(rows * .38), 2, .75)
            isle(Math.floor(cols * .12), Math.floor(rows * .3), 1, .7)
            var icx = Math.floor(cols * .38), ity = Math.floor(rows * .58), ihalf = Math.max(3, Math.floor(cols * .07))
            isle(icx, ity, ihalf, 1)
            tree(icx - 1, ity)
            blk(icx + 2, ity - 1, "#a8742e", 1.1)
            var hz = ctx.createLinearGradient(0, H * .7, 0, H); hz.addColorStop(0, "rgba(255,255,255,0)"); hz.addColorStop(1, "rgba(255,255,255,.35)")
            ctx.fillStyle = hz; ctx.fillRect(0, 0, W, H)
            return
        }
        if (root.biome === "end") {
            var ecx = cols * .5, span = cols * .42, ph = r() * 6
            var tops = []
            for (x = Math.floor(ecx - span); x <= Math.ceil(ecx + span); x++) {
                var t = (x - ecx) / span; if (Math.abs(t) > 1) continue
                var ety = Math.round(rows * .62 + Math.sin(x * .4 + ph) * 1.2), depth = Math.round((1 - t * t) * rows * .24)
                tops[x] = ety
                for (y = ety; y <= ety + depth; y++) blk(x, y, y === ety ? P.top : P.stone, y === ety ? 1.05 : .9 - (y - ety) * .01)
            }
            ;[-.6, -.08, .5].forEach(function (o, k) {
                var px = Math.round(ecx + span * o), base = tops[px] !== undefined ? tops[px] : Math.round(rows * .62)
                var hgt = Math.round(rows * (.22 + r() * .2)), w = 2 + (k % 2)
                for (var yy = base - hgt; yy < base; yy++) for (var dx = 0; dx < w; dx++) blk(px + dx, yy, "#2a1a44", .9)
                var gx2 = (px + w / 2) * B, gy2 = (base - hgt - 1) * B, rg2 = ctx.createRadialGradient(gx2, gy2, 0, gx2, gy2, B * 6)
                rg2.addColorStop(0, "rgba(255,150,230,.55)"); rg2.addColorStop(1, "rgba(255,150,230,0)"); ctx.fillStyle = rg2; ctx.fillRect(0, 0, W, H)
                blk(px + Math.floor(w / 2), base - hgt - 1, "#ffb3ec", 1, 1)
            })
            return
        }
        var ph1 = r() * 6.28, ph2 = r() * 6.28, ph3 = r() * 6.28
        var fa = mixA(sky[1], P.far || P.stone, .45).map(function (v) { return v * Math.min(1, lf + .15) })
        ctx.fillStyle = rgbS(fa)
        for (x = 0; x < cols; x++) {
            var fh = Math.round(rows * .42 + Math.sin(x * .09 + ph3) * rows * .1 + Math.sin(x * .21 + ph1) * rows * .04)
            ctx.fillRect(Math.floor(x * B), Math.floor((rows - fh) * B), Math.ceil(B), Math.ceil(fh * B))
        }
        var sea = P.water ? Math.round(rows * .3) : -1
        var isl = [cols * (.2 + r() * .2), cols * (.6 + r() * .25)]
        var hts = []
        for (x = 0; x < cols; x++) {
            var hg
            if (P.water) {
                var best = 0
                for (k = 0; k < isl.length; k++) best = Math.max(best, rows * .17 * Math.exp(-Math.pow(x - isl[k], 2) / (2 * Math.pow(cols * .07, 2))))
                hg = rows * .2 + best + Math.sin(x * .3 + ph1) * .8
            } else {
                hg = rows * (P.base || .3) + Math.sin(x * .11 + ph1) * rows * (P.amp || .07) + Math.sin(x * .27 + ph2) * rows * .035 + Math.sin(x * .05 + ph3) * rows * .05
            }
            hts.push(Math.round(hg))
        }
        if (root.biome === "nether") {
            for (x = 0; x < cols; x++) {
                var ch = Math.round(rows * .1 + Math.sin(x * .2 + ph2) * rows * .05 + r() * 1.5)
                for (y = 0; y < ch; y++) blk(x, y, P.stone, .8)
                if (r() < .07) blk(x, ch, "#ffd56b", 1.1)
            }
        }
        for (x = 0; x < cols; x++) {
            var top = rows - hts[x], beach = P.sand && hts[x] <= sea + 1
            for (y = top; y < rows; y++) {
                var d = y - top
                var c = d === 0 ? (beach ? P.sand : P.top) : d < (P.dirtDepth || 3) ? (beach ? P.sand : P.dirt) : P.stone
                blk(x, y, c, d === 0 ? 1.04 : 1 - Math.min(.25, d * .015))
            }
        }
        if (P.water) {
            var wc = hexA(P.water).map(function (v) { return Math.round(v * lf) })
            for (x = 0; x < cols; x++) if (hts[x] < sea) {
                ctx.fillStyle = "rgba(" + wc.join(",") + ",.84)"; ctx.fillRect(Math.floor(x * B), Math.floor((rows - sea) * B), Math.ceil(B), Math.ceil((sea - hts[x]) * B))
                ctx.fillStyle = "rgba(255,255,255,.22)"; ctx.fillRect(Math.floor(x * B), Math.floor((rows - sea) * B), Math.ceil(B), Math.max(1, Math.round(B * .3)))
            }
        }
        if (root.biome === "nether") {
            var lvl = Math.round(rows * .17)
            for (x = 0; x < cols; x++) if (hts[x] < lvl) for (y = rows - lvl; y < rows - hts[x]; y++) blk(x, y, "#ff7a1a", 1, 1)
            var gl = ctx.createLinearGradient(0, H, 0, H * .45); gl.addColorStop(0, "rgba(255,110,30,.38)"); gl.addColorStop(1, "rgba(255,110,30,0)")
            ctx.fillStyle = gl; ctx.fillRect(0, 0, W, H)
        }
        for (x = 2; x < cols - 2; x++) {
            if (P.water && hts[x] <= sea + 1) continue
            var tp = rows - hts[x]
            if (P.cactus && r() < P.cactus) { var hh = 2 + Math.floor(r() * 2); for (i = 1; i <= hh; i++) blk(x, tp - i, "#3f8a3a"); x += 3; continue }
            if (P.tree && r() < P.tree && Math.abs(hts[x] - hts[x - 1]) <= 1 && Math.abs(hts[x + 1] - hts[x]) <= 1) { tree(x, tp); x += P.tall ? 5 : 4; continue }
            if (P.flowers && r() < .2) { ctx.fillStyle = ["#ff6b8b", "#ffd84d", "#ffffff", "#9b7bff"][Math.floor(r() * 4)]; ctx.fillRect(x * B + B * .3, (tp - .5) * B, B * .4, B * .5) }
        }
        if (T === "dusk") { ctx.fillStyle = "rgba(255,120,60,.1)"; ctx.fillRect(0, 0, W, H) }
    }
}
}
