import QtQuick
import QtQuick.Layouts

// A modpack / mod / shader page from Discover: description, gallery, versions + changelog, install.
FocusScope {
    id: pd
    property var project: null
    property var backend: catalog
    property string target: ""
    property var installedKeys: ({})
    property var scene: null
    property var details: null
    property var extra: null
    property var versions: []
    property int versionIdx: -1
    property bool versionsLoading: false
    property string tab: "about"
    signal closed()
    signal installPack(int versionIndex, string versionName)
    readonly property bool isPack: !!project && project.kind === "modpack"
    readonly property var targetInst: target ? app.instById(target) : null
    readonly property bool have: !!project && !isPack && !!installedKeys[project.key]
    readonly property var curVer: versionIdx >= 0 ? versions.find(v => v.index === versionIdx) || null : null
    readonly property var gallery: extra && extra.gallery ? extra.gallery : (details && details.gallery ? details.gallery : [])
    readonly property var stats: {
        const o = [], x = extra || {}, d = details || {}
        const dl = x.downloads || (project && project.downloads)
        if (dl) o.push(["dl", fmt(dl) + " downloads"])
        if (x.followers) o.push(["star", fmt(x.followers) + " followers"])
        if (x.updated) o.push(["swap", "Updated " + x.updated.slice(0, 10)])
        if (x.license) o.push(["file", x.license])
        if (x.clientSide && x.clientSide !== "unknown") o.push(["box", "Client: " + x.clientSide])
        if (x.serverSide && x.serverSide !== "unknown") o.push(["box", "Server: " + x.serverSide])
        return o
    }
    function fmt(n) { return n >= 1e6 ? (n / 1e6).toFixed(1) + "M" : n >= 1e3 ? (n / 1e3).toFixed(1).replace(/\.0$/, "") + "K" : "" + n }

    function load(p) {
        details = null; extra = null; versions = []; versionIdx = -1; versionsLoading = true; tab = "about"
        flick.contentY = 0
        backend.loadDetails(p.key)
        backend.loadVersions(p.key, p.kind === "modpack" ? "" : target)
        installBtn.forceActiveFocus()
    }
    onTargetChanged: if (project && !isPack) { versionsLoading = true; backend.loadVersions(project.key, target) }
    function onVersions(key, v) {
        if (!project || key !== project.key) return
        versions = v; versionsLoading = false
        versionIdx = -1
        for (let i = 0; i < v.length; i++) if (("" + v[i].type).toLowerCase() === "release") { versionIdx = v[i].index; break }
        if (versionIdx < 0 && v.length) versionIdx = v[0].index
    }
    Connections {
        target: pd.backend
        function onDetailsLoaded(key, d) { if (pd.project && key === pd.project.key) pd.details = d }
        function onVersionsLoaded(key, v) { pd.onVersions(key, v) }
    }
    Connections {
        target: catalog
        function onDetailsExtra(key, x) { if (pd.project && key === pd.project.key) pd.extra = x }
    }
    function doInstall() {
        if (isPack) installPack(versionIdx, curVer ? curVer.name : "")
        else { catalog.install(project.key, versionIdx, target); closed() }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: col.implicitHeight + 40
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ColumnLayout {
            id: col
            width: flick.width
            y: 14
            spacing: 18

            Rectangle {
                Layout.preferredHeight: 30; Layout.preferredWidth: bk.implicitWidth + 24; radius: 15
                color: bkm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                border.width: activeFocus ? 2 : 0; border.color: theme.accent
                activeFocusOnTab: true
                Row { id: bk; anchors.centerIn: parent; spacing: 6
                    Icon { name: "back"; size: 14; color: theme.ink2; anchors.verticalCenter: parent.verticalCenter }
                    Text { text: "Discover"; color: theme.ink2; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter } }
                MouseArea { id: bkm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pd.closed() }
                Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { pd.closed(); e.accepted = true } }
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 220
                Rounded {
                    anchors.fill: parent; radius: 20
                    CoverArt { anchors.fill: parent; hero: true; r: pd.project; scene: pd.scene; sceneCols: 96 }
                    Rectangle { anchors.fill: parent; gradient: Gradient {
                        GradientStop { position: 0.3; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(5/255, 7/255, 12/255, 0.9) } } }
                }
                RowLayout {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    anchors.margins: 24
                    spacing: 18
                    Rounded {
                        Layout.preferredWidth: 88; Layout.preferredHeight: 88; radius: 18
                        visible: !!pd.project && !!pd.project.iconUrl
                        Rectangle { anchors.fill: parent; color: "#141924" }
                        Image { anchors.fill: parent; source: pd.project ? pd.project.iconUrl : ""; sourceSize: Qt.size(176, 176); fillMode: Image.PreserveAspectCrop }
                    }
                    Column {
                        Layout.fillWidth: true
                        spacing: 6
                        Text { width: parent.width; text: pd.project ? pd.project.name : ""; color: theme.ink; font.family: theme.display; font.weight: Font.Light; font.pixelSize: 38; elide: Text.ElideRight }
                        Row { spacing: 10
                            Text { text: pd.project ? (pd.project.author ? "by " + pd.project.author + "  ·  " : "") + ({ modrinth: "Modrinth", curseforge: "CurseForge", atl: "ATLauncher", ftb: "FTB", technic: "Technic", ftbapp: "FTB App" })[pd.project.provider] : ""; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                            Chip { visible: pd.have; text: "Installed"; tone: "live"; icon: "check" } }
                    }
                }
            }

            // install row
            Flow {
                Layout.fillWidth: true
                spacing: 10
                Btn {
                    id: installBtn
                    kind: "play"; icon: "dl"
                    text: pd.isPack ? "Install as new instance" : (pd.have ? "Install again into " : "Install into ") + (pd.targetInst ? pd.targetInst.name : "…")
                    enabled: (pd.isPack || !!pd.targetInst) && pd.versionIdx >= 0
                    onClicked: pd.doInstall()
                    KeyNavigation.right: verSel
                    Keys.onEscapePressed: pd.closed()
                }
                Select {
                    id: verSel
                    height: 50; implicitWidth: 300
                    placeholder: pd.versionsLoading ? "Loading versions…" : pd.versions.length ? "Pick a version" : "No compatible versions"
                    options: pd.versions.map(v => [v.index, v.name, [v.type, v.mcVersions ? v.mcVersions.slice(0, 3).join(", ") : "", v.date ? v.date.slice(0, 10) : ""].filter(x => x).join("  ·  ")])
                    value: pd.versionIdx
                    onPicked: (v) => pd.versionIdx = v
                    KeyNavigation.left: installBtn
                    KeyNavigation.right: tgtSel
                }
                Select {
                    id: tgtSel
                    visible: !pd.isPack
                    height: 50; implicitWidth: 260
                    options: bridge.instances.map(i => [i.id, i.name, i.loader + " " + i.mcVersion])
                    value: pd.target
                    onPicked: (v) => app.discoverTarget = v
                }
                Btn { kind: "round"; icon: "globe"; visible: !!pd.project && !!pd.project.website; onClicked: bridge.openUrl(pd.project.website) }
            }
            Text {
                visible: !pd.versionsLoading && pd.versions.length === 0
                text: pd.isPack ? "This project has no downloadable versions." : "No version fits " + (pd.targetInst ? pd.targetInst.loader + " " + pd.targetInst.mcVersion : "that instance") + ". Pick another instance, or look in Discover with the filters loosened."
                color: theme.danger; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap; Layout.fillWidth: true
            }
            Text {
                visible: !!pd.curVer && pd.curVer.downloadable === false
                text: "The author has turned off third-party downloads for this file. Orbital will open its page so you can download it there."
                color: theme.ink2; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap; Layout.fillWidth: true
            }

            // stats + categories + links
            Flow {
                Layout.fillWidth: true
                spacing: 8
                visible: pd.stats.length > 0 || !!pd.extra || !!pd.details
                Repeater { model: pd.stats; delegate: Chip { required property var modelData; icon: modelData[0]; text: modelData[1] } }
                Repeater { model: pd.extra && pd.extra.categories ? pd.extra.categories : []; delegate: Chip { required property var modelData; text: modelData; tone: "acc" } }
                Repeater { model: pd.extra && pd.extra.loaders ? pd.extra.loaders : []; delegate: Chip { required property var modelData; text: modelData } }
                Repeater {
                    model: pd.details ? [["Source", pd.details.sourceUrl], ["Issues", pd.details.issuesUrl], ["Wiki", pd.details.wikiUrl], ["Discord", pd.details.discordUrl]].filter(l => l[1]) : []
                    delegate: Btn { required property var modelData; small: true; icon: "link"; text: modelData[0]; onClicked: bridge.openUrl(modelData[1]) }
                }
            }

            // gallery
            ListView {
                id: gal
                Layout.fillWidth: true
                Layout.preferredHeight: 150
                visible: pd.gallery.length > 0
                orientation: ListView.Horizontal
                spacing: 10
                clip: true
                model: pd.gallery
                boundsBehavior: Flickable.StopAtBounds
                delegate: Rounded {
                    required property var modelData
                    required property int index
                    width: 240; height: 150; radius: 12
                    Rectangle { anchors.fill: parent; color: "#141924" }
                    Image { anchors.fill: parent; source: modelData.url; sourceSize: Qt.size(480, 300); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                    Rectangle { anchors.fill: parent; color: "transparent"; border.width: gm.containsMouse ? 2 : 0; border.color: theme.accent; radius: 12 }
                    MouseArea { id: gm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: lightbox.show(pd.gallery.map(g => ({ url: g.url, name: g.title || "" })), index) }
                }
            }

            Seg {
                options: [["about", "About"], ["versions", "Versions" + (pd.versions.length ? " (" + pd.versions.length + ")" : "")]]
                value: pd.tab
                onPicked: (v) => pd.tab = v
            }

            // description
            Rectangle {
                Layout.fillWidth: true
                Layout.maximumWidth: 900
                visible: pd.tab === "about"
                implicitHeight: body.implicitHeight + 40
                radius: 16; color: theme.glass; border.color: theme.line
                Text {
                    id: body
                    x: 20; y: 20; width: parent.width - 40
                    text: pd.details ? (pd.details.body || pd.details.description || "") : "Loading…"
                    textFormat: Text.RichText
                    wrapMode: Text.WordWrap
                    color: theme.ink2; font.family: theme.ui; font.pixelSize: 14
                    lineHeight: 1.35
                    linkColor: theme.accent
                    onLinkActivated: (l) => bridge.openUrl(l)
                    MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
                }
            }

            // versions + changelog
            ColumnLayout {
                Layout.fillWidth: true
                Layout.maximumWidth: 900
                visible: pd.tab === "versions"
                spacing: 8
                Text { visible: pd.versions.length === 0; text: pd.versionsLoading ? "Loading versions…" : "No versions."; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
                Repeater {
                    model: pd.versions
                    delegate: Rectangle {
                        id: vr
                        required property var modelData
                        readonly property bool sel: modelData.index === pd.versionIdx
                        Layout.fillWidth: true
                        implicitHeight: vcol.implicitHeight + 24
                        radius: 12
                        color: sel ? theme.tint(theme.accent, 0.16) : vm.containsMouse ? theme.hover : theme.glass
                        border.color: activeFocus ? theme.accent : sel ? theme.tint(theme.accent, 0.4) : theme.line
                        border.width: activeFocus ? 2 : 1
                        activeFocusOnTab: true
                        ColumnLayout {
                            id: vcol
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                            spacing: 6
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                Text { text: modelData.name; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                Chip { visible: !!modelData.type; text: modelData.type; implicitHeight: 22 }
                                Text { text: modelData.date ? modelData.date.slice(0, 10) : ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 11 }
                            }
                            Text { visible: !!modelData.mcVersions && modelData.mcVersions.length > 0
                                   Layout.fillWidth: true; text: (modelData.loaders && modelData.loaders.length ? modelData.loaders.join(", ") + "  ·  " : "") + (modelData.mcVersions ? modelData.mcVersions.join(", ") : "")
                                   color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; wrapMode: Text.WordWrap }
                            Text { visible: vr.sel && !!modelData.changelog; Layout.fillWidth: true; text: modelData.changelog || ""; textFormat: Text.MarkdownText; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap; linkColor: theme.accent; onLinkActivated: (l) => bridge.openUrl(l) }
                        }
                        MouseArea { id: vm; anchors.fill: parent; z: -1; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pd.versionIdx = modelData.index }
                        Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { pd.versionIdx = modelData.index; e.accepted = true } }
                    }
                }
            }
        }
    }
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Escape || e.key === Qt.Key_Backspace) { pd.closed(); e.accepted = true } }
}
