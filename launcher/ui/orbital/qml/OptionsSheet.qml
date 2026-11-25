import QtQuick
import QtQuick.Layouts

// ⋯ Options: everything you can do to an instance or group, kept out of the main view.
Item {
    id: sh
    anchors.fill: parent
    z: 60
    property bool open: false
    property var target: null
    property string page: "main"     // main | export | group
    readonly property var inst: target && target.type === "inst" ? app.instById(target.inst.id) : null
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: theme.durFast } }

    function show(t) { target = t; page = "main"; open = true; list.currentIndex = 0; list.forceActiveFocus() }
    function close() { open = false; app.goTab(app.tabIndex) }
    function rename(i) {
        app.prompt("Rename instance", "Name", i.name, "Rename", (v) => { if (v && v !== i.name) bridge.rename(i.id, v) })
    }
    function askDelete(i) {
        app.confirm("Delete " + i.name + "?", "The instance moves to your trash, with its worlds, screenshots and mods.", "Delete", true, () => bridge.remove(i.id))
    }
    function pickGroup(i) {
        const groups = bridge.groups
        dialogs.choose("Move " + i.name + " to…", [["", "No group"]].concat(groups.map(g => [g, g])).concat([["__new", "New group…"]]), i.group || "", (v) => {
            if (v === "__new") app.prompt("New group", "Group name", "", "Create", (n) => { if (n) bridge.setGroup(i.id, n.trim()) })
            else bridge.setGroup(i.id, v)
        })
    }

    readonly property var actions: {
        if (!target) return []
        if (page === "export") return [
            ["zip", "export", "Orbital / Prism archive (.zip)", "Everything, for another Prism-based launcher"],
            ["mrpack", "box", "Modrinth pack (.mrpack)", "Shareable modpack with download links"],
            ["flame", "box", "CurseForge pack (.zip)", "For the CurseForge app and others"],
            ["back", "back", "Back", ""]]
        if (target.type === "group" && target.all) return [["open", "group", "Browse all", ""]]
        if (target.type === "group") return [
            ["open", "folder", "Open folder", ""],
            ["grename", "edit", "Rename group", ""],
            ["gungroup", "x", "Ungroup all", "Instances stay, the group goes"]]
        const i = inst
        if (!i) return []
        return [
            ["offline", "play", "Play offline", "No sign-in, for when the servers are down"],
            ["playas", "user", "Play as…", "Pick an account for this launch"],
            ["demo", "play", "Play demo", ""],
            ["edit", "edit", "Edit in classic editor", "Version, mods, settings, logs"],
            ["rename", "edit", "Rename", "F2"],
            ["icon", "image", "Change icon", ""],
            ["group", "group", "Move to group", i.group ? "Now in " + i.group : "Not in a group"],
            ["pin", "pin", i.pinned ? "Unpin from front" : "Pin to front", ""],
            ["hero", "image", "Set background image", ""],
            ["folder", "folder", "Open folder", ""],
            ["copy", "copy", "Copy", ""],
            ["export", "export", "Export", ".zip, .mrpack or CurseForge"],
            ["shortcut", "link", "Create shortcut", "Desktop or app menu"],
            ["delete", "trash", "Delete", "Del"]]
    }
    function run(a) {
        const i = inst
        if (a === "export") { page = "export"; list.currentIndex = 0; return }
        if (a === "back") { page = "main"; list.currentIndex = 0; return }
        open = false
        if (a === "offline") bridge.launch(i.id, "offline")
        else if (a === "demo") bridge.launch(i.id, "demo")
        else if (a === "playas") app.openAccounts(null, i.id)
        else if (a === "edit") bridge.edit(i.id, "")
        else if (a === "rename") rename(i)
        else if (a === "icon") bridge.changeIcon(i.id)
        else if (a === "group") pickGroup(i)
        else if (a === "pin") bridge.setPinned(i.id, !i.pinned)
        else if (a === "hero") bridge.pickHeroImage(i.id)
        else if (a === "folder") bridge.openFolder(i.id, "")
        else if (a === "copy") bridge.copy(i.id)
        else if (a === "zip" || a === "mrpack" || a === "flame") bridge.exportInstance(i.id, a)
        else if (a === "shortcut") bridge.createShortcut(i.id)
        else if (a === "delete") askDelete(i)
        else if (a === "open") app.lib.enterGroup(target.gid)
        else if (a === "grename") { const g = target.name; app.prompt("Rename group", "Group name", g, "Rename", (n) => { if (n && n !== g) bridge.renameGroup(g, n.trim()) }) }
        else if (a === "gungroup") { const g = target.name; app.confirm("Ungroup " + g + "?", "Its instances move back to the main row.", "Ungroup", false, () => bridge.renameGroup(g, "")) }
    }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.35); MouseArea { anchors.fill: parent; onClicked: sh.close() } }

    Rectangle {
        id: card
        width: Math.min(460, parent.width - 40)
        height: Math.min(parent.height - 80, head.height + list.contentHeight + 28)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: sh.open ? 0 : 30
        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: theme.dur; easing.type: Easing.OutCubic } }
        radius: 20
        color: theme.glassHi
        border.color: theme.line
        MouseArea { anchors.fill: parent }
        RowLayout {
            id: head
            x: 18; y: 16
            width: parent.width - 36
            height: 52
            spacing: 12
            Rounded {
                Layout.preferredWidth: 44; Layout.preferredHeight: 44; radius: 10
                Art { anchors.fill: parent; inst: sh.inst || (sh.target && sh.target.list ? sh.target.list[0] : null); cols: 12 }
            }
            Column {
                Layout.fillWidth: true
                Text { width: parent.width; text: sh.inst ? sh.inst.name : sh.target ? sh.target.name : ""; color: theme.ink; font.family: theme.display; font.pixelSize: 18; elide: Text.ElideRight }
                Text { text: sh.page === "export" ? "Export as…" : sh.inst ? "Options" : "Group options"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
            }
            IconButton { icon: "x"; size: 32; onClicked: sh.close() }
        }
        ListView {
            id: list
            anchors.top: head.bottom; anchors.topMargin: 8
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.margins: 8
            clip: true
            model: sh.actions
            keyNavigationEnabled: true
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: list.width
                height: modelData[3] ? 52 : 44
                radius: 10
                color: list.currentIndex === index ? theme.tint(theme.accent, 0.22) : am.containsMouse ? theme.hover : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                    spacing: 12
                    Icon { name: modelData[1]; size: 18; color: modelData[0] === "delete" ? theme.danger : theme.ink2 }
                    Column {
                        Layout.fillWidth: true
                        Text { text: modelData[2]; color: modelData[0] === "delete" ? theme.danger : theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium }
                        Text { visible: !!modelData[3]; text: modelData[3] || ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
                    }
                    Icon { visible: modelData[0] === "export"; name: "fwd"; size: 14; color: theme.ink3 }
                }
                MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sh.run(modelData[0]); onEntered: list.currentIndex = index }
            }
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { sh.run(sh.actions[currentIndex][0]); e.accepted = true }
                else if (e.key === Qt.Key_Escape || e.key === Qt.Key_Backspace) { if (sh.page !== "main") { sh.page = "main"; currentIndex = 0 } else sh.close(); e.accepted = true }
                else if (e.key === Qt.Key_Left && sh.page !== "main") { sh.page = "main"; currentIndex = 0; e.accepted = true }
                else if (e.key === Qt.Key_Right && sh.actions[currentIndex][0] === "export") { sh.run("export"); e.accepted = true }
                else e.accepted = true   // modal: swallow
            }
        }
    }
}
