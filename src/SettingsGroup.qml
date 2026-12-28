import QtQuick

Column {
    id:section
    required property string heading
    property string description:""
    property string marker:""
    readonly property int bodyWidth:width
    width:parent.width;spacing:10
    Item {
        id:header;width:parent.width;height:section.description?64:44
        transform:Arrival {id:enter;shown:header.visible;pageEntry:true;lightweight:true}
        opacity:enter.progress
        Rectangle {x:0;y:12;width:5;height:22;color:root.yellow}
        Label {x:14;y:7;height:30;text:section.heading;font.pixelSize:19;font.bold:true;color:root.sheet.hslLightness<.5?root.yellow:"#596000"}
        Label {x:14;y:38;width:parent.width-14;font.pixelSize:12;color:root.dim;text:section.description}
        Label {anchors.right:parent.right;anchors.rightMargin:5;height:42;font.family:"Consolas";font.pixelSize:12;font.bold:true;color:root.dim;text:section.marker;visible:parent.width>410}
    }
}
