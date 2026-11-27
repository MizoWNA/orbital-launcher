import QtQuick
import QtQuick.Layouts

// Export an instance as a zip, Modrinth pack or CurseForge pack (replaces the classic export dialogs).
// Pick what goes in with the checklist (top-level files and folders), optionally add deeper paths to leave out.
SheetFrame {
    id: ex
    z: 82
    cardWidth: 780
    bodyHeight: 420
    property string instId: ""
    property string format: "zip"
    property var entries: []
    property var checked: ({})
    property bool isPack: format !== "zip"
    readonly property var fmtName: ({ zip: "Orbital / Prism archive (.zip)", mrpack: "Modrinth pack (.mrpack)", flame: "CurseForge pack (.zip)" })
    title: "Export"
    subtitle: fmtName[format] || ""

    function show(id, fmt) {
        const info = dialogsApi.exportInfo(id, fmt)
        if (!info.ok) { app.showToast(info.error, true); return }
        instId = id; format = fmt
        entries = info.entries
        const c = {}
        for (const e of info.entries) c[e.path] = e.checked
        checked = c
        nameF.text = info.savedName || ""; nameF.placeholder = info.name
        verF.text = info.version || ""
        sumF.text = info.summary || ""
        authF.text = info.author || ""
        optT.checked = !!info.optional
        ramT.checked = info.ram > 0
        ramS.value = info.ram > 0 ? info.ram : info.defaultRam
        extraF.text = (info.extra || "").split("\n").filter(x => x).join("; ")
        open = true
        Qt.callLater(function () { (isPack ? nameF.input : list).forceActiveFocus() })
    }
    function setChecked(path, v) { const c = Object.assign({}, checked); c[path] = v; checked = c }
    function go() {
        if (format === "mrpack" && !verF.text.trim()) { app.showToast("A Modrinth pack needs a version.", true); verF.input.forceActiveFocus(); return }
        const excluded = entries.filter(e => !checked[e.path]).map(e => e.path)
        const ok = dialogsApi.startExport(instId, format, {
            name: nameF.text.trim(), version: verF.text.trim(), summary: sumF.text, author: authF.text.trim(),
            optional: optT.checked, ram: ramT.checked ? ramS.value : 0,
            excluded: excluded, extra: extraF.text.split(";").map(s => s.trim()).filter(s => s).join("\n")
        })
        if (ok) close()
    }
    readonly property int nOff: { let n = 0; for (const e of entries) if (!checked[e.path]) n++; return n }

    RowLayout {
        anchors.fill: parent; spacing: 18
        ColumnLayout {
            visible: ex.isPack
            Layout.preferredWidth: 280; Layout.maximumWidth: 280; Layout.fillHeight: true
            spacing: 8
            Text { text: "Name"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
            Field { id: nameF; Layout.fillWidth: true; implicitHeight: 38; KeyNavigation.down: verF; KeyNavigation.right: list }
            Text { text: "Version" + (ex.format === "mrpack" ? " (required)" : ""); color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
            Field { id: verF; Layout.fillWidth: true; implicitHeight: 38; placeholder: "1.0.0"; KeyNavigation.down: ex.format === "mrpack" ? sumF : authF; KeyNavigation.up: nameF; KeyNavigation.right: list }
            Text { visible: ex.format === "mrpack"; text: "Summary"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
            Field { id: sumF; visible: ex.format === "mrpack"; Layout.fillWidth: true; implicitHeight: 38; placeholder: "What the pack is about"; KeyNavigation.down: optT; KeyNavigation.up: verF; KeyNavigation.right: list }
            Text { visible: ex.format === "flame"; text: "Author"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
            Field { id: authF; visible: ex.format === "flame"; Layout.fillWidth: true; implicitHeight: 38; KeyNavigation.down: optT; KeyNavigation.up: verF; KeyNavigation.right: list }
            RowLayout {
                Layout.fillWidth: true; Layout.topMargin: 4; spacing: 10
                Toggle { id: optT; KeyNavigation.up: ex.format === "mrpack" ? sumF : authF; KeyNavigation.down: ex.format === "flame" ? ramT : list; KeyNavigation.right: list }
                Text { Layout.fillWidth: true; text: "Mark disabled files as optional"; color: theme.ink; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap }
            }
            RowLayout {
                visible: ex.format === "flame"
                Layout.fillWidth: true; spacing: 10
                Toggle { id: ramT; KeyNavigation.up: optT; KeyNavigation.down: ramS; KeyNavigation.right: list }
                Text { Layout.fillWidth: true; text: "Recommended memory"; color: theme.ink; font.family: theme.ui; font.pixelSize: 13 }
            }
            SettingsStepper { id: ramS; visible: ex.format === "flame"; enabled: ramT.checked; from: 512; to: 65536; step: 512; suffix: " MiB"; onMoved: (v) => value = v; KeyNavigation.up: ramT; KeyNavigation.right: list }
            Item { Layout.fillHeight: true }
        }
        ColumnLayout {
            Layout.fillWidth: true; Layout.fillHeight: true; spacing: 8
            RowLayout {
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: "Include"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
                Text { text: ex.nOff > 0 ? ex.nOff + " left out" : "Everything included"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
            }
            ListView {
                id: list
                Layout.fillWidth: true; Layout.fillHeight: true
                clip: true; model: ex.entries; keyNavigationEnabled: true
                boundsBehavior: Flickable.StopAtBounds
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: list.width; height: 38; radius: 9
                    color: list.activeFocus && list.currentIndex === index ? theme.tint(theme.accent, 0.22) : rm.containsMouse ? theme.hover : "transparent"
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 10
                        Rectangle {
                            width: 20; height: 20; radius: 6
                            color: ex.checked[modelData.path] ? theme.accent : "transparent"
                            border.width: 1.5; border.color: ex.checked[modelData.path] ? theme.accent : theme.ink3
                            Icon { anchors.centerIn: parent; visible: !!ex.checked[modelData.path]; name: "check"; size: 14; color: "white" }
                        }
                        Icon { name: modelData.dir ? "folder" : "file"; size: 16; color: theme.ink2 }
                        Text { Layout.fillWidth: true; text: modelData.name; color: ex.checked[modelData.path] ? theme.ink : theme.ink3; font.family: theme.ui; font.pixelSize: 13; elide: Text.ElideMiddle }
                    }
                    MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { list.currentIndex = index; ex.setChecked(modelData.path, !ex.checked[modelData.path]) } }
                }
                Keys.onPressed: (e) => {
                    const cur = ex.entries[currentIndex]
                    if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && cur) { ex.setChecked(cur.path, !ex.checked[cur.path]); e.accepted = true }
                    else if (e.key === Qt.Key_Left && ex.isPack) { nameF.input.forceActiveFocus(); e.accepted = true }
                    else if (e.key === Qt.Key_Down && currentIndex >= count - 1) { extraF.input.forceActiveFocus(); e.accepted = true }
                }
            }
            Text { text: "Also leave out (paths inside the instance, separated by ;)"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
            Field { id: extraF; Layout.fillWidth: true; implicitHeight: 38; mono: true; clearOnEscape: false; placeholder: ".minecraft/saves; .minecraft/screenshots"; KeyNavigation.up: list; KeyNavigation.down: okBtn; input.Keys.onUpPressed: list.forceActiveFocus(); input.Keys.onDownPressed: okBtn.forceActiveFocus() }
        }
    }
    footer: [
        Text { Layout.fillWidth: true; text: "You'll choose where to save it next."; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight },
        Btn { id: cancelBtn; small: true; text: "Cancel"; onClicked: ex.close(); KeyNavigation.right: okBtn; KeyNavigation.up: extraF },
        Btn { id: okBtn; small: true; kind: "play"; icon: "export"; text: "Export"; onClicked: ex.go(); KeyNavigation.left: cancelBtn; KeyNavigation.up: extraF }
    ]
}
