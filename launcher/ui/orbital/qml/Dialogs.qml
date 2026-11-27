import QtQuick
import QtQuick.Layouts

// In-app confirm / text prompt / single-choice dialogs (no native popups).
Item {
    id: dl
    anchors.fill: parent
    z: 70
    property bool open: false
    property string mode: "confirm"   // confirm | prompt | choose
    property string title: ""
    property string body: ""
    property string okText: "OK"
    property bool danger: false
    property var choices: []
    property string chosen: ""
    property var cb: null
    property var rejectCb: null
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: theme.durFast } }

    function confirm(t, b, o, d, f, g) { remember(); preempt(); rejectCb = g || null; mode = "confirm"; title = t; body = b || ""; okText = o || "OK"; danger = !!d; cb = f; open = true; (danger ? cancelBtn : okBtn).forceActiveFocus() }  // destructive: start on Cancel
    function prompt(t, l, v, o, f, g) { remember(); preempt(); rejectCb = g || null; mode = "prompt"; title = t; body = l || ""; okText = o || "OK"; danger = false; cb = f; field.text = v || ""; open = true; field.input.selectAll(); field.input.forceActiveFocus() }
    function choose(t, opts, cur, f, g, b) { remember(); preempt(); rejectCb = g || null; mode = "choose"; title = t; body = b || ""; choices = opts; chosen = cur; okText = "Move"; danger = false; cb = f; open = true
        for (let i = 0; i < opts.length; i++) if (opts[i][0] === cur) clist.currentIndex = i
        clist.forceActiveFocus() }
    property Item prevFocus: null
    function remember() { if (!open) { const w = dl.Window.window; const f = w ? w.activeFocusItem : null; prevFocus = f && f !== dl ? f : null } }
    function restore() { const b = prevFocus; prevFocus = null; if (b && b.visible && b.enabled) b.forceActiveFocus(); else app.goTab(app.tabIndex) }
    function preempt() { if (open && rejectCb) { const g = rejectCb; rejectCb = null; g() } }
    function accept() {
        rejectCb = null
        const f = cb, v = mode === "prompt" ? field.text.trim() : mode === "choose" ? choices[clist.currentIndex][0] : true
        open = false; cb = null
        restore()
        if (f) f(v)
    }
    function reject() { const g = rejectCb; rejectCb = null; open = false; cb = null; restore(); if (g) g() }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.45); MouseArea { anchors.fill: parent; onClicked: dl.reject() } }
    Rectangle {
        width: Math.min(460, parent.width - 40)
        height: c.implicitHeight + 40
        anchors.centerIn: parent
        radius: 20
        color: theme.glassHi
        border.color: theme.line
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            id: c
            x: 22; y: 20; width: parent.width - 44
            spacing: 14
            Text { Layout.fillWidth: true; text: dl.title; color: theme.ink; font.family: theme.display; font.pixelSize: 20; wrapMode: Text.WordWrap }
            Text { Layout.fillWidth: true; visible: dl.body.length > 0; text: dl.body; color: theme.ink2; font.family: theme.ui; font.pixelSize: 14; wrapMode: Text.WordWrap; lineHeight: 1.3 }
            Field { id: field; Layout.fillWidth: true; visible: dl.mode === "prompt"; onAccepted: dl.accept()
                Keys.onEscapePressed: (e) => { dl.reject(); e.accepted = true } }
            ListView {
                id: clist
                visible: dl.mode === "choose"
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(300, contentHeight)
                clip: true
                model: dl.choices
                keyNavigationEnabled: true
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: clist.width; height: 40; radius: 10
                    color: clist.currentIndex === index ? theme.tint(theme.accent, 0.22) : cm.containsMouse ? theme.hover : "transparent"
                    Text { anchors.verticalCenter: parent.verticalCenter; x: 12; text: modelData[1]; color: theme.ink; font.family: theme.ui; font.pixelSize: 14 }
                    Icon { visible: modelData[0] === dl.chosen; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; name: "check"; size: 16; color: theme.ok }
                    MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { clist.currentIndex = index; dl.accept() } }
                }
                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { dl.accept(); e.accepted = true }
                    else if (e.key === Qt.Key_Escape) { dl.reject(); e.accepted = true }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 10
                Item { Layout.fillWidth: true }
                Btn { id: cancelBtn; small: true; text: "Cancel"; onClicked: dl.reject(); KeyNavigation.right: okBtn; Keys.onEscapePressed: dl.reject() }
                Btn { id: okBtn; small: true; visible: dl.mode !== "choose"; kind: dl.danger ? "danger" : "play"; text: dl.okText; onClicked: dl.accept(); KeyNavigation.left: cancelBtn; Keys.onEscapePressed: dl.reject() }
            }
        }
    }
}
