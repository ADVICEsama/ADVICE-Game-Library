import QtQuick
Rectangle {
    id:tile
    required property var entry
    required property int row
    required property bool inView
    property bool lineMode:root.mode===1
    property bool mini:root.mode===2
    color:root.sheet;border.color:root.line
        Rectangle {
            visible:picker.picking;anchors.fill:parent;z:12
            readonly property bool picked:visible&&picker.active(tile.entry.id)
            color:picked?"#20ffef01":"transparent";border.width:picked?3:1;border.color:picked?root.yellow:root.line
            Rectangle {
                anchors.right:parent.right;anchors.rightMargin:7;y:7;width:34;height:34
                color:parent.picked?root.yellow:root.sheet;border.color:"#20241f"
                Glyph {visible:parent.parent.picked;symbol:"check";anchors.centerIn:parent;width:21;ink:"#20241f"}
            }

        }
    TapHandler {
        id:touch
        gesturePolicy:TapHandler.DragThreshold
        property int pressedRow:-1
        property bool stopping:false
        onPressedChanged:if(pressed){pressedRow=tile.row;stopping=root.isGliding}
        onTapped:(point,button)=>{
            if(stopping||pressedRow!==tile.row||root.panel||root.isGliding)return
            if(picker.picking){picker.toggle(tile.row);return}
            const p=point.position
            if(p.y<36&&p.x>=tile.width-36)root.favorite(tile.row,starIcon)
            else if(p.y<34&&p.x<badge.width+5)root.copy(tile.entry.number)
            else root.show(tile.row)
        }
    }
    Item {
        id:art;x:1;y:1
        width:tile.lineMode?parent.width*[.25,.34,.42][root.scaleIndex]:parent.width-2
        height:tile.lineMode?parent.height-2:parent.height-(tile.mini?51:72)
        clip:true
        Rectangle {anchors.fill:parent;color:root.hover}
        Label {anchors.centerIn:parent;text:tile.entry.id||"";color:root.dim}
        Loader {
            active:demoMode;anchors.fill:parent
            sourceComponent:Rectangle {
                gradient:Gradient {GradientStop{position:0;color:["#315873","#824450","#245857","#454e76"][tile.row%4]||"#444"} GradientStop{position:1;color:"#e4c5a3"}}
                Rectangle {width:parent.width*.13;height:width;radius:width/2;x:parent.width*.64;y:parent.height*.21;color:"#fce2ac"}
                Repeater {model:3;delegate:Rectangle {required property int index;width:art.width*.8;height:width;x:art.width*(index*.38-.28);y:art.height*(.61+index*.1);rotation:45;color:["#637683","#465b68","#263e48"][index]}}
            }
        }
        Image {anchors.fill:parent;asynchronous:true;cache:true;source:tile.entry.thumb||"";sourceSize.width:root.lite?(tile.lineMode?180:280):420;fillMode:Image.PreserveAspectCrop}
        CoverLight {active:touch.pressed&&!root.isGliding&&!touch.stopping;color:["#58dbe7","#ffef01","#ef82c1","#8996f7"][tile.entry.tone||0]}
    }
    Rectangle {
        id:badge;x:4;y:4;height:27;width:Math.min(parent.width-38,Math.max(38,serial.implicitWidth+11));color:"#e6212428"
        Rectangle {width:3;height:parent.height;color:root.yellow}
        Label {id:serial;text:"#"+(tile.entry.number||"");anchors.centerIn:parent;color:"white";font.bold:true;font.pixelSize:tile.width<130?12:14
            width:parent.width-7;horizontalAlignment:Text.AlignHCenter;fontSizeMode:Text.HorizontalFit;minimumPixelSize:9}

    }
    Rectangle {id:starButton;width:30;height:30;anchors.right:parent.right;anchors.rightMargin:4;y:4;Accessible.role:Accessible.Button;Accessible.onPressAction:root.favorite(tile.row,starIcon)
        Accessible.name:tile.entry.favorite?"取消收藏":"收藏";color:tile.entry.favorite?root.yellow:"#df202428"
        FavoriteStar {id:starIcon;gameKey:tile.entry.id||"";solid:!!tile.entry.favorite;ink:tile.entry.favorite?"#191b19":"white";anchors.centerIn:parent}
    }
    Column {
        x:tile.lineMode?art.width+9:6;y:tile.lineMode?12:art.height+5;width:parent.width-x-5;spacing:2
        TrackTitle {id:ticker;inView:!root.isGliding&&!root.panel&&!picker.picking&&tile.inView;original:tile.entry.name||"";width:parent.width-(tile.lineMode?32:0);height:21;font.bold:true;font.pixelSize:tile.width<140?13:15}
        Label {text:(tile.entry.source||"")+(tile.width>=150?"  ·  "+(tile.entry.platform||""):"");width:parent.width;height:18;color:root.dim;font.pixelSize:tile.width<130?11:12}
        Label {visible:!tile.mini;width:parent.width;height:18;color:root.dim;font.pixelSize:12;text:(tile.entry.rating>=0?"★ "+tile.entry.rating+"  ":"")+(tile.entry.tags||"")}
    }
}
