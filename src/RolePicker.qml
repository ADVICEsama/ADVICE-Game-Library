import QtQuick
import QtQuick.Controls.Basic as Basic

FocusScope {
    id:pick
    signal manage()
    focus:visible
    component Choice: Basic.AbstractButton {
        id:side
        required property bool viewer
        objectName:viewer?"viewerChoice":"managerChoice"
        width:Math.floor((pair.width-pair.spacing)/2)
        height:pair.height
        hoverEnabled:true
        focusPolicy:Qt.StrongFocus
        readonly property bool lit:incoming.containsDrag?viewer===incoming.leftSide:hovered||visualFocus
        readonly property color fg:viewer?root.ink:"#f6f7ef"
        readonly property color subtle:viewer?"#536058":"#c5cec7"
        text:viewer?"观众端":"管理端"
        Accessible.name:text+(viewer?"，导入卡片":"，创建或更新卡片")
        onClicked:if(viewer)setup.enterViewer([]);else pick.manage()
        Keys.onReturnPressed:click()
        Keys.onEnterPressed:click()
        background:Rectangle {
            color:side.viewer?(side.lit?"#fffef5":"#f8f9f5"):(side.lit?"#282f2b":"#202622")
            border.color:side.lit?root.ink:side.viewer?root.line:"#202622"
            border.width:side.lit?2:1
            Rectangle {anchors.top:parent.top;anchors.horizontalCenter:parent.horizontalCenter
                height:5;color:root.yellow;width:side.lit?parent.width-4:0
                Behavior on width {ControlEase {over:side.lit;down:side.down}}
            }
        }
        contentItem:Item {
            transform:Arrival {id:roleIn;shown:pick.visible;pageEntry:true;sequence:side.viewer?0:2}
            opacity:roleIn.progress
            Label {x:22;y:21;color:side.subtle;text:side.viewer?"01   /   VIEWER":"02   /   MANAGER";font.pixelSize:12;font.bold:true;font.letterSpacing:1}
            Glyph {anchors.right:parent.right;anchors.rightMargin:22;y:18;symbol:side.viewer?"preview":"library";ink:side.subtle;width:19}
            Image {
                id:art
                width:Math.round(Math.min(parent.width*.63,parent.height*.57,302));height:Math.round(width*.62)
                sourceSize.width:width*2;sourceSize.height:height*2
                source:side.viewer?"qrc:/browse.svg":"qrc:/compose.svg"
                anchors.horizontalCenter:parent.horizontalCenter
                y:Math.round(parent.height*.325-height/2)+(side.down?3:side.lit?-4:0)
                Behavior on y {ControlEase {over:side.lit;down:side.down}}
                scale:root.lite||root.motionMode!==0?1:side.down?.97:side.lit?1.035:1
                Behavior on scale {ControlEase {over:side.lit;down:side.down}}
            }
            Column {
                anchors.horizontalCenter:parent.horizontalCenter
                y:Math.round(parent.height*.54);spacing:7
                Label {text:side.text;font.pixelSize:30;font.bold:true;color:side.fg;anchors.horizontalCenter:parent.horizontalCenter}
                Label {text:side.viewer?"导入 .mmcards，浏览游戏库":"创建或更新 .mmcards";font.pixelSize:15;color:side.subtle;anchors.horizontalCenter:parent.horizontalCenter}
            }
            Rectangle {
                width:166;height:44;anchors.horizontalCenter:parent.horizontalCenter
                y:Math.round(parent.height*.845-height/2)
                color:side.down?"#e2d300":side.viewer||side.lit?root.yellow:"transparent"
                border.color:side.viewer?root.ink:side.lit?root.yellow:"#a7b0a8"
                Row {anchors.centerIn:parent;spacing:14
                    Label {id:caption;height:24;font.bold:true;font.pixelSize:15;color:side.viewer||side.lit?root.ink:side.fg
                        text:incoming.containsDrag&&side.lit?(side.viewer?"松开浏览":"松开管理"):(side.viewer?"进入观众端":"进入管理端")}
                    Glyph {symbol:"prev";rotation:180;width:18;ink:caption.color;anchors.verticalCenter:parent.verticalCenter}
                }
            }
        }
        HoverHandler {cursorShape:Qt.PointingHandCursor}
    }
    Row {
        id:pair
        anchors.fill:parent;anchors.leftMargin:28;anchors.rightMargin:28;anchors.bottomMargin:54;spacing:14
        Choice {id:left;viewer:true;KeyNavigation.right:right;KeyNavigation.tab:right}
        Choice {id:right;viewer:false;KeyNavigation.left:left;KeyNavigation.tab:left}
    }
    Label {
        anchors.horizontalCenter:parent.horizontalCenter;anchors.bottom:parent.bottom;anchors.bottomMargin:18
        width:parent.width-54;horizontalAlignment:Text.AlignHCenter
        text:root.issue||(root.busy?"正在查找游戏库…":incoming.containsDrag?(incoming.leftSide?"松开以导入卡片包或预览文件夹":"松开以打开管理端源库"):"左侧拖入 .mmcards 或文件夹，右侧拖入源库文件夹    ·    个人非商业使用免费，禁止倒卖")
        color:root.issue?"#ad3628":root.dim;font.pixelSize:13
    }
    DropArea {
        id:incoming;anchors.fill:parent
        readonly property bool leftSide:drag.x<width/2
        onEntered:event=>{event.accepted=!root.busy&&event.hasUrls;root.issue=""}
        onDropped:event=>{
            if(event.hasUrls&&!root.busy){
                const viewer=event.x<width/2
                if(!viewer)pick.manage()
                root.busy=true
                setup.drop(event.urls,viewer)
                event.accept(Qt.CopyAction)
            }
            else event.accepted=false
        }
    }
}
