import QtQuick
import qs
import "../catalog.js" as Catalog
// Settings that belong together, in one card. Rows come from catalog.js, or put your own inside.
Column {
    id: group
    property string page
    property string name
    property string title: name
    property bool bare: false           // without its own card, inside another group
    default property alias rows: extra.data
    readonly property var list: page ? Catalog.all.filter(s => s.page === page && (s.group ?? "") === name && App.shows(s)) : []
    width: parent?.width ?? 0
    spacing: 7
    visible: list.length > 0 || extra.children.length > 0
    Label { visible: text !== ""; x: 4; text: group.title; color: App.muted; font { pixelSize: 12; weight: Font.Medium } }
    Card {
        width: parent.width
        height: inside.height + (group.bare ? 0 : 4)
        color: group.bare ? "transparent" : App.surface
        border.width: group.bare ? 0 : 1
        Column {
            id: inside
            y: group.bare ? 0 : 2
            width: parent.width
            Repeater { model: group.list; Line { required property var modelData; required property int index; s: modelData; first: index === 0 && !group.bare } }
            Column { id: extra; width: parent.width }
        }
    }
}
