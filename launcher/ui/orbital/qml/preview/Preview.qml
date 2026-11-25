import QtQuick
import QtQuick.Window
import ".."

// Live preview harness: runs the Orbital shell against fake data, no C++ needed.
Window {
    id: win
    width: 1440; height: 880
    visible: true
    color: "#05070c"
    title: "Orbital — live preview"

    MockPrefs { id: prefs }
    MockTasks { id: orbitalTasks }
    MockBridge { id: bridge; tasks: orbitalTasks; catalog: catalog }
    MockCatalog { id: catalog; tasks: orbitalTasks; bridge: bridge }

    Main { id: main; anchors.fill: parent; focus: true }

    // Dev hook: preview-cmd.js in .claude-scratch is evaluated when it changes (snapshots, navigation).
    readonly property string scratch: Qt.resolvedUrl("../../../../../.claude-scratch/").toString().replace("file://", "")
    property string lastCmd: ""
    function snap(name) { main.grabToImage(function (r) { r.saveToFile(scratch + name) }) }
    Timer {
        interval: 600; running: true; repeat: true
        onTriggered: {
            const x = new XMLHttpRequest()
            x.open("GET", "file://" + win.scratch + "preview-cmd.js", false)
            try { x.send() } catch (e) { return }
            const t = x.responseText
            if (!t || t === win.lastCmd) return
            win.lastCmd = t
            try { eval(t) } catch (e) { console.warn("preview-cmd:", e) }
        }
    }
}
