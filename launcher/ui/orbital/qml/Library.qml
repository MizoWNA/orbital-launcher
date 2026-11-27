import QtQuick
import QtQuick.Layouts

// Library: PS5-style home (tile row + hero detail + activity cards) stacked above the instance hub.
FocusScope {
    id: lib
    property string group: ""          // "" = top level, "__all__" = every instance, else inside this folder
    readonly property string groupLabel: group === "__all__" ? "All instances" : group
    property int idx: 0
    property bool hubOpen: false
    property var items: []
    readonly property var cur: items.length ? items[Math.max(0, Math.min(idx, items.length - 1))] : null
    readonly property var curInst: cur && cur.type === "inst" ? app.instById(cur.inst.id) : null

    function takeFocus() { if (hubOpen) hub.forceActiveFocus(); else row.forceActiveFocus() }

    function sortRecent(a, b) {
        if (!!b.pinned !== !!a.pinned) return b.pinned ? 1 : -1
        return (b.lastLaunch || 0) - (a.lastLaunch || 0)
    }
    function buildItems(keepKey) {
        const all = bridge.instances.slice()
        let out = []
        if (group !== "") {
            const list = group === "__all__" ? all : all.filter(i => (i.group || "") === group)
            out = list.sort(sortRecent).map(i => ({ type: "inst", key: "i:" + i.id, inst: i }))
            if (!out.length) { group = ""; return buildItems(keepKey) }
            out.push({ type: "new", key: "new" })
        } else {
            // home: the few most recent, then the user's folders, then + New, then "All" at the very end
            const recent = all.slice().sort(sortRecent).slice(0, Math.max(5, all.filter(i => i.pinned).length))
            out = recent.map(i => ({ type: "inst", key: "i:" + i.id, inst: i }))
            bridge.groups.forEach(n => {
                const list = all.filter(i => (i.group || "") === n).sort(sortRecent)
                if (list.length) out.push({ type: "group", key: "g:" + n, gid: n, name: n, list: list })
            })
            out.push({ type: "new", key: "new" })
            if (all.length) out.push({ type: "group", all: true, key: "g:__all__", gid: "__all__", name: "All instances", list: all.sort(sortRecent) })
        }
        items = out
        let k = keepKey !== undefined ? keepKey : (cur ? cur.key : "")
        let found = -1
        for (let n = 0; n < out.length; n++) if (out[n].key === k) found = n
        idx = found >= 0 ? found : Math.min(idx, out.length - 1)
        if (found < 0 && keepKey === undefined && bridge.selectedId) for (let n = 0; n < out.length; n++) if (out[n].key === "i:" + bridge.selectedId) idx = n
        row.currentIndex = idx
    }
    Connections { target: bridge; function onInstancesChanged() { lib.buildItems() } }
    Component.onCompleted: { buildItems(); row.positionViewAtIndex(idx, ListView.Beginning) }

    // drive the hero from the focused tile (computed from cur directly: curInst may not be re-evaluated yet here)
    readonly property var heroInst: !cur ? null : cur.type === "inst" ? app.instById(cur.inst.id) : cur.type === "group" ? cur.list[0] : null
    onHeroInstChanged: app.focusInst = heroInst
    // mirroring the focus into the classic window's selection costs ~20 ms, so wait until the row stops moving
    onCurChanged: if (cur && cur.type === "inst") selectTimer.restart()
    Timer {
        id: selectTimer
        interval: 250
        onTriggered: if (lib.cur && lib.cur.type === "inst") bridge.select(lib.cur.inst.id)
    }
    Component.onDestruction: app.focusInst = null
    onIdxChanged: row.currentIndex = idx

    // Folder transitions: the current row slides up and out while the folder's row rises in from
    // below (entering), or the reverse (leaving).
    property real shift: 0             // -1..1, vertical offset of the home content during a transition
    property var pendingNav: null
    function runPending() { const f = pendingNav; pendingNav = null; if (f) f() }
    SequentialAnimation {
        id: navAnim
        property int dir: 1
        NumberAnimation { target: lib; property: "shift"; to: -navAnim.dir; duration: theme.motion ? 190 : 0; easing.type: Easing.InCubic }
        ScriptAction { script: { lib.runPending(); lib.shift = navAnim.dir } }
        NumberAnimation { target: lib; property: "shift"; to: 0; duration: theme.motion ? 340 : 0; easing.type: Easing.OutCubic }
    }
    function navigate(dir, fn) {
        if (navAnim.running) { navAnim.stop(); runPending() }
        if (!theme.motion) { shift = 0; fn(); return }
        pendingNav = fn
        navAnim.dir = dir
        navAnim.start()
    }
    function enterGroup(name) {
        row.forceActiveFocus()
        navigate(1, () => { group = name; idx = 0; buildItems(""); row.positionViewAtIndex(0, ListView.Beginning) })
    }
    function leaveGroup() {
        row.forceActiveFocus()
        const g = group
        navigate(-1, () => { group = ""; buildItems("g:" + g); row.positionViewAtIndex(idx, ListView.Contain) })
    }
    function activate() {
        if (!cur) return
        if (cur.type === "inst") { if (curInst.running) app.confirmKill(curInst.id); else bridge.launch(curInst.id, "normal") }
        else if (cur.type === "group") enterGroup(cur.gid)
        else app.discover("", "")
    }
    function openHub(tab) { if (!curInst) return; hub.instId = curInst.id; if (tab) hub.tab = tab; hubOpen = true; hub.forceActiveFocus() }
    function closeHub() { hubOpen = false; detail.focusManage() }
    function selectInstance(id) {
        group = ""; buildItems("i:" + id)
        if (!cur || cur.key !== "i:" + id) { const i = app.instById(id); if (i) { group = i.group || "__all__"; buildItems("i:" + id) } }
    }

    Item {
        id: scroller
        width: parent.width
        height: parent.height * 2
        y: lib.hubOpen ? -lib.height : 0
        Behavior on y { NumberAnimation { duration: theme.durSlow; easing.type: Easing.OutCubic } }

        // ================= home =================
        Item {
            id: home
            width: lib.width
            height: lib.height
            opacity: lib.hubOpen ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: theme.dur } }

            ColumnLayout {
                anchors.fill: parent
                anchors.topMargin: 12
                opacity: 1 - Math.abs(lib.shift) * 0.9
                transform: Translate { y: lib.shift * Math.min(lib.height * 0.3, theme.tileFocus * 1.4) }
                spacing: Math.max(8, Math.min(22, lib.height * 0.02))

                // breadcrumb + background source
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    Row {
                        spacing: 10
                        visible: lib.group !== ""
                        Rectangle {
                            width: backRow.implicitWidth + 16; height: 30; radius: 15
                            anchors.verticalCenter: parent.verticalCenter
                            color: backM.containsMouse ? theme.hover : Qt.rgba(1, 1, 1, 0.06)
                            Row { id: backRow; anchors.centerIn: parent; spacing: 6
                                Icon { name: "back"; size: 14; color: theme.ink2; anchors.verticalCenter: parent.verticalCenter }
                                Text { text: "Library"; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                                Kc { key: "Esc"; anchors.verticalCenter: parent.verticalCenter } }
                            MouseArea { id: backM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: lib.leaveGroup() }
                        }
                        Icon { name: lib.group === "__all__" ? "group" : "folder"; size: 20; color: theme.ink; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: lib.groupLabel; color: theme.ink; font.family: theme.display; font.pixelSize: 22; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: (lib.items.length - 1) + " instances"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Item { Layout.fillWidth: true }
                    Row {
                        spacing: 6
                        visible: !!lib.curInst
                        Icon { name: "image"; size: 14; color: theme.ink3; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            color: theme.ink3; font.family: theme.ui; font.pixelSize: 12
                            text: !lib.curInst ? "" : ({ custom: "Background: your image", banner: "Background: modpack banner", screenshot: "Background: latest screenshot" })[lib.curInst.heroSource] || "Background: generated panorama"
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                // tile row
                ListView {
                    id: row
                    Layout.fillWidth: true
                    Layout.leftMargin: -12
                    Layout.rightMargin: -theme.side
                    Layout.preferredHeight: theme.tileFocus + 24
                    orientation: ListView.Horizontal
                    spacing: theme.gap
                    model: lib.items
                    focus: true
                    clip: false
                    leftMargin: 12
                    rightMargin: theme.side
                    // The focused tile is kept at the left edge by our own per-frame easing instead of
                    // ListView's fixed-duration highlight move: tiles resize while it runs, and every key press
                    // used to restart that move with a new target, so the speed kept changing.
                    highlightRangeMode: ListView.NoHighlightRange
                    boundsBehavior: Flickable.StopAtBounds
                    readonly property real wantX: {
                        const it = itemAtIndex(lib.idx)
                        if (!it) return contentX
                        return Math.max(originX, Math.min(it.x - 12, contentWidth + rightMargin - width))
                    }
                    FrameAnimation {
                        running: !row.dragging && !row.flicking && Math.abs(row.wantX - row.contentX) > 0.25
                        onTriggered: {
                            if (!theme.motion) { row.contentX = row.wantX; return }
                            const k = 1 - Math.exp(-frameTime / 0.075)
                            row.contentX += (row.wantX - row.contentX) * k
                        }
                    }
                    keyNavigationEnabled: false
                    onCurrentIndexChanged: if (currentIndex !== lib.idx && currentIndex >= 0) lib.idx = currentIndex
                    delegate: Tile {
                        required property var modelData
                        required property int index
                        item: modelData
                        focused: index === lib.idx
                        rowActive: row.activeFocus
                        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                        onClicked: { if (lib.idx === index) lib.activate(); else lib.idx = index; row.forceActiveFocus() }
                        onRightClicked: { lib.idx = index; app.openOptions(lib.cur) }
                        onDoubleClicked: { lib.idx = index; lib.activate() }
                    }
                    Keys.onPressed: (e) => {
                        if (e.key === Qt.Key_Right) { lib.idx = Math.min(lib.items.length - 1, lib.idx + 1); e.accepted = true }
                        else if (e.key === Qt.Key_Left) { lib.idx = Math.max(0, lib.idx - 1); e.accepted = true }
                        else if (e.key === Qt.Key_Home) { lib.idx = 0; e.accepted = true }
                        else if (e.key === Qt.Key_End) { lib.idx = lib.items.length - 1; e.accepted = true }
                        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { lib.activate(); e.accepted = true }
                        else if (e.key === Qt.Key_Down) { if (lib.cur && lib.cur.type !== "new") detail.focusActions(); e.accepted = true }
                        else if (e.key === Qt.Key_Escape || e.key === Qt.Key_Backspace) { if (lib.group !== "") { lib.leaveGroup(); e.accepted = true } }
                        else if (e.key === Qt.Key_O || e.key === Qt.Key_Menu) { if (lib.cur && lib.cur.type !== "new") app.openOptions(lib.cur); e.accepted = true }
                        else if (e.key === Qt.Key_F2 && lib.curInst) { sheet.rename(lib.curInst); e.accepted = true }
                        else if (e.key === Qt.Key_Delete && lib.curInst) { sheet.askDelete(lib.curInst); e.accepted = true }
                        else if (e.key === Qt.Key_Tab) { detail.focusActions(); e.accepted = true }
                    }
                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: (ev) => {
                            const d = Math.abs(ev.angleDelta.x) > Math.abs(ev.angleDelta.y) ? ev.angleDelta.x : ev.angleDelta.y
                            acc += d
                            if (Math.abs(acc) >= 120) { lib.idx = Math.max(0, Math.min(lib.items.length - 1, lib.idx + (acc < 0 ? 1 : -1))); acc = 0 }
                        }
                        property real acc: 0
                    }
                }

                HomeDetail {
                    id: detail
                    Layout.fillWidth: true
                    Layout.maximumWidth: 780
                    item: lib.cur
                    inst: lib.curInst
                }

                Item { Layout.fillHeight: true }

                ActivityCards {
                    visible: lib.height >= 560   // drop the card strip before it collides with the detail
                    Layout.fillWidth: true
                    Layout.bottomMargin: 14
                    item: lib.cur
                    inst: lib.curInst
                }
            }

        }

        // ================= hub =================
        Hub {
            id: hub
            y: lib.height
            width: lib.width
            height: lib.height
            active: lib.hubOpen
            onBack: lib.closeHub()
        }
    }
}
