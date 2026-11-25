import QtQuick
import QtQuick.Layouts

// ATLauncher packs ask which optional mods to include; the install task blocks until this answers.
FocusScope {
    id: ao
    property bool open: false
    property string packName: ""
    property var mods: []
    anchors.fill: parent
    z: 85
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: theme.durFast } }
    readonly property var shown: mods.filter(m => !m.hidden)

    Connections {
        target: catalog.sources
        function onAtlOptionalMods(name, list) { ao.packName = name; ao.mods = list; ao.open = true; ao.forceActiveFocus(); lv.currentIndex = 0 }
    }
    function toggle(row) { catalog.sources.atlToggleOptional(row); mods = mods.map(m => m.row === row ? Object.assign({}, m, { checked: !m.checked }) : m) }
    function setAll(rec) {
        if (rec) catalog.sources.atlSelectRecommended(); else catalog.sources.atlClearOptional()
        mods = mods.map(m => Object.assign({}, m, { checked: rec ? m.recommended : false }))
    }
    function finish(ok) { open = false; catalog.sources.atlOptionalDone(ok); app.goTab(app.tabIndex) }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.55); MouseArea { anchors.fill: parent } }
    Rectangle {
        width: Math.min(620, parent.width - 40)
        height: Math.min(parent.height - 40, 560)
        anchors.centerIn: parent
        radius: 20; color: theme.glassHi; border.color: theme.line
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22; spacing: 12
            Text { Layout.fillWidth: true; text: "Optional mods for " + ao.packName; color: theme.ink; font.family: theme.display; font.pixelSize: 20; wrapMode: Text.WordWrap }
            RowLayout {
                spacing: 8
                Btn { small: true; text: "Recommended"; onClicked: ao.setAll(true) }
                Btn { small: true; text: "None"; onClicked: ao.setAll(false) }
                Item { Layout.fillWidth: true }
                Text { text: ao.shown.filter(m => m.checked).length + " of " + ao.shown.length + " selected"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
            }
            ListView {
                id: lv
                focus: true
                Layout.fillWidth: true; Layout.fillHeight: true
                clip: true
                model: ao.shown
                keyNavigationEnabled: true
                boundsBehavior: Flickable.StopAtBounds
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: lv.width; height: dsc.implicitHeight + 38; radius: 10
                    color: lv.currentIndex === index ? theme.tint(theme.accent, 0.18) : mm.containsMouse ? theme.hover : "transparent"
                    border.width: lv.activeFocus && lv.currentIndex === index ? 2 : 0; border.color: theme.accent
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 12
                        Rectangle {
                            Layout.preferredWidth: 22; Layout.preferredHeight: 22; radius: 6
                            color: modelData.checked ? theme.accent : theme.fill
                            Icon { anchors.centerIn: parent; visible: modelData.checked; name: "check"; size: 14; color: "white" }
                        }
                        Column {
                            Layout.fillWidth: true; spacing: 2
                            Row { spacing: 8
                                Text { text: modelData.name; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.DemiBold }
                                Chip { visible: modelData.recommended; text: "Recommended"; tone: "acc"; implicitHeight: 20 } }
                            Text { id: dsc; width: parent.width; text: modelData.description || ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; wrapMode: Text.WordWrap }
                        }
                    }
                    MouseArea { id: mm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { lv.currentIndex = index; ao.toggle(modelData.row) } }
                }
                Keys.onPressed: (e) => {
                    if ((e.key === Qt.Key_Space || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && currentIndex >= 0) {
                        if (e.key === Qt.Key_Space) { ao.toggle(ao.shown[currentIndex].row); e.accepted = true }
                        else { ao.finish(true); e.accepted = true }
                    }
                }
            }
            RowLayout {
                spacing: 10
                Item { Layout.fillWidth: true }
                Btn { small: true; text: "Cancel"; onClicked: ao.finish(false) }
                Btn { small: true; kind: "play"; icon: "dl"; text: "Install"; onClicked: ao.finish(true) }
            }
        }
    }
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Escape) { ao.finish(false); e.accepted = true } else if (e.key === Qt.Key_Q || e.key === Qt.Key_E) e.accepted = true }
}
