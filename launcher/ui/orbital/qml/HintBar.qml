import QtQuick
import QtQuick.Layouts

RowLayout {
    id: hb
    implicitHeight: 46
    spacing: 22
    readonly property bool inLib: app.tabIndex === 1
    readonly property bool inHub: inLib && app.lib && app.lib.hubOpen
    readonly property var hints: app.overlayOpen ? [["⏎", "Select"], ["Esc", "Close"]]
        : inHub ? [["↑", "Back to home"], ["⏎", "Select"], ["←→", "Section"], ["Esc", "Back"]]
        : inLib ? libHints()
        : [["⏎", "Select"], ["Esc", "Library"], ["/", "Search"]]
    function libHints() {
        const L = app.lib
        const onGroup = !!(L && L.cur && L.cur.type === "group")
        const out = [["⏎", L && L.curInst ? (L.curInst.running ? "Stop" : "Play") : "Open"], ["←→", "Browse"], ["↓", onGroup ? "Open" : "Manage"], ["O", "Options"]]
        out.push(L && L.group !== "" ? ["Esc", "Back to Library"] : ["/", "Search"])
        return out
    }
    Repeater {
        model: hb.hints
        delegate: Row {
            required property var modelData
            spacing: 7
            Kc { key: modelData[0] }
            Text { visible: modelData[1].length > 0; text: modelData[1]; color: theme.ink2; font.family: theme.ui; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    Item { Layout.fillWidth: true }
    Text { text: bridge.version; color: theme.ink3; font.family: theme.ui; font.pixelSize: 11; opacity: 0.7 }
}
