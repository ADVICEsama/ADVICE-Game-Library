import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.AbstractButton {
    id:control
    height:48
    property int textSize:16
    property string endSymbol:"export"
    hoverEnabled:true
    focusPolicy:Qt.StrongFocus
    HoverHandler {cursorShape:Qt.PointingHandCursor}
    readonly property bool over:hovered||visualFocus
    readonly property bool animate:!root.lite&&root.motionMode!==2
    // Keep very short clicks visible without delaying onClicked.
    readonly property bool held:down||(animate&&pulse.running)
    Timer {id:pulse;interval:48}
    onDownChanged:if(down&&animate)pulse.restart()
    background:Rectangle {
        color:root.yellow;radius:height/2
        border.width:2;border.color:"#303a20"
        Rectangle {
            anchors.fill:parent;anchors.margins:-2;radius:height/2
            color:"transparent";border.width:2;border.color:root.yellow
        }
        // Paint once per size. Hover and press only affect the texture's opacity.
        Canvas {
            anchors.fill:parent;anchors.margins:4
            opacity:control.held?.56:control.over?.38:.28
            Behavior on opacity {ControlEase {over:control.over;down:control.held}}
            onPaint:{
                const ctx=getContext("2d"), w=width, h=height, mid=h/2
                ctx.reset()
                ctx.beginPath()
                ctx.roundedRect(0,0,w,h,mid,mid)
                ctx.clip()
                ctx.lineWidth=.9;ctx.strokeStyle="#34402b"
                for(let i=0;i<18;++i){
                    const x=w*.63, y=h*.37, a=9+i*8, b=4+i*4.2
                    ctx.beginPath()
                    ctx.moveTo(x+a,y)
                    ctx.bezierCurveTo(x+a*1.15,y+b,x+a*.43,y+b*.65,x,y+b)
                    ctx.bezierCurveTo(x-a*.91,y+b*1.43,x-a*1.17,y+b*.73,x-a,y)
                    ctx.bezierCurveTo(x-a*.78,y-b*1.18,x-a*.48,y-b,x,y-b)
                    ctx.bezierCurveTo(x+a*.61,y-b,x+a*.98,y-b*.55,x+a,y)
                    ctx.stroke()
                }
            }
        }
        Rectangle {
            anchors.fill:parent;anchors.margins:4;radius:height/2
            color:"transparent";border.color:"#444b27"
        }
        Rectangle {
            x:14;width:Math.max(0,Math.min(36,(parent.width-caption.implicitWidth)/2-22));visible:width>=10;height:1;anchors.verticalCenter:parent.verticalCenter
            color:"#303a20";opacity:control.over?.86:.55
            Behavior on opacity {ControlEase {over:control.over;down:control.held}}
            transform:Scale {
                xScale:!control.animate?1:control.held?.52:control.over?.72:1
                Behavior on xScale {ControlEase {over:control.over;down:control.held}}
            }
            Rectangle {anchors.left:parent.left;anchors.verticalCenter:parent.verticalCenter;width:3;height:3;radius:1.5;color:parent.color}
            Rectangle {anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;width:3;height:3;radius:1.5;color:parent.color}
        }
    }
    contentItem:Item {
        Label {
            id:caption;anchors.centerIn:parent;text:control.text
            font.bold:true;font.pixelSize:control.textSize;color:"#202622"
        }
        Rectangle {
            anchors.right:parent.right;anchors.rightMargin:12;anchors.verticalCenter:parent.verticalCenter
            width:30;height:width;radius:width/2;color:"#303a20"
            scale:!control.animate?1:control.held?.86:control.over?1.08:1
            opacity:control.held?.72:1
            Behavior on scale {ControlEase {over:control.over;down:control.held}}
            Behavior on opacity {ControlEase {over:control.over;down:control.held}}
            Glyph {anchors.centerIn:parent;symbol:control.endSymbol;ink:root.yellow;width:22;weight:3.2}
        }
    }
}
