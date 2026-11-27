import QtQuick
import QtQuick.Layouts

// Version, updates, help, folders and caches.
ColumnLayout {
    id: p
    spacing: 14
    SettingsHead { text: "Launcher" }
    Panel {
        Layout.fillWidth: true
        SettingRow { first: true; label: bridge.launcherName; help: "Version " + bridge.version
            Row { spacing: 8
                Btn { small: true; visible: bridge.updaterEnabled; icon: "refresh"; text: "Check for updates"; onClicked: bridge.checkForUpdates() }
                Btn { small: true; icon: "info"; text: "About"; onClicked: bridge.about() } } }
        SettingRow { label: "Help"
            Row { spacing: 8
                Btn { small: true; icon: "link"; text: "Wiki"; onClicked: bridge.openHelp("wiki") }
                Btn { small: true; icon: "link"; text: "Discord"; onClicked: bridge.openHelp("discord") }
                Btn { small: true; icon: "link"; text: "Report a bug"; onClicked: bridge.openHelp("bug") } } }
        SettingRow { label: "News"; help: "What's new with the launcher"
            Row { spacing: 8
                Btn { small: true; icon: "file"; text: "Read news"; onClicked: app.openSheet("news", "", "") }
                Btn { small: true; icon: "refresh"; text: "Reload"; onClicked: bridge.reloadNews() } } }
    }
    SettingsHead { text: "Folders" }
    Panel {
        Layout.fillWidth: true
        SettingRow { first: true; label: "Open a launcher folder"
            Flow { width: 420; spacing: 8
                Btn { small: true; icon: "folder"; text: "Launcher"; onClicked: bridge.openLauncherFolder("root") }
                Btn { small: true; icon: "folder"; text: "Instances"; onClicked: bridge.openLauncherFolder("instances") }
                Btn { small: true; icon: "folder"; text: "Mods"; onClicked: bridge.openLauncherFolder("mods") }
                Btn { small: true; icon: "folder"; text: "Icons"; onClicked: bridge.openLauncherFolder("icons") }
                Btn { small: true; icon: "folder"; text: "Skins"; onClicked: bridge.openLauncherFolder("skins") }
                Btn { small: true; icon: "folder"; text: "Java"; onClicked: bridge.openLauncherFolder("java") }
                Btn { small: true; icon: "folder"; text: "Logs"; onClicked: bridge.openLauncherFolder("logs") } } }
    }
    SettingsHead { text: "Cache" }
    Panel {
        Layout.fillWidth: true
        SettingRow { first: true; label: "Clear the metadata cache"; help: "Version lists are downloaded again the next time they're needed"
            Btn { small: true; kind: "danger"; icon: "trash"; text: "Clear"; onClicked: app.confirm("Clear the metadata cache?", "Version lists will be downloaded again.", "Clear", true, () => bridge.clearMetadata()) } }
    }
    Item { Layout.preferredHeight: 10 }
}
