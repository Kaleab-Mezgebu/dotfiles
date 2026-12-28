import QtQuick
import qs
// One day as a moon: the longer the day at the screen, the fuller it is
ShaderEffect {
    id: moon
    property real full: 0               // 0 to 1
    property bool lit: false
    property real size: Math.max(width, 1)
    property color ink: lit ? App.accent : Qt.tint(App.ink, Qt.alpha(App.accent, 0.30))
    property color dark: Qt.alpha(App.ink, 0.10)
    Behavior on full { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
    fragmentShader: "moon.frag.qsb"
}
