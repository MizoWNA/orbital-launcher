import QtQuick

// A row with a segmented choice (or a dropdown for long lists) bound to a global setting key.
SettingRow {
    id: r
    property string key: ""
    property var options: []        // [[value, label], ...]
    property bool dropdown: false
    property bool locked: false
    readonly property var current: { orbitalSettings.rev; return orbitalSettings.get(r.key) }
    opacity: locked ? 0.5 : 1
    Loader {
        sourceComponent: r.dropdown ? sel : seg
        enabled: !r.locked
    }
    Component { id: seg; Seg { value: "" + r.current; options: r.options; onPicked: (v) => orbitalSettings.set(r.key, v) } }
    Component { id: sel; Select { value: "" + r.current; options: r.options; onPicked: (v) => orbitalSettings.set(r.key, v) } }
}
