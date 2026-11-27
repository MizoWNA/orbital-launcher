import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

// Orbital shell. Context objects provided by C++ (or preview/): bridge, catalog, prefs, orbitalTasks.
FocusScope {
    id: app
    focus: true

    Theme {
        id: theme
        accent: prefs.get("accent", "#4f9dff")
        motion: prefs.get("motion", true)
        blur: prefs.get("blur", true)
        // "auto": keyboard glyphs until a controller is used, then that controller's own glyphs
        property string glyphPref: prefs.get("glyphs", "auto")
        glyphs: glyphPref !== "auto" ? glyphPref : gamepad.usingPad ? gamepad.style : "keyboard"
        // user's size, shrunk on short windows (e.g. a half-height tiled window) so the home still fits
        property real tileBase: ({ small: 112, medium: 132, large: 156 })[prefs.get("tileSize", "medium")] || 132
        tile: Math.round(tileBase * Math.max(0.7, Math.min(1, app.height / 900)))
        tileFocus: tile * 1.4
        side: Math.max(16, Math.min(56, app.width * 0.04))
    }
    Connections {
        target: bridge
        function onSheetRequested(kind, id, arg) { app.openSheet(kind, id, arg) }
        function onHubRequested(id, tab) { app.openHub(id, tab) }
    }
    Connections {
        target: crashApi
        function onCrashed(id) {
            const i = app.instById(id)
            app.showToast((i ? i.name : "The game") + " crashed", true, "View log", () => app.openHub(id, "logs"))
        }
    }
    Connections {
        target: prefs
        function onChanged(key) {
            if (key === "accent") theme.accent = prefs.get("accent", "#4f9dff")
            else if (key === "motion") theme.motion = prefs.get("motion", true)
            else if (key === "blur") theme.blur = prefs.get("blur", true)
            else if (key === "glyphs") theme.glyphPref = prefs.get("glyphs", "auto")
            else if (key === "tileSize") theme.tileBase = ({ small: 112, medium: 132, large: 156 })[prefs.get("tileSize", "medium")] || 132
        }
    }
    FontLoader { source: "fonts/Inter.ttf" }
    FontLoader { source: "fonts/Sora.ttf" }
    FontLoader { source: "fonts/Silkscreen-Regular.ttf" }
    FontLoader { source: "fonts/Silkscreen-Bold.ttf" }

    readonly property var tabNames: ["Discover", "Library", "Screenshots", "Servers", "Settings"]
    property int tabIndex: 1
    property var focusInst: null          // instance under focus in the Library row (drives the hero)
    property var updates: ({})            // instanceId -> modpack update info
    property string discoverTarget: ""   // instance Discover installs mods/packs into
    readonly property bool overlayOpen: sheet.open || accountsPop.open || dialogs.open || lightbox.open || iconSheet.open || exportSheet.open || shortcutSheet.open || javaSheet.open || aboutSheet.open || newsSheet.open || sheetCount > 0 || osk.open
    readonly property var lib: libLoader.item
    property int sheetCount: 0            // SheetFrames currently open (they register themselves)
    property var sheetFrames: []

    function openSettings(section) {
        dismissOverlays(); goTab(4)
        const v = views.children[4]
        if (v && v.item) v.item.openSection(section)
        else if (v) { v.active = true; Qt.callLater(function () { if (v.item) v.item.openSection(section) }) }
    }
    function dismissOverlays() { sheet.open = false; accountsPop.open = false; lightbox.open = false; iconSheet.open = false; exportSheet.open = false; shortcutSheet.open = false; javaSheet.open = false; aboutSheet.open = false; newsSheet.open = false; for (const f of sheetFrames) if (f) f.open = false }
    // in-window sheets that replaced the classic dialogs
    function openOsk(field) { osk.show(field) }
    function pickIcon(key, cb, back) { iconSheet.pick(key, cb, back) }
    function openSheet(kind, id, arg) {
        sheet.open = false
        if (kind === "icon") { const i = instById(id); if (i) iconSheet.pick(i.iconKey, function (k) { bridge.setIcon(id, k) }, null) }
        else if (kind === "export") exportSheet.show(id, arg || "zip")
        else if (kind === "shortcut") shortcutSheet.show(id)
        else if (kind === "copy") copySheet.show(id)
        else if (kind === "java") javaSheet.show()
        else if (kind === "about") aboutSheet.show()
        else if (kind === "news") newsSheet.show()
        else if (kind === "skins") skinSheet.show(arg === "" || arg === undefined ? -1 : parseInt(arg))
        else if (kind === "create") {
            goTab(0); pendingCreate = arg || ""; createRetry.tries = 0; createRetry.restart()
        }
    }
    property string pendingCreate: ""
    Timer {
        id: createRetry
        interval: 80; repeat: true
        property int tries: 0
        onTriggered: {
            const d = views.children[0].item
            if (d) { stop(); d.openCreate(app.pendingCreate) }
            else if (++tries > 40) stop()
        }
    }
    function goTab(i) {
        tabIndex = (i + tabNames.length) % tabNames.length
        Qt.callLater(function () { const v = views.children[tabIndex]; if (v && v.item && v.item.takeFocus) v.item.takeFocus(); else if (v) v.forceActiveFocus() })
    }
    function showToast(text, error, actionLabel, actionFn) { toasts.push(text, !!error, actionLabel, actionFn) }
    function openHub(id, tab) {
        dismissOverlays()
        goTab(1)
        if (lib) { lib.selectInstance(id); lib.openHub(tab) }
    }
    function openOptions(target) { sheet.show(target) }
    function openAccounts(anchorItem, launchFor) { accountsPop.show(anchorItem, launchFor || "") }
    function confirmKill(id) { dialogs.confirm("Kill Minecraft?", "This can corrupt the instance. Only use it if the game is frozen.", "Kill", true, function () { bridge.kill(id) }) }
    function confirm(title, body, okText, danger, cb, onCancel) { dialogs.confirm(title, body, okText, danger, cb, onCancel) }
    function prompt(title, label, value, okText, cb, onCancel) { dialogs.prompt(title, label, value, okText, cb, onCancel) }
    function instById(id) { const l = bridge.instances; for (let i = 0; i < l.length; i++) if (l[i].id === id) return l[i]; return null }
    function loaderColor(l) { return ({ Vanilla: "#6cc04a", Fabric: "#dbb68a", Forge: "#e0703a", NeoForge: "#f28c38", Quilt: "#a98cff", LiteLoader: "#7fa7d9" })[l] || "#9aa3b5" }
    function discover(kind, query) { goTab(0); Qt.callLater(function () { const d = views.children[0].item; if (d) d.open(kind || "", query || "") }) }

    Connections {
        target: bridge
        function onToast(text, error) { app.showToast(text, error) }
        // C++ code paths that used to open widget message boxes / input dialogs ask through here
        function onDialogRequested(id, mode, title, body, okText, danger, value) {
            if (mode === "choose") dialogs.choose(title, JSON.parse(value), "", (k) => bridge.dialogAnswered(id, true, k), () => bridge.dialogAnswered(id, false, ""), body)
            else if (mode === "checklist") checklistSheet.ask(id, title, body, okText, JSON.parse(value))
            else if (mode === "blocked") blockedSheet.ask(id, title, body)
            else if (mode === "prompt") app.prompt(title, body, value, okText, (v) => bridge.dialogAnswered(id, true, v), () => bridge.dialogAnswered(id, false, ""))
            else app.confirm(title, body, okText, danger, () => bridge.dialogAnswered(id, true, ""), () => bridge.dialogAnswered(id, false, ""))
        }
    }
    Connections {
        target: catalog
        function onMessage(text, error) { app.showToast(text, error) }
        function onPackUpdateChecked(id, info) { const u = Object.assign({}, app.updates); u[id] = info; app.updates = u }
    }
    Connections {
        target: orbitalTasks
        function onTaskFinished(title, ok, error) { if (!ok) app.showToast(title + " failed: " + error, true) }
    }
    // check managed packs for updates once at start and every few hours
    function checkUpdates() { bridge.instances.forEach(function (i) { if (i.managed) catalog.checkPackUpdate(i.id) }) }
    property bool warm: false
    Timer { interval: 2500; running: true; onTriggered: app.warm = true }
    Timer { interval: 1500; running: true; onTriggered: app.checkUpdates() }
    Timer { interval: 3 * 3600 * 1000; running: true; repeat: true; onTriggered: app.checkUpdates() }

    Rectangle { anchors.fill: parent; color: theme.voidColor }

    Stage {
        id: stage
        anchors.fill: parent
        inst: app.focusInst
        mode: app.overlayOpen || app.tabIndex !== 1 ? "dim" : (app.lib && app.lib.hubOpen ? "hub" : "")
    }

    // drop files / links anywhere to import them
    DropArea {
        anchors.fill: parent
        onDropped: (drop) => { if (drop.hasUrls) { bridge.importUrls(drop.urls); drop.accept() } }
    }

    ColumnLayout {
        id: chrome
        anchors.fill: parent
        anchors.leftMargin: theme.side
        anchors.rightMargin: theme.side
        spacing: 0

        // ---- top bar
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 18
            Layout.bottomMargin: 6
            spacing: 16

            Rectangle {
                id: acctBtn
                Layout.preferredHeight: 44
                Layout.preferredWidth: acctRow.implicitWidth + 18
                radius: 22
                color: acctMouse.containsMouse ? theme.hover : "transparent"
                RowLayout {
                    id: acctRow
                    anchors.left: parent.left; anchors.leftMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Avatar { account: bridge.defaultAccount; size: 36; ring: true }
                    Column {
                        Text { text: bridge.defaultAccount ? bridge.defaultAccount.name : "No account"; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Row {
                            spacing: 5
                            Rectangle { width: 6; height: 6; radius: 3; anchors.verticalCenter: parent.verticalCenter; color: bridge.defaultAccount ? theme.ok : theme.danger }
                            Text { text: bridge.defaultAccount ? bridge.defaultAccount.typeLabel : "Add one in Settings"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 11 }
                        }
                    }
                }
                MouseArea { id: acctMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: app.openAccounts(acctBtn) }
            }
            Item { Layout.fillWidth: true }
            IconButton {
                icon: "dl"; tip: "Downloads"
                dot: orbitalTasks.activeCount > 0
                onClicked: dock.expanded = !dock.expanded
            }
            IconButton { icon: "search"; tip: "Search  /"; onClicked: app.discover("", "") }
            IconButton { icon: "gear"; tip: "Settings"; onClicked: app.goTab(4) }
            Text {
                id: clock
                Layout.leftMargin: 12
                color: theme.ink; font.family: theme.ui; font.pixelSize: 15; font.weight: Font.Medium
                font.features: { "tnum": 1 }
                text: Qt.formatTime(new Date(), Qt.locale().timeFormat(Locale.ShortFormat))
                Timer { interval: 5000; running: true; repeat: true; onTriggered: clock.text = Qt.formatTime(new Date(), Qt.locale().timeFormat(Locale.ShortFormat)) }
            }
        }

        // ---- tabs
        Row {
            Layout.topMargin: 6
            Layout.bottomMargin: 2
            spacing: 4
            Kc { key: "Q"; anchors.verticalCenter: parent.verticalCenter; MouseArea { anchors.fill: parent; onClicked: app.goTab(app.tabIndex - 1) } }
            Item { width: 4; height: 1 }
            Repeater {
                model: app.tabNames
                delegate: Rectangle {
                    required property int index
                    required property string modelData
                    height: 36
                    width: tl.implicitWidth + 32
                    radius: 18
                    color: app.tabIndex === index ? Qt.rgba(1, 1, 1, 0.15) : "transparent"
                    Behavior on color { ColorAnimation { duration: theme.durFast } }
                    Text {
                        id: tl
                        anchors.centerIn: parent
                        text: modelData
                        color: app.tabIndex === index || tm.containsMouse ? theme.ink : theme.ink2
                        font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium
                    }
                    MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: app.goTab(index) }
                }
            }
            Item { width: 4; height: 1 }
            Kc { key: "E"; anchors.verticalCenter: parent.verticalCenter; MouseArea { anchors.fill: parent; onClicked: app.goTab(app.tabIndex + 1) } }
        }

        // ---- views
        Item {
            id: views
            Layout.fillWidth: true
            Layout.fillHeight: true
            // extend past the side gutters so focus rings and row overflow aren't cut; content is inset again below
            Layout.leftMargin: -16
            Layout.rightMargin: -theme.side
            clip: true
            readonly property real inL: 16
            readonly property real inR: theme.side
            Loader { id: discoverLoader; anchors.fill: parent; anchors.leftMargin: views.inL; anchors.rightMargin: views.inR; visible: app.tabIndex === 0; active: false; onVisibleChanged: if (visible) active = true; Component.onCompleted: if (visible) active = true; asynchronous: true; source: "Discover.qml" }
            Loader { id: libLoader; anchors.fill: parent; anchors.leftMargin: views.inL; anchors.rightMargin: views.inR; visible: app.tabIndex === 1; source: "Library.qml" }
            Loader { anchors.fill: parent; anchors.leftMargin: views.inL; anchors.rightMargin: views.inR; visible: app.tabIndex === 2; active: false; onVisibleChanged: if (visible) active = true; Component.onCompleted: if (visible) active = true; asynchronous: true; source: "ScreenshotsView.qml" }
            Loader { anchors.fill: parent; anchors.leftMargin: views.inL; anchors.rightMargin: views.inR; visible: app.tabIndex === 3; active: false; onVisibleChanged: if (visible) active = true; Component.onCompleted: if (visible) active = true; asynchronous: true; source: "ServersView.qml" }
            Loader { anchors.fill: parent; anchors.leftMargin: views.inL; anchors.rightMargin: views.inR; visible: app.tabIndex === 4; active: false; onVisibleChanged: if (visible) active = true; Component.onCompleted: if (visible) active = true; Connections { target: app; function onWarmChanged() { parent.active = true } } asynchronous: true; source: "SettingsView.qml" }
        }

        HintBar { Layout.fillWidth: true }
    }

    TaskDock { id: dock }
    Toasts { id: toasts }
    OptionsSheet { id: sheet }
    AccountsPopover { id: accountsPop }
    Lightbox { id: lightbox }
    IconSheet { id: iconSheet }
    ExportSheet { id: exportSheet }
    ShortcutSheet { id: shortcutSheet }
    JavaSheet { id: javaSheet }
    AboutSheet { id: aboutSheet }
    NewsSheet { id: newsSheet }
    CopySheet { id: copySheet }
    SkinSheet { id: skinSheet }
    ChecklistSheet { id: checklistSheet }
    OnScreenKeyboard { id: osk }
    BlockedModsSheet { id: blockedSheet }
    Connections { target: skinsApi; function onMessage(text, error) { app.showToast(text, error) } }
    Dialogs { id: dialogs }

    // ---- global keys (children handle theirs first)
    Keys.onPressed: (e) => {
        if (app.overlayOpen) return
        if (e.key === Qt.Key_Q && !(e.modifiers & Qt.ControlModifier)) { app.goTab(app.tabIndex - 1); e.accepted = true }
        else if (e.key === Qt.Key_E && !(e.modifiers & Qt.ControlModifier)) { app.goTab(app.tabIndex + 1); e.accepted = true }
        else if (e.key === Qt.Key_Slash) { app.discover("", ""); e.accepted = true }
        else if (e.key === Qt.Key_Escape && app.tabIndex !== 1) { app.goTab(1); e.accepted = true }
        else if (e.key === Qt.Key_Comma && (e.modifiers & Qt.ControlModifier)) { app.goTab(4); e.accepted = true }
        else if (e.key === Qt.Key_N && (e.modifiers & Qt.ControlModifier)) { app.discover("", ""); e.accepted = true }
    }
    Component.onCompleted: goTab(1)
}
