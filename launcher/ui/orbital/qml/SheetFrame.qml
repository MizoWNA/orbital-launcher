import QtQuick
import QtQuick.Layouts

// Shared modal frame for the in-window sheets (icon picker, export, shortcut, Java, About, News).
// Esc / controller Back closes it; the content decides where focus starts (call focusFirst from show()).
FocusScope {
    id: sf
    property bool open: false
    property string title: ""
    property string subtitle: ""
    property real cardWidth: 600
    property real bodyHeight: 300            // content area height (clamped to the window)
    property bool busy: false
    property Item returnTo: null              // gets focus back on close (stacked sheets); default is the current tab
    default property alias content: body.data
    property alias footer: foot.data
    signal closed()

    anchors.fill: parent
    z: 80
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: theme.durFast } }

    // focus goes back to whatever had it before the sheet opened (stacked sheets pass returnTo explicitly)
    property Item prevFocus: null
    onOpenChanged: {
        app.sheetCount += open ? 1 : -1
        if (open) { const w = sf.Window.window; prevFocus = w && w.activeFocusItem !== sf ? w.activeFocusItem : null }
    }
    Component.onCompleted: { const l = app.sheetFrames; l.push(sf); app.sheetFrames = l }
    function show() { open = true }
    function close() {
        if (!open) return
        open = false
        const back = returnTo || prevFocus
        if (back && back.visible && back.enabled) back.forceActiveFocus(); else app.goTab(app.tabIndex)
        returnTo = null; prevFocus = null; closed()
    }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.5); MouseArea { anchors.fill: parent; onClicked: sf.close() } }
    Rectangle {
        id: card
        width: Math.min(sf.cardWidth, parent.width - 40)
        height: Math.min(parent.height - 40, head.implicitHeight + sf.bodyHeight + foot.implicitHeight + 70)
        anchors.centerIn: parent
        anchors.verticalCenterOffset: sf.open ? 0 : 24
        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: theme.dur; easing.type: Easing.OutCubic } }
        radius: 20
        color: theme.glassHi
        border.color: theme.line
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22
            spacing: 12
            RowLayout {
                id: head
                Layout.fillWidth: true
                spacing: 10
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Text { Layout.fillWidth: true; text: sf.title; color: theme.ink; font.family: theme.display; font.pixelSize: 22; elide: Text.ElideRight }
                    Text { Layout.fillWidth: true; visible: sf.subtitle.length > 0; text: sf.subtitle; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap }
                }
                IconButton { icon: "x"; size: 32; onClicked: sf.close() }
            }
            Item { id: body; Layout.fillWidth: true; Layout.fillHeight: true; clip: true }
            RowLayout { id: foot; Layout.fillWidth: true; spacing: 10 }
        }
    }
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Escape) { sf.close(); e.accepted = true }
        else if (e.key === Qt.Key_Q || e.key === Qt.Key_E) e.accepted = true
    }
}
