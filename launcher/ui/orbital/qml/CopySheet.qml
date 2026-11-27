import QtQuick
import QtQuick.Layouts

// Copy an instance: name / group / icon, what to bring along, and how (full copy, reflink, hard or symbolic links).
SheetFrame {
    id: cp
    z: 82
    title: "Copy instance"
    cardWidth: 600
    bodyHeight: 470
    property string instId: ""
    property var info: ({})
    property string iconKey: ""
    property string group: ""
    property string link: "copy"
    property bool recursive: false
    property bool dontLinkSaves: false
    property var what: ({ saves: true, playtime: true, options: true, resourcepacks: true, shaders: true, servers: true, mods: true, screenshots: true })
    readonly property var whatRows: [["saves", "Saves"], ["playtime", "Playtime"], ["options", "Game options"], ["resourcepacks", "Resource packs"],
                                     ["shaders", "Shader packs"], ["servers", "Servers"], ["mods", "Mods"], ["screenshots", "Screenshots"]]
    readonly property var linkOptions: {
        const o = [["copy", "Copy everything"]]
        if (info.cloneSupported) o.push(["clone", "Reflink (instant, no extra space)"])
        if (info.linkSupported) { o.push(["hard", "Hard links"]); o.push(["sym", "Symbolic links"]) }
        return o
    }
    readonly property bool valid: nameF.text.trim() !== ""

    function show(id) {
        const i = dialogsApi.copyInfo(id)
        if (!i.ok) return
        instId = id; info = i; iconKey = i.iconKey; group = i.group; link = "copy"; recursive = false; dontLinkSaves = false
        what = { saves: true, playtime: true, options: true, resourcepacks: true, shaders: true, servers: true, mods: true, screenshots: true }
        nameF.text = i.name
        open = true
        Qt.callLater(function () { nameF.forceActiveFocus() })
    }
    function setWhat(k, v) { const w = Object.assign({}, what); w[k] = v; what = w }
    function go() {
        if (!valid) return
        const o = Object.assign({}, what)
        o.name = nameF.text.trim(); o.group = group; o.icon = iconKey; o.link = link; o.recursive = recursive; o.dontLinkSaves = dontLinkSaves
        if (dialogsApi.copyInstance(instId, o)) close()
    }
    function pickIcon() { app.pickIcon(iconKey, function (k) { cp.iconKey = k }, iconBtn) }

    ColumnLayout {
        anchors.left: parent.left; anchors.right: parent.right
        spacing: 12
        GridLayout {
            Layout.fillWidth: true
            columns: 2; columnSpacing: 14; rowSpacing: 10
            Text { text: "Name"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
            RowLayout {
                Layout.fillWidth: true; spacing: 10
                Field { id: nameF; Layout.fillWidth: true; implicitHeight: 38; onAccepted: cp.go(); KeyNavigation.down: groupSel }
                Rectangle {
                    id: iconBtn
                    width: 40; height: 40; radius: 10; color: im.containsMouse ? theme.fillHi : theme.fill
                    activeFocusOnTab: true
                    border.width: activeFocus ? 2 : 0; border.color: theme.accent
                    KeyNavigation.left: nameF; KeyNavigation.down: groupSel
                    Image { anchors.centerIn: parent; width: 28; height: 28; source: cp.iconKey ? "image://orbital/icon/" + encodeURIComponent(cp.iconKey) : ""; sourceSize: Qt.size(56, 56); fillMode: Image.PreserveAspectFit }
                    MouseArea { id: im; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cp.pickIcon() }
                    Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { cp.pickIcon(); e.accepted = true } }
                }
            }
            Text { text: "Group"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
            Select { id: groupSel; options: cp.info.groups || []; value: cp.group; onPicked: (v) => cp.group = v; KeyNavigation.up: nameF; KeyNavigation.down: whatRep.count ? whatRep.itemAt(0) : linkSel }
        }
        Text { text: "Bring along"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold; Layout.topMargin: 4 }
        GridLayout {
            Layout.fillWidth: true
            columns: 2; columnSpacing: 24; rowSpacing: 6
            Repeater {
                id: whatRep
                model: cp.whatRows
                delegate: RowLayout {
                    id: wr
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    spacing: 10
                    function forceActiveFocus() { tg.forceActiveFocus() }
                    Toggle {
                        id: tg
                        checked: cp.what[wr.modelData[0]]
                        onToggled: (v) => cp.setWhat(wr.modelData[0], v)
                        KeyNavigation.up: wr.index < 2 ? groupSel : whatRep.itemAt(wr.index - 2).children[0]
                        KeyNavigation.down: wr.index + 2 < whatRep.count ? whatRep.itemAt(wr.index + 2).children[0] : linkSel
                        KeyNavigation.right: wr.index % 2 === 0 && wr.index + 1 < whatRep.count ? whatRep.itemAt(wr.index + 1).children[0] : null
                        KeyNavigation.left: wr.index % 2 === 1 ? whatRep.itemAt(wr.index - 1).children[0] : null
                    }
                    Text { text: wr.modelData[1]; color: theme.ink; font.family: theme.ui; font.pixelSize: 13; Layout.fillWidth: true }
                }
            }
        }
        GridLayout {
            Layout.fillWidth: true; Layout.topMargin: 6
            columns: 2; columnSpacing: 14; rowSpacing: 10
            Text { text: "How"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
            Select { id: linkSel; options: cp.linkOptions; value: cp.link; onPicked: (v) => cp.link = v; KeyNavigation.up: whatRep.count ? whatRep.itemAt(whatRep.count - 1).children[0] : groupSel; KeyNavigation.down: cp.link === "hard" || cp.link === "sym" ? dlsTg : okBtn }
            Text { visible: cp.link === "hard" || cp.link === "sym"; text: "Keep saves separate"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
            Toggle { id: dlsTg; visible: cp.link === "hard" || cp.link === "sym"; checked: cp.dontLinkSaves; onToggled: (v) => cp.dontLinkSaves = v; KeyNavigation.up: linkSel; KeyNavigation.down: cp.link === "sym" ? recTg : okBtn }
            Text { visible: cp.link === "sym"; text: "Link recursively"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
            Toggle { id: recTg; visible: cp.link === "sym"; checked: cp.recursive; onToggled: (v) => cp.recursive = v; KeyNavigation.up: dlsTg; KeyNavigation.down: okBtn }
        }
        Text {
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            visible: cp.link === "hard" || cp.link === "sym"
            text: cp.link === "sym" && cp.info.symNote ? "Symbolic links need administrator rights on Windows. Linked files are shared with the original: editing one changes both." : "Linked files are shared with the original: editing one changes both."
            color: theme.ink3; font.family: theme.ui; font.pixelSize: 12
        }
    }
    footer: [
        Item { Layout.fillWidth: true },
        Btn { id: cancelBtn; small: true; text: "Cancel"; onClicked: cp.close(); KeyNavigation.right: okBtn; KeyNavigation.up: linkSel },
        Btn { id: okBtn; small: true; kind: "play"; icon: "copy"; text: "Copy"; enabled: cp.valid; onClicked: cp.go(); KeyNavigation.left: cancelBtn; KeyNavigation.up: linkSel }
    ]
}
