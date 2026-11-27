import QtQuick

// Rotatable 3D player preview built from flat textured quads (no OpenGL / Quick3D needed, so it
// behaves the same on Linux, Windows and macOS). The model is turned around its vertical axis;
// every visible face is one clipped piece of the 64x64 skin, depth-sorted by z.
//
//   skin    image source of a normalized 64x64 skin ("image://orbital/skin/..."); empty = default player
//   cape    optional normalized 64x32 cape
//   slim    slim (3 px) arms
//   flat    plain front view instead of the turntable (also used when the textures fail to load)
FocusScope {
    id: v
    property url skin: ""
    property url cape: ""
    property bool slim: false
    property bool flat: false
    property bool autoRotate: false        // slow turntable (off when reduced motion is on)
    property bool spinOnHover: false
    property real yaw: -28                 // degrees
    property bool layers: true             // hat / jacket / sleeves / pants
    readonly property bool animated: theme.motion && !flat && (autoRotate || (spinOnHover && hover.hovered)) && visible && !drag.active
    readonly property real unit: Math.min(width / 18, height / 34)

    implicitWidth: 180; implicitHeight: 300
    activeFocusOnTab: true

    readonly property url texture: skin.toString().length ? skin : "image://orbital/skin/default/0/" + (slim ? "slim" : "classic")
    readonly property real rad: flat ? 0 : yaw * Math.PI / 180

    // ---- geometry: [kind, a0, a1, c, y0, y1, ux, uy, uw, uh, cape]
    //   kind f/b: spans x a0..a1 at depth c; kind r/l: spans depth a0..a1 at x = c
    function boxFaces(out, x0, x1, y0, y1, z0, z1, u, vv, w, h, d, cape, pad) {
        x0 -= pad; x1 += pad; y0 -= pad; y1 += pad; z0 -= pad; z1 += pad
        out.push(["f", x0, x1, z1, y0, y1, u + d, vv + d, w, h, cape])
        out.push(["b", x0, x1, z0, y0, y1, u + 2 * d + w, vv + d, w, h, cape])
        out.push(["r", z0, z1, x0, y0, y1, u, vv + d, d, h, cape])
        out.push(["l", z0, z1, x1, y0, y1, u + d + w, vv + d, d, h, cape])
    }
    readonly property var faces: {
        const a = slim ? 3 : 4, out = []
        // base layer first, then the outer layer (slightly larger)
        const parts = [
            [-4, 4, 0, 8, -4, 4, 0, 0, 8, 8, 8, 0.5, 32, 0],            // head
            [-4, 4, 8, 20, -2, 2, 16, 16, 8, 12, 4, 0.25, 16, 32],       // body
            [-4 - a, -4, 8, 20, -2, 2, 40, 16, a, 12, 4, 0.25, 40, 32],  // right arm
            [4, 4 + a, 8, 20, -2, 2, 32, 48, a, 12, 4, 0.25, 48, 48],    // left arm
            [-4, 0, 20, 32, -2, 2, 0, 16, 4, 12, 4, 0.25, 0, 32],        // right leg
            [0, 4, 20, 32, -2, 2, 16, 48, 4, 12, 4, 0.25, 0, 48]         // left leg
        ]
        for (const p of parts) boxFaces(out, p[0], p[1], p[2], p[3], p[4], p[5], p[6], p[7], p[8], p[9], p[10], false, 0)
        if (layers) for (const p of parts) boxFaces(out, p[0], p[1], p[2], p[3], p[4], p[5], p[12], p[13], p[8], p[9], p[10], false, p[11])
        return out
    }
    readonly property var capeFaces: [
        ["b", -5, 5, -3, 8, 24, 1, 1, 10, 16, true],     // outside, seen from behind
        ["f", -5, 5, -2, 8, 24, 12, 1, 10, 16, true],    // inside, against the back
        ["r", -3, -2, -5, 8, 24, 0, 1, 1, 16, true],
        ["l", -3, -2, 5, 8, 24, 11, 1, 1, 16, true]
    ]

    NumberAnimation on yaw {
        running: v.animated
        from: v.yaw; to: v.yaw + 360
        duration: v.spinOnHover ? 9000 : 16000
        loops: Animation.Infinite
    }

    Rectangle {   // soft floor shadow
        width: v.unit * 12; height: v.unit * 2.2; radius: height / 2
        x: (v.width - width) / 2; y: v.height / 2 + v.unit * 16 - height / 2
        color: Qt.rgba(0, 0, 0, 0.35)
    }

    Item {
        id: stage
        width: v.width; height: v.height
        // a ~25 degree view from slightly above is faked with the vertical offset only; pure turntable rotation
        Repeater {
            model: v.capeFaces.length && v.cape.toString().length ? v.capeFaces : []
            delegate: Face { required property var modelData; spec: modelData; source: v.cape }
        }
        Repeater {
            model: v.faces
            delegate: Face { required property var modelData; spec: modelData; source: v.texture }
        }
    }

    component Face : Item {
        id: f
        property var spec
        property url source
        readonly property real c: Math.cos(v.rad)
        readonly property real s: Math.sin(v.rad)
        readonly property string k: spec[0]
        readonly property bool fb: k === "f" || k === "b"
        readonly property real nz: k === "f" ? c : k === "b" ? -c : k === "r" ? s : -s
        readonly property real a0: spec[1]
        readonly property real a1: spec[2]
        readonly property real fc: spec[3]
        readonly property real wUnits: (a1 - a0) * Math.abs(fb ? c : s)
        readonly property real lx: fb ? fc * s + Math.min(a0 * c, a1 * c) : fc * c + Math.min(a0 * s, a1 * s)
        readonly property real depth: fb ? -((a0 + a1) / 2) * s + fc * c : -fc * s + ((a0 + a1) / 2) * c
        visible: nz > 0.001 && wUnits * v.unit >= 0.5
        clip: true
        x: v.width / 2 + lx * v.unit
        y: v.height / 2 - 16 * v.unit + spec[4] * v.unit
        width: wUnits * v.unit
        height: (spec[5] - spec[4]) * v.unit
        z: depth * 10 + (spec[10] ? -0.001 : 0)
        // the face is a window onto the full texture, scaled so its texel rect fills the item
        Image {
            readonly property real sx: f.width / f.spec[8]
            readonly property real sy: f.height / f.spec[9]
            source: f.source
            smooth: false; mipmap: false; cache: false
            x: -f.spec[6] * sx; y: -f.spec[7] * sy
            width: (f.spec[10] ? 64 : 64) * sx
            height: (f.spec[10] ? 32 : 64) * sy
        }
    }

    // drag to turn, arrows turn the model while focused, wheel too
    MouseArea {
        id: drag
        anchors.fill: parent
        property real startX: 0
        property real startYaw: 0
        readonly property bool active: pressed
        hoverEnabled: false
        cursorShape: v.flat ? Qt.ArrowCursor : (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor)
        onPressed: (m) => { startX = m.x; startYaw = v.yaw; v.forceActiveFocus() }
        onPositionChanged: (m) => { if (pressed && !v.flat) v.yaw = startYaw + (m.x - startX) * 0.9 }
        onWheel: (w) => { if (!v.flat) v.yaw += w.angleDelta.y / 8 }
    }
    HoverHandler { id: hover }

    // Enter starts "turning": then Left/Right rotate the model, Enter or Esc ends it (otherwise arrows keep navigating)
    property bool turning: false
    onActiveFocusChanged: if (!activeFocus) turning = false
    Keys.onPressed: (e) => {
        if (flat) return
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { turning = !turning; e.accepted = true }
        else if (turning && e.key === Qt.Key_Left) { yaw -= 20; e.accepted = true }
        else if (turning && e.key === Qt.Key_Right) { yaw += 20; e.accepted = true }
        else if (turning && e.key === Qt.Key_Escape) { turning = false; e.accepted = true }
    }

    Rectangle {   // focus ring
        anchors.fill: parent; anchors.margins: -4; radius: 16
        color: "transparent"; border.width: v.turning ? 5 : 3; border.color: theme.accent
        visible: v.activeFocus
    }
}
