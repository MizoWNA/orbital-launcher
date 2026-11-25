import QtQuick
import QtQuick.Layouts

// Saves of one instance: play, rename, copy, back up, export, delete, add.
ColumnLayout {
    id: p
    property string instId: ""
    property var worlds: []
    spacing: 14
    function reload() { worlds = instId ? bridge.worlds(instId) : [] }
    function takeFocus() { if (worlds.length) list.forceActiveFocus(); else addBtn.forceActiveFocus() }
    onInstIdChanged: reload()
    Component.onCompleted: reload()
    Connections { target: bridge; function onWorldsChanged(id) { if (id === p.instId) p.reload() } }
    Connections { target: hubApi
        function onWorldsChanged(id) { if (id === p.instId) p.reload() }
        function onMessage(text, error) { app.showToast(text, error) } }

    function openActions(i) {
        const w = worlds[i]
        if (!w) return
        const canPlay = hubApi.quickPlaySingleplayer(instId)
        acts.openWith(w.name, [w.gameMode, w.seed ? "Seed " + w.seed : "", w.size, w.lastPlayed ? "Played " + bridge.formatRelative(w.lastPlayed) : ""].filter(x => x).join("  ·  "), [
            { key: "play", label: "Play this world", sub: canPlay ? "Launches straight into it" : "Needs a Minecraft version with quick play (1.20+)" },
            { key: "rename", label: "Rename…" },
            { key: "copy", label: "Make a copy…" },
            { key: "backup", label: "Back up", sub: "Zips it into this instance's world-backups folder" },
            { key: "export", label: "Export as zip…" },
            { key: "seed", label: "Copy seed", sub: w.seed || "" },
            { key: "icon", label: "Reset icon" },
            { key: "folder", label: "Open folder" },
            { key: "delete", label: "Delete…", danger: true }
        ].filter(e => e.key !== "seed" || w.seed), w, list)
    }
    function doAction(key, w) {
        if (key === "play") { if (hubApi.quickPlaySingleplayer(instId)) bridge.launchToWorld(instId, w.folder); else app.showToast("This Minecraft version can't join a world directly. Launch normally and pick it in-game.", true) }
        else if (key === "rename") app.prompt("Rename world", "New name for " + w.name, w.name, "Rename", (v) => { if (v) app.showToast(hubApi.renameWorld(instId, w.folder, v) ? "Renamed" : "Couldn't rename it", false) })
        else if (key === "copy") app.prompt("Copy world", "Name for the copy", w.name + " copy", "Copy", (v) => { if (v) app.showToast(hubApi.copyWorld(instId, w.folder, v) ? "Copied" : "Couldn't copy it", false) })
        else if (key === "backup") hubApi.backupWorld(instId, w.folder)
        else if (key === "export") hubApi.exportWorld(instId, w.folder)
        else if (key === "seed") { hubApi.copyText(w.seed); app.showToast("Seed copied", false) }
        else if (key === "icon") app.showToast(hubApi.resetWorldIcon(instId, w.folder) ? "Icon reset" : "Couldn't reset the icon", false)
        else if (key === "folder") bridge.openFolder(instId, "saves/" + w.folder)
        else if (key === "delete") app.confirm("Delete " + w.name + "?", "The world is moved to your trash.", "Delete", true, () => { bridge.deleteWorld(instId, w.folder); reload() })
    }
    HubActions { id: acts; onPicked: (k, c) => p.doAction(k, c) }

    Flow {
        Layout.fillWidth: true
        spacing: 10
        Btn { id: addBtn; small: true; kind: "accent"; icon: "plus"; text: "Add world zip"; onClicked: hubApi.addWorlds(p.instId) }
        Btn { small: true; icon: "folder"; text: "Add world folder"; onClicked: hubApi.addWorldFolder(p.instId) }
        Btn { small: true; icon: "folder"; text: "Open saves"; onClicked: bridge.openFolder(p.instId, "saves") }
        Text { height: 38; verticalAlignment: Text.AlignVCenter; text: p.worlds.length + (p.worlds.length === 1 ? " world" : " worlds"); color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
    }
    Panel {
        Layout.fillWidth: true
        visible: p.worlds.length > 0
        ListView {
            id: list
            width: parent.width
            height: contentHeight
            interactive: false
            model: p.worlds
            keyNavigationEnabled: true
            activeFocusOnTab: true
            onActiveFocusChanged: if (activeFocus && currentIndex < 0) currentIndex = 0
            Keys.onPressed: (e) => {
                if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && currentIndex >= 0) { p.openActions(currentIndex); e.accepted = true }
                else if (e.key === Qt.Key_Delete && currentIndex >= 0) { p.doAction("delete", p.worlds[currentIndex]); e.accepted = true }
            }
            delegate: Item {
                id: w
                required property var modelData
                required property int index
                width: list.width; height: 64
                Rectangle { anchors.fill: parent; color: list.currentIndex === index && list.activeFocus ? theme.tint(theme.accent, 0.16) : wm.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent" }
                Rectangle { visible: index > 0; width: parent.width; height: 1; color: theme.line }
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                    spacing: 14
                    Rounded {
                        Layout.preferredWidth: 44; Layout.preferredHeight: 44; radius: 8
                        PixelScene { anchors.fill: parent; cols: 11; biome: "plains"; seed: w.index + 3; visible: !wi.visible }
                        Image { id: wi; anchors.fill: parent; source: w.modelData.iconUrl || ""; visible: status === Image.Ready; smooth: false }
                    }
                    Column {
                        Layout.fillWidth: true
                        spacing: 2
                        Text { width: parent.width; text: w.modelData.name; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium; elide: Text.ElideRight }
                        Text { width: parent.width; text: [w.modelData.gameMode, w.modelData.lastPlayed ? bridge.formatRelative(w.modelData.lastPlayed) : "", w.modelData.size].filter(x => x).join("  ·  "); color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight }
                    }
                    IconButton { icon: "more"; size: 32; tip: "Actions"; visible: wm.containsMouse; onClicked: p.openActions(w.index) }
                    Btn { small: true; kind: "sec"; icon: "play"; text: "Play"; onClicked: p.doAction("play", w.modelData) }
                }
                MouseArea { id: wm; anchors.fill: parent; hoverEnabled: true; z: -1
                            onClicked: { list.currentIndex = w.index; list.forceActiveFocus() }
                            onDoubleClicked: p.openActions(w.index) }
            }
        }
    }
    Text { visible: p.worlds.length === 0; text: "No worlds yet. Play once and create one, or add an existing world."; color: theme.ink2; font.family: theme.ui; font.pixelSize: 14 }
    Text {
        visible: p.worlds.length > 0
        Layout.fillWidth: true
        text: "Enter opens a world's actions, Delete removes it."
        color: theme.ink3; font.family: theme.ui; font.pixelSize: 12
    }
}
