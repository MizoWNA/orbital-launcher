import QtQuick
import QtQuick.Layouts

// Blank instance: pick a Minecraft version (release / snapshot / beta / alpha / experiment), optionally a loader.
FocusScope {
    id: ci
    signal closed()
    property string mcSearch: ""
    property var types: ({ release: true, snapshot: false, old_beta: false, old_alpha: false, experiment: false })
    property string mc: ""
    property string loader: ""          // "" = vanilla
    property string loaderVer: ""
    property var loaderVers: []
    property bool loaderLoading: false
    readonly property var typeDefs: [["release", "Release"], ["snapshot", "Snapshot"], ["old_beta", "Beta"], ["old_alpha", "Alpha"], ["experiment", "Experiment"]]
    readonly property var loaderDefs: [["", "Vanilla"], ["forge", "Forge"], ["neoforge", "NeoForge"], ["fabric", "Fabric"], ["quilt", "Quilt"], ["liteloader", "LiteLoader"]]
    readonly property var filtered: {
        const q = mcSearch.trim().toLowerCase(), t = types
        return catalog.sources.mcVersions.filter(v => t[v.type] && (!q || v.version.toLowerCase().indexOf(q) >= 0))
    }
    readonly property bool ready: mc !== "" && (loader === "" || (loaderVer !== "" && !loaderLoading))

    function open() {
        catalog.sources.loadMcVersions(false)
        if (!mc && filtered.length) mc = filtered[0].version
        mcField.input.forceActiveFocus()
    }
    function pickMc(v) { mc = v; if (loader) loadLoader() }
    function setLoader(l) { loader = l; loaderVer = ""; loaderVers = []; if (l) loadLoader() }
    function loadLoader() { loaderVer = ""; loaderVers = []; loaderLoading = true; catalog.sources.loadLoaderVersions(loader, mc) }
    function create() {
        if (!ready) return
        const g = form.groupValue
        catalog.sources.createInstance(form.name.trim() || suggestedName(), g, form.icon, mc, loader, loaderVer)
        closed()
    }
    function suggestedName() { return mc + (loader ? " " + loaderDefs.find(d => d[0] === loader)[1] : "") }
    onMcChanged: if (!form.nameTouched) form.setName(suggestedName())
    onLoaderChanged: if (!form.nameTouched) form.setName(suggestedName())
    Component.onCompleted: { catalog.sources.loadMcVersions(false) }

    Connections {
        target: catalog.sources
        function onMcVersionsChanged() { if (!ci.mc && ci.filtered.length) ci.mc = ci.filtered[0].version }
        function onLoaderVersionsLoaded(l, m, list) {
            if (l !== ci.loader || m !== ci.mc) return
            ci.loaderLoading = false; ci.loaderVers = list
            const rec = list.find(x => x.recommended)
            ci.loaderVer = rec ? rec.version : list.length ? list[0].version : ""
        }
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
            spacing: 16
            Rectangle {
                Layout.preferredHeight: 30; Layout.preferredWidth: bk.implicitWidth + 24; radius: 15
                color: bkm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                border.width: activeFocus ? 2 : 0; border.color: theme.accent
                activeFocusOnTab: true
                Row { id: bk; anchors.centerIn: parent; spacing: 6
                    Icon { name: "back"; size: 14; color: theme.ink2; anchors.verticalCenter: parent.verticalCenter }
                    Text { text: "Discover"; color: theme.ink2; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter } }
                MouseArea { id: bkm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ci.closed() }
                Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { ci.closed(); e.accepted = true } }
            }
            Text { text: "New blank instance"; color: theme.ink; font.family: theme.display; font.weight: Font.Light; font.pixelSize: 34 }

            GridLayout {
                Layout.fillWidth: true
                columns: width > 820 ? 2 : 1
                columnSpacing: 22; rowSpacing: 18

                // ---- Minecraft version
                ColumnLayout {
                    Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                    spacing: 10
                    Text { text: "Minecraft version"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.8; font.capitalization: Font.AllUppercase }
                    Field { id: mcField; Layout.fillWidth: true; implicitHeight: 42; icon: "search"; placeholder: "Filter versions"; onEdited: ci.mcSearch = text; KeyNavigation.down: typeRow }
                    Flow {
                        id: typeRow
                        Layout.fillWidth: true; spacing: 6
                        Repeater {
                            model: ci.typeDefs
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool on: ci.types[modelData[0]]
                                height: 30; width: tl.implicitWidth + 26; radius: 15
                                color: on ? theme.ink : (tm.containsMouse ? theme.fillHi : theme.fill)
                                border.width: activeFocus ? 2 : 0; border.color: theme.accent
                                activeFocusOnTab: true
                                function flip() { const t = Object.assign({}, ci.types); t[modelData[0]] = !t[modelData[0]]; ci.types = t }
                                Text { id: tl; anchors.centerIn: parent; text: modelData[1]; color: parent.on ? theme.inkContrast : theme.ink; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.Medium }
                                MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.flip() }
                                Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { flip(); e.accepted = true } }
                            }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: 340
                        radius: 14; color: theme.glass; border.color: theme.line
                        ListView {
                            id: mcList
                            anchors.fill: parent; anchors.margins: 6
                            clip: true
                            model: ci.filtered
                            keyNavigationEnabled: true
                            activeFocusOnTab: true
                            boundsBehavior: Flickable.StopAtBounds
                            onActiveFocusChanged: if (activeFocus && count && currentIndex < 0) currentIndex = 0
                            currentIndex: { for (let i = 0; i < ci.filtered.length; i++) if (ci.filtered[i].version === ci.mc) return i; return -1 }
                            highlightFollowsCurrentItem: true
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                width: mcList.width; height: 38; radius: 9
                                color: modelData.version === ci.mc ? theme.tint(theme.accent, 0.26) : vm.containsMouse ? theme.hover : "transparent"
                                border.width: mcList.activeFocus && ListView.isCurrentItem ? 2 : 0; border.color: theme.accent
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                                    Text { text: modelData.version; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium }
                                    Chip { visible: modelData.recommended; text: "Latest"; tone: "acc"; implicitHeight: 20 }
                                    Item { Layout.fillWidth: true }
                                    Text { text: ({ release: "Release", snapshot: "Snapshot", old_beta: "Beta", old_alpha: "Alpha", experiment: "Experiment" })[modelData.type] || modelData.type; color: theme.ink3; font.family: theme.ui; font.pixelSize: 11 }
                                    Text { text: modelData.date ? modelData.date.slice(0, 10) : ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 11 }
                                }
                                MouseArea { id: vm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { mcList.currentIndex = index; ci.pickMc(modelData.version) } }
                            }
                            Keys.onPressed: (e) => {
                                if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && currentIndex >= 0) { ci.pickMc(ci.filtered[currentIndex].version); e.accepted = true }
                            }
                            Text { anchors.centerIn: parent; visible: ci.filtered.length === 0; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13
                                text: catalog.sources.mcLoading ? "Loading versions…" : "No versions match." }
                        }
                    }
                }

                // ---- loader + naming
                ColumnLayout {
                    Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                    spacing: 12
                    Text { text: "Mod loader"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.8; font.capitalization: Font.AllUppercase }
                    Flow {
                        Layout.fillWidth: true; spacing: 6
                        Repeater {
                            model: ci.loaderDefs
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool on: ci.loader === modelData[0]
                                height: 32; width: ll.implicitWidth + 28; radius: 16
                                color: on ? theme.ink : (lm.containsMouse ? theme.fillHi : theme.fill)
                                border.width: activeFocus ? 2 : 0; border.color: theme.accent
                                activeFocusOnTab: true
                                Text { id: ll; anchors.centerIn: parent; text: modelData[1]; color: parent.on ? theme.inkContrast : theme.ink; font.family: theme.ui; font.pixelSize: 13; font.weight: Font.Medium }
                                MouseArea { id: lm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ci.setLoader(modelData[0]) }
                                Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { ci.setLoader(modelData[0]); e.accepted = true } }
                            }
                        }
                    }
                    RowLayout {
                        visible: ci.loader !== ""
                        Layout.fillWidth: true; spacing: 10
                        Text { text: "Version"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
                        Select {
                            Layout.preferredWidth: 260
                            placeholder: ci.loaderLoading ? "Loading…" : "None for " + ci.mc
                            options: ci.loaderVers.map(v => [v.version, v.version, [v.recommended ? "Recommended" : "", v.type].filter(x => x).join("  ·  ")])
                            value: ci.loaderVer
                            onPicked: (v) => ci.loaderVer = v
                        }
                        Text { Layout.fillWidth: true; visible: !ci.loaderLoading && ci.loaderVers.length === 0 && ci.mc !== ""; text: "This loader doesn't support " + ci.mc + "."; color: theme.danger; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight }
                    }
                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.line }
                    CreateForm {
                        id: form
                        Layout.fillWidth: true
                        namePlaceholder: ci.suggestedName()
                        autoLabel: "Default"
                        onAccepted: ci.create()
                    }
                    Btn {
                        id: createBtn
                        kind: "play"; icon: "plus"
                        text: ci.ready ? "Create " + ci.suggestedName() : "Pick a version"
                        enabled: ci.ready
                        onClicked: ci.create()
                    }
                }
            }
        }
    }
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Escape) { ci.closed(); e.accepted = true } }
}
