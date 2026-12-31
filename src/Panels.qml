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
    function open(which){
        group=0;browserTabs.reset()
        panel=which;enter.play();confirm=-1;content.cancelFlick();content.contentY=0;forceActiveFocus()
    }
    function close(){confirm=-1;if(panel>0)enter.leave()}
    readonly property alias navigation:browserTabs
    visible:panel>0;color:Qt.rgba(.055,.067,.082,.565*enter.opacity)
    MouseArea {anchors.fill:parent;onClicked:modal.close()}
    Rectangle {
        id:box
        transform:Arrival {id:enter;shown:modal.visible;dialog:true;onDeparted:modal.panel=0}
        enabled:!enter.leaving
        opacity:enter.opacity
        width:Math.min(parent.width-50,modal.panel===2?490:940)
        height:Math.min(parent.height-44,modal.panel===2?678:740)
        anchors.centerIn:parent;color:root.sheet
        MouseArea {anchors.fill:parent}
        Row {height:3;width:parent.width
            Rectangle {height:3;width:parent.width*.5;color:root.yellow}
            Rectangle {height:3;width:parent.width*.25;color:"#00d5ff"}
            Rectangle {height:3;width:parent.width*.25;color:"#fc54f6"}
        }
        Label {x:22;y:14;height:38;font.pixelSize:21;font.bold:true;text:modal.panel===2?root.resourceTitle:"浏览设置"}
        Command {symbol:"close";hint:"关闭";anchors.right:parent.right;anchors.rightMargin:16;y:14;onClicked:modal.close()}
        SettingsNav {
            id:browserTabs;y:60;x:22;width:parent.width-44;visible:modal.panel===1
            sections:[["界面外观","theme","主题 浅色 深色 动画 运行模式 渲染方式 低配 硬件 性能"],
                      ["目录浏览","library","封面密度 浏览方式 翻页 滚动 作品搜索 在线图片"],
                      ["游戏库","source","书架 切换 导入卡片 在线更新 刷新目录 管理端 公告 声明 另存为 卡片包密码"],
                      ["本地记录","clock","迁移 收藏 历史 最近浏览 清空 搜索记录"]]
            onPicked:n=>{modal.confirm=-1;content.cancelFlick();content.contentY=0}
        }
        Flickable {
            id:content;x:22;y:browserTabs.visible?browserTabs.y+browserTabs.height+5:68;width:parent.width-38;height:parent.height-y-14
            clip:true;boundsBehavior:Flickable.StopAtBounds
            contentHeight:(modal.panel===1?options.height:resources.height)+10
            Basic.ScrollBar.vertical:Basic.ScrollBar {width:6}
            component OptionRow:SettingRow {
                id:option
                required property var choices
                required property int current
                signal choose(int i)
                ratio:.43
                SettingsSwitch {choices:option.choices;current:option.current;onPicked:i=>option.choose(i)}
            }
            Column {
                id:options;visible:modal.panel===1;width:content.width-10;spacing:10
                SettingsGroup {visible:browserTabs.current===0;heading:"界面外观";marker:"01  /  DISPLAY"
                    OptionRow {order:1;detail:"选择固定配色，或随系统自动切换。";title:"主题";choices:["浅色","深色","跟随系统"];current:catalog.automaticTheme?2:catalog.dark?1:0;onChoose:i=>catalog.chooseTheme(i)}
                    OptionRow {order:2;detail:"低配模式减少图片解码开销，保留标题和选中反馈。";title:"运行模式";choices:["标准","低配"];current:root.lite?1:0;onChoose:i=>{root.lite=!!i;catalog.remember("lite",i)}}
                    OptionRow {order:3;detail:"控制页面、分类和弹窗的过渡效果。";title:"动画";choices:["完整","简洁","关闭"];current:catalog.motion;onChoose:i=>catalog.motion=i}
                    OptionRow {order:4;detail:modal.nextSoftware!==software?"重启后应用新的渲染方式。":"显卡驱动不兼容时，可尝试软件渲染。";title:"渲染方式";choices:["硬件加速","软件渲染"];current:modal.nextSoftware?1:0;onChoose:i=>{modal.nextSoftware=!!i;catalog.remember("software",i)}}
                }
                SettingsGroup {visible:browserTabs.current===1;heading:"目录浏览";marker:"02  /  BROWSE"
                    OptionRow {order:1;detail:"连续浏览全部作品，或按页查看。";title:"浏览方式";choices:["连续滚动","每页 24 部"];current:root.paged?1:0;onChoose:i=>{root.paged=!!i;catalog.remember("paged",i);root.apply()}}
                    OptionRow {order:2;detail:"调整目录中每行显示的卡片数量。";title:"封面密度";choices:["标准","紧凑","宽松"];current:root.density;onChoose:i=>{root.density=i;catalog.remember("density",i);root.changeMode(root.mode)}}
                    OptionRow {order:3;detail:"从游戏详情搜索作品时使用的搜索引擎。";title:"作品搜索";choices:["Google","Bing","百度"];current:root.engine;onChoose:i=>{root.engine=i;catalog.remember("engine",i)}}
                    OptionRow {order:4;detail:"允许从卡片包指定的地址加载图片。";visible:catalog.canOnline;title:"在线图片";choices:["仅本地","允许加载"];current:root.online?1:0;onChoose:i=>{root.online=!!i;catalog.remember("online",i);root.apply()}}
                }
                SettingsGroup {visible:browserTabs.current===2;heading:"游戏库";marker:"03  /  LIBRARY"
                    SettingRow {title:"我的书架";detail:"切换游戏库、跨库搜索或恢复更新前的版本。"
                        Command {symbol:"library";title:"我的书架";width:parent.width;onClicked:{modal.close();root.openShelf()}}
                    }
                    SettingRow {title:"更新游戏库";detail:"从本地导入 .mmcards，或连接服务器获取更新。"
                        Command {symbol:"source";title:"导入卡片 / 在线更新";width:parent.width;onClicked:{modal.close();reader.open()}}
                    }
                    SettingRow {title:"卡片包文件";detail:reader.canSaveAs?"另存当前库，或为已有文件设置、修改、删除密码。":"可直接管理已有文件的密码。导入卡片包后可另存当前库。";stacked:true
                        Row {width:parent.width;spacing:8
                            Action {text:"另存为…";width:(parent.width-8)/2;height:44;enabled:reader.canSaveAs&&!reader.busy;onClicked:root.managePack(true)}
                            Action {text:"管理密码";width:(parent.width-8)/2;height:44;enabled:!reader.busy;onClicked:root.managePack(false)}
                        }
                    }
                    SettingRow {visible:!standalone;title:"本地游戏库";detail:"管理本机游戏资料，或重新读取目录。";order:2;ratio:.45
                        Row {width:parent.width;spacing:6
                            Action {width:(parent.width-6)/2;text:"打开管理端";onClicked:{modal.close();root.waitingManager=catalog.launch(true);if(!root.waitingManager)root.notify("找不到管理端")}}
                            Action {width:(parent.width-6)/2;text:"刷新目录   F5";onClicked:{modal.close();root.refreshLibrary()}}
                        }
                    }
                    Notice {includeSoftware:true;width:parent.width}
                }
                SettingsGroup {visible:browserTabs.current===3;heading:"本地记录";marker:"04  /  HISTORY"
                    SettingRow {title:"搜索记录";detail:catalog.stats;stacked:true
                        Flow {width:parent.width;spacing:5
                            Label {visible:!catalog.history.length;text:"暂无搜索记录";color:root.dim}
                            Repeater {model:catalog.history
                                Action {required property string modelData;text:modelData;width:Math.min(180,implicitWidth);onClicked:{modal.close();modal.pickSearch(text)}}
                            }
                        }
                    }
                    SettingRow {title:"迁移旧版数据";order:2;detail:catalog.migration||"合并收藏、最近浏览和搜索历史。仅迁移时需要 WebView2。"
                        Action {text:"迁移旧版收藏与历史";width:parent.width;enabled:catalog.migration!=="正在读取…";onClicked:catalog.importLegacy()}
                    }
                    SettingRow {title:"清理本地数据";order:3;detail:"再次点击同一项确认清空。";ratio:.55
                        Flow {width:parent.width;spacing:6
                            Repeater {model:["清空搜索历史","清空最近浏览","清空收藏"]
                                Action {
                                    required property int index
                                    required property string modelData
                                    text:modal.confirm===index?"确认清空？":modelData;danger:true
                                    onClicked:{if(modal.confirm===index){catalog.clearLocal(index);modal.confirm=-1}else modal.confirm=index}
                                }
                            }
                        }
                    }
                }
            }
            Column {
                id:resources;visible:modal.panel===2;width:content.width-8;spacing:12
                DriveLinks {width:parent.width;group:root.showDrives?catalog.drives:{}}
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
