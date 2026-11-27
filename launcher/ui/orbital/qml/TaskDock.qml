import QtQuick
import QtQuick.Layouts

// Floating download / task pill. Click to expand into a list with progress and cancel.
Item {
    id: dock
    property bool expanded: false
    anchors.right: parent.right
    anchors.rightMargin: theme.side
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 56
    width: expanded ? 380 : pill.width
    height: expanded ? panel.height : pill.height
    visible: orbitalTasks.count > 0 || expanded
    z: 40

    Repeater { id: peek; model: orbitalTasks; delegate: Item { required property string title; required property string status } }
    readonly property var head: peek.count > 0 ? peek.itemAt(0) : null

    Rectangle {
        id: pill
        visible: !dock.expanded
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 54
        width: Math.min(420, pr.implicitWidth + 30)
        radius: 27
        color: theme.glassHi
        border.color: theme.line
        RowLayout {
            id: pr
            anchors.fill: parent
            anchors.leftMargin: 9; anchors.rightMargin: 18
            spacing: 12
            Item {
                Layout.preferredWidth: 36; Layout.preferredHeight: 36
                Canvas {
                    id: ring
                    anchors.fill: parent
                    property real p: orbitalTasks.overallProgress
                    onPChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d"); c.reset()
                        c.lineWidth = 3; c.strokeStyle = "rgba(255,255,255,0.15)"
                        c.beginPath(); c.arc(18, 18, 15, 0, Math.PI * 2); c.stroke()
                        c.strokeStyle = theme.accent
                        c.beginPath(); c.arc(18, 18, 15, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * (p < 0 ? 0.25 : p)); c.stroke()
                    }
                    RotationAnimation on rotation { running: ring.p < 0 && dock.visible && theme.motion; from: 0; to: 360; duration: 1200; loops: Animation.Infinite }
                }
                Icon { anchors.centerIn: parent; name: "dl"; size: 16; color: theme.ink }
            }
            Column {
                Layout.fillWidth: true
                Text { text: dock.head ? dock.head.title : ""; color: theme.ink; font.family: theme.ui; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; width: Math.min(implicitWidth, 300) }
                Text { text: orbitalTasks.activeCount > 1 ? orbitalTasks.activeCount + " tasks running" : (dock.head ? dock.head.status : ""); color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight; width: Math.min(implicitWidth, 300) }
            }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: dock.expanded = true }
    }

    Rectangle {
        id: panel
        visible: dock.expanded
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 380
        height: Math.min(420, col.implicitHeight + 24)
        radius: 18
        color: theme.glassHi
        border.color: theme.line
        ColumnLayout {
            id: col
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                Text { text: "Downloads & tasks"; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.DemiBold; Layout.fillWidth: true }
                IconButton { icon: "x"; size: 30; onClicked: dock.expanded = false }
            }
            Text { visible: listView.count === 0; text: "Nothing running."; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
            ListView {
                id: listView
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(340, contentHeight)
                clip: true
                spacing: 8
                model: orbitalTasks
                delegate: Rectangle {
                    required property string title
                    required property string status
                    required property real progress
                    required property bool indeterminate
                    required property string state
                    required property string error
                    required property bool canAbort
                    required property int taskId
                    width: listView.width
                    height: 62
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.05)
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 4
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: title; color: theme.ink; font.family: theme.ui; font.pixelSize: 13; font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                            Text {
                                visible: state === "running" && canAbort || state !== "running"
                                text: state === "running" ? "Cancel" : "Dismiss"
                                color: theme.ink2; font.family: theme.ui; font.pixelSize: 12
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: state === "running" ? orbitalTasks.abort(taskId) : orbitalTasks.dismiss(taskId) }
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true; height: 4; radius: 2; color: Qt.rgba(1, 1, 1, 0.12)
                            Rectangle { height: parent.height; radius: 2; width: parent.width * (indeterminate ? 0.3 : progress); color: state === "failed" ? theme.danger : state === "succeeded" ? theme.ok : theme.accent
                                SequentialAnimation on x { running: indeterminate && theme.motion; loops: Animation.Infinite; NumberAnimation { from: 0; to: listView.width * 0.7; duration: 900 } NumberAnimation { to: 0; duration: 900 } } }
                        }
                        Text { text: state === "failed" ? error : status; color: state === "failed" ? theme.danger : theme.ink3; font.family: theme.ui; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                    }
                }
            }
        }
    }
}
