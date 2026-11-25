import QtQuick
import QtQuick.Layouts

// The instance's version: managed modpack, and every component (Minecraft, loader, LWJGL, libraries, ...).
ColumnLayout {
    id: p
    property string instId: ""
    spacing: 14
    readonly property var inst: app.instById(instId)
    readonly property var upd: inst ? app.updates[inst.id] : null
    property var comps: []
    readonly property bool hasLoader: comps.some(c => c.loader)
    function takeFocus() { (comps.length ? list : loaderBtn).forceActiveFocus() }
    function reload() { comps = instId ? hubApi.components(instId) : [] }
    onInstIdChanged: reload()
    Component.onCompleted: { reload(); if (inst && inst.managed) catalog.checkPackUpdate(instId) }
    Connections { target: bridge; function onInstancesChanged() { p.reload() } }
    Connections { target: hubApi
        function onComponentsChanged(id) { if (id === p.instId) p.reload() }
        function onVersionsLoaded(id, uid, versions) { if (id === p.instId && uid === p.verUid) p.gotVersions(versions) }
        function onMessage(text, error) { app.showToast(text, error) } }

    // ------------------------------------------------------------------ action list sheet (rows, loaders, add)
    ListModel { id: acts }
    property string actMode: ""
    property var actCtx: null
    function openActions(mode, title, sub, entries, ctx, ret) {
        actMode = mode; actCtx = ctx
        acts.clear(); entries.forEach(e => acts.append({ key: e.key, label: e.label, sub: e.sub || "", danger: !!e.danger }))
        listSheet.title = title; listSheet.subtitle = sub || ""
        listSheet.returnFocus = ret || null
        listSheet.cardMaxHeight = Math.min(560, 150 + entries.length * 52)
        listSheet.show(actList); actList.currentIndex = 0
    }
    function runAct(key) {
        const mode = actMode, c = actCtx
        listSheet.close()
        if (mode === "row") rowAction(key, c)
        else if (mode === "loader") pickVersion(key, acts.count ? loaderName(key) : key, true)
        else if (mode === "add") addAction(key)
    }
    function loaderName(uid) { const l = hubApi.loaderChoices(instId).filter(x => x.uid === uid)[0]; return l ? l.name : uid }

    HubSheet {
        id: listSheet
        returnFocus: loaderBtn
        ListView {
            id: actList
            anchors.fill: parent
            model: acts
            clip: true
            keyNavigationEnabled: true
            activeFocusOnTab: true
            boundsBehavior: Flickable.StopAtBounds
            Keys.onPressed: (e) => { if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && currentIndex >= 0) { p.runAct(acts.get(currentIndex).key); e.accepted = true } }
            delegate: Rectangle {
                required property int index
                required property string key
                required property string label
                required property string sub
                required property bool danger
                width: actList.width; height: 48; radius: 10
                color: actList.currentIndex === index ? theme.tint(theme.accent, 0.22) : am.containsMouse ? theme.hover : "transparent"
                Column {
                    anchors.verticalCenter: parent.verticalCenter; x: 14; width: parent.width - 28
                    Text { width: parent.width; text: label; color: danger ? theme.danger : theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium; elide: Text.ElideRight }
                    Text { visible: sub.length > 0; width: parent.width; text: sub; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight }
                }
                MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { actList.currentIndex = index; p.runAct(key) } }
            }
        }
    }

    // ------------------------------------------------------------------ version picker
    property string verUid: ""
    property string verName: ""
    property bool verInstallLoader: false
    property bool verLoading: false
    property var allVers: []
    ListModel { id: vers }
    function pickVersion(uid, name, installLoader) {
        verUid = uid; verName = name; verInstallLoader = !!installLoader
        verLoading = true; allVers = []; vers.clear(); verFilter.text = ""
        verSheet.returnFocus = list
        verSheet.show(verFilter)
        hubApi.loadVersions(instId, uid)
    }
    function gotVersions(v) { allVers = v; verLoading = false; filterVers() }
    property bool releasesOnly: true
    function filterVers() {
        vers.clear()
        const q = verFilter.text.trim().toLowerCase()
        const mc = verUid === "net.minecraft"
        let n = 0
        for (const v of allVers) {
            if (mc && releasesOnly && v.type !== "release") continue
            if (q && v.version.toLowerCase().indexOf(q) < 0) continue
            vers.append({ version: v.version, type: v.type || "", recommended: !!v.recommended, current: !!v.current, date: v.date || "" })
            if (++n >= 600) break
        }
        verList.currentIndex = Math.max(0, (() => { for (let i = 0; i < vers.count; i++) if (vers.get(i).current) return i; return 0 })())
    }
    function applyVersion(ver) {
        verSheet.close()
        if (verInstallLoader) {
            // swapping loaders: drop the old one(s) first, like the classic page
            comps.filter(c => c.loader && c.uid !== verUid).forEach(c => hubApi.removeComponent(instId, c.uid))
        }
        const ok = hubApi.setComponentVersion(instId, verUid, ver)
        app.showToast(ok ? verName + " set to " + ver : "Couldn't change " + verName, !ok)
    }
    HubSheet {
        id: verSheet
        title: (verInstallLoader ? "Install " : "Change ") + verName
        subtitle: verUid === "net.minecraft" ? "Changing Minecraft can break mods built for the old version." : (verInstallLoader ? "Versions that match this instance's Minecraft." : "")
        cardMaxHeight: 640
        ColumnLayout {
            anchors.fill: parent
            spacing: 10
            RowLayout {
                spacing: 10
                Field { id: verFilter; Layout.preferredWidth: 240; icon: "search"; placeholder: "Filter versions"; onEdited: p.filterVers(); KeyNavigation.down: verList }
                Seg { visible: p.verUid === "net.minecraft"; options: [["rel", "Releases"], ["all", "Everything"]]; value: p.releasesOnly ? "rel" : "all"; onPicked: (v) => { p.releasesOnly = v === "rel"; p.filterVers() } }
            }
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                radius: 12; color: Qt.rgba(1, 1, 1, 0.04); border.color: theme.line; clip: true
                Text { anchors.centerIn: parent; visible: vers.count === 0; text: p.verLoading ? "Loading versions…" : "No versions found."; color: theme.ink3; font.family: theme.ui; font.pixelSize: 14 }
                ListView {
                    id: verList
                    anchors.fill: parent
                    model: vers
                    clip: true
                    keyNavigationEnabled: true
                    activeFocusOnTab: true
                    boundsBehavior: Flickable.StopAtBounds
                    Keys.onPressed: (e) => { if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && currentIndex >= 0) { p.applyVersion(vers.get(currentIndex).version); e.accepted = true } }
                    delegate: Rectangle {
                        required property int index
                        required property string version
                        required property string type
                        required property bool recommended
                        required property bool current
                        required property string date
                        width: verList.width; height: 42
                        color: verList.currentIndex === index ? theme.tint(theme.accent, 0.2) : vm.containsMouse ? theme.hover : "transparent"
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 10
                            Text { Layout.fillWidth: true; text: version; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; elide: Text.ElideRight }
                            Chip { visible: recommended; text: "Recommended"; tone: "acc" }
                            Chip { visible: type.length > 0 && type !== "release"; text: type }
                            Text { visible: date.length >= 10; text: date.substring(0, 10); color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
                            Icon { visible: current; name: "check"; size: 16; color: theme.ok }
                        }
                        MouseArea { id: vm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { verList.currentIndex = index; p.applyVersion(version) } }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                Btn { small: true; text: "Cancel"; onClicked: verSheet.close() }
            }
        }
    }

    // ------------------------------------------------------------------ actions
    function rowAction(key, c) {
        if (key === "version") pickVersion(c.uid, c.name, false)
        else if (key === "up") hubApi.moveComponent(instId, c.uid, -1)
        else if (key === "down") hubApi.moveComponent(instId, c.uid, 1)
        else if (key === "customize") { const ok = hubApi.customizeComponent(instId, c.uid); if (ok) app.showToast(c.name + " is now editable", false) }
        else if (key === "revert") app.confirm("Revert " + c.name + "?", "Your changes to this component are discarded and the stock version comes back.", "Revert", true, () => hubApi.revertComponent(instId, c.uid))
        else if (key === "edit") hubApi.editComponent(instId, c.uid)
        else if (key === "toggle") hubApi.setComponentEnabled(instId, c.uid, !c.enabled)
        else if (key === "remove") app.confirm("Remove " + c.name + "?", c.loader ? "The instance goes back to vanilla unless you install another loader." : "It's taken out of this instance's component list.", "Remove", true, () => hubApi.removeComponent(instId, c.uid))
    }
    function openRow(i) {
        const c = comps[i]
        if (!c) return
        const e = []
        if (c.changeable) e.push({ key: "version", label: "Change version…", sub: "Now " + (c.version || "unknown") })
        if (c.moveable && i > 0) e.push({ key: "up", label: "Move up" })
        if (c.moveable && i < comps.length - 1) e.push({ key: "down", label: "Move down" })
        if (c.customizable) e.push({ key: "customize", label: "Customize", sub: "Make an editable copy of this component" })
        if (c.custom && c.editable !== false) e.push({ key: "edit", label: "Edit JSON", sub: "Opens the file in your editor" })
        if (c.revertible) e.push({ key: "revert", label: "Revert to stock", danger: true })
        if (c.canDisable) e.push({ key: "toggle", label: c.enabled ? "Disable" : "Enable" })
        if (c.removable) e.push({ key: "remove", label: c.loader ? "Remove loader" : "Remove", danger: true })
        if (!e.length) { app.showToast(c.name + " can't be changed", false); return }
        openActions("row", c.name, c.problems && c.problems.length ? c.problems.join("\n") : "Version " + (c.version || "unknown"), e, c, list)
    }
    function openLoaderPicker() {
        const ch = hubApi.loaderChoices(instId)
        openActions("loader", hasLoader ? "Change loader" : "Install a loader", "Pick a mod loader. Orbital installs the version that fits this Minecraft.",
                    ch.map(x => ({ key: x.uid, label: x.name })), null, loaderBtn)
    }
    function openAdd() {
        openActions("add", "Add to this instance", "", [
            { key: "jarmod", label: "Jar mods…", sub: "Zips or jars patched into minecraft.jar" },
            { key: "replacejar", label: "Replace minecraft.jar…" },
            { key: "agents", label: "Java agents…" },
            { key: "components", label: "Component files (.json)…" },
            { key: "empty", label: "Empty component…", sub: "Start a custom component from nothing" }
        ], null, addBtn)
    }
    function addAction(key) {
        if (key === "empty") app.prompt("New component", "Identifier (for example custom.mypatch)", "", "Next", (uid) => {
            if (!uid) return
            app.prompt("Component name", "Shown in the list", uid, "Add", (name) => { if (hubApi.addEmptyComponent(instId, uid, name)) app.showToast("Component added", false) })
        })
        else hubApi.addFiles(instId, key)
    }

    // ------------------------------------------------------------------ modpack
    ListModel { id: packVers }
    function openPackVersions() {
        if (!upd || !upd.versions) { app.showToast("Still loading the pack's versions", false); return }
        packVers.clear()
        upd.versions.forEach(v => packVers.append({ idx: v.index, name: v.name || v.number, type: v.type || "", date: v.date || "", mc: (v.mcVersions || []).join(", "), downloadable: v.downloadable !== false,
                                                    current: (inst.packVersion && (v.name === inst.packVersion || v.number === inst.packVersion)) }))
        packSheet.show(packList)
        packList.currentIndex = 0
    }
    function installPack(idx, name, current) {
        packSheet.close()
        app.confirm((current ? "Reinstall " : "Switch to ") + name + "?", "Orbital keeps your worlds, screenshots and options. Mods you added yourself may need to be added again.", current ? "Reinstall" : "Switch", false, () => catalog.updatePackTo(instId, idx))
    }
    HubSheet {
        id: packSheet
        title: "Modpack versions"
        subtitle: inst ? (inst.packName || inst.name) + " is on " + (inst.packVersion || "an unknown version") : ""
        cardMaxHeight: 620
        returnFocus: packBtn
        ColumnLayout {
            anchors.fill: parent
            spacing: 10
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                radius: 12; color: Qt.rgba(1, 1, 1, 0.04); border.color: theme.line; clip: true
                ListView {
                    id: packList
                    anchors.fill: parent
                    model: packVers
                    clip: true
                    keyNavigationEnabled: true
                    activeFocusOnTab: true
                    boundsBehavior: Flickable.StopAtBounds
                    Keys.onPressed: (e) => { if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && currentIndex >= 0) { const v = packVers.get(currentIndex); if (v.downloadable) p.installPack(v.idx, v.name, v.current); e.accepted = true } }
                    delegate: Rectangle {
                        required property int index
                        required property int idx
                        required property string name
                        required property string type
                        required property string date
                        required property string mc
                        required property bool downloadable
                        required property bool current
                        width: packList.width; height: 52
                        opacity: downloadable ? 1 : 0.5
                        color: packList.currentIndex === index ? theme.tint(theme.accent, 0.2) : pm.containsMouse ? theme.hover : "transparent"
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 10
                            Column {
                                Layout.fillWidth: true
                                Text { width: parent.width; text: name; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium; elide: Text.ElideRight }
                                Text { width: parent.width; text: [mc ? "Minecraft " + mc : "", date ? date.substring(0, 10) : "", downloadable ? "" : "downloads disabled by the author"].filter(x => x).join("  ·  "); color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight }
                            }
                            Chip { visible: index === 0; text: "Latest"; tone: "acc" }
                            Chip { visible: type.length > 0 && type !== "release"; text: type }
                            Chip { visible: current; text: "Installed"; tone: "live" }
                        }
                        MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { packList.currentIndex = index; if (downloadable) p.installPack(idx, name, current) } }
                    }
                }
            }
            RowLayout { Layout.fillWidth: true; Item { Layout.fillWidth: true } Btn { small: true; text: "Close"; onClicked: packSheet.close() } }
        }
    }

    // ------------------------------------------------------------------ page
    Rectangle {
        Layout.fillWidth: true
        visible: !!p.inst && p.inst.managed
        implicitHeight: mp.implicitHeight + 28
        radius: 14
        color: p.upd && p.upd.available ? theme.mix(theme.tint(theme.accent, 0.1), theme.glass, 0.5) : theme.glass
        border.color: p.upd && p.upd.available ? theme.tint(theme.accent, 0.35) : theme.line
        ColumnLayout {
            id: mp
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: 14
            anchors.leftMargin: 16; anchors.rightMargin: 16
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Column {
                    Layout.fillWidth: true
                    spacing: 3
                    Text { text: !p.upd ? "Checking for modpack updates…" : p.upd.available ? (p.inst.packName || p.inst.name) + " " + p.upd.latest + " is out" : "You're on the latest version"
                           color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.DemiBold }
                    Text { text: (p.inst.packType === "flame" ? "CurseForge" : p.inst.packType === "modrinth" ? "Modrinth" : p.inst.packType) + " · installed " + (p.inst.packVersion || "?")
                                 + (p.upd && p.upd.behind > 1 ? " · " + p.upd.behind + " versions behind" : "")
                           color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
                }
                Btn { id: updBtn; small: true; kind: "play"; icon: "arrowup"; text: "Update"; visible: !!p.upd && p.upd.available
                      onClicked: p.installPack(0, p.upd.latest, false)
                      KeyNavigation.right: packBtn }
                Btn { id: packBtn; small: true; icon: "swap"; text: "Pick a version…"; enabled: !!p.upd && !!p.upd.versions; onClicked: p.openPackVersions(); KeyNavigation.left: updBtn }
            }
            Text {
                Layout.fillWidth: true
                visible: !!p.upd && p.upd.available && !!p.upd.changelog
                text: p.upd && p.upd.changelog ? p.upd.changelog : ""
                textFormat: Text.MarkdownText
                color: theme.ink2; font.family: theme.ui; font.pixelSize: 13
                wrapMode: Text.WordWrap
                maximumLineCount: 12
                elide: Text.ElideRight
                onLinkActivated: (l) => bridge.openUrl(l)
            }
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: 10
        Btn { id: loaderBtn; small: true; icon: "puzzle"; text: p.hasLoader ? "Change loader" : "Install a loader"; onClicked: p.openLoaderPicker() }
        Btn { id: addBtn; small: true; icon: "plus"; text: "Add to instance"; onClicked: p.openAdd() }
        Btn { small: true; icon: "dl"; text: "Download files"; onClicked: hubApi.downloadAll(p.instId) }
        Btn { small: true; icon: "refresh"; text: "Reload"; onClicked: { const e = hubApi.reloadComponents(p.instId); app.showToast(e ? e : "Reloaded", !!e) } }
        Btn { small: true; icon: "folder"; text: "Open patches"; onClicked: bridge.openFolder(p.instId, "patches") }
    }

    Panel {
        Layout.fillWidth: true
        ListView {
            id: list
            width: parent.width
            height: contentHeight
            interactive: false
            model: p.comps
            keyNavigationEnabled: true
            activeFocusOnTab: true
            onActiveFocusChanged: if (activeFocus && currentIndex < 0) currentIndex = 0
            Keys.onPressed: (e) => { if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && currentIndex >= 0) { p.openRow(currentIndex); e.accepted = true } }
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                width: list.width
                height: 58
                Rectangle { anchors.fill: parent; color: list.currentIndex === index && list.activeFocus ? theme.tint(theme.accent, 0.16) : cm.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent" }
                Rectangle { visible: index > 0; width: parent.width; height: 1; color: theme.line }
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 14
                    spacing: 12
                    Rectangle { Layout.preferredWidth: 8; Layout.preferredHeight: 8; radius: 4
                                color: modelData.severity === "error" ? theme.danger : modelData.severity === "warning" ? "#ffb454" : modelData.important || modelData.loader ? theme.accent : Qt.rgba(1, 1, 1, 0.3) }
                    Column {
                        Layout.fillWidth: true
                        spacing: 2
                        Text { width: parent.width; text: modelData.name; color: modelData.enabled ? theme.ink : theme.ink3; font.family: theme.ui; font.pixelSize: 14; font.weight: modelData.important || modelData.loader ? Font.DemiBold : Font.Normal; elide: Text.ElideRight }
                        Text { visible: modelData.problems.length > 0; width: parent.width; text: modelData.problems.join("  ·  "); color: modelData.severity === "error" ? theme.danger : theme.ink2; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight }
                    }
                    Chip { visible: modelData.custom; text: "custom" }
                    Chip { visible: !modelData.enabled; text: "off" }
                    Text { text: modelData.version; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13; font.features: { "tnum": 1 } }
                    IconButton { icon: "edit"; size: 30; tip: "Change version"; visible: modelData.changeable && cm.containsMouse; onClicked: p.pickVersion(modelData.uid, modelData.name, false) }
                    IconButton { icon: "more"; size: 30; tip: "More"; visible: cm.containsMouse; onClicked: p.openRow(row.index) }
                }
                MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; z: -1
                            onClicked: { list.currentIndex = row.index; list.forceActiveFocus() }
                            onDoubleClicked: p.openRow(row.index) }
            }
        }
    }
    Text {
        Layout.fillWidth: true
        text: "Enter on a component opens its actions: change version, move, customize, remove."
        color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; wrapMode: Text.WordWrap
    }
}
