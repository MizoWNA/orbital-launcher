import QtQuick
import QtQuick.Layouts

// Classic "External tools" page.
ColumnLayout {
    id: p
    spacing: 14
    property var status: ({})
    function check(which, key) { const r = orbitalSettings.checkTool(which, orbitalSettings.get(key)); const s = Object.assign({}, status); s[which] = r; status = s }
    SettingsHead { text: "Profiling and editing" }
    Panel {
        Layout.fillWidth: true
        Repeater {
            model: [
                { which: "jprofiler", key: "JProfilerPath", label: "JProfiler", url: "https://www.ej-technologies.com/products/jprofiler/overview.html" },
                { which: "jvisualvm", key: "JVisualVMPath", label: "JVisualVM", url: "https://visualvm.github.io" },
                { which: "mcedit", key: "MCEditPath", label: "MCEdit", url: "https://www.mcedit.net" }
            ]
            delegate: Column {
                id: tr
                required property var modelData
                required property int index
                width: parent.width
                SettingsText { first: tr.index === 0; width: parent.width; key: tr.modelData.key; label: tr.modelData.label + " path"; browse: "file"; browseTitle: "Choose " + tr.modelData.label; mono: true; help: p.status[tr.modelData.which] || "" }
                Item {
                    width: parent.width; height: 48
                    Row {
                        x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                        Btn { small: true; icon: "check"; text: "Check"; onClicked: p.check(tr.modelData.which, tr.modelData.key) }
                        Btn { small: true; icon: "link"; text: "Website"; onClicked: bridge.openUrl(tr.modelData.url) }
                    }
                }
            }
        }
    }
    SettingsHead { text: "JSON editor" }
    Panel {
        Layout.fillWidth: true
        SettingsText { first: true; key: "JsonEditor"; label: "Editor for instance JSON files"; help: "Leave empty to use the system default"; mono: true; wide: true }
        SettingRow { label: "Pick an editor"
            Btn { small: true; icon: "folder"; text: "Browse"; onClicked: { const r = orbitalSettings.pickExecutable(orbitalSettings.get("JsonEditor")); if (r) orbitalSettings.set("JsonEditor", r) } } }
    }
    Item { Layout.preferredHeight: 10 }
}
