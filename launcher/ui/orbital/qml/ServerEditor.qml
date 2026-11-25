import QtQuick
import QtQuick.Layouts

// Add / edit a server: name, address and (when adding) which instance it goes to.
// Parented to the app root so it floats above whichever page opened it.
FocusScope {
    id: ed
    parent: app
    anchors.fill: parent
    z: 71
    property bool open: false
    property bool adding: true
    property string instId: ""
    property bool pickInstance: false
    property int index: -1
    property var cb: null
    property Item returnTo: null
    readonly property bool valid: addr.text.trim().length > 0
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: theme.durFast } }

    // scope: instance id when fixed, "" to let the user choose
    function add(scope, then) { start(true, scope, -1, "", "", then) }
    function edit(id, idx, name, address, then) { start(false, id, idx, name, address, then) }
    function start(isAdd, id, idx, name, address, then) {
        returnTo = Window.activeFocusItem
        adding = isAdd; index = idx; cb = then
        pickInstance = isAdd && !id
        if (pickInstance) {
            const l = bridge.instances.slice().sort((a, b) => (b.lastLaunch || 0) - (a.lastLaunch || 0))
            instId = l.length ? l[0].id : ""
        } else instId = id
        nameField.text = name; addr.text = address
        open = true
        addr.input.forceActiveFocus()
        addr.input.selectAll()
    }
    function close() {
        open = false
        if (returnTo) returnTo.forceActiveFocus()
    }
    function save() {
        if (!valid) { addr.input.forceActiveFocus(); return }
        const a = addr.text.trim(), n = nameField.text.trim() || a
        const f = cb
        if (adding) bridge.addServer(instId, n, a); else bridge.editServer(instId, index, n, a)
        close()
        if (f) f(instId, a)
    }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.5); MouseArea { anchors.fill: parent; onClicked: ed.close() } }
    Rectangle {
        width: Math.min(480, parent.width - 40)
        height: col.implicitHeight + 44
        anchors.centerIn: parent
        radius: 20
        color: theme.glassHi
        border.color: theme.line
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            id: col
            x: 22; y: 22; width: parent.width - 44
            spacing: 12
            Text { text: ed.adding ? "Add a server" : "Edit server"; color: theme.ink; font.family: theme.display; font.pixelSize: 20 }
            Text { visible: ed.pickInstance; text: "Add to"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
            Select {
                id: instSel
                visible: ed.pickInstance
                host: ed
                Layout.preferredWidth: 320
                options: bridge.instances.map(i => [i.id, i.name])
                value: ed.instId
                onPicked: (v) => { ed.instId = v; addr.input.forceActiveFocus() }
            }
            Text { text: "Address"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
            Field { id: addr; Layout.fillWidth: true; placeholder: "play.example.net or 192.168.1.40:25565"; mono: true; clearOnEscape: false
                    onAccepted: nameField.input.forceActiveFocus(); KeyNavigation.down: nameField }
            Text { text: "Name"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
            Field { id: nameField; Layout.fillWidth: true; placeholder: addr.text.trim() || "Minecraft Server"; clearOnEscape: false
                    onAccepted: ed.save(); KeyNavigation.up: addr }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 10
                Item { Layout.fillWidth: true }
                Btn { id: cancelBtn; small: true; text: "Cancel"; onClicked: ed.close(); KeyNavigation.right: saveBtn }
                Btn { id: saveBtn; small: true; kind: "play"; enabled: ed.valid; text: ed.adding ? "Add" : "Save"; onClicked: ed.save(); KeyNavigation.left: cancelBtn }
            }
        }
    }
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Escape) ed.close()
        else if (e.key === Qt.Key_Down && nameField.activeFocus) saveBtn.forceActiveFocus()
        else if (e.key === Qt.Key_Up && (saveBtn.activeFocus || cancelBtn.activeFocus)) nameField.input.forceActiveFocus()
        else if (e.key === Qt.Key_Left || e.key === Qt.Key_Right) { e.accepted = false; return }
        e.accepted = true
    }
}
