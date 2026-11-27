import QtQuick
import QtQuick.Layouts

// Minecraft's live log (follows the running game) and the log files left on disk.
ColumnLayout {
    id: p
    property string instId: ""
    property string mode: "live"
    property var live: null
    property bool follow: true
    property var files: []
    property string fileRel: ""
    property var fileLines: []
    spacing: 14
    readonly property var inst: app.instById(instId)
    function takeFocus() { if (!crash.takeFocus()) search.forceActiveFocus() }

    function reloadFiles() {
        files = instId ? hubApi.logFiles(instId) : []
        if (files.length && !files.some(f => f.rel === fileRel)) openFile(files[0].rel)
        else if (!files.length) { fileRel = ""; fileLines = [] }
    }
    function openFile(rel) { fileRel = rel; fileLines = hubApi.readLogFile(instId, rel) }
    onInstIdChanged: { live = instId ? hubApi.logModel(instId) : null; if (live) live.tracking = true; reloadFiles() }
    Component.onCompleted: { live = instId ? hubApi.logModel(instId) : null; if (live) live.tracking = true; reloadFiles() }
    onModeChanged: { if (mode === "files") reloadFiles(); search.text = "" }
    Connections { target: app; ignoreUnknownSignals: true; function onInstanceStateChanged() { if (p.mode === "files") p.reloadFiles() } }
    Connections { target: hubApi
        function onPasteUploaded(title, url, error) {
            if (error) { app.showToast("Upload failed: " + error, true); return }
            hubApi.copyText(url)
            app.showToast("Link copied: " + url, false)
        }
        function onMessage(text, error) { app.showToast(text, error) } }

    readonly property var activeView: mode === "live" ? liveView : fileView
    function colorFor(level) { return level === "error" || level === "fatal" ? theme.danger : level === "warn" ? "#ffb454" : level === "debug" || level === "launcher" ? theme.ink3 : theme.ink2 }
    function levelOfLine(t) { return /\b(ERROR|FATAL|Exception)\b/.test(t) ? "error" : /\bWARN/.test(t) ? "warn" : /\bDEBUG\b/.test(t) ? "debug" : "info" }

    // search: Enter finds the next match, Shift+Enter the previous
    property int hit: -1
    function find(reverse) {
        const q = search.text
        if (!q) return
        let at = -1
        if (mode === "live") {
            if (!live) return
            at = live.find(q, reverse ? (hit < 0 ? live.count - 1 : hit - 1) : hit + 1, reverse)
            if (at >= 0) { follow = false; liveView.positionViewAtIndex(at, ListView.Center) }
        } else {
            const n = fileLines.length, ql = q.toLowerCase()
            for (let i = 1; i <= n && at < 0; i++) {
                const r = reverse ? ((hit < 0 ? n : hit) - i + n * 2) % n : (hit + i) % n
                if (fileLines[r].toLowerCase().indexOf(ql) >= 0) at = r
            }
            if (at >= 0) fileView.positionViewAtIndex(at, ListView.Center)
        }
        hit = at
        if (at < 0) app.showToast("No match for \"" + q + "\"", false)
    }
    function copyAll() {
        hubApi.copyText(mode === "live" ? (live ? live.plainText() : "") : fileLines.join("\n"))
        app.showToast("Log copied", false)
    }
    function upload() {
        const svc = hubApi.pasteService()
        const text = mode === "live" ? (live ? live.plainText() : "") : fileLines.join("\n")
        if (!text) { app.showToast("There's nothing to upload yet", true); return }
        app.confirm("Upload this log to " + svc + "?", "Anyone with the link can read it. Logs can include your username and file paths. The link is copied to your clipboard when it's done.", "Upload", false,
                    () => hubApi.uploadText(mode === "live" ? "Minecraft log" : fileRel, text))
    }

    CrashDoctor { id: crash; instId: p.instId }

    Seg { options: [["live", "Minecraft log"], ["files", "Other logs", p.files.length]]; value: p.mode; onPicked: (v) => p.mode = v }

    Flow {
        Layout.fillWidth: true
        spacing: 10
        Field { id: search; width: 300; icon: "search"; placeholder: "Search log (Enter: next)"
                onEdited: p.hit = -1
                onAccepted: p.find(false)
                Keys.onPressed: (e) => { if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && (e.modifiers & Qt.ShiftModifier)) { p.find(true); e.accepted = true } }
                KeyNavigation.down: copyBtn }
        Btn { id: copyBtn; small: true; icon: "copy"; text: "Copy"; onClicked: p.copyAll() }
        Btn { small: true; icon: "export"; text: "Upload"; onClicked: p.upload() }
        Btn { small: true; icon: "trash"; text: "Clear"; visible: p.mode === "live"; onClicked: if (p.live) p.live.clear() }
        Btn { small: true; icon: "trash"; kind: "danger"; text: "Delete file"; visible: p.mode === "files" && !!p.fileRel
              onClicked: { const rel = p.fileRel; app.confirm("Delete " + rel + "?", "The file is moved to your trash.", "Delete", true, () => { hubApi.deleteLogFile(p.instId, rel); p.fileRel = ""; p.reloadFiles() }) } }
        Btn { small: true; icon: "folder"; text: "Open logs folder"; onClicked: hubApi.openLogFolder(p.instId) }
        Row {
            visible: p.mode === "live"
            spacing: 8
            height: 38
            Toggle { id: followT; anchors.verticalCenter: parent.verticalCenter; checked: p.follow; onToggled: (v) => { p.follow = v; if (v) liveView.positionViewAtEnd() } }
            Text { anchors.verticalCenter: parent.verticalCenter; text: "Follow new lines"; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13 }
        }
    }

    // ---- other logs: file picker
    Panel {
        Layout.fillWidth: true
        visible: p.mode === "files" && p.files.length > 0
        ListView {
            id: fileList
            width: parent.width
            height: Math.min(contentHeight, 176)
            clip: true
            model: p.files
            keyNavigationEnabled: true
            activeFocusOnTab: true
            boundsBehavior: Flickable.StopAtBounds
            currentIndex: Math.max(0, p.files.findIndex(f => f.rel === p.fileRel))
            Keys.onPressed: (e) => { if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && currentIndex >= 0) { p.openFile(p.files[currentIndex].rel); e.accepted = true } }
            delegate: Item {
                required property var modelData
                required property int index
                width: fileList.width; height: 44
                readonly property bool on: p.fileRel === modelData.rel
                Rectangle { anchors.fill: parent; color: fileList.currentIndex === index && fileList.activeFocus ? theme.tint(theme.accent, 0.16) : on ? Qt.rgba(1, 1, 1, 0.06) : fm.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent" }
                Rectangle { visible: index > 0; width: parent.width; height: 1; color: theme.line }
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; spacing: 12
                    Icon { name: "file"; size: 16; color: on ? theme.accent : theme.ink3 }
                    Text { Layout.fillWidth: true; text: (modelData.folder ? modelData.folder + "/" : "") + modelData.name; color: on ? theme.ink : theme.ink2; font.family: theme.ui; font.pixelSize: 14; font.weight: on ? Font.DemiBold : Font.Normal; elide: Text.ElideMiddle }
                    Text { text: modelData.size; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
                    Text { text: bridge.formatRelative(modelData.modified); color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
                }
                MouseArea { id: fm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { fileList.currentIndex = index; fileList.forceActiveFocus(); p.openFile(modelData.rel) } }
            }
        }
    }

    component LogLine: Text {
        property string lvl: "info"
        property bool match: false
        width: ListView.view ? ListView.view.width : 400
        color: p.colorFor(lvl)
        font.family: "monospace"; font.pixelSize: 12
        wrapMode: Text.WrapAnywhere
        textFormat: Text.PlainText
        Rectangle { anchors.fill: parent; z: -1; color: parent.match ? theme.tint(theme.accent, 0.3) : "transparent" }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(260, Math.min(520, app.height - 380))
        radius: 14; color: Qt.rgba(0, 0, 0, 0.32); border.color: liveView.activeFocus || fileView.activeFocus ? theme.accent : theme.line; border.width: liveView.activeFocus || fileView.activeFocus ? 2 : 1
        clip: true

        ListView {
            id: liveView
            anchors.fill: parent; anchors.margins: 10
            visible: p.mode === "live" && !!p.live && p.live.count > 0
            model: p.live
            clip: true
            activeFocusOnTab: true
            keyNavigationEnabled: true
            boundsBehavior: Flickable.StopAtBounds
            onCountChanged: if (p.follow) Qt.callLater(positionViewAtEnd)
            onMovementStarted: if (!atYEnd) p.follow = false
            Keys.onPressed: (e) => { if (e.key === Qt.Key_End) { p.follow = true; positionViewAtEnd(); e.accepted = true } else if (e.key === Qt.Key_Up || e.key === Qt.Key_PageUp) p.follow = false }
            delegate: LogLine { required property string line; required property string level; required property int index; text: line; lvl: level; match: index === p.hit && p.mode === "live" }
        }
        ListView {
            id: fileView
            anchors.fill: parent; anchors.margins: 10
            visible: p.mode === "files" && p.fileLines.length > 0
            model: p.fileLines
            clip: true
            activeFocusOnTab: true
            keyNavigationEnabled: true
            boundsBehavior: Flickable.StopAtBounds
            delegate: LogLine { required property string modelData; required property int index; text: modelData; lvl: p.levelOfLine(modelData); match: index === p.hit && p.mode === "files" }
        }
        Text {
            anchors.centerIn: parent
            visible: (p.mode === "live" && (!p.live || p.live.count === 0)) || (p.mode === "files" && p.fileLines.length === 0)
            width: parent.width - 60
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: p.mode === "live" ? (p.live && p.live.attached ? "The log is empty." : "Launch the game and its log shows up here as it runs.") : (p.files.length ? "This file is empty." : "There are no log files for this instance yet.")
            color: theme.ink3; font.family: theme.ui; font.pixelSize: 14
        }
    }
    Text {
        Layout.fillWidth: true
        text: p.mode === "live" ? "Home/End jump to the top or the newest line. Scrolling up pauses following." : "Enter opens a file from the list."
        color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; wrapMode: Text.WordWrap
    }
}
