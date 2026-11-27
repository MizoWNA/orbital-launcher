import QtQuick
import QtQuick.Layouts

// Shared mod storage: one copy of each identical mod on disk, shared by every instance that uses it.
ColumnLayout {
    id: p
    spacing: 14
    readonly property var info: orbitalStorage.info
    readonly property var pv: orbitalStorage.preview
    Component.onCompleted: orbitalStorage.refresh()
    Connections { target: orbitalStorage; function onBusyChanged() { if (!orbitalStorage.busy) orbitalStorage.refresh() } }

    SettingsHead { text: "Shared mod storage" }
    Panel {
        Layout.fillWidth: true
        SettingsToggle {
            first: true; key: "SharedModStorage"
            label: "Share identical mods between instances"
            help: "Mods you install or update are stored once and linked into each instance, so ten copies of a big modpack don't need ten times the space. Instances look and behave exactly as before. If the launcher can't link files, it simply keeps working with normal copies."
        }
        SettingRow {
            label: "Space saved"
            help: p.info.loaded ? (p.info.entries + " shared files, " + p.info.storeText + " in the store") : "Checking..."
            Text { text: p.info.loaded ? p.info.savedText : "..."; color: theme.ink; font.family: theme.ui; font.pixelSize: 16; font.weight: Font.DemiBold }
        }
        SettingRow {
            label: "Downloads avoided"
            help: "Modpack files taken from the store (and verified) instead of being downloaded again"
            Text { text: p.info.loaded ? (p.info.avoidedFiles + " files / " + p.info.avoidedText) : "..."; color: theme.ink; font.family: theme.ui; font.pixelSize: 16; font.weight: Font.DemiBold }
        }
    }

    SettingsHead { text: "How files are shared" }
    Panel {
        Layout.fillWidth: true
        Repeater {
            model: p.info.volumes || []
            delegate: SettingRow {
                required property var modelData
                required property int index
                first: index === 0
                label: modelData.volume
                help: modelData.text
                Text { text: modelData.method; color: modelData.linked ? theme.ink : theme.ink3; font.family: theme.ui; font.pixelSize: 13; font.weight: Font.Medium }
            }
        }
        SettingRow {
            visible: !(p.info.volumes && p.info.volumes.length)
            first: true
            label: "No instances yet"
            help: "Once you have instances, this shows whether their drive can share files with the launcher's data folder."
        }
    }

    SettingsHead { text: "Existing instances" }
    Panel {
        Layout.fillWidth: true
        SettingRow {
            first: true
            stacked: true
            label: p.pv.ready ? ("Preview: " + p.pv.text + " could be saved") : "Preview savings"
            help: p.pv.ready ? (p.pv.files + " of " + p.pv.scanned + " mod, resource pack and shader files are duplicates. Nothing has been changed yet.") : "Looks through every instance's mods, resource packs and shader packs for identical files. Nothing is changed."
            Row {
                spacing: 8
                Btn { icon: "search"; text: "Preview savings"; enabled: !orbitalStorage.busy; onClicked: orbitalStorage.runPreview() }
                Btn { kind: "accent"; icon: "check"; text: "Deduplicate now"; enabled: !orbitalStorage.busy; onClicked: orbitalStorage.deduplicate() }
            }
        }
        Repeater {
            model: p.pv.instances || []
            delegate: SettingRow {
                required property var modelData
                label: modelData.name
                help: modelData.files + " files"
                Text { text: modelData.text; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13 }
            }
        }
        SettingRow {
            label: "Clean up unused"
            help: p.info.loaded ? (p.info.unusedEntries + " stored files are no longer used by any instance (" + p.info.unusedText + "). Files an instance still uses are never removed.") : ""
            Btn { icon: "trash"; text: "Clean up"; enabled: !orbitalStorage.busy; onClicked: orbitalStorage.cleanup() }
        }
    }
    Text {
        Layout.fillWidth: true
        text: "Deduplicating runs in the background and can be cancelled from the task pill. Deleting a mod in one instance never affects the others, and exporting or copying an instance always includes the real files."
        wrapMode: Text.WordWrap; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12
    }
    Item { Layout.preferredHeight: 10 }
}
