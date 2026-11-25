import QtQuick

ListModel {
    id: m
    property int enabledCount: 0
    property string filter: ""
    property bool loading: false
    property string kind: ""
    property var bridge: null
    function recount() { var c = 0; for (var i = 0; i < count; i++) if (get(i).active) c++; enabledCount = c }
    function setEnabled(row, en) { setProperty(row, "active", en); recount() }
    function refresh() {}
    function openFolder() { bridge.toast("Open " + kind + " folder", false) }
    function openHomepage(row) {}
}
