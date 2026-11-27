import QtQuick

// Pill text field (search boxes, names, addresses, JVM args).
FocusScope {
    id: f
    property alias text: input.text
    property string placeholder: ""
    property string icon: ""
    property bool mono: false
    property bool clearOnEscape: true
    property alias input: input
    property alias validator: input.validator
    signal accepted()
    signal edited()
    implicitHeight: 38
    implicitWidth: 260
    activeFocusOnTab: true
    Rectangle {
        anchors.fill: parent
        radius: height / 2 > 19 ? 12 : height / 2
        color: Qt.rgba(1, 1, 1, 0.08)
        border.color: input.activeFocus ? theme.accent : theme.line
        border.width: input.activeFocus ? 2 : 1
    }
    Row {
        anchors.fill: parent
        anchors.leftMargin: 14; anchors.rightMargin: 14
        spacing: 8
        Icon { visible: f.icon.length > 0; name: f.icon; size: 16; color: theme.ink3; anchors.verticalCenter: parent.verticalCenter }
        Item {
            width: parent.width - (f.icon.length > 0 ? 24 : 0) - (clearBtn.visible ? 24 : 0)
            height: parent.height
            TextInput {
                id: input
                anchors.left: parent.left; anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                focus: true
                color: theme.ink
                selectionColor: theme.tint(theme.accent, 0.5)
                font.family: f.mono ? "monospace" : theme.ui
                font.pixelSize: 14
                clip: true
                selectByMouse: true
                onAccepted: f.accepted()
                Keys.onPressed: (e) => {
                    // with a controller in hand, Enter / A opens the on-screen keyboard instead of submitting
                    if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && gamepad.usingPad && app.openOsk) { app.openOsk(f); e.accepted = true }
                }
                onTextEdited: f.edited()
                Keys.onEscapePressed: (e) => { if (f.clearOnEscape && text.length) { text = ""; f.edited(); e.accepted = true } else e.accepted = false }
            }
            Text {
                visible: input.text.length === 0
                anchors.verticalCenter: parent.verticalCenter
                text: f.placeholder
                color: theme.ink3
                font.family: theme.ui; font.pixelSize: 14
            }
        }
        Icon {
            id: clearBtn
            visible: input.text.length > 0 && f.icon === "search"
            name: "x"; size: 14; color: theme.ink3
            anchors.verticalCenter: parent.verticalCenter
            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: { input.text = ""; f.edited() } }
        }
    }
    MouseArea { anchors.fill: parent; z: -1; onClicked: input.forceActiveFocus() }
}
