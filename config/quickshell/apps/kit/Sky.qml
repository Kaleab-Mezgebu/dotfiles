import QtQuick
import qs.kit
// The sky outside. Only moves while someone can see it, 30 pictures a second.
ShaderEffect {
    id: sky
    property vector2d size: Qt.vector2d(width, height)
    property real time: 0
    property real alt: 0.5
    property vector2d sun: Qt.vector2d(0.5, 0.3)
    property real cloud: 0
    property real rain: 0
    property real snow: 0
    property real fog: 0
    property real wind: 0
    property real flash: 0
    property real mist: 0
    property real ground: 1
    property real moon: -1
    property color tint: Kit.accent
    property var wipe: blank            // where the glass was wiped, and where someone breathed on it
    property var breath: blank
    property bool moving: true
    fragmentShader: Qt.resolvedUrl("sky.frag.qsb")
    Timer { interval: 33; repeat: true; running: sky.moving && sky.visible && sky.Window.active; onTriggered: sky.time += 0.033 }
    Rectangle { id: dark; width: 2; height: 2; color: "black"; visible: false }
    ShaderEffectSource { id: blank; sourceItem: dark; visible: false; live: false }
}
