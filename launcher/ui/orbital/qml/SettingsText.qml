import QtQuick

// A row with a text field bound to a global setting key. `browse`: "folder" | "file" adds a Browse button.
// Saves on Enter or when the field loses focus.
SettingRow {
    id: r
    property string key: ""
    property string placeholder: ""
    property string browse: ""
    property string browseTitle: "Choose"
    property bool mono: false
    property bool locked: false
    property bool secret: false
    property bool wide: false
    property string pattern: ""      // anchored regexp the value must match (empty is always fine)
    readonly property string value: { orbitalSettings.rev; return "" + (orbitalSettings.get(r.key) || "") }
    stacked: browse !== "" || wide
    opacity: locked ? 0.5 : 1
    function commit() {
        if (fld.text === r.value) return
        if (r.pattern && fld.text && !new RegExp("^(?:" + r.pattern + ")$").test(fld.text)) { app.showToast("That doesn't look right: " + r.label, true); fld.text = r.value; return }
        orbitalSettings.set(r.key, fld.text)
    }
    Row {
        width: r.stacked ? parent.width : implicitWidth
        spacing: 8
        Field {
            id: fld
            width: r.stacked ? parent.width - (r.browse ? 108 : 0) : 280
            enabled: !r.locked
            mono: r.mono
            clearOnEscape: false
            placeholder: r.placeholder
            input.echoMode: r.secret && !input.activeFocus ? TextInput.Password : TextInput.Normal
            onAccepted: r.commit()
            Binding { target: fld; property: "text"; value: r.value; when: !fld.input.activeFocus; restoreMode: Binding.RestoreNone }
            Connections { target: fld.input; function onActiveFocusChanged() { if (!fld.input.activeFocus) r.commit() } }
        }
        Btn {
            visible: r.browse !== ""
            enabled: !r.locked
            small: true; icon: "folder"; text: "Browse"
            onClicked: {
                const p = r.browse === "folder" ? orbitalSettings.browseFolder(r.browseTitle, r.value) : orbitalSettings.browseFile(r.browseTitle, r.value)
                if (p) orbitalSettings.set(r.key, p)
            }
        }
    }
}
