import QtQuick
import QtQuick.Layouts

// Import a modpack: a .zip / .mrpack / Prism export on disk, or a link (CurseForge, Modrinth, direct download).
FocusScope {
    id: im
    signal closed()
    property string src: ""
    function open(preset) { src = preset || ""; srcField.text = src; if (src) form.setName(catalog.sources.importSuggestedName(src)); srcField.input.forceActiveFocus() }
    function setSource(s) {
        src = s.trim()
        if (!form.nameTouched) form.setName(catalog.sources.importSuggestedName(src))
    }
    function go() {
        if (!src) return
        const g = form.groupValue
        if (catalog.sources.importPack(src, form.name.trim(), g, form.icon)) closed()
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: col.implicitHeight + 40
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ColumnLayout {
            id: col
            width: Math.min(flick.width, 720)
            y: 14
            spacing: 16
            Rectangle {
                Layout.preferredHeight: 30; Layout.preferredWidth: bk.implicitWidth + 24; radius: 15
                color: bkm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                border.width: activeFocus ? 2 : 0; border.color: theme.accent
                activeFocusOnTab: true
                Row { id: bk; anchors.centerIn: parent; spacing: 6
                    Icon { name: "back"; size: 14; color: theme.ink2; anchors.verticalCenter: parent.verticalCenter }
                    Text { text: "Discover"; color: theme.ink2; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter } }
                MouseArea { id: bkm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: im.closed() }
                Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { im.closed(); e.accepted = true } }
            }
            Text { text: "Import a modpack"; color: theme.ink; font.family: theme.display; font.weight: Font.Light; font.pixelSize: 34 }
            Text { Layout.fillWidth: true; text: "Pick a file (.zip, .mrpack, or a Prism / MultiMC export) or paste a link to a CurseForge, Modrinth, or direct download."; color: theme.ink2; font.family: theme.ui; font.pixelSize: 14; wrapMode: Text.WordWrap }
            RowLayout {
                Layout.fillWidth: true; spacing: 10
                Field { id: srcField; Layout.fillWidth: true; implicitHeight: 46; icon: "link"; placeholder: "Path or https:// link"; onEdited: im.setSource(text); onAccepted: im.setSource(text); KeyNavigation.right: browse; KeyNavigation.down: form }
                Btn { id: browse; icon: "folder"; text: "Browse…"; onClicked: { const f = catalog.sources.pickImportFile(); if (f) { srcField.text = f; im.setSource(f) } } KeyNavigation.left: srcField }
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.line }
            CreateForm { id: form; Layout.fillWidth: true; namePlaceholder: "Taken from the file"; autoLabel: "Pack"; onAccepted: im.go() }
            Btn { kind: "play"; icon: "dl"; text: "Import"; enabled: im.src.length > 0; onClicked: im.go() }
        }
    }
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Escape) { im.closed(); e.accepted = true } }
}
