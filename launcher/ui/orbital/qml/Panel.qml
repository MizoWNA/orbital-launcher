import QtQuick

// Glass list container with hairline separators handled by children.
Rectangle {
    default property alias content: col.data
    property alias spacing: col.spacing
    implicitHeight: col.implicitHeight
    radius: 14
    color: theme.glass
    border.color: theme.line
    clip: true
    Column { id: col; width: parent.width }
}
