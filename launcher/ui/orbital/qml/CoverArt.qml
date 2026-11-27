import QtQuick

// A pack's own cover art. Falls back to its logo shown large, then to a generated scene when it has no image at all.
Item {
    id: ca
    property var r: null
    property var scene: null
    property bool hero: false
    property int sceneCols: 40
    readonly property string src: !r ? "" : hero ? (r.coverUrl || r.coverThumb || "") : (r.coverThumb || r.coverUrl || "")
    readonly property bool coverOk: src !== "" && cover.status !== Image.Error
    readonly property bool iconOk: !!r && !!r.iconUrl && icon.status !== Image.Error
    readonly property bool real: (coverOk && cover.status === Image.Ready) || (!coverOk && iconOk)

    PixelScene {
        anchors.fill: parent
        visible: !ca.coverOk && !ca.iconOk
        cols: ca.sceneCols
        biome: ca.scene ? ca.scene.biome : "plains"; time: ca.scene ? ca.scene.time : "day"; seed: ca.scene ? ca.scene.seed : 1
    }
    // logo fallback: the icon large over a soft tint of itself
    Rectangle {
        anchors.fill: parent
        visible: !ca.coverOk && ca.iconOk
        gradient: Gradient { GradientStop { position: 0; color: "#1b2233" } GradientStop { position: 1; color: "#0e121b" } }
        Image {
            id: icon
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height) * 0.62; height: width
            source: ca.r && ca.r.iconUrl && !ca.coverOk ? ca.r.iconUrl : ""
            sourceSize: Qt.size(256, 256)
            asynchronous: true; cache: true
            fillMode: Image.PreserveAspectFit
        }
    }
    Image {
        id: cover
        anchors.fill: parent
        source: ca.src
        sourceSize: ca.hero ? Qt.size(1400, 620) : Qt.size(560, 320)
        asynchronous: true; cache: true
        fillMode: Image.PreserveAspectCrop
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: theme.motion ? 180 : 0 } }
    }
}
