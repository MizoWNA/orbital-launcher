import QtQuick
import QtQuick.Layouts

// Classic "Accounts" page: list, default, add Microsoft / Ely.by / offline, refresh, skins, order, remove.
ColumnLayout {
    id: p
    spacing: 14
    property int rev: 0
    readonly property var list: { rev; bridge.accounts; return orbitalSettings.accountList() }
    readonly property bool hasDefault: { for (const a of list) if (a.isDefault) return true; return false }
    Connections { target: bridge; function onAccountsChanged() { p.rev++ } }
    Connections { target: orbitalSettings; function onChanged() { p.rev++ } }

    // 3D preview of the default (or first) account's skin
    Panel {
        id: pv
        Layout.fillWidth: true
        readonly property int pi: { for (const a of p.list) if (a.isDefault) return a.index; return p.list.length ? p.list[0].index : -1 }
        readonly property var inf: { skinsApi.rev; p.rev; return pi >= 0 ? skinsApi.info(pi) : ({}) }
        visible: p.list.length > 0
        Item {
            width: parent.width; height: 230
            SkinViewer {
                id: prev
                x: 16; y: 8; width: 130; height: 214
                skin: pv.inf.skinUrl || ""
                cape: pv.inf.capeUrl || ""
                slim: !!pv.inf.slim
                spinOnHover: true
            }
            Column {
                x: 170; anchors.verticalCenter: parent.verticalCenter; spacing: 8; width: parent.width - 190
                Text { text: pv.inf.name || ""; color: theme.ink; font.family: theme.display; font.pixelSize: 20 }
                Text { width: parent.width; wrapMode: Text.WordWrap; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13
                    text: pv.inf.note || (pv.inf.isDefault ? "No skin set yet: the game shows a default player." : "Drag the player to turn it.") }
                Btn { small: true; icon: "image"; text: "Skins"; onClicked: app.openSheet("skins", "", String(pv.pi)) }
            }
        }
    }

    Panel {
        Layout.fillWidth: true
        SettingRow {
            first: true; label: "Add an account"; help: "Sign in opens in a separate window"
            Row {
                spacing: 8
                Btn { small: true; visible: orbitalSettings.msaAvailable; icon: "plus"; text: "Microsoft"; onClicked: orbitalSettings.addMicrosoft() }
                Btn { small: true; icon: "plus"; text: "Ely.by"; onClicked: orbitalSettings.addEly() }
                Btn { small: true; icon: "plus"; text: "Offline"; onClicked: orbitalSettings.addOffline() }
            }
        }
    }

    SettingsHead { text: "Accounts" }
    Panel {
        Layout.fillWidth: true
        Item {
            visible: p.list.length === 0; width: parent.width; height: visible ? 64 : 0
            Text { x: 16; anchors.verticalCenter: parent.verticalCenter; text: "No accounts yet"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
        }
        Repeater {
            model: p.list
            delegate: Item {
                id: ar
                required property var modelData
                required property int index
                width: parent.width; height: 84
                Rectangle { visible: ar.index > 0; width: parent.width; height: 1; color: theme.line }
                Row {
                    x: 16; anchors.top: parent.top; anchors.topMargin: 12; spacing: 12
                    Avatar { account: ar.modelData; size: 44; ring: ar.modelData.isDefault; anchors.verticalCenter: undefined }
                    Column {
                        spacing: 4; width: ar.width - 16 * 2 - 44 - 12
                        Row {
                            spacing: 8
                            Text { text: ar.modelData.name; color: theme.ink; font.family: theme.ui; font.pixelSize: 15; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                            Chip { visible: ar.modelData.isDefault; text: "Default"; tone: "acc"; anchors.verticalCenter: parent.verticalCenter }
                            Chip { text: ar.modelData.kind; anchors.verticalCenter: parent.verticalCenter }
                            Chip { visible: ar.modelData.state.length > 0; text: ar.modelData.state; tone: ar.modelData.bad ? "warn" : ""; anchors.verticalCenter: parent.verticalCenter }
                        }
                        Flow {
                            width: parent.width; spacing: 6
                            Btn { small: true; text: "Make default"; visible: !ar.modelData.isDefault; onClicked: orbitalSettings.setDefaultAccount(ar.modelData.index) }
                            Btn { small: true; icon: "refresh"; text: "Refresh"; busy: ar.modelData.busy; onClicked: orbitalSettings.refreshAccount(ar.modelData.index) }
                            Btn { small: true; icon: "image"; text: "Skins"; onClicked: orbitalSettings.manageSkins(ar.modelData.index) }
                            Btn { small: true; icon: "up"; text: "Up"; visible: ar.index > 0; onClicked: orbitalSettings.moveAccount(ar.modelData.index, -1) }
                            Btn { small: true; icon: "down"; text: "Down"; visible: ar.index < p.list.length - 1; onClicked: orbitalSettings.moveAccount(ar.modelData.index, 1) }
                            Btn { small: true; kind: "danger"; icon: "trash"; text: "Remove"
                                onClicked: app.confirm("Remove " + ar.modelData.name + "?", "The account is signed out of this launcher.", "Remove", true, () => orbitalSettings.removeAccount(ar.modelData.index)) }
                        }
                    }
                }
            }
        }
    }
    Panel {
        visible: p.hasDefault
        Layout.fillWidth: true
        SettingRow { first: true; label: "No default account"; help: "Ask which account to use every time you play"
            Btn { small: true; text: "Clear default"; onClicked: orbitalSettings.setDefaultAccount(-1) } }
    }
    Item { Layout.preferredHeight: 10 }
}
