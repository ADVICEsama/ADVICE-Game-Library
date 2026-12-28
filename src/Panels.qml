import QtQuick
import QtQuick.Controls.Basic as Basic

Rectangle {
    id:modal
    property int panel:0
    property int group:0
    property int confirm:-1
    property bool nextSoftware:software
    readonly property var ids:catalog.profile.groups||[]
    signal pickSearch(string t)
    function open(which){group=0;panel=which;confirm=-1;content.contentY=0;forceActiveFocus()}
    function close(){panel=0;confirm=-1}
    visible:panel>0;color:"#900e1115"
    MouseArea {anchors.fill:parent;onClicked:modal.close()}
    Rectangle {
        transform:Arrival {id:enter;shown:modal.visible;durationMs:240;distance:7}
        opacity:0.72+enter.progress*.28
        width:modal.panel===2?490:660;height:Math.min(parent.height-44,modal.panel===2?678:724)
        anchors.centerIn:parent;color:root.sheet
        MouseArea {anchors.fill:parent}
        Row {height:3;width:parent.width
            Rectangle {height:3;width:parent.width*.5;color:root.yellow}
            Rectangle {height:3;width:parent.width*.25;color:"#00d5ff"}
            Rectangle {height:3;width:parent.width*.25;color:"#fc54f6"}
        }
        Label {x:22;y:14;height:38;font.pixelSize:21;font.bold:true;text:modal.panel===2?"网盘与 QQ 交流群":"浏览设置"}
        Command {symbol:"close";hint:"关闭";anchors.right:parent.right;anchors.rightMargin:16;y:14;onClicked:modal.close()}
        Flickable {
            id:content;x:22;y:68;width:parent.width-38;height:parent.height-y-14
            clip:true;boundsBehavior:Flickable.StopAtBounds
            contentHeight:(modal.panel===1?options.height:resources.height)+10
            Basic.ScrollBar.vertical:Basic.ScrollBar {width:6}
            component OptionRow:Item {
                id:item
                required property string title
                required property var choices
                required property int current
                signal choose(int i)
                width:options.width;height:40
                Label {height:38;text:item.title;font.bold:true}
                Row {anchors.right:parent.right;spacing:5
                    Repeater {
                        model:item.choices
                        Action {
                            required property string modelData
                            required property int index
                            text:modelData;selected:index===item.current;width:Math.max(90,implicitWidth)
                            onClicked:item.choose(index)
                        }
                    }
                }
            }
            Column {
                id:options;visible:modal.panel===1;width:content.width-10;spacing:10
                Command {symbol:"source";title:"导入加密游戏卡片";width:parent.width;onClicked:{modal.close();reader.open()}}
                Notice {includeSoftware:true;width:parent.width}
                Rectangle {width:parent.width;height:1;color:root.line}
                OptionRow {title:"主题";choices:["浅色","深色","跟随系统"];current:catalog.automaticTheme?2:catalog.dark?1:0;onChoose:i=>catalog.chooseTheme(i)}
                OptionRow {title:"运行模式";choices:["标准","低配"];current:root.lite?1:0;onChoose:i=>{root.lite=!!i;catalog.remember("lite",i)}}
                Label {text:"低配模式降低缩略图分辨率，保留标题过渡和全部浏览入口。";color:root.dim;font.pixelSize:13}
                OptionRow {title:"渲染方式";choices:["硬件加速","软件渲染"];current:modal.nextSoftware?1:0;onChoose:i=>{modal.nextSoftware=!!i;catalog.remember("software",i)}}
                Label {text:modal.nextSoftware!==software?"重新启动后切换渲染方式。":"显卡驱动不兼容或卡顿时，可尝试软件渲染。";color:root.dim;font.pixelSize:13}
                Rectangle {width:parent.width;height:1;color:root.line}
                OptionRow {title:"浏览方式";choices:["连续滚动","每页 24 部"];current:root.paged?1:0;onChoose:i=>{root.paged=!!i;catalog.remember("paged",i);root.apply()}}
                OptionRow {title:"封面密度";choices:["标准","紧凑","宽松"];current:root.density;onChoose:i=>{root.density=i;catalog.remember("density",i);root.changeMode(root.mode)}}
                OptionRow {title:"动画";choices:["完整","简洁","关闭"];current:catalog.motion;onChoose:i=>catalog.motion=i}
                OptionRow {title:"作品搜索";choices:["Google","Bing","百度"];current:root.engine;onChoose:i=>{root.engine=i;catalog.remember("engine",i)}}
                OptionRow {visible:catalog.canOnline;title:"在线图片";choices:["仅本地","允许加载"];current:root.online?1:0;onChoose:i=>{root.online=!!i;catalog.remember("online",i);root.apply()}}
                Rectangle {width:parent.width;height:1;color:root.line}
                Label {text:catalog.stats;color:root.dim}
                Flow {width:parent.width;spacing:5;visible:catalog.history.length>0
                    Repeater {model:catalog.history
                        Action {required property string modelData;text:modelData;width:Math.min(180,implicitWidth);onClicked:{modal.close();modal.pickSearch(text)}}
                    }
                }
                Action {text:"迁移旧版收藏与历史";enabled:catalog.migration!=="正在读取…";onClicked:catalog.importLegacy()}
                Label {width:parent.width;text:catalog.migration||"合并收藏、最近浏览和搜索历史。仅迁移时需要 WebView2。";color:root.dim;font.pixelSize:13}
                Row {spacing:6
                    Repeater {model:["清空搜索历史","清空最近浏览","清空收藏"]
                        Action {
                            required property int index
                            required property string modelData
                            text:modal.confirm===index?"确认清空？":modelData;danger:true
                            onClicked:{if(modal.confirm===index){catalog.clearLocal(index);modal.confirm=-1}else modal.confirm=index}
                        }
                    }
                }
                Rectangle {width:parent.width;height:1;color:root.line}
                Row {
                    visible:!standalone;spacing:8
                    Action {text:"打开管理端";pill:true;selected:true;onClicked:{modal.close();root.waitingManager=catalog.launch(true);if(!root.waitingManager)root.notify("找不到管理端")}}
                    Action {text:"刷新目录   F5";onClicked:{modal.close();root.refreshLibrary()}}
                }
            }
            Column {
                id:resources;visible:modal.panel===2;width:content.width-8;spacing:12
                Row {spacing:6;anchors.horizontalCenter:parent.horizontalCenter
                    Repeater {model:["quark","uc","baidu"]
                        Action {required property int index;required property string modelData;visible:!!catalog.drives[modelData];width:139;text:["夸克","UC","百度"][index]+"  ↗";onClicked:catalog.openLink(catalog.drives[modelData])}
                    }
                }
                Action {width:parent.width;visible:!!catalog.drives.code;text:"复制解压码   "+(catalog.drives.code||"");onClicked:root.copy(catalog.drives.code)}
                Rectangle {width:parent.width;height:1;color:root.line}
                Row {spacing:6;anchors.horizontalCenter:parent.horizontalCenter
                    Repeater {model:modal.ids
                        Action {required property int index;required property string modelData;selected:modal.group===index;width:139;text:modelData;onClicked:modal.group=index}
                    }
                }
                Image {visible:!!source.toString();width:316;height:316;anchors.horizontalCenter:parent.horizontalCenter;source:modal.panel===2&&(catalog.profile.qr||[]).includes(modal.ids[modal.group])?catalog.siteUrl+"assets/qq-"+modal.ids[modal.group]+".png":"";sourceSize.width:560;asynchronous:true;cache:false;fillMode:Image.PreserveAspectFit}
                Action {visible:modal.ids.length>0;text:"复制群号   "+(modal.ids[modal.group]||"");selected:true;pill:true;anchors.horizontalCenter:parent.horizontalCenter;onClicked:root.copy(modal.ids[modal.group])}
            }
        }
    }
}
