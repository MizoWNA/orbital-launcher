import QtQuick
import QtQuick.Layouts

// Orbital's own look and feel.
ColumnLayout {
    spacing: 14
    Panel {
        Layout.fillWidth: true
        SettingRow { first: true; label: "Accent colour"; help: "Focus rings, progress and highlights"
            Row {
                spacing: 10
                Repeater {
                    model: ["#4f9dff", "#8b7bff", "#ff6bb5", "#ff8a4c", "#f5c542", "#57e39b", "#3fd0d4", "#e9eef8"]
                    delegate: Rectangle {
                        required property string modelData
                        width: 26; height: 26; radius: 13
                        color: modelData
                        activeFocusOnTab: true
                        readonly property bool on: theme.accent.toString() === Qt.color(modelData).toString()
                        border.width: on ? 3 : 0
                        border.color: "white"
                        Rectangle { anchors.fill: parent; anchors.margins: -5; radius: width / 2; color: "transparent"; border.width: 3; border.color: theme.accent; visible: parent.activeFocus; z: -1 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: prefs.set("accent", modelData) }
                        Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { prefs.set("accent", modelData); e.accepted = true } }
                    }
                }
            }
        }
        SettingRow { label: "Motion"; help: "Drifting backgrounds, sliding pages and tile zoom"
            Toggle { checked: theme.motion; onToggled: (v) => prefs.set("motion", v) } }
        SettingRow { label: "Blur behind panels"; help: "Turn off on slower graphics cards"
            Toggle { checked: theme.blur; onToggled: (v) => prefs.set("blur", v) } }
        SettingRow { label: "Tile size"
            Seg { value: prefs.get("tileSize", "medium"); options: [["small", "Small"], ["medium", "Medium"], ["large", "Large"]]; onPicked: (v) => prefs.set("tileSize", v) } }
        SettingRow { label: "Button hints"; help: "Auto follows whatever you used last"
            Seg { value: theme.glyphPref; options: [["auto", "Auto"], ["keyboard", "Keys"], ["xbox", "Xbox"], ["playstation", "PlayStation"], ["nintendo", "Switch"]]; onPicked: (v) => prefs.set("glyphs", v) } }
        SettingRow { label: "Classic interface"; help: "Go back to the old Prism-style window. You can switch again from its View menu."
            Btn { small: true; text: "Switch to classic"; onClicked: app.confirm("Switch to the classic interface?", "Orbital's settings are kept. Turn it back on from Settings → Orbital in the classic window.", "Switch", false, () => bridge.setClassicUi(true)) } }
    }

    SettingsHead { text: "Controller" }
    Panel {
        Layout.fillWidth: true
        SettingRow {
            first: true; label: "Use a controller"
            help: !gamepad.available ? "This build has no controller support"
                : gamepad.connected ? gamepad.name + " connected"
                : "No controller connected. Plug one in or pair it over Bluetooth."
            opacity: gamepad.available ? 1 : 0.5
            Toggle { enabled: gamepad.available; checked: gamepad.enabled; onToggled: (v) => prefs.set("gamepad", v) }
        }
        SettingRow {
            label: "Buttons"
            help: "D-pad or left stick moves, " + glyph("⏎") + " selects, " + glyph("Esc") + " goes back, " + glyph("Q") + " / " + glyph("E") + " switch tabs, " + glyph("O") + " opens options and " + glyph("/") + " searches."
            function glyph(k) { const m = theme.glyphs === "keyboard" ? (gamepad.style === "playstation" ? kc.ps : gamepad.style === "nintendo" ? kc.nintendo : kc.xbox) : kc.map; return m[k] || k }
            Kc { id: kc; visible: false }
        }
    }
}
