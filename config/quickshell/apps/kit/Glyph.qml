import QtQuick
import qs.kit
Text {
    property int code
    text: code ? Kit.glyph(code) : ""
    color: Kit.ink
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    font { family: "Symbols Nerd Font"; pixelSize: 16 }
}
