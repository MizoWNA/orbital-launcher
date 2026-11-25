import QtQuick

// Design tokens, ported from design/mockup/orbital.html.
QtObject {
    id: t
    property color accent: "#4f9dff"
    readonly property color voidColor: "#05070c"
    readonly property color glass: Qt.rgba(16/255, 20/255, 31/255, 0.56)
    readonly property color glassHi: Qt.rgba(20/255, 25/255, 38/255, 0.92)
    readonly property color line: Qt.rgba(1, 1, 1, 0.12)
    readonly property color ink: "#f3f5fa"
    readonly property color ink2: Qt.rgba(233/255, 238/255, 248/255, 0.74)
    readonly property color ink3: Qt.rgba(233/255, 238/255, 248/255, 0.5)
    readonly property color inkContrast: "#0a0d16"
    readonly property color danger: "#ff6b6b"
    readonly property color ok: "#57e39b"
    readonly property color hover: Qt.rgba(1, 1, 1, 0.08)
    readonly property color fill: Qt.rgba(1, 1, 1, 0.12)
    readonly property color fillHi: Qt.rgba(1, 1, 1, 0.2)

    property string display: "Sora"
    property string ui: "Inter"
    property string pixel: "Silkscreen"

    property real tile: 132
    property real tileFocus: 184
    readonly property real gap: 14
    readonly property real radius: 14
    property real side: 56

    property bool motion: true
    property bool blur: true
    property string glyphs: "keyboard"   // keyboard | xbox | playstation | nintendo (what the hints show now)

    readonly property int durFast: motion ? 160 : 0
    readonly property int dur: motion ? 320 : 0
    readonly property int durSlow: motion ? 550 : 0

    function tint(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
    function mix(a, b, k) { return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k) }
}
