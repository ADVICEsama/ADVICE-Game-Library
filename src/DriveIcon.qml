import QtQuick

// Transparent vector marks, rasterized by Qt at twice the display size.
Image {
    id:badge
    property string provider:"other"
    width:22;height:22
    sourceSize.width:Math.ceil(width*2)
    sourceSize.height:Math.ceil(height*2)
    source:"qrc:/drives/"+(["quark","baidu","uc","mega","lanzou"].includes(provider)?provider:"other")+".svg"
}
