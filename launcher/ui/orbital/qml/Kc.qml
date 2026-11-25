import QtQuick

// Key-cap / controller glyph used in tab bar and hint bar.
Rectangle {
    id: k
    property string key: ""
    // map keyboard keys to controller glyphs when the user picks a controller style
    readonly property var xbox: ({ "Q": "LB", "E": "RB", "⏎": "A", "Esc": "B", "O": "≡", "/": "Y", "↓": "↓", "↑": "↑", "←→": "←→", "Tab": "X", "Del": "X" })
    readonly property var ps: ({ "Q": "L1", "E": "R1", "⏎": "✕", "Esc": "○", "O": "☰", "/": "△", "↓": "↓", "↑": "↑", "←→": "←→", "Tab": "□", "Del": "□" })
    readonly property var nintendo: ({ "Q": "L", "E": "R", "⏎": "A", "Esc": "B", "O": "+", "/": "X", "↓": "↓", "↑": "↑", "←→": "←→", "Tab": "Y", "Del": "Y" })
    readonly property var map: theme.glyphs === "xbox" ? xbox : theme.glyphs === "playstation" ? ps : theme.glyphs === "nintendo" ? nintendo : null
    readonly property string shown: map ? (map[key] || key) : key
    implicitWidth: Math.max(22, t.implicitWidth + 12)
    implicitHeight: 20
    radius: theme.glyphs === "keyboard" ? 5 : 10
    color: Qt.rgba(1, 1, 1, 0.05)
    border.color: Qt.rgba(1, 1, 1, 0.28)
    Text {
        id: t
        anchors.centerIn: parent
        text: k.shown
        font.family: theme.ui; font.pixelSize: 11; font.weight: Font.DemiBold
        color: theme.ink2
    }
}
