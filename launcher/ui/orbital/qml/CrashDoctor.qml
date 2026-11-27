import QtQuick
import QtQuick.Layouts

// Crash doctor card: shown on top of the hub Logs tab after the game exits abnormally (or on demand for the last crash).
ColumnLayout {
    id: cd
    property string instId: ""
    property var d: ({})
    property string undoToken: ""
    property string undoLabel: ""
    property bool showTail: false
    readonly property var inst: app.instById(instId)
    readonly property bool has: !!d && !!d.id
    readonly property bool running: !!inst && inst.running
    readonly property bool past: !has && !!inst && inst.crashed && !inst.running
    visible: has || past
    spacing: 12
    Layout.fillWidth: true

    function refresh() { d = instId ? crashApi.last(instId) : ({}); undoToken = "" }
    onInstIdChanged: refresh()
    Component.onCompleted: refresh()
    onRunningChanged: if (running && has) crashApi.dismiss(instId)
    Connections { target: crashApi; function onChanged(id) { if (id === cd.instId) cd.refresh() } }
    function takeFocus() { if (!visible) return false; firstBtn.forceActiveFocus(); return true }

    function evidenceSet() {
        const s = {}
        for (const c of (d.causes || [])) for (const e of c.evidence) s[e] = true
        return s
    }
    function runFix(fx) {
        if (fx.nav) { app.openHub(instId, fx.id === "open_version" ? "version" : "mods"); return }
        const r = crashApi.applyFix(instId, fx.id, fx.arg)
        app.showToast(r.message, !r.ok)
        if (r.ok) { undoToken = r.token; undoLabel = r.message }
    }
    function undo() { const r = crashApi.undoFix(undoToken); app.showToast(r.message, !r.ok); undoToken = "" }
    function upload() {
        app.confirm("Upload this crash report to " + hubApi.pasteService() + "?", "Anyone with the link can read it. It can include your username and file paths. The link is copied to your clipboard when it's done.", "Upload", false,
                    () => hubApi.uploadText("Crash report", crashApi.fullText(instId)))
    }

    // nothing recorded this session, but the instance's last run crashed
    Panel {
        Layout.fillWidth: true
        visible: cd.past
        RowLayout {
            width: parent.width; spacing: 12
            Icon { name: "info"; size: 18; color: "#ffb454" }
            Text { Layout.fillWidth: true; text: "The last run of this instance ended with an error."; color: theme.ink2; font.family: theme.ui; font.pixelSize: 14; wrapMode: Text.WordWrap }
            Btn { id: pastBtn; small: true; icon: "search"; text: "Diagnose"; onClicked: { cd.d = crashApi.analyze(cd.instId, -1) } }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        visible: cd.has
        implicitHeight: body.implicitHeight + 32
        radius: 14; color: theme.glass; border.color: theme.tint(theme.danger, 0.35)
    ColumnLayout {
        id: body
        x: 16; y: 16; width: parent.width - 32; spacing: 12
        RowLayout {
            Layout.fillWidth: true; spacing: 12
            Icon { name: "info"; size: 22; color: theme.danger }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 4
                Text { Layout.fillWidth: true; color: theme.ink; font.family: theme.display; font.pixelSize: 18; font.weight: Font.DemiBold; wrapMode: Text.WordWrap
                       text: cd.has ? (cd.d.name + " crashed" + (cd.d.exitCode > 0 ? " (exit code " + cd.d.exitCode + ")" : "")) : "" }
                Text { Layout.fillWidth: true; visible: !!cd.d.description; text: cd.d.description || ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; wrapMode: Text.WordWrap }
            }
            Btn { small: true; kind: "ghost"; text: "Dismiss"; onClicked: crashApi.dismiss(cd.instId) }
        }

        // causes
        Repeater {
            model: cd.has ? cd.d.causes : []
            delegate: ColumnLayout {
                required property var modelData
                required property int index
                Layout.fillWidth: true; spacing: 8
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Chip { text: index === 0 ? "Most likely" : "Also possible"; tone: index === 0 ? "warn" : "" }
                    Text { Layout.fillWidth: true; text: modelData.title; color: theme.ink; font.family: theme.ui; font.pixelSize: 15; font.weight: Font.DemiBold; wrapMode: Text.WordWrap }
                }
                Text { Layout.fillWidth: true; text: modelData.summary; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap }
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: ev.implicitHeight + 16; radius: 10
                    color: theme.tint(theme.danger, 0.1); border.color: theme.tint(theme.danger, 0.3)
                    Column { id: ev; x: 12; y: 8; width: parent.width - 24; spacing: 3
                        Repeater { model: modelData.evidence
                            delegate: Text { required property string modelData; width: ev.width; text: modelData; color: "#ffb4b4"; font.family: "monospace"; font.pixelSize: 12; wrapMode: Text.WrapAnywhere; textFormat: Text.PlainText } } }
                }
                Flow {
                    Layout.fillWidth: true; spacing: 8; visible: modelData.fixes.length > 0
                    Repeater { model: modelData.fixes
                        delegate: Btn { required property var modelData; required property int index
                                        small: true; kind: modelData.nav ? "sec" : "accent"; icon: modelData.nav ? "folder" : "check"; text: modelData.label
                                        onClicked: cd.runFix(modelData) } }
                }
            }
        }
        Text { Layout.fillWidth: true; visible: cd.has && cd.d.causes.length === 0; text: cd.has ? (cd.d.fallbackTitle || "") : ""; color: theme.ink; font.family: theme.ui; font.pixelSize: 15; font.weight: Font.DemiBold; wrapMode: Text.WordWrap }
        Text { Layout.fillWidth: true; visible: cd.has && cd.d.causes.length === 0; text: cd.has ? (cd.d.fallbackSummary || "") : ""; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap }

        // undo of the last fix
        RowLayout {
            Layout.fillWidth: true; visible: cd.undoToken !== ""; spacing: 10
            Icon { name: "check"; size: 16; color: theme.ok }
            Text { Layout.fillWidth: true; text: cd.undoLabel; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap }
            Btn { small: true; icon: "back"; text: "Undo"; onClicked: cd.undo() }
        }

        // buttons
        Flow {
            Layout.fillWidth: true; spacing: 8
            Btn { id: firstBtn; small: true; icon: "file"; text: "Open log"; visible: cd.has && cd.d.hasLog; onClicked: crashApi.openLog(cd.instId) }
            Btn { small: true; icon: "copy"; text: "Copy"; onClicked: { hubApi.copyText(crashApi.fullText(cd.instId)); app.showToast("Crash details copied", false) } }
            Btn { small: true; icon: "export"; text: "Upload"; onClicked: cd.upload() }
            Btn { small: true; icon: "file"; text: "Open crash report"; visible: cd.has && !!cd.d.reportPath; onClicked: crashApi.openReport(cd.instId) }
            Btn { small: true; icon: "folder"; text: "Open instance folder"; onClicked: crashApi.openInstanceFolder(cd.instId) }
            Btn { small: true; kind: "ghost"; text: cd.showTail ? "Hide end of log" : "Show end of log"; onClicked: cd.showTail = !cd.showTail }
        }
        Text { visible: cd.has && !!cd.d.reportName; text: cd.has ? "Crash report: " + cd.d.reportName + (cd.d.reportWhen ? " (" + bridge.formatRelative(cd.d.reportWhen) + ")" : "") : ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }

        // end of latest.log with the evidence highlighted
        Rectangle {
            Layout.fillWidth: true; visible: cd.showTail; implicitHeight: 220; radius: 10; clip: true
            color: Qt.rgba(0, 0, 0, 0.3); border.color: theme.line
            ListView {
                id: tailView
                anchors.fill: parent; anchors.margins: 8; clip: true
                model: cd.has && cd.showTail ? cd.d.tail : []
                readonly property var ev: cd.evidenceSet()
                onCountChanged: positionViewAtEnd()
                delegate: Text {
                    required property string modelData
                    width: tailView.width; text: modelData; textFormat: Text.PlainText; wrapMode: Text.WrapAnywhere
                    font.family: "monospace"; font.pixelSize: 12
                    readonly property bool hit: !!tailView.ev[modelData.trim()]
                    color: hit ? "#ffb4b4" : /\b(ERROR|FATAL|Exception)\b/.test(modelData) ? theme.danger : theme.ink2
                    Rectangle { anchors.fill: parent; z: -1; color: parent.hit ? theme.tint(theme.danger, 0.22) : "transparent" }
                }
            }
        }
    }
    }
}
