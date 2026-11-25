import QtQuick

// Segmented chip row. options: [[value, label, count?], ...]
Row {
    id: sg
    property var options: []
    property string value: ""
    signal picked(string value)
    spacing: 6
    Repeater {
        model: sg.options
        delegate: Rectangle {
            required property var modelData
            readonly property bool on: sg.value === modelData[0]
            height: 32
            width: lbl.implicitWidth + (cnt.visible ? cnt.implicitWidth + 6 : 0) + 28
            radius: 16
            activeFocusOnTab: true
            color: on ? theme.ink : (m.containsMouse ? theme.fillHi : theme.fill)
            border.width: activeFocus ? 2 : 0
            border.color: theme.accent
            Row {
                anchors.centerIn: parent
                spacing: 6
                Text { id: lbl; text: modelData[1]; color: on ? theme.inkContrast : theme.ink; font.family: theme.ui; font.pixelSize: 13; font.weight: Font.Medium }
                Text { id: cnt; visible: modelData.length > 2 && modelData[2] !== undefined && modelData[2] !== ""; text: "" + modelData[2]; color: on ? theme.inkContrast : theme.ink3; opacity: 0.7; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
            }
            MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sg.picked(modelData[0]) }
            Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { sg.picked(modelData[0]); e.accepted = true } }
        }
    }
}
