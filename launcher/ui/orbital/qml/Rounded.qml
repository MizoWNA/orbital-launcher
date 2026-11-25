import QtQuick
import QtQuick.Effects

// Clips its children to a rounded rectangle.
Item {
    id: r
    property real radius: 12
    default property alias content: inner.data
    Item {
        id: inner
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect { maskEnabled: true; maskSource: m; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
    }
    Rectangle { id: m; anchors.fill: parent; radius: r.radius; visible: false; layer.enabled: true }
}
