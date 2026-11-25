import QtQuick
import QtQuick.Layouts

// Label + description on the left, a control on the right (or underneath with `stacked`, for wide controls).
Item {
    id: sr
    property string label: ""
    property string help: ""
    property bool first: false
    property bool stacked: false
    default property alias control: slot.data
    width: parent ? parent.width : 400
    implicitHeight: stacked ? txt.implicitHeight + slot.height + 36 : Math.max(56, txt.implicitHeight + 24, slot.childrenRect.height + 20)
    Rectangle { visible: !sr.first; width: parent.width; height: 1; color: theme.line }
    Column {
        id: txt
        anchors.left: parent.left; anchors.leftMargin: 16
        anchors.right: sr.stacked ? parent.right : slot.left; anchors.rightMargin: 16
        y: sr.stacked ? 14 : (parent.height - height) / 2
        spacing: 3
        Text { width: parent.width; text: sr.label; color: theme.ink; font.family: theme.ui; font.pixelSize: 14; font.weight: Font.Medium; wrapMode: Text.WordWrap }
        Text { visible: sr.help.length > 0; width: parent.width; text: sr.help; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; wrapMode: Text.WordWrap; lineHeight: 1.15 }
    }
    Item {
        id: slot
        x: sr.stacked ? 16 : parent.width - width - 16
        y: sr.stacked ? txt.y + txt.height + 10 : (parent.height - height) / 2
        width: sr.stacked ? sr.width - 32 : childrenRect.width
        height: childrenRect.height
    }
}
