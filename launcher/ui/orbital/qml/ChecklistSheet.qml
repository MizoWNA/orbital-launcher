import QtQuick
import QtQuick.Layouts

// Pick any number of items (optional mods of a pack, ...). Answers a blocked C++ caller through bridge.dialogAnswered.
SheetFrame {
    id: cl
    title: "Choose"
    cardWidth: 600
    bodyHeight: 380
    property int reqId: -1
    property string okText: "OK"
    property var items: []
    property bool answered: false
    readonly property int count: items.filter(i => i.on).length

    function ask(id, t, body, ok, list) {
        reqId = id; title = t; subtitle = body; okText = ok || "OK"; items = list; answered = false
        open = true
        Qt.callLater(() => { lv.currentIndex = 0; lv.forceActiveFocus() })
    }
    function toggle(i) { items = items.map((it, n) => n === i ? Object.assign({}, it, { on: !it.on }) : it) }
    function setAll(on) { items = items.map(it => Object.assign({}, it, { on: on })) }
    function finish(ok) {
        if (answered) return
        answered = true
        bridge.dialogAnswered(reqId, ok, JSON.stringify(items.filter(i => i.on).map(i => i.key)))
        close()
    }
    onClosed: finish(false)

    ColumnLayout {
        anchors.fill: parent; spacing: 10
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Btn { id: allB; small: true; text: "All"; onClicked: cl.setAll(true); KeyNavigation.right: noneB; KeyNavigation.down: lv }
            Btn { id: noneB; small: true; text: "None"; onClicked: cl.setAll(false); KeyNavigation.left: allB; KeyNavigation.down: lv }
            Item { Layout.fillWidth: true }
            Text { text: cl.count + " of " + cl.items.length + " selected"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
        }
        ListView {
            id: lv
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true; model: cl.items; keyNavigationEnabled: true
            boundsBehavior: Flickable.StopAtBounds
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_Space || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { cl.toggle(currentIndex); e.accepted = true }
                else if (e.key === Qt.Key_Up && currentIndex <= 0) { allB.forceActiveFocus(); e.accepted = true }
                else if (e.key === Qt.Key_Down && currentIndex >= count - 1) { okBtn.forceActiveFocus(); e.accepted = true }
            }
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: lv.width; height: 46; radius: 10
                color: lv.currentIndex === index ? theme.tint(theme.accent, lv.activeFocus ? 0.22 : 0.12) : mm.containsMouse ? theme.hover : "transparent"
                border.width: lv.activeFocus && lv.currentIndex === index ? 2 : 0; border.color: theme.accent
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 12
                    Toggle { checked: modelData.on; enabled: false }
                    Column {
                        Layout.fillWidth: true
                        Text { width: parent.width; text: modelData.label; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; elide: Text.ElideRight }
                        Text { visible: !!modelData.note; width: parent.width; text: modelData.note || ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 11; elide: Text.ElideRight }
                    }
                }
                MouseArea { id: mm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { lv.currentIndex = index; lv.forceActiveFocus(); cl.toggle(index) } }
            }
            Text { anchors.centerIn: parent; visible: cl.items.length === 0; text: "Nothing to choose"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
        }
    }
    footer: [
        Item { Layout.fillWidth: true },
        Btn { id: cancelB; small: true; text: "Cancel"; onClicked: cl.finish(false); KeyNavigation.right: okBtn; KeyNavigation.up: lv },
        Btn { id: okBtn; small: true; kind: "play"; text: cl.okText; onClicked: cl.finish(true); KeyNavigation.left: cancelB; KeyNavigation.up: lv }
    ]
}
