import QtQuick
import QtQuick.Controls.Basic as Basic
Rectangle {
    id:gate;objectName:"noticeGate"
    property bool online:false
    component ServerField: Basic.TextField {
        width:parent.width;height:46;enabled:!reader.busy
        color:root.ink;placeholderTextColor:root.dim;selectByMouse:true
        background:Rectangle {color:root.color;border.color:parent.activeFocus?root.ink:root.line}
    }
    function resetSecrets(){login.clear();localKey.clear();password.clear()}
    color:root.color
    focus:true
    Connections {target:reader;function onChanged(){if(!reader.visible||!reader.accepted)gate.resetSecrets();if(!reader.accepted){viewport.contentY=0;gate.forceActiveFocus()}}}
    readonly property bool desktop:Qt.platform.os==="windows"&&!Qt.application.arguments.includes("--mobile")
    Connections {target:reader;function onFileSelected(){
        gate.online=false;gate.resetSecrets()
        if(gate.desktop&&reader.accepted)password.forceActiveFocus()
        else {gate.forceActiveFocus();Qt.inputMethod.hide()}
    }}
    MouseArea {anchors.fill:parent;onWheel:w=>w.accepted=true}
    Rectangle {width:parent.width;height:3;color:root.yellow}
    Flickable {
        id:viewport
        anchors.fill:parent;anchors.topMargin:gate.desktop?52:0;clip:true
        contentHeight:Math.max(height,card.y+card.height+18);boundsBehavior:Flickable.StopAtBounds
        Rectangle {
            opacity:cardIn.opacity
            transform:Arrival {id:cardIn;dialog:true;epoch:reader.accepted?1:2}
            id:card;width:Math.min(478,parent.width-28);height:form.height+48
            anchors.horizontalCenter:parent.horizontalCenter;y:Math.max(16,(gate.height-height)*.5-(gate.desktop?52:0))
            color:root.sheet;border.color:root.line
            Rectangle {height:4;width:parent.width;color:root.yellow
                Rectangle {x:parent.width*.42;width:parent.width*.29;height:4;color:"#00d5ff"}
                Rectangle {x:parent.width*.71;width:parent.width*.29;height:4;color:"#fc54f6"}
            }
            Column {
                id:form;x:22;y:24;width:parent.width-44;spacing:18
                Row {spacing:10
                    Image {source:catalog.profile.logo?"data:image/png;base64,"+catalog.profile.logo:"qrc:/app.png";fillMode:Image.PreserveAspectFit;width:34;height:34}
                    Label {text:reader.accepted?Qt.application.displayName:catalog.profile.title||Qt.application.displayName;width:form.width-44;height:34;font.bold:true;font.pixelSize:21;fontSizeMode:Text.HorizontalFit;minimumPixelSize:14;elide:Text.ElideRight}
                }
                Notice {visible:!reader.accepted;width:parent.width}
                Notice {softwareOnly:true;visible:reader.accepted&&!reader.restoring;width:parent.width}
                Column {visible:reader.accepted;width:parent.width;spacing:12
                    Label {text:"导入游戏卡片";font.bold:true;font.pixelSize:20}
                    Row {
                        visible:!reader.restoring;width:parent.width;enabled:!reader.busy
                        Action {width:Math.floor(parent.width/2);height:42;text:"本地文件";selected:!gate.online;onClicked:{gate.online=false;gate.resetSecrets()}}
                        Action {width:Math.floor(parent.width/2);height:42;text:"服务器更新";objectName:"onlineTab";selected:gate.online;onClicked:{gate.online=true;gate.resetSecrets()}}
                    }
                    Column {
                        visible:gate.online;width:parent.width;spacing:10
                        opacity:serverIn.opacity
                        transform:Arrival {id:serverIn;shown:gate.online;distance:-5;durationMs:150}
                        ServerField {id:host;objectName:"serverAddress";text:reader.serverAddress;maximumLength:1024
                            placeholderText:"服务器地址，如 library.example.org:8443";inputMethodHints:Qt.ImhUrlCharactersOnly}
                        ServerField {id:login;objectName:"serverPassword";maximumLength:128;echoMode:TextInput.Password;placeholderText:"服务器访问密码"}
                        Action {id:separate;width:parent.width;alignLeft:true;selected:false;enabled:!reader.busy
                            text:(selected?"☑  ":"□  ")+"使用独立的卡片口令";onClicked:{selected=!selected;localKey.clear()}}
                        ServerField {id:localKey;visible:separate.selected;maximumLength:128;echoMode:TextInput.Password;placeholderText:"卡片口令 · 仅用于本机解密"}
                        Label {width:parent.width;wrapMode:Text.Wrap;color:root.dim;lineHeight:1.3
                            text:"仅连接可信服务器。访问密码会发送给该服务器，默认也用来解密卡片。本机记住地址，不保存密码。更新同一库前自动保留上一版。"}
                    }
                    Column {visible:!gate.online;width:parent.width;spacing:12
                        opacity:localIn.opacity
                        transform:Arrival {id:localIn;shown:!gate.online;distance:-5;durationMs:150}
                    Label {width:parent.width;color:root.dim;wrapMode:Text.Wrap;lineHeight:1.3;text:reader.restoring?"正在打开本机游戏库…":reader.separate?"独立新库单独保存，不会替换已有游戏库。":"新库会加入书架。同一库再次导入会先备份，再更新。"}
                    Command {
                        visible:gate.desktop;width:parent.width;height:84;stacked:true;extent:24;symbol:"source"
                        title:packDrop.containsDrag?"松开以选择卡片包":reader.file?"拖入其他 .mmcards 文件，或点击重新选择":"拖入 .mmcards 文件，或点击选择卡片包"
                        selected:packDrop.containsDrag;enabled:!reader.busy;onClicked:reader.select()
                    }
                    Row {spacing:8;width:parent.width;visible:!gate.desktop||reader.saved
                        Command {visible:!gate.desktop;title:"选择卡片包";symbol:"source";enabled:!reader.busy;onClicked:reader.select()}
                        Command {visible:reader.saved;symbol:"library";title:"我的书架";enabled:!reader.busy;onClicked:root.openShelf()}
                        Action {visible:reader.saved&&gate.desktop;text:"打开本地库";enabled:!reader.busy;onClicked:reader.useLast()}
                    }
                    Action {visible:!gate.desktop&&reader.saved&&reader.requiredPack&&!reader.restoring
                        width:parent.width;height:46;text:"打开上次使用的游戏库";enabled:!reader.busy;onClicked:reader.useLast()}
                    Command {visible:!gate.desktop&&reader.requiredPack&&!reader.saved&&!reader.file;enabled:!reader.busy
                        width:parent.width;height:46;symbol:"plus";title:"新建游戏库 · 添加第一部游戏";onClicked:root.startEdit("",false)}
                    Label {visible:!!reader.file;width:parent.width;elide:Text.ElideMiddle;text:reader.file;font.bold:true}
                    Action {visible:!!reader.file&&reader.file!=="本地卡片包";width:parent.width;height:44;enabled:!reader.busy
                        text:selected?"✓ 作为独立新库导入":"作为独立新库导入";selected:reader.separate;onClicked:reader.separate=!reader.separate}
                    Basic.TextField {id:password;objectName:"cardPassword";width:parent.width;height:46;visible:!!reader.file&&!reader.publicFile;enabled:!reader.busy
                        placeholderText:"输入卡片包口令";echoMode:TextInput.Password;maximumLength:128
                        color:root.ink;placeholderTextColor:root.dim;selectByMouse:true
                        background:Rectangle {color:root.color;border.color:password.activeFocus?root.ink:root.line}
                        onAccepted:if(text.length>=4)reader.unlock(text)
                    }
                    }
                    Label {text:reader.message;visible:!!text;width:parent.width;wrapMode:Text.Wrap;color:reader.busy||text.includes("最新版本")?root.dim:catalog.dark?"#ffab9e":"#ad3828"}
                }
                Row {width:parent.width;spacing:8
                    Action {width:Math.floor(parent.width*.30);height:46;text:reader.accepted&&!reader.requiredPack?"取消":"退出";enabled:!reader.busy;onClicked:reader.cancel()}
                    Action {width:parent.width-parent.spacing-Math.floor(parent.width*.30);height:46;selected:true
                        objectName:"noticeContinue"
                        text:!reader.accepted?(catalog.profile.adultOnly?"我已满 18 周岁":"我已阅读，继续"):reader.busy?"处理中…":gate.online?"检查并更新":reader.file&&(reader.publicFile||(!gate.desktop&&!password.text))?"打开卡片包":"解锁并打开"
                        enabled:!reader.busy&&(!reader.accepted||(gate.online?host.text.trim().length>0&&login.text.length>0&&(separate.selected?localKey:login).text.length>=4:!!reader.file&&(reader.publicFile||(!gate.desktop&&!password.text)||password.text.length>=4)))
                        onClicked:if(reader.accepted){Qt.inputMethod.hide();if(gate.online)reader.syncCards(host.text,login.text,separate.selected?localKey.text:login.text);else reader.unlock(password.text)}else reader.consent()
                    }
                }
            }
        }
    }
    DropArea {
        id:packDrop;anchors.fill:parent;enabled:gate.desktop&&!reader.busy
        keys:["text/uri-list"]
        onEntered:drag=>{
            drag.accepted=drag.hasUrls&&!!(drag.supportedActions&Qt.CopyAction)
            if(drag.accepted)drag.action=Qt.CopyAction
        }
        onDropped:drop=>{
            if(reader.dropPack(drop.urls))drop.accept(Qt.CopyAction)
            else drop.accepted=false
        }
    }
    Component.onCompleted:forceActiveFocus()
}
