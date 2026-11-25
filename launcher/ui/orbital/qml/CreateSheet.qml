import QtQuick
import QtQuick.Layouts

// Modal "name it, group it, give it an icon" step used before installing a pack or importing a file.
FocusScope {
    id: sh
    property bool open: false
    property string title: "New instance"
    property string subtitle: ""
    property string okText: "Create"
    property string suggested: ""
    property string autoLabel: "Auto"
    property var cb: null
    anchors.fill: parent
    z: 80
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: theme.durFast } }

    function show(t, sub, ok, name, f) {
        title = t; subtitle = sub || ""; okText = ok || "Create"; suggested = name || ""; cb = f
        form.setName(suggested); form.icon = ""; form.newGroup = false; form.group = catalog.sources.lastGroup
        open = true
        form.focusName()
    }
    function accept() {
        const f = cb
        const g = form.groupValue
        open = false; cb = null
        catalog.sources.rememberGroup(g)
        if (f) f(form.name.trim() || suggested, g, form.icon)
    }
    function reject() { open = false; cb = null }
    onOpenChanged: if (!open) app.goTab(app.tabIndex)

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.5); MouseArea { anchors.fill: parent; onClicked: sh.reject() } }
    Rectangle {
        width: Math.min(560, parent.width - 40)
        height: Math.min(parent.height - 40, c.implicitHeight + 44)
        anchors.centerIn: parent
        radius: 20
        color: theme.glassHi
        border.color: theme.line
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            id: c
            x: 24; y: 22; width: parent.width - 48
            spacing: 14
            Text { Layout.fillWidth: true; text: sh.title; color: theme.ink; font.family: theme.display; font.pixelSize: 22; wrapMode: Text.WordWrap }
            Text { Layout.fillWidth: true; visible: sh.subtitle.length > 0; text: sh.subtitle; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13; wrapMode: Text.WordWrap }
            CreateForm { id: form; Layout.fillWidth: true; namePlaceholder: sh.suggested || "My instance"; autoLabel: sh.autoLabel; onAccepted: sh.accept() }
            RowLayout {
                Layout.fillWidth: true; Layout.topMargin: 4; spacing: 10
                Item { Layout.fillWidth: true }
                Btn { id: cancel; small: true; text: "Cancel"; onClicked: sh.reject(); KeyNavigation.right: ok }
                Btn { id: ok; small: true; kind: "play"; icon: "dl"; text: sh.okText; onClicked: sh.accept(); KeyNavigation.left: cancel }
            }
        }
    }
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Escape) { sh.reject(); e.accepted = true }
        else if (e.key === Qt.Key_Q || e.key === Qt.Key_E) e.accepted = true
    }
}
