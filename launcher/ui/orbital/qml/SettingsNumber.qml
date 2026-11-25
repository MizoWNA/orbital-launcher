import QtQuick

// A row with a stepper bound to a global setting key.
SettingRow {
    id: r
    property string key: ""
    property int from: 0
    property int to: 100
    property int step: 1
    property string suffix: ""
    property bool locked: false
    opacity: locked ? 0.5 : 1
    SettingsStepper {
        enabled: !r.locked
        from: r.from; to: r.to; step: r.step; suffix: r.suffix
        value: { orbitalSettings.rev; return parseInt(orbitalSettings.get(r.key)) || 0 }
        onMoved: (v) => orbitalSettings.set(r.key, v)
    }
}
