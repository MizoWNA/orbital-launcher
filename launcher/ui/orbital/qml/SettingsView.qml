import QtQuick
import QtQuick.Layouts

// Settings: a section list on the left, the section's rows on the right. Everything here is native;
// each section lives in its own Settings*.qml file and edits the launcher's global settings directly.
FocusScope {
    id: st
    property int sec: 0
    readonly property var sections: [
        { name: "Orbital look", icon: "star", file: "SettingsOrbital.qml" },
        { name: "Launcher", icon: "gear", file: "SettingsLauncher.qml" },
        { name: "Appearance", icon: "palette", file: "SettingsAppearance.qml" },
        { name: "Language", icon: "globe", file: "SettingsLanguage.qml" },
        { name: "Minecraft", icon: "cube", file: "SettingsMinecraft.qml" },
        { name: "Java", icon: "java", file: "SettingsJava.qml" },
        { name: "Accounts", icon: "user", file: "SettingsAccounts.qml" },
        { name: "APIs and keys", icon: "key", file: "SettingsApis.qml" },
        { name: "Proxy", icon: "swap", file: "SettingsProxy.qml" },
        { name: "Storage", icon: "folder", file: "SettingsStorage.qml" },
        { name: "External tools", icon: "terminal", file: "SettingsTools.qml" },
        { name: "About", icon: "info", file: "SettingsAbout.qml" }
    ]
    function takeFocus() { nav.forceActiveFocus() }
    function openSection(name) { for (let i = 0; i < sections.length; i++) if (sections[i].name === name) { sec = i; nav.currentIndex = i } }

    Connections { target: orbitalSettings; function onMessage(text, error) { app.showToast(text, error) } }
    Connections { target: orbitalStorage; function onMessage(text, error) { app.showToast(text, error) } }

    // ---- focus movement inside the page
    function inPage(item) { for (let p = item; p; p = p.parent) if (p === flick.contentItem) return true; return false }
    function enterPage() {
        const it = page.item ? page.item.nextItemInFocusChain(true) : null
        if (it && inPage(it)) { it.forceActiveFocus(); return true }
        return false
    }
    // dir: +1 down / -1 up. Controls that share a parent (chips in a row, buttons side by side) count as one stop.
    function step(dir) {
        const cur = Window.window.activeFocusItem
        let it = cur
        for (let i = 0; i < 80 && it; i++) {
            it = it.nextItemInFocusChain(dir > 0)
            if (!it || it === cur || !inPage(it)) return false
            if (it.parent !== cur.parent) { if (dir < 0) { while (true) { const p = it.previousItemInFocusChain(); if (!p || p.parent !== it.parent || !inPage(p)) break; it = p } } it.forceActiveFocus(); return true }
        }
        return false
    }
    function sideways(dir) {
        const cur = Window.window.activeFocusItem
        const it = cur ? cur.nextItemInFocusChain(dir > 0) : null
        if (it && it !== cur && it.parent === cur.parent && inPage(it)) { it.forceActiveFocus(); return true }
        return false
    }
    function reveal(item) {
        if (!item || !inPage(item)) return
        const p = item.mapToItem(flick.contentItem, 0, 0)
        const maxY = Math.max(0, flick.contentHeight - flick.height)
        if (p.y < flick.contentY + 10) flick.contentY = Math.max(0, p.y - 30)
        else if (p.y + item.height > flick.contentY + flick.height - 10) flick.contentY = Math.min(maxY, p.y + item.height - flick.height + 30)
    }
    Connections { target: st.Window.window; function onActiveFocusItemChanged() { st.reveal(st.Window.window.activeFocusItem) } }

    RowLayout {
        anchors.fill: parent
        anchors.topMargin: 12
        spacing: 28

        // ---- section list
        ListView {
            id: nav
            Layout.preferredWidth: 220
            Layout.fillHeight: true
            Layout.bottomMargin: 16
            model: st.sections
            currentIndex: st.sec
            onCurrentIndexChanged: st.sec = currentIndex
            keyNavigationEnabled: true
            activeFocusOnTab: true
            spacing: 2
            clip: false
            boundsBehavior: Flickable.StopAtBounds
            Keys.onRightPressed: (e) => { st.enterPage(); e.accepted = true }
            Keys.onReturnPressed: (e) => { st.enterPage(); e.accepted = true }
            Keys.onEnterPressed: (e) => { st.enterPage(); e.accepted = true }
            delegate: Rectangle {
                id: item
                required property var modelData
                required property int index
                readonly property bool on: index === st.sec
                width: nav.width; height: 44; radius: 22
                color: on ? Qt.rgba(1, 1, 1, 0.14) : mouse.containsMouse ? theme.hover : "transparent"
                border.width: on && nav.activeFocus ? 2 : 0
                border.color: theme.accent
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 16; spacing: 12
                    Icon { name: item.modelData.icon; size: 18; color: item.on ? theme.ink : theme.ink2; anchors.verticalCenter: parent.verticalCenter }
                    Text { text: item.modelData.name; color: item.on ? theme.ink : theme.ink2; font.family: theme.ui; font.pixelSize: 14; font.weight: item.on ? Font.DemiBold : Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                }
                MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { nav.currentIndex = item.index; nav.forceActiveFocus() } }
            }
        }

        // ---- the section's rows
        Item {
            id: pane
            Layout.fillWidth: true
            Layout.fillHeight: true
            Keys.onPressed: (e) => {
                if (e.modifiers & (Qt.ControlModifier | Qt.AltModifier)) return
                if (e.key === Qt.Key_Down) e.accepted = st.step(1) || true
                else if (e.key === Qt.Key_Up) e.accepted = st.step(-1) || true
                else if (e.key === Qt.Key_Right) e.accepted = st.sideways(1)
                else if (e.key === Qt.Key_Left) { e.accepted = true; if (!st.sideways(-1)) nav.forceActiveFocus() }
                else if (e.key === Qt.Key_Escape) { nav.forceActiveFocus(); e.accepted = true }
            }
            Flickable {
                id: flick
                anchors.fill: parent
                contentWidth: width
                contentHeight: body.height + 40
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: body
                    width: Math.min(flick.width - 8, 840)
                    spacing: 14
                    Text { text: st.sections[st.sec].name; color: theme.ink; font.family: theme.display; font.pixelSize: 28; font.weight: Font.Light; bottomPadding: 4 }
                    Loader {
                        id: page
                        width: body.width
                        height: item ? item.implicitHeight : 0
                        source: st.sections[st.sec].file
                        onLoaded: flick.contentY = 0
                    }
                }
            }
        }
    }
}
