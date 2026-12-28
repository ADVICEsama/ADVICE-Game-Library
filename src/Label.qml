import QtQuick
Text {
    font.pixelSize: 14
    color: root.ink
    textFormat: Text.PlainText
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
    renderType: Qt.platform.os==="windows" ? Text.QtRendering : Text.NativeRendering
}
