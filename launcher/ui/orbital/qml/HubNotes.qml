import QtQuick
import QtQuick.Layouts

// Free-form notes for the instance, saved as you type.
ColumnLayout {
    id: p
    property string instId: ""
    spacing: 12
    property bool loaded: false
    function takeFocus() { notes.forceActiveFocus() }
    function load() { loaded = false; notes.text = instId ? bridge.notes(instId) : ""; loaded = true }
    onInstIdChanged: load()
    Component.onCompleted: load()
    Component.onDestruction: if (saveNotes.running) { saveNotes.stop(); bridge.setNotes(instId, notes.text) }

    Text { text: "Seeds, coordinates, server passwords, modpack to-dos. Saved automatically."; color: theme.ink3; font.family: theme.ui; font.pixelSize: 13 }
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(300, Math.min(560, app.height - 330))
        radius: 14; color: theme.glass; border.color: notes.activeFocus ? theme.accent : theme.line; border.width: notes.activeFocus ? 2 : 1
        Flickable {
            id: nf
            anchors.fill: parent; anchors.margins: 14
            contentHeight: notes.contentHeight + 4
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            TextEdit {
                id: notes
                width: nf.width
                height: Math.max(nf.height, contentHeight)
                color: theme.ink; font.family: theme.ui; font.pixelSize: 14; wrapMode: TextEdit.Wrap; selectByMouse: true
                selectionColor: theme.tint(theme.accent, 0.5)
                onTextChanged: if (p.loaded) saveNotes.restart()
                onCursorRectangleChanged: { const r = cursorRectangle; if (r.y < nf.contentY) nf.contentY = r.y; else if (r.y + r.height > nf.contentY + nf.height) nf.contentY = r.y + r.height - nf.height }
                Timer { id: saveNotes; interval: 500; onTriggered: bridge.setNotes(p.instId, notes.text) }
                Text { visible: !notes.text && !notes.activeFocus; text: "Start typing…"; color: theme.ink3; font: notes.font }
                Keys.onEscapePressed: (e) => { saveNotes.stop(); bridge.setNotes(p.instId, notes.text); notes.focus = false; e.accepted = false }
            }
        }
    }
    Text { Layout.fillWidth: true; text: "Esc leaves the editor."; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12 }
}
