import QtQuick
import QtQuick.Layouts

// Download a Java runtime into the launcher's Java folder (replaces the classic "Install Java" dialog).
SheetFrame {
    id: js
    z: 82
    title: "Download Java"
    subtitle: "Pick a vendor, a major version and a build. The download shows in the task pill."
    cardWidth: 760
    bodyHeight: 380
    property string vendor: "net.minecraft.java"
    property var majorsAll: []
    property var builds: []
    property string major: ""
    property bool loadingMajors: false
    property bool loadingBuilds: false
    property string error: ""
    property bool recommendedOnly: true
    readonly property var majors: {
        if (!recommendedOnly) return majorsAll
        const r = majorsAll.filter(m => m.recommended)
        return r.length ? r : majorsAll
    }

    function show() {
        open = true
        loadVendor(vendor)
        Qt.callLater(function () { vendorSel.forceActiveFocus() })
    }
    function loadVendor(v, force) {
        vendor = v; majorsAll = []; builds = []; major = ""; error = ""; loadingMajors = true
        dialogsApi.loadJavaMajors(v, !!force)
    }
    function pickMajor(m, force) { major = m; builds = []; error = ""; loadingBuilds = true; dialogsApi.loadJavaBuilds(vendor, m, !!force) }
    function install() {
        const b = buildList.currentIndex
        if (b < 0 || b >= builds.length) return
        if (dialogsApi.installJava(vendor, major, builds[b].index)) close()
    }
    Connections {
        target: dialogsApi
        function onJavaMajorsLoaded(v, list, err) {
            if (v !== js.vendor) return
            js.loadingMajors = false; js.majorsAll = list; js.error = err
            if (js.majors.length) { majorList.currentIndex = 0; js.pickMajor(js.majors[0].id) }
        }
        function onJavaBuildsLoaded(v, m, list, err) {
            if (v !== js.vendor || m !== js.major) return
            js.loadingBuilds = false; js.builds = list; js.error = err
            buildList.currentIndex = list.length ? 0 : -1
        }
    }
    onRecommendedOnlyChanged: if (open && majors.length) { majorList.currentIndex = 0; pickMajor(majors[0].id) }

    ColumnLayout {
        anchors.fill: parent; spacing: 10
        RowLayout {
            Layout.fillWidth: true; spacing: 12
            Select { id: vendorSel; options: dialogsApi.javaVendors(); value: js.vendor; onPicked: (v) => js.loadVendor(v); KeyNavigation.right: recT; KeyNavigation.down: majorList }
            Toggle { id: recT; checked: js.recommendedOnly; onToggled: (v) => js.recommendedOnly = v; KeyNavigation.left: vendorSel; KeyNavigation.right: refreshBtn; KeyNavigation.down: majorList }
            Text { text: "Recommended versions only"; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13 }
            Item { Layout.fillWidth: true }
            Btn { id: refreshBtn; small: true; icon: "refresh"; text: "Refresh"; busy: js.loadingMajors || js.loadingBuilds; onClicked: js.loadVendor(js.vendor, true); KeyNavigation.left: recT; KeyNavigation.down: majorList }
        }
        RowLayout {
            Layout.fillWidth: true; Layout.fillHeight: true; spacing: 14
            ListView {
                id: majorList
                Layout.preferredWidth: 190; Layout.fillHeight: true
                clip: true; model: js.majors; keyNavigationEnabled: true
                boundsBehavior: Flickable.StopAtBounds
                onCurrentIndexChanged: if (activeFocus && currentIndex >= 0 && currentIndex < js.majors.length && js.majors[currentIndex].id !== js.major) js.pickMajor(js.majors[currentIndex].id)
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: majorList.width; height: 40; radius: 10
                    color: js.major === modelData.id ? theme.tint(theme.accent, majorList.activeFocus ? 0.3 : 0.18) : mm.containsMouse ? theme.hover : "transparent"
                    border.width: majorList.activeFocus && majorList.currentIndex === index ? 2 : 0; border.color: theme.accent
                    Text { anchors.verticalCenter: parent.verticalCenter; x: 12; text: modelData.label; color: theme.ink; font.family: theme.ui; font.pixelSize: 14 }
                    Chip { visible: modelData.recommended && !js.recommendedOnly; anchors.verticalCenter: parent.verticalCenter; anchors.right: parent.right; anchors.rightMargin: 8; text: "Recommended" }
                    MouseArea { id: mm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { majorList.currentIndex = index; js.pickMajor(modelData.id) } }
                }
                Text { anchors.centerIn: parent; visible: !js.loadingMajors && js.majors.length === 0; text: js.error || "Nothing available"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap; width: parent.width - 20; horizontalAlignment: Text.AlignHCenter }
                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_Right && js.builds.length) { buildList.forceActiveFocus(); e.accepted = true }
                    else if (e.key === Qt.Key_Up && currentIndex <= 0) { vendorSel.forceActiveFocus(); e.accepted = true }
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (js.builds.length) buildList.forceActiveFocus(); e.accepted = true }
                }
            }
            ListView {
                id: buildList
                Layout.fillWidth: true; Layout.fillHeight: true
                clip: true; model: js.builds; keyNavigationEnabled: true
                boundsBehavior: Flickable.StopAtBounds
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: buildList.width; height: 48; radius: 10
                    color: buildList.currentIndex === index ? theme.tint(theme.accent, buildList.activeFocus ? 0.3 : 0.18) : bm.containsMouse ? theme.hover : "transparent"
                    border.width: buildList.activeFocus && buildList.currentIndex === index ? 2 : 0; border.color: theme.accent
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                        Column {
                            Layout.fillWidth: true
                            Text { width: parent.width; text: modelData.version; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium; elide: Text.ElideRight }
                            Text { width: parent.width; text: modelData.name + (modelData.time ? "  ·  " + modelData.time : ""); color: theme.ink3; font.family: theme.ui; font.pixelSize: 11; elide: Text.ElideRight }
                        }
                        Chip { visible: !!modelData.type; text: modelData.type }
                    }
                    MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: buildList.currentIndex = index; onDoubleClicked: js.install() }
                }
                Text { anchors.centerIn: parent; visible: js.builds.length === 0; text: js.loadingBuilds || js.loadingMajors ? "Loading…" : (js.error || "Pick a version"); color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_Left) { majorList.forceActiveFocus(); e.accepted = true }
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { js.install(); e.accepted = true }
                    else if (e.key === Qt.Key_Up && currentIndex <= 0) { vendorSel.forceActiveFocus(); e.accepted = true }
                    else if (e.key === Qt.Key_Down && currentIndex >= count - 1) { okBtn.forceActiveFocus(); e.accepted = true }
                }
            }
        }
    }
    footer: [
        Item { Layout.fillWidth: true },
        Btn { id: cancelBtn; small: true; text: "Cancel"; onClicked: js.close(); KeyNavigation.right: okBtn; KeyNavigation.up: buildList },
        Btn { id: okBtn; small: true; kind: "play"; icon: "dl"; text: "Download"; enabled: buildList.currentIndex >= 0 && js.builds.length > 0; onClicked: js.install(); KeyNavigation.left: cancelBtn; KeyNavigation.up: buildList }
    ]
}
