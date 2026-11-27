import QtQuick
import QtQuick.Layouts

// Account switcher. With launchFor set, picking an account launches that instance as it ("Play as…").
Item {
    id: ap
    anchors.fill: parent
    z: 61
    property bool open: false
    property string launchFor: ""
    property point at: Qt.point(0, 0)
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: theme.durFast } }

    function show(anchorItem, instId) {
        launchFor = instId || ""
        if (anchorItem) { const p = anchorItem.mapToItem(ap, 0, anchorItem.height + 8); at = Qt.point(Math.min(p.x, ap.width - 490), Math.min(p.y, ap.height - card.height - 20)) }
        else at = Qt.point((ap.width - 470) / 2, (ap.height - card.height) / 2)
        open = true
        list.currentIndex = 0
        for (let i = 0; i < bridge.accounts.length; i++) if (bridge.accounts[i].isDefault) list.currentIndex = i
        list.forceActiveFocus()
    }
    function close() { open = false; app.goTab(app.tabIndex) }
    function pick(i) {
        open = false
        if (launchFor) bridge.launchWithAccount(launchFor, i)
        else bridge.setDefaultAccount(i)
        app.goTab(app.tabIndex)
    }

    MouseArea { anchors.fill: parent; onClicked: ap.close() }
    Rectangle {
        id: card
        x: ap.at.x; y: ap.at.y
        width: 320 + 150
        height: Math.max(col.implicitHeight + 16, 300)
        radius: 18
        color: theme.glassHi
        border.color: theme.line
        MouseArea { anchors.fill: parent }
        // live 3D preview of the highlighted account's skin (default player when it has none)
        Rectangle {
            x: 320; y: 12; width: 138; height: parent.height - 24
            radius: 14; color: Qt.rgba(1, 1, 1, 0.05)
            readonly property int idx: { bridge.accounts; const a = bridge.accounts[list.currentIndex]; return a ? a.index : -1 }
            readonly property var inf: { skinsApi.rev; bridge.accounts; return idx >= 0 ? skinsApi.info(idx) : ({}) }
            SkinViewer {
                anchors.fill: parent; anchors.margins: 6
                skin: parent.inf.skinUrl || ""
                cape: parent.inf.capeUrl || ""
                slim: !!parent.inf.slim
                spinOnHover: true
            }
        }
        ColumnLayout {
            id: col
            x: 8; y: 8; width: 304
            spacing: 2
            Text { Layout.leftMargin: 10; Layout.topMargin: 6; Layout.bottomMargin: 6; text: ap.launchFor ? "Play as…" : "Accounts"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
            Text { visible: list.count === 0; Layout.leftMargin: 10; Layout.bottomMargin: 6; text: "No accounts yet. Add one under Manage accounts."; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.preferredHeight: contentHeight
                interactive: false
                model: bridge.accounts
                keyNavigationEnabled: true
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: list.width; height: 52; radius: 10
                    color: list.currentIndex === index ? theme.tint(theme.accent, 0.22) : am.containsMouse ? theme.hover : "transparent"
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 12; spacing: 12
                        Avatar { account: modelData; size: 32 }
                        Column {
                            Layout.fillWidth: true
                            Text { text: modelData.name; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium }
                            Text { text: modelData.typeLabel + (modelData.valid === false ? " · needs sign-in" : ""); color: modelData.valid === false ? theme.danger : theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
                        }
                        Icon { visible: modelData.isDefault; name: "check"; size: 16; color: theme.ok }
                    }
                    MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ap.pick(modelData.index); onEntered: list.currentIndex = index }
                }
                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { if (count) ap.pick(bridge.accounts[currentIndex].index); e.accepted = true }
                    else if (e.key === Qt.Key_Escape) { ap.close(); e.accepted = true }
                    else if (e.key !== Qt.Key_Up && e.key !== Qt.Key_Down) e.accepted = true
                }
            }
            Rectangle { Layout.fillWidth: true; Layout.topMargin: 4; Layout.bottomMargin: 4; height: 1; color: theme.line }
            Repeater {
                model: [["user", "Manage accounts", "accounts"], ["image", "Skins", "skins"]]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true; height: 40; radius: 10
                    color: mm.containsMouse ? theme.hover : "transparent"
                    Row { anchors.verticalCenter: parent.verticalCenter; x: 14; spacing: 12
                        Icon { name: modelData[0]; size: 16; color: theme.ink2 }
                        Text { text: modelData[1]; color: theme.ink; font.family: theme.ui; font.pixelSize: 13 } }
                    MouseArea { id: mm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { ap.close(); modelData[2] === "skins" ? app.openSheet("skins", "", String(bridge.accounts.length ? bridge.accounts[Math.max(0, list.currentIndex)].index : 0)) : app.openSettings("Accounts") } }
                }
            }
        }
    }
}
