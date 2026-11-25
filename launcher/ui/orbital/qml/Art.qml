import QtQuick

// Instance art: a real image when we have one (user pick, pack banner, screenshot), else a pixel scene.
Item {
    id: a
    property var inst: null
    property int cols: 32
    property bool live: true
    readonly property string src: inst && inst.hero ? inst.hero : ""
    clip: true

    PixelScene {
        anchors.fill: parent
        visible: a.src.length === 0 || img.status !== Image.Ready
        biome: a.inst && a.inst.scene ? a.inst.scene.biome : "plains"
        time: a.inst && a.inst.scene ? a.inst.scene.time : "day"
        seed: a.inst && a.inst.scene ? a.inst.scene.seed : 1
        cols: a.cols
    }
    Image {
        id: img
        anchors.fill: parent
        source: a.src
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        sourceSize.width: Math.min(1920, a.width * 1.5)
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: theme.dur } }
    }
}
