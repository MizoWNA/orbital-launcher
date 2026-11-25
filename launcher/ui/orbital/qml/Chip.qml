import QtQuick

Rectangle {
    id: c
    property string text: ""
    property color dot: "transparent"
    property string icon: ""
    property string tone: ""    // "" | live | acc | warn
    implicitHeight: 26
    implicitWidth: row.implicitWidth + 22
    radius: 13
    color: tone === "live" ? theme.tint(theme.ok, 0.12) : tone === "acc" ? theme.tint(theme.accent, 0.3) : tone === "warn" ? theme.tint(theme.danger, 0.16) : Qt.rgba(1, 1, 1, 0.1)
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 7
        Rectangle { visible: c.dot.a > 0; width: 7; height: 7; radius: 3.5; color: c.dot; anchors.verticalCenter: parent.verticalCenter }
        Icon { visible: c.icon.length > 0; name: c.icon; size: 12; color: label.color; anchors.verticalCenter: parent.verticalCenter }
        Text {
            id: label
            text: c.text
            font.family: theme.ui; font.pixelSize: 12; font.weight: Font.Medium
            color: c.tone === "live" ? theme.ok : c.tone === "acc" ? theme.ink : c.tone === "warn" ? theme.danger : theme.ink2
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
