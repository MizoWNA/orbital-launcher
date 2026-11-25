import QtQuick
import QtQuick.Layouts

// Full-screen screenshot viewer: ←/→ through the set, zoom / pan, info, and every action
// the classic page had. Also hosts the shared screenshot services (delete, rename, Imgur upload)
// that the gallery grids call through the global `lightbox` id.
FocusScope {
    id: lb
    anchors.fill: parent
    z: 65
    property bool open: false
    property var shots: []
    property int index: 0
    property Item owner: null
    property bool showInfo: false
    property real zoom: 0            // 0 = fit, otherwise a scale factor of the native size
    property var info: ({})
    readonly property var cur: shots.length ? shots[Math.max(0, Math.min(index, shots.length - 1))] : null
    readonly property real fitScale: img.sourceSize.width > 0 ? Math.min(view.width / img.sourceSize.width, view.height / img.sourceSize.height) : 1
    readonly property real scaleNow: zoom > 0 ? zoom : fitScale
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: theme.durFast } }

    function show(list, i, from) { shots = list; index = i; owner = from || null; zoom = 0; open = true; forceActiveFocus() }
    function close() {
        open = false
        const p = cur ? cur.path : ""
        if (owner && owner.focusPath) owner.focusPath(p)
        else app.goTab(app.tabIndex)
    }
    onIndexChanged: { zoom = 0; refreshInfo() }
    onCurChanged: refreshInfo()
    function refreshInfo() { info = cur ? media.imageInfo(cur.path) : ({}) }
    function step(d) { const n = index + d; if (n >= 0 && n < shots.length) index = n }
    function zoomBy(f) {
        const base = zoom > 0 ? zoom : fitScale
        zoom = Math.max(0.05, Math.min(8, base * f))
    }
    // after dialogs close, keep the keys here
    Connections { target: dialogs; function onOpenChanged() { if (!dialogs.open && lb.open) refocus.restart() } }
    Timer { id: refocus; interval: 90; onTriggered: if (lb.open && !dialogs.open && !result.open) lb.forceActiveFocus() }

    // ---- shared services
    function removeFromSet(paths) {
        const keep = shots.filter(s => paths.indexOf(s.path) < 0)
        const i = Math.min(index, Math.max(0, keep.length - 1))
        shots = keep
        index = i
        if (!keep.length && open) { open = false; if (owner) owner.forceActiveFocus() }
    }
    function deleteShots(paths, then) {
        const n = paths.length
        app.confirm(n > 1 ? "Delete " + n + " screenshots?" : "Delete this screenshot?",
                    "They are moved to your trash." , "Delete", true, () => {
            let ok = 0
            paths.forEach(p => { if (bridge.deleteScreenshot(p)) ok++ })
            if (open) removeFromSet(paths)
            if (ok) app.showToast(ok > 1 ? ok + " screenshots deleted" : "Screenshot deleted", false)
            if (then) then()
        })
    }
    function renameShot(s) {
        const dot = s.name.lastIndexOf(".")
        const base = dot > 0 ? s.name.substring(0, dot) : s.name
        app.prompt("Rename screenshot", "New file name (extension stays)", base, "Rename", (v) => {
            if (!v || v === base) return
            const np = media.renameScreenshot(s.path, v)
            if (!np) return
            const list = shots.slice()
            for (let i = 0; i < list.length; i++) if (list[i].path === s.path) {
                list[i] = Object.assign({}, list[i], { path: np, url: media.fileUrl(np), name: np.substring(np.lastIndexOf("/") + 1) })
            }
            if (open) shots = list
        })
    }
    property int pendingUpload: 0
    function uploadShots(paths) {
        const many = paths.length > 1
        app.confirm("Upload to " + media.imgurHost() + "?",
                    (many ? "These " + paths.length + " screenshots will be uploaded as a public album" : "This screenshot will be uploaded publicly") +
                    ". Check them for personal information, such as coordinates or server addresses, first.",
                    "Upload", false, () => { pendingUpload = paths.length; media.uploadImgur(paths) })
    }
    Connections {
        target: media
        function onUploadFinished(ok, link, error) { result.show(ok, link, error, lb.pendingUpload) }
    }
    UploadResult { id: result }

    // ---- UI
    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.92) }
    MouseArea { anchors.fill: parent; onClicked: lb.close() }

    Item {
        id: view
        anchors.fill: parent
        anchors.topMargin: 56
        anchors.bottomMargin: 96
        anchors.leftMargin: 70
        anchors.rightMargin: lb.showInfo ? 330 : 70
        clip: true
        PixelScene {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height * 16 / 9); height: width * 9 / 16
            visible: !!lb.cur && img.status !== Image.Ready && img.status !== Image.Loading
            cols: 96
            biome: lb.cur && lb.cur.scene ? lb.cur.scene.biome : "plains"; time: lb.cur && lb.cur.scene ? lb.cur.scene.time : "day"; seed: lb.cur && lb.cur.scene ? lb.cur.scene.seed : 1
        }
        Flickable {
            id: flick
            anchors.fill: parent
            contentWidth: Math.max(width, img.width)
            contentHeight: Math.max(height, img.height)
            boundsBehavior: Flickable.StopAtBounds
            interactive: lb.zoom > 0 && (img.width > width || img.height > height)
            Image {
                id: img
                source: lb.cur ? lb.cur.url : ""
                asynchronous: true
                cache: false
                smooth: lb.scaleNow < 2
                mipmap: true
                fillMode: Image.Stretch
                width: sourceSize.width * lb.scaleNow
                height: sourceSize.height * lb.scaleNow
                x: Math.max(0, (flick.contentWidth - width) / 2)
                y: Math.max(0, (flick.contentHeight - height) / 2)
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: theme.durFast } }
            }
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: (w) => { lb.zoomBy(w.angleDelta.y > 0 ? 1.15 : 1 / 1.15) }
        }
        TapHandler { acceptedButtons: Qt.LeftButton; onDoubleTapped: lb.zoom = lb.zoom > 0 ? 0 : 1 }
        Text { anchors.centerIn: parent; visible: img.status === Image.Error; text: "Can't read this image"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 14 }
    }

    // top bar
    RowLayout {
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        anchors.margins: 18
        spacing: 12
        Column {
            Layout.fillWidth: true
            Text { width: parent.width; text: lb.cur ? lb.cur.name : ""; color: theme.ink; font.family: theme.ui; font.pixelSize: 15; font.weight: Font.Medium; elide: Text.ElideMiddle }
            Text { width: parent.width; text: lb.cur ? [lb.cur.instanceName, bridge.formatRelative(lb.cur.date), (lb.index + 1) + " of " + lb.shots.length].filter(x => x).join("  ·  ") : ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
        }
        Text { text: lb.zoom > 0 ? Math.round(lb.zoom * 100) + "%" : "Fit"; color: theme.ink2; font.family: theme.ui; font.pixelSize: 12 }
        IconButton { icon: "info"; tip: "Details (I)"; onClicked: lb.showInfo = !lb.showInfo }
        IconButton { icon: "x"; tip: "Close (Esc)"; onClicked: lb.close() }
    }

    // details panel
    Rectangle {
        id: panel
        visible: lb.showInfo
        anchors.right: parent.right; anchors.rightMargin: 18
        anchors.top: parent.top; anchors.topMargin: 74
        width: 290; height: infoCol.implicitHeight + 36
        radius: 16; color: theme.glassHi; border.color: theme.line
        MouseArea { anchors.fill: parent }
        Column {
            id: infoCol
            x: 18; y: 18; width: parent.width - 36
            spacing: 12
            Repeater {
                model: lb.cur ? [
                    ["Instance", lb.cur.instanceName || ""],
                    ["Taken", lb.info.dateText || ""],
                    ["Resolution", lb.info.resolution || ""],
                    ["File size", lb.info.sizeText || ""],
                    ["File", lb.cur.name],
                    ["Folder", lb.cur.path.substring(0, lb.cur.path.lastIndexOf("/"))]
                ].filter(r => r[1]) : []
                delegate: Column {
                    required property var modelData
                    width: infoCol.width; spacing: 2
                    Text { text: modelData[0]; color: theme.ink3; font.family: theme.ui; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 0.4 }
                    Text { width: parent.width; text: modelData[1]; color: theme.ink; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WrapAnywhere; maximumLineCount: 3; elide: Text.ElideMiddle }
                }
            }
        }
    }

    // bottom actions
    Row {
        id: actions
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 26
        spacing: 8
        readonly property bool hasInst: !!lb.cur && !!lb.cur.instanceId
        Btn { small: true; visible: actions.hasInst; icon: "image"; text: "Background"; onClicked: bridge.setScreenshotAsHero(lb.cur.instanceId, lb.cur.path) }
        Btn { small: true; icon: "clipboard"; text: "Copy image"; onClicked: bridge.copyImageToClipboard(lb.cur.path) }
        Btn { small: true; icon: "copy"; text: "Copy file"; onClicked: media.copyFiles([lb.cur.path]) }
        Btn { small: true; icon: "export"; text: "Upload"; onClicked: lb.uploadShots([lb.cur.path]) }
        Btn { small: true; icon: "edit"; text: "Rename"; onClicked: lb.renameShot(lb.cur) }
        Btn { small: true; icon: "folder"; text: "Show in folder"; onClicked: bridge.openPath(lb.cur.path.substring(0, lb.cur.path.lastIndexOf("/"))) }
        Btn { small: true; kind: "danger"; icon: "trash"; text: "Delete"; onClicked: lb.deleteShots([lb.cur.path]) }
    }
    IconButton { anchors.left: parent.left; anchors.leftMargin: 14; anchors.verticalCenter: parent.verticalCenter; icon: "back"; size: 48; visible: lb.index > 0; onClicked: lb.step(-1) }
    IconButton { anchors.right: parent.right; anchors.rightMargin: lb.showInfo ? 330 : 14; anchors.verticalCenter: parent.verticalCenter; icon: "fwd"; size: 48; visible: lb.index < lb.shots.length - 1; onClicked: lb.step(1) }

    Keys.onPressed: (e) => {
        if (!lb.cur) { e.accepted = true; return }
        if (e.key === Qt.Key_Left) lb.step(-1)
        else if (e.key === Qt.Key_Right) lb.step(1)
        else if (e.key === Qt.Key_Escape || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) lb.close()
        else if (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal) lb.zoomBy(1.25)
        else if (e.key === Qt.Key_Minus) lb.zoomBy(0.8)
        else if (e.key === Qt.Key_0) lb.zoom = 0
        else if (e.key === Qt.Key_1) lb.zoom = 1
        else if (e.key === Qt.Key_I) lb.showInfo = !lb.showInfo
        else if (e.key === Qt.Key_Delete) lb.deleteShots([lb.cur.path])
        else if (e.key === Qt.Key_F2) lb.renameShot(lb.cur)
        else if (e.key === Qt.Key_U) lb.uploadShots([lb.cur.path])
        else if (e.key === Qt.Key_C) bridge.copyImageToClipboard(lb.cur.path)
        else if (e.key === Qt.Key_B && actions.hasInst) bridge.setScreenshotAsHero(lb.cur.instanceId, lb.cur.path)
        e.accepted = true
    }
}
