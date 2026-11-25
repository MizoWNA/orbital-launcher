import QtQuick
import QtQuick.Layouts

// Servers saved in every instance, with live status and one-click join.
FocusScope {
    id: sv
    function takeFocus() { sl.takeFocus() }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 16
        spacing: 14
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text { text: "Servers"; color: theme.ink; font.family: theme.display; font.pixelSize: 26; font.weight: Font.Light }
            Text { Layout.leftMargin: 10; text: "From every instance's server list"; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; Layout.alignment: Qt.AlignBottom; Layout.bottomMargin: 5 }
        }
        ServerList {
            id: sl
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }
}
