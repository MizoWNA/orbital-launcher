import QtQuick
import QtQuick.Layouts

// Classic "Appearance" page: widget and icon themes, cat pack, console font. These style the classic
// windows and dialogs Orbital still opens; Orbital's own look is under "Orbital look".
ColumnLayout {
    id: p
    spacing: 14
    readonly property var th: { orbitalSettings.rev; return orbitalSettings.themes() }
    function opts(list, withTip) { return list.map((t) => [t.id, t.name, withTip ? t.tip : ""]) }
    readonly property var fonts: orbitalSettings.consoleFonts()

    SettingsHead { text: "Themes" }
    Panel {
        Layout.fillWidth: true
        SettingsChoice { first: true; key: "ApplicationTheme"; label: "Window theme"; help: "Colours of the classic windows and dialogs"; dropdown: true; options: p.opts(p.th.apps, true) }
        SettingsChoice { key: "IconTheme"; label: "Icon theme"; dropdown: true; options: p.opts(p.th.icons) }
        SettingsChoice { key: "BackgroundCat"; label: "Cat pack"; dropdown: true; options: p.opts(p.th.cats) }
        SettingRow { label: "Theme folders"; help: "Drop your own themes in here, then reload"
            Row {
                spacing: 8
                Btn { small: true; icon: "folder"; text: "Windows"; onClicked: orbitalSettings.openThemeFolder("themes") }
                Btn { small: true; icon: "folder"; text: "Icons"; onClicked: orbitalSettings.openThemeFolder("icons") }
                Btn { small: true; icon: "folder"; text: "Cats"; onClicked: orbitalSettings.openThemeFolder("catpacks") }
                Btn { small: true; icon: "refresh"; text: "Reload all"; onClicked: orbitalSettings.reloadThemes() }
            } }
    }

    SettingsHead { text: "Cat" }
    Panel {
        Layout.fillWidth: true
        SettingRow {
            first: true; label: "Opacity"; help: Math.round(op.value) + "%"
            Row {
                spacing: 14
                Image {
                    width: 48; height: 48; fillMode: Image.PreserveAspectFit; opacity: op.value / 100
                    source: { orbitalSettings.rev; const c = orbitalSettings.catPackPath(); return !c ? "" : c.startsWith(":") ? "qrc" + c : "file://" + c }
                    sourceSize: Qt.size(96, 96)
                    anchors.verticalCenter: parent.verticalCenter
                }
                SettingsSlider {
                    id: op
                    from: 0; to: 100; stepSize: 5
                    value: { orbitalSettings.rev; return orbitalSettings.get("CatOpacity") }
                    onMoved: orbitalSettings.set("CatOpacity", Math.round(value))
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
        SettingsChoice { key: "CatFit"; label: "Scaling"; options: [["fit", "Fit"], ["fill", "Fill"], ["strech", "Stretch"]] }
        SettingsToggle { key: "CatButtonVisible"; invert: true; label: "Hide the cat button" }
    }

    SettingsHead { text: "Console" }
    Panel {
        Layout.fillWidth: true
        SettingsChoice { first: true; key: "ConsoleFont"; label: "Font"; dropdown: true; options: p.fonts.map((f) => [f, f]) }
        SettingsNumber { key: "ConsoleFontSize"; label: "Font size"; from: 5; to: 40 }
        Rectangle {
            width: parent.width; height: prev.implicitHeight + 28
            color: "transparent"
            Rectangle { width: parent.width; height: 1; color: theme.line }
            Rectangle {
                x: 16; y: 14; width: parent.width - 32; height: prev.implicitHeight; radius: 10
                color: "#10131a"
                clip: true
                Column {
                    id: prev
                    width: parent.width
                    topPadding: 6; bottomPadding: 6
                    Repeater {
                        model: { orbitalSettings.rev; return orbitalSettings.logPreview() }
                        delegate: Rectangle {
                            required property var modelData
                            width: prev.width; height: ln.implicitHeight + 2
                            color: modelData.bg || "transparent"
                            Text {
                                id: ln
                                x: 10; width: parent.width - 20; y: 1
                                text: modelData.text
                                color: modelData.fg || "#d8dde8"
                                font.family: orbitalSettings.get("ConsoleFont") || "monospace"
                                font.pixelSize: orbitalSettings.get("ConsoleFontSize") || 11
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }
    Item { Layout.preferredHeight: 10 }
}
