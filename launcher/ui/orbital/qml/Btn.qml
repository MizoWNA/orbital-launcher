import QtQuick

// Pill button. kind: "play" (solid ink), "sec" (frosted), "round" (icon-only circle), "ghost" (text only), "accent", "danger"
FocusScope {
    id: b
    property string text: ""
    property string icon: ""
    property string kind: "sec"
    property bool small: false
    property bool busy: false
    property real progress: -1      // 0..1 shows a fill behind the label
    property color tintColor: "transparent"
    property alias contentItem: extra
    signal clicked()
    signal pressAndHold()

    activeFocusOnTab: true
    readonly property bool round: kind === "round"
    readonly property real h: small ? (round ? 38 : 38) : (round ? 50 : 50)
    implicitHeight: h
    implicitWidth: round ? h : Math.max(kind === "play" && !small ? 158 : 0, row.implicitWidth + (small ? 32 : 44))
    opacity: enabled ? 1 : 0.45

    readonly property color bg: kind === "play" ? theme.ink
                              : kind === "accent" ? theme.accent
                              : kind === "danger" ? theme.tint(theme.danger, mouse.containsMouse ? 0.3 : 0.2)
                              : kind === "ghost" ? (mouse.containsMouse ? theme.hover : "transparent")
                              : (mouse.containsMouse ? theme.fillHi : theme.fill)
    readonly property color fg: kind === "play" ? theme.inkContrast : kind === "danger" ? theme.danger : kind === "accent" ? "white" : theme.ink

    Rectangle {
        id: bgRect
        anchors.fill: parent
        radius: height / 2
        color: b.bg
        clip: true
        Behavior on color { ColorAnimation { duration: theme.durFast } }
        Rectangle {
            visible: b.progress >= 0
            width: parent.width * Math.max(0, Math.min(1, b.progress))
            height: parent.height
            color: theme.accent
            opacity: 0.4
            Behavior on width { NumberAnimation { duration: theme.motion ? 150 : 0 } }
        }
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: -5
        radius: height / 2
        color: "transparent"
        border.width: 3
        border.color: theme.accent
        visible: b.activeFocus
    }

    scale: mouse.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: theme.motion ? 100 : 0 } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8
        Icon {
            visible: b.icon.length > 0
            name: b.icon
            color: b.fg
            size: b.round ? (b.small ? 18 : 22) : (b.small ? 16 : 18)
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            visible: b.text.length > 0
            text: b.text
            color: b.fg
            font.family: theme.ui
            font.pixelSize: b.small ? 13 : (b.kind === "play" ? 16 : 15)
            font.weight: b.kind === "play" ? Font.DemiBold : Font.Medium
            anchors.verticalCenter: parent.verticalCenter
        }
        Item { id: extra; width: childrenRect.width; height: childrenRect.height; anchors.verticalCenter: parent.verticalCenter }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { b.forceActiveFocus(); b.clicked() }
        onPressAndHold: b.pressAndHold()
    }
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { b.clicked(); e.accepted = true }
    }
}
