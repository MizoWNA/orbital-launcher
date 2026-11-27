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
        source: av.account && av.account.hasFace ? av.account.faceUrl : ""
        smooth: false
        sourceSize: Qt.size(64, 64)
        visible: !!(av.account && av.account.hasFace) && status === Image.Ready
    }
    // no stored skin (e.g. Ely.by): crop the face + hat layer out of the skin file ourselves
    Image {
        id: remote
        anchors.fill: parent
        anchors.margins: av.ring ? 2 : 0
        source: face.visible || !av.account || !av.account.remoteSkin ? "" : av.account.remoteSkin
        sourceClipRect: Qt.rect(8, 8, 8, 8)
        smooth: false
        visible: status === Image.Ready
        Image {
            anchors.fill: parent
            source: remote.source
            sourceClipRect: Qt.rect(40, 8, 8, 8)
            smooth: false
        }
    }
    // no skin at all (offline, nothing fetched yet): the default player's head, Steve- or Alex-style like the game picks
    Image {
        id: dflt
        anchors.fill: parent
        anchors.margins: av.ring ? 2 : 0
        visible: !face.visible && !remote.visible && status === Image.Ready
        source: !face.visible && !remote.visible && av.account ? "image://orbital/skin/acc/0/" + (av.account.index !== undefined ? av.account.index : "") : ""
        sourceClipRect: Qt.rect(8, 8, 8, 8)
        smooth: false
        cache: false
        Image { anchors.fill: parent; source: dflt.source; sourceClipRect: Qt.rect(40, 8, 8, 8); smooth: false; cache: false }
    }
    Icon { anchors.centerIn: parent; visible: !face.visible && !remote.visible && !dflt.visible; name: "user"; size: av.size * 0.55; color: theme.ink2 }
}
