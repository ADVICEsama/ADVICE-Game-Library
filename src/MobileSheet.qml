import QtQuick
import QtQuick.Controls.Basic as Basic
Rectangle {
    id:mask;color:Qt.rgba(.067,.086,.094,.6*enter.opacity)
    readonly property alias favoriteButton:sheetStar
    readonly property alias navigation:phoneTabs
    readonly property alias lastPage:lastButton
    readonly property alias driveBar:gameLinks
    readonly property alias shareButton:directShare
    readonly property alias previousGame:prevGame
    readonly property alias nextGame:nextGameButton
    readonly property alias previewButton:previewShare
    readonly property bool swiping:touch.tracking||handoff.running
    readonly property bool settling:recover.running||rebound.running
    function dismiss(){
        handoff.stop()
        recover.stop()
        rebound.stop()
        enter.leave()
    }
    function present(direction){
        if(enter.leaving){
            enter.play()
            rebound.restart()
            recover.restart()
        }
        turn.run(direction)
    }
    function goTo(page){
        if(page<0||page>=root.pageCount)return
        Qt.inputMethod.hide();root.go(page);root.back()
    }
    function sortItem(i){return sorts.itemAt(i)}
    function centered(){return Math.abs(box.x*2+box.width-mask.width)<=1&&Math.abs(box.y*2+box.height-mask.height)<=1}
    MouseArea {anchors.fill:parent;onClicked:mask.dismiss()}
    Rectangle {
        id:box
        transform:[Arrival {id:enter;lightweight:true;epoch:root.panel;dialog:true;onDeparted:root.back()},Translate {id:shift}]
        NumberAnimation {id:rebound;target:shift;property:"x";to:0;duration:root.motionMode===2?0:root.lite?145:205;easing.type:Easing.OutCubic}
        property int direction:0
        property real fade:1
        // Only the outgoing cover owns the gesture. A reverse drag may take over
        // as soon as the next game is installed, before the fade-in has finished.
        NumberAnimation {id:recover;target:box;property:"fade";to:1;duration:110;easing.type:Easing.OutQuad}
        SequentialAnimation {
            id:handoff
            ParallelAnimation {
                NumberAnimation {target:shift;property:"x";to:-box.direction*box.width*.45;duration:76;easing.type:Easing.OutQuad}
                NumberAnimation {target:box;property:"fade";to:0;duration:76;easing.type:Easing.InQuad}
            }
            ScriptAction {script:{
                root.switchGame(root.opened+box.direction,true)
                shift.x=box.direction*box.width*.15
                rebound.restart()
                recover.restart()
            }}
        }
        function finishSwipe(dx,dy){
            const dir=dx<0?1:-1
            if(Math.abs(dx)>=Math.min(76,width*.17)&&Math.abs(dx)>Math.abs(dy)*1.5&&(dir>0?root.canNext:root.canPrevious)){
                if(root.motionMode===2||root.lite){
                    root.switchGame(root.opened+dir,true)
                    shift.x=0;fade=1;return
                }
                recover.stop()
                direction=dir
                handoff.restart()
            }else rebound.restart()
        }
        Item {z:20;anchors.fill:parent
        PointHandler {
            id:touch
            target:null;enabled:root.panel===4&&!root.zoom&&!handoff.running&&!enter.leaving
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
        enabled:!enter.leaving
        // During handoff the old controls must not act on the incoming record.
        MouseArea {anchors.fill:parent;z:21;visible:handoff.running;acceptedButtons:Qt.AllButtons}
        opacity:enter.opacity*fade
        width:Math.min(parent.width-20,root.panel===4?640:470)
        height:Math.min(parent.height-28,root.panel===1?625:body.implicitHeight+68);anchors.centerIn:parent;color:root.sheet
        MouseArea {anchors.fill:parent}
        Row {width:parent.width;height:3
            Rectangle {width:parent.width*.5;height:3;color:root.yellow}
            Rectangle {width:parent.width*.25;height:3;color:"#00d5ff"}
            Rectangle {width:parent.width*.25;height:3;color:"#fc54f6"}
        }
        Rectangle {x:12;y:18;width:4;height:18;rotation:10;color:root.yellow}
        Label {x:25;y:8;height:38;font.bold:true;font.pixelSize:17;text:["","浏览设置",root.resourceTitle,"排列方式","游戏详情","跳转页码"][root.panel]}
        Command {symbol:"close";hint:"关闭";width:44;height:44;anchors.right:parent.right;anchors.rightMargin:5;y:5;onClicked:mask.dismiss()}
        SettingsNav {
            id:phoneTabs;compact:true;visible:root.panel===1;x:10;y:54;width:parent.width-20
            sections:[["外观","theme",""],["浏览","library",""],["记录","clock",""]]
            onPicked:n=>{root.confirm=-1;scroller.cancelFlick();scroller.contentY=0}
        }
        Flickable {
            id:scroller;x:10;y:phoneTabs.visible?phoneTabs.y+phoneTabs.height+4:54;width:parent.width-20;height:parent.height-y-9;clip:true
            contentHeight:body.implicitHeight+4;boundsBehavior:Flickable.StopAtBounds
            flickableDirection:Flickable.VerticalFlick;pixelAligned:false
            maximumFlickVelocity:root.glideLimit;flickDeceleration:root.coast
            Basic.ScrollBar.vertical:Basic.ScrollBar {width:5}
            readonly property string shownId:root.game.id||"";onShownIdChanged:{cancelFlick();contentY=0}
            Column {
                id:body;width:scroller.width;spacing:8
                transform:ContentTurn {id:turn}
                opacity:turn.alpha
                component Options:SettingRow {
                    id:opt;property var choices;property int selectedIndex;signal pick(int n)
                    SettingsSwitch {choices:opt.choices;current:opt.selectedIndex;onPicked:i=>opt.pick(i)}
                }
                SettingsGroup {visible:root.panel===1&&phoneTabs.current===0;heading:"界面外观"
                    Options {order:1;title:"主题";choices:["浅色","深色","跟随系统"];selectedIndex:catalog.automaticTheme?2:catalog.dark?1:0;onPick:n=>catalog.chooseTheme(n)}
                    Options {order:2;title:"运行模式";detail:root.lite?"低配模式保留标题动效，减少图片解码开销。":"标准模式显示更清晰的缩略图。";choices:["标准","低配"];selectedIndex:root.lite?1:0;onPick:n=>{root.lite=!!n;catalog.remember("lite",n)}}
                    Options {order:3;title:"动画";choices:["完整","简洁","关闭"];selectedIndex:catalog.motion;onPick:n=>catalog.motion=n}
                    Options {order:4;title:"刷新率";choices:["跟随系统","优先高刷"];selectedIndex:reader.high?1:0;onPick:n=>reader.refresh(n===1)}
                }
                SettingsGroup {visible:root.panel===1&&phoneTabs.current===1;heading:"目录浏览"
                    Options {order:1;title:"搜索栏";choices:["置顶","随页面收起"];selectedIndex:root.pinned?0:1;onPick:n=>root.pinSearch(n===0)}
                    Options {order:2;title:"卡片大小";choices:["小号","标准","大号"];selectedIndex:root.scaleIndex;onPick:n=>root.setSize(n)}
                    Options {order:3;title:"浏览方式";choices:["连续滚动","每页 24 部"];selectedIndex:root.paged?1:0;onPick:n=>{root.paged=!!n;catalog.remember("paged",n);root.apply()}}
                    Options {order:4;title:"作品搜索";choices:["Google","Bing","百度"];selectedIndex:root.engine;onPick:n=>{root.engine=n;catalog.remember("engine",n)}}
                    Options {order:5;visible:catalog.canOnline;title:"在线图片";choices:["仅本地","允许在线"];selectedIndex:root.online?1:0;onPick:n=>{root.online=!!n;catalog.remember("online",n);root.apply()}}
                }
                SettingsGroup {visible:root.panel===1&&phoneTabs.current===2;heading:"本地记录"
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
                    DriveLinks {stacked:!root.wide;width:body.width;group:root.showDrives?catalog.drives:{}}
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
                        Label {id:caption;text:root.game.name||"";font.bold:true;font.pixelSize:21;wrapMode:Text.Wrap;width:parent.width-114}
                        Column {anchors.right:parent.right;spacing:4
                            Action {text:"#"+(root.game.number||"");width:106;height:45;size:22;selected:true;onClicked:root.copy(root.game.number)}
                            Label {width:106;text:root.game.source||"";font.pixelSize:12;horizontalAlignment:Text.AlignHCenter}
                        }
                    }
                    Item {width:parent.width;height:root.game.full?Math.min(265,width*.57):92
                        Image {id:coverPreview;x:48;width:parent.width-96;height:parent.height;source:root.game.images?(root.game.images[root.slide]||""):"";fillMode:Image.PreserveAspectFit;sourceSize.width:720;asynchronous:true}
                        Image {id:posterFallback;anchors.fill:coverPreview;source:coverPreview.status!==Image.Ready&&root.slide===0&&root.game.backup!==root.game.full?(root.game.backup||""):"";asynchronous:true;sourceSize.width:720;fillMode:Image.PreserveAspectFit}
                        Label {visible:!root.game.full||(coverPreview.status===Image.Error&&posterFallback.status!==Image.Ready);anchors.centerIn:parent;text:root.game.full?"预览图无法加载":"暂无封面"}
                        Item {anchors.fill:coverPreview;TapHandler {enabled:!!root.game.full;gesturePolicy:TapHandler.DragThreshold;onTapped:root.zoom=true}}
                        GameStep {id:prevGame;direction:-1;width:48;height:Math.min(92,parent.height);anchors.verticalCenter:parent.verticalCenter
                            enabled:root.canPrevious;onClicked:root.show(root.opened-1)}
                        GameStep {id:nextGameButton;direction:1;width:48;height:Math.min(92,parent.height);anchors.verticalCenter:parent.verticalCenter
                            enabled:root.canNext;onClicked:root.show(root.opened+1)}
                    }
                    Row {visible:!!root.game.images&&root.game.images.length>1;anchors.horizontalCenter:parent.horizontalCenter;spacing:10
                        Action {text:"上一张";enabled:root.multipleImages||root.canPrevious;onClicked:root.picture(-1)}
                        Label {height:38;text:(root.slide+1)+" / "+(root.game.images?root.game.images.length:0)}
                        Action {text:"下一张";enabled:root.multipleImages||root.canNext;onClicked:root.picture(1)}
                    }
                    Label {width:parent.width;wrapMode:Text.Wrap;text:(root.game.platform||"")+"   "+(root.game.id||"")+"   "+(root.game.rating>=0?"★ "+root.game.rating:"")+"   "+(root.game.tags||"");color:root.dim}
                    Item {
                        visible:!gameLinks.stacked&&(gameLinks.items>0||!!codeButton.code)
                        width:parent.width;height:codeButton.code?44:26
                        Label {id:downloadTitle;height:parent.height;text:"网盘下载   /   DOWNLOAD";font.bold:true;font.pixelSize:13}
                        Rectangle {
                            x:downloadTitle.width+12;height:1;color:root.line;anchors.verticalCenter:parent.verticalCenter
                            width:Math.max(0,(codeButton.visible?codeButton.x-6:parent.width)-x)
                        }
                        Action {
                            id:codeButton
                            readonly property string code:gameLinks.downloads?.code||""
                            visible:!!code;flat:true;anchors.right:parent.right;height:parent.height
                            width:Math.max(0,Math.min(parent.width-downloadTitle.width-24,codeValue.x+codeValue.implicitWidth+copyMark.width+16))
                            Accessible.name:"复制解压码 "+code
                            border.width:activeFocus?1:0
                            border.color:root.ink
                            Label {id:codeLabel;x:8;height:parent.height;text:"解压码";font.pixelSize:13;color:root.dim}
                            Label {
                                id:codeValue;x:codeLabel.x+codeLabel.width+8;width:Math.max(0,copyMark.x-x-8);height:parent.height
                                text:codeButton.code;font.bold:true;font.pixelSize:15;elide:Text.ElideMiddle
                            }
                            Glyph {id:copyMark;symbol:"copy";width:16;anchors.right:parent.right;anchors.rightMargin:8;anchors.verticalCenter:parent.verticalCenter}
                            onClicked:root.copy(code)
                        }
                    }
                    DriveLinks {
                        id:gameLinks;stacked:!root.wide;detailStyle:true;width:body.width;copyLink:true
                        readonly property var downloads:root.game.download||catalog.drives
                        group:stacked?downloads:({entries:downloads?.entries||[]})
                    }
                    Row {spacing:8;anchors.horizontalCenter:parent.horizontalCenter
                        ShareAction {
                            id:directShare;text:width<210?"分享图片":"分享到其他应用";textSize:14
                            Accessible.name:"分享图片到其他应用"
                            width:body.width-previewShare.width-12;onClicked:poster.shareNow(root.game,catalog.drives)
                        }
                        Command {id:previewShare;pill:true;symbol:"save";title:"预览与保存";size:12;extent:15;gap:4;height:48
                            width:Math.min(116,Math.floor(body.width*.40));onClicked:poster.show(root.game,catalog.drives)}
                    }
                    Row {spacing:4
                        Command {symbol:"copy";title:"复制文字";extent:14;gap:4;size:12;pill:true;width:body.width*.35;onClicked:root.copy("#"+root.game.number+" "+root.game.name)}
                        Command {symbol:"search";title:"搜索作品";pill:true;extent:14;gap:4;size:12;width:body.width*.35;onClicked:catalog.search(root.game.name,root.engine)}
                        Action {
                            id:sheetStar;pill:true;selected:!!root.game.favorite;width:body.width*.30-8
                            Accessible.name:selected?"取消收藏":"收藏"
                            onClicked:root.favorite(root.opened,phoneStar)
                            Row {
                                anchors.centerIn:parent;spacing:4
                                FavoriteStar {id:phoneStar;gameKey:root.game.id||"";solid:sheetStar.selected;ink:starCaption.color;width:16;anchors.verticalCenter:parent.verticalCenter}
                                Label {id:starCaption;visible:sheetStar.width>=63;text:sheetStar.selected?"已收藏":"收藏";height:24;font.bold:true;font.pixelSize:12;color:sheetStar.selected?"#202622":root.ink}
                            }
                        }
                    }
                    Rectangle {
                        visible:!!(root.game.aliases||root.game.note||root.game.summary)
                        width:167;height:31;color:root.ink
                        Rectangle {width:5;height:parent.height;color:root.yellow}
                        Label {x:14;height:parent.height;text:"游戏简介   /   STORY";font.bold:true;color:root.sheet}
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
        opacity:largeIn.opacity
        transform:Arrival {id:largeIn;shown:root.zoom;distance:5;durationMs:150}
        Image {anchors.fill:parent;source:root.zoom&&large.status!==Image.Ready&&root.slide===0&&root.game.backup!==root.game.full?(root.game.backup||""):"";id:zoomFallback;sourceSize.width:720;asynchronous:true;fillMode:Image.PreserveAspectFit}
        Label {anchors.centerIn:parent;color:"white";visible:root.zoom&&(!root.game.full||(large.status===Image.Error&&zoomFallback.status!==Image.Ready));text:root.game.full?"预览图无法加载":"暂无封面"}
        Image {id:large;anchors.fill:parent;source:root.zoom&&root.game.images?(root.game.images[root.slide]||""):"";sourceSize.width:root.lite?1280:2048;asynchronous:true;fillMode:Image.PreserveAspectFit}
        MouseArea {anchors.fill:parent;onClicked:root.back()}
        Action {text:"‹";anchors.verticalCenter:parent.verticalCenter;height:64;enabled:root.multipleImages||root.canPrevious;onClicked:root.picture(-1)}
        Action {text:"›";anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;height:64;enabled:root.multipleImages||root.canNext;onClicked:root.picture(1)}
        Command {symbol:"close";title:"关闭";anchors.right:parent.right;onClicked:root.back()}
    }
}
