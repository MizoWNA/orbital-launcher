import QtQuick
import QtQuick.Layouts

// Classic "Language" page.
ColumnLayout {
    id: p
    spacing: 14
    readonly property var langs: { orbitalSettings.rev; return orbitalSettings.languages() }
    readonly property string current: { orbitalSettings.rev; return "" + orbitalSettings.get("Language") }

    Panel {
        Layout.fillWidth: true
        SettingsToggle { first: true; key: "UseSystemLocale"; label: "Use system regional standards"; help: "Dates, numbers and sorting follow your system instead of the chosen language" }
        SettingRow { label: "Missing your language, or the quality is poor?"
            Btn { small: true; icon: "link"; text: "Help translate"; onClicked: bridge.openUrl(orbitalSettings.translationsUrl()) } }
    }
    SettingsHead { text: "Language" }
    Panel {
        Layout.fillWidth: true
        Repeater {
            model: p.langs
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                readonly property bool on: modelData.key === p.current
                width: parent.width; height: 46
                color: on ? Qt.alpha(theme.accent, 0.16) : ma.containsMouse ? theme.hover : "transparent"
                activeFocusOnTab: true
                border.width: activeFocus ? 2 : 0
                border.color: theme.accent
                Rectangle { visible: row.index > 0; width: parent.width; height: 1; color: theme.line }
                Text { x: 16; anchors.verticalCenter: parent.verticalCenter; text: modelData.name; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: row.on ? Font.DemiBold : Font.Medium }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                    spacing: 12
                    Text { text: modelData.done; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                    Icon { visible: row.on; name: "check"; size: 16; color: theme.ok; anchors.verticalCenter: parent.verticalCenter }
                    Item { visible: !row.on; width: 16; height: 1 }
                }
                MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { row.forceActiveFocus(); orbitalSettings.set("Language", modelData.key) } }
                Keys.onPressed: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { orbitalSettings.set("Language", modelData.key); e.accepted = true } }
            }
        }
    }
    Item { Layout.preferredHeight: 10 }
}
