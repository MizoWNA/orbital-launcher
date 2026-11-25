import QtQuick
import QtQuick.Layouts

// A modal card used by the instance hub (update review, version picker, mod details, ...). It lives in
// the app root so it covers the whole window; Esc closes it and arrows move between its controls.
FocusScope {
    id: sh
    property string title: ""
    property string subtitle: ""
    property bool open: false
    property real cardWidth: 680
    property real cardMaxHeight: 640
    property Item returnFocus: null           // given focus again when the sheet closes
    default property alias content: slot.data
    signal closed()

    parent: app
    anchors.fill: parent
    z: 60
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: theme.durFast } }

    function show(first) { open = true; Qt.callLater(() => { if (first) first.forceActiveFocus(); else sh.forceActiveFocus() }) }
    function close() { if (!open) return; open = false; if (returnFocus) returnFocus.forceActiveFocus(); closed() }

    // focus movement inside the card; controls sharing a parent (a row of buttons) count as one stop
    function inCard(item) { for (let p = item; p; p = p.parent) if (p === card) return true; return false }
    function step(dir) {
        const cur = Window.window.activeFocusItem
        let it = cur
        for (let i = 0; i < 80 && it; i++) {
            it = it.nextItemInFocusChain(dir > 0)
            if (!it || it === cur || !inCard(it)) return false
            if (it.parent !== cur.parent) {
                if (dir < 0) { while (true) { const p = it.previousItemInFocusChain(); if (!p || p.parent !== it.parent || !inCard(p)) break; it = p } }
                it.forceActiveFocus(); return true
            }
        }
        return false
    }
    function sideways(dir) {
        const cur = Window.window.activeFocusItem
        const it = cur ? cur.nextItemInFocusChain(dir > 0) : null
        if (it && it !== cur && it.parent === cur.parent && inCard(it)) { it.forceActiveFocus(); return true }
        return false
    }
    Keys.onPressed: (e) => {
        if (!open) return
        if (e.key === Qt.Key_Escape) { close(); e.accepted = true }
        else if (e.key === Qt.Key_Down) e.accepted = step(1) || true
        else if (e.key === Qt.Key_Up) e.accepted = step(-1) || true
        else if (e.key === Qt.Key_Right) e.accepted = sideways(1)
        else if (e.key === Qt.Key_Left) e.accepted = sideways(-1)
    }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.5); MouseArea { anchors.fill: parent; onClicked: sh.close() } }
    Rectangle {
        id: card
        width: Math.min(sh.cardWidth, parent.width - 40)
        height: Math.min(sh.cardMaxHeight, parent.height - 60)
        anchors.centerIn: parent
        radius: 20
        color: theme.glassHi
        border.color: theme.line
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            id: inner
            x: 22; y: 20; width: parent.width - 44; height: parent.height - 40
            spacing: 12
            Text { Layout.fillWidth: true; text: sh.title; color: theme.ink; font.family: theme.display; font.pixelSize: 20; elide: Text.ElideRight }
            Text { Layout.fillWidth: true; visible: sh.subtitle.length > 0; text: sh.subtitle; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap }
            Item { id: slot; Layout.fillWidth: true; Layout.fillHeight: true }
        }
    }
}
