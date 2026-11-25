import QtQuick

// Short-lived messages, bottom-center.
Item {
    id: ts
    anchors.fill: parent
    z: 50
    ListModel { id: msgs }
    function push(text, error) {
        msgs.append({ text: text, error: !!error, born: Date.now() })
        if (msgs.count > 3) msgs.remove(0)
    }
    Timer { interval: 500; running: msgs.count > 0; repeat: true; onTriggered: { const now = Date.now(); for (let i = msgs.count - 1; i >= 0; i--) if (now - msgs.get(i).born > (msgs.get(i).error ? 6000 : 3200)) msgs.remove(i) } }
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 62
        spacing: 8
        move: Transition { NumberAnimation { properties: "y"; duration: theme.durFast } }
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: theme.durFast } }
        Repeater {
            model: msgs
            delegate: Rectangle {
                required property string text
                required property bool error
                anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
                width: Math.min(ts.width - 64, tl.implicitWidth + 44)
                height: tl.implicitHeight + 20
                radius: height / 2 > 22 ? 14 : height / 2
                color: theme.glassHi
                border.color: error ? theme.tint(theme.danger, 0.6) : theme.line
                Row {
                    anchors.centerIn: parent
                    spacing: 8
                    Icon { name: error ? "info" : "check"; size: 16; color: error ? theme.danger : theme.ok; anchors.verticalCenter: parent.verticalCenter }
                    Text { id: tl; text: parent.parent.text; color: theme.ink; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap; width: Math.min(implicitWidth, ts.width - 120) }
                }
            }
        }
    }
}
