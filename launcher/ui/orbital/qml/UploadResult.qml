import QtQuick
import QtQuick.Layouts

// Shows the Imgur link (or the error) once an upload finishes. Floats above the app.
FocusScope {
    id: ur
    parent: app
    anchors.fill: parent
    z: 72
    property bool open: false
    property bool ok: true
    property string link: ""
    property string error: ""
    property int count: 1
    property Item returnTo: null
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: theme.durFast } }
    function show(isOk, url, err, n) {
        ok = isOk; link = url; error = err; count = n
        returnTo = Window.activeFocusItem
        open = true
        if (isOk) openBtn.forceActiveFocus(); else doneBtn.forceActiveFocus()
    }
    function close() { open = false; if (returnTo) returnTo.forceActiveFocus() }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.5); MouseArea { anchors.fill: parent; onClicked: ur.close() } }
    Rectangle {
        width: Math.min(500, parent.width - 40)
        height: col.implicitHeight + 44
        anchors.centerIn: parent
        radius: 20; color: theme.glassHi; border.color: theme.line
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            id: col
            x: 22; y: 22; width: parent.width - 44
            spacing: 12
            Text { text: ur.ok ? (ur.count > 1 ? "Album uploaded" : "Screenshot uploaded") : "Upload failed"; color: theme.ink; font.family: theme.display; font.pixelSize: 20 }
            Text { Layout.fillWidth: true; visible: ur.ok; text: "The link is on your clipboard."; color: theme.ink2; font.family: theme.ui; font.pixelSize: 14 }
            Rectangle {
                Layout.fillWidth: true; visible: ur.ok
                height: 40; radius: 12; color: Qt.rgba(1, 1, 1, 0.08); border.color: theme.line
                Text { anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; verticalAlignment: Text.AlignVCenter; text: ur.link; color: theme.ink; font.family: "monospace"; font.pixelSize: 13; elide: Text.ElideMiddle }
            }
            Text { Layout.fillWidth: true; visible: !ur.ok; text: ur.error; color: theme.ink2; font.family: theme.ui; font.pixelSize: 14; wrapMode: Text.WordWrap }
            RowLayout {
                Layout.fillWidth: true; Layout.topMargin: 6; spacing: 10
                Item { Layout.fillWidth: true }
                Btn { small: true; visible: ur.ok; icon: "copy"; text: "Copy again"; onClicked: { media.copyText(ur.link); app.showToast("Link copied", false) } KeyNavigation.right: openBtn }
                Btn { id: openBtn; small: true; visible: ur.ok; kind: "accent"; icon: "link"; text: "Open"; onClicked: bridge.openUrl(ur.link); KeyNavigation.right: doneBtn }
                Btn { id: doneBtn; small: true; kind: ur.ok ? "sec" : "play"; text: "Done"; onClicked: ur.close() }
            }
        }
    }
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Escape || e.key === Qt.Key_Backspace) ur.close(); e.accepted = !(e.key === Qt.Key_Left || e.key === Qt.Key_Right) }
}
