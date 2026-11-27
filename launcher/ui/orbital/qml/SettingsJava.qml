import QtQuick
import QtQuick.Layouts

// Classic "Java" page: which Java to use, how much memory, and JVM arguments.
ColumnLayout {
    id: p
    spacing: 14
    property bool managedTab: false
    property string testResult: ""
    property bool testOk: false
    property bool testing: false
    property string resolved: ""
    property string resolvedWarn: ""
    readonly property string javaPath: { orbitalSettings.rev; return "" + orbitalSettings.get("JavaPath") }
    readonly property int minMem: { orbitalSettings.rev; return parseInt(orbitalSettings.get("MinMemAlloc")) || 0 }
    readonly property int maxMem: { orbitalSettings.rev; return parseInt(orbitalSettings.get("MaxMemAlloc")) || 0 }
    readonly property string jvmArgs: { orbitalSettings.rev; return "" + orbitalSettings.get("JvmArgs") }
    readonly property string argsProblem: orbitalSettings.jvmArgsProblem(jvmArgs)
    readonly property var installs: p.managedTab ? orbitalSettings.managedJava : orbitalSettings.javaInstalls
    function refreshArgs() { orbitalSettings.resolveJavaArgs(javaPath, !!orbitalSettings.get("UseOptimizedJvmArgs"), "" + orbitalSettings.get("GarbageCollectorPreset")) }
    Component.onCompleted: { orbitalSettings.reloadJava(); refreshArgs() }
    Connections {
        target: orbitalSettings
        function onJavaTested(ok, text) { p.testing = false; p.testOk = ok; p.testResult = text }
        function onJavaArgsResolved(args, warning) { p.resolved = args; p.resolvedWarn = warning }
        function onChanged() { p.refreshArgs() }
    }

    Connections { target: dialogsApi; function onJavaInstalled() { orbitalSettings.reloadJava(); p.libRev++ } }
    property int libRev: 0
    readonly property var library: { libRev; return orbitalSettings.javaLibrary() }
    function usedBy(name) { let n = 0; for (const i of bridge.instances) if (i.java && i.java.runtime === name) n++; return n }
    function fmtSize(b) { return b > 1073741824 ? (b / 1073741824).toFixed(1) + " GB" : Math.max(1, Math.round(b / 1048576)) + " MB" }
    readonly property bool seamless: { orbitalSettings.rev; return !!orbitalSettings.get("AutomaticJavaSwitch") && !!orbitalSettings.get("AutomaticJavaDownload") }

    SettingsHead { text: "Automatic Java" }
    Panel {
        Layout.fillWidth: true
        SettingRow {
            first: true; label: "Install the right Java automatically"
            help: "Packs get the Java they need when they're installed, so Play never waits on a download. Runtimes are shared between packs."
            opacity: orbitalSettings.javaDownloader ? 1 : 0.5
            Toggle {
                enabled: orbitalSettings.javaDownloader
                checked: p.seamless
                onToggled: (v) => { orbitalSettings.set("AutomaticJavaSwitch", v); orbitalSettings.set("AutomaticJavaDownload", v) }
            }
        }
        SettingsToggle { key: "AutomaticJavaSwitch"; label: "Switch to a compatible Java"; help: "Pick a matching Java you already have, without downloading one" }
        SettingsToggle { key: "AutomaticJavaDownload"; label: "Download Java when none matches" }
    }

    SettingsHead { text: "Java library"; visible: orbitalSettings.javaDownloader }
    Panel {
        visible: orbitalSettings.javaDownloader
        Layout.fillWidth: true
        Connections { target: orbitalSettings; function onJavaChanged() { p.libRev++ } }
        Connections { target: bridge; function onInstancesChanged() { p.libRev++ } }
        Item {
            visible: p.library.length === 0; width: parent.width; height: visible ? 56 : 0
            Text { x: 16; anchors.verticalCenter: parent.verticalCenter; text: "Nothing downloaded yet"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
        }
        Repeater {
            model: p.library
            delegate: Item {
                id: lr
                required property var modelData
                required property int index
                readonly property int used: p.usedBy(modelData.name)
                width: parent.width; height: 56
                Rectangle { visible: lr.index > 0; width: parent.width; height: 1; color: theme.line }
                Column {
                    x: 16; width: parent.width - 180; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                    Text { text: lr.modelData.name + (lr.modelData.version ? "   Java " + lr.modelData.version : ""); color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium }
                    Text { text: p.fmtSize(lr.modelData.size) + "  -  " + (lr.used === 0 ? "not used by any instance" : lr.used === 1 ? "1 instance" : lr.used + " instances"); color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
                }
                Btn { anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                    small: true; kind: lr.used === 0 ? "danger" : ""; icon: lr.used === 0 ? "trash" : ""; text: lr.used === 0 ? "Remove" : "In use"; enabled: lr.used === 0
                    onClicked: app.confirm("Remove " + lr.modelData.name + "?", "It isn't used by any instance. It is downloaded again if one needs it later.", "Remove", true, () => orbitalSettings.removeJavaRuntime(lr.modelData.name)) }
            }
        }
    }

    SettingsHead { text: "System Java (advanced)" }
    Panel {
        Layout.fillWidth: true
        SettingsText { first: true; key: "JavaPath"; label: "Java path"; help: "Leave empty to pick automatically for each version"; browse: "file"; browseTitle: "Choose the Java executable"; mono: true; wide: true }
        SettingRow {
            label: "Check this Java"; help: p.testing ? "Testing..." : p.testResult
            Row {
                spacing: 8
                Btn { small: true; icon: "play"; text: "Test"; busy: p.testing
                    onClicked: { p.testing = true; p.testResult = ""; orbitalSettings.testJava(p.javaPath, p.jvmArgs, p.minMem, p.maxMem, parseInt(orbitalSettings.get("PermGen")) || 0) } }
                Btn { small: true; icon: "refresh"; text: "Detect"; onClicked: orbitalSettings.reloadJava() }
                Btn { small: true; visible: orbitalSettings.javaDownloader; icon: "dl"; text: "Download Java"; onClicked: app.openSheet("java", "", "") }
            }
        }
    }

    SettingsHead { text: "Detected Java" }
    Panel {
        Layout.fillWidth: true
        Item {
            visible: orbitalSettings.javaDownloader; width: parent.width; height: visible ? 52 : 0
            Seg { x: 16; anchors.verticalCenter: parent.verticalCenter; value: p.managedTab ? "m" : "d"; options: [["d", "Detected"], ["m", "Downloaded by Pinecone"]]; onPicked: (v) => p.managedTab = v === "m" }
        }
        Item {
            visible: p.installs.length === 0; width: parent.width; height: visible ? 56 : 0
            Text { x: 16; anchors.verticalCenter: parent.verticalCenter; text: orbitalSettings.javaLoading ? "Looking for Java..." : "No Java found"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
        }
        Repeater {
            model: p.installs
            delegate: Rectangle {
                id: jr
                required property var modelData
                required property int index
                readonly property bool on: modelData.path === p.javaPath
                width: parent.width; height: 56
                color: on ? Qt.alpha(theme.accent, 0.16) : jma.containsMouse ? theme.hover : "transparent"
                activeFocusOnTab: true
                border.width: activeFocus ? 2 : 0; border.color: theme.accent
                Rectangle { visible: jr.index > 0 || p.installs.length > 0; width: parent.width; height: 1; color: theme.line }
                Column {
                    x: 16; width: parent.width - 220; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                    Text { width: parent.width; text: jr.modelData.name + "  " + jr.modelData.arch; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium; elide: Text.ElideRight }
                    Text { width: parent.width; text: jr.modelData.path; color: theme.ink3; font.family: theme.ui; font.pixelSize: 11; elide: Text.ElideMiddle }
                }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                    Icon { visible: jr.on; name: "check"; size: 16; color: theme.ok; anchors.verticalCenter: parent.verticalCenter }
                    Btn { small: true; visible: p.managedTab; kind: "danger"; icon: "trash"; text: "Remove"
                        onClicked: app.confirm("Remove this Java?", jr.modelData.path, "Remove", true, () => orbitalSettings.removeManagedJava(jr.modelData.path)) }
                    Btn { small: true; text: jr.on ? "In use" : "Use"; enabled: !jr.on; onClicked: orbitalSettings.set("JavaPath", jr.modelData.path) }
                }
                MouseArea { id: jma; anchors.fill: parent; hoverEnabled: true; z: -1; onClicked: jr.forceActiveFocus() }
                Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { orbitalSettings.set("JavaPath", jr.modelData.path); e.accepted = true } }
            }
        }
    }

    SettingsHead { text: "Behaviour" }
    Panel {
        Layout.fillWidth: true
        SettingsToggle { first: true; key: "IgnoreJavaCompatibility"; label: "Skip the Java compatibility check" }
        SettingsToggle { key: "IgnoreJavaWizard"; label: "Skip the Java setup wizard" }
    }

    SettingsHead { text: "Memory" }
    Panel {
        Layout.fillWidth: true
        SettingRow {
            first: true; label: "Minimum memory"; help: p.minMem + " MiB"
            Row {
                spacing: 12
                SettingsSlider { from: 128; to: 32768; stepSize: 128; value: p.minMem; onMoved: orbitalSettings.set("MinMemAlloc", Math.round(value)); anchors.verticalCenter: parent.verticalCenter }
                SettingsStepper { from: 128; to: 1048576; step: 128; suffix: " MiB"; value: p.minMem; onMoved: (v) => orbitalSettings.set("MinMemAlloc", v); anchors.verticalCenter: parent.verticalCenter }
            }
        }
        SettingRow {
            label: "Maximum memory"; help: p.maxMem + " MiB"
            Row {
                spacing: 12
                SettingsSlider { from: 128; to: 32768; stepSize: 128; value: p.maxMem; onMoved: orbitalSettings.set("MaxMemAlloc", Math.round(value)); anchors.verticalCenter: parent.verticalCenter }
                SettingsStepper { from: 128; to: 1048576; step: 128; suffix: " MiB"; value: p.maxMem; onMoved: (v) => orbitalSettings.set("MaxMemAlloc", v); anchors.verticalCenter: parent.verticalCenter }
            }
        }
        SettingsNumber { key: "PermGen"; label: "PermGen"; help: "Only used by Java 8 and older"; from: 4; to: 1048576; step: 8; suffix: " MiB" }
        SettingsToggle { key: "LowMemWarning"; label: "Warn when the maximum is too low"; help: p.maxMem < 2048 && p.maxMem > 0 ? "Currently low for modern versions" : "" }
    }

    SettingsHead { text: "Arguments" }
    Panel {
        Layout.fillWidth: true
        SettingsToggle { first: true; key: "UseOptimizedJvmArgs"; label: "Use optimised JVM arguments"; onToggled: p.refreshArgs() }
        SettingsChoice { key: "GarbageCollectorPreset"; label: "Garbage collector"; options: [["None", "Default"], ["G1GC", "G1GC"], ["Shenandoah", "Shenandoah"], ["ZGC", "ZGC"]] }
        SettingRow {
            stacked: true; label: "Arguments the launcher adds"; help: p.resolvedWarn
            Text { width: parent.width; text: p.resolved || "none"; wrapMode: Text.WrapAnywhere; color: theme.ink2; font.family: "monospace"; font.pixelSize: 12 }
        }
        SettingsText { key: "JvmArgs"; label: "Your JVM arguments"; help: p.argsProblem; mono: true; wide: true; placeholder: "-Dsome.option=value" }
    }
    Item { Layout.preferredHeight: 10 }
}
