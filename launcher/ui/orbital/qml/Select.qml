import QtQuick

// Compact dropdown. options: [[value, label, sublabel?], ...]. The list pops over everything in `host`.
Rectangle {
    id: s
    property var options: []
    property var value: ""
    property string placeholder: "Choose…"
    property Item host: app
    signal picked(var value)
    readonly property int curIdx: { for (let i = 0; i < options.length; i++) if (options[i][0] === value) return i; return -1 }
    implicitHeight: 34
    implicitWidth: Math.min(360, Math.max(120, lbl.implicitWidth + 50))
    radius: 17
    activeFocusOnTab: true
    color: m.containsMouse ? theme.fillHi : theme.fill
    border.width: activeFocus ? 2 : 0
    border.color: theme.accent
    Text {
        id: lbl
        anchors.left: parent.left; anchors.leftMargin: 14
        anchors.right: chev.left; anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        text: s.curIdx >= 0 ? s.options[s.curIdx][1] : s.placeholder
        color: theme.ink; font.family: theme.ui; font.pixelSize: 13; font.weight: Font.Medium
        elide: Text.ElideRight
    }
    Icon { id: chev; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; name: "down"; size: 14; color: theme.ink2 }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: s.openList() }
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { s.openList(); e.accepted = true } }

    function openList() {
        const p = s.mapToItem(s.host, 0, s.height + 6)
        pop.createObject(s.host, { px: Math.min(p.x, s.host.width - 340), py: Math.min(p.y, s.host.height - Math.min(360, s.options.length * 40 + 12) - 10) })
    }
    Component {
        id: pop
        Item {
            id: pp
            parent: s.host
            width: s.host.width; height: s.host.height
            x: 0; y: 0
            z: 200
            property real px: 0
            property real py: 0
            Component.onCompleted: { lv.currentIndex = Math.max(0, s.curIdx); lv.forceActiveFocus() }
            MouseArea { anchors.fill: parent; onClicked: pp.destroy() }
            Rectangle {
                x: pp.px; y: pp.py
                width: Math.max(s.width, 260)
                height: Math.min(360, lv.contentHeight + 12)
                radius: 14
                color: theme.glassHi
                border.color: theme.line
                ListView {
                    id: lv
                    anchors.fill: parent; anchors.margins: 6
                    clip: true
                    model: s.options
                    keyNavigationEnabled: true
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: lv.width; height: modelData[2] ? 46 : 36; radius: 8
                        color: lv.currentIndex === index ? theme.tint(theme.accent, 0.22) : om.containsMouse ? theme.hover : "transparent"
                        Column {
                            anchors.verticalCenter: parent.verticalCenter; x: 12; width: parent.width - 40
                            Text { width: parent.width; text: modelData[1]; color: theme.ink; font.family: theme.ui; font.pixelSize: 13; elide: Text.ElideRight }
                            Text { visible: !!modelData[2]; width: parent.width; text: modelData[2] || ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 11; elide: Text.ElideRight }
                        }
                        Icon { visible: modelData[0] === s.value; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; name: "check"; size: 14; color: theme.ok }
                        MouseArea { id: om; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { s.picked(modelData[0]); pp.destroy(); s.forceActiveFocus() } }
                    }
                    Keys.onPressed: (e) => {
                        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { s.picked(s.options[currentIndex][0]); pp.destroy(); s.forceActiveFocus(); e.accepted = true }
                        else if (e.key === Qt.Key_Escape) { pp.destroy(); s.forceActiveFocus(); e.accepted = true }
                    }
                }
            }
        }
    }
}
