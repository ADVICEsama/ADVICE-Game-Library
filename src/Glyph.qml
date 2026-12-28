import QtQuick
import "Icons.js" as Icons
Image {
    property real weight:1.8
    property bool solid:false
    property string symbol
    property color ink: root.ink
    width:17;height:width
    sourceSize.width:width*2
    sourceSize.height:height*2
    source: !symbol?"":"data:image/svg+xml,"+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="'+(solid||symbol==="down"?ink:"none")+'" stroke="'+ink+'" stroke-width="'+weight+'"><path d="'+Icons.paths[symbol]+'"/></svg>')
}
