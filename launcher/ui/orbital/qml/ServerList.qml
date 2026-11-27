import QtQuick
import QtQuick.Layouts

// Saved servers with live status. scope "" = every instance (grouped), else one instance id.
// Used by ServersView (top-level tab) and HubServers (instance hub).
ColumnLayout {
    id: sl
    property string scope: ""
    property bool embedded: false          // inside the hub: bounded height, no instance headers
    property string filter: ""             // instance id filter when scope is ""
    property var pings: ({})               // "instId|address" -> status map from media.ping
    property var stamp: ({})               // same key -> time of the last ping request
    readonly property var scopeId: scope || filter
    // only servers this list shows: pings can still hold entries from another instance or a removed server
    readonly property int onlineCount: { let n = 0; for (const k in pings) if (sl.isUp(pings[k]) && (!scopeId || k.startsWith(scopeId + "|"))) n++; return Math.min(n, total) }
    property int total: 0
    spacing: 12

    // hosts like Aternos answer for sleeping servers with a "Server not found" MOTD and 0 slots: that's offline
    function isUp(st) { return !!st && st.online && (st.max || 0) > 0 }
    function keyOf(id, address) { return id + "|" + address }
    function takeFocus() { if (rows.count) list.forceActiveFocus(); else addBtn.forceActiveFocus() }

    function instancesWithServers() {
        return bridge.instances.filter(i => bridge.servers(i.id).length > 0)
    }

    // rebuild the model; `keep` = {id, index} to put the cursor back on afterwards
    function reload(keep) {
        const prev = list.currentIndex
        rows.clear()
        let insts = bridge.instances.slice()
        if (scope) insts = insts.filter(i => i.id === scope)
        else if (filter) insts = insts.filter(i => i.id === filter)
        insts.sort((a, b) => (b.lastLaunch || 0) - (a.lastLaunch || 0))
        let sel = -1
        insts.forEach(i => bridge.servers(i.id).forEach((s, n) => {
            if (keep && keep.id === i.id && keep.index === n) sel = rows.count
            rows.append({ instId: i.id, instName: i.name, serverIndex: n, name: s.name, address: s.address, icon: s.icon || "" })
        }))
        total = rows.count
        list.currentIndex = sel >= 0 ? sel : Math.max(0, Math.min(prev, rows.count - 1))
    }
    // ping everything shown (or only what's stale)
    function refresh(force) {
        const now = Date.now()
        const seen = {}
        for (let r = 0; r < rows.count; r++) {
            const it = rows.get(r), k = keyOf(it.instId, it.address)
            if (seen[k]) continue
            seen[k] = true
            if (!force && stamp[k] && now - stamp[k] < 20000) continue
            stamp[k] = now
            media.ping(k, it.address)
        }
        busyUntil = now + 2500
    }
    property double busyUntil: 0

    function join(r) { bridge.launchToServer(r.instId, r.address) }
    function remove(r) {
        app.confirm("Remove " + r.name + "?", "It's removed from " + r.instName + "'s server list. The server itself is untouched.", "Remove", true, () => {
            bridge.removeServer(r.instId, r.serverIndex)
            list.forceActiveFocus()
        })
    }
    function edit(r) { editor.edit(r.instId, r.serverIndex, r.name, r.address, () => { sl.refresh(true) }) }
    function move(r, d) {
        if (bridge.moveServer(r.instId, r.serverIndex, d)) reload({ id: r.instId, index: r.serverIndex + d })
    }
    function addNew() { editor.add(sl.scopeId, (id) => { sl.refresh(true) }) }

    Component.onCompleted: { reload(); refresh(false) }
    onScopeChanged: { reload(); refresh(false) }
    onFilterChanged: { reload(); refresh(false) }
    onVisibleChanged: if (visible) { reload(); refresh(false) }
    Timer { interval: 30000; repeat: true; running: sl.visible; onTriggered: sl.refresh(true) }
    Connections {
        target: bridge
        function onServersChanged(id) { sl.reload() ; sl.refresh(false) }
    }
    Connections {
        target: media
        function onPinged(key, status) { const p = Object.assign({}, sl.pings); p[key] = status; sl.pings = p }
    }
    ServerEditor { id: editor }
    ListModel { id: rows }

    // ---- toolbar
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Select {
            id: filterSel
            visible: !sl.scope
            property var opts: sl.instancesWithServers()
            options: [["", "All instances"]].concat(opts.map(i => [i.id, i.name, bridge.servers(i.id).length + " servers"]))
            value: sl.filter
            onPicked: (v) => sl.filter = v
            Connections { target: bridge; function onServersChanged() { filterSel.opts = sl.instancesWithServers() } }
            KeyNavigation.right: refreshBtn; KeyNavigation.down: list
        }
        Chip {
            visible: sl.total > 0
            tone: sl.onlineCount > 0 ? "live" : ""
            dot: sl.onlineCount > 0 ? theme.ok : "transparent"
            text: sl.onlineCount + " of " + sl.total + " online"
        }
        Item { Layout.fillWidth: true }
        Btn { id: refreshBtn; small: true; icon: "refresh"; text: "Refresh"; busy: Date.now() < sl.busyUntil; onClicked: sl.refresh(true)
              KeyNavigation.right: addBtn; KeyNavigation.down: list }
        Btn { id: addBtn; small: true; kind: "accent"; icon: "plus"; text: "Add server"; onClicked: sl.addNew(); KeyNavigation.left: refreshBtn; KeyNavigation.down: list }
    }

    // ---- list
    ListView {
        id: list
        Layout.fillWidth: true
        Layout.fillHeight: !sl.embedded
        Layout.preferredHeight: sl.embedded ? Math.min(contentHeight, 520) : -1
        visible: rows.count > 0
        clip: true
        spacing: 10
        model: rows
        activeFocusOnTab: true
        keyNavigationEnabled: false
        boundsBehavior: Flickable.StopAtBounds
        currentIndex: 0
        section.property: "instId"
        section.criteria: ViewSection.FullString
        section.delegate: sl.scope ? null : sectionComp
        readonly property var cur: currentIndex >= 0 && currentIndex < rows.count ? rows.get(currentIndex) : null
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
        Keys.onPressed: (e) => {
            const r = cur
            if (e.key === Qt.Key_Down) { if (currentIndex < rows.count - 1) currentIndex++; e.accepted = true }
            else if (e.key === Qt.Key_Up) {
                if (e.modifiers & Qt.AltModifier) { if (r) sl.move(r, -1) }
                else if (currentIndex > 0) currentIndex--
                else addBtn.forceActiveFocus()
                e.accepted = true
            }
            else if (!r) return
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { sl.join(r); e.accepted = true }
            else if (e.key === Qt.Key_Delete) { sl.remove(r); e.accepted = true }
            else if (e.key === Qt.Key_F2) { sl.edit(r); e.accepted = true }
            else if (e.key === Qt.Key_R) { sl.refresh(true); e.accepted = true }
        }

        Component {
            id: sectionComp
            Item {
                required property string section
                readonly property var inst: bridge.instance(section)
                width: list.width; height: 44
                Row {
                    anchors.left: parent.left; anchors.leftMargin: 6
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                    spacing: 10
                    Text { text: inst.name || ""; color: theme.ink; font.family: theme.display; font.pixelSize: 16; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                    Text { visible: !!inst.lastLaunch; text: "Played " + bridge.formatRelative(inst.lastLaunch || 0); color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                }
            }
        }

        delegate: Rectangle {
            id: d
            required property int index
            required property string instId
            required property string instName
            required property int serverIndex
            required property string name
            required property string address
            required property string icon
            readonly property var st: sl.pings[sl.keyOf(instId, address)]
            readonly property bool checking: st === undefined
            readonly property bool online: sl.isUp(st)
            readonly property bool cur: list.currentIndex === index && list.activeFocus
            readonly property bool hot: hh.hovered || cur
            width: list.width
            height: 84
            radius: 16
            color: cur ? theme.tint(theme.accent, 0.18) : hh.hovered ? Qt.rgba(30/255, 36/255, 52/255, 0.72) : theme.glass
            border.color: cur ? theme.accent : theme.line
            border.width: cur ? 2 : 1
            Behavior on color { ColorAnimation { duration: theme.durFast } }

            readonly property var row: ({ instId: instId, instName: instName, serverIndex: serverIndex, name: name, address: address })
            HoverHandler { id: hh }

            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 14
                Rounded {
                    Layout.preferredWidth: 56; Layout.preferredHeight: 56; radius: 12
                    Art { anchors.fill: parent; inst: bridge.instance(d.instId); cols: 14; visible: !fav.visible && !si.visible }
                    Image { id: si; anchors.fill: parent; source: d.icon; visible: status === Image.Ready && !fav.visible; smooth: false }
                    Image { id: fav; anchors.fill: parent; source: d.st && d.st.favicon ? d.st.favicon : ""; visible: status === Image.Ready; smooth: false }
                    Rectangle { anchors.fill: parent; color: "black"; opacity: d.online || d.checking ? 0 : 0.5 }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text { Layout.fillWidth: true; text: d.name; color: theme.ink; font.family: theme.ui; font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideRight }
                    Text {
                        Layout.fillWidth: true
                        visible: d.online && !!d.st.motd
                        text: d.st && d.st.motd ? d.st.motd.replace(/\s*\n\s*/g, "  ·  ") : ""
                        color: theme.ink2; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: [d.address, d.online && d.st.version ? d.st.version : "", sl.scope ? "" : d.instName].filter(x => x).join("  ·  ")
                        color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight
                    }
                }
                // hover / focus actions
                Row {
                    id: actions
                    spacing: 0
                    visible: d.hot
                    IconButton { id: mvUp; icon: "upc"; size: 32; tip: "Move up"; visible: d.index > 0 && (sl.scope || rows.get(d.index - 1).instId === d.instId); onClicked: sl.move(d.row, -1); activeFocusOnTab: false }
                    IconButton { id: mvDn; icon: "down"; size: 32; tip: "Move down"; visible: d.index < rows.count - 1 && (sl.scope || rows.get(d.index + 1).instId === d.instId); onClicked: sl.move(d.row, 1); activeFocusOnTab: false }
                    IconButton { id: ed; icon: "edit"; size: 32; tip: "Edit"; onClicked: sl.edit(d.row); activeFocusOnTab: false }
                    IconButton { id: rm; icon: "trash"; size: 32; tip: "Remove"; onClicked: sl.remove(d.row); activeFocusOnTab: false }
                }
                // status
                Column {
                    Layout.preferredWidth: 92
                    spacing: 3
                    Row {
                        spacing: 7
                        anchors.right: parent.right
                        Rectangle { width: 9; height: 9; radius: 4.5; anchors.verticalCenter: parent.verticalCenter
                                    color: d.checking ? theme.ink3 : d.online ? theme.ok : theme.danger
                                    SequentialAnimation on opacity { running: d.checking && theme.motion; loops: Animation.Infinite; NumberAnimation { to: 0.35; duration: 600 } NumberAnimation { to: 1; duration: 600 } } }
                        Text { text: d.checking ? "Checking…" : d.online ? d.st.players + " / " + d.st.max : "Offline"; color: d.checking ? theme.ink3 : d.online ? theme.ink : theme.danger
                               font.family: theme.ui; font.pixelSize: 13; font.weight: Font.Medium }
                    }
                    Text { anchors.right: parent.right; visible: d.online; text: d.st ? d.st.ping + " ms" : ""
                           color: !d.st ? theme.ink2 : d.st.ping < 120 ? theme.ok : d.st.ping < 300 ? theme.ink2 : theme.danger
                           font.family: theme.ui; font.pixelSize: 11 }
                }
                Btn { small: true; kind: "play"; icon: "play"; text: "Join"; activeFocusOnTab: false; onClicked: sl.join(d.row) }
            }
            MouseArea { id: dm; anchors.fill: parent; z: -1; onClicked: { list.currentIndex = d.index; list.forceActiveFocus() } onDoubleClicked: sl.join(d.row) }
        }
    }

    // ---- empty state
    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 190
        visible: rows.count === 0
        Column {
            anchors.centerIn: parent
            spacing: 12
            Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "server"; size: 44; color: theme.ink3 }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: sl.scope ? "No servers saved in this instance" : "No servers saved yet"; color: theme.ink; font.family: theme.display; font.pixelSize: 18 }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Add one here or in game. Join starts the instance straight into it."; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
        }
    }
}
