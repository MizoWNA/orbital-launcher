import QtQuick

ListModel {
    id: m
    property int activeCount: 0
    property real overallProgress: -1
    property int nextId: 1
    function recount() { var n = 0; for (var i = 0; i < count; i++) if (get(i).state === "running") n++; activeCount = n }
    function fake(title, ms) {
        var id = nextId++
        append({ taskId: id, title: title, status: "Downloading…", progress: 0, indeterminate: false, state: "running", error: "", canAbort: true })
        recount()
        var t = Qt.createQmlObject('import QtQuick; Timer { interval: 120; repeat: true }', m)
        t.triggered.connect(function () {
            for (var i = 0; i < m.count; i++) if (m.get(i).taskId === id) {
                var p = m.get(i).progress + 120 / ms
                if (p >= 1) { m.setProperty(i, "progress", 1); m.setProperty(i, "state", "succeeded"); t.stop(); m.recount(); m.taskFinished(title, true, "")
                    Qt.callLater(function () { for (var j = 0; j < m.count; j++) if (m.get(j).taskId === id) { m.remove(j); m.recount(); break } }) }
                else { m.setProperty(i, "progress", p); m.setProperty(i, "status", Math.round(p * 100) + "% · " + (p * 412).toFixed(0) + " of 412 files") }
                break
            }
        })
        t.start()
    }
    signal taskFinished(string title, bool ok, string error)
    function abort(id) { for (var i = 0; i < count; i++) if (get(i).taskId === id) { setProperty(i, "state", "aborted"); setProperty(i, "error", "Cancelled") } recount() }
    function dismiss(id) { for (var i = 0; i < count; i++) if (get(i).taskId === id) { remove(i); break } recount() }
}
