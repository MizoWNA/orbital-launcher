import QtQuick

// Controller text entry: D-pad moves over the keys, A/Enter types, B/Esc cancels. Opened by a Field when a pad is in use.
FocusScope {
    id: kb
    property bool open: false
    property var target: null
    property string buf: ""
    property bool shift: false
    property bool symbols: false
    property int row: 1
    property int col: 0
    property Item prevFocus: null

    anchors.fill: parent
    z: 200
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: theme.durFast } }

    readonly property var letters: [
        ["1","2","3","4","5","6","7","8","9","0"],
        ["q","w","e","r","t","y","u","i","o","p"],
        ["a","s","d","f","g","h","j","k","l","-"],
        ["z","x","c","v","b","n","m",".","_","@"]
    ]
    readonly property var syms: [
        ["!","@","#","$","%","^","&","*","(",")"],
        ["[","]","{","}","<",">","=","+","~","`"],
        [":",";","'","\"","\\","|","/","?",",","-"],
        ["_",".","/","\\","%","&","#","@","!","?"]
    ]
    readonly property var lastKeys: ["shift", "sym", "space", "bksp", "cancel", "done"]
    readonly property var keyRows: symbols ? syms : letters
    readonly property int bottomRow: 4
    function keyAt(r, c) { return r === bottomRow ? lastKeys[c] : keyRows[r][c] }
    function cols(r) { return r === bottomRow ? lastKeys.length : 10 }
    function label(k) {
        if (k === "shift") return "Shift"; if (k === "sym") return symbols ? "ABC" : "#+="
        if (k === "space") return "Space"; if (k === "bksp") return "Delete"
        if (k === "cancel") return "Cancel"; if (k === "done") return "Done"
        return shift && !symbols ? k.toUpperCase() : k
    }

    function show(field) {
        if (!field) return
        const w = kb.Window.window
        prevFocus = w ? w.activeFocusItem : null
        target = field; buf = field.text; shift = false; symbols = false; row = 1; col = 0
        open = true
        forceActiveFocus()
    }
    function finish(ok) {
        if (!open) return
        open = false
        const t = target
        target = null
        if (t && ok) { t.text = buf; t.edited(); }
        const back = prevFocus && prevFocus.visible ? prevFocus : t
        if (back) back.forceActiveFocus()
        if (t && ok) t.accepted()
    }
    function press(k) {
        if (k === "shift") shift = !shift
        else if (k === "sym") symbols = !symbols
        else if (k === "space") buf += " "
        else if (k === "bksp") buf = buf.slice(0, -1)
        else if (k === "cancel") finish(false)
        else if (k === "done") finish(true)
        else { buf += shift && !symbols ? k.toUpperCase() : k; if (shift) shift = false }
    }
    function move(dr, dc) {
        let r = row + dr, c = col + dc
        if (r < 0) r = 0
        if (r > bottomRow) r = bottomRow
        if (dr !== 0 && r !== row) {
            // keep roughly the same screen position between the 10-key rows and the 6-key bottom row
            if (r === bottomRow) c = Math.min(lastKeys.length - 1, Math.floor(col * lastKeys.length / 10))
            else if (row === bottomRow) c = Math.min(9, Math.round((col + 0.5) * 10 / lastKeys.length - 0.5))
        }
        const n = cols(r)
        if (c < 0) c = n - 1
        if (c >= n) c = 0
        row = r; col = c
    }
    Keys.onPressed: (e) => {
        if (!open) return
        if (e.key === Qt.Key_Left) move(0, -1)
        else if (e.key === Qt.Key_Right) move(0, 1)
        else if (e.key === Qt.Key_Up) move(-1, 0)
        else if (e.key === Qt.Key_Down) move(1, 0)
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) press(keyAt(row, col))
        else if (e.key === Qt.Key_Escape) finish(false)
        else if (e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete) press("bksp")
        else if (e.text.length === 1 && e.text >= " ") buf += e.text      // a real keyboard still types
        else return
        e.accepted = true
    }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.55); MouseArea { anchors.fill: parent; onClicked: kb.finish(false) } }
    Rectangle {
        id: card
        width: Math.min(760, parent.width - 32)
        height: col1.implicitHeight + 36
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 24
        radius: 20; color: theme.glassHi; border.color: theme.line
        MouseArea { anchors.fill: parent }
        Column {
            id: col1
            anchors.fill: parent; anchors.margins: 18
            spacing: 8
            Rectangle {
                width: parent.width; height: 44; radius: 12
                color: Qt.rgba(1, 1, 1, 0.08); border.color: theme.accent; border.width: 2
                Text {
                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                    verticalAlignment: Text.AlignVCenter; elide: Text.ElideLeft
                    text: kb.buf + "|"
                    color: theme.ink; font.family: theme.ui; font.pixelSize: 17
                }
            }
            Repeater {
                model: 5
                delegate: Row {
                    id: rw
                    required property int index
                    spacing: 6
                    anchors.horizontalCenter: parent.horizontalCenter
                    Repeater {
                        model: kb.cols(rw.index)
                        delegate: Rectangle {
                            id: key
                            required property int index
                            readonly property string k: kb.keyAt(rw.index, index)
                            readonly property bool sel: kb.row === rw.index && kb.col === index
                            readonly property bool wide: rw.index === kb.bottomRow
                            width: wide ? (col1.width - 6 * (kb.lastKeys.length - 1)) * (k === "space" ? 0.34 : 0.132) : (col1.width - 54) / 10
                            height: 42; radius: 10
                            color: sel ? theme.accent : (k === "done" ? theme.tint(theme.accent, 0.35) : (k === "shift" && kb.shift) || (k === "sym" && kb.symbols) ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.1))
                            Text { anchors.centerIn: parent; text: kb.label(key.k); color: key.sel ? "white" : theme.ink; font.family: theme.ui; font.pixelSize: key.wide ? 13 : 16 }
                            MouseArea { anchors.fill: parent; onClicked: { kb.row = rw.index; kb.col = key.index; kb.press(key.k) } }
                        }
                    }
                }
            }
        }
    }
}
