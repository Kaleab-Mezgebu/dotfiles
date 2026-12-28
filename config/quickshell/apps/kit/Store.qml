import Quickshell.Io
import QtQuick
import qs.kit
// One JSON file that remembers something. `value` is replaced, never changed inside.
Item {
    id: keep
    property string name
    property var value: null
    property var first: ({})
    property bool ready: false
    signal arrived()
    function put(v) { value = v; file.wrote = JSON.stringify(v, null, 1) + "\n"; file.setText(file.wrote); }
    FileView {
        id: file
        property string wrote
        path: Kit.store + keep.name + ".json"
        blockLoading: true; blockWrites: true; watchChanges: true; printErrors: false; atomicWrites: true
        onFileChanged: reload()
        onLoaded: { if (text() !== wrote) { try { keep.value = JSON.parse(text()); } catch (e) { keep.value = keep.first; } } keep.ready = true; keep.arrived(); }
        onLoadFailed: { if (!keep.value) keep.value = keep.first; keep.ready = true; keep.arrived(); }
    }
}
