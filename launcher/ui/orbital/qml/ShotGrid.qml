import QtQuick
import QtQuick.Layouts

// Screenshot gallery: thumbnails grouped by day, keyboard + mouse, multi-select.
// Virtualised as a ListView of rows (day headers and rows of thumbnails), so big libraries stay fast.
FocusScope {
    id: g
    property var shots: []                 // [{path, url, name, date, instanceId, instanceName}], in display order
    property bool showInstance: true
    property bool embedded: false          // in the hub: bounded height
    property bool selectMode: false
    property var selected: ({})            // path -> true
    property int current: 0                // flat index into shots
    readonly property int selCount: Object.keys(selected).length
    readonly property int contentH: list.contentHeight
    readonly property int colsN: Math.max(2, Math.floor(width / 232))
    readonly property real cell: width / colsN
    readonly property real thumbH: (cell - 10) * 9 / 16
    readonly property real rowH: thumbH + (showInstance ? 38 : 16)
    property var rowsModel: []

    function takeFocus() { list.forceActiveFocus() }
    function pathAt(i) { return i >= 0 && i < shots.length ? shots[i].path : "" }
    function currentShot() { return current >= 0 && current < shots.length ? shots[current] : null }
    function targets() { return selCount ? shots.filter(s => selected[s.path]) : (currentShot() ? [currentShot()] : []) }

    function dayLabel(ms) {
        const d = new Date(ms), n = new Date()
        const a = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
        const b = new Date(n.getFullYear(), n.getMonth(), n.getDate()).getTime()
        const diff = Math.round((b - a) / 86400000)
        if (diff <= 0) return "Today"
        if (diff === 1) return "Yesterday"
        const mon = Qt.locale().monthName(d.getMonth(), Locale.ShortFormat)
        const wd = Qt.locale().dayName(d.getDay(), Locale.ShortFormat)
        if (diff < 7) return wd + " " + d.getDate() + " " + mon
        if (diff < 60) return d.getDate() + " " + mon + (d.getFullYear() !== n.getFullYear() ? " " + d.getFullYear() : "")
        return Qt.locale().monthName(d.getMonth(), Locale.LongFormat) + " " + d.getFullYear()
    }
    function rebuild() {
        const out = []
        let label = null, run = null
        for (let i = 0; i < shots.length; i++) {
            const l = dayLabel(shots[i].date)
            if (l !== label) {
                label = l
                run = { kind: "head", label: l, count: 0, first: i }
                out.push(run)
            }
            run.count++
            const last = out[out.length - 1]
            if (last.kind === "row" && last.items.length < colsN) last.items.push(i)
            else out.push({ kind: "row", items: [i], first: i })
        }
        rowsModel = out
    }
    function rowOf(i) { for (let r = 0; r < rowsModel.length; r++) { const m = rowsModel[r]; if (m.kind === "row" && m.items.indexOf(i) >= 0) return r } return -1 }
    function go(i) {
        if (!shots.length) return
        current = Math.max(0, Math.min(shots.length - 1, i))
        const r = rowOf(current)
        if (r >= 0) list.positionViewAtIndex(r, ListView.Contain)
    }
    function vertical(dir) {
        const r = rowOf(current)
        if (r < 0) return
        const col = rowsModel[r].items.indexOf(current)
        let t = r + dir
        while (t >= 0 && t < rowsModel.length && rowsModel[t].kind !== "row") t += dir
        if (t < 0 || t >= rowsModel.length) return false
        const its = rowsModel[t].items
        go(its[Math.min(col, its.length - 1)])
        return true
    }
    function focusPath(path) {
        for (let i = 0; i < shots.length; i++) if (shots[i].path === path) { go(i); break }
        list.forceActiveFocus()
    }
    function toggle(i) {
        const p = pathAt(i); if (!p) return
        const s = Object.assign({}, selected)
        if (s[p]) delete s[p]; else s[p] = true
        selected = s
        if (!Object.keys(s).length && !selectMode) selectMode = false
    }
    function clearSelection() { selected = ({}); selectMode = false }
    function selectAll() { const s = {}; shots.forEach(x => s[x.path] = true); selected = s; selectMode = true }
    function open(i) { current = i; lightbox.show(shots, i, g) }
    function pick(i) { current = i; if (selectMode || selCount) toggle(i); else open(i) }

    function deleteTargets() {
        const t = targets(); if (!t.length) return
        const keepIdx = current
        lightbox.deleteShots(t.map(s => s.path), () => { g.clearSelection(); g.go(keepIdx); list.forceActiveFocus() })
    }
    function uploadTargets() { const t = targets(); if (t.length) lightbox.uploadShots(t.map(s => s.path)) }
    function renameCurrent() { const s = currentShot(); if (s) lightbox.renameShot(s) }

    onShotsChanged: { rebuild(); if (current >= shots.length) current = Math.max(0, shots.length - 1) }
    onColsNChanged: rebuild()
    Component.onCompleted: rebuild()

    ListView {
        id: list
        anchors.fill: parent
        anchors.bottomMargin: 0
        clip: true
        model: g.rowsModel
        cacheBuffer: 600
        interactive: true
        activeFocusOnTab: true
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: false
        Keys.onPressed: (e) => {
            if (!g.shots.length) return
            if (e.key === Qt.Key_Right) { g.go(g.current + 1); e.accepted = true }
            else if (e.key === Qt.Key_Left) { g.go(g.current - 1); e.accepted = true }
            else if (e.key === Qt.Key_Down) { g.vertical(1); e.accepted = true }
            else if (e.key === Qt.Key_Up) { if (!g.vertical(-1)) e.accepted = false; else e.accepted = true }
            else if (e.key === Qt.Key_Home) { g.go(0); e.accepted = true }
            else if (e.key === Qt.Key_End) { g.go(g.shots.length - 1); e.accepted = true }
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { g.pick(g.current); e.accepted = true }
            else if (e.key === Qt.Key_Space) { g.selectMode = true; g.toggle(g.current); e.accepted = true }
            else if (e.key === Qt.Key_A && (e.modifiers & Qt.ControlModifier)) { g.selectAll(); e.accepted = true }
            else if (e.key === Qt.Key_Delete) { g.deleteTargets(); e.accepted = true }
            else if (e.key === Qt.Key_F2) { g.renameCurrent(); e.accepted = true }
            else if (e.key === Qt.Key_U) { g.uploadTargets(); e.accepted = true }
            else if (e.key === Qt.Key_Escape && (g.selCount || g.selectMode)) { g.clearSelection(); e.accepted = true }
        }
        delegate: Item {
            id: rw
            required property var modelData
            required property int index
            width: list.width
            height: modelData.kind === "head" ? 46 : g.rowH
            Row {
                visible: rw.modelData.kind === "head"
                anchors.left: parent.left; anchors.leftMargin: 6
                anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                spacing: 10
                Text { text: rw.modelData.label || ""; color: theme.ink; font.family: theme.display; font.pixelSize: 16; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                Text { text: (rw.modelData.count || 0) + (rw.modelData.count === 1 ? " screenshot" : " screenshots"); color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
            }
            Row {
                visible: rw.modelData.kind === "row"
                Repeater {
                    model: rw.modelData.kind === "row" ? rw.modelData.items : []
                    delegate: Item {
                        id: c
                        required property int modelData
                        readonly property var shot: g.shots[modelData]
                        readonly property bool isCur: g.current === modelData && list.activeFocus
                        readonly property bool isSel: !!(shot && g.selected[shot.path])
                        width: g.cell; height: g.rowH
                        Rounded {
                            id: thumb
                            x: 5; y: 5
                            width: parent.width - 10
                            height: g.thumbH
                            radius: 10
                            PixelScene { anchors.fill: parent; cols: 32; visible: !img.visible; biome: c.shot && c.shot.scene ? c.shot.scene.biome : "plains"; time: c.shot && c.shot.scene ? c.shot.scene.time : "day"; seed: c.shot && c.shot.scene ? c.shot.scene.seed : c.modelData }
                            Image { id: img; anchors.fill: parent; source: (c.shot && c.shot.url) || ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false; sourceSize.width: 400; visible: status === Image.Ready }
                            Rectangle { anchors.fill: parent; color: "white"; opacity: cm.containsMouse ? 0.07 : 0 }
                            Rectangle { anchors.fill: parent; color: theme.accent; opacity: c.isSel ? 0.28 : 0 }
                        }
                        Rectangle { x: 2; y: 2; width: parent.width - 4; height: g.thumbH + 6; radius: 13; color: "transparent"; border.width: 3; border.color: theme.accent; visible: c.isCur }
                        // selection check
                        Rectangle {
                            x: 14; y: 14; width: 24; height: 24; radius: 12
                            visible: c.isSel || cm.containsMouse || g.selectMode
                            color: c.isSel ? theme.accent : Qt.rgba(0, 0, 0, 0.45)
                            border.width: 2; border.color: "white"
                            Icon { anchors.centerIn: parent; name: "check"; size: 14; color: "white"; visible: c.isSel }
                            MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: { g.current = c.modelData; g.selectMode = true; g.toggle(c.modelData); list.forceActiveFocus() } }
                        }
                        Text {
                            visible: g.showInstance && !!c.shot
                            anchors.top: thumb.bottom; anchors.topMargin: 6; x: 8
                            width: parent.width - 16
                            text: c.shot ? c.shot.instanceName + "  ·  " + bridge.formatRelative(c.shot.date) : ""
                            color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight
                        }
                        MouseArea {
                            id: cm
                            anchors.fill: thumb
                            z: -1
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (m) => { list.forceActiveFocus(); if (m.modifiers & Qt.ControlModifier) { g.current = c.modelData; g.selectMode = true; g.toggle(c.modelData) } else g.pick(c.modelData) }
                        }
                    }
                }
            }
        }
    }

    // selection bar
    Rectangle {
        id: bar
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 14
        width: Math.min(parent.width - 24, barRow.implicitWidth + 28)
        height: 54; radius: 27
        color: theme.glassHi; border.color: theme.line
        visible: opacity > 0
        opacity: g.selCount > 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: theme.durFast } }
        Row {
            id: barRow
            anchors.centerIn: parent
            spacing: 8
            Text { anchors.verticalCenter: parent.verticalCenter; rightPadding: 6; text: g.selCount + " selected"; color: theme.ink; font.family: theme.ui; font.pixelSize: 13; font.weight: Font.Medium }
            Btn { small: true; icon: "export"; text: "Upload"; onClicked: g.uploadTargets() }
            Btn { small: true; icon: "copy"; text: "Copy files"; onClicked: media.copyFiles(g.targets().map(s => s.path)) }
            Btn { small: true; kind: "danger"; icon: "trash"; text: "Delete"; onClicked: g.deleteTargets() }
            Btn { small: true; kind: "ghost"; text: "Clear"; onClicked: g.clearSelection() }
        }
    }
}
