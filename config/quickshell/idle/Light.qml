import QtQuick
// A picture drawn by one of the programs in shaders/, in the colours of the theme
ShaderEffect {
    property var s
    property string draw
    property vector4d v: Qt.vector4d(0, 0, 0, 0)
    property var src: null
    property real detail: Math.min(1, 1080 / height)    // soft pictures can be drawn smaller and enlarged, which is a lot less work
    layer { enabled: detail < 1; smooth: true; textureSize: Qt.size(Math.ceil(width * detail), Math.ceil(height * detail)) }
    readonly property real time: s.t
    readonly property vector2d res: Qt.vector2d(width * detail, height * detail)
    readonly property color bg: s.night
    readonly property color c1: s.accent
    readonly property color c2: s.accent2
    readonly property color ink: s.ink
    fragmentShader: Qt.resolvedUrl("shaders/" + draw + ".frag.qsb")
}
