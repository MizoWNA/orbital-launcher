import QtQuick
import QtQuick.Layouts

// The hub's Screenshots tab: this instance's gallery, with the full viewer, rename and Imgur upload.
ColumnLayout {
    id: p
    property string instId: ""
    property var shots: []
    spacing: 14
    function reload() { shots = instId ? bridge.screenshots(instId) : [] }
    function takeFocus() { if (shots.length) grid.takeFocus(); else folderBtn.forceActiveFocus() }
    onInstIdChanged: reload()
    Component.onCompleted: reload()
    Connections { target: bridge; function onScreenshotsChanged() { p.reload() } }

    RowLayout {
        spacing: 10
        Btn { id: folderBtn; small: true; icon: "folder"; text: "Screenshots folder"; onClicked: bridge.openFolder(p.instId, "screenshots"); KeyNavigation.right: selBtn; KeyNavigation.down: grid }
        Btn { id: selBtn; small: true; visible: p.shots.length > 0; icon: "check"; text: grid.selectMode ? "Done" : "Select"; kind: grid.selectMode ? "accent" : "sec"
              onClicked: { if (grid.selectMode) grid.clearSelection(); else grid.selectMode = true }
              KeyNavigation.left: folderBtn; KeyNavigation.down: grid }
        Text { visible: p.shots.length > 0; text: p.shots.length + (p.shots.length === 1 ? " screenshot" : " screenshots"); color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
    }
    ShotGrid {
        id: grid
        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(120, Math.min(grid.contentH, 600))
        visible: p.shots.length > 0
        embedded: true
        shots: p.shots
        showInstance: false
        KeyNavigation.up: folderBtn
    }
    Text { visible: p.shots.length === 0; text: "No screenshots yet. Press F2 in game to take one."; color: theme.ink2; font.family: theme.ui; font.pixelSize: 14 }
}
