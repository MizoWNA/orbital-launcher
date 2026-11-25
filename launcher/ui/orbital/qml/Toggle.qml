import QtQuick

Rectangle {
    id: tg
    property bool checked: false
    signal toggled(bool value)
    width: 42; height: 24; radius: 12
    activeFocusOnTab: true
    color: checked ? theme.accent : Qt.rgba(1, 1, 1, 0.16)
    Behavior on color { ColorAnimation { duration: theme.durFast } }
    border.width: activeFocus ? 2 : 0
    border.color: "white"
    Rectangle {
        width: 18; height: 18; radius: 9; y: 3
        x: tg.checked ? tg.width - width - 3 : 3
        color: "white"
        Behavior on x { NumberAnimation { duration: theme.durFast; easing.type: Easing.OutCubic } }
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: tg.toggled(!tg.checked) }
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Space || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { tg.toggled(!tg.checked); e.accepted = true } }
}
