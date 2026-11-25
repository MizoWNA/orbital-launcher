import QtQuick

// Line icons from the mockup, rendered as tinted inline SVG.
Item {
    id: root
    property string name: ""
    property color color: theme.ink2
    property real size: 20
    property real stroke: 1.8
    implicitWidth: size
    implicitHeight: size

    readonly property var paths: ({
        play: '<path d="M8 5.5v13l10.5-6.5z" fill="currentColor" stroke="none"/>',
        stop: '<rect x="6.5" y="6.5" width="11" height="11" rx="2" fill="currentColor" stroke="none"/>',
        more: '<circle cx="5" cy="12" r="1.9" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.9" fill="currentColor" stroke="none"/><circle cx="19" cy="12" r="1.9" fill="currentColor" stroke="none"/>',
        plus: '<path d="M12 5v14M5 12h14"/>',
        dl: '<path d="M12 4v11M7 10l5 5 5-5M5 20h14"/>',
        search: '<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4 4"/>',
        back: '<path d="M15 6l-6 6 6 6"/>',
        fwd: '<path d="M9 6l6 6-6 6"/>',
        down: '<path d="M6 9l6 6 6-6"/>',
        upc: '<path d="M6 15l6-6 6 6"/>',
        folder: '<path d="M3.5 7.5a2 2 0 0 1 2-2h4l2 2h7a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z"/>',
        edit: '<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13 7l4 4"/>',
        image: '<rect x="3" y="5" width="18" height="14" rx="2"/><circle cx="9" cy="10" r="1.6"/><path d="M21 16l-5-5-8 8"/>',
        group: '<rect x="4" y="4" width="7" height="7" rx="1.5"/><rect x="13" y="4" width="7" height="7" rx="1.5"/><rect x="4" y="13" width="7" height="7" rx="1.5"/><rect x="13" y="13" width="7" height="7" rx="1.5"/>',
        "export": '<path d="M12 15V4M7 9l5-5 5 5M5 14v5h14v-5"/>',
        copy: '<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V5a1 1 0 0 0-1-1H5a1 1 0 0 0-1 1v10a1 1 0 0 0 1 1h3"/>',
        link: '<path d="M7 17L17 7M9 7h8v8"/>',
        trash: '<path d="M5 7h14M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/>',
        globe: '<circle cx="12" cy="12" r="8"/><path d="M4 12h16M12 4c2.5 2.5 2.5 13.5 0 16M12 4c-2.5 2.5-2.5 13.5 0 16"/>',
        up: '<circle cx="12" cy="12" r="8"/><path d="M12 16V8M8.5 11.5L12 8l3.5 3.5"/>',
        arrowup: '<path d="M12 19V6M6.5 11.5L12 6l5.5 5.5"/>',
        sort: '<path d="M7 5v14M4 16l3 3 3-3M17 19V5M14 8l3-3 3 3"/>',
        eye: '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="3"/>',
        box: '<path d="M4 7.5L12 4l8 3.5v9L12 20l-8-3.5z"/><path d="M4 7.5l8 3.5 8-3.5M12 11v9"/>',
        file: '<path d="M6 3.5h8l4 4V20.5H6z"/><path d="M14 3.5v4h4"/>',
        user: '<circle cx="12" cy="8.5" r="3.5"/><path d="M5 20c1-3.5 4-5 7-5s6 1.5 7 5"/>',
        swap: '<path d="M4 8h13l-3-3M20 16H7l3 3"/>',
        info: '<circle cx="12" cy="12" r="8.5"/><path d="M12 11v5M12 8v.01"/>',
        puzzle: '<path d="M9 4h3v2a1.5 1.5 0 0 0 3 0V4h4v5h-2a1.5 1.5 0 0 0 0 3h2v7h-5v-2a1.5 1.5 0 0 0-3 0v2H5v-5h2a1.5 1.5 0 0 0 0-3H5V4z"/>',
        gear: '<circle cx="12" cy="12" r="3"/><path d="M12 3v2.5M12 18.5V21M3 12h2.5M18.5 12H21M5.6 5.6l1.8 1.8M16.6 16.6l1.8 1.8M5.6 18.4l1.8-1.8M16.6 7.4l1.8-1.8"/>',
        server: '<rect x="4" y="4.5" width="16" height="6" rx="1.5"/><rect x="4" y="13.5" width="16" height="6" rx="1.5"/><path d="M7.5 7.5h.01M7.5 16.5h.01"/>',
        x: '<path d="M6 6l12 12M18 6L6 18"/>',
        check: '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
        refresh: '<path d="M19 12a7 7 0 1 1-2.05-4.95M19 4.5V9h-4.5"/>',
        cube: '<path d="M12 3.5l7.5 4.25v8.5L12 20.5l-7.5-4.25v-8.5z"/><path d="M4.5 7.75L12 12l7.5-4.25M12 12v8.5"/>',
        world: '<circle cx="12" cy="12" r="8"/><path d="M5 9h5l1 3-2 2v3M14 4.5l-1 3h4l2 3"/>',
        java: '<path d="M8 17c0 1.5 8 1.5 8 0M7 13.5h10v1.5a5 5 0 0 1-10 0zM17 14h1.5a1.75 1.75 0 0 1 0 3.5H16M10 4c-1 1.5 1 2.5 0 4M13.5 4.5c-1 1.5 1 2.5 0 4"/>',
        pin: '<path d="M9 4h6l-1 5 3 3H7l3-3zM12 12v8"/>',
        terminal: '<rect x="3.5" y="5" width="17" height="14" rx="2"/><path d="M7.5 10l2.5 2-2.5 2M12.5 15h4"/>',
        note: '<path d="M6 3.5h12v17H6z"/><path d="M9 8h6M9 12h6M9 16h3"/>',
        key: '<circle cx="8" cy="15" r="3.5"/><path d="M10.5 12.5L19 4M16 7l2 2"/>',
        palette: '<path d="M12 3.5a8.5 8.5 0 1 0 0 17c1.2 0 1.7-.9 1.2-1.9-.6-1.2.1-2.6 1.5-2.6h1.8a4 4 0 0 0 4-4c0-4.7-3.8-8.5-8.5-8.5z"/><circle cx="7.5" cy="11" r="1"/><circle cx="10.5" cy="7.5" r="1"/><circle cx="15" cy="8" r="1"/>',
        logout: '<path d="M14 4h4a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1h-4M10 16l-4-4 4-4M6 12h10"/>',
        star: '<path d="M12 4l2.4 5 5.4.6-4 3.7 1.1 5.4L12 16l-4.9 2.7 1.1-5.4-4-3.7 5.4-.6z"/>',
        clipboard: '<rect x="6" y="4.5" width="12" height="16" rx="2"/><path d="M9.5 4.5h5v3h-5z"/>'
    })

    readonly property string hex: Qt.rgba(root.color.r, root.color.g, root.color.b, 1).toString()

    Image {
        anchors.fill: parent
        opacity: root.color.a
        sourceSize: Qt.size(Math.ceil(root.size * 2), Math.ceil(root.size * 2))
        smooth: true
        visible: root.name.length > 0
        source: root.name.length === 0 ? "" : "data:image/svg+xml;utf8," + encodeURIComponent(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="48" height="48" fill="none" stroke="' + root.hex
            + '" stroke-width="' + root.stroke + '" stroke-linecap="round" stroke-linejoin="round">'
            + (root.paths[root.name] || "").replace(/currentColor/g, root.hex) + '</svg>')
    }
}
