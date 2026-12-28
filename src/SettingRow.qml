import QtQuick

Rectangle {
    id:line
    required property string title
    property string detail:""
    property int order:1
    property bool stacked:width<560
    property real ratio:.34
    default property alias controls:slot.data
    width:parent.width
    readonly property int inset:width<480?12:21
    implicitHeight:stacked?36+copy.height+slot.height:Math.max(copy.height,slot.height)+30
    color:root.sheet
    border.color:hot.hovered?root.dim:root.line
    HoverHandler {id:hot}
    Behavior on border.color {enabled:root.motionMode!==2&&!root.lite;ColorAnimation {duration:100}}
    transform:Arrival {id:arrive;shown:line.visible;pageEntry:true;sequence:line.order}
    opacity:arrive.progress
    Image {x:1;y:1;width:parent.width*.57;height:parent.height-2;fillMode:Image.PreserveAspectCrop;opacity:.075;source:"qrc:/terrain.svg"}
    Column {
        id:copy;x:line.inset;y:line.stacked?12:Math.round((line.height-height)/2)
        width:line.stacked?parent.width-2*x:slot.x-x-24;spacing:4
        Label {text:line.title;font.pixelSize:line.width<460?15:17;font.weight:Font.DemiBold;width:parent.width;wrapMode:Text.Wrap}
        Label {text:line.detail;visible:!!text;font.pixelSize:12;color:root.dim;width:parent.width;wrapMode:Text.Wrap;lineHeight:1.26;elide:Text.ElideNone}
    }
    Item {
        id:slot
        width:line.stacked?line.width-line.inset*2:Math.max(230,Math.floor((line.width-2*line.inset)*line.ratio))
        height:childrenRect.height
        x:line.width-width-line.inset;y:line.stacked?copy.y+copy.height+10:Math.round((line.height-height)/2)
    }
}
