import QtQuick

// A row with a switch bound to a global setting key (`invert` for settings stored as "disabled").
SettingRow {
    id: r
    property string key: ""
    property bool invert: false
    property bool locked: false
    property alias checked: tg.checked
    signal toggled(bool value)
    opacity: locked ? 0.5 : 1
    Toggle {
        id: tg
        enabled: !r.locked
        checked: { orbitalSettings.rev; return r.key ? !!orbitalSettings.get(r.key) !== r.invert : false }
        onToggled: (v) => { if (r.key) orbitalSettings.set(r.key, v !== r.invert); r.toggled(v) }
    }
}
