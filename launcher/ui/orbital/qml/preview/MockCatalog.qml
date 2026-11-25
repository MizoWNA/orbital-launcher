import QtQuick

QtObject {
    id: c
    property var results: []
    property bool loading: false
    property bool hasMore: false
    property string error: ""
    property var tasks: null
    property var bridge: null
    signal detailsLoaded(string key, var details)
    signal versionsLoaded(string key, var versions)
    signal packUpdateChecked(string id, var info)
    signal message(string text, bool error)

    readonly property var data: [
        { kind: "modpack", name: "Lumen Expanse", author: "northlight", description: "Exploration across 200 new biomes, with glowing caves and a sky-island end game.", provider: "curseforge", downloads: 2.4e6, scene: { biome: "jungle", time: "night", seed: 101 } },
        { kind: "modpack", name: "Brassworks", author: "gearhouse", description: "Tech progression built on Create, with trains, factories and 600 quests.", provider: "modrinth", downloads: 1.1e6, scene: { biome: "desert", time: "dusk", seed: 103 } },
        { kind: "modpack", name: "Frostbound", author: "tundra-team", description: "Survive a frozen world where heat is the only currency that matters.", provider: "curseforge", downloads: 6.4e5, scene: { biome: "snow", time: "dusk", seed: 107 } },
        { kind: "modpack", name: "Ember Depths", author: "magmaworks", description: "Start in the Nether with custom bosses and a slow climb back to daylight.", provider: "modrinth", downloads: 3.8e5, scene: { biome: "nether", time: "day", seed: 109 } },
        { kind: "modpack", name: "Quiet Valley", author: "cozycraft", description: "Farming, cooking and decorating. Hostile mobs are off by default.", provider: "modrinth", downloads: 2.9e6, scene: { biome: "cherry", time: "day", seed: 113 } },
        { kind: "modpack", name: "Skyhold", author: "voidsmiths", description: "Skyblock with automation, an island economy and 400 quests.", provider: "curseforge", downloads: 1.7e6, scene: { biome: "sky", time: "dusk", seed: 127 } },
        { kind: "modpack", name: "Tidewater", author: "reefline", description: "Ocean survival on scattered islands, with boats and diving gear.", provider: "modrinth", downloads: 5.2e5, scene: { biome: "ocean", time: "dusk", seed: 131 } },
        { kind: "modpack", name: "Outer Rim", author: "endward", description: "Begin on the End islands and work your way back to the Overworld.", provider: "curseforge", downloads: 2.1e5, scene: { biome: "end", time: "night", seed: 137 } },
        { kind: "mod", name: "Sodium", author: "CaffeineMC", description: "A rendering engine rewrite that raises frame rates a lot.", provider: "modrinth" },
        { kind: "mod", name: "Create", author: "simibubi", description: "Gears, belts and contraptions for building working machines.", provider: "curseforge" },
        { kind: "mod", name: "Iris Shaders", author: "coderbot", description: "Shader pack support that works alongside Sodium.", provider: "modrinth" },
        { kind: "mod", name: "Jade", author: "Snownee", description: "Shows what you are looking at, with health and harvest info.", provider: "curseforge" },
        { kind: "mod", name: "Waystones", author: "BlayTheNinth", description: "Teleport between waystones you find or build.", provider: "curseforge" },
        { kind: "mod", name: "Lithium", author: "CaffeineMC", description: "Optimizes game logic without changing how anything behaves.", provider: "modrinth" },
        { kind: "shaderpack", name: "Complementary Reimagined", author: "EminGT", description: "Bright, faithful lighting that keeps the vanilla look.", provider: "modrinth", scene: { biome: "plains", time: "dusk", seed: 301 } },
        { kind: "shaderpack", name: "BSL Shaders", author: "capttatsu", description: "Soft shadows, volumetric light and calm water.", provider: "curseforge", scene: { biome: "ocean", time: "dusk", seed: 303 } },
        { kind: "shaderpack", name: "Bliss Shaders", author: "X0nk", description: "Cinematic fog, clouds and colour grading.", provider: "modrinth", scene: { biome: "snow", time: "dusk", seed: 307 } },
        { kind: "resourcepack", name: "Faithful 32x", author: "Faithful team", description: "The default textures at double resolution.", provider: "curseforge", scene: { biome: "plains", time: "day", seed: 401 } },
        { kind: "resourcepack", name: "Fresh Animations", author: "FreshLX", description: "Smoother, more expressive mob animations.", provider: "modrinth", scene: { biome: "meadow", time: "day", seed: 403 } },
        { kind: "datapack", name: "Terralith", author: "Stardust Labs", description: "Nearly 100 new Overworld biomes built from vanilla blocks.", provider: "modrinth" },
        { kind: "datapack", name: "Incendium", author: "Stardust Labs", description: "A Nether overhaul with new structures and bosses.", provider: "modrinth" }
    ]
    property Timer t: Timer { interval: 350; property var next: []; onTriggered: { c.results = next; c.loading = false } }
    function search(q, kind, source, sort, inst) {
        loading = true
        var out = []
        data.forEach(function (d, i) {
            if (d.kind !== kind) return
            if (q && d.name.toLowerCase().indexOf(q.toLowerCase()) < 0) return
            out.push(Object.assign({ key: d.provider + ":" + i, id: "" + i, slug: d.name, iconUrl: "", website: "" }, d))
        })
        t.next = out; t.restart()
    }
    function loadMore() {}
    function sortMethods(src) { return src === "curseforge" ? [{ index: 0, label: "Featured" }, { index: 1, label: "Popularity" }, { index: 2, label: "Last updated" }, { index: 3, label: "Name" }, { index: 5, label: "Downloads" }]
                                                       : [{ index: 0, label: "Relevance" }, { index: 1, label: "Downloads" }, { index: 2, label: "Follows" }, { index: 3, label: "Newest" }, { index: 4, label: "Updated" }] }
    function loadDetails(key) {
        var r = results.filter(function (x) { return x.key === key })[0]
        detailsLoaded(key, Object.assign({ body: "<h3>About</h3><p>" + (r ? r.description : "") + "</p><p>This is preview text. The real launcher shows the project's full description here.</p><ul><li>Quests</li><li>Custom world generation</li><li>Balanced progression</li></ul>", issuesUrl: "x", sourceUrl: "x", wikiUrl: "", discordUrl: "x" }, r || {}))
    }
    function loadVersions(key, inst) {
        versionsLoaded(key, [{ index: 0, name: "2.4.0", number: "2.4.0", type: "release", date: "2026-11-20", mcVersions: ["1.21.1"], loaders: ["neoforge"], display: "2.4.0 — release" },
                             { index: 1, name: "2.3.2", number: "2.3.2", type: "release", date: "2026-10-02", mcVersions: ["1.21.1"], loaders: ["neoforge"], display: "2.3.2" },
                             { index: 2, name: "2.4.0-beta.3", number: "2.4.0-beta.3", type: "beta", date: "2026-11-10", mcVersions: ["1.21.1"], loaders: ["neoforge"], display: "2.4.0-beta.3" }])
    }
    function install(key, v, inst) {
        var r = results.filter(function (x) { return x.key === key })[0]
        tasks.fake("Installing " + (r ? r.name : key), 5000)
    }
    function checkPackUpdate(id) { var u = bridge.updates[id]; if (u) packUpdateChecked(id, u); else packUpdateChecked(id, { available: false }) }
    function updatePack(id) { tasks.fake("Updating " + bridge.instance(id).name, 6000) }
}
