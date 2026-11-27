import QtQuick
import QtQuick.Layouts

// Skin manager: a rotatable preview, the saved skin library and the account's model / cape.
// Microsoft accounts can apply (upload) the chosen skin; Ely.by and offline accounts get the preview
// and the library, with a pointer to where their skin really lives.
SheetFrame {
    id: sk
    z: 84
    title: "Skins"
    subtitle: info.name ? info.name + "  ·  " + (info.kind === "msa" ? "Microsoft" : info.kind === "ely" ? "Ely.by" : "Offline") : ""
    cardWidth: 900
    bodyHeight: 500

    property int acct: -1
    property var info: ({})
    property var lib: []
    property string sel: ""           // key of the highlighted library skin ("" = what the account wears now)
    property bool slim: false
    property string capeId: ""
    readonly property var selEntry: { for (const s of lib) if (s.key === sel) return s; return null }
    readonly property bool canUpload: !!info.canUpload
    readonly property string previewSkin: selEntry ? selEntry.url : (info.skinUrl || "")
    readonly property string previewCape: { for (const c of (info.capes || [])) if (c.id === capeId && c.url) return c.url; return "" }
    readonly property bool changed: selEntry ? (!selEntry.active || slim !== selEntry.slim || capeId !== (info.capeId || "")) : (capeId !== (info.capeId || ""))

    function reload() {
        if (acct < 0) return
        info = skinsApi.info(acct)
        lib = skinsApi.library(acct)
    }
    function show(index) {
        acct = (index === undefined || index < 0) ? Math.max(0, (bridge.defaultAccount.index !== undefined ? bridge.defaultAccount.index : 0)) : index
        if (bridge.accounts.length === 0) { app.showToast("Add an account first", true); return }
        reload()
        urlF.text = ""
        sel = ""
        for (const s of lib) if (s.active) sel = s.key
        slim = selEntry ? selEntry.slim : !!info.slim
        capeId = selEntry && selEntry.capeId !== undefined && info.canUpload ? selEntry.capeId : (info.capeId || "")
        open = true
        Qt.callLater(function () { (grid.count > 0 ? grid : viewer).forceActiveFocus() })
    }
    function choose(key) {
        sel = key
        const s = selEntry
        if (s) { slim = s.slim; if (canUpload) capeId = s.capeId || "" }
    }
    function addFile() { const k = skinsApi.addFile(); if (k) { reload(); choose(k) } }
    function askRename() {
        const k = sel; if (!k) return
        app.prompt("Rename skin", "New name", k, "Rename", function (n) { if (skinsApi.renameSkin(acct, k, n)) { reload(); sel = n } grid.forceActiveFocus() }, function () { grid.forceActiveFocus() })
    }
    function askDelete() {
        const k = sel; if (!k) return
        if (selEntry && selEntry.active) { app.showToast("That skin is the one this account is wearing", true); return }
        app.confirm("Delete \"" + k + "\"?", "The file moves to the trash.", "Delete", true, function () { skinsApi.deleteSkin(acct, k); sel = ""; reload(); grid.forceActiveFocus() }, function () { grid.forceActiveFocus() })
    }
    function applySkin() {
        if (!canUpload || !selEntry) return
        skinsApi.apply(acct, sel, slim, capeId)
    }

    Connections { target: skinsApi; function onChanged() { if (sk.open) sk.reload() }
        function onAdded(key) { sk.reload(); sk.choose(key) }
        function onApplied(a, ok) { if (ok && sk.open) { sk.reload(); for (const s of sk.lib) if (s.active) sk.sel = s.key } } }
    Connections { target: bridge; function onAccountsChanged() { if (sk.open) sk.reload() } }

    RowLayout {
        anchors.fill: parent; spacing: 18
        // ---- left: preview + model + cape
        ColumnLayout {
            Layout.preferredWidth: 250; Layout.fillHeight: true; spacing: 10
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                radius: 16; color: Qt.rgba(1, 1, 1, 0.05); border.color: theme.line
                SkinViewer {
                    id: viewer
                    anchors.fill: parent; anchors.margins: 10
                    skin: sk.previewSkin; cape: sk.previewCape; slim: sk.slim
                    autoRotate: true
                    KeyNavigation.down: modelSeg; KeyNavigation.right: grid
                }
                Text { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                    text: viewer.turning ? "← →  turn  ·  Enter done" : "Drag, or Enter then ← →"
                    color: theme.ink3; font.family: theme.ui; font.pixelSize: 11 }
            }
            RowLayout {
                Layout.fillWidth: true; spacing: 8
                Text { text: "Arms"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
                Seg {
                    id: modelSeg
                    options: [["classic", "Classic"], ["slim", "Slim"]]
                    value: sk.slim ? "slim" : "classic"
                    onPicked: (v) => { sk.slim = v === "slim"; if (sk.sel) skinsApi.setSkinModel(sk.acct, sk.sel, sk.slim) }
                }
            }
            RowLayout {
                Layout.fillWidth: true; spacing: 8
                visible: sk.canUpload
                Text { text: "Cape"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
                Select {
                    id: capeSel
                    Layout.fillWidth: true
                    options: [["", "No cape"]].concat((sk.info.capes || []).map(c => [c.id, c.alias || c.id]))
                    value: sk.capeId
                    onPicked: (v) => { sk.capeId = v; if (sk.sel) skinsApi.setSkinCape(sk.acct, sk.sel, v) }
                    KeyNavigation.up: modelSeg; KeyNavigation.right: grid
                }
            }
        }
        // ---- right: add + library
        ColumnLayout {
            Layout.fillWidth: true; Layout.fillHeight: true; spacing: 10
            Text {
                Layout.fillWidth: true; visible: !!sk.info.note; text: sk.info.note || ""
                color: theme.ink2; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap
            }
            RowLayout {
                Layout.fillWidth: true; spacing: 8
                Field { id: urlF; Layout.fillWidth: true; implicitHeight: 38; icon: "search"; placeholder: "Skin link or player name"; clearOnEscape: true
                    onAccepted: sk.fromText(true); KeyNavigation.right: linkBtn; KeyNavigation.down: grid }
                Btn { id: linkBtn; small: true; text: "From link"; enabled: urlF.text.trim().length > 0; onClicked: sk.fromText(true); KeyNavigation.left: urlF; KeyNavigation.right: userBtn; KeyNavigation.down: grid }
                Btn { id: userBtn; small: true; text: "From player"; enabled: urlF.text.trim().length > 0; onClicked: sk.fromText(false); KeyNavigation.left: linkBtn; KeyNavigation.right: fileBtn; KeyNavigation.down: grid }
                Btn { id: fileBtn; small: true; icon: "folder"; text: "Browse…"; onClicked: sk.addFile(); KeyNavigation.left: userBtn; KeyNavigation.down: grid }
            }
            GridView {
                id: grid
                Layout.fillWidth: true; Layout.fillHeight: true
                clip: true
                cellWidth: 104; cellHeight: 124
                readonly property int perRow: Math.max(1, Math.floor(width / cellWidth))
                model: sk.lib
                keyNavigationEnabled: true
                boundsBehavior: Flickable.StopAtBounds
                currentIndex: { for (let i = 0; i < sk.lib.length; i++) if (sk.lib[i].key === sk.sel) return i; return 0 }
                onCurrentIndexChanged: if (activeFocus && currentIndex >= 0 && currentIndex < sk.lib.length) sk.choose(sk.lib[currentIndex].key)
                delegate: Rectangle {
                    id: cell
                    required property var modelData
                    required property int index
                    width: grid.cellWidth - 8; height: grid.cellHeight - 8; radius: 14
                    color: sk.sel === modelData.key ? theme.tint(theme.accent, 0.28) : cm.containsMouse ? theme.fillHi : theme.fill
                    border.width: grid.activeFocus && grid.currentIndex === index ? 2 : 0
                    border.color: theme.accent
                    Item {
                        x: (parent.width - 56) / 2; y: 10; width: 56; height: 56
                        Image { anchors.fill: parent; source: cell.modelData.url; sourceClipRect: Qt.rect(8, 8, 8, 8); smooth: false; asynchronous: true; cache: false
                            Image { anchors.fill: parent; source: cell.modelData.url; sourceClipRect: Qt.rect(40, 8, 8, 8); smooth: false; asynchronous: true; cache: false } }
                    }
                    Text { x: 6; y: 72; width: parent.width - 12; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                        text: cell.modelData.name; color: theme.ink; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.Medium }
                    Chip { visible: cell.modelData.active; text: "In use"; tone: "live"; x: (parent.width - width) / 2; y: 90; implicitHeight: 20 }
                    MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { grid.currentIndex = index; sk.choose(modelData.key); grid.forceActiveFocus() }
                        onDoubleClicked: sk.applySkin() }
                }
                Column {
                    anchors.centerIn: parent; visible: sk.lib.length === 0; spacing: 6; width: parent.width - 40
                    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "No saved skins yet"; color: theme.ink2; font.family: theme.display; font.pixelSize: 16 }
                    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                        text: "Browse for a PNG file, paste a link to one, or copy a player's skin by name."; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
                }
                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { sk.applySkin(); e.accepted = true }
                    else if (e.key === Qt.Key_Delete) { sk.askDelete(); e.accepted = true }
                    else if (e.key === Qt.Key_F2) { sk.askRename(); e.accepted = true }
                    else if (e.key === Qt.Key_Up && currentIndex < perRow) { urlF.input.forceActiveFocus(); e.accepted = true }
                    else if (e.key === Qt.Key_Down && currentIndex + perRow >= count) { renBtn.forceActiveFocus(); e.accepted = true }
                    else if (e.key === Qt.Key_Left && currentIndex % perRow === 0) { viewer.forceActiveFocus(); e.accepted = true }
                }
            }
        }
    }
    function fromText(isLink) {
        const t = urlF.text.trim()
        if (!t) return
        if (isLink) skinsApi.addUrl(acct, t); else skinsApi.addUser(acct, t)
        urlF.text = ""
    }

    footer: [
        Btn { id: renBtn; small: true; text: "Rename"; enabled: !!sk.selEntry; onClicked: sk.askRename(); KeyNavigation.right: delBtn; KeyNavigation.up: grid },
        Btn { id: delBtn; small: true; kind: "danger"; icon: "trash"; text: "Delete"; enabled: !!sk.selEntry && !sk.selEntry.active; onClicked: sk.askDelete(); KeyNavigation.left: renBtn; KeyNavigation.right: dirBtn; KeyNavigation.up: grid },
        Btn { id: dirBtn; small: true; icon: "folder"; text: "Folder"; onClicked: skinsApi.openFolder(); KeyNavigation.left: delBtn; KeyNavigation.right: elyBtn; KeyNavigation.up: grid },
        Btn { id: elyBtn; small: true; visible: sk.info.kind === "ely"; text: "Open ely.by"; onClicked: skinsApi.openElySkins(); KeyNavigation.left: dirBtn; KeyNavigation.right: refBtn; KeyNavigation.up: grid },
        Btn { id: refBtn; small: true; visible: sk.info.kind === "ely"; icon: "refresh"; text: "Refresh"; onClicked: skinsApi.refreshRemote(sk.acct); KeyNavigation.left: elyBtn; KeyNavigation.right: resetBtn; KeyNavigation.up: grid },
        Item { Layout.fillWidth: true },
        Btn { id: resetBtn; small: true; visible: sk.canUpload; text: "Reset to default"; onClicked: app.confirm("Reset skin?", "Your account goes back to the default skin.", "Reset", true, function () { skinsApi.reset(sk.acct); closeBtn.forceActiveFocus() }, function () { resetBtn.forceActiveFocus() }); KeyNavigation.left: refBtn; KeyNavigation.right: closeBtn; KeyNavigation.up: grid },
        Btn { id: closeBtn; small: true; text: "Close"; onClicked: sk.close(); KeyNavigation.left: resetBtn; KeyNavigation.right: useBtn; KeyNavigation.up: grid },
        Btn { id: useBtn; small: true; visible: sk.canUpload; kind: "play"; icon: "check"; text: "Use this skin"; enabled: !!sk.selEntry && sk.changed; onClicked: sk.applySkin(); KeyNavigation.left: closeBtn; KeyNavigation.up: grid }
    ]
}
