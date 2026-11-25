import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as C

// Every per-instance setting the classic Settings page has. Each group has an "override" switch:
// off means this instance follows the launcher-wide setting, on means the values below apply.
ColumnLayout {
    id: p
    property string instId: ""
    spacing: 18
    property int rev: 0
    function g(k) { rev; return bridge.instanceSetting(instId, k) }
    function gv(k) { return bridge.instanceSetting(instId, k) }          // no re-evaluation on edits (for text fields)
    function s(k, v) { bridge.setInstanceSetting(instId, k, v); rev++ }
    function setOverride(k, v, resets) {
        if (v) bridge.setInstanceSetting(instId, k, true)
        else hubApi.resetSettings(instId, resets.concat([k]))
        rev++
    }
    function takeFocus() { acctT.forceActiveFocus() }
    readonly property var inst: app.instById(instId)
    readonly property int maxMem: Math.max(1024, bridge.systemMemoryMB)
    function mb(v) { return v >= 1024 ? (v / 1024).toFixed(v % 1024 ? 1 : 0) + " GB" : v + " MB" }
    Connections { target: hubApi; function onMessage(text, error) { app.showToast(text, error) } }

    component Head: Text { color: theme.ink2; font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.6; font.capitalization: Font.AllUppercase; Layout.topMargin: 4 }
    // switch that makes a group of settings instance-specific
    component Ovr: SettingRow {
        id: ov
        property string okey: ""
        property var resets: []
        property alias checked: tg.checked
        first: true
        Toggle { id: tg; checked: p.g(ov.okey); onToggled: (v) => p.setOverride(ov.okey, v, ov.resets) }
    }
    component TRow: SettingRow {
        id: tr
        property string key: ""
        property bool on: true
        opacity: on ? 1 : 0.5
        Toggle { enabled: tr.on; checked: !!p.g(tr.key); onToggled: (v) => p.s(tr.key, v) }
    }
    component XRow: SettingRow {
        id: xr
        property string key: ""
        property bool on: true
        property string ph: ""
        property bool mono: false
        stacked: true
        opacity: on ? 1 : 0.5
        Field { width: parent.width; enabled: xr.on; mono: xr.mono; placeholder: xr.ph; text: p.gv(xr.key) || ""; onEdited: p.s(xr.key, text) }
    }
    component MemSlider: C.Slider {
        id: sl
        from: 256; to: p.maxMem; stepSize: 256
        implicitWidth: 260
        background: Rectangle {
            x: sl.leftPadding; y: sl.topPadding + sl.availableHeight / 2 - 2
            width: sl.availableWidth; height: 4; radius: 2; color: Qt.rgba(1, 1, 1, 0.14)
            Rectangle { width: sl.visualPosition * parent.width; height: 4; radius: 2; color: sl.enabled ? theme.accent : theme.ink3 }
        }
        handle: Rectangle {
            x: sl.leftPadding + sl.visualPosition * (sl.availableWidth - width); y: sl.topPadding + sl.availableHeight / 2 - 9
            width: 18; height: 18; radius: 9; color: "white"
            border.width: sl.activeFocus ? 3 : 0; border.color: theme.accent
        }
        Keys.onLeftPressed: (e) => { decrease(); moved(); e.accepted = true }
        Keys.onRightPressed: (e) => { increase(); moved(); e.accepted = true }
    }

    // ------------------------------------------------------------------ account
    Head { text: "Account" }
    Panel {
        Layout.fillWidth: true
        SettingRow { first: true; label: "Always use one account"; help: "Ignore the launcher's default account for this instance"
            Toggle { id: acctT; checked: p.g("UseAccountForInstance"); onToggled: (v) => { if (v) { p.s("UseAccountForInstance", true); if (hubApi.instanceAccount(p.instId) < 0 && bridge.accounts.length) hubApi.setInstanceAccount(p.instId, bridge.accounts[0].index) } else hubApi.resetSettings(p.instId, ["UseAccountForInstance", "InstanceAccountId"]); p.rev++ } } }
        SettingRow { label: "Account"; help: bridge.accounts.length ? "" : "Add an account in Settings first"; opacity: acctT.checked ? 1 : 0.5
            Select { enabled: acctT.checked; options: { p.rev; return bridge.accounts.map(a => [a.index, a.name]) } value: { p.rev; return hubApi.instanceAccount(p.instId) }
                     onPicked: (v) => { hubApi.setInstanceAccount(p.instId, v); p.rev++ } } }
    }

    // ------------------------------------------------------------------ java
    Head { text: "Java" }
    Panel {
        Layout.fillWidth: true
        Ovr { id: javaO; label: "Custom Java installation"; help: "Off picks a matching Java automatically"; okey: "OverrideJavaLocation"; resets: ["JavaPath", "IgnoreJavaCompatibility", "IgnoreJavaWizard", "AutomaticJavaSwitch", "AutomaticJavaDownload"] }
        SettingRow { label: "Java path"; stacked: true; opacity: javaO.checked ? 1 : 0.5
            Row { width: parent.width; spacing: 8
                Field { id: javaF; width: parent.width - 100; enabled: javaO.checked; mono: true; placeholder: "/usr/lib/jvm/…/bin/java"; text: p.gv("JavaPath") || ""; onEdited: p.s("JavaPath", text) }
                Btn { small: true; enabled: javaO.checked; text: "Browse…"; onClicked: { const f = hubApi.browseFile("Pick the Java executable", javaF.text); if (f) { javaF.text = f; p.s("JavaPath", f) } } } } }
        TRow { label: "Skip Java compatibility checks"; help: "Launch even if this Java looks too old or new for the game"; key: "IgnoreJavaCompatibility"; on: javaO.checked }
        TRow { label: "Switch Java automatically"; help: "Pick a fitting Java when you change the Minecraft version"; key: "AutomaticJavaSwitch"; on: javaO.checked }
        TRow { label: "Download Java when needed"; key: "AutomaticJavaDownload"; on: javaO.checked }
    }
    Panel {
        Layout.fillWidth: true
        Ovr { id: memO; label: "Custom memory"; help: "Off uses the launcher-wide default (" + p.mb(bridge.globalSetting("MaxMemAlloc") || 4096) + ")"; okey: "OverrideMemory"; resets: ["MinMemAlloc", "MaxMemAlloc", "PermGen", "LowMemWarning"] }
        SettingRow { label: "Maximum"; help: p.mb(maxS.value) + (maxS.value > p.maxMem * 0.75 ? " · leaves little for your system" : ""); opacity: memO.checked ? 1 : 0.5
            MemSlider { id: maxS; enabled: memO.checked; value: p.g("MaxMemAlloc"); onMoved: p.s("MaxMemAlloc", value) } }
        SettingRow { label: "Minimum"; help: p.mb(minS.value); opacity: memO.checked ? 1 : 0.5
            MemSlider { id: minS; enabled: memO.checked; to: maxS.value; value: p.g("MinMemAlloc"); onMoved: p.s("MinMemAlloc", value) } }
        SettingRow { label: "PermGen (Java 7 and older)"; opacity: memO.checked ? 1 : 0.5
            Field { width: 100; enabled: memO.checked; text: "" + p.gv("PermGen"); validator: IntValidator { bottom: 0; top: 65536 } onEdited: p.s("PermGen", parseInt(text) || 0) } }
        TRow { label: "Warn when memory is set too high"; key: "LowMemWarning"; on: memO.checked }
    }
    Panel {
        Layout.fillWidth: true
        Ovr { id: argsO; label: "Custom JVM arguments"; help: "Extra flags passed to Java"; okey: "OverrideJavaArgs"; resets: ["JvmArgs", "UseOptimizedJvmArgs", "GarbageCollectorPreset"] }
        XRow { label: "Arguments"; key: "JvmArgs"; mono: true; ph: "-XX:+UseZGC"; on: argsO.checked }
        TRow { label: "Add optimized arguments"; help: "Tuned flags for the chosen collector"; key: "UseOptimizedJvmArgs"; on: argsO.checked }
        SettingRow { label: "Garbage collector"; opacity: argsO.checked ? 1 : 0.5
            Seg { enabled: argsO.checked; value: p.g("GarbageCollectorPreset") || "None"; options: [["None", "Default"], ["G1GC", "G1"], ["Shenandoah", "Shenandoah"], ["ZGC", "ZGC"]]; onPicked: (v) => p.s("GarbageCollectorPreset", v) } }
    }

    // ------------------------------------------------------------------ window and behavior
    Head { text: "Game window" }
    Panel {
        Layout.fillWidth: true
        Ovr { id: winO; label: "Custom window"; okey: "OverrideWindow"; resets: ["LaunchMaximized", "MinecraftWinWidth", "MinecraftWinHeight"] }
        TRow { label: "Start maximized"; key: "LaunchMaximized"; on: winO.checked }
        SettingRow { label: "Size"; opacity: winO.checked ? 1 : 0.5
            Row { spacing: 8
                Field { width: 84; enabled: winO.checked; text: "" + p.gv("MinecraftWinWidth"); validator: IntValidator { bottom: 1; top: 16384 } onEdited: p.s("MinecraftWinWidth", parseInt(text) || 854) }
                Text { text: "×"; color: theme.ink3; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 14 }
                Field { width: 84; enabled: winO.checked; text: "" + p.gv("MinecraftWinHeight"); validator: IntValidator { bottom: 1; top: 16384 } onEdited: p.s("MinecraftWinHeight", parseInt(text) || 480) } } }
    }
    Head { text: "Launcher behavior" }
    Panel {
        Layout.fillWidth: true
        Ovr { id: miscO; label: "Custom launcher behavior"; okey: "OverrideMiscellaneous"; resets: ["CloseAfterLaunch", "QuitAfterGameStop"] }
        TRow { label: "Close the launcher after Minecraft starts"; key: "CloseAfterLaunch"; on: miscO.checked }
        TRow { label: "Quit the launcher after Minecraft closes"; key: "QuitAfterGameStop"; on: miscO.checked }
    }
    Panel {
        Layout.fillWidth: true
        Ovr { id: consO; label: "Custom console behavior"; okey: "OverrideConsole"; resets: ["ShowConsole", "AutoCloseConsole", "ShowConsoleOnError"] }
        TRow { label: "Show the console while playing"; key: "ShowConsole"; on: consO.checked }
        TRow { label: "Close the console when the game stops"; key: "AutoCloseConsole"; on: consO.checked }
        TRow { label: "Show the console if the game crashes"; key: "ShowConsoleOnError"; on: consO.checked }
    }
    Panel {
        Layout.fillWidth: true
        Ovr { id: timeO; label: "Custom playtime tracking"; okey: "OverrideGameTime"; resets: ["ShowGameTime", "RecordGameTime"] }
        TRow { label: "Show time played"; key: "ShowGameTime"; on: timeO.checked }
        TRow { label: "Record time played"; key: "RecordGameTime"; on: timeO.checked }
    }

    // ------------------------------------------------------------------ when I press play
    Head { text: "When I press Play" }
    Panel {
        Layout.fillWidth: true
        SettingRow { first: true; label: "Join a server automatically"; help: p.g("JoinServerOnLaunch") ? p.g("JoinServerOnLaunchAddress") : ""
            Toggle { id: joinT; checked: p.g("JoinServerOnLaunch"); onToggled: (v) => p.s("JoinServerOnLaunch", v) } }
        XRow { label: "Server address"; key: "JoinServerOnLaunchAddress"; ph: "play.example.net"; on: joinT.checked; visible: joinT.checked; height: visible ? implicitHeight : 0 }
        SettingRow { id: worldRow; visible: hubApi.quickPlaySingleplayer(p.instId); height: visible ? implicitHeight : 0
            label: "Open a world automatically"; help: "Skips the title screen and loads this world"
            Select { property var ws: bridge.worlds(p.instId); options: [["", "None"]].concat(ws.map(w => [w.folder, w.name])); value: { p.rev; return p.gv("JoinWorldOnLaunch") || "" }
                     onPicked: (v) => p.s("JoinWorldOnLaunch", v) } }
    }
    Panel {
        Layout.fillWidth: true
        Ovr { id: elyO; label: "Custom Ely.by patch setting"; help: "Applies the authlib-injector patch for Ely.by skins"; okey: "OverrideElySettings"; resets: ["ElyPatchPreference"] }
        SettingRow { label: "Apply the patch"; opacity: elyO.checked ? 1 : 0.5
            Select { enabled: elyO.checked; value: p.g("ElyPatchPreference"); options: [[0, "Always"], [1, "Ely.by or offline accounts"], [2, "Ely.by accounts only"], [3, "Never"]]; onPicked: (v) => p.s("ElyPatchPreference", v) } }
    }

    // ------------------------------------------------------------------ commands and environment
    Head { text: "Custom commands" }
    Panel {
        Layout.fillWidth: true
        Ovr { id: cmdO; label: "Custom commands"; help: "Run programs around the game"; okey: "OverrideCommands"; resets: ["PreLaunchCommand", "WrapperCommand", "PostExitCommand"] }
        XRow { label: "Before launching"; key: "PreLaunchCommand"; mono: true; on: cmdO.checked }
        XRow { label: "Wrapper command"; key: "WrapperCommand"; mono: true; on: cmdO.checked }
        XRow { label: "After the game exits"; key: "PostExitCommand"; mono: true; on: cmdO.checked }
    }
    Head { text: "Environment variables" }
    Panel {
        id: envPanel
        Layout.fillWidth: true
        property var vars: []
        function load() { vars = hubApi.envVars(p.instId) }
        function commit() { hubApi.setEnvVars(p.instId, vars) }
        Component.onCompleted: load()
        Ovr { id: envO; label: "Custom environment variables"; okey: "OverrideEnv"; resets: ["Env"]
              onCheckedChanged: envPanel.load() }
        Repeater {
            model: envO.checked ? envPanel.vars.length : 0
            delegate: Item {
                required property int index
                width: envPanel.width; height: 54
                Rectangle { width: parent.width; height: 1; color: theme.line }
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; anchors.topMargin: 8; anchors.bottomMargin: 8; spacing: 8
                    Field { Layout.preferredWidth: 200; mono: true; placeholder: "NAME"; text: envPanel.vars[index] ? envPanel.vars[index].key : ""; onEdited: { envPanel.vars[index].key = text; envPanel.commit() } }
                    Field { Layout.fillWidth: true; mono: true; placeholder: "value"; text: envPanel.vars[index] ? envPanel.vars[index].value : ""; onEdited: { envPanel.vars[index].value = text; envPanel.commit() } }
                    IconButton { icon: "trash"; size: 34; tip: "Remove"; onClicked: { const v = envPanel.vars.slice(); v.splice(index, 1); envPanel.vars = v; envPanel.commit() } }
                }
            }
        }
        Item {
            visible: envO.checked
            width: parent.width; height: visible ? 54 : 0
            Rectangle { width: parent.width; height: 1; color: theme.line }
            Btn { x: 16; anchors.verticalCenter: parent.verticalCenter; small: true; icon: "plus"; text: "Add variable"; onClicked: { const v = envPanel.vars.slice(); v.push({ key: "", value: "" }); envPanel.vars = v } }
        }
    }

    // ------------------------------------------------------------------ workarounds
    Head { text: "Workarounds and performance" }
    Panel {
        Layout.fillWidth: true
        Ovr { id: natO; label: "Custom native library workarounds"; help: "Use your system's GLFW or OpenAL instead of the bundled ones"; okey: "OverrideNativeWorkarounds"; resets: ["UseNativeGLFW", "CustomGLFWPath", "UseNativeOpenAL", "CustomOpenALPath"] }
        TRow { id: glfwT; label: "Use the system GLFW"; key: "UseNativeGLFW"; on: natO.checked }
        XRow { label: "GLFW library path"; key: "CustomGLFWPath"; mono: true; ph: "Leave empty to detect it"; on: natO.checked && glfwT.opacity > 0 }
        TRow { label: "Use the system OpenAL"; key: "UseNativeOpenAL"; on: natO.checked }
        XRow { label: "OpenAL library path"; key: "CustomOpenALPath"; mono: true; ph: "Leave empty to detect it"; on: natO.checked }
    }
    Panel {
        Layout.fillWidth: true
        Ovr { id: legO; label: "Custom legacy fixes"; okey: "OverrideLegacySettings"; resets: ["OnlineFixes"] }
        TRow { label: "Online fixes for old versions"; help: "Lets Minecraft 1.5.2 and older reach skins and sounds"; key: "OnlineFixes"; on: legO.checked }
    }
    Panel {
        Layout.fillWidth: true
        Ovr { id: perfO; label: "Custom performance options"; okey: "OverridePerformance"; resets: ["EnableFeralGamemode", "EnableMangoHud", "UseDiscreteGpu", "UseZink"] }
        TRow { label: "Use Feral GameMode"; key: "EnableFeralGamemode"; on: perfO.checked }
        TRow { label: "Show MangoHud overlay"; key: "EnableMangoHud"; on: perfO.checked }
        TRow { label: "Use the discrete GPU"; key: "UseDiscreteGpu"; on: perfO.checked }
        TRow { label: "Use Zink (OpenGL over Vulkan)"; key: "UseZink"; on: perfO.checked }
    }

    // ------------------------------------------------------------------ mod downloads
    Head { text: "Mod downloads" }
    Panel {
        Layout.fillWidth: true
        Ovr { id: ldO; label: "Choose which loaders Discover shows"; help: "Off follows the loader this instance has installed"; okey: "OverrideModDownloadLoaders"; resets: ["ModDownloadLoaders"]
              onCheckedChanged: loaders.load() }
        SettingRow {
            id: loaders
            label: "Loaders"; stacked: true; opacity: ldO.checked ? 1 : 0.5
            property var list: []
            function load() { list = hubApi.downloadLoaders(p.instId) }
            Component.onCompleted: load()
            function toggle(i) {
                const keys = list.filter((l, n) => n === i ? !l.on : l.on).map(l => l.key)
                hubApi.setDownloadLoaders(p.instId, keys); p.rev++; load()
            }
            Flow {
                width: parent.width; spacing: 6
                Repeater {
                    model: loaders.list
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        height: 32; width: ll.implicitWidth + 28; radius: 16
                        opacity: ldO.checked ? 1 : 0.6
                        activeFocusOnTab: ldO.checked
                        color: modelData.on ? theme.ink : lm.containsMouse ? theme.fillHi : theme.fill
                        border.width: activeFocus ? 2 : 0; border.color: theme.accent
                        Text { id: ll; anchors.centerIn: parent; text: modelData.label; color: modelData.on ? theme.inkContrast : theme.ink; font.family: theme.ui; font.pixelSize: 13; font.weight: Font.Medium }
                        MouseArea { id: lm; anchors.fill: parent; enabled: ldO.checked; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: loaders.toggle(index) }
                        Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { loaders.toggle(index); e.accepted = true } }
                    }
                }
            }
        }
    }
    Panel {
        Layout.fillWidth: true
        SettingRow { first: true; label: "Share one data pack folder"; help: "Data packs from a common folder are used in every world of this instance"
            Toggle { id: gdT; checked: p.g("GlobalDataPacksEnabled"); onToggled: (v) => { if (v) p.s("GlobalDataPacksEnabled", true); else { hubApi.resetSettings(p.instId, ["GlobalDataPacksEnabled", "GlobalDataPacksPath"]); p.rev++ } } } }
        SettingRow { label: "Folder"; stacked: true; opacity: gdT.checked ? 1 : 0.5; visible: gdT.checked; height: visible ? implicitHeight : 0
            Row { width: parent.width; spacing: 8
                Field { id: gdF; width: parent.width - 100; enabled: gdT.checked; mono: true; placeholder: "/path/to/datapacks"; text: p.gv("GlobalDataPacksPath") || ""; onEdited: p.s("GlobalDataPacksPath", text) }
                Btn { small: true; text: "Browse…"; onClicked: { const f = hubApi.browseFolder("Data pack folder", gdF.text); if (f) { gdF.text = f; p.s("GlobalDataPacksPath", f) } } } } }
    }

    // ------------------------------------------------------------------ look
    Head { text: "Look" }
    Panel {
        Layout.fillWidth: true
        SettingRow { first: true; label: "Background"; help: p.inst ? (({ custom: "Your image", banner: "Modpack banner", screenshot: "Latest screenshot" })[p.inst.heroSource] || "Generated panorama") : ""
            Row { spacing: 8
                Btn { small: true; icon: "image"; text: "Choose image…"; onClicked: bridge.pickHeroImage(p.instId) }
                Btn { small: true; text: "Reset"; visible: !!p.inst && p.inst.heroSource === "custom"; onClicked: bridge.clearHeroImage(p.instId) } } }
        SettingRow { label: "Panorama scene"; help: "Shown when there's no image"; stacked: true
            Seg {
                value: p.inst && p.inst.scene ? p.inst.scene.biome : ""
                options: [["plains", "Plains"], ["cherry", "Cherry"], ["snow", "Snow"], ["desert", "Desert"], ["jungle", "Jungle"], ["ocean", "Ocean"], ["sky", "Sky"], ["nether", "Nether"], ["end", "End"]]
                onPicked: (v) => prefs.setInstanceValue(p.instId, "biome", v)
            } }
        SettingRow { label: "Time of day"
            Seg { value: p.inst && p.inst.scene ? p.inst.scene.time : "day"; options: [["day", "Day"], ["dusk", "Dusk"], ["night", "Night"]]; onPicked: (v) => prefs.setInstanceValue(p.instId, "time", v) } }
        SettingRow { label: "Icon"; Btn { small: true; text: "Change icon…"; onClicked: bridge.changeIcon(p.instId) } }
    }
    Item { Layout.preferredHeight: 20 }
}
