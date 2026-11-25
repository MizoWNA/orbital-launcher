import QtQuick

// Fake launcher backend for the live QML preview (preview/run.sh). Mirrors OrbitalBridge's API.
QtObject {
    id: b
    property string version: "Orbital 0.1 (preview)"
    property string launcherName: "Orbital"
    property bool updaterEnabled: true
    property int systemMemoryMB: 31744
    property bool canUndoTrash: false
    property string selectedId: ""
    property var tasks: null
    property var catalog: null

    signal toast(string text, bool error)
    signal serverPinged(string id, int index, int players)
    signal serversChanged(string id)
    signal worldsChanged(string id)
    signal screenshotsChanged()
    signal heroChanged(string id)
    signal classicUiRequested(bool classic)

    readonly property real hour: 3600 * 1000
    readonly property real now: Date.now()
    function mk(id, name, group, loader, ver, mods, mins, agoH, worlds, lastWorld, shots, src, packVer, scene, pinned) {
        return { id: id, name: name, group: group, loader: loader, loaderVersion: "", mcVersion: ver, modCount: mods, playtime: mins * 60,
                 lastLaunch: agoH < 0 ? 0 : now - agoH * hour, running: false, managed: !!src, packType: src === "CurseForge" ? "flame" : src ? "modrinth" : "",
                 packName: src ? name : "", packVersion: packVer || "", worldCount: worlds, lastWorld: lastWorld, screenshotCount: shots,
                 hero: "", heroSource: "", scene: scene, iconUrl: "", pinned: !!pinned, canLaunch: true, crashed: false, typeName: "Minecraft", notes: "" }
    }
    property var instances: [
        mk("fo", "Fabulously Optimized", "Vanilla-like", "Fabric", "1.21.4", 84, 1960, 2, 5, "Hardcore #3", 17, "Modrinth", "6.4.0", { biome: "cherry", time: "day", seed: 5 }),
        mk("van", "Vanilla 1.21.11", "", "Vanilla", "1.21.11", 0, 640, 5, 2, "Survival", 9, "", "", { biome: "snow", time: "day", seed: 7 }),
        mk("atm10", "All the Mods 10", "Modpack", "NeoForge", "1.21.1", 463, 8460, 26, 3, "Big Base", 41, "CurseForge", "2.41", { biome: "plains", time: "dusk", seed: 11 }),
        mk("cobble", "Cobblemon", "Modpack", "Fabric", "1.21.1", 138, 3120, 72, 2, "Kanto Route", 88, "Modrinth", "1.6.0", { biome: "meadow", time: "day", seed: 23 }),
        mk("sf4", "SkyFactory 4", "Modpack", "Forge", "1.12.2", 243, 5230, 170, 1, "Tree Life", 22, "CurseForge", "4.2.4", { biome: "sky", time: "day", seed: 19 }),
        mk("bmc", "Better MC", "Modpack", "Fabric", "1.21.1", 305, 2210, 340, 2, "Jungle Run", 30, "CurseForge", "v28", { biome: "jungle", time: "day", seed: 31 }),
        mk("pix", "The Pixelmon Modpack", "Modpack", "Forge", "1.20.2", 96, 1480, 720, 1, "Island Gym", 12, "CurseForge", "9.2.1", { biome: "ocean", time: "day", seed: 41 }),
        mk("rlc", "RLCraft", "Modpack", "Forge", "1.12.2", 180, 900, 1500, 1, "Dragon Hunt", 6, "CurseForge", "2.9.3", { biome: "nether", time: "day", seed: 43 }),
        mk("add", "Additive", "Vanilla-like", "Fabric", "1.21.4", 120, 400, 900, 1, "Quiet Hills", 3, "Modrinth", "5.1", { biome: "desert", time: "dusk", seed: 47 }),
        mk("end", "End Speedrun", "", "Vanilla", "1.16.1", 0, 210, 2000, 4, "Seed 3", 0, "", "", { biome: "end", time: "night", seed: 53 })
    ]
    readonly property var groups: ["Modpack", "Vanilla-like"]
    property var updates: ({ fo: { available: true, latest: "6.5.0", current: "6.4.0", behind: 1, changelog: "- Sodium 0.6.6 and better default video settings\n- Fixes shaders flickering on AMD cards\n- Removes two mods that are now built into Fabric API" },
                             atm10: { available: true, latest: "2.44", current: "2.41", behind: 3, changelog: "- Mekanism and Applied Energistics 2 updated\n- New late-game quest chapter\n- Fixes a crash when opening the recipe viewer" },
                             bmc: { available: true, latest: "v30", current: "v28", behind: 2, changelog: "- New structures in every biome\n- Performance mods updated" } })

    property var accounts: [
        { index: 0, name: "orbitalplayer", type: "Microsoft", profileId: "a", faceUrl: "", isDefault: true, valid: true },
        { index: 1, name: "pine_ely", type: "Ely.by", profileId: "b", faceUrl: "", isDefault: false, valid: true },
        { index: 2, name: "Player", type: "Offline", profileId: "c", faceUrl: "", isDefault: false, valid: true }
    ]
    property var defaultAccount: accounts[0]
    property var news: [
        { title: "Orbital 0.1 preview", content: "A brand new interface.", link: "" },
        { title: "Minecraft 1.21.11", content: "Now available.", link: "" }
    ]

    function instance(id) { for (var i = 0; i < instances.length; i++) if (instances[i].id === id) return instances[i]; return null }
    function patch(id, f) { var l = instances.slice(); for (var i = 0; i < l.length; i++) if (l[i].id === id) { var c = Object.assign({}, l[i]); f(c); l[i] = c } instances = l }
    function select(id) { selectedId = id }
    function launch(id, mode) {
        patch(id, function (c) { c.running = true; c.lastLaunch = Date.now() })
        toast("Launching " + instance(id).name + (mode && mode !== "normal" ? " (" + mode + ")" : ""), false)
    }
    function launchWithAccount(id, i) { launch(id, "as " + accounts[i].name) }
    function launchToServer(id, a) { launch(id, "joining " + a) }
    function launchToWorld(id, w) { launch(id, "into " + w) }
    function kill(id) { patch(id, function (c) { c.running = false }) }
    function edit(id, page) { toast("Classic editor → " + (page || "settings"), false) }
    function openFolder(id, sub) { toast("Open folder " + (sub || ""), false) }
    function rename(id, n) { patch(id, function (c) { c.name = n }); return true }
    function changeIcon(id) { toast("Icon picker", false) }
    function setGroup(id, g) { patch(id, function (c) { c.group = g }) }
    function renameGroup(a, b2) { var l = instances.map(function (i) { var c = Object.assign({}, i); if (c.group === a) c.group = b2; return c }); instances = l }
    function copy(id) { toast("Copy dialog", false) }
    function exportInstance(id, f) { toast("Export as " + f, false) }
    function createShortcut(id) { toast("Shortcut dialog", false) }
    function remove(id) { instances = instances.filter(function (i) { return i.id !== id }); canUndoTrash = true }
    function undoTrash() { canUndoTrash = false; toast("Restored", false) }
    function addInstance(page) { toast("New instance dialog → " + (page || "vanilla"), false) }
    function importFile() { toast("Import file picker", false) }
    function importUrls(u) {}
    function pickHeroImage(id) { toast("Pick an image", false) }
    function clearHeroImage(id) {}
    function setPinned(id, p) { patch(id, function (c) { c.pinned = p }) }
    function resetPlaytime(id) { patch(id, function (c) { c.playtime = 0 }) }

    property var models: ({})
    function resourceModel(id, kind) {
        var inst = instance(id)
        var names = inst.loader === "Fabric" ? ["Fabric API", "Sodium", "Lithium", "Iris Shaders", "Mod Menu", "Entity Culling", "ImmediatelyFast", "Zoomify", "Continuity", "Cloth Config API", "FerriteCore", "Krypton", "Jade", "AppleSkin"]
                  : ["Just Enough Items", "Create", "Applied Energistics 2", "Mekanism", "Botania", "Waystones", "Jade", "JourneyMap", "FTB Quests", "Sophisticated Backpacks", "Storage Drawers", "Tinkers' Construct", "Farmer's Delight", "AppleSkin"]
        if (kind !== "mods") names = kind === "shaderpacks" ? ["Complementary Reimagined", "BSL Shaders"] : kind === "resourcepacks" ? ["Faithful 32x", "Fresh Animations", "Better Leaves"] : ["Terralith"]
        if (inst.loader === "Vanilla" && kind === "mods") names = []
        var m = Qt.createComponent("MockResourceModel.qml").createObject(b, { kind: kind, bridge: b })
        names.forEach(function (n, i) { m.append({ name: n, fileName: n.toLowerCase().replace(/[^a-z]+/g, "-") + "-1.0.jar", version: "1." + i + ".0", description: "", authors: "someone", provider: i % 3 ? "Modrinth" : "CurseForge", active: i !== 4, size: (1 + i * 0.7).toFixed(1) + " MB", iconUrl: "", homepage: "x", internalId: n, issues: "" }) })
        m.recount()
        return m
    }
    function worlds(id) {
        var inst = instance(id); var out = []
        var names = ["Hardcore #3", "Survival", "Creative test", "Big Base", "Skyblock"]
        for (var i = 0; i < inst.worldCount; i++) out.push({ folder: "world" + i, name: i === 0 ? inst.lastWorld : names[(i + 1) % names.length], lastPlayed: now - (i * 30 + 2) * hour, gameMode: i === 0 ? "Survival" : "Creative", seed: "-4172144997902289642", size: (120 + i * 40) + " MB", iconUrl: "", scene: { biome: ["plains", "snow", "jungle", "desert"][i % 4], time: "day", seed: 900 + i } })
        return out
    }
    function deleteWorld(id, f) { return true }
    property var serverList: ({ van: [{ name: "Friends SMP", address: "smp.friends.example", icon: "" }], cobble: [{ name: "Cobble Isles", address: "play.cobbleisles.example", icon: "" }], atm10: [{ name: "ATM10 Co-op", address: "192.168.1.40:25565", icon: "" }], sf4: [{ name: "Sky Rush", address: "skyrush.example", icon: "" }] })
    function servers(id) { return serverList[id] || [] }
    function addServer(id, n, a) { var s = serverList; if (!s[id]) s[id] = []; s[id].push({ name: n, address: a, icon: "" }); serverList = s; serversChanged(id); return true }
    function editServer(id, i, n, a) { var s = serverList; s[id][i] = { name: n, address: a, icon: "" }; serverList = s; serversChanged(id); return true }
    function removeServer(id, i) { var s = serverList; s[id].splice(i, 1); serverList = s; serversChanged(id); return true }
    function moveServer(id, i, d) { return true }
    function pingServers(id) { var l = servers(id); for (var i = 0; i < l.length; i++) serverPinged(id, i, l[i].name === "Sky Rush" ? -1 : 3 + i * 17) }
    function screenshots(id) {
        var inst = instance(id); var out = []
        for (var i = 0; i < Math.min(inst.screenshotCount, 24); i++) out.push({ path: "/shots/" + id + "/" + i + ".png", url: "", name: "2026-11-" + (24 - i) + "_18.2" + i + ".png", date: now - i * 20 * hour, instanceId: id, instanceName: inst.name, scene: { biome: inst.scene.biome, time: ["day", "dusk", "night"][i % 3], seed: inst.scene.seed * 31 + i } })
        return out
    }
    function allScreenshots() { var out = []; instances.forEach(function (i) { out = out.concat(screenshots(i.id)) }); out.sort(function (a, c) { return c.date - a.date }); return out }
    function deleteScreenshot(p) { return true }
    function openPath(p) { toast("Open " + p, false) }
    function openUrl(u) { toast("Open " + u, false) }
    function copyImageToClipboard(p) { toast("Copied image", false) }
    function setScreenshotAsHero(id, p) { toast("Set as background", false) }
    function components(id) {
        var inst = instance(id)
        var out = [{ uid: "net.minecraft", name: "Minecraft", version: inst.mcVersion, important: true, custom: false, problem: "" }]
        if (inst.loader !== "Vanilla") out.push({ uid: "loader", name: inst.loader + " Loader", version: inst.loader === "Fabric" ? "0.16.9" : "21.1.77", important: false, custom: false, problem: "" })
        out.push({ uid: "org.lwjgl3", name: "LWJGL 3", version: "3.3.3", important: false, custom: false, problem: "" })
        return out
    }
    function notes(id) { return instance(id) ? instance(id).notes : "" }
    function setNotes(id, t) { patch(id, function (c) { c.notes = t }) }
    property var iset: ({})
    function instanceSetting(id, k) { var d = { OverrideMemory: false, MinMemAlloc: 512, MaxMemAlloc: 4096, OverrideJavaArgs: false, JvmArgs: "", OverrideJavaLocation: false, JavaPath: "/usr/lib/jvm/java-21-openjdk/bin/java", OverrideWindow: false, MinecraftWinWidth: 854, MinecraftWinHeight: 480, LaunchMaximized: false, JoinServerOnLaunch: false, JoinServerOnLaunchAddress: "", UseAccountForInstance: false }; var v = iset[id + k]; return v !== undefined ? v : d[k] }
    function setInstanceSetting(id, k, v) { var s = iset; s[id + k] = v; iset = s }
    function globalSetting(k) { return ({ MaxMemAlloc: 4096, MinMemAlloc: 512 })[k] }
    function setGlobalSetting(k, v) {}
    function browseJava(id) { toast("Java picker", false) }
    function setDefaultAccount(i) { var l = accounts.map(function (a) { var c = Object.assign({}, a); c.isDefault = c.index === i; return c }); accounts = l; defaultAccount = l[i] }
    function manageAccounts() { toast("Accounts settings", false) }
    function manageSkins() { toast("Skins", false) }
    function openSettings(p) { toast("Classic settings → " + (p || "launcher"), false) }
    function openLauncherFolder(w) { toast("Open " + w + " folder", false) }
    function checkForUpdates() { toast("You're on the latest version", false) }
    function reloadNews() {}
    function about() { toast("About Orbital", false) }
    function openHelp(w) { toast("Open " + w, false) }
    function clearMetadata() { toast("Metadata cache cleared", false) }
    function setClassicUi(c) { toast("Switching to classic UI", false) }
    function formatDuration(s) { var m = Math.round(s / 60); if (m < 60) return m + "m"; var h = Math.floor(m / 60); return h < 100 ? h + "h " + (m % 60) + "m" : h + "h" }
    function formatRelative(ms) {
        if (!ms) return "Never"
        var d = (Date.now() - ms) / hour
        if (d < 1) return "Just now"; if (d < 20) return Math.round(d) + " hours ago"; if (d < 48) return "Yesterday"
        if (d < 24 * 7) return Math.round(d / 24) + " days ago"; if (d < 24 * 30) return Math.round(d / 168) + " weeks ago"; return Math.round(d / 720) + " months ago"
    }
}
