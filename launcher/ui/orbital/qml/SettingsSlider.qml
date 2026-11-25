import QtQuick
import QtQuick.Controls.Basic as C

// Accent slider, Left/Right to adjust.
C.Slider {
    id: sl
    implicitWidth: 260
    opacity: enabled ? 1 : 0.45
    background: Rectangle {
        x: sl.leftPadding; y: sl.topPadding + sl.availableHeight / 2 - 2
        width: sl.availableWidth; height: 4; radius: 2; color: Qt.rgba(1, 1, 1, 0.14)
        Rectangle { width: sl.visualPosition * parent.width; height: 4; radius: 2; color: sl.enabled ? theme.accent : theme.ink3 }
    }
    handle: Rectangle {
        x: sl.leftPadding + sl.visualPosition * (sl.availableWidth - width); y: sl.topPadding + sl.availableHeight / 2 - 9
        width: 18; height: 18; radius: 9; color: "white"
        border.width: sl.activeFocus ? 3 : 0; border.color: theme.accent
    }
}
