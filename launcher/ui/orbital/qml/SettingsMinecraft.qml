import QtQuick
import QtQuick.Layouts

// Classic "Minecraft" page (global defaults every instance inherits): window, console, game time,
// custom commands, environment variables, native libraries, performance.
ColumnLayout {
    id: p
    spacing: 14
    property var env: []
    function loadEnv() { env = orbitalSettings.envVars() }
    function saveEnv() { orbitalSettings.setEnvVars(env.filter((e) => e.key)) }
    Component.onCompleted: loadEnv()

    SettingsHead { text: "Game window" }
    Panel {
        Layout.fillWidth: true
        SettingsToggle { first: true; key: "LaunchMaximized"; label: "Start Minecraft maximised" }
        SettingsNumber { key: "MinecraftWinWidth"; label: "Window width"; from: 1; to: 32768; step: 10; suffix: " px"; locked: orbitalSettings.get("LaunchMaximized") }
        SettingsNumber { key: "MinecraftWinHeight"; label: "Window height"; from: 1; to: 32768; step: 10; suffix: " px"; locked: orbitalSettings.get("LaunchMaximized") }
        SettingsToggle { key: "CloseAfterLaunch"; label: "Close the launcher after the game starts" }
        SettingsToggle { key: "QuitAfterGameStop"; label: "Quit the launcher after the game stops" }
    }

    SettingsHead { text: "Console" }
    Panel {
        Layout.fillWidth: true
        SettingsToggle { first: true; key: "ShowConsole"; label: "Show the console while the game runs" }
        SettingsToggle { key: "AutoCloseConsole"; label: "Hide the console when the game quits" }
        SettingsToggle { key: "ShowConsoleOnError"; label: "Show the console if the game crashes" }
    }

    SettingsHead { text: "Game time" }
    Panel {
        Layout.fillWidth: true
        SettingsToggle { first: true; key: "RecordGameTime"; label: "Record how long you play" }
        SettingsToggle { key: "ShowGameTime"; label: "Show time played" }
        SettingsToggle { key: "ShowGameTimeWithoutDays"; label: "Show time in hours instead of days" }
    }

    SettingsHead { text: "Accounts" }
    Panel {
        Layout.fillWidth: true
        SettingsChoice { first: true; key: "ElyPatchPreference"; label: "Apply the Ely.by authlib patch"; help: "Lets Ely.by skins and servers work"; options: [["0", "Always"], ["1", "Ely.by or offline only"]] }
        SettingsToggle { key: "OnlineFixes"; label: "Online fixes for legacy versions"; help: "Skins, sounds and joining servers on very old versions" }
    }

    SettingsHead { text: "Custom commands" }
    Panel {
        Layout.fillWidth: true
        SettingsText { first: true; key: "PreLaunchCommand"; label: "Pre-launch command"; help: "Runs before the game starts"; wide: true; mono: true }
        SettingsText { key: "WrapperCommand"; label: "Wrapper command"; help: "The game is started through this command"; wide: true; mono: true }
        SettingsText { key: "PostExitCommand"; label: "Post-exit command"; help: "Runs after the game closes"; wide: true; mono: true }
    }

    SettingsHead { text: "Environment variables" }
    Panel {
        Layout.fillWidth: true
        Repeater {
            model: p.env.length
            delegate: Item {
                id: er
                required property int index
                width: parent.width; height: 56
                Rectangle { visible: er.index > 0; width: parent.width; height: 1; color: theme.line }
                Row {
                    x: 16; anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Field { id: kf; width: 200; mono: true; placeholder: "NAME"; clearOnEscape: false; text: p.env[er.index].key
                        onAccepted: { p.env[er.index].key = text; p.saveEnv() }
                        Connections { target: kf.input; function onActiveFocusChanged() { if (!kf.input.activeFocus && kf.text !== p.env[er.index].key) { p.env[er.index].key = kf.text; p.saveEnv() } } } }
                    Field { id: vf; width: Math.max(160, er.width - 200 - 16 * 2 - 8 * 2 - 90); mono: true; placeholder: "value"; clearOnEscape: false; text: p.env[er.index].value
                        onAccepted: { p.env[er.index].value = text; p.saveEnv() }
                        Connections { target: vf.input; function onActiveFocusChanged() { if (!vf.input.activeFocus && vf.text !== p.env[er.index].value) { p.env[er.index].value = vf.text; p.saveEnv() } } } }
                    Btn { small: true; kind: "danger"; icon: "trash"; text: "Remove"; onClicked: { const e = p.env.slice(); e.splice(er.index, 1); p.env = e; p.saveEnv() } }
                }
            }
        }
        Item {
            width: parent.width; height: 56
            Rectangle { visible: p.env.length > 0; width: parent.width; height: 1; color: theme.line }
            Btn { x: 16; anchors.verticalCenter: parent.verticalCenter; small: true; icon: "plus"; text: "Add variable"; onClicked: p.env = p.env.concat([{ key: "", value: "" }]) }
        }
    }

    SettingsHead { text: "Native libraries" }
    Panel {
        Layout.fillWidth: true
        SettingsToggle { id: glfwOn; first: true; key: "UseNativeGLFW"; label: "Use the system GLFW"; help: "Fixes some Wayland and driver problems" }
        SettingsText { key: "CustomGLFWPath"; label: "GLFW library path"; browse: "file"; browseTitle: "Choose the GLFW library"; mono: true; placeholder: orbitalSettings.detectedGlfw || "auto"; locked: !glfwOn.checked }
        SettingsToggle { id: alOn; key: "UseNativeOpenAL"; label: "Use the system OpenAL" }
        SettingsText { key: "CustomOpenALPath"; label: "OpenAL library path"; browse: "file"; browseTitle: "Choose the OpenAL library"; mono: true; placeholder: orbitalSettings.detectedOpenAl || "auto"; locked: !alOn.checked }
    }

    SettingsHead { visible: orbitalSettings.onLinux; text: "Performance" }
    Panel {
        visible: orbitalSettings.onLinux
        Layout.fillWidth: true
        SettingsToggle { first: true; key: "EnableFeralGamemode"; label: "Feral GameMode"; help: orbitalSettings.gameModeAvailable ? "" : "GameMode isn't installed"; locked: !orbitalSettings.gameModeAvailable }
        SettingsToggle { key: "EnableMangoHud"; label: "MangoHud overlay"; help: orbitalSettings.mangoHudAvailable ? "" : "MangoHud isn't installed"; locked: !orbitalSettings.mangoHudAvailable }
        SettingsToggle { key: "UseDiscreteGpu"; label: "Use the discrete GPU" }
        SettingsToggle { key: "UseZink"; label: "Use Zink (OpenGL over Vulkan)" }
    }
    Item { Layout.preferredHeight: 10 }
}
