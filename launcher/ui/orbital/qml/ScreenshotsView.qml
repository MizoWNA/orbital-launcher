import QtQuick
import QtQuick.Layouts

// Every screenshot from every instance, newest first, grouped by day.
FocusScope {
    id: sv
    property var shots: []
    property string filter: ""     // instance id or ""
    property bool newestFirst: true
    function takeFocus() { grid.takeFocus() }
    function reload() { shots = bridge.allScreenshots() }
    Component.onCompleted: reload()
    onVisibleChanged: if (visible) reload()
    Connections { target: bridge; function onScreenshotsChanged() { sv.reload() } }
    readonly property var shown: {
        const l = filter ? shots.filter(s => s.instanceId === filter) : shots
        return newestFirst ? l : l.slice().reverse()
    }
    readonly property var withShots: { const m = {}; shots.forEach(s => m[s.instanceId] = (m[s.instanceId] || 0) + 1); return m }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 16
        spacing: 14
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text { text: "Screenshots"; color: theme.ink; font.family: theme.display; font.pixelSize: 26; font.weight: Font.Light }
            Text { Layout.leftMargin: 10; text: sv.shown.length + " from " + (sv.filter ? "one instance" : Object.keys(sv.withShots).length + (Object.keys(sv.withShots).length === 1 ? " instance" : " instances")); color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; Layout.alignment: Qt.AlignBottom; Layout.bottomMargin: 5 }
            Item { Layout.fillWidth: true }
            Select {
                id: sel
                options: [["", "All instances"]].concat(bridge.instances.filter(i => sv.withShots[i.id]).map(i => [i.id, i.name, sv.withShots[i.id] + " screenshots"]))
                value: sv.filter
                onPicked: (v) => sv.filter = v
                KeyNavigation.right: sortBtn; KeyNavigation.down: grid
            }
            Btn { id: sortBtn; small: true; icon: "sort"; text: sv.newestFirst ? "Newest first" : "Oldest first"; onClicked: sv.newestFirst = !sv.newestFirst
                  KeyNavigation.right: selBtn; KeyNavigation.left: sel; KeyNavigation.down: grid }
            Btn { id: selBtn; small: true; icon: "check"; text: grid.selectMode ? "Done" : "Select"; kind: grid.selectMode ? "accent" : "sec"
                  onClicked: { if (grid.selectMode) grid.clearSelection(); else grid.selectMode = true }
                  KeyNavigation.right: folderBtn; KeyNavigation.left: sortBtn; KeyNavigation.down: grid }
            Btn { id: folderBtn; small: true; visible: !!sv.filter; icon: "folder"; text: "Folder"; onClicked: bridge.openFolder(sv.filter, "screenshots"); KeyNavigation.left: selBtn; KeyNavigation.down: grid }
        }
        ShotGrid {
            id: grid
            Layout.fillWidth: true
            Layout.fillHeight: true
            shots: sv.shown
            showInstance: true
            visible: sv.shown.length > 0
            KeyNavigation.up: sel
        }
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: 200
            visible: sv.shown.length === 0
            Column {
                anchors.centerIn: parent; spacing: 12
                Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "image"; size: 44; color: theme.ink3 }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "No screenshots yet"; color: theme.ink; font.family: theme.display; font.pixelSize: 18 }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Press F2 in game to take one."; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
            }
        }
    }
}
