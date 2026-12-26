
import Quickshell
import Quickshell.Wayland
import QtQuick

Variants {
    model: Quickshell.screens

    PanelWindow {
        id: saver

        required property var modelData
        screen: modelData

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        color: "#080d1c"
        aboveWindows: true
        exclusionMode: ExclusionMode.Ignore

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        Item {
            id: scene
            anchors.fill: parent
            focus: true

            Item {
                id: logo
                anchors.centerIn: parent

                width: Math.min(parent.width * 0.98, 1800)
                height: Math.min(parent.height * 0.8, 550)

                property real cell: Math.max(
                    6, Math.min(18, Math.min(width / 65, height / 12))
                )

                property real spacing: 0
                property real step: cell
                property real letterGap: cell * 1.0
		property string blue: "#087cff"

                property var glyphs: [
                    // H
                    ["1100011","1100011","1100011","1111111","1100011","1100011","1100011","1100011","1100011"],

                    // Y
                    ["1100011","1100011","0110110","0011100","0011100","0011100","0011100","0011100","0011100"],

                    // P
                    ["1111110","1100011","1100011","1100011","1111110","1100000","1100000","1100000","1100000"],

                    // R
                    ["1111110","1100011","1100011","1100011","1111110","1111000","1101100","1100110","1100011"],

                    // L
                    ["1100000","1100000","1100000","1100000","1100000","1100000","1100000","1100000","1111111"],

                    // A
                    ["0011100","0111110","1100011","1100011","1111111","1100011","1100011","1100011","1100011"],

                    // N
                    ["1100011","1110011","1110011","1111011","1101111","1101111","1100111","1100111","1100011"],

                    // D
                    ["1111100","1100110","1100011","1100011","1100011","1100011","1100011","1100110","1111100"]
                ]

                property var cubes: {
                    let result = []

                    for (let letter = 0; letter < glyphs.length; letter++) {
                        for (let row = 0; row < 9; row++) {
                            for (let col = 0; col < 7; col++) {
                                if (glyphs[letter][row][col] === "1") {
                                    result.push({
                                        x: letter * 7 * step
                                           + letter * letterGap
					   + (letter >= 4 ? step * 2.5 : 0)
                                           + col * step,
                                        y: row * step,
                                        delay: (col * 73
                                                + row * 97
                                                + letter * 181) % 1500
                                    })
                                }
                            }
                        }
                    }

                    return result
                }

                property real wordWidth: 56 * step + 7 * letterGap + step * 2.5

                Repeater {
                    model: logo.cubes

                    delegate: Rectangle {
                        id: cube

                        required property var modelData
                        required property int index

                        property real targetX:
                            (logo.width - logo.wordWidth) / 2
                            + modelData.x

                        property real targetY:
                            (logo.height - 9 * logo.step) / 2
                            + modelData.y

                        width: logo.step
                        height: width
                        radius: 0
                        color: logo.blue

                        x: targetX
                        y: -height - (index % 16) * 32
                        opacity: 0

                        SequentialAnimation {
                            running: true
                            loops: Animation.Infinite

                            PauseAnimation {
                                duration: cube.modelData.delay
                            }

                            ParallelAnimation {
                                NumberAnimation {
                                    target: cube
                                    property: "y"
                                    to: cube.targetY
                                    duration: 2200 + (cube.index % 7) * 150
                                    easing.type: Easing.OutBounce
                                }

                                NumberAnimation {
                                    target: cube
                                    property: "opacity"
                                    to: 1
                                    duration: 900
                                }
                            }

                            PauseAnimation {
                                duration: 5000
                            }

                            ParallelAnimation {
                                NumberAnimation {
                                    target: cube
                                    property: "y"
                                    to: scene.height + cube.height
                                    duration: 1400 + (cube.index % 8) * 100
                                    easing.type: Easing.InQuad
                                }

                                NumberAnimation {
                                    target: cube
                                    property: "opacity"
                                    to: 0
                                    duration: 800
                                }
                            }

                            ScriptAction {
                                script: {
                                    cube.y = -cube.height
                                        - (cube.index % 16) * 32
                                    cube.opacity = 0
                                }
                            }

                            PauseAnimation {
                                duration: 500
                            }
                        }
                    }
                }
            }

            Keys.onPressed: event => {
                event.accepted = true
                Qt.quit()
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onPressed: Qt.quit()
               // onPositionChanged: Qt.quit()
            }
        }
    }
}
