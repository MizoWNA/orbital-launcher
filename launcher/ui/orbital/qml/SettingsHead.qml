import QtQuick
import QtQuick.Layouts

// Small caps group heading inside a settings section.
Text {
    Layout.topMargin: 6
    color: theme.ink2
    font.family: theme.ui; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.6; font.capitalization: Font.AllUppercase
}
