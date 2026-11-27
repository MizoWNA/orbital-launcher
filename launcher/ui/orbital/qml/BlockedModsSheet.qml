import QtQuick
import QtQuick.Layouts

// Some pack files can't be downloaded by third-party launchers. Shows each with a link, watches your downloads
// folders and ticks them off as they appear; the install continues when you press Continue.
SheetFrame {
    id: bm
    title: "Blocked mods"
    cardWidth: 720
    bodyHeight: 420
    property int reqId: -1
    property var st: ({ mods: [], watching: [], all: false })
    property bool answered: false

    function ask(id, t, body) {
        reqId = id; title = t; subtitle = body.replace(/<[^>]*>/g, " ").replace(/\s+/g, " ").trim(); answered = false
        st = bridge.blockedState()
        open = true
        Qt.callLater(() => { bridge.blockedStart(); lv.currentIndex = 0; lv.forceActiveFocus() })
    }
    function finish(ok) {
        if (answered) return
        answered = true
        bridge.dialogAnswered(reqId, ok, "")
        close()
    }
    onClosed: finish(false)
    Connections { target: bridge; function onBlockedChanged() { if (bm.open) bm.st = bridge.blockedState() } }

    ColumnLayout {
        anchors.fill: parent; spacing: 10
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Chip { text: bm.st.all ? "All files found" : (bm.st.mods.filter(m => m.matched).length + " of " + bm.st.mods.length + " found"); tone: bm.st.all ? "live" : "warn" }
            Item { Layout.fillWidth: true }
            Btn { id: openAllB; small: true; icon: "link"; text: "Open missing pages"; enabled: !bm.st.all; onClicked: bridge.blockedOpenMissing(); KeyNavigation.right: folderB; KeyNavigation.down: lv }
            Btn { id: folderB; small: true; icon: "folder"; text: "Add folder"; onClicked: bridge.blockedAddFolder(); KeyNavigation.left: openAllB; KeyNavigation.right: fileB; KeyNavigation.down: lv }
            Btn { id: fileB; small: true; icon: "file"; text: "Add files"; onClicked: bridge.blockedAddFile(); KeyNavigation.left: folderB; KeyNavigation.down: lv }
        }
        ListView {
            id: lv
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true; model: bm.st.mods; keyNavigationEnabled: true
            boundsBehavior: Flickable.StopAtBounds
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { bridge.blockedOpen(currentIndex); e.accepted = true }
                else if (e.key === Qt.Key_Up && currentIndex <= 0) { openAllB.forceActiveFocus(); e.accepted = true }
                else if (e.key === Qt.Key_Down && currentIndex >= count - 1) { okBtn.forceActiveFocus(); e.accepted = true }
            }
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: lv.width; height: 52; radius: 10
                color: lv.currentIndex === index ? theme.tint(theme.accent, lv.activeFocus ? 0.22 : 0.12) : mm.containsMouse ? theme.hover : "transparent"
                border.width: lv.activeFocus && lv.currentIndex === index ? 2 : 0; border.color: theme.accent
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 12
                    Icon { name: modelData.matched ? "check" : "dl"; size: 18; color: modelData.matched ? theme.ok : theme.ink3 }
                    Column {
                        Layout.fillWidth: true
                        Text { width: parent.width; text: modelData.name + (modelData.disabled ? "  (optional, will be disabled)" : ""); color: theme.ink; font.family: theme.ui; font.pixelSize: 14; elide: Text.ElideRight }
                        Text { width: parent.width; text: modelData.matched ? "Found: " + modelData.path : "Not found yet. Press Enter to open its download page."; color: modelData.matched ? theme.ok : theme.ink3; font.family: theme.ui; font.pixelSize: 11; elide: Text.ElideMiddle }
                    }
                    Btn { small: true; text: "Open page"; visible: !modelData.matched; onClicked: bridge.blockedOpen(index) }
                }
                MouseArea { id: mm; anchors.fill: parent; hoverEnabled: true; z: -1; onClicked: { lv.currentIndex = index; lv.forceActiveFocus() } }
            }
        }
        Text { Layout.fillWidth: true; text: "Watching: " + (bm.st.watching.length ? bm.st.watching.join(", ") : "nothing yet"); color: theme.ink3; font.family: theme.ui; font.pixelSize: 11; elide: Text.ElideMiddle }
    }
    footer: [
        Item { Layout.fillWidth: true },
        Btn { id: cancelB; small: true; text: "Cancel install"; kind: "danger"; onClicked: bm.finish(false); KeyNavigation.right: okBtn; KeyNavigation.up: lv },
        Btn { id: okBtn; small: true; kind: "play"; text: bm.st.all ? "Continue" : "Skip missing"; onClicked: bm.finish(true); KeyNavigation.left: cancelB; KeyNavigation.up: lv }
    ]
}
