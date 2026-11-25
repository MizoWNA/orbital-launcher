import QtQuick
import QtQuick.Layouts

// Classic "APIs" page: paste service, metadata servers, and the keys for each content provider.
ColumnLayout {
    id: p
    spacing: 14
    readonly property bool autoServers: { orbitalSettings.rev; return !!orbitalSettings.get("PineconeAutoServers") }
    readonly property string uuid: "[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}"

    SettingsHead { text: "Log sharing" }
    Panel {
        Layout.fillWidth: true
        SettingsChoice { first: true; key: "PastebinType"; label: "Paste service"; dropdown: true
            options: orbitalSettings.pasteTypes().map((t) => ["" + t.value, t.name]) }
        SettingsText { key: "PastebinCustomAPIBase"; label: "Custom API address"; help: "Leave empty for the service's default"; mono: true; wide: true }
    }

    SettingsHead { text: "Metadata servers" }
    Panel {
        Layout.fillWidth: true
        SettingsToggle { first: true; key: "PineconeAutoServers"; label: "Pick servers automatically"; help: "Recommended. Turn off to use your own metadata and library servers." }
        SettingsToggle { key: "MetaRefreshOnLaunch"; label: "Refresh metadata when the launcher starts" }
        SettingRow { label: "Server presets"; help: "Fill in all three addresses at once"; opacity: p.autoServers ? 0.5 : 1
            Row {
                spacing: 8; enabled: !p.autoServers
                Btn { small: true; text: "Hosted"; onClicked: orbitalSettings.applyServerPreset("hosted") }
                Btn { small: true; text: "GitHub"; onClicked: orbitalSettings.applyServerPreset("github") }
                Btn { small: true; text: "Legacy"; onClicked: orbitalSettings.applyServerPreset("legacy") }
            } }
        SettingsText { key: "MetaURLOverride"; label: "Metadata server"; placeholder: orbitalSettings.metaDefault(); mono: true; wide: true; locked: p.autoServers }
        SettingsText { key: "LegacyFMLLibsURLOverride"; label: "Legacy FML libraries server"; placeholder: orbitalSettings.fmlDefault(); mono: true; wide: true; locked: p.autoServers }
        SettingsText { key: "ResourceURLOverride"; label: "Resource server"; placeholder: orbitalSettings.resourceDefault(); mono: true; wide: true }
        SettingsText { key: "UserAgentOverride"; label: "User agent"; placeholder: orbitalSettings.userAgentDefault(); mono: true; wide: true }
    }

    SettingsHead { text: "Sign-in and content keys" }
    Panel {
        Layout.fillWidth: true
        SettingsText { first: true; key: "MSAClientIDOverride"; label: "Microsoft client ID"; help: "Your own Azure application, if you have one"; mono: true; wide: true; pattern: p.uuid; visible: orbitalSettings.msaAvailable; height: visible ? implicitHeight : 0 }
        SettingsText { key: "ElyClientIDOverride"; label: "Ely.by client ID"; mono: true; wide: true }
        SettingsText { key: "FlameKeyOverride"; label: "CurseForge API key"; mono: true; wide: true; secret: true }
        SettingRow { label: "CurseForge key"; help: "Fetch the key the launcher normally uses"
            Btn { small: true; icon: "download"; text: "Fetch key"; onClicked: orbitalSettings.fetchFlameKey() } }
        SettingsText { key: "ModrinthToken"; label: "Modrinth token"; mono: true; wide: true; secret: true }
        SettingsText { key: "TechnicClientID"; label: "Technic client ID"; mono: true; wide: true }
        SettingsToggle { key: "FallbackMRBlockedMods"; label: "Look up blocked CurseForge mods on Modrinth" }
    }
    Item { Layout.preferredHeight: 10 }
}
