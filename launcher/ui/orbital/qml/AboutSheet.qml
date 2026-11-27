import QtQuick
import QtQuick.Layouts

// About the launcher: version, build, credits and license (replaces the classic About window).
SheetFrame {
    id: ab
    title: "About " + info.name
    subtitle: info.version || ""
    cardWidth: 680
    bodyHeight: 460
    property var info: ({})
    property string tab: "credits"

    function show() {
        info = dialogsApi.aboutInfo(); tab = "credits"; open = true
        tabs.forceActiveFocus()
    }

    ColumnLayout {
        anchors.fill: parent; spacing: 10
        Flow {
            Layout.fillWidth: true; spacing: 8
            Chip { visible: !!ab.info.platform; text: ab.info.platform || "" }
            Chip { visible: !!ab.info.channel; text: ab.info.channel || "" }
            Chip { visible: !!ab.info.commit; text: "Commit " + (ab.info.commit || "").slice(0, 10) }
            Chip { visible: !!ab.info.buildDate; text: ab.info.buildDate || "" }
        }
        Seg { id: tabs; options: [["credits", "Credits"], ["license", "License"]]; value: ab.tab; onPicked: (v) => { ab.tab = v; flick.contentY = 0 } }
        Flickable {
            id: flick
            Layout.fillWidth: true; Layout.fillHeight: true
            contentHeight: txt.implicitHeight + 10
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Text {
                id: txt
                width: flick.width - 12
                text: ab.tab === "credits" ? (ab.info.credits || "") : (ab.info.license || "")
                textFormat: Text.RichText
                wrapMode: Text.WordWrap
                color: theme.ink2; linkColor: theme.accent
                font.family: theme.ui; font.pixelSize: 13
                onLinkActivated: (l) => bridge.openUrl(l)
            }
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_Down) { contentY = Math.min(Math.max(0, contentHeight - height), contentY + 60); e.accepted = true }
                else if (e.key === Qt.Key_Up) { contentY = Math.max(0, contentY - 60); e.accepted = true }
            }
        }
    }
    footer: [
        Text { Layout.fillWidth: true; text: ab.info.copyright || ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 11; elide: Text.ElideRight },
        Btn { small: true; icon: "link"; text: "Source"; visible: !!ab.info.url; onClicked: bridge.openUrl(ab.info.url) },
        Btn { small: true; kind: "play"; text: "Close"; onClicked: ab.close() }
    ]
}
