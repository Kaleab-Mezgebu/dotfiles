import QtQuick
import qs
Text {
    property int code
    text: code ? App.glyph(code) : ""
    color: App.ink
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    font { family: "Symbols Nerd Font"; pixelSize: 16 }
}
