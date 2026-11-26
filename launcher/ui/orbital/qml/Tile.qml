import QtQuick
import QtQuick.Effects

// One tile in the Library row: an instance, a collapsed group (2x2 collage) or "+ New".
Item {
    id: t
    property var item: null
    property bool focused: false
    property bool rowActive: true
    signal clicked()
    signal rightClicked()
    signal doubleClicked()

    readonly property real s: focused ? theme.tileFocus : theme.tile
    readonly property bool isAll: !!item && !!item.all
    width: isAll ? Math.round(s * 0.58) : s; height: s
    Behavior on width { NumberAnimation { duration: theme.dur; easing.type: Easing.OutCubic } }
    Behavior on height { NumberAnimation { duration: theme.dur; easing.type: Easing.OutCubic } }
    readonly property var inst: item && item.type === "inst" ? item.inst : null

    // The tile is drawn once at full (focused) size and scaled by the GPU. Resizing the layer-backed content every
    // animation frame (mask + shadow re-rendered at a new size each time) was what made scrolling jitter.
    Item {
        id: box
        width: t.isAll ? Math.round(theme.tileFocus * 0.58) : theme.tileFocus; height: theme.tileFocus
        scale: t.height / theme.tileFocus
        transformOrigin: Item.TopLeft

        // drop shadow
        RectangularShadow {
            anchors.fill: body
            radius: theme.radius
            blur: t.focused ? 48 : 26
            offset.y: t.focused ? 22 : 10
            color: Qt.rgba(0, 0, 0, t.focused ? 0.55 : 0.38)
        }

        Item {
            id: body
            anchors.fill: parent
            layer.enabled: true
            layer.smooth: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: mask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }

            Rectangle { anchors.fill: parent; color: t.item && t.item.type === "inst" ? "#141924" : "transparent" }

            // instance art: the pack's logo / cover when it has one, else generated art + name
            readonly property bool hasCover: !!t.inst && !!t.inst.cover && cover.status === Image.Ready
            Art {
                anchors.fill: parent
                visible: !!t.inst && !body.hasCover
                inst: t.inst
                cols: 32
            }
            Image {
                // a built-in icon the user picked (not a pack logo): small, centred over the art
                visible: !!t.inst && !body.hasCover && !!t.inst.iconUrl && t.inst.iconKey !== "default"
                source: visible ? t.inst.iconUrl : ""
                width: parent.width * 0.36; height: width
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -parent.height * 0.1
                sourceSize: Qt.size(128, 128)
                smooth: false
            }
            Image {
                id: cover
                anchors.fill: parent
                visible: body.hasCover
                source: t.inst && t.inst.cover ? t.inst.cover : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                mipmap: true
                sourceSize: Qt.size(256, 256)
            }
            Rectangle {
                visible: !!t.inst && !body.hasCover
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                height: nameText.implicitHeight + 41
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0) }
                    GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.72) }
                }
            }
            Text {
                id: nameText
                visible: !!t.inst && !body.hasCover
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.margins: 11
                text: t.inst ? t.inst.name : ""
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                elide: Text.ElideRight
                color: "white"
                readonly property string look: t.inst ? (t.inst.loader === "Vanilla" ? "pixel" : t.inst.managed ? "bold" : "thin") : "bold"
                font.family: look === "pixel" ? theme.pixel : theme.display
                font.pixelSize: look === "pixel" ? 12 : look === "bold" ? 15 : 11
                font.weight: look === "thin" ? Font.Light : Font.Bold
                font.letterSpacing: look === "thin" ? 2 : 0
                font.capitalization: look === "bold" ? Font.MixedCase : Font.AllUppercase
                lineHeight: 1.08
            }

            // group collage
            Rectangle {
                visible: t.item && t.item.type === "group" && !t.isAll
                anchors.fill: parent
                color: Qt.rgba(1, 1, 1, 0.1)
                Grid {
                    anchors.fill: parent
                    anchors.margins: 7
                    columns: 2; spacing: 6
                    Repeater {
                        model: 4
                        delegate: Item {
                            required property int index
                            readonly property var list: t.item && t.item.list ? t.item.list : []
                            readonly property bool more: index === 3 && list.length > 4
                            width: (parent.width - 6) / 2; height: (parent.height - 6) / 2
                            layer.enabled: true
                            layer.effect: MultiEffect { maskEnabled: true; maskSource: cellMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                            Rectangle { id: cellMask; anchors.fill: parent; radius: 8; visible: false; layer.enabled: true }
                            Art { anchors.fill: parent; visible: !parent.more && !!parent.list[index] && cellCover.status !== Image.Ready; inst: parent.list[index] || null; cols: 16 }
                            Image {
                                id: cellCover
                                anchors.fill: parent
                                visible: !parent.more && status === Image.Ready
                                source: !parent.more && parent.list[index] && parent.list[index].cover ? parent.list[index].cover : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true; mipmap: true
                                sourceSize: Qt.size(128, 128)
                            }
                            Rectangle {
                                anchors.fill: parent; visible: parent.more; color: Qt.rgba(1, 1, 1, 0.12)
                                Text { anchors.centerIn: parent; text: "+" + (parent.parent.list.length - 3); color: theme.ink; font.family: theme.display; font.pixelSize: 16; font.weight: Font.DemiBold }
                            }
                        }
                    }
                }
            }

            // "All": compact tile at the end of the home row, opens every instance
            Rectangle {
                visible: t.isAll
                anchors.fill: parent
                color: Qt.rgba(1, 1, 1, t.focused ? 0.12 : 0.07)
                Column {
                    anchors.centerIn: parent
                    spacing: 6
                    Icon { name: "group"; size: 26; color: theme.ink; anchors.horizontalCenter: parent.horizontalCenter }
                    Text { text: "All"; color: theme.ink; font.family: theme.display; font.pixelSize: 16; font.weight: Font.DemiBold; anchors.horizontalCenter: parent.horizontalCenter }
                    Text { text: t.item && t.item.list ? t.item.list.length : ""; color: theme.ink3; font.family: theme.ui; font.pixelSize: 12; anchors.horizontalCenter: parent.horizontalCenter }
                }
            }

            // new tile
            Rectangle {
                visible: t.item && t.item.type === "new"
                anchors.fill: parent
                color: Qt.rgba(1, 1, 1, 0.05)
                border.width: 1.5
                border.color: Qt.rgba(1, 1, 1, 0.32)
                radius: theme.radius
                Column {
                    anchors.centerIn: parent
                    spacing: 6
                    Icon { name: "plus"; size: 30; color: theme.ink2; anchors.horizontalCenter: parent.horizontalCenter }
                    Text { text: "New"; color: theme.ink2; font.family: theme.ui; font.pixelSize: 13; font.weight: Font.Medium; anchors.horizontalCenter: parent.horizontalCenter; visible: t.focused }
                }
            }

            // badges
            Rectangle {
                visible: !!t.inst && !!app.updates[t.inst.id] && app.updates[t.inst.id].available
                x: 9; y: 9; width: 24; height: 24; radius: 12
                color: theme.accent
                Icon { anchors.centerIn: parent; name: "arrowup"; size: 14; color: "white" }
            }
            Rectangle {
                visible: !!t.inst && t.inst.pinned && !(app.updates[t.inst.id] && app.updates[t.inst.id].available)
                x: 9; y: 9; width: 22; height: 22; radius: 11
                color: Qt.rgba(0, 0, 0, 0.45)
                Icon { anchors.centerIn: parent; name: "pin"; size: 12; color: "white" }
            }
        }
        Rectangle { id: mask; anchors.fill: parent; radius: theme.radius; visible: false; layer.enabled: true }

        // running indicator
        Rectangle {
            id: liveDot
            visible: !!t.inst && t.inst.running
            x: parent.width - 20; y: 10; width: 10; height: 10; radius: 5
            color: theme.ok
            border.width: 3; border.color: Qt.rgba(0, 0, 0, 0.35)
            SequentialAnimation on opacity { running: theme.motion && liveDot.visible; loops: Animation.Infinite; NumberAnimation { to: 0.5; duration: 900 } NumberAnimation { to: 1; duration: 900 } }
        }

        // focus ring
        Rectangle {
            anchors.fill: parent
            anchors.margins: -7
            radius: theme.radius + 7
            color: "transparent"
            border.width: 3
            border.color: t.rowActive ? theme.accent : Qt.rgba(1, 1, 1, 0.38)
            opacity: t.focused ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: theme.durFast } }
        }

    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (m) => { if (m.button === Qt.RightButton) t.rightClicked(); else t.clicked() }
        onDoubleClicked: (m) => { if (m.button === Qt.LeftButton) t.doubleClicked() }
    }
}
