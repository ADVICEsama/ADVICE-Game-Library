import QtQuick
import QtQuick.Controls.Basic as Basic
Rectangle {
    id:mask;color:"#99111618"
    readonly property alias lastPage:lastButton
    readonly property alias shareButton:directShare
    readonly property alias previewButton:previewShare
    function goTo(page){
        if(page<0||page>=root.pageCount)return
        Qt.inputMethod.hide();root.go(page);root.back()
    }
    function sortItem(i){return sorts.itemAt(i)}
    function centered(){return Math.abs(box.x*2+box.width-mask.width)<=1&&Math.abs(box.y*2+box.height-mask.height)<=1}
    MouseArea {anchors.fill:parent;onClicked:root.back()}
    Rectangle {
        id:box
        transform:[Arrival {id:enter;lightweight:true;epoch:root.panel;distance:7;durationMs:240},Translate {id:shift}]
        NumberAnimation {id:rebound;target:shift;property:"x";to:0;duration:root.motionMode===2?0:root.lite?145:205;easing.type:Easing.OutCubic}
        property int direction:0
        property real fade:1
        SequentialAnimation {
            id:handoff
            ParallelAnimation {
                NumberAnimation {target:shift;property:"x";to:-box.direction*box.width*.45;duration:76;easing.type:Easing.OutQuad}
                NumberAnimation {target:box;property:"fade";to:0;duration:76;easing.type:Easing.InQuad}
            }
            ScriptAction {script:{
                root.show(root.opened+box.direction)
                shift.x=box.direction*box.width*.15
                rebound.restart()
            }}
            NumberAnimation {target:box;property:"fade";to:1;duration:110;easing.type:Easing.OutQuad}
        }
        function finishSwipe(dx,dy){
            const dir=dx<0?1:-1
            if(Math.abs(dx)>=Math.min(76,width*.17)&&Math.abs(dx)>Math.abs(dy)*1.5&&(dir>0?root.canNext:root.canPrevious)){
                if(root.motionMode===2){root.show(root.opened+dir);shift.x=0;return}
                direction=dir
                handoff.restart()
            }else rebound.restart()
        }
        Item {z:20;anchors.fill:parent
        PointHandler {
            target:null;enabled:root.panel===4&&!root.zoom&&!handoff.running
            property int axis:0
            property real startX:0
            property real dx:0
            property real dy:0
            property bool tracking:false
            onActiveChanged:{
                if(benchMode)console.log("swipeState",active,dx,dy,enabled,root.canNext);if(active){tracking=true;axis=0;dx=0;dy=0;startX=shift.x;rebound.stop()}
                else if(tracking){tracking=false;if(enabled&&axis===1)box.finishSwipe(dx,dy);else if(!handoff.running)rebound.restart()}
            }
            onPointChanged:{
                if(!tracking||!active||point.state===EventPoint.Released)return
                dx=point.scenePosition.x-point.scenePressPosition.x
                dy=point.scenePosition.y-point.scenePressPosition.y
                if(!axis&&Math.max(Math.abs(dx),Math.abs(dy))>=9)
                    axis=Math.abs(dx)>Math.abs(dy)*1.35?1:2
                if(axis!==1)return
                const canMove=dx<0?root.canNext:root.canPrevious
                const drag=Math.sign(dx)*Math.max(0,Math.abs(dx)-9)
                const limit=box.width*(canMove?.42:.10)
                shift.x=startX+limit*Math.tanh(drag*(canMove?1:.35)/limit)
            }
        }
        }
        opacity:(.72+.28*enter.progress)*fade
        width:Math.min(parent.width-20,root.panel===4?640:470)
        height:Math.min(parent.height-28,body.implicitHeight+68);anchors.centerIn:parent;color:root.sheet
        MouseArea {anchors.fill:parent}
        Row {width:parent.width;height:3
            Rectangle {width:parent.width*.5;height:3;color:root.yellow}
            Rectangle {width:parent.width*.25;height:3;color:"#00d5ff"}
            Rectangle {width:parent.width*.25;height:3;color:"#fc54f6"}
        }
        Rectangle {x:12;y:18;width:4;height:18;rotation:10;color:root.yellow}
        Label {x:25;y:8;height:38;font.bold:true;font.pixelSize:17;text:["","浏览设置","网盘与 QQ 交流群","排列方式","游戏详情","跳转页码"][root.panel]}
        Command {symbol:"close";hint:"关闭";width:44;height:44;anchors.right:parent.right;anchors.rightMargin:5;y:5;onClicked:root.back()}
        Flickable {
            id:scroller;x:10;y:54;width:parent.width-20;height:parent.height-y-9;clip:true
            contentHeight:body.implicitHeight+4;boundsBehavior:Flickable.StopAtBounds
            flickableDirection:Flickable.VerticalFlick;pixelAligned:false
            maximumFlickVelocity:root.glideLimit;flickDeceleration:root.coast
            Basic.ScrollBar.vertical:Basic.ScrollBar {width:5}
            readonly property string shownId:root.game.id||"";onShownIdChanged:{cancelFlick();contentY=0}
            Column {
                id:body;width:scroller.width;spacing:8
                component Options:Column {
                    id:opt;property string title;property var choices;property int selectedIndex;signal pick(int n)
                    width:body.width;spacing:4
                    Label {text:opt.title;height:24;font.bold:true}
                    Row {spacing:4
                        Repeater {model:opt.choices
                            Action {required property int index;required property string modelData;text:modelData;selected:opt.selectedIndex===index;size:13;width:(body.width+4)/opt.choices.length-4;onClicked:opt.pick(index)}
                        }
                    }
                }
                Column {visible:root.panel===1;width:parent.width;spacing:10
                    Options {title:"搜索栏";choices:["置顶","随页面收起"];selectedIndex:root.pinned?0:1;onPick:n=>root.pinSearch(n===0)}
                    Options {title:"刷新率";choices:["跟随系统","优先高刷"];selectedIndex:reader.high?1:0;onPick:n=>reader.refresh(n===1)}
                    Options {title:"主题";choices:["浅色","深色","跟随系统"];selectedIndex:catalog.automaticTheme?2:catalog.dark?1:0;onPick:n=>catalog.chooseTheme(n)}
                    Options {title:"运行模式";choices:["标准","低配"];selectedIndex:root.lite?1:0;onPick:n=>{root.lite=!!n;catalog.remember("lite",n)}}
                    Label {text:root.lite?"低配模式保留标题动效，减少图片解码开销。":"标准模式显示更清晰的缩略图。";width:parent.width;wrapMode:Text.Wrap;color:root.dim;font.pixelSize:12}
                    Options {title:"卡片大小";choices:["小号","标准","大号"];selectedIndex:root.scaleIndex;onPick:n=>root.setSize(n)}
                    Options {title:"浏览方式";choices:["连续滚动","每页 24 部"];selectedIndex:root.paged?1:0;onPick:n=>{root.paged=!!n;catalog.remember("paged",n);root.apply()}}
                    Options {title:"动画";choices:["完整","简洁","关闭"];selectedIndex:catalog.motion;onPick:n=>catalog.motion=n}
                    Options {title:"作品搜索";choices:["Google","Bing","百度"];selectedIndex:root.engine;onPick:n=>{root.engine=n;catalog.remember("engine",n)}}
                    Options {visible:catalog.canOnline;title:"在线图片";choices:["仅本地","允许在线"];selectedIndex:root.online?1:0;onPick:n=>{root.online=!!n;catalog.remember("online",n);root.apply()}}
                    Label {text:catalog.stats;height:28;color:root.dim}
                    Action {visible:Qt.platform.os==="android";text:"合并旧版收藏、最近浏览与搜索记录";width:body.width;size:13;enabled:catalog.migration!=="正在读取…";onClicked:catalog.importLegacy()}
                    Label {visible:!!text;text:catalog.migration;width:body.width;wrapMode:Text.Wrap;color:root.dim}
                    Repeater {model:catalog.history
                        Action {required property string modelData;text:modelData;width:body.width;onClicked:{query.text=text;root.apply();root.back()}}
                    }
                    Repeater {model:["清空搜索历史","清空最近浏览","清空收藏"]
                        Action {required property int index;required property string modelData;text:root.confirm===index?"再次点击确认":modelData;width:body.width;onClicked:{if(root.confirm===index){catalog.clearLocal(index);root.confirm=-1}else root.confirm=index}}
                    }
                }
                Column {id:drives;visible:root.panel===2;spacing:7;width:parent.width
                    Row {spacing:4
                        Repeater {model:["quark","uc","baidu"]
                            Action {required property int index;required property string modelData;visible:!!catalog.drives[modelData];width:(body.width+4)/3-4;size:12;text:(root.panel===4?"复制":"")+["夸克","UC","百度"][index]+(root.panel===2?" ↗":"");onClicked:root.panel===2?catalog.openLink(catalog.drives[modelData]):root.copy(catalog.drives[modelData])}
                        }
                    }
                    Action {visible:!!catalog.drives.code;text:"复制解压码   "+(catalog.drives.code||"");width:body.width;onClicked:root.copy(catalog.drives.code)}
                }
                Column {visible:root.panel===2&&root.groups.length>0;spacing:9;width:parent.width
                    Label {text:"复制群号搜索加入，或扫描下方可用的二维码";height:26;anchors.horizontalCenter:parent.horizontalCenter;font.pixelSize:13}
                    Options {title:"交流群";choices:root.groups;selectedIndex:root.qr;onPick:n=>root.qr=n}
                    Item {
                        visible:(catalog.profile.qr||[]).includes(root.groups[root.qr]);width:Math.min(320,body.width-6);height:width;anchors.horizontalCenter:parent.horizontalCenter;clip:true
                        Image {anchors.fill:parent;fillMode:Image.PreserveAspectFit;source:root.panel===2&&parent.visible?catalog.siteUrl+"assets/qq-"+root.groups[root.qr]+".png":"";asynchronous:true;cache:false;sourceSize.width:660}
                    }
                    Action {width:body.width;selected:true;pill:true;text:"复制群号   "+root.groups[root.qr];onClicked:root.copy(root.groups[root.qr])}
                }
                Repeater {id:sorts;model:root.panel===3?root.sorts:[]
                    Action {required property int index;required property string modelData;width:body.width;text:modelData;alignLeft:true;height:43;selected:index===root.sort
                        Glyph {visible:parent.selected;symbol:"check";ink:"#1b1e1b";anchors.right:parent.right;anchors.rightMargin:14;anchors.verticalCenter:parent.verticalCenter}
                        onClicked:{root.sort=index;root.apply();root.back()}}
                }
                Column {
                    id:details;visible:root.panel===4;spacing:8;width:parent.width
                    Item {width:parent.width;height:Math.max(72,caption.implicitHeight)
                        Label {id:caption;text:root.game.name||"";font.bold:true;font.pixelSize:18;wrapMode:Text.Wrap;width:parent.width-114}
                        Column {anchors.right:parent.right;spacing:4
                            Action {text:"#"+(root.game.number||"");width:106;height:45;size:22;selected:true;onClicked:root.copy(root.game.number)}
                            Label {width:106;text:root.game.source||"";font.pixelSize:12;horizontalAlignment:Text.AlignHCenter}
                        }
                    }
                    Item {width:parent.width;height:root.game.full?Math.min(265,width*.57):92
                        Image {id:coverPreview;x:38;width:parent.width-76;height:parent.height;source:root.game.images?(root.game.images[root.slide]||""):"";fillMode:Image.PreserveAspectFit;sourceSize.width:720;asynchronous:true}
                        Image {id:posterFallback;anchors.fill:coverPreview;source:coverPreview.status!==Image.Ready&&root.slide===0&&root.game.backup!==root.game.full?(root.game.backup||""):"";asynchronous:true;sourceSize.width:720;fillMode:Image.PreserveAspectFit}
                        Label {visible:!root.game.full||(coverPreview.status===Image.Error&&posterFallback.status!==Image.Ready);anchors.centerIn:parent;text:root.game.full?"预览图无法加载":"暂无封面"}
                        Item {anchors.fill:coverPreview;TapHandler {enabled:!!root.game.full;gesturePolicy:TapHandler.DragThreshold;onTapped:root.zoom=true}}
                        Action {text:"‹";size:26;height:72;width:34;anchors.verticalCenter:parent.verticalCenter;enabled:root.canPrevious;onClicked:root.show(root.opened-1)}
                        Action {text:"›";size:26;height:72;width:34;anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;enabled:root.canNext;onClicked:root.show(root.opened+1)}
                    }
                    Row {visible:!!root.game.images&&root.game.images.length>1;anchors.horizontalCenter:parent.horizontalCenter;spacing:10
                        Action {text:"上一张";enabled:root.multipleImages||root.canPrevious;onClicked:root.picture(-1)}
                        Label {height:38;text:(root.slide+1)+" / "+(root.game.images?root.game.images.length:0)}
                        Action {text:"下一张";enabled:root.multipleImages||root.canNext;onClicked:root.picture(1)}
                    }
                    Label {width:parent.width;wrapMode:Text.Wrap;text:(root.game.platform||"")+"   "+(root.game.id||"")+"   "+(root.game.rating>=0?"★ "+root.game.rating:"")+"   "+(root.game.tags||"");color:root.dim}
                    Row {spacing:4
                        Repeater {model:["quark","uc","baidu"]
                            Action {required property int index;required property string modelData;visible:!!catalog.drives[modelData];width:(body.width+4)/3-4;size:12;text:"复制"+["夸克","UC","百度"][index];onClicked:root.copy(catalog.drives[modelData])}
                        }
                    }
                    Action {visible:!!catalog.drives.code;text:"复制解压码   "+(catalog.drives.code||"");width:body.width;onClicked:root.copy(catalog.drives.code)}
                    Row {spacing:6
                        Command {id:directShare;symbol:"share";title:"分享到其他应用";size:13;extent:17;gap:5;height:46
                            width:body.width-previewShare.width-6;selected:true;onClicked:poster.shareNow(root.game,catalog.drives)}
                        Command {id:previewShare;symbol:"save";title:"预览与保存";size:12;extent:15;gap:4;height:46
                            width:Math.min(116,Math.floor(body.width*.40));onClicked:poster.show(root.game,catalog.drives)}
                    }
                    Row {spacing:4
                        Command {symbol:"copy";title:"复制文字";extent:14;gap:4;size:12;pill:true;width:body.width*.35;onClicked:root.copy("#"+root.game.number+" "+root.game.name)}
                        Command {symbol:"search";title:"搜索作品";extent:14;gap:4;size:12;width:body.width*.35;onClicked:catalog.search(root.game.name,root.engine)}
                        Action {text:root.game.favorite?"已收藏":"收藏";selected:!!root.game.favorite;size:12;width:body.width*.30-8;onClicked:root.favorite(root.opened)}
                    }
                    Repeater {model:[root.game.aliases||"",root.game.note||"",root.game.summary||""]
                        Label {required property string modelData;visible:!!text;text:modelData;width:body.width;wrapMode:Text.Wrap;elide:Text.ElideNone;lineHeight:1.3}
                    }
                    Command {symbol:"edit";title:"编辑游戏";height:46;width:body.width;onClicked:root.startEdit(root.game.id,false)}
                    Command {symbol:"copy";title:"复制名称";flat:true;onClicked:root.copy(root.game.name)}
                    Command {symbol:"share";visible:!!root.game.website;title:"打开作品网站";onClicked:catalog.openLink(root.game.website)}
                    Repeater {model:root.game.links||[];Action {required property var modelData;width:body.width;text:modelData.title+" ↗";onClicked:catalog.openLink(modelData.url)}}
                }
                Column {visible:root.panel===5;spacing:10;width:parent.width
                    Label {width:parent.width;color:root.dim;text:"当前第 "+(catalog.page+1)+" 页   /   共 "+root.pageCount+" 页"}
                    Row {spacing:8;width:parent.width
                        Basic.TextField {id:jump;width:parent.width-92;height:44
                            color:root.ink;placeholderText:"输入页码";placeholderTextColor:root.dim
                            renderType:Text.QtRendering;horizontalAlignment:TextInput.AlignHCenter
                            background:Rectangle {color:root.sheet;border.color:jump.text&&!jump.acceptableInput?"#d85047":jump.activeFocus?root.ink:root.line}
                            inputMethodHints:Qt.ImhDigitsOnly;validator:IntValidator{bottom:1;top:root.pageCount}
                            onAccepted:mask.goTo(Number(text)-1)}
                        Action {text:"跳转";width:84;height:44;selected:true;enabled:jump.acceptableInput;onClicked:mask.goTo(Number(jump.text)-1)}
                    }
                    Row {spacing:8;width:parent.width
                        Action {text:"首页";height:44;width:(parent.width-8)/2;enabled:catalog.page>0;onClicked:mask.goTo(0)}
                        Action {id:lastButton;text:"末页";height:44;width:(parent.width-8)/2;enabled:catalog.page+1<root.pageCount;onClicked:mask.goTo(root.pageCount-1)}
                    }
                }
            }
        }
    }
    Rectangle {visible:root.zoom;anchors.fill:parent;color:"#f0101214"
        Image {anchors.fill:parent;source:root.zoom&&large.status!==Image.Ready&&root.slide===0&&root.game.backup!==root.game.full?(root.game.backup||""):"";id:zoomFallback;sourceSize.width:720;asynchronous:true;fillMode:Image.PreserveAspectFit}
        Label {anchors.centerIn:parent;color:"white";visible:root.zoom&&(!root.game.full||(large.status===Image.Error&&zoomFallback.status!==Image.Ready));text:root.game.full?"预览图无法加载":"暂无封面"}
        Image {id:large;anchors.fill:parent;source:root.zoom&&root.game.images?(root.game.images[root.slide]||""):"";sourceSize.width:root.lite?1280:2048;asynchronous:true;fillMode:Image.PreserveAspectFit}
        MouseArea {anchors.fill:parent;onClicked:root.back()}
        Action {text:"‹";anchors.verticalCenter:parent.verticalCenter;height:64;enabled:root.multipleImages||root.canPrevious;onClicked:root.picture(-1)}
        Action {text:"›";anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;height:64;enabled:root.multipleImages||root.canNext;onClicked:root.picture(1)}
        Command {symbol:"close";title:"关闭";anchors.right:parent.right;onClicked:root.back()}
    }
}
