import QtQuick
import QtQuick.Controls.Basic as Basic

Rectangle {
    id: shade
    function dismiss(){if(!poster.exporting)shareIn.leave()}
    Timer {
        running:Qt.application.arguments.includes("--test-share") && (typeof qaMode!=="undefined"?qaMode:benchMode)
        interval:200;repeat:true
        onTriggered:{
            if(poster.busy || picture.status===Image.Loading)return
            if(picture.status!==Image.Ready||picture.width<200||!poster.message.startsWith("PNG")){console.warn(poster.message);Qt.exit(86);return}
            console.log("PASS poster preview",picture.width,picture.height)
            poster.close()
            Qt.exit(0)
        }
    }
    color: Qt.rgba(.063,.086,.082,.643*shareIn.opacity)
    focus: true
    MouseArea {anchors.fill:parent;onClicked:dismiss();onWheel:function(w){w.accepted=true}}
    Rectangle {
        id: box
        transform:Arrival {id:shareIn;shown:box.visible;dialog:true;onDeparted:poster.close()}
        opacity:shareIn.opacity
        enabled:!shareIn.leaving
        width: Math.min(1180,shade.width-(shade.width<600?16:64))
        height: Math.min(shade.height-(shade.height<520?14:52),Math.max(222,158+(picture.sourceSize.width?picture.sourceSize.height*viewport.width/picture.sourceSize.width:viewport.width/2)))
        anchors.centerIn:parent
        color:root.sheet
        MouseArea {anchors.fill:parent}
        Row {
            width:parent.width
            Rectangle {width:box.width/2;height:3;color:root.yellow}
            Rectangle {width:box.width/4;height:3;color:"#00d9ff"}
            Rectangle {width:box.width/4;height:3;color:"#f352ff"}
        }
        Label {x:14;y:6;height:44;text:"分享游戏";font.bold:true;font.pixelSize:18}
        Action {anchors.right:parent.right;anchors.rightMargin:9;y:8;width:36;height:36;text:"×";size:21;onClicked:dismiss()}
        Flickable {
            id:viewport;x:12;y:52;width:parent.width-24;height:parent.height-146
            clip:true;contentWidth:Math.max(width,picture.width);contentHeight:Math.max(height,picture.height)
            boundsBehavior:Flickable.StopAtBounds
            Image {
                id:picture
                property bool enlarged:false
                x:Math.max(0,(viewport.width-width)/2);y:Math.max(0,(viewport.height-height)/2)
                width:enlarged?viewport.width*Math.max(1.5,Math.min(3,1150/viewport.width)):
                               Math.min(viewport.width,viewport.height*sourceSize.width/Math.max(1,sourceSize.height))
                onSourceChanged:{enlarged=false;viewport.contentX=0;viewport.contentY=0}
                height:sourceSize.width?width*sourceSize.height/sourceSize.width:0
                source:poster.preview;cache:false
                MouseArea {anchors.fill:parent;cursorShape:Qt.PointingHandCursor
                    onClicked:function(m){
                        let nx=m.x/picture.width,ny=m.y/picture.height
                        picture.enlarged=!picture.enlarged
                        viewport.contentX=Math.max(0,Math.min(viewport.contentWidth-viewport.width,nx*picture.width-viewport.width/2))
                        viewport.contentY=Math.max(0,Math.min(viewport.contentHeight-viewport.height,ny*picture.height-viewport.height/2))
                    }
                }
            }
            Basic.ScrollBar.vertical:Basic.ScrollBar {}
            Basic.ScrollBar.horizontal:Basic.ScrollBar {}
        }
        Label {visible:!poster.preview;anchors.centerIn:viewport;width:viewport.width;horizontalAlignment:Text.AlignHCenter;wrapMode:Text.Wrap;text:poster.message}
        Label {visible:!!poster.preview;y:parent.height-92;height:32;width:parent.width-16;x:8;color:root.dim;horizontalAlignment:Text.AlignHCenter;font.pixelSize:13
            text:poster.message+(poster.message.startsWith("PNG")?(picture.enlarged?"   ·   点击还原":"   ·   点击放大"):"")}
        Row {anchors.horizontalCenter:parent.horizontalCenter;anchors.bottom:parent.bottom;anchors.bottomMargin:13;spacing:10
            enabled:!!poster.preview&&!poster.busy
            Command {symbol:"save";title:"保存图片";width:Math.min(145,(box.width-36)/2);height:43;onClicked:poster.output(true)}
            Command {symbol:poster.android?"share":"copy";title:poster.android?"分享到其他应用":"复制图片";size:poster.android?13:14;width:Math.min(155,(box.width-36)/2);height:43;selected:true;onClicked:poster.output(false)}
        }
    }
}
