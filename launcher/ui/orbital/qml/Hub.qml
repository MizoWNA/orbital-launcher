import QtQuick
import QtQuick.Layouts

// Instance hub: slides up from the Library home when you press ↓ on an instance.
FocusScope {
    id: hub
    property string instId: ""
    property string tab: "mods"
    property bool active: false
    signal back()
    readonly property var inst: instId ? app.instById(instId) : null
    readonly property var upd: inst ? app.updates[inst.id] : null
    readonly property bool vanilla: !!inst && inst.loader === "Vanilla"
    readonly property var tabs: {
        const t = []
        if (!vanilla) t.push(["mods", "Mods", inst ? inst.modCount : 0])
        t.push(["packs", "Packs", ""], ["version", "Version", ""], ["worlds", "Worlds", inst ? inst.worldCount : 0], ["servers", "Servers", ""],
               ["shots", "Screenshots", inst ? inst.screenshotCount : 0], ["logs", "Logs", ""], ["notes", "Notes", ""], ["settings", "Settings", ""])
        return t
    }
    onTabsChanged: if (!tabs.some(t => t[0] === tab)) tab = tabs[0][0]
    onTabChanged: if (!tabs.some(t => t[0] === tab)) tab = tabs[0][0]  // e.g. "mods" asked for on a vanilla instance
    function tabIdx() { for (let i = 0; i < tabs.length; i++) if (tabs[i][0] === tab) return i; return 0 }
    function moveTab(d) { tab = tabs[(tabIdx() + d + tabs.length) % tabs.length][0] }
    readonly property var sources: ({ mods: "HubMods.qml", packs: "HubMods.qml", version: "HubVersion.qml", worlds: "HubWorlds.qml", servers: "HubServers.qml", shots: "HubShots.qml",
                                      logs: "HubLogs.qml", notes: "HubNotes.qml", settings: "HubSettings.qml" })

    // ---- focus movement inside the page (arrows move between controls; controls sharing a parent count as one stop)
    function inPage(item) { for (let p = item; p; p = p.parent) if (p === panel) return true; return false }
    function step(dir) {
        const cur = hub.Window.window.activeFocusItem
        let it = cur
        for (let i = 0; i < 120 && it; i++) {
            it = it.nextItemInFocusChain(dir > 0)
            if (!it || it === cur || !inPage(it)) break
            if (it.parent !== cur.parent) {
                if (dir < 0) { while (true) { const q = it.previousItemInFocusChain(); if (!q || q.parent !== it.parent || !inPage(q)) break; it = q } }
                it.forceActiveFocus(); return true
            }
        }
        if (dir < 0) { tabBar.forceActiveFocus(); flick.contentY = 0 }
        return dir < 0
    }
    function sideways(dir) {
        const cur = hub.Window.window.activeFocusItem
        const it = cur ? cur.nextItemInFocusChain(dir > 0) : null
        if (it && it !== cur && it.parent === cur.parent && inPage(it)) { it.forceActiveFocus(); return true }
        return false
    }
    onActiveChanged: if (active) { flick.contentY = 0; tabBar.forceActiveFocus() }

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: col.implicitHeight + 40
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: col
            width: flick.width
            spacing: 18
            y: 14

            Rectangle {
                Layout.preferredHeight: 30
                Layout.preferredWidth: bk.implicitWidth + 24
                radius: 15
                color: bkm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                Row { id: bk; anchors.centerIn: parent; spacing: 6
                    Icon { name: "upc"; size: 14; color: theme.ink2; anchors.verticalCenter: parent.verticalCenter }
                    Text { text: "Back to home"; color: theme.ink2; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter } }
                MouseArea { id: bkm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: hub.back() }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 18
                Rounded {
                    Layout.preferredWidth: 72; Layout.preferredHeight: 72
                    radius: 14
                    Art { anchors.fill: parent; inst: hub.inst; cols: 18 }
                }
                Column {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { width: parent.width; text: hub.inst ? hub.inst.name : ""; color: theme.ink; font.family: theme.display; font.weight: Font.Light; font.pixelSize: Math.max(26, Math.min(36, app.width * 0.03)); elide: Text.ElideRight }
                    Text {
                        width: parent.width
                        text: !hub.inst ? "" : [hub.inst.loader + (hub.inst.loaderVersion ? " " + hub.inst.loaderVersion : ""), "Minecraft " + hub.inst.mcVersion, hub.inst.group || "Ungrouped",
                                                bridge.formatDuration(hub.inst.playtime) + " played"].join("  ·  ")
                        color: theme.ink3; font.family: theme.ui; font.pixelSize: 13; elide: Text.ElideRight
                    }
                }
                Row {
                    spacing: 10
                    Btn { small: true; kind: hub.inst && hub.inst.running ? "sec" : "play"; icon: hub.inst && hub.inst.running ? "stop" : "play"; text: hub.inst && hub.inst.running ? "Stop" : "Play"
                          onClicked: hub.inst.running ? app.confirmKill(hub.instId) : bridge.launch(hub.instId, "normal") }
                    Btn { small: true; icon: "folder"; text: "Folder"; onClicked: bridge.openFolder(hub.instId, "") }
                    Btn { small: true; kind: "round"; icon: "more"; onClicked: app.openOptions({ type: "inst", key: "i:" + hub.instId, inst: hub.inst }) }
                }
            }

            // tabs
            Item {
                id: tabBar
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                activeFocusOnTab: true
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: theme.line }
                Flickable {
                    id: tabFlick
                    anchors.fill: parent
                    contentWidth: tabRow.width; contentHeight: height
                    clip: true; boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.HorizontalFlick
                    function reveal() {
                        const it = tabRep.itemAt(hub.tabIdx())
                        if (!it) return
                        if (it.x < contentX) contentX = it.x - 10
                        else if (it.x + it.width > contentX + width) contentX = Math.min(contentWidth - width, it.x + it.width - width + 10)
                    }
                    Connections { target: hub; function onTabChanged() { tabFlick.reveal() } }
                Row {
                    id: tabRow
                    height: parent.height
                    spacing: 0
                    Repeater {
                        id: tabRep
                        model: hub.tabs
                        delegate: Item {
                            required property var modelData
                            readonly property bool on: hub.tab === modelData[0]
                            width: tr.implicitWidth + 26; height: 44
                            Row {
                                id: tr
                                anchors.centerIn: parent
                                spacing: 7
                                Text { text: modelData[1]; color: on || hm.containsMouse ? theme.ink : theme.ink2; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium }
                                Text { visible: modelData[2] !== "" && modelData[2] !== undefined; text: "" + modelData[2]; color: theme.ink3; font.family: theme.ui; font.pixelSize: 11; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                                Rectangle {
                                    visible: modelData[0] === "version" && !!hub.upd && hub.upd.available
                                    width: ut.implicitWidth + 16; height: 18; radius: 9
                                    color: theme.tint(theme.accent, 0.24)
                                    anchors.verticalCenter: parent.verticalCenter
                                    Text { id: ut; anchors.centerIn: parent; text: "UPDATE"; color: theme.ink; font.family: theme.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 0.4 }
                                }
                            }
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 2; color: theme.accent; visible: on }
                            Rectangle { anchors.fill: parent; anchors.margins: 3; radius: 8; color: "transparent"; border.width: 2; border.color: theme.accent; visible: on && tabBar.activeFocus }
                            MouseArea { id: hm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { hub.tab = modelData[0]; tabBar.forceActiveFocus() } }
                        }
                    }
                }
                }
                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_Right) { hub.moveTab(1); e.accepted = true }
                    else if (e.key === Qt.Key_Left) { hub.moveTab(-1); e.accepted = true }
                    else if (e.key === Qt.Key_Up || e.key === Qt.Key_Escape) { hub.back(); e.accepted = true }
                    else if (e.key === Qt.Key_Down || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { panel.item && panel.item.takeFocus ? panel.item.takeFocus() : panel.forceActiveFocus(); e.accepted = true }
                }
            }

            Loader {
                id: panel
                Layout.fillWidth: true
                Layout.maximumWidth: 1000
                active: !!hub.inst
                asynchronous: true   // build the page off the slide animation's critical path
                source: hub.sources[hub.tab] || ""
                onLoaded: {
                    item.instId = Qt.binding(() => hub.instId)
                    if (item.group !== undefined) item.group = Qt.binding(() => hub.tab === "packs" ? "packs" : "mods")
                }
                Keys.onPressed: (e) => {
                    if (e.modifiers & (Qt.ControlModifier | Qt.AltModifier)) return
                    if (e.key === Qt.Key_Down) e.accepted = hub.step(1) || true
                    else if (e.key === Qt.Key_Up) e.accepted = hub.step(-1)
                    else if (e.key === Qt.Key_Right) e.accepted = hub.sideways(1)
                    else if (e.key === Qt.Key_Left) e.accepted = hub.sideways(-1)
                }
            }
            Text {
                Layout.fillWidth: true
                visible: panel.status === Loader.Error
                text: "This tab couldn't be loaded."
                color: theme.ink3; font.family: theme.ui; font.pixelSize: 14
            }
        }
    }
    // Keys that escape the panel bubble up here
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Escape) { tabBar.forceActiveFocus(); flick.contentY = 0; e.accepted = true }
        else if (e.key === Qt.Key_PageDown) { flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height), flick.contentY + flick.height * 0.8); e.accepted = true }
        else if (e.key === Qt.Key_PageUp) { flick.contentY = Math.max(0, flick.contentY - flick.height * 0.8); e.accepted = true }
        else if (e.key === Qt.Key_BracketRight || e.key === Qt.Key_E) { hub.moveTab(1); e.accepted = true }
        else if (e.key === Qt.Key_BracketLeft || e.key === Qt.Key_Q) { hub.moveTab(-1); e.accepted = true }
    }
    // keep focused controls in view
    Connections {
        target: hub.Window.window
        function onActiveFocusItemChanged() {
            const it = hub.Window.activeFocusItem
            if (!it || !hub.active) return
            let p = it; let inside = false
            while (p) { if (p === col) { inside = true; break } p = p.parent }
            if (!inside) return
            const pt = it.mapToItem(col, 0, 0)
            if (pt.y < flick.contentY + 40) flick.contentY = Math.max(0, pt.y - 60)
            else if (pt.y + it.height > flick.contentY + flick.height - 20) flick.contentY = Math.min(flick.contentHeight - flick.height, pt.y + it.height - flick.height + 60)
        }
    }
}
