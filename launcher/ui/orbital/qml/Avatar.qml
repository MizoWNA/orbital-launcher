import QtQuick

// Account head. Uses the launcher's skin face when available, else a user glyph.
Rectangle {
    id: av
    property var account: null
    property real size: 36
    property bool ring: false
    width: size; height: size; radius: size / 2
    color: Qt.rgba(1, 1, 1, 0.1)
    border.width: ring ? 2 : 0
    border.color: Qt.rgba(1, 1, 1, 0.28)
    clip: true
    Image {
        id: face
        anchors.fill: parent
        anchors.margins: av.ring ? 2 : 0
        source: av.account && av.account.faceUrl ? av.account.faceUrl : ""
        smooth: false
        sourceSize: Qt.size(64, 64)
        visible: status === Image.Ready
    }
    Icon { anchors.centerIn: parent; visible: !face.visible; name: "user"; size: av.size * 0.55; color: theme.ink2 }
}
