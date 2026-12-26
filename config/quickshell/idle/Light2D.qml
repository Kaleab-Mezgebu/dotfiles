import QtQuick
import QtQuick.Shapes
// A soft round glow
Shape {
    id: glow
    property color tone
    ShapePath {
        strokeWidth: -1
        fillGradient: RadialGradient {
            centerX: glow.width / 2; centerY: glow.height / 2; focalX: centerX; focalY: centerY; centerRadius: glow.height / 2
            GradientStop { position: 0; color: glow.tone }
            GradientStop { position: 0.45; color: Qt.alpha(glow.tone, 0.45) }
            GradientStop { position: 0.75; color: Qt.alpha(glow.tone, 0.10) }
            GradientStop { position: 1; color: Qt.alpha(glow.tone, 0) }
        }
        PathRectangle { width: glow.width; height: glow.height }
    }
}
