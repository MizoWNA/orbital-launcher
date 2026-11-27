import QtQuick

Rectangle {
    id: tt
    property string text: ""
    property bool shown: false
    visible: opacity > 0
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: theme.motion ? 120 : 0 } }
    z: 1000
    anchors.top: parent.bottom
    anchors.topMargin: 6
    anchors.horizontalCenter: parent.horizontalCenter
    width: l.implicitWidth + 16; height: 26; radius: 6
    color: theme.glassHi
    border.color: theme.line
    Text { id: l; anchors.centerIn: parent; text: tt.text; color: theme.ink; font.family: theme.ui; font.pixelSize: 12 }
}
