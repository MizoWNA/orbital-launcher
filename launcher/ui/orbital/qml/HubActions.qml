import QtQuick

// A modal list of actions for the instance hub: call openWith(title, subtitle, [{key,label,sub,danger}], ctx, returnFocus);
// the chosen entry arrives as picked(key, ctx) after the sheet has closed.
HubSheet {
    id: ha
    property var ctx: null
    signal picked(string key, var ctx)
    ListModel { id: acts }
    function openWith(t, sub, entries, c, ret) {
        ctx = c
        acts.clear()
        entries.forEach(e => acts.append({ key: e.key, label: e.label, sub: e.sub || "", danger: !!e.danger }))
        title = t; subtitle = sub || ""
        returnFocus = ret || null
        cardMaxHeight = Math.min(600, 130 + entries.length * 50 + (sub ? 20 : 0))
        show(lv); lv.currentIndex = 0
    }
    function choose(key) { const c = ctx; close(); picked(key, c) }
    ListView {
        id: lv
        anchors.fill: parent
        model: acts
        clip: true
        keyNavigationEnabled: true
        activeFocusOnTab: true
        boundsBehavior: Flickable.StopAtBounds
        Keys.onPressed: (e) => { if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && currentIndex >= 0) { ha.choose(acts.get(currentIndex).key); e.accepted = true } }
        delegate: Rectangle {
            required property int index
            required property string key
            required property string label
            required property string sub
            required property bool danger
            width: lv.width; height: 48; radius: 10
            color: lv.currentIndex === index ? theme.tint(theme.accent, 0.22) : am.containsMouse ? theme.hover : "transparent"
            Column {
                anchors.verticalCenter: parent.verticalCenter; x: 14; width: parent.width - 28
                Text { width: parent.width; text: label; color: danger ? theme.danger : theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium; elide: Text.ElideRight }
                Text { visible: sub.length > 0; width: parent.width; text: sub; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; elide: Text.ElideRight }
            }
            MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { lv.currentIndex = index; ha.choose(key) } }
        }
    }
}
