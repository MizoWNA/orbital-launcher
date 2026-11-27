import QtQuick
import QtQuick.Layouts

// Launcher news (replaces the classic news window): a list on the left, the article on the right.
SheetFrame {
    id: ns
    title: "News"
    cardWidth: 760
    bodyHeight: 440
    property var items: bridge.news
    property int sel: 0

    function show() { items = bridge.news; sel = 0; open = true; list.forceActiveFocus() }
    Connections { target: bridge; function onNewsChanged() { ns.items = bridge.news } }

    Text { anchors.centerIn: parent; visible: ns.items.length === 0; text: "No news right now."; color: theme.ink3; font.family: theme.ui; font.pixelSize: 14 }
    RowLayout {
        anchors.fill: parent; spacing: 14
        visible: ns.items.length > 0
        ListView {
            id: list
            Layout.preferredWidth: 230; Layout.fillHeight: true
            clip: true; model: ns.items; currentIndex: ns.sel
            keyNavigationEnabled: true
            boundsBehavior: Flickable.StopAtBounds
            onCurrentIndexChanged: { ns.sel = currentIndex; art.contentY = 0 }
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: list.width; height: 48; radius: 10
                color: list.currentIndex === index ? theme.tint(theme.accent, 0.22) : nm.containsMouse ? theme.hover : "transparent"
                Text { anchors.fill: parent; anchors.margins: 10; verticalAlignment: Text.AlignVCenter; text: modelData.title; color: theme.ink; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                MouseArea { id: nm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: list.currentIndex = index }
            }
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_Right) { art.forceActiveFocus(); e.accepted = true }
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (ns.items[ns.sel]) bridge.openUrl(ns.items[ns.sel].link); e.accepted = true }
            }
        }
        Flickable {
            id: art
            Layout.fillWidth: true; Layout.fillHeight: true
            contentHeight: body.implicitHeight + 10
            clip: true; boundsBehavior: Flickable.StopAtBounds
            Text {
                id: body
                width: art.width - 12
                text: ns.items[ns.sel] ? "<h3>" + ns.items[ns.sel].title + "</h3>" + ns.items[ns.sel].content : ""
                textFormat: Text.RichText; wrapMode: Text.WordWrap
                color: theme.ink2; linkColor: theme.accent
                font.family: theme.ui; font.pixelSize: 13
                onLinkActivated: (l) => bridge.openUrl(l)
            }
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_Down) { contentY = Math.min(Math.max(0, contentHeight - height), contentY + 60); e.accepted = true }
                else if (e.key === Qt.Key_Up) { contentY = Math.max(0, contentY - 60); e.accepted = true }
                else if (e.key === Qt.Key_Left) { list.forceActiveFocus(); e.accepted = true }
            }
        }
    }
    footer: [
        Item { Layout.fillWidth: true },
        Btn { small: true; icon: "refresh"; text: "Reload"; onClicked: bridge.reloadNews() },
        Btn { small: true; icon: "link"; visible: !!ns.items[ns.sel] && !!ns.items[ns.sel].link; text: "Open article"; onClicked: bridge.openUrl(ns.items[ns.sel].link) },
        Btn { small: true; kind: "play"; text: "Close"; onClicked: ns.close() }
    ]
}
