import QtQuick

// Number control: Left/Right (or the buttons) step it, Enter or a click types a value.
FocusScope {
    id: st
    property int value: 0
    property int from: 0
    property int to: 100
    property int step: 1
    property string suffix: ""
    signal moved(int value)
    implicitWidth: 168; implicitHeight: 34
    activeFocusOnTab: true
    opacity: enabled ? 1 : 0.45
    function nudge(n) { set(value + n * step) }
    function set(v) { v = Math.max(from, Math.min(to, Math.round(v))); if (v !== value) moved(v) }
    function edit() { input.text = "" + value; input.forceActiveFocus(); input.selectAll() }
    function done(commit) { if (commit) { const v = parseInt(input.text); if (!isNaN(v)) set(v) } st.forceActiveFocus() }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.08)
        border.width: st.activeFocus ? 2 : 1
        border.color: st.activeFocus ? theme.accent : theme.line
    }
    component Step: Item {
        property string sign: ""
        signal hit()
        width: 34; height: parent.height
        Text { anchors.centerIn: parent; text: parent.sign; color: ma.containsMouse ? theme.ink : theme.ink2; font.family: theme.ui; font.pixelSize: 18 }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.hit() }
    }
    Step { id: minus; sign: "−"; onHit: { st.forceActiveFocus(); st.nudge(-1) } }
    Step { id: plus; x: parent.width - width; sign: "+"; onHit: { st.forceActiveFocus(); st.nudge(1) } }
    Item {
        anchors.left: minus.right; anchors.right: plus.left; height: parent.height
        Text {
            visible: !input.activeFocus
            anchors.centerIn: parent
            text: st.value + (st.suffix ? " " + st.suffix : "")
            color: theme.ink; font.family: theme.ui; font.pixelSize: 13; font.weight: Font.Medium
        }
        TextInput {
            id: input
            visible: activeFocus
            anchors.fill: parent; anchors.topMargin: 8
            horizontalAlignment: TextInput.AlignHCenter
            color: theme.ink; font.family: theme.ui; font.pixelSize: 13
            selectionColor: theme.tint(theme.accent, 0.5)
            validator: IntValidator { bottom: st.from; top: st.to }
            inputMethodHints: Qt.ImhDigitsOnly
            onAccepted: st.done(true)
            Keys.onEscapePressed: (e) => { st.done(false); e.accepted = true }
        }
        MouseArea { anchors.fill: parent; enabled: !input.activeFocus; cursorShape: Qt.IBeamCursor; onClicked: st.edit() }
    }
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Right) { nudge(1); e.accepted = true }
        else if (e.key === Qt.Key_Left) { nudge(-1); e.accepted = true }
        else if (e.key === Qt.Key_PageUp) { nudge(10); e.accepted = true }
        else if (e.key === Qt.Key_PageDown) { nudge(-10); e.accepted = true }
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { edit(); e.accepted = true }
        else if (e.text.length === 1 && e.text >= "0" && e.text <= "9") { edit(); input.text = e.text; input.cursorPosition = 1; e.accepted = true }
    }
}
