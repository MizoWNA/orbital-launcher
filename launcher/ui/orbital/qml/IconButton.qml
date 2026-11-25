import QtQuick

Rectangle {
    id: ib
    property string icon: ""
    property string tip: ""
    property bool dot: false
    property real size: 40
    signal clicked()
    width: size; height: size; radius: size / 2
    color: m.containsMouse ? theme.hover : "transparent"
    activeFocusOnTab: true
    border.width: activeFocus ? 3 : 0
    border.color: theme.accent
    Icon { anchors.centerIn: parent; name: ib.icon; color: m.containsMouse ? theme.ink : theme.ink2; size: ib.size * 0.5 }
    Rectangle { visible: ib.dot; width: 8; height: 8; radius: 4; color: theme.accent; border.width: 2; border.color: theme.voidColor; x: parent.width - 14; y: 6 }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ib.clicked() }
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { ib.clicked(); e.accepted = true } }
    ToolTipLite { text: ib.tip; shown: m.containsMouse && ib.tip.length > 0 }
}
