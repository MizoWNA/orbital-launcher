import QtQuick
import QtQuick.Layouts

// Classic "General" page: instances, folders, mods, console, tasks and updates.
ColumnLayout {
    id: p
    spacing: 14
    function pick(key, title) { orbitalSettings.pickFolder(key, title) }

    SettingsHead { text: "Instances" }
    Panel {
        Layout.fillWidth: true
        SettingsChoice { first: true; key: "InstSortMode"; label: "Sort instances"; options: [["Name", "By name"], ["LastLaunch", "By last launched"], ["Playtime", "By time played"]] }
        SettingsChoice { key: "InstRenamingMode"; label: "When renaming an instance"; help: "What happens to its folder"
            options: [["AskEverytime", "Ask"], ["PhysicalDir", "Rename folder"], ["MetadataOnly", "Keep folder"]] }
        SettingsToggle { key: "DownloadGameFilesDuringInstanceCreation"; label: "Download game files while creating an instance"; help: "Turn off to skip the first download and fetch the files when the instance first launches" }
        SettingsToggle { key: "MenuBarInsteadOfToolBar"; label: "Menu bar instead of toolbar"; help: "In the classic interface. Friendlier to keyboard use." }
    }

    SettingsHead { text: "Folders" }
    Panel {
        Layout.fillWidth: true
        SettingsText { first: true; key: "InstanceDir"; label: "Instances"; browse: "folder"; browseTitle: "Instance folder" }
        SettingsText { key: "CentralModsDir"; label: "Mods"; browse: "folder"; browseTitle: "Mods folder" }
        SettingsText { key: "IconsDir"; label: "Icons"; browse: "folder"; browseTitle: "Icons folder" }
        SettingsText { key: "SkinsDir"; label: "Skins"; browse: "folder"; browseTitle: "Skins folder" }
        SettingsText { key: "DownloadsDir"; label: "Downloads"; help: "Watched for mods and modpacks you download in your browser"; browse: "folder"; browseTitle: "Downloads folder" }
        SettingsToggle { key: "DownloadsDirWatchRecursive"; label: "Also watch sub-folders of Downloads"; help: "Looks inside folders in there too when searching for a file" }
        SettingsToggle { key: "MoveModsFromDownloadsDir"; label: "Move blocked mods instead of copying them" }
        SettingsText { key: "JavaDir"; label: "Automatic Java downloads"; help: "Where downloaded Java versions are kept. Don't point this at your system Java."; browse: "folder"; browseTitle: "Java folder" }
    }

    SettingsHead { text: "Mods and modpacks" }
    Panel {
        Layout.fillWidth: true
        SettingsToggle { first: true; id: meta; key: "ModMetadataDisabled"; invert: true; label: "Keep track of mod metadata"; help: "Stores version info from Modrinth and CurseForge so mods can be updated" }
        Text {
            visible: !meta.checked
            width: parent.width; leftPadding: 16; rightPadding: 16; bottomPadding: 12
            text: "Without metadata, mods can't be updated and dependencies can't be installed."
            color: "#f5c211"; font.family: theme.ui; font.pixelSize: 12; wrapMode: Text.WordWrap
        }
        SettingsToggle { key: "ModDependenciesDisabled"; invert: true; label: "Install dependencies automatically"; help: "Detects, installs and updates the mods a mod needs" }
        SettingsToggle { key: "ShowModIncompat"; label: "Show mod incompatibilities (experimental)"; help: "Flags mods that aren't marked as compatible with the instance's Minecraft version" }
        SettingsToggle { key: "SkipModpackUpdatePrompt"; invert: true; label: "Offer to update an existing instance"; help: "When installing a modpack you already have, suggest updating it instead" }
    }

    SettingsHead { text: "Console" }
    Panel {
        Layout.fillWidth: true
        SettingsNumber { first: true; key: "ConsoleMaxLines"; label: "Line limit"; from: 10000; to: 1000000; step: 10000; suffix: "lines" }
        SettingsToggle { key: "ConsoleOverflowStop"; label: "Stop logging when the limit is reached" }
    }

    SettingsHead { text: "Network" }
    Panel {
        Layout.fillWidth: true
        SettingsNumber { first: true; key: "NumberOfConcurrentTasks"; label: "Concurrent tasks"; from: 1; to: 99 }
        SettingsNumber { key: "NumberOfConcurrentDownloads"; label: "Concurrent downloads"; from: 1; to: 99 }
        SettingsNumber { key: "NumberOfManualRetries"; label: "Retry limit"; from: 0; to: 99 }
        SettingsNumber { key: "RequestTimeout"; label: "HTTP timeout"; help: "Seconds to wait before giving up on a request"; from: 1; to: 999; suffix: "s" }
    }

    SettingsHead { visible: orbitalSettings.updaterAvailable; text: "Updates" }
    Panel {
        visible: orbitalSettings.updaterAvailable
        Layout.fillWidth: true
        SettingsToggle { first: true; key: "updater.auto"; label: "Check for updates automatically" }
        SettingsNumber { key: "updater.hours"; label: "Check every"; from: 0; to: 168; suffix: "hours" }
    }
    Item { Layout.preferredHeight: 10 }
}
