import QtQuick
import QtQuick.Layouts

// The hub's Servers tab: this instance's server list with live status.
ColumnLayout {
    id: p
    property string instId: ""
    function takeFocus() { sl.takeFocus() }
    ServerList {
        id: sl
        Layout.fillWidth: true
        scope: p.instId
        embedded: true
    }
}
