import QtQuick
import QtQuick.Layouts

// Classic "Proxy" page.
ColumnLayout {
    id: p
    spacing: 14
    readonly property bool manual: { orbitalSettings.rev; const t = orbitalSettings.get("ProxyType"); return t === "SOCKS5" || t === "HTTP" }
    Panel {
        Layout.fillWidth: true
        SettingsChoice { first: true; key: "ProxyType"; label: "Proxy type"; options: [["None", "None"], ["Default", "System"], ["SOCKS5", "SOCKS5"], ["HTTP", "HTTP"]] }
        SettingsText { key: "ProxyAddr"; label: "Address"; mono: true; locked: !p.manual }
        SettingsNumber { key: "ProxyPort"; label: "Port"; from: 0; to: 65535; locked: !p.manual }
        SettingsText { key: "ProxyUser"; label: "Username"; locked: !p.manual }
        SettingsText { key: "ProxyPass"; label: "Password"; secret: true; locked: !p.manual; help: "Stored as plain text in the launcher's config" }
    }
    Item { Layout.preferredHeight: 10 }
}
