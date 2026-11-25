import QtQuick

QtObject {
    property var store: ({ accent: "#4f9dff", motion: true, blur: true, glyphs: "keyboard", tileSize: "medium" })
    property var inst: ({})
    signal changed(string key)
    signal instanceChanged(string id, string key)
    function get(k, d) { return store[k] !== undefined ? store[k] : d }
    function set(k, v) { var s = store; s[k] = v; store = s; changed(k) }
    function instanceValue(id, k, d) { return inst[id] && inst[id][k] !== undefined ? inst[id][k] : d }
    function setInstanceValue(id, k, v) { var s = inst; if (!s[id]) s[id] = {}; s[id][k] = v; inst = s; instanceChanged(id, k) }
}
