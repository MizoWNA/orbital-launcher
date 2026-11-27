import QtQuick
import QtQuick.Layouts

// Create a desktop / app-menu shortcut for an instance, optionally straight into a world or server.
SheetFrame {
    id: sc
    z: 82
    title: "Create shortcut"
    cardWidth: 560
    bodyHeight: 330
    property string instId: ""
    property var info: ({})
    property string target: "desktop"
    property string kind: "instance"     // instance | world | server
    property string world: ""
    property string account: ""          // "" = whoever is the default when it runs
    property string iconKey: ""
    readonly property bool valid: kind === "instance" || (kind === "world" && world !== "") || (kind === "server" && serverF.text.trim() !== "")
    readonly property var kinds: info.worldsSupported ? [["instance", "Just the instance"], ["world", "A world"], ["server", "A server"]] : [["instance", "Just the instance"], ["server", "A server"]]

    function show(id) {
        const i = dialogsApi.shortcutInfo(id)
        if (!i.ok) return
        instId = id; info = i; target = i.targets[0][0]; kind = "instance"; world = i.worlds.length ? i.worlds[0][0] : ""
        account = ""; iconKey = i.iconKey; nameF.text = ""; serverF.text = ""
        open = true
        Qt.callLater(function () { targetSel.forceActiveFocus() })
    }
    function go() {
        if (!valid) return
        if (dialogsApi.createShortcut(instId, { target: target, name: nameF.text.trim(), kind: kind, world: world, server: serverF.text.trim(), account: account, icon: iconKey })) close()
    }
    readonly property string autoName: info.name ? info.name + (kind === "world" ? " - " + world : kind === "server" && serverF.text.trim() ? " - Server " + serverF.text.trim() : "") : ""

    GridLayout {
        anchors.left: parent.left; anchors.right: parent.right
        columns: 2; columnSpacing: 14; rowSpacing: 12
        Text { text: "Put it on"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
        Select { id: targetSel; options: sc.info.targets || []; value: sc.target; onPicked: (v) => sc.target = v; KeyNavigation.down: nameF }
        Text { text: "Name"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
        Field { id: nameF; Layout.fillWidth: true; implicitHeight: 38; placeholder: sc.autoName; KeyNavigation.down: kindSel; KeyNavigation.up: targetSel }
        Text { text: "Opens"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
        Select { id: kindSel; options: sc.kinds; value: sc.kind; onPicked: (v) => sc.kind = v; KeyNavigation.up: nameF; KeyNavigation.down: sc.kind === "world" ? worldSel : sc.kind === "server" ? serverF : accSel }
        Text { visible: sc.kind !== "instance"; text: sc.kind === "world" ? "World" : "Address"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
        Select { id: worldSel; visible: sc.kind === "world"; options: sc.info.worlds || []; value: sc.world; onPicked: (v) => sc.world = v; KeyNavigation.up: kindSel; KeyNavigation.down: accSel }
        Field { id: serverF; visible: sc.kind === "server"; Layout.fillWidth: true; implicitHeight: 38; placeholder: "play.example.net"; KeyNavigation.up: kindSel; KeyNavigation.down: accSel }
        Text { text: "Account"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
        Select {
            id: accSel
            options: [["", "Default account"]].concat(sc.info.accounts || [])
            value: sc.account; onPicked: (v) => sc.account = v
            KeyNavigation.up: sc.kind === "world" ? worldSel : sc.kind === "server" ? serverF : kindSel; KeyNavigation.down: iconBtn
        }
        Text { text: "Icon"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
        Rectangle {
            id: iconBtn
            width: 48; height: 48; radius: 12; color: im.containsMouse ? theme.fillHi : theme.fill
            activeFocusOnTab: true
            border.width: activeFocus ? 2 : 0; border.color: theme.accent
            KeyNavigation.up: accSel; KeyNavigation.down: okBtn
            Image { anchors.centerIn: parent; width: 32; height: 32; source: sc.iconKey ? "image://orbital/icon/" + encodeURIComponent(sc.iconKey) : ""; sourceSize: Qt.size(64, 64); fillMode: Image.PreserveAspectFit }
            MouseArea { id: im; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sc.pickIcon() }
            Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { sc.pickIcon(); e.accepted = true } }
        }
    }
    function pickIcon() { app.pickIcon(iconKey, function (k) { sc.iconKey = k }, iconBtn) }
    footer: [
        Item { Layout.fillWidth: true },
        Btn { id: cancelBtn; small: true; text: "Cancel"; onClicked: sc.close(); KeyNavigation.right: okBtn; KeyNavigation.up: iconBtn },
        Btn { id: okBtn; small: true; kind: "play"; icon: "link"; text: "Create"; enabled: sc.valid; onClicked: sc.go(); KeyNavigation.left: cancelBtn; KeyNavigation.up: iconBtn }
    ]
}
