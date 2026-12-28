import QtQuick
import QtQuick.Controls.Basic as Basic
Rectangle {
    id:mask
    color:Qt.rgba(.063,.086,.082,.643*shareIn.opacity);focus:true
    function dismiss(){if(!poster.exporting)shareIn.leave()}
    Timer {
        running:Qt.application.arguments.includes("--test-batch")&&Qt.application.arguments.includes("--test-share")&&(typeof qaMode!=="undefined"?qaMode:benchMode)
        repeat:true;interval:140;property int step:0
        onTriggered:{
            if(poster.busy||picture.status===Image.Loading)return
            if(picture.status!==Image.Ready||!poster.preview||poster.total!==5||viewport.height<=0||controls.width<200){console.warn("bad batch",poster.message,poster.total,controls.width);Qt.exit(88);return}
            if(step===0){if(poster.pages!==2){Qt.exit(87);return};poster.turn(1)}
            else if(step===1){if(poster.page!==1){Qt.exit(86);return};mask.format=0;mask.qr=false;mask.order=1;mask.intro=false;mask.update()}
            else if(step===2){if(poster.pages!==5||poster.page!==0){Qt.exit(85);return};mask.format=3;mask.update()}
            else {console.log("PASS poster batch",poster.pages,controls.width,viewport.width);poster.close();Qt.exit(0)}
            step++
        }
    }
    property int format:2
    property int order:0
    property bool intro:true
    property bool qr:true
    property bool code:true
    property bool options:true
    readonly property bool slim:width<790
    function update(){poster.configure([1,2,4,6][format],order,intro,qr,code)}
    MouseArea {anchors.fill:parent;onClicked:dismiss();onWheel:function(w){w.accepted=true}}
    Rectangle {
        id:box;anchors.centerIn:parent;color:root.sheet
        transform:Arrival {id:shareIn;shown:box.visible;dialog:true;onDeparted:poster.close()}
        opacity:shareIn.opacity
        enabled:!shareIn.leaving
        width:Math.min(1180,mask.width-(mask.slim?14:72))
        height:Math.min(950,mask.height-(mask.height<530?10:36))
        MouseArea {anchors.fill:parent}
        Row {
            Rectangle {width:box.width*.5;height:3;color:root.yellow}
            Rectangle {width:box.width*.25;height:3;color:"#00d9ff"}
            Rectangle {width:box.width*.25;height:3;color:"#f352ff"}
        }
        Label {x:14;y:4;height:48;text:"批量分享  ·  "+poster.total+" 部";font.bold:true;font.pixelSize:mask.slim?16:20}
        Action {anchors.right:closeButton.left;anchors.rightMargin:5;y:10;height:35;visible:mask.slim;text:mask.options?"收起设置":"分享设置";size:12;onClicked:mask.options=!mask.options}
        Action {id:closeButton;anchors.right:parent.right;anchors.rightMargin:9;y:10;width:36;height:35;text:"×";size:21;enabled:!poster.exporting;onClicked:dismiss()}
        Rectangle {
            id:settings;visible:!mask.slim||mask.options
            x:12;y:52;width:mask.slim?box.width-24:302
            height:mask.slim?Math.min(Math.max(92,box.height*.30),182):box.height-y-14
            color:root.hover;enabled:!poster.exporting
            Flickable {
                anchors.fill:parent;clip:true;contentHeight:controls.height+22;boundsBehavior:Flickable.StopAtBounds
                Basic.ScrollBar.vertical: Basic.ScrollBar {}
                Column {
                    id:controls;x:10;y:10;width:parent.parent.width-20;spacing:mask.slim?6:12
                    Label {text:"每张图片";font.bold:true;height:18}
                    Row {spacing:4
                        Repeater {model:["逐张","2 部","4 部","6 部"]
                            Action {required property string modelData;required property int index
                                text:modelData;width:(controls.width-12)/4;size:13;height:35;selected:index===mask.format
                                onClicked:{mask.format=index;mask.update()}
                            }
                        }
                    }
                    Label {text:"排列顺序";font.bold:true;height:18;visible:!mask.slim}
                    Row {spacing:4
                        Repeater {model:["原顺序","编号 ↓","编号 ↑"]
                            Action {required property string modelData;required property int index
                                text:modelData;width:(controls.width-8)/3;size:13;height:35;selected:index===mask.order
                                onClicked:{mask.order=index;mask.update()}
                            }
                        }
                    }
                    Label {text:"分享内容";font.bold:true;height:18;visible:!mask.slim}
                    Row {spacing:4
                        Repeater {model:["简介","二维码","解压码"]
                            Action {required property int index;required property string modelData
                                width:(controls.width-8)/3;height:35;size:12;enabled:index!==2||mask.qr
                                selected:[mask.intro,mask.qr,mask.code&&mask.qr][index]
                                text:(selected?"✓ ":"")+modelData
                                onClicked:{
                                    if(index===0)mask.intro=!mask.intro
                                    if(index===1)mask.qr=!mask.qr
                                    if(index===2)mask.code=!mask.code
                                    mask.update()
                                }
                            }
                        }
                    }
                    Label {visible:!mask.slim||poster.split;width:parent.width;wrapMode:Text.Wrap;elide:Text.ElideNone;color:root.dim;lineHeight:1.3
                        text:poster.split?"下载入口不同，已按游戏分图。关闭二维码可合图。":!mask.intro?"仅展示公开资料和封面。":"合集每部最多展示三行简介，超出部分以省略号标记。"}
                }
            }
        }
        Item {
            id:right;x:mask.slim?12:settings.x+settings.width+16;width:box.width-x-12
            y:mask.slim&&settings.visible?settings.y+settings.height+7:52;height:box.height-y-10
            Rectangle {width:parent.width;height:viewport.height;color:root.hover}
            Flickable {
                id:viewport;width:parent.width;height:Math.max(36,right.height-126)
                clip:true;contentWidth:Math.max(width,picture.width);contentHeight:Math.max(height,picture.height);boundsBehavior:Flickable.StopAtBounds
                Image {
                    id:picture;property bool zoom:false
                    source:poster.preview;cache:false;asynchronous:true
                    onSourceChanged:{zoom=false;viewport.contentY=0;viewport.contentX=0}
                    x:Math.max(0,(viewport.width-width)/2);y:Math.max(0,(viewport.height-height)/2)
                    width:zoom?Math.max(viewport.width*1.5,850):Math.min(viewport.width,viewport.height*sourceSize.width/Math.max(1,sourceSize.height))
                    height:sourceSize.width>0?width*sourceSize.height/sourceSize.width:0
                    MouseArea {anchors.fill:parent;cursorShape:Qt.PointingHandCursor
                        onClicked:function(mouse){
                            const fx=mouse.x/picture.width,fy=mouse.y/picture.height
                            picture.zoom=!picture.zoom
                            viewport.contentX=Math.max(0,Math.min(picture.width-viewport.width,fx*picture.width-viewport.width/2))
                            viewport.contentY=Math.max(0,Math.min(picture.height-viewport.height,fy*picture.height-viewport.height/2))
                        }
                    }
                }
                Basic.ScrollBar.vertical:Basic.ScrollBar {}
                Basic.ScrollBar.horizontal:Basic.ScrollBar {}
            }
            Label {anchors.centerIn:viewport;visible:!poster.preview;text:poster.message;width:parent.width;horizontalAlignment:Text.AlignHCenter;wrapMode:Text.Wrap}
            Row {anchors.horizontalCenter:parent.horizontalCenter;y:viewport.height+5;spacing:8
                Action {text:"‹";width:46;size:24;height:35;enabled:poster.page>0&&!poster.exporting;onClicked:poster.turn(poster.page-1)}
                Label {width:110;height:35;text:(poster.page+1)+" / "+poster.pages+" 张";horizontalAlignment:Text.AlignHCenter;font.bold:true}
                Action {text:"›";width:46;size:24;height:35;enabled:poster.page+1<poster.pages&&!poster.exporting;onClicked:poster.turn(poster.page+1)}
            }
            Rectangle {y:viewport.height+41;height:3;width:parent.width;visible:poster.exporting;color:root.line
                Rectangle {height:3;width:parent.width*poster.done/Math.max(1,poster.pages);color:root.yellow}
            }
            Label {y:viewport.height+44;height:30;width:parent.width;horizontalAlignment:Text.AlignHCenter;color:root.dim;font.pixelSize:12
                text:poster.preview?poster.message:""}
            Row {anchors.bottom:parent.bottom;anchors.horizontalCenter:parent.horizontalCenter;spacing:6
                Action {visible:poster.exporting;text:"停止生成";onClicked:poster.stop()}
                Action {visible:!poster.exporting&&!poster.android;width:Math.min(135,(right.width-12)/3);size:12;height:44
                    text:poster.destination?"打开目录":"复制本张";enabled:!poster.busy&&!!poster.preview
                    onClicked:if(poster.destination)poster.reveal();else poster.output(false)}
                readonly property real buttonWidth:Math.min(155,poster.android?(right.width-18)/4:(right.width-12)/3)
                Action {visible:!poster.exporting;width:parent.buttonWidth;size:13;height:44
                    text:"保存本张";enabled:!poster.busy&&!!poster.preview;onClicked:poster.output(true)}
                Action {visible:!poster.exporting;width:parent.buttonWidth;size:13;height:44
                    text:"保存全部";selected:!poster.android;enabled:!poster.busy&&!!poster.preview;onClicked:poster.exportAll(true)}
                Action {visible:!poster.exporting&&poster.android;width:parent.buttonWidth;size:13;height:44
                    text:"分享本张";enabled:!poster.busy&&!!poster.preview;onClicked:poster.output(false)}
                Action {visible:!poster.exporting&&poster.android;width:parent.buttonWidth;size:13;height:44
                    text:"分享全部";selected:true;enabled:!poster.busy&&!!poster.preview;onClicked:poster.exportAll(false)}
            }
        }
    }
}
