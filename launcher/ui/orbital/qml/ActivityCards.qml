import QtQuick
import QtQuick.Layouts

// Bottom card strip on the Library home: modpack update, worlds, screenshots (or group members / starters).
ListView {
    id: cards
    property var item: null
    property var inst: null
    orientation: ListView.Horizontal
    spacing: 12
    implicitHeight: 66
    clip: false
    interactive: contentWidth > width
    boundsBehavior: Flickable.StopAtBounds

    readonly property var upd: inst ? app.updates[inst.id] : null
    model: {
        const out = []
        if (!item) return out
        if (item.type === "inst" && inst) {
            if (inst.managed) {
                if (upd && upd.available) out.push({ icon: "arrowup", acc: true, title: "Update to " + upd.latest, sub: (upd.behind > 1 ? upd.behind + " versions behind" : "New version") + " · tap to review", act: "pack" })
                else out.push({ icon: "check", title: "Modpack up to date", sub: (inst.packName || inst.name) + " " + (inst.packVersion || ""), act: "pack" })
            }
            out.push({ icon: "world", title: inst.worldCount ? inst.worldCount + (inst.worldCount > 1 ? " worlds" : " world") : "No worlds yet", sub: inst.lastWorld ? "Last: " + inst.lastWorld : "Create one in game", act: "worlds" })
            if (inst.screenshotCount) out.push({ shot: true, title: inst.screenshotCount + " screenshots", sub: "Newest: " + bridge.formatRelative(inst.latestScreenshotDate || inst.lastLaunch), act: "shots" })
            out.push({ icon: "puzzle", title: inst.modCount ? inst.modCount + " mods" : "No mods", sub: inst.modCount ? "Manage content" : "Add mods from Discover", act: "mods" })
        } else if (item.type === "group") {
            item.list.slice(0, 4).forEach(i => out.push({ art: i, title: i.name, sub: bridge.formatRelative(i.lastLaunch), act: "inst:" + i.id }))
        } else {
            out.push({ icon: "search", acc: true, title: "Browse modpacks", sub: "CurseForge, Modrinth, FTB…", act: "discover" })
            out.push({ icon: "cube", title: "Blank instance", sub: "Pick a version and loader", act: "blank" })
            out.push({ icon: "file", title: "Import", sub: ".zip, .mrpack or a folder", act: "import" })
            out.push({ icon: "swap", title: "From another launcher", sub: "FTB App, CurseForge, Modrinth…", act: "other" })
        }
        return out
    }
    delegate: Rectangle {
        required property var modelData
        width: 258; height: 66
        radius: 12
        color: cm.containsMouse ? Qt.rgba(30/255, 36/255, 52/255, 0.7) : theme.glass
        border.color: theme.line
        RowLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 12
            Rectangle {
                visible: !modelData.shot && !modelData.art
                Layout.preferredWidth: 44; Layout.preferredHeight: 44
                radius: 10
                color: modelData.acc ? theme.tint(theme.accent, 0.3) : Qt.rgba(1, 1, 1, 0.08)
                Icon { anchors.centerIn: parent; name: modelData.icon || ""; size: 22; color: modelData.acc ? theme.ink : theme.ink2 }
            }
            Art {
                visible: !!modelData.shot || !!modelData.art
                Layout.preferredWidth: 78; Layout.preferredHeight: 44
                inst: modelData.art ? modelData.art : (modelData.shot ? cards.inst : null)
                cols: 26
            }
            Column {
                Layout.fillWidth: true
                spacing: 2
                Text { width: parent.width; text: modelData.title; color: theme.ink; font.family: theme.ui; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight }
                Text { width: parent.width; text: modelData.sub; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight }
            }
        }
        MouseArea {
            id: cm
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: {
                const a = modelData.act
                if (a === "pack") lib.openHub("version")
                else if (a === "worlds") lib.openHub("worlds")
                else if (a === "shots") lib.openHub("shots")
                else if (a === "mods") lib.openHub("mods")
                else if (a.indexOf("inst:") === 0) lib.selectInstance(a.slice(5))
                else if (a === "discover") app.discover("modpack", "")
                else if (a === "blank") bridge.addInstance("vanilla")
                else if (a === "import") bridge.importFile()
                else if (a === "other") bridge.addInstance("import_ftb")
            }
        }
    }
}
