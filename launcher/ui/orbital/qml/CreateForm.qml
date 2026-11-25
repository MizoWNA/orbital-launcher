import QtQuick
import QtQuick.Layouts

// Name / group / icon fields shared by every "make an instance" flow.
ColumnLayout {
    id: cf
    property alias name: nameField.text
    property string group: catalog.sources.lastGroup
    property string icon: ""            // "" = automatic (pack logo or default)
    property string namePlaceholder: "My instance"
    property bool showIcon: true
    property string autoLabel: "Auto"
    property var iconList: []
    property bool newGroup: false
    property bool nameTouched: false
    signal accepted()
    readonly property string groupValue: newGroup ? newGroupField.text.trim() : group
    spacing: 10
    Component.onCompleted: iconList = catalog.sources.icons()

    function setName(n) { nameField.text = n; nameTouched = false }
    function focusName() { nameField.input.forceActiveFocus() }

    Text { text: "Name"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
    Field { id: nameField; Layout.fillWidth: true; implicitHeight: 42; placeholder: cf.namePlaceholder; onAccepted: cf.accepted(); onEdited: cf.nameTouched = true; KeyNavigation.down: groupSel }
    RowLayout {
        Layout.fillWidth: true; spacing: 10
        Text { text: "Group"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
        Select {
            id: groupSel
            options: [["", "No group"]].concat(bridge.groups.map(g => [g, g])).concat([["__new", "New group…"]])
            value: cf.newGroup ? "__new" : cf.group
            onPicked: (v) => { if (v === "__new") { cf.newGroup = true; newGroupField.input.forceActiveFocus() } else { cf.newGroup = false; cf.group = v } }
        }
        Field { id: newGroupField; visible: cf.newGroup; Layout.fillWidth: true; implicitHeight: 34; placeholder: "Group name"; onAccepted: cf.accepted() }
        Item { visible: !cf.newGroup; Layout.fillWidth: true }
    }
    Text { visible: cf.showIcon; text: "Icon"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
    Flickable {
        visible: cf.showIcon
        Layout.fillWidth: true
        Layout.preferredHeight: 96
        contentHeight: iconFlow.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Flow {
            id: iconFlow
            width: parent.width
            spacing: 6
            Rectangle {
                width: 42; height: 42; radius: 10
                color: cf.icon === "" ? theme.tint(theme.accent, 0.3) : theme.fill
                border.width: activeFocus ? 2 : (cf.icon === "" ? 1 : 0); border.color: activeFocus ? theme.accent : theme.accent
                activeFocusOnTab: true
                Text { anchors.centerIn: parent; text: cf.autoLabel; color: theme.ink; font.family: theme.ui; font.pixelSize: 11; font.weight: Font.DemiBold }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cf.icon = "" }
                Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { cf.icon = ""; e.accepted = true } }
            }
            Repeater {
                model: cf.iconList
                delegate: Rectangle {
                    required property var modelData
                    width: 42; height: 42; radius: 10
                    color: cf.icon === modelData.key ? theme.tint(theme.accent, 0.3) : im.containsMouse ? theme.fillHi : theme.fill
                    border.width: activeFocus ? 2 : (cf.icon === modelData.key ? 1 : 0); border.color: theme.accent
                    activeFocusOnTab: true
                    Image { anchors.centerIn: parent; width: 30; height: 30; source: "image://orbital/icon/" + modelData.key; sourceSize: Qt.size(60, 60); asynchronous: true; fillMode: Image.PreserveAspectFit }
                    MouseArea { id: im; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cf.icon = modelData.key }
                    Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { cf.icon = modelData.key; e.accepted = true } }
                }
            }
        }
    }
}
