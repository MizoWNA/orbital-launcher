import QtQuick
import QtQuick.Layouts

// Icon picker (replaces the classic icon dialog): search, category, add / remove custom icons.
SheetFrame {
    id: ip
    z: 85
    title: "Choose an icon"
    cardWidth: 640
    bodyHeight: 380
    property var all: []
    property string cat: "all"
    property string query: ""
    property string current: ""
    property var cb: null
    readonly property var shown: {
        const q = query.trim().toLowerCase()
        return all.filter(i => (cat === "all" || i.cat === cat) && (!q || i.name.toLowerCase().indexOf(q) >= 0 || i.key.toLowerCase().indexOf(q) >= 0))
    }
    readonly property var sel: { for (const i of all) if (i.key === current) return i; return null }

    // pick(currentKey, callback(key), focusBackTo)
    function pick(key, f, back) {
        all = dialogsApi.icons(); cat = "all"; query = ""; search.text = ""; current = key; cb = f; returnTo = back || null
        open = true
        Qt.callLater(function () {
            for (let i = 0; i < shown.length; i++) if (shown[i].key === key) grid.currentIndex = i
            grid.positionViewAtIndex(Math.max(0, grid.currentIndex), GridView.Center)
            grid.forceActiveFocus()
        })
    }
    function choose() {
        if (!current) return
        const f = cb
        close()
        if (f) f(current)
    }
    Connections { target: dialogsApi; function onIconsChanged() { ip.all = dialogsApi.icons() } }

    ColumnLayout {
        anchors.fill: parent; spacing: 10
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            Field { id: search; Layout.fillWidth: true; implicitHeight: 38; icon: "search"; placeholder: "Search icons"; onEdited: ip.query = text; KeyNavigation.right: catSel; KeyNavigation.down: grid
                input.Keys.onDownPressed: grid.forceActiveFocus() }
            Select {
                id: catSel
                options: [["all", "All"], ["modern", "Modern"], ["legacy", "Legacy"], ["modpacks", "Modpacks"], ["custom", "Custom"]]
                value: ip.cat
                onPicked: (v) => ip.cat = v
                KeyNavigation.left: search; KeyNavigation.down: grid
            }
        }
        GridView {
            id: grid
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true
            cellWidth: 60; cellHeight: 60
            readonly property int perRow: Math.max(1, Math.floor(width / cellWidth))
            model: ip.shown
            keyNavigationEnabled: true
            boundsBehavior: Flickable.StopAtBounds
            onCurrentIndexChanged: if (currentIndex >= 0 && currentIndex < ip.shown.length && activeFocus) ip.current = ip.shown[currentIndex].key
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: grid.cellWidth - 6; height: grid.cellHeight - 6; radius: 12
                color: ip.current === modelData.key ? theme.tint(theme.accent, 0.3) : cm.containsMouse ? theme.fillHi : theme.fill
                border.width: grid.activeFocus && grid.currentIndex === index ? 2 : (ip.current === modelData.key ? 1 : 0)
                border.color: theme.accent
                Image { anchors.centerIn: parent; width: 36; height: 36; source: "image://orbital/icon/" + encodeURIComponent(modelData.key); sourceSize: Qt.size(72, 72); asynchronous: true; fillMode: Image.PreserveAspectFit }
                MouseArea {
                    id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: { grid.currentIndex = index; ip.current = modelData.key }
                    onDoubleClicked: { ip.current = modelData.key; ip.choose() }
                }
            }
            Text { anchors.centerIn: parent; visible: ip.shown.length === 0; text: "No icons match"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 14 }
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { ip.choose(); e.accepted = true }
                else if (e.key === Qt.Key_Up && currentIndex < perRow) { search.input.forceActiveFocus(); e.accepted = true }
                else if (e.key === Qt.Key_Down && currentIndex + perRow >= count) { okBtn.forceActiveFocus(); e.accepted = true }
                else if (e.key === Qt.Key_Delete && ip.sel && ip.sel.removable) { ip.askRemove(); e.accepted = true }
            }
        }
        Text {
            Layout.fillWidth: true
            text: ip.sel ? ip.sel.name + (ip.sel.removable ? "" : "  ·  built in") : "Pick an icon"
            color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight
        }
    }
    function askRemove() {
        const k = current
        app.confirm("Remove this icon?", "It moves to the trash. Instances using it fall back to the default icon.", "Remove", true, function () { dialogsApi.removeIcon(k) }, function () { grid.forceActiveFocus() })
    }
    footer: [
        Btn { id: addBtn; small: true; icon: "plus"; text: "Add icons"; onClicked: dialogsApi.addIcons(); KeyNavigation.right: remBtn; KeyNavigation.up: grid },
        Btn { id: remBtn; small: true; icon: "trash"; text: "Remove"; enabled: !!ip.sel && ip.sel.removable; onClicked: ip.askRemove(); KeyNavigation.left: addBtn; KeyNavigation.right: folderBtn; KeyNavigation.up: grid },
        Btn { id: folderBtn; small: true; icon: "folder"; text: "Folder"; onClicked: dialogsApi.openIconFolder(ip.current); KeyNavigation.left: remBtn; KeyNavigation.right: cancelBtn; KeyNavigation.up: grid },
        Item { Layout.fillWidth: true },
        Btn { id: cancelBtn; small: true; text: "Cancel"; onClicked: ip.close(); KeyNavigation.left: folderBtn; KeyNavigation.right: okBtn; KeyNavigation.up: grid },
        Btn { id: okBtn; small: true; kind: "play"; icon: "check"; text: "Choose"; enabled: ip.current !== ""; onClicked: ip.choose(); KeyNavigation.left: cancelBtn; KeyNavigation.up: grid }
    ]
}
