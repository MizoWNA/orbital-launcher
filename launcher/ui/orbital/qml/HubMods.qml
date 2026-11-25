import QtQuick
import QtQuick.Layouts

// Installed content for an instance. `group` "mods" = mods / core mods / nil mods,
// "packs" = resource packs / texture packs / shaders / data packs.
ColumnLayout {
    id: p
    property string instId: ""
    property string group: "mods"
    property string kind: "mods"
    property var model: null
    property var kinds: []
    spacing: 14
    readonly property var inst: app.instById(instId)
    readonly property bool canDiscover: kind === "mods" || kind === "resourcepacks" || kind === "shaderpacks" || kind === "datapacks"
    readonly property bool canUpdate: kind !== "coremods" && kind !== "nilmods"
    readonly property string discoverKind: ({ mods: "mod", resourcepacks: "resourcepack", shaderpacks: "shaderpack", datapacks: "datapack" })[kind] || ""
    readonly property var labels: ({ mods: "Mods", coremods: "Core mods", nilmods: "Nil mods", resourcepacks: "Resource packs", texturepacks: "Texture packs", shaderpacks: "Shaders", datapacks: "Data packs" })
    readonly property string noun: ({ mods: "mods", coremods: "core mods", nilmods: "nil mods", resourcepacks: "resource packs", texturepacks: "texture packs", shaderpacks: "shaders", datapacks: "data packs" })[kind] || "files"

    function takeFocus() { search.forceActiveFocus() }
    function reload() { model = instId ? bridge.resourceModel(instId, kind) : null; search.text = "" }
    function rebuildKinds() {
        if (!instId) return
        const all = group === "packs" ? ["resourcepacks", "texturepacks", "shaderpacks", "datapacks"] : ["mods", "coremods", "nilmods"]
        const ks = all.filter(k => hubApi.hasKind(instId, k) || k === all[0]).map(k => [k, labels[k]])
        kinds = ks
        if (!ks.some(k => k[0] === kind)) kind = ks[0][0]
    }
    onInstIdChanged: { rebuildKinds(); reload() }
    onGroupChanged: { kind = group === "packs" ? "resourcepacks" : "mods"; rebuildKinds(); reload() }
    onKindChanged: reload()
    Component.onCompleted: { rebuildKinds(); reload() }

    // ---- updates
    function checkUpdates() {
        if (hubApi.checkingUpdates) return
        app.showToast("Checking " + noun + " for updates…", false)
        hubApi.checkUpdates(instId, kind)
    }
    ListModel { id: review }
    property var failedList: []
    Connections {
        target: hubApi
        function onUpdatesChecked(id, k, items, failed, error) {
            if (id !== p.instId || k !== p.kind) return
            if (error) { app.showToast(error, true); return }
            p.failedList = failed
            review.clear()
            for (let i = 0; i < items.length; i++) {
                const it = items[i]
                review.append({ idx: i, name: it.name, oldVersion: it.oldVersion, newVersion: it.newVersion, versionType: it.versionType, changelog: it.changelog || "", provider: it.provider, checked: it.checked })
            }
            if (items.length === 0) {
                app.showToast(failed.length ? "No updates found; " + failed.length + " couldn't be checked" : "Everything is up to date", false)
                return
            }
            updSheet.show(updList)
        }
        function onUpdatesApplied(id, k, ok, error) {
            if (id !== p.instId) return
            app.showToast(ok ? "Updated" : (error || "Update failed"), !ok)
            if (p.model) p.model.refresh()
        }
        function onMessage(text, error) { app.showToast(text, error) }
    }
    readonly property int pickedCount: { let n = 0; for (let i = 0; i < review.count; i++) if (review.get(i).checked) n++; return n }
    function applyPicked() {
        const idx = []
        for (let i = 0; i < review.count; i++) if (review.get(i).checked) idx.push(review.get(i).idx)
        updSheet.close()
        if (idx.length) hubApi.applyUpdates(instId, kind, idx)
    }

    HubSheet {
        id: updSheet
        title: "Updates for your " + p.noun
        subtitle: review.count + (review.count === 1 ? " file has" : " files have") + " a newer version. Pick what to update."
        cardMaxHeight: 640
        returnFocus: checkBtn
        ColumnLayout {
            anchors.fill: parent
            spacing: 10
            Text { visible: p.failedList.length > 0; Layout.fillWidth: true; wrapMode: Text.WordWrap; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12
                   text: p.failedList.length + " couldn't be checked: " + p.failedList.slice(0, 4).map(f => f.name).join(", ") + (p.failedList.length > 4 ? "…" : "") }
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                radius: 12; color: Qt.rgba(1, 1, 1, 0.04); border.color: theme.line; clip: true
                ListView {
                    id: updList
                    anchors.fill: parent
                    model: review
                    clip: true
                    keyNavigationEnabled: true
                    activeFocusOnTab: true
                    boundsBehavior: Flickable.StopAtBounds
                    currentIndex: 0
                    Keys.onPressed: (e) => {
                        if ((e.key === Qt.Key_Space || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && currentIndex >= 0) {
                            review.setProperty(currentIndex, "checked", !review.get(currentIndex).checked); e.accepted = true
                        }
                    }
                    delegate: Item {
                        id: ur
                        required property int index
                        required property string name
                        required property string oldVersion
                        required property string newVersion
                        required property string versionType
                        required property string changelog
                        required property string provider
                        required property bool checked
                        readonly property bool cur: updList.currentIndex === index
                        width: updList.width
                        height: 54 + (cur && changelog ? Math.min(110, clog.implicitHeight + 10) : 0)
                        clip: true
                        Rectangle { anchors.fill: parent; color: ur.cur && updList.activeFocus ? theme.tint(theme.accent, 0.16) : "transparent" }
                        Rectangle { visible: ur.index > 0; width: parent.width; height: 1; color: theme.line }
                        RowLayout {
                            x: 14; y: 0; width: parent.width - 28; height: 54
                            spacing: 12
                            Toggle { activeFocusOnTab: false; checked: ur.checked; onToggled: (v) => review.setProperty(ur.index, "checked", v) }
                            Column {
                                Layout.fillWidth: true
                                spacing: 2
                                Text { width: parent.width; text: ur.name; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium; elide: Text.ElideRight }
                                Text { width: parent.width; text: ur.oldVersion + "  →  " + ur.newVersion; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight }
                            }
                            Chip { visible: ur.versionType.length > 0 && ur.versionType !== "release"; text: ur.versionType; tone: ur.versionType === "alpha" ? "warn" : "" }
                            Text { text: ur.provider; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
                        }
                        Text {
                            id: clog
                            visible: ur.cur && ur.changelog.length > 0
                            x: 66; y: 52; width: parent.width - 82
                            height: Math.min(100, implicitHeight)
                            text: ur.changelog; textFormat: Text.MarkdownText; wrapMode: Text.WordWrap; elide: Text.ElideRight
                            color: theme.ink2; font.family: theme.ui; font.pixelSize: 12
                        }
                        MouseArea { anchors.fill: parent; z: -1; onClicked: { updList.currentIndex = ur.index; updList.forceActiveFocus() } }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Btn { small: true; text: "Select all"; onClicked: { for (let i = 0; i < review.count; i++) review.setProperty(i, "checked", true) } }
                Btn { small: true; text: "None"; onClicked: { for (let i = 0; i < review.count; i++) review.setProperty(i, "checked", false) } }
                Item { Layout.fillWidth: true }
                Btn { small: true; text: "Cancel"; onClicked: updSheet.close() }
                Btn { small: true; kind: "play"; icon: "dl"; enabled: p.pickedCount > 0; text: "Update " + p.pickedCount; onClicked: p.applyPicked() }
            }
        }
    }

    // ---- details
    property int detailRow: -1
    property var detail: ({})
    function openDetail(row) {
        if (!model || row < 0) return
        const ix = model.index(row, 0)
        const g = (r) => model.data(ix, r)
        detailRow = row
        detail = { name: g(Qt.UserRole + 1), fileName: g(Qt.UserRole + 2), version: g(Qt.UserRole + 3), description: g(Qt.UserRole + 4), authors: g(Qt.UserRole + 5),
                   provider: g(Qt.UserRole + 6), active: g(Qt.UserRole + 7), size: g(Qt.UserRole + 8), date: g(Qt.UserRole + 9), iconUrl: g(Qt.UserRole + 10), homepage: g(Qt.UserRole + 11), issues: g(Qt.UserRole + 13) }
        detSheet.show(detToggle)
    }
    HubSheet {
        id: detSheet
        title: p.detail.name || ""
        subtitle: [p.detail.version, p.detail.fileName].filter(x => x).join("  ·  ")
        cardMaxHeight: 460
        returnFocus: list
        ColumnLayout {
            anchors.fill: parent
            spacing: 10
            Flickable {
                Layout.fillWidth: true; Layout.fillHeight: true
                contentHeight: dcol.height; clip: true; boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: dcol
                    width: parent.width
                    spacing: 8
                    Text { visible: !!p.detail.issues; width: parent.width; text: "Problems: " + p.detail.issues; color: theme.danger; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap }
                    Text { visible: !!p.detail.authors; width: parent.width; text: "By " + p.detail.authors; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap }
                    Text { width: parent.width; text: [p.detail.provider && p.detail.provider !== "Unknown" ? "From " + p.detail.provider : "", p.detail.size, p.detail.date].filter(x => x).join("  ·  "); color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; wrapMode: Text.WordWrap }
                    Text { width: parent.width; text: p.detail.description || "No description."; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; wrapMode: Text.WordWrap; lineHeight: 1.25 }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Btn { id: detToggle; small: true; kind: p.detail.active ? "sec" : "accent"; text: p.detail.active ? "Turn off" : "Turn on"
                      onClicked: { if (p.model) p.model.setEnabled(p.detailRow, !p.detail.active); const d = p.detail; d.active = !d.active; p.detail = d } }
                Btn { small: true; icon: "link"; text: "Website"; visible: !!p.detail.homepage; onClicked: p.model.openHomepage(p.detailRow) }
                Btn { small: true; icon: "trash"; kind: "danger"; text: "Delete"
                      onClicked: { const r = p.detailRow, n = p.detail.name; detSheet.close(); app.confirm("Delete " + n + "?", "The file is removed from this instance.", "Delete", true, () => p.model.remove(r)) } }
                Item { Layout.fillWidth: true }
                Btn { small: true; text: "Close"; onClicked: detSheet.close() }
            }
        }
    }

    // ---- toolbar
    Seg { visible: p.kinds.length > 1; options: p.kinds; value: p.kind; onPicked: (v) => p.kind = v }

    Flow {
        Layout.fillWidth: true
        spacing: 10
        Field { id: search; width: 260; icon: "search"; placeholder: "Filter " + p.noun
                onEdited: if (p.model) p.model.filter = text
                KeyNavigation.down: list }
        Btn { small: true; kind: "accent"; icon: "plus"; text: "Add more"; visible: p.canDiscover
              onClicked: { app.discoverTarget = p.instId; app.discover(p.discoverKind, "") } }
        Btn { id: checkBtn; small: true; icon: "refresh"; text: hubApi.checkingUpdates ? "Checking…" : "Check for updates"; busy: hubApi.checkingUpdates; visible: p.canUpdate; onClicked: p.checkUpdates() }
        Btn { small: true; icon: "folder"; text: "Open folder"; onClicked: if (p.model) p.model.openFolder() }
        Text { height: 38; verticalAlignment: Text.AlignVCenter; text: p.model ? p.model.enabledCount + " of " + p.model.count + " on" : ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
    }

    Panel {
        Layout.fillWidth: true
        visible: !!p.model && p.model.count > 0
        ListView {
            id: list
            width: parent.width
            // virtualised: a pack can have hundreds of rows, so the list scrolls itself instead of being laid out in full
            height: Math.min(contentHeight, Math.max(360, app.height - 300))
            interactive: contentHeight > height
            clip: true
            cacheBuffer: 400
            reuseItems: true
            boundsBehavior: Flickable.StopAtBounds
            model: p.model
            currentIndex: -1
            keyNavigationEnabled: true
            activeFocusOnTab: true
            onActiveFocusChanged: if (activeFocus && currentIndex < 0) currentIndex = 0
            Keys.onPressed: (e) => {
                if (!currentItem) return
                if (e.key === Qt.Key_Space) { p.model.setEnabled(currentIndex, !currentItem.on); e.accepted = true }
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { p.openDetail(currentIndex); e.accepted = true }
                else if (e.key === Qt.Key_Delete) { const n = currentItem.title, i = currentIndex; app.confirm("Delete " + n + "?", "The file is removed from this instance.", "Delete", true, () => p.model.remove(i)); e.accepted = true }
            }
            delegate: Item {
                id: rowItem
                required property int index
                required property string name
                required property string fileName
                required property string version
                required property string provider
                required property bool active
                required property string iconUrl
                required property string homepage
                required property string issues
                readonly property string title: name
                readonly property bool on: active
                width: list.width
                height: 58
                Rectangle { anchors.fill: parent; color: list.currentIndex === index && list.activeFocus ? theme.tint(theme.accent, 0.16) : (rm.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent") }
                Rectangle { visible: index > 0; width: parent.width; height: 1; color: theme.line }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14; anchors.rightMargin: 14
                    spacing: 14
                    Rounded {
                        Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: 8
                        Rectangle { anchors.fill: parent; color: Qt.hsla((rowItem.name.length * 37 % 360) / 360, 0.32, 0.17, 1) }
                        Text { anchors.centerIn: parent; text: rowItem.name.charAt(0).toUpperCase(); color: Qt.hsla((rowItem.name.length * 37 % 360) / 360, 0.6, 0.65, 1); font.family: theme.pixel; font.pixelSize: 16 }
                        Image { anchors.fill: parent; source: rowItem.iconUrl; sourceSize: Qt.size(72, 72); visible: status === Image.Ready && implicitWidth > 1; smooth: false; asynchronous: true }
                    }
                    Column {
                        Layout.fillWidth: true
                        spacing: 2
                        Text { width: parent.width; text: rowItem.name; color: rowItem.active ? theme.ink : theme.ink3; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium; elide: Text.ElideRight }
                        Text { width: parent.width; text: [rowItem.version, rowItem.fileName].filter(x => x).join("  ·  ") + (rowItem.issues ? "  ·  ⚠ " + rowItem.issues : ""); color: rowItem.issues ? theme.danger : theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideMiddle }
                    }
                    Text { text: rowItem.provider; visible: rowItem.provider.length > 0 && rowItem.provider !== "Unknown"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
                    Loader {
                        active: rm.containsMouse
                        visible: active
                        sourceComponent: Row {
                            spacing: 14
                            IconButton { icon: "info"; size: 30; tip: "Details"; onClicked: p.openDetail(rowItem.index) }
                            IconButton { icon: "trash"; size: 30; tip: "Delete"
                                         onClicked: { const i = rowItem.index; app.confirm("Delete " + rowItem.name + "?", "The file is removed from this instance.", "Delete", true, () => p.model.remove(i)) } }
                        }
                    }
                    Toggle { activeFocusOnTab: false; checked: rowItem.active; onToggled: (v) => p.model.setEnabled(rowItem.index, v) }
                }
                MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; z: -1
                            onClicked: { list.currentIndex = rowItem.index; list.forceActiveFocus() }
                            onDoubleClicked: p.openDetail(rowItem.index) }
            }
        }
    }
    Rectangle {
        Layout.fillWidth: true
        visible: !p.model || p.model.count === 0
        implicitHeight: 120
        radius: 14
        color: Qt.rgba(1, 1, 1, 0.04)
        border.color: theme.line
        Column {
            anchors.centerIn: parent
            spacing: 10
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: p.model && p.model.loading ? "Loading…" : (p.model && p.model.filter ? "Nothing matches that filter." : "Nothing installed yet."); color: theme.ink2; font.family: theme.ui; font.pixelSize: 14 }
            Btn { anchors.horizontalCenter: parent.horizontalCenter; small: true; icon: "search"; text: "Find some in Discover"; visible: !(p.model && p.model.filter) && p.canDiscover; onClicked: { app.discoverTarget = p.instId; app.discover(p.discoverKind, "") } }
        }
    }
    Text {
        Layout.fillWidth: true
        text: "Enter opens details, Space turns an item on or off, Delete removes it."
        color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; wrapMode: Text.WordWrap
    }
}
