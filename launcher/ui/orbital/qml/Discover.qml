import QtQuick
import QtQuick.Layouts

// Discover = "add an instance" and the content browser in one:
// blank / import / modpack sources up top, then search across modpacks, mods, shaders, resource packs and data packs.
FocusScope {
    id: dv
    property string view: "browse"      // browse | create | import
    property string kind: "modpack"
    property string source: "modrinth"
    property int sort: 0
    property string query: ""
    property var detail: null           // open project, or null
    // filters (modrinth / curseforge)
    property string fMc: ""
    property string fLoader: ""
    property string fCat: ""
    property string fSide: ""
    property bool fOpen: false
    property var cats: []
    property var installed: ({})
    property int lastIdx: 0
    readonly property string target: app.discoverTarget
    readonly property var targetInst: target ? app.instById(target) : null
    readonly property bool external: ["ftb", "atl", "technic", "ftbapp"].indexOf(source) >= 0
    readonly property var backend: external ? catalog.sources : catalog
    readonly property var kinds: [["modpack", "Modpacks"], ["mod", "Mods"], ["shaderpack", "Shaders"], ["resourcepack", "Resource packs"], ["datapack", "Data packs"]]
    readonly property var kindLabel: ({ modpack: "Modpacks", mod: "Mods", shaderpack: "Shaders", resourcepack: "Resource packs", datapack: "Data packs" })
    readonly property var sourceLabel: ({ modrinth: "Modrinth", curseforge: "CurseForge", ftb: "FTB", atl: "ATLauncher", technic: "Technic", ftbapp: "FTB App" })
    readonly property var sources: kind === "modpack"
        ? [["modrinth", "Modrinth"], ["curseforge", "CurseForge"], ["ftb", "FTB"], ["atl", "ATLauncher"], ["technic", "Technic"], ["ftbapp", "FTB App"]]
        : [["modrinth", "Modrinth"], ["curseforge", "CurseForge"]]
    readonly property var loaderOpts: [["", "Any loader"], ["forge", "Forge"], ["neoforge", "NeoForge"], ["fabric", "Fabric"], ["quilt", "Quilt"]]
    readonly property var mcOpts: {
        const o = [["", "Any version"]], seen = {}
        const add = (v) => { if (v && !seen[v]) { seen[v] = 1; o.push([v, v]) } }
        add(fMc)
        catalog.sources.mcVersions.forEach(v => { if (v.type === "release") add(v.version) })
        return o
    }
    readonly property bool filtersOn: fMc !== "" || fLoader !== "" || fCat !== "" || fSide !== "" || fOpen

    function ext() { return ["ftb", "atl", "technic", "ftbapp"].indexOf(source) >= 0 }
    function takeFocus() {
        if (view === "create") createView.open()
        else if (view === "import") importView.open("")
        else if (detail) detailView.forceActiveFocus()
        else search.input.forceActiveFocus()
    }
    // entry point for the "new instance" requests that used to open the classic dialog
    function openCreate(page) {
        detail = null
        if (page === "vanilla") { view = "create"; createView.open() }
        else if (page === "import") { view = "import"; importView.open("") }
        else if (page === "import_ftb") { view = "browse"; kind = "modpack"; source = "ftbapp"; refresh(); search.input.forceActiveFocus() }
        else open("", "")
    }
    function open(k, q) {
        detail = null
        view = "browse"
        if (k) kind = k
        query = q || ""
        search.text = query
        applyTargetDefaults()
        refresh()
        takeFocus()
    }
    function pickDefaultTarget() {
        const l = bridge.instances.slice().sort((a, b) => (b.lastLaunch || 0) - (a.lastLaunch || 0))
        if (l.length) app.discoverTarget = l[0].id
    }
    // mods / shaders / packs default to what the target instance can run; the user can loosen it
    function applyTargetDefaults() {
        if (kind !== "modpack" && !targetInst) pickDefaultTarget()
        const i = kind !== "modpack" ? targetInst : null
        fMc = i && kind !== "shaderpack" ? i.mcVersion : ""
        fLoader = i && kind === "mod" && i.loader ? i.loader.toLowerCase() : ""
        fCat = ""; fSide = ""; fOpen = false
    }
    function filterMap() {
        return { mcVersion: fMc, loader: fLoader, categories: fCat ? [fCat] : [], side: fSide, openSource: fOpen }
    }
    function refresh() {
        if (ext()) { catalog.sources.search(query, kind, source, sort, ""); return }
        catalog.setFilters(filterMap())
        catalog.search(query, kind, source, sort, kind === "modpack" ? "" : target)
    }
    function recomputeInstalled() {
        const o = {}
        if (kind !== "modpack" && target && !ext()) catalog.installedKeys(target, kind).forEach(k => o[k] = true)
        installed = o
    }
    function loadCats() { cats = []; if (!ext()) catalog.loadCategories(source, kind) }

    onKindChanged: { if (sources.every(s => s[0] !== source)) source = "modrinth"; sort = 0; applyTargetDefaults(); loadCats(); recomputeInstalled(); refresh() }
    onSourceChanged: { sort = 0; fCat = ""; loadCats(); refresh() }
    onSortChanged: refresh()
    onTargetChanged: if (kind !== "modpack") { applyTargetDefaults(); recomputeInstalled(); refresh() }
    onFMcChanged: filterTimer.restart()
    onFLoaderChanged: filterTimer.restart()
    onFCatChanged: filterTimer.restart()
    onFSideChanged: filterTimer.restart()
    onFOpenChanged: filterTimer.restart()
    Component.onCompleted: { catalog.sources.loadMcVersions(false); applyTargetDefaults(); loadCats(); recomputeInstalled(); refresh() }
    Timer { id: debounce; interval: 350; onTriggered: { dv.query = search.text; dv.refresh() } }
    Timer { id: filterTimer; interval: 120; onTriggered: dv.refresh() }
    Connections {
        target: catalog
        function onCategoriesLoaded(s, k, list) { if (s === dv.source && k === dv.kind) dv.cats = list }
        function onResultsChanged() { dv.recomputeInstalled() }
    }
    Connections { target: orbitalTasks; function onTaskFinished() { dv.recomputeInstalled() } }
    Connections { target: catalog.sources; function onMessage(t, e) { app.showToast(t, e) } }

    function fmtDl(n) { return n >= 1e6 ? (n / 1e6).toFixed(1) + "M" : n >= 1e3 ? Math.round(n / 1e3) + "K" : "" + n }
    function hash(s) { let h = 7; for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) | 0; return Math.abs(h) }
    function sceneFor(r) {
        if (r.scene) return r.scene
        const b = ["plains", "meadow", "cherry", "snow", "desert", "jungle", "ocean", "sky", "nether", "end"], h = hash(r.key || r.name)
        return { biome: b[h % b.length], time: ["day", "dusk", "night"][(h >> 4) % 3], seed: h % 997 }
    }
    function openItem(r, idx) { lastIdx = idx === undefined ? lastIdx : idx; detail = r; detailView.load(r) }
    function isInstalled(r) { return !!r && !!installed[r.key] }
    // quick install straight from a card
    function quickInstall(r) {
        if (r.kind === "modpack" || kind === "modpack") installPackFlow(r, -1)
        else if (r.kind && r.kind !== kind) openItem(r)
        else catalog.install(r.key, -1, target)
    }
    function installPackFlow(r, verIdx, verName) {
        sheet.show("Install " + r.name, (verName ? "Version " + verName + ". " : "Latest version. ") + "Choose how it shows up in your library.", "Install", r.name, function (name, group, icon) {
            backend.installPack(r.key, verIdx, name, group, icon)
            if (detail) { detail = null; takeFocus() }
        })
    }
    function focusCard(i) {
        const n = rep.count
        if (n === 0) return
        i = Math.max(0, Math.min(n - 1, i))
        const l = rep.itemAt(i)
        if (l && l.item) { l.item.forceActiveFocus(); lastIdx = i }
    }
    function reveal(it) {
        const p = it.mapToItem(flick.contentItem, 0, 0)
        if (p.y < flick.contentY + 8) flick.contentY = Math.max(0, p.y - 12)
        else if (p.y + it.height > flick.contentY + flick.height - 8) flick.contentY = p.y + it.height - flick.height + 20
    }
    function cardKeys(e, idx) {
        const cols = grid.columns
        if (e.key === Qt.Key_Right) focusCard(idx + 1)
        else if (e.key === Qt.Key_Left) focusCard(idx - 1)
        else if (e.key === Qt.Key_Down) focusCard(idx + cols)
        else if (e.key === Qt.Key_Up) { if (idx - cols >= 0) focusCard(idx - cols); else search.input.forceActiveFocus() }
        else if (e.key === Qt.Key_Home) focusCard(0)
        else if (e.key === Qt.Key_End) focusCard(rep.count - 1)
        else return false
        return true
    }

    // =============== browse page ===============
    Flickable {
        id: flick
        anchors.fill: parent
        visible: dv.view === "browse" && !dv.detail
        contentHeight: page.implicitHeight + 40
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        onAtYEndChanged: if (atYEnd && dv.backend.hasMore && !dv.backend.loading) dv.backend.loadMore()

        ColumnLayout {
            id: page
            width: flick.width
            y: 16
            spacing: 14

            Eyebrow { text: "Start something new" }
            GridLayout {
                id: startGrid
                // short windows: one compact row, so the browse grid stays above the fold
                readonly property bool compact: app.height < 760
                Layout.fillWidth: true
                columns: compact ? 4 : Math.max(1, Math.min(4, Math.floor(width / 240)))
                columnSpacing: 12; rowSpacing: 12
                Repeater {
                    model: [["cube", "Blank instance", "Any Minecraft version, with or without a loader", "vanilla"],
                            ["file", "Import a file", ".zip, .mrpack, Prism or MultiMC export", "import"],
                            ["swap", "From another launcher", "Packs installed in the FTB App", "ftbapp"],
                            ["link", "Paste a link", "A CurseForge, Modrinth or direct URL", "url"]]
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: startGrid.compact ? 48 : 72
                        radius: startGrid.compact ? 12 : 16
                        activeFocusOnTab: true
                        color: sm.containsMouse ? Qt.rgba(30/255, 36/255, 52/255, 0.72) : theme.glass
                        border.color: activeFocus ? theme.accent : theme.line
                        border.width: activeFocus ? 2 : 1
                        function go() {
                            const k = modelData[3]
                            if (k === "vanilla") { dv.view = "create"; createView.open() }
                            else if (k === "import") { dv.view = "import"; importView.open(""); const f = catalog.sources.pickImportFile(); if (f) { importView.open(f) } }
                            else if (k === "url") { dv.view = "import"; importView.open("") }
                            else { dv.kind = "modpack"; dv.source = "ftbapp"; search.input.forceActiveFocus() }
                        }
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: startGrid.compact ? 10 : 16; anchors.rightMargin: startGrid.compact ? 10 : 16; spacing: startGrid.compact ? 10 : 14
                            Rectangle { readonly property real sz: startGrid.compact ? 30 : 44
                                Layout.preferredWidth: sz; Layout.preferredHeight: sz; radius: startGrid.compact ? 8 : 12; color: theme.tint(theme.accent, 0.26)
                                Icon { anchors.centerIn: parent; name: modelData[0]; size: startGrid.compact ? 16 : 22; color: theme.ink } }
                            Column { Layout.fillWidth: true; spacing: 2
                                Text { width: parent.width; text: modelData[1]; color: theme.ink; font.family: theme.ui; font.pixelSize: startGrid.compact ? 13 : 15; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                Text { visible: !startGrid.compact; width: parent.width; text: modelData[2]; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight } }
                        }
                        MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.go() }
                        onActiveFocusChanged: if (activeFocus) dv.reveal(this)
                        Keys.onPressed: (e) => {
                            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { go(); e.accepted = true }
                            else if (e.key === Qt.Key_Right) { nextItemInFocusChain(true).forceActiveFocus(); e.accepted = true }
                            else if (e.key === Qt.Key_Left) { nextItemInFocusChain(false).forceActiveFocus(); e.accepted = true }
                            else if (e.key === Qt.Key_Down) { search.input.forceActiveFocus(); e.accepted = true }
                        }
                    }
                }
            }

            Eyebrow { text: "Browse"; Layout.topMargin: 10 }
            Field {
                id: search
                Layout.fillWidth: true
                Layout.maximumWidth: 720
                implicitHeight: 48
                icon: "search"
                placeholder: "Search " + dv.kindLabel[dv.kind].toLowerCase() + " on " + dv.sourceLabel[dv.source]
                onEdited: debounce.restart()
                onAccepted: { debounce.stop(); dv.query = text; dv.refresh(); dv.focusCard(0) }
                Keys.onDownPressed: (e) => { if (dv.backend.results.length) dv.focusCard(0); e.accepted = true }
            }
            Seg { id: kindSeg; options: dv.kinds; value: dv.kind; onPicked: (v) => dv.kind = v }
            Flow {
                Layout.fillWidth: true
                spacing: 10
                Text { text: "Source"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; height: 32; verticalAlignment: Text.AlignVCenter }
                Seg { options: dv.sources; value: dv.source; onPicked: (v) => dv.source = v }
            }

            // installing-into banner for resources
            Rectangle {
                Layout.fillWidth: true
                visible: dv.kind !== "modpack"
                implicitHeight: 54
                radius: 14
                color: theme.mix(theme.tint(theme.accent, 0.1), theme.glass, 0.5)
                border.color: theme.tint(theme.accent, 0.3)
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 12
                    Icon { name: "box"; size: 18; color: theme.ink2 }
                    Text { text: "Installing into"; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13 }
                    Select {
                        Layout.preferredWidth: 300
                        options: bridge.instances.slice().sort((a, b) => (b.lastLaunch || 0) - (a.lastLaunch || 0)).map(i => [i.id, i.name, i.loader + " " + i.mcVersion])
                        value: dv.target
                        onPicked: (v) => app.discoverTarget = v
                    }
                    Text {
                        Layout.fillWidth: true
                        text: dv.kind === "mod" ? "Filtered to " + (dv.targetInst ? dv.targetInst.loader + " " + dv.targetInst.mcVersion : "its loader") + ". Loosen the filters to see more."
                            : dv.kind === "shaderpack" ? "Shaders need Iris or OptiFine in that instance." : "Works with any instance."
                        color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight
                    }
                }
            }

            // filters
            Flow {
                Layout.fillWidth: true
                visible: !dv.external
                spacing: 8
                Select {
                    height: 34
                    options: dv.mcOpts
                    value: dv.fMc
                    visible: dv.kind !== "shaderpack"
                    onPicked: (v) => dv.fMc = v
                }
                Select {
                    height: 34
                    visible: dv.kind === "mod" || dv.kind === "modpack"
                    options: dv.loaderOpts
                    value: dv.fLoader
                    onPicked: (v) => dv.fLoader = v
                }
                Select {
                    height: 34
                    visible: dv.cats.length > 0
                    options: [["", "Any category"]].concat(dv.cats.map(c => [c.id, c.name]))
                    value: dv.fCat
                    onPicked: (v) => dv.fCat = v
                }
                Select {
                    height: 34
                    visible: dv.kind === "mod"
                    options: [["", "Client or server"], ["client", "Client side"], ["server", "Server side"]]
                    value: dv.fSide
                    onPicked: (v) => dv.fSide = v
                }
                Rectangle {
                    visible: dv.source === "modrinth"
                    height: 34; width: osl.implicitWidth + 28; radius: 17
                    color: dv.fOpen ? theme.ink : (om.containsMouse ? theme.fillHi : theme.fill)
                    activeFocusOnTab: true
                    border.width: activeFocus ? 2 : 0; border.color: theme.accent
                    Text { id: osl; anchors.centerIn: parent; text: "Open source"; color: dv.fOpen ? theme.inkContrast : theme.ink; font.family: theme.ui; font.pixelSize: 13; font.weight: Font.Medium }
                    MouseArea { id: om; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: dv.fOpen = !dv.fOpen }
                    Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { dv.fOpen = !dv.fOpen; e.accepted = true } }
                }
                Btn { small: true; kind: "ghost"; visible: dv.filtersOn; text: "Clear"; onClicked: { dv.fMc = ""; dv.fLoader = ""; dv.fCat = ""; dv.fSide = ""; dv.fOpen = false } }
                Select {
                    height: 34
                    options: catalog.sortMethods(dv.source).map(m => [m.index, m.label.replace(/^Sort by /, "")])
                    value: dv.sort
                    onPicked: (v) => dv.sort = v
                }
            }
            Flow {
                Layout.fillWidth: true
                visible: dv.external
                spacing: 8
                Select {
                    height: 34
                    options: catalog.sources.sortMethods(dv.source).map(m => [m.index, m.label])
                    value: dv.sort
                    visible: dv.source !== "ftbapp"
                    onPicked: (v) => dv.sort = v
                }
                Text { visible: dv.source === "ftb" || dv.source === "technic"; height: 34; verticalAlignment: Text.AlignVCenter; text: "This list loads pack by pack and can take a moment."; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
                Text { visible: dv.source === "ftbapp"; height: 34; verticalAlignment: Text.AlignVCenter; text: "Packs found in your FTB App install, imported as new instances."; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
            }

            // featured
            Rectangle {
                id: feature
                readonly property var r: dv.backend.results.length ? dv.backend.results[0] : null
                Layout.fillWidth: true
                Layout.preferredHeight: 240
                visible: !dv.external && dv.kind === "modpack" && !dv.query && !dv.filtersOn && !!r && !dv.backend.loading
                radius: 18
                color: "transparent"
                activeFocusOnTab: true
                onActiveFocusChanged: if (activeFocus) dv.reveal(this)
                Rounded {
                    anchors.fill: parent; radius: 18
                    CoverArt { anchors.fill: parent; hero: true; r: feature.r; scene: feature.r ? dv.sceneFor(feature.r) : null; sceneCols: 96 }
                    Rectangle { anchors.fill: parent; gradient: Gradient { orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Qt.rgba(5/255, 7/255, 12/255, 0.85) } GradientStop { position: 0.6; color: Qt.rgba(5/255, 7/255, 12/255, 0.2) } GradientStop { position: 1; color: "transparent" } } }
                }
                Rectangle { anchors.fill: parent; anchors.margins: -5; radius: 22; color: "transparent"; border.width: 3; border.color: theme.accent; visible: feature.activeFocus }
                RowLayout {
                    anchors.fill: parent; anchors.margins: 28; spacing: 22
                    Image { Layout.preferredWidth: 96; Layout.preferredHeight: 96; source: feature.r && feature.r.coverUrl ? feature.r.iconUrl : ""; sourceSize: Qt.size(192, 192); visible: status === Image.Ready; fillMode: Image.PreserveAspectFit }
                    Column {
                        Layout.fillWidth: true
                        spacing: 8
                        Text { text: "Top on " + dv.sourceLabel[dv.source]; color: theme.ink2; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.8; font.capitalization: Font.AllUppercase }
                        Text { width: parent.width; text: feature.r ? feature.r.name : ""; color: theme.ink; font.family: theme.display; font.weight: Font.Light; font.pixelSize: 34; elide: Text.ElideRight }
                        Text { width: Math.min(parent.width, 560); text: feature.r ? feature.r.description : ""; color: theme.ink2; font.family: theme.ui; font.pixelSize: 14; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                        Row { spacing: 10; topPadding: 6
                            Btn { small: true; kind: "play"; icon: "dl"; text: "Install"; onClicked: dv.installPackFlow(feature.r, -1) }
                            Btn { small: true; text: "Details"; onClicked: dv.openItem(feature.r, 0) } }
                    }
                }
                MouseArea { anchors.fill: parent; z: -1; cursorShape: Qt.PointingHandCursor; onClicked: dv.openItem(feature.r, 0) }
                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { dv.openItem(feature.r, 0); e.accepted = true }
                    else if (e.key === Qt.Key_Down) { dv.focusCard(0); e.accepted = true }
                    else if (e.key === Qt.Key_Up) { search.input.forceActiveFocus(); e.accepted = true }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 6
                Text {
                    text: dv.kind === "modpack" ? dv.kindLabel[dv.kind] : dv.kindLabel[dv.kind] + " for " + (dv.targetInst ? dv.targetInst.name : "your instance")
                    color: theme.ink; font.family: theme.display; font.pixelSize: 22
                }
                Item { Layout.fillWidth: true }
                Text { text: dv.backend.loading ? "Searching…" : dv.backend.error ? dv.backend.error : dv.backend.results.length + (dv.backend.hasMore ? "+" : "") + " results"; color: dv.backend.error ? theme.danger : theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
            }

            GridLayout {
                id: grid
                readonly property bool rows: dv.kind === "mod" || dv.kind === "datapack"
                Layout.fillWidth: true
                columns: rows ? Math.max(1, Math.floor(width / 420)) : Math.max(1, Math.floor(width / 280))
                columnSpacing: 14; rowSpacing: 14
                Repeater {
                    id: rep
                    model: dv.backend.results
                    delegate: Loader {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: grid.rows ? 96 : 268
                        sourceComponent: grid.rows ? rowCard : packCard
                        property var r: modelData
                        property int idx: index
                    }
                }
            }
            Text { visible: !dv.backend.loading && dv.backend.results.length === 0 && !dv.backend.error; text: dv.query ? "Nothing matches \"" + dv.query + "\". Try fewer words, other filters or another source." : dv.external ? "Nothing to show yet." : "Nothing here yet."; color: theme.ink2; font.family: theme.ui; font.pixelSize: 14 }
            Btn { visible: dv.backend.hasMore && !dv.backend.loading; Layout.alignment: Qt.AlignHCenter; small: true; text: "Load more"; onClicked: dv.backend.loadMore() }
        }
    }

    Component {
        id: packCard
        Rectangle {
            id: pc
            readonly property var r: parent ? parent.r : null
            readonly property int idx: parent ? parent.idx : 0
            radius: 16
            color: cm.containsMouse ? Qt.rgba(30/255, 36/255, 52/255, 0.75) : theme.glass
            border.color: activeFocus ? theme.accent : theme.line
            border.width: activeFocus ? 2 : 1
            activeFocusOnTab: true
            onActiveFocusChanged: if (activeFocus) dv.reveal(this)
            Rounded {
                id: art
                x: 1; y: 1; width: parent.width - 2; height: 150; radius: 15
                CoverArt { anchors.fill: parent; r: pc.r; scene: pc.r ? dv.sceneFor(pc.r) : null }
                Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.12) }
            }
            Rounded {
                x: 14; y: 150 - 36
                width: 56; height: 56; radius: 12
                visible: !!pc.r && !!pc.r.iconUrl && !!pc.r.coverThumb
                Rectangle { anchors.fill: parent; color: "#141924" }
                Image { anchors.fill: parent; source: pc.r ? pc.r.iconUrl : ""; sourceSize: Qt.size(112, 112); asynchronous: true; fillMode: Image.PreserveAspectCrop }
            }
            Rectangle {
                x: parent.width - width - 10; y: 10; height: 22; width: st.implicitWidth + 16; radius: 11; color: Qt.rgba(0, 0, 0, 0.5)
                Text { id: st; anchors.centerIn: parent; text: pc.r ? (dv.sourceLabel[pc.r.provider] || pc.r.provider) : ""; color: "white"; font.family: theme.ui; font.pixelSize: 11; font.weight: Font.DemiBold }
            }
            Rectangle {
                visible: dv.isInstalled(pc.r)
                x: 10; y: 10; height: 22; width: it.implicitWidth + 16; radius: 11; color: theme.tint(theme.ok, 0.85)
                Text { id: it; anchors.centerIn: parent; text: "Installed"; color: "white"; font.family: theme.ui; font.pixelSize: 11; font.weight: Font.DemiBold }
            }
            Column {
                x: 14; y: 158 + (pc.r && pc.r.iconUrl && pc.r.coverThumb ? 16 : 0); width: parent.width - 28
                spacing: 4
                Text { width: parent.width; text: pc.r ? pc.r.name : ""; color: theme.ink; font.family: theme.ui; font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideRight }
                Text { width: parent.width; text: pc.r ? pc.r.description : ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; wrapMode: Text.WordWrap; maximumLineCount: pc.r && pc.r.iconUrl && pc.r.coverThumb ? 2 : 3; elide: Text.ElideRight; lineHeight: 1.2 }
                Text { width: parent.width; text: pc.r ? (pc.r.author ? "by " + pc.r.author : "") + (pc.r.downloads ? "  ·  " + dv.fmtDl(pc.r.downloads) + " downloads" : "") : ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 11; elide: Text.ElideRight }
            }
            MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { pc.forceActiveFocus(); dv.openItem(pc.r, pc.idx) } }
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { dv.openItem(pc.r, pc.idx); e.accepted = true }
                else if (e.key === Qt.Key_I) { dv.quickInstall(pc.r); e.accepted = true }
                else e.accepted = dv.cardKeys(e, pc.idx)
            }
        }
    }
    Component {
        id: rowCard
        Rectangle {
            id: rc
            readonly property var r: parent ? parent.r : null
            readonly property int idx: parent ? parent.idx : 0
            readonly property bool have: dv.isInstalled(r)
            radius: 14
            color: rm.containsMouse ? Qt.rgba(30/255, 36/255, 52/255, 0.75) : theme.glass
            border.color: activeFocus ? theme.accent : theme.line
            border.width: activeFocus ? 2 : 1
            activeFocusOnTab: true
            onActiveFocusChanged: if (activeFocus) dv.reveal(this)
            RowLayout {
                anchors.fill: parent; anchors.margins: 14; spacing: 14
                Rounded {
                    Layout.preferredWidth: 64; Layout.preferredHeight: 64; radius: 12
                    Rectangle { anchors.fill: parent; color: Qt.hsla((dv.hash(rc.r ? rc.r.name : "") % 360) / 360, 0.32, 0.17, 1)
                        Text { anchors.centerIn: parent; text: rc.r ? rc.r.name.charAt(0) : ""; color: Qt.hsla((dv.hash(rc.r ? rc.r.name : "") % 360) / 360, 0.6, 0.65, 1); font.family: theme.pixel; font.pixelSize: 24 } }
                    Image { anchors.fill: parent; source: rc.r ? rc.r.iconUrl : ""; sourceSize: Qt.size(128, 128); asynchronous: true; visible: status === Image.Ready }
                }
                Column {
                    Layout.fillWidth: true; spacing: 3
                    Text { width: parent.width; text: rc.r ? rc.r.name : ""; color: theme.ink; font.family: theme.ui; font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideRight }
                    Text { width: parent.width; text: rc.r ? rc.r.description : ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight }
                    Text { width: parent.width; text: rc.r ? "by " + rc.r.author + "  ·  " + (dv.sourceLabel[rc.r.provider] || rc.r.provider) : ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 11; elide: Text.ElideRight }
                }
                Chip { visible: rc.have; text: "Installed"; tone: "live"; icon: "check" }
                Btn { visible: !rc.have; small: true; kind: "round"; icon: "dl"; onClicked: dv.quickInstall(rc.r) }
            }
            MouseArea { id: rm; anchors.fill: parent; z: -1; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { rc.forceActiveFocus(); dv.openItem(rc.r, rc.idx) } }
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { dv.openItem(rc.r, rc.idx); e.accepted = true }
                else if (e.key === Qt.Key_I) { if (!rc.have) dv.quickInstall(rc.r); e.accepted = true }
                else e.accepted = dv.cardKeys(e, rc.idx)
            }
        }
    }

    // =============== create / import ===============
    CreateInstance { id: createView; anchors.fill: parent; visible: dv.view === "create"; onClosed: { dv.view = "browse"; dv.takeFocus() } }
    CreateImport { id: importView; anchors.fill: parent; visible: dv.view === "import"; onClosed: { dv.view = "browse"; dv.takeFocus() } }

    // =============== project detail ===============
    ProjectDetail {
        id: detailView
        anchors.fill: parent
        visible: !!dv.detail && dv.view === "browse"
        project: dv.detail
        backend: dv.backend
        target: dv.target
        installedKeys: dv.installed
        scene: dv.detail ? dv.sceneFor(dv.detail) : null
        onInstallPack: (verIdx, verName) => dv.installPackFlow(dv.detail, verIdx, verName)
        onClosed: { dv.detail = null; Qt.callLater(function () { dv.focusCard(dv.lastIdx); if (!rep.itemAt(dv.lastIdx)) search.input.forceActiveFocus() }) }
    }

    CreateSheet { id: sheet }
    CreateAtlOptional { id: atlOpt }

    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Escape && dv.detail) { detailView.closed(); e.accepted = true }
        else if (e.key === Qt.Key_Escape && dv.view !== "browse") { dv.view = "browse"; takeFocus(); e.accepted = true }
        else if (e.key === Qt.Key_Slash && dv.view === "browse" && !dv.detail) { search.input.forceActiveFocus(); e.accepted = true }
    }

    component Eyebrow: Text { color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.8; font.capitalization: Font.AllUppercase }
}
