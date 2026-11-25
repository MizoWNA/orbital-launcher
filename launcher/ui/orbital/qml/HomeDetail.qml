import QtQuick
import QtQuick.Layouts

// Title, chips, stats and actions for the focused tile.
ColumnLayout {
    id: d
    property var item: null
    property var inst: null
    spacing: 14
    function focusManage() { if (manageBtn.visible) manageBtn.forceActiveFocus(); else focusActions() }
    function focusActions() { if (playBtn.visible) playBtn.forceActiveFocus(); else if (groupBtn.visible) groupBtn.forceActiveFocus() }
    readonly property var upd: inst ? app.updates[inst.id] : null

    Text {
        Layout.fillWidth: true
        text: !d.item ? "" : d.item.type === "inst" ? (d.inst ? d.inst.name : "") : d.item.type === "group" ? d.item.name : "New instance"
        color: theme.ink
        font.family: theme.display
        font.weight: Font.Light
        font.pixelSize: Math.max(26, Math.min(58, app.width * 0.044, app.height * 0.06))
        font.letterSpacing: -0.6
        wrapMode: Text.WordWrap
        maximumLineCount: app.height < 760 ? 1 : 2
        elide: Text.ElideRight
        lineHeight: 1.04
    }

    // ---- instance
    Flow {
        visible: !!d.inst
        Layout.fillWidth: true
        spacing: 8
        Chip { visible: !!d.inst && d.inst.running; text: "Running"; dot: theme.ok; tone: "live" }
        Chip { visible: !!d.inst && d.inst.crashed && !d.inst.running; text: "Crashed last time"; tone: "warn" }
        Chip { text: d.inst ? d.inst.loader + (d.inst.loaderVersion ? " " + d.inst.loaderVersion : "") : ""; dot: d.inst ? app.loaderColor(d.inst.loader) : "transparent" }
        Chip { text: d.inst ? "Minecraft " + d.inst.mcVersion : "" }
        Chip {
            // Java from the shared runtime library: fetched ahead of time so Play never waits on it
            readonly property var j: d.inst && d.inst.java ? d.inst.java : null
            visible: !!j && j.major > 0 && j.state !== "off" && j.state !== "unknown"
            text: !j ? "" : j.state === "installing" ? "Getting Java " + j.major + "…" : j.state === "missing" ? "Java " + j.major + " · Get now"
                : j.state === "manual" ? "Custom Java" : "Java " + j.major
            dot: j && j.state === "ready" ? theme.ok : "transparent"
            icon: j && j.state === "missing" ? "dl" : ""
            tone: j && j.state === "installing" ? "acc" : ""
            MouseArea {
                anchors.fill: parent
                enabled: !!parent.j && parent.j.state === "missing"
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: bridge.ensureJava(d.inst.id)
            }
        }
        Chip { visible: !!d.inst && d.inst.managed; text: d.inst ? (d.inst.packType === "flame" ? "CurseForge" : d.inst.packType === "modrinth" ? "Modrinth" : d.inst.packType) + (d.inst.packVersion ? " · " + d.inst.packVersion : "") : "" }
        Chip { visible: !!d.upd && d.upd.available; text: d.upd ? "Update to " + d.upd.latest : ""; icon: "arrowup"; tone: "acc" }
    }
    Flow {
        visible: !!d.inst
        Layout.fillWidth: true
        spacing: 44
        Stat { k: "Time played"; v: d.inst ? (d.inst.playtime > 0 ? bridge.formatDuration(d.inst.playtime) : "Not yet") : "" }
        Stat { k: "Mods"; v: d.inst ? (d.inst.modCount > 0 ? d.inst.modCount : "None") : "" }
        Stat { k: "Last played"; v: d.inst ? bridge.formatRelative(d.inst.lastLaunch) : "" }
    }
    Flow {
        visible: !!d.inst
        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 10
        Btn {
            id: playBtn
            kind: d.inst && d.inst.running ? "sec" : "play"
            icon: d.inst && d.inst.running ? "stop" : "play"
            text: d.inst && d.inst.running ? "Stop" : "Play"
            enabled: !!d.inst && (d.inst.canLaunch || d.inst.running)
            onClicked: lib.activate()
            KeyNavigation.right: manageBtn
            Keys.onUpPressed: lib.takeFocus()
            Keys.onDownPressed: if (lib.curInst) lib.openHub()
            Keys.onEscapePressed: lib.takeFocus()
        }
        Btn {
            id: manageBtn
            icon: "down"; text: "Manage"
            onClicked: lib.openHub()
            KeyNavigation.left: playBtn; KeyNavigation.right: acctBtn2
            Keys.onUpPressed: lib.takeFocus()
            Keys.onDownPressed: if (lib.curInst) lib.openHub()
            Keys.onEscapePressed: lib.takeFocus()
        }
        Btn {
            id: acctBtn2
            kind: "round"
            onClicked: app.openAccounts(acctBtn2, d.inst ? d.inst.id : "")
            KeyNavigation.left: manageBtn; KeyNavigation.right: moreBtn
            Keys.onUpPressed: lib.takeFocus()
            Keys.onDownPressed: if (lib.curInst) lib.openHub()
            Keys.onEscapePressed: lib.takeFocus()
            Avatar { anchors.centerIn: parent; size: 26; account: bridge.defaultAccount }
            ToolTipLite { text: "Play as…"; shown: false }
        }
        Btn {
            id: moreBtn
            kind: "round"; icon: "more"
            onClicked: app.openOptions(lib.cur)
            KeyNavigation.left: acctBtn2
            Keys.onUpPressed: lib.takeFocus()
            Keys.onDownPressed: if (lib.curInst) lib.openHub()
            Keys.onEscapePressed: lib.takeFocus()
        }
    }

    // ---- group
    Flow {
        visible: !!d.item && d.item.type === "group"
        Layout.fillWidth: true
        spacing: 8
        readonly property int ups: d.item && d.item.list ? d.item.list.filter(i => app.updates[i.id] && app.updates[i.id].available).length : 0
        Chip { text: d.item && d.item.list ? d.item.list.length + " instances" : "" }
        Chip { visible: parent.ups > 0; text: parent.ups + (parent.ups > 1 ? " updates" : " update"); icon: "arrowup"; tone: "acc" }
    }
    Flow {
        visible: !!d.item && d.item.type === "group"
        Layout.fillWidth: true
        spacing: 44
        readonly property var list: d.item && d.item.list ? d.item.list : []
        Stat { k: "Time played"; v: bridge.formatDuration(parent.list.reduce((a, i) => a + i.playtime, 0)) }
        Stat { k: "Mods installed"; v: parent.list.reduce((a, i) => a + (i.modCount || 0), 0) }
        Stat { k: "Most recent"; v: parent.list.length ? parent.list[0].name : "" }
    }
    Flow {
        visible: !!d.item && d.item.type === "group"
        spacing: 10
        Btn { id: groupBtn; kind: "play"; icon: d.item && d.item.all ? "group" : "folder"; text: d.item && d.item.all ? "Browse all" : "Open folder"; onClicked: lib.enterGroup(d.item.gid); KeyNavigation.right: gMore; Keys.onUpPressed: lib.takeFocus() }
        Btn { id: gMore; visible: !(d.item && d.item.all); kind: "round"; icon: "more"; onClicked: app.openOptions(d.item); KeyNavigation.left: groupBtn; Keys.onUpPressed: lib.takeFocus() }
    }

    // ---- new
    Text {
        visible: !!d.item && d.item.type === "new"
        Layout.fillWidth: true
        Layout.maximumWidth: 560
        text: "Start from a modpack, a blank game, a file you already have, or another launcher's instances."
        color: theme.ink2; font.family: theme.ui; font.pixelSize: 15; wrapMode: Text.WordWrap; lineHeight: 1.4
    }
    Flow {
        visible: !!d.item && d.item.type === "new"
        spacing: 10
        Btn { kind: "play"; icon: "search"; text: "Browse modpacks"; onClicked: app.discover("modpack", "") }
        Btn { icon: "cube"; text: "Blank"; onClicked: bridge.addInstance("vanilla") }
        Btn { icon: "file"; text: "Import"; onClicked: bridge.importFile() }
    }

    component Stat: Column {
        property string k
        property var v
        spacing: 5
        Text { text: k; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
        Text { text: "" + v; color: theme.ink; font.family: theme.display; font.pixelSize: 22; font.features: { "tnum": 1 } }
    }
}
