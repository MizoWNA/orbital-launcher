import QtQuick
import QtQuick.Effects

// Full-bleed hero background. Cross-fades between instances, slowly drifts, and blurs/dims
// behind sheets, the hub and non-Library tabs.
Item {
    id: stage
    property var inst: null
    property string mode: ""     // "" | hub | dim
    clip: true

    property int front: 0
    property var instA: null
    property var instB: null
    function keyOf(i) { return i ? (i.id + "|" + (i.hero || "") + "|" + JSON.stringify(i.scene || {})) : "" }
    property string shownKey: ""
    onInstChanged: swapTimer.restart()
    Component.onCompleted: { instA = inst; shownKey = keyOf(inst) }
    Timer {
        id: swapTimer
        interval: 60   // coalesce fast scrolling through tiles
        onTriggered: {
            const k = stage.keyOf(stage.inst)
            if (k === stage.shownKey) return
            stage.shownKey = k
            if (stage.front === 0) { stage.instB = stage.inst; stage.front = 1 } else { stage.instA = stage.inst; stage.front = 0 }
        }
    }

    // raw screenshots are busy (HUD, menus), so soften them a little; curated art stays sharp
    property real busy: inst && inst.heroSource === "screenshot" ? 1 : 0
    Behavior on busy { NumberAnimation { duration: theme.motion ? 700 : 0; easing.type: Easing.InOutQuad } }

    Item {
        id: layers
        anchors.fill: parent
        layer.enabled: stage.mode !== "" || stage.busy > 0
        // the blur is soft anyway: render it at half size (a quarter of the pixels to blur)
        layer.textureSize: Qt.size(Math.max(1, Math.round(width / 2)), Math.max(1, Math.round(height / 2)))
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: theme.blur
            blur: stage.mode === "dim" ? 1.0 : stage.mode === "hub" ? 0.6 : 0.22 * stage.busy
            blurMax: 48
            brightness: stage.mode !== "" ? (theme.blur ? -0.45 : -0.6) : -0.16 * stage.busy
            saturation: stage.mode !== "" ? 0.15 : -0.1 * stage.busy
        }
        Repeater {
            model: 2
            delegate: Art {
                required property int index
                anchors.fill: parent
                inst: index === 0 ? stage.instA : stage.instB
                cols: 80
                opacity: stage.front === index ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: theme.motion ? 700 : 0; easing.type: Easing.InOutQuad } }
                transformOrigin: Item.Center
                property real drift: 0
                scale: 1.04 + drift * 0.06
                transform: Translate { x: -parent.width * 0.03 * drift; y: -parent.height * 0.01 * drift }
                SequentialAnimation on drift {
                    // no drift while blurred (it would re-blur the whole screen every frame) or while the window is in the background
                    running: theme.motion && stage.front === index && stage.mode === "" && stage.busy === 0 && Qt.application.state === Qt.ApplicationActive
                    loops: Animation.Infinite
                    NumberAnimation { from: 0; to: 1; duration: 40000; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 1; to: 0; duration: 40000; easing.type: Easing.InOutSine }
                }
            }
        }
    }

    // scrim: top fade, left-to-right fade for legibility, bottom fade for the cards
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(5/255, 7/255, 12/255, 0.62) }
            GradientStop { position: 0.24; color: Qt.rgba(5/255, 7/255, 12/255, 0) }
        }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.rgba(5/255, 7/255, 12/255, 0.84) }
            GradientStop { position: 0.42; color: Qt.rgba(5/255, 7/255, 12/255, 0.48) }
            GradientStop { position: 0.76; color: Qt.rgba(5/255, 7/255, 12/255, 0.06) }
        }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.38; color: Qt.rgba(5/255, 7/255, 12/255, 0) }
            GradientStop { position: 0.60; color: Qt.rgba(5/255, 7/255, 12/255, 0.25) }
            GradientStop { position: 1.0; color: Qt.rgba(5/255, 7/255, 12/255, 0.94) }
        }
    }
}
