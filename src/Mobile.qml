import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Window
Window {
    id:root
    FavoriteBurst {id:burst}
    Loader {id:shareWindow;active:(!!poster && poster.opened);anchors.fill:parent;z:9900;source:active?(poster.batch?"BatchPoster.qml":"Share.qml"):"";focus:active}
    Timer {
        running:benchMode&&Qt.application.arguments.includes("--test-share")
        interval:200;repeat:true;property int ticks:0
        onTriggered:{
            if(++ticks>100){Qt.exit(89);return}
            if((!!poster && poster.opened))return
            let row=catalog.get(0)
            if(!row.id)return
            if(Qt.application.arguments.includes("--test-batch")){
                picker.picking=true
                for(let i=0;i<5;i++)picker.toggle(i)
                picker.share()
            }else{
                root.show(0)
                if(Qt.application.arguments.includes("--test-preview"))sheetLoader.item.previewButton.clicked()
                else sheetLoader.item.shareButton.clicked()
            }
        }
    }
    visible:true;width:390;height:844
    color:catalog.dark?"#17191b":"#e3e5df"
    readonly property color yellow:"#ffef01"
    readonly property color sheet:catalog.dark?"#24272a":"#f4f5f1"
    readonly property color ink:catalog.dark?"#f2f3ed":"#20241f"
    readonly property color dim:catalog.dark?"#b2b8ba":"#586258"
    readonly property color hover:catalog.dark?"#34393c":"#d6dbd3"
    readonly property color line:catalog.dark?"#454b4d":"#c6cbc3"
    readonly property bool wide:width>=700||width>=510&&width/height>=.78&&height>=480
    property bool lite:!!catalog.option("lite",0)
    property bool online:!!catalog.option("online",1)
    property bool paged:!!catalog.option("paged",1)
    property int mode:catalog.option("mode",0)
    property int scaleIndex:catalog.option("scale",1)
    property int engine:catalog.option("engine",1)
    readonly property int motionMode:catalog.motion
    property int tab:0
    readonly property int filterCount:chosen.length+Number(pc)+Number(android)+(cover?1:0)
    function openSheet(n){
        query.focus=false;Qt.inputMethod.hide();panel=n
    }
    onWideChanged:{expanded=false;if(list&&flow)top();flowLayout.restart()}
    Timer {id:flowLayout;interval:70;onTriggered:flow.reflow()}
    property int sort:8
    property bool profile:false
    property bool pinned:!!catalog.option("pinSearch",1)
    readonly property real travel:header.height-(pinned?46:0)
    function navigate(n){
        if(n===4){profile=true;query.focus=false;Qt.inputMethod.hide();return}
        profile=false
        if(n===2&&tab!==2){previousSort=sort;sort=0}
        else if(n!==2&&tab===2&&sort===0)sort=previousSort
        tab=n;apply()
    }
    property int previousSort:8
    function pinSearch(on){
        const distance=cardTravel
        changingViewport=true;pinned=on;catalog.remember("pinSearch",on?1:0)
        const view=mode===3?flow:list
        topOffset=Math.min(topOffset,travel)
        const start=view.originY-view.topMargin
        view.contentY=Math.min(start+distance+topOffset,Math.max(start,view.originY+view.contentHeight-view.height))
        lastScroll=view.contentY-start;changingViewport=false
    }
    property int panel:0
    property int cover:0
    property int revision:0
    property bool pc:false
    property bool android:false
    property bool collapsed:!!catalog.option("folded",0)
    property real topOffset:0
    readonly property bool isGliding:list.moving||flow.moving
    onIsGlidingChanged:if(isGliding)burst.active=false
    property real lastScroll:0
    property bool changingViewport:false
    readonly property real cardTravel:Math.max(0,lastScroll-topOffset)
    readonly property int glideLimit:Math.max(2600,Math.min(4400,height*4))
    readonly property int coast:root.lite?2500:2300
    function resetTop(){topOffset=0;lastScroll=0}
    Component.onCompleted:top()
    // The view keeps a fixed scene position and viewport size. The first
    // header.height pixels of native scroll travel are reserved for the toolbar.
    function followScroll(view){
        if(!view.visible||changingViewport)return
        const distance=Math.max(0,view.contentY-view.originY+view.topMargin)
        const delta=distance-lastScroll
        lastScroll=distance
        const next=expanded?0:Math.min(distance,travel,Math.max(0,topOffset+delta))
        if(next!==topOffset)topOffset=next
    }
    property bool expanded:false
    // Opening filters changes the viewport. Preserve the first visible row.
    function toggleFilters(){
        const view=mode===3?flow:list
        view.cancelFlick()
        const saved=cardTravel
        changingViewport=true
        expanded=!expanded
        topOffset=0
        const start=view.originY-view.topMargin
        view.contentY=Math.min(start+saved,Math.max(start,view.originY+view.contentHeight-view.height))
        lastScroll=Math.max(0,view.contentY-start)
        changingViewport=false
    }
    property var chosen:[]
    property int qr:0
    property int confirm:-1
    property int opened:-1
    readonly property bool canPrevious:opened>0||(paged&&catalog.page>0)
    readonly property bool canNext:opened+1<catalog.count||(paged&&(catalog.page+1)*catalog.pageSize<catalog.total)
    readonly property bool multipleImages:!!game.images&&game.images.length>1
    property bool pendingSearch:false
    onOpenedChanged:if(opened<0&&pendingSearch){pendingSearch=false;apply()}
    property var game:({})
    property int slide:0
    property bool zoom:false
    readonly property var pages:["全部游戏","我的收藏","浏览历史","推荐作品"]
    readonly property var sorts:["原始顺序","评分 高→低","评分 低→高","名称 A→Z","名称 Z→A","最新加入","最早加入","编号 小→大","编号 大→小","随机"]
    readonly property var groups:catalog.profile.groups||[]
    onGroupsChanged:qr=0
    readonly property int columns:mode===1?1:Math.max(1,Math.min(Math.floor(list.width/94),Math.max(2,Math.floor(list.width/(mode===2?150:190)))+1-scaleIndex))
    function apply(){
        delay.stop();pendingSearch=false;catalog.filter(tab,query.text,pc,android,chosen,sort,cover,paged,online);top()
    }
    function top(){
        list.cancelFlick();flow.cancelFlick()
        list.positionViewAtBeginning();list.contentY=list.originY-list.topMargin
        flow.contentY=flow.originY-flow.topMargin
        resetTop()
    }
    function reset(){chosen=[];pc=false;android=false;cover=0;query.clear();apply()}
    readonly property int pageCount:Math.max(1,Math.ceil(catalog.total/catalog.pageSize))
    function go(p){
        const delta=p-catalog.page
        list.cancelFlick();flow.cancelFlick();catalog.go(p);top()
        if(delta&&panel!==4&&motionMode!==2){
            pageEase.stop()
            pageShift.x=(delta>0?1:-1)*(motionMode===1?7:16)
            pageEase.start()
        }
    }
    // Keep the one-argument slot used by the native edit and import flows.
    function show(r){switchGame(r,false)}
    function switchGame(r,swiped){
        const direction=panel===4&&!swiped?Math.sign(r-opened):0
        if(paged&&r<0&&catalog.page>0){go(catalog.page-1);r=catalog.count-1}
        if(paged&&r>=catalog.count&&(catalog.page+1)*catalog.pageSize<catalog.total){go(catalog.page+1);r=0}
        if(r<0||r>=catalog.count)return
        burst.active=false;game=catalog.get(r);opened=r;slide=0;catalog.visit(r);if(query.text)catalog.rememberSearch(query.text)
        panel=4;query.focus=false;Qt.inputMethod.hide()
        if(sheetLoader.item)sheetLoader.item.present(direction)
    }
    function favorite(r,anchor){
        if(anchor)burst.play(anchor,!catalog.tile(r).favorite)
        catalog.favorite(r);if(tab===1){panel=0;opened=-1}else if(opened===r)game=catalog.get(r)}
    function picture(d){if(game.images.length>1)slide=(slide+d+game.images.length)%game.images.length;else show(opened+d)}
    function startEdit(id,exporting){
        if(editor.item)return
        if(exporting){packPanel.showFor(true);return}
        const data=reader.draft(id)
        if(!data.item)return
        editor.setSource("MobileEdit.qml",{record:data.item,labels:data.sources,taxonomy:data.tags})
    }
    function endEditor(message){
        if(!editor.item||editor.closing)return
        Qt.inputMethod.hide()
        editor.result=message
        editor.closing=true
        reader.endEdit()
        editorIn.leave()
    }
    // Keep a stationary shield during the slide so the underlying sheet cannot be tapped.
    MouseArea {
        anchors.fill:parent;z:10999;visible:!!editor.item;acceptedButtons:Qt.AllButtons
        onWheel:w=>w.accepted=true
    }
    Loader {
        id:editor;anchors.fill:parent;z:11000;focus:!!item
        property string result:""
        property bool closing:false
        enabled:!closing;opacity:editorIn.opacity
        transform:Arrival {
            id:editorIn;dialog:true;shown:!!editor.item
            onDeparted:{
                editor.source=""
                editor.closing=false
                if(editor.result)toast.show(editor.result)
                editor.result=""
            }
        }
    }
    PackPanel {id:packPanel;mobile:true;libraryReader:reader}
    function back(){
        if(packPanel.visible){packPanel.dismiss();return true}
        burst.active=false
        if(editor.item){if(!editor.closing)editor.item.leave();return true}
        if((!!poster && poster.opened)){shareWindow.item?.dismiss();return true}
        if(reader.visible){reader.cancel();return true}
        if(zoom)zoom=false
        else if(panel){panel=0;opened=-1;game={};confirm=-1}
        else if(profile){profile=false}
        else if(expanded)toggleFilters()
        else if(picker.picking)picker.cancel()
        else return false
        return true
    }
    function requestBack(){
        if(updateDialog.active){if(updateDialog.item)updateDialog.item.back();return true}
        if(shelfLoader.item){shelfLoader.item.back();return true}
        if(sheetLoader.item&&!zoom&&!editor.item&&!reader.visible&&!(poster&&poster.opened)){
            sheetLoader.item.dismiss()
            return true
        }
        return back()
    }
    onClosing:function(e){
        if(updateDialog.active){if(updateDialog.item)updateDialog.item.back();e.accepted=false;return}
        if(!shelfLoader.item&&!editor.item&&reader.visible&&(!reader.accepted||reader.requiredPack))return
        if(!demoMode&&requestBack())e.accepted=false
    }
    Shortcut {sequence:"Back";enabled:updateDialog.active||!!shelfLoader.item||!!editor.item||picker.picking||root.panel>0||root.expanded||root.profile||reader.visible;onActivated:root.requestBack()}
    Shortcut {sequence:"Escape";onActivated:root.requestBack()}
    function copy(s){if(s){catalog.copy(s);toast.show("已复制到剪贴板")}}
    function setSize(i){scaleIndex=i;catalog.remember("scale",i);top();flow.reflow()}
    function choose(i){mode=i;catalog.remember("mode",i);top();flow.reflow()}
    Timer {id:delay;interval:150;onTriggered:{if(root.opened>=0)root.pendingSearch=true;else root.apply()}}
    Connections {target:catalog
        function onDataChanged(){root.revision++}
        function onModelAboutToBeReset(){list.deferCache=true}
        function onResultsChanged(){
            root.revision++;flow.reflow()
            // Rapid filters can replace a result set twice in the same event.
            // Prefetch offscreen delegates only after the last reset settles.
            if(list.deferCache)Qt.callLater(list.resumeCache)
        }
    }
    Image {anchors.fill:parent;source:root.lite?"qrc:/map.svg":"qrc:/terrain.svg"
        asynchronous:true;sourceSize.width:root.lite?640:1100;fillMode:Image.PreserveAspectCrop;opacity:catalog.dark?.13:.18}
    Rectangle {
        id:header;visible:!root.profile;width:parent.width;height:90;y:-root.topOffset;color:root.sheet;clip:true

        Rectangle {width:parent.width;height:3;color:root.yellow}
        Rectangle {x:parent.width*.5;width:parent.width*.25;height:3;color:"#00d5ff"}
        Rectangle {x:parent.width*.75;width:parent.width*.25;height:3;color:"#fc54f6"}
        Image {source:catalog.profile.logo?"data:image/png;base64,"+catalog.profile.logo:"qrc:/app.png";fillMode:Image.PreserveAspectFit;x:10;y:11;width:28;height:28}
        Label {text:reader.localTitle||catalog.profile.title||"猫猫游戏库";width:101;font.bold:true;font.pixelSize:17;x:45;y:5;height:40}
        Glyph {x:147;y:16;width:16;symbol:"down";ink:root.dim}
        Basic.AbstractButton {x:5;y:3;width:160;height:44;text:"切换游戏库";onClicked:root.openShelf()
            background:Rectangle {color:"transparent";border.color:parent.visualFocus?root.ink:"transparent"}
        }
        Row {anchors.right:parent.right;y:5
            Command {visible:root.groups.length>0||root.showDrives;symbol:"source";hint:root.resourceTitle;title:root.width>440?(root.showDrives?"网盘":"群聊"):"";width:root.width>440?77:44;height:41;flat:true;onClicked:root.openSheet(2)}
            Command {symbol:"theme";hint:"切换主题";title:root.width>440?(catalog.dark?"浅色":"深色"):"";width:root.width>440?77:44;height:41;flat:true;onClicked:catalog.dark=!catalog.dark}
            Command {id:openOptions;symbol:"settings";hint:"设置";title:root.width>440?"设置":"";width:root.width>440?77:44;height:41;flat:true;onClicked:root.openSheet(1)}
        }
        Rectangle {
            x:10;y:46;width:parent.width-20;height:39;color:root.color;border.color:root.line
            Glyph {x:11;anchors.verticalCenter:parent.verticalCenter;symbol:"search";ink:root.dim}
            Label {x:37;height:39;color:root.dim;visible:!query.text&&!query.activeFocus;text:"搜索名称、标签或粘贴编号"}
            TextInput {id:query;x:37;width:parent.width-81;selectByMouse:true;height:39;clip:true;color:root.ink;verticalAlignment:TextInput.AlignVCenter;onTextChanged:delay.restart();onAccepted:{catalog.rememberSearch(text);root.apply();focus=false;Qt.inputMethod.hide()}}
            Action {text:"×";anchors.right:parent.right;visible:!!query.text;flat:true;onClicked:query.clear()}
        }
    }
    Item {
        id:body;visible:!root.profile;x:9;y:6;width:root.width-18;height:root.height-11-dock.height
        readonly property real barSpace:header.height-root.topOffset
        Item {
            id:side;y:body.barSpace;visible:root.wide||root.expanded
            width:root.wide?(root.collapsed?32:Math.min(230,Math.round(body.width*.35))):body.width
            height:root.wide?body.height-y:Math.min(260,(body.height-header.height)*.52)
            Rectangle {anchors.fill:parent;color:root.sheet;visible:!root.wide;border.color:root.line}
            transform:Arrival {lightweight:true;shown:side.visible;distance:-4;durationMs:180}
            Flickable {
                anchors.fill:parent;clip:true;visible:!root.wide||!root.collapsed
                anchors.rightMargin:root.wide?33:0
                contentHeight:facets.height+16;boundsBehavior:Flickable.StopAtBounds
                Column {
                    id:facets;width:parent.width-4;spacing:6
                    Row {
                        Label {text:"条件筛选";font.bold:true;width:facets.width-(root.wide?60:118);height:38}
                        Action {text:"重置";width:55;flat:true;onClicked:root.reset()}
                        Action {text:"收起";width:57;flat:true;visible:!root.wide;onClicked:root.toggleFilters()}
                    }
                    Row {spacing:4
                        Action {width:(facets.width-4)/2;text:"PC";selected:root.pc;onClicked:{root.pc=!root.pc;root.apply()}}
                        Action {width:(facets.width-4)/2;text:"安卓";selected:root.android;onClicked:{root.android=!root.android;root.apply()}}
                    }
                    Row {spacing:4
                        Repeater {model:["有封面","缺封面"]
                            Action {required property int index;required property string modelData;width:(facets.width-4)/2;text:modelData;size:12;selected:root.cover===index+1;onClicked:{root.cover=selected?0:index+1;root.apply()}}
                        }
                    }
                    Repeater {model:catalog.groups
                        Column {
                            id:group;required property var modelData;property bool all:false;spacing:4;width:facets.width
                            Label {text:"◇  "+group.modelData.name;font.bold:true;height:30}
                            Flow {width:parent.width;spacing:4
                                Repeater {model:group.all?group.modelData.items:group.modelData.items.slice(0,6)
                                    Action {
                                        required property var modelData
                                        width:Math.min(implicitWidth,facets.width);size:12
                                        text:modelData.label+" "+(root.revision>=0?catalog.amount(modelData.key):0)
                                        selected:root.chosen.includes(modelData.key)
                                        onClicked:{let k=modelData.key;root.chosen=selected?root.chosen.filter(i=>i!==k):root.chosen.concat([k]);root.apply()}
                                    }
                                }
                            }
                            Action {visible:group.modelData.items.length>6;flat:true;text:group.all?"收起":"更多";onClicked:group.all=!group.all}
                        }
                    }
                }
            }
            Action {id:fold;visible:root.wide;anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;text:root.collapsed?"›":"‹";width:32;height:78;size:21;onClicked:{root.collapsed=!root.collapsed;catalog.remember("folded",root.collapsed?1:0)}}
        }
        Item {
            id:main;x:root.wide?side.width+6:0;y:!root.wide&&root.expanded?side.height+4:0;width:body.width-x;height:body.height-y
            Item {id:tools;y:body.barSpace;width:main.width;height:catalog.lookupInfo?127:89
            Row {id:head;visible:!picker.picking;height:40;spacing:7
                opacity:root.lite?1:mobileHeading.progress
                transform:Arrival {id:mobileHeading;pageEntry:true;lightweight:true;epoch:root.tab*10+root.mode+catalog.page*100}
                Rectangle {width:5;y:9;height:22;color:root.yellow;rotation:10}
                Label {text:root.pages[root.tab];font.bold:true;font.pixelSize:main.width<350?16:18;height:40}
                Label {visible:main.width>=338;text:catalog.total;color:root.dim;height:40;font.pixelSize:12}
            }
            PickBar {id:picker;mobile:true;width:picking?parent.width:Math.max(38,Math.min(88,main.width-head.width-130));x:picking?0:main.width-122-width}
            Row {visible:!picker.picking;anchors.right:parent.right;spacing:1
                Action {text:"−";width:35;height:40;enabled:root.scaleIndex>0;onClicked:root.setSize(root.scaleIndex-1)}
                Action {text:["小号","标准","大号"][root.scaleIndex];width:44;size:12;height:40;selected:true;onClicked:root.setSize(1)}
                Action {text:"＋";width:35;height:40;enabled:root.scaleIndex<2;onClicked:root.setSize(root.scaleIndex+1)}
            }
            Row {y:45;spacing:2
                Command {id:filterToggle;visible:!root.wide;symbol:"filter";title:root.filterCount?String(root.filterCount):main.width>345?"筛选":"";hint:"条件筛选";width:main.width>345?66:44;size:12;selected:root.expanded||root.filterCount>0;onClicked:root.toggleFilters()}
                Repeater {model:["封面","列表","紧凑","瀑布"]
                    Command {required property int index;required property string modelData;symbol:["library","list","compact","flow"][index];hint:modelData
                        width:Math.min(46,Math.floor((main.width-(root.wide?0:filterToggle.width)-sortTrigger.width-14)/4));selected:index===root.mode;onClicked:root.choose(index)}
                }
            }
            Action {id:sortTrigger;anchors.right:parent.right;y:45;text:root.sorts[root.sort];alignLeft:true;width:main.width<325?99:116;size:12;pill:true;onClicked:root.openSheet(3)
                Glyph {anchors.right:parent.right;anchors.rightMargin:8;anchors.verticalCenter:parent.verticalCenter;symbol:"down";width:14}
            }
            Action {visible:!!catalog.lookupInfo;y:86;width:parent.width;text:catalog.lookupInfo+(catalog.missing?" · 复制":"");size:12;onClicked:root.copy(catalog.missing)}
            }
            Item {
                id:clipArea;y:tools.y+tools.height;width:main.width+6;height:Math.max(1,main.height-y-47);clip:true
                readonly property real inset:root.expanded?0:root.travel
                readonly property real fullHeight:Math.max(1,main.height-tools.height-47-header.height+inset)
                transform:Translate {id:pageShift}
                NumberAnimation {id:pageEase;target:pageShift;property:"x";to:0;duration:root.lite?145:205;easing.type:Easing.OutCubic}
                function stopTransition(){pageEase.stop();pageShift.x=0}
            GridView {
                id:list;y:root.expanded?0:root.topOffset-clipArea.inset;width:clipArea.width;height:clipArea.fullHeight
                topMargin:clipArea.inset
                onContentYChanged:root.followScroll(list)
                maximumFlickVelocity:root.glideLimit;flickDeceleration:root.coast
                pixelAligned:false;flickableDirection:Flickable.VerticalFlick
                onDragStarted:clipArea.stopTransition()
                keyNavigationEnabled:false
                visible:root.mode!==3;model:visible?catalog:null;clip:true
                boundsBehavior:Flickable.StopAtBounds;reuseItems:true
                property bool deferCache:false
                function resumeCache(){deferCache=false}
                cacheBuffer:deferCache?0:Math.min(680,cellHeight*2)
                cellWidth:Math.floor(width/root.columns);cellHeight:root.mode===1?[88,108,140][root.scaleIndex]:Math.round((cellWidth-6)*.5625)+(root.mode===2?58:79)

                delegate:Item {required property var entry;required property int index;width:list.cellWidth;height:list.cellHeight
                    PocketCard {inView:!root.isGliding&&parent.y+height>list.contentY&&parent.y<list.contentY+list.height;entry:parent.entry;row:parent.index;width:parent.width-6;height:parent.height-6}
                }
                Basic.ScrollBar.vertical:Basic.ScrollBar {width:5}
            }
            Flickable {
                id:flow;visible:root.mode===3;y:list.y;width:list.width;height:list.height;clip:true;boundsBehavior:Flickable.StopAtBounds
                property int first:0;property int capacity:0;property int version:0
                property real sampledY:-10000
                function reflow(){if(!visible)return;sampledY=-10000;contentHeight=catalog.layoutFlow(Math.floor(width),root.columns);version++;sync()}
                function sync(force){
                    if(!visible||(!force&&Math.abs(contentY-sampledY)<64))return
                    sampledY=contentY
                    const pad=root.lite?220:300
                    const top=catalog.firstAt(contentY-pad-catalog.flowBuffer())
                    const needed=catalog.firstAt(contentY+height+pad)+1-top
                    if(needed>capacity)capacity=needed+root.columns
                    if(first!==top)first=top
                }
                topMargin:clipArea.inset
                maximumFlickVelocity:root.glideLimit;flickDeceleration:root.coast
                pixelAligned:false;flickableDirection:Flickable.VerticalFlick
                onDragStarted:clipArea.stopTransition()
                onContentYChanged:{sync();root.followScroll(flow)}
                onHeightChanged:sync(true)
                onWidthChanged:rebuild.restart()
                Timer {id:rebuild;interval:80;onTriggered:flow.reflow()}
                Repeater {model:flow.visible?Math.min(flow.capacity,catalog.count):0
                    PocketCard {
                        inView:!root.isGliding&&y+height>flow.contentY&&y<flow.contentY+flow.height
                        required property int index
                        row:flow.first+(index-flow.first%flow.capacity+flow.capacity)%flow.capacity
                        entry:root.revision>=0?catalog.tile(row):({})
                        property rect frame:flow.version>=0?catalog.rectAt(row):Qt.rect(0,0,0,0)
                        visible:row<catalog.count&&frame.width>0
                        x:frame.x;y:frame.y;width:frame.width-6;height:frame.height-6
                    }
                }
            }
            }
            Action {visible:!catalog.total;text:"没有匹配项 · 重置筛选";anchors.centerIn:parent;onClicked:root.reset()}
            Row {anchors.horizontalCenter:parent.horizontalCenter;anchors.bottom:parent.bottom;spacing:5
                Action {visible:root.paged;text:"上一页";size:12;enabled:catalog.page>0;onClicked:root.go(catalog.page-1)}
                Action {visible:root.paged;text:(catalog.page+1)+" / "+root.pageCount;enabled:catalog.total>0;size:12;onClicked:root.openSheet(5)}
                Action {visible:root.paged;text:"下一页";size:12;enabled:(catalog.page+1)*catalog.pageSize<catalog.total;onClicked:root.go(catalog.page+1)}
                Command {symbol:"shuffle";title:main.width<360?"":"随机";hint:"随机打开";size:12;enabled:catalog.count>0;onClicked:root.show(catalog.randomRow())}
            }
        }
    }
    component PersonalEntry:Arrival {
        pageEntry:true
        shown:root.profile
    }
    Flickable {
        id:myPage;visible:root.profile;clip:true;width:root.width;height:root.height-dock.height
        contentHeight:personal.height+36;boundsBehavior:Flickable.StopAtBounds
        Column {
            id:personal;width:Math.min(560,parent.width-28);anchors.horizontalCenter:parent.horizontalCenter;y:16;spacing:12
            Rectangle {
                transform:PersonalEntry {id:profileIn}
                opacity:profileIn.opacity
                width:parent.width;height:116;color:root.sheet
                Rectangle {width:parent.width;height:4;color:root.yellow}
                Image {source:catalog.profile.logo?"data:image/png;base64,"+catalog.profile.logo:"qrc:/app.png";fillMode:Image.PreserveAspectFit;width:62;height:62;x:18;y:28}
                Label {x:94;y:26;height:34;font.pixelSize:21;font.bold:true;width:parent.width-102;text:reader.localTitle||catalog.profile.title||"我的游戏库"}
                Label {x:94;y:62;width:parent.width-96;color:root.dim;text:catalog.stats;font.pixelSize:13}
            }
            Row {width:parent.width;spacing:4
                transform:PersonalEntry {id:shortcutsIn;sequence:1}
                opacity:shortcutsIn.opacity
                Repeater {model:root.showDrives||root.groups.length?["我的收藏","浏览历史",root.resourceTitle]:["我的收藏","浏览历史"]
                    Command {required property int index;required property string modelData
                        stacked:true;symbol:["star","clock","source"][index];title:modelData;width:Math.floor((personal.width+4)/(root.showDrives||root.groups.length?3:2))-4;height:74
                        onClicked:if(index<2)root.navigate(index+1);else root.openSheet(2)
                    }
                }
            }
            Row {
                width:parent.width;spacing:8
                transform:PersonalEntry {id:editIn;sequence:2}
                opacity:editIn.opacity
                Command {symbol:"plus";title:"新增游戏";width:(parent.width-8)/2;height:50;onClicked:root.startEdit("",false)}
                Command {symbol:"share";title:"导出卡片包";width:(parent.width-8)/2;height:50;onClicked:root.startEdit("",true)}
            }
            Column {
                width:parent.width;spacing:personal.spacing
                transform:PersonalEntry {id:toolsIn;sequence:3}
                opacity:toolsIn.opacity
                Command {symbol:"library";title:"我的书架";height:50;width:parent.width;onClicked:root.openShelf()}
                Command {symbol:"source";title:"管理卡片包密码";height:50;width:parent.width;onClicked:packPanel.showFor(false)}
                Command {symbol:"source";title:"导入卡片 / 在线更新";height:50;width:parent.width;onClicked:reader.open()}
                Command {symbol:"settings";title:"浏览设置";height:50;width:parent.width;onClicked:root.openSheet(1)}
            }
            Rectangle {color:root.sheet;width:parent.width;height:notice.height+32
                transform:PersonalEntry {id:termsIn;sequence:4}
                opacity:termsIn.opacity
                Notice {id:notice;includeSoftware:true;x:16;y:16;width:parent.width-32}
            }
        }
    }
    Rectangle {
        id:dock;anchors.bottom:parent.bottom;width:parent.width;height:root.height<530?52:63;color:root.sheet
        readonly property int current:root.profile||root.tab===1?3:root.tab===3?0:root.tab===2?2:1
        Rectangle {width:parent.width;height:1;color:root.line}
        Item {
            id:tabMark;x:dock.current*dock.width/4;width:dock.width/4;height:parent.height
            Rectangle {anchors.fill:parent;color:root.yellow;opacity:.13}
            Rectangle {width:parent.width;height:3;color:root.yellow}
            Behavior on x {NumberAnimation {duration:root.motionMode===2?0:root.lite?85:130;easing.type:Easing.BezierSpline;easing.bezierCurve:[.2,.8,.2,1,1,1]}}
        }
        Row {width:parent.width;y:3
            Repeater {id:dockTabs;model:["推荐","目录","历史","我的"]
                NavCommand {required property int index;required property string modelData
                    current:dock.current===index
                    title:modelData;stacked:true;symbol:["award","library","clock","person"][index]
                    width:dock.width/4;height:dock.height-3;flat:true
                    onClicked:root.navigate([3,0,2,4][index])
                }
            }
        }
    }
    readonly property bool showDrives:catalog.drives.showGlobal!==false&&!!((catalog.drives.entries||[]).length||catalog.drives.code)
    readonly property string resourceTitle:showDrives?((catalog.profile.groups||[]).length?"网盘与群聊":"全库网盘"):"QQ 交流群"
    Loader {id:shelfLoader;active:false;source:active?"Shelf.qml":"";anchors.fill:parent
        onLoaded:{item.mobile=true;item.closed.connect(function(){Qt.callLater(function(){if(shelfLoader.item&&!shelfLoader.item.visible)shelfLoader.active=false})});item.present(root.transferIds);root.transferIds=[]}}
    property var transferIds:[]
    function openShelf(ids){
        if(reader.busy||!reader.accepted||shelfLoader.active)return
        root.transferIds=ids||[]
        shelfLoader.active=true
    }
    Connections {target:reader
        function onGameRequested(gameId){const row=catalog.locate(gameId);if(row>=0)root.show(row)}
    }
    Loader {id:updateDialog;active:!!reader.updatePreview.ready;source:active?"UpdatePreview.qml":"";anchors.fill:parent
        onLoaded:item.open()
        onStatusChanged:if(status===Loader.Error)reader.decideUpdate(false)}
    SwitchStatus {}
    Loader {active:reader.visible&&!reader.restoring;anchors.fill:parent;z:9999;source:"Welcome.qml"}
    Connections {target:reader
        function onImported(){if(picker.picking)picker.cancel();poster.close();root.panel=0;root.profile=false;root.zoom=false;root.opened=-1;root.game={};root.tab=0;root.sort=8;root.reset()}
    }
    Loader {id:sheetLoader;active:root.panel>0;anchors.fill:parent;source:"MobileSheet.qml"}
    StatusTip {id:toast;clearance:root.panel?24:80;blocked:reader.visible||shareWindow.active||!!editor.item}
    Timer {
        running:benchMode&&typeof designProbe!=="undefined";interval:390;repeat:true
        id:mobileProbe
        property bool reversed:false
        property int swipeWaits:0
        property int sectionIndex:0
        property int step:0
        function shot(n){if(!designProbe.shot(root,n))Qt.exit(101)}
        onTriggered:{
            if(Qt.application.arguments.includes("--detail-tour")){
                const sheet=sheetLoader.item
                if(step===0){root.width=390;root.height=844;catalog.dark=false;root.show(0)}
                if(step===1){
                    if(!sheet||sheet.previousGame.enabled||sheet.nextGame.width<48){Qt.exit(230);return}
                    shot(81);designProbe.send(sheet.nextGame)
                }
                if(step===2){
                    if(root.opened!==1||root.zoom){Qt.exit(231);return}
                    designProbe.send(sheet.previousGame)
                    root.width=320;root.height=720;catalog.dark=true
                }
                if(step===3){
                    if(root.opened!==0||sheet.shareButton.width<150||sheet.shareButton.height<48){Qt.exit(232);return}
                    const bar=sheet.driveBar
                    if(!bar.stacked||(bar.items>0&&bar.items<=4&&bar.implicitHeight!==56)){Qt.exit(233);return}
                    shot(82);root.width=730;root.height=740
                }
                if(step===4){
                    if(sheet.driveBar.stacked){Qt.exit(234);return}
                    shot(83);console.log("PASS touch targets, next/previous game, narrow and wide detail")
                    Qt.quit()
                }
                ++step;return
            }
            if(Qt.application.arguments.includes("--reverse-tour")){
                if(step===0){
                    root.show(1)
                    sheetLoader.item.settlingChanged.connect(function(){
                        if(!mobileProbe.reversed&&root.opened===2&&sheetLoader.item.settling){
                            mobileProbe.reversed=true
                            designProbe.swipe(sheetLoader.item,131,0)
                        }
                    })
                }
                if(step===1)designProbe.swipe(sheetLoader.item,-130,0)
                if(step===6){
                    if(!reversed||root.opened!==1||root.zoom||sheetLoader.item.swiping||sheetLoader.item.settling){Qt.exit(144);return}
                    catalog.motion=2
                    designProbe.swipe(sheetLoader.item,131,0)
                }
                if(step===8){
                    if(root.opened!==0||sheetLoader.item.settling||root.zoom){Qt.exit(145);return}
                    console.log("PASS early reverse swipe, settled index, motion off, no zoom")
                    Qt.quit()
                }
                ++step;return
            }
            if(Qt.application.arguments.includes("--profile-tour")){
                if(step===0){root.navigate(4);if(!profileIn.running||!termsIn.running||dockTabs.itemAt(3).contentProgress===1){Qt.exit(247);return}}
                if(step===2){
                    if(profileIn.running||termsIn.running||termsIn.opacity!==1||Math.abs(tabMark.x-3*dock.width/4)>1){Qt.exit(248);return}
                    if(!designProbe.shot(root,68)){Qt.exit(249);return}
                    root.navigate(0);root.navigate(4);root.navigate(2)
                    if(termsIn.running||profileIn.running||dockTabs.itemAt(3).contentProgress!==1){Qt.exit(250);return}
                    catalog.motion=2;root.navigate(4)
                    if(termsIn.running||termsIn.opacity!==1){Qt.exit(251);return}
                    root.navigate(0);catalog.motion=0;root.lite=true;root.navigate(4)
                    if(termsIn.running||profileIn.running){Qt.exit(252);return}
                    console.log("PASS profile stagger, rapid tabs, reduced load and motion off");Qt.quit()
                }
                ++step;return
            }
            if(Qt.application.arguments.includes("--motion-tour")){
                if(step===0){
                    if(root.lite||root.motionMode!==0){console.log("unexpected defaults",root.lite,root.motionMode);Qt.exit(215);return}
                    root.show(0)
                }
                if(step===1){
                    designProbe.send(sheetLoader.item.favoriteButton,0)
                    if(!root.game.favorite||!burst.active||!burst.item){Qt.exit(216);return}
                }
                if(step===2){
                    if(burst.active){Qt.exit(217);return}
                    designProbe.send(sheetLoader.item.favoriteButton,0)
                    if(root.game.favorite||burst.active){Qt.exit(218);return}
                    catalog.motion=1
                    designProbe.send(sheetLoader.item.favoriteButton,0)
                    if(!root.game.favorite||!burst.active||burst.item.full){Qt.exit(220);return}
                    designProbe.send(sheetLoader.item.favoriteButton,0)
                    if(root.game.favorite||burst.active){Qt.exit(221);return}
                    catalog.motion=2
                    designProbe.send(sheetLoader.item.favoriteButton,0)
                    if(!root.game.favorite||burst.active){Qt.exit(219);return}
                    console.log("PASS standard defaults, favorite burst, cleanup, deselection and motion off")
                    Qt.quit()
                }
                ++step;return
            }
            if(step===0){if(catalog.count!==catalog.pageSize){Qt.exit(102);return};shot(20);designProbe.send(filterToggle,0)}
            if(step===1){if(!root.expanded){Qt.exit(103);return};shot(21);designProbe.send(filterToggle,0);designProbe.send(openOptions,0)}
            if(step===2&&Qt.application.arguments.includes("--settings-tour")){
                const nav=sheetLoader.item?.navigation
                if(!nav||!nav.visible||nav.current!==sectionIndex){Qt.exit(214);return}
                shot(90+sectionIndex)
                if(++sectionIndex===nav.count){console.log("PASS browsing settings categories");Qt.quit();return}
                designProbe.send(nav.itemAt(sectionIndex),0)
                return
            }
            if(step===2){if(root.panel!==1||!sheetLoader.item){Qt.exit(104);return};shot(22);root.back();root.lite=false;catalog.dark=true;root.width=320;root.height=720;root.setSize(0);root.choose(2)}
            if(step===3){shot(23);designProbe.send(sortTrigger,0)}
            if(step===4){if(root.panel!==3||!sheetLoader.item){Qt.exit(105);return};shot(24);designProbe.send(sheetLoader.item.sortItem(8),0)}
            if(step===5){if(root.sort!==8||root.panel||Number(catalog.get(0).number)<Number(catalog.get(1).number)||list.itemAtIndex(0).entry.id!==catalog.get(0).id){Qt.exit(106);return};root.width=730;root.height=740;root.choose(3);root.go(1)}
            if(step===6){if(!root.wide||!flow.visible||flow.capacity<1||catalog.page!==1){Qt.exit(107);return};shot(25);designProbe.send(fold,0)}
            if(step===7){if(!root.collapsed){Qt.exit(108);return};root.show(0)}
            if(step===8){if(root.panel!==4||!sheetLoader.item){Qt.exit(109);return};shot(26);root.back();root.width=390;root.height=844;root.choose(1);root.setSize(2);catalog.motion=2}
            if(step===9){if(mobileHeading.running||catalog.count!==catalog.pageSize){Qt.exit(110);return};shot(27);root.openSheet(2)}
            if(step===10){if(!sheetLoader.item||!sheetLoader.item.centered()){Qt.exit(111);return};shot(28);root.back();root.paged=false;root.pc=true;root.android=true;root.apply()}
            if(step===11){if(catalog.count<1||catalog.get(0).platform!=="PC + 安卓"){Qt.exit(112);return};root.reset();root.favorite(0);root.tab=1;root.apply()}
            if(step===12){if(catalog.count!==1){Qt.exit(113);return};root.show(0);root.favorite(0);if(catalog.count!==0||root.panel!==0){Qt.exit(114);return};
                root.tab=0;root.paged=true;root.apply();root.show(catalog.count-1);root.show(root.opened+1)
            }
            if(step===13){
                if(catalog.page!==1||root.opened!==0||list.itemAtIndex(0)?.entry.id!==root.game.id||list.itemAtIndex(0)?.entry.thumb!==root.game.thumb){Qt.exit(178);return}
                root.show(-1)
                if(catalog.page!==0||root.opened!==catalog.count-1){Qt.exit(179);return}
                query.text="qa-no-match-474"
            }
            if(step===14){
                if(!root.pendingSearch||catalog.get(root.opened).id!==root.game.id){Qt.exit(180);return}
                root.back()
                if(catalog.count||root.pendingSearch){Qt.exit(181);return}
                root.paged=false;root.reset();root.show(catalog.count-1)
                if(root.canNext){Qt.exit(182);return}
                root.back();root.paged=true;root.apply();root.openSheet(5)
            }
            if(step===15){
                if(!sheetLoader.item||!sheetLoader.item.centered()){Qt.exit(185);return}
                shot(56);designProbe.send(sheetLoader.item.lastPage,0)
            }
            if(step===16){
                if(root.panel!==0||catalog.page!==root.pageCount-1||list.itemAtIndex(0)?.entry.id!==catalog.get(0).id){Qt.exit(186);return}
                root.go(0);root.choose(0);catalog.motion=0;root.height=700;root.width=390
            }
            if(step===17){
                console.log("dragging",list.width,list.height,list.contentHeight,root.panel);designProbe.swipe(list,0,-105)
                if(root.panel){Qt.exit(187);return}
            }
            if(step===18){
                console.log("after drag",list.contentY,root.topOffset)
                if(root.topOffset<=0||root.panel){Qt.exit(188);return}
                list.cancelFlick();root.top()
                const origin=list.originY-list.topMargin
                const height=list.height
                const y0=list.mapToItem(null,0,0).y
                for(let t of [1,9,25,68,130,133,210,390]){
                    list.contentY=origin+t
                    if(Math.abs(root.topOffset-Math.min(t,root.travel))>.1||list.height!==height||Math.abs(list.mapToItem(null,0,0).y-y0)>1){console.log("header up",t,root.topOffset,list.height,height);Qt.exit(191);return}
                }
                for(let back of [1,2,12,52,113,133,200]){
                    list.contentY=origin+390-back
                    const rowProgress=list.contentY-origin-root.topOffset
                    if(Math.abs(root.topOffset-Math.max(0,root.travel-back))>.1||Math.abs(rowProgress-(390-root.travel-Math.max(0,back-root.travel)))>.1){Qt.exit(192);return}
                }
                console.log("PASS proportional header, handoff and fixed viewport",catalog.count)
                root.top();root.show(1)
            }
            if(step===19)designProbe.swipe(sheetLoader.item,-130,0)
            // A busy renderer can deliver release and the probe in the same frame.
            // Bound the wait and still require both exact indices and a closed zoom.
            if((step===20||step===21)&&sheetLoader.item?.swiping&&swipeWaits++<2)return
            swipeWaits=0
            if(step===20){
                console.log("after swipe",root.opened,root.zoom)
                if(root.opened!==2||root.zoom){Qt.exit(189);return}
                designProbe.swipe(sheetLoader.item,135,0)
            }
            if(step===21){
                if(root.opened!==1){Qt.exit(190);return}
                root.back();root.choose(3)
            }
            if(step===22){
                const origin=flow.originY-flow.topMargin
                flow.contentY=origin+400
                flow.contentY-=8
                if(Math.abs(root.topOffset-(root.travel-8))>.1){Qt.exit(193);return}
                flow.contentY-=155
                if(root.topOffset!==0||Math.abs(flow.contentY-origin-237)>.1){Qt.exit(194);return}
                root.choose(1);root.top()
                list.contentY=list.originY-list.topMargin+40
            }
            if(step===23){
                if(Math.abs(root.topOffset-40)>1){console.log("stationary error",root.topOffset);Qt.exit(195);return}
                console.log("PASS flow handoff and stationary partial header")
                for(const style of [0,1,2,3]){
                    root.choose(style)
                    const target=style===3?flow:list
                    const start=target.originY-target.topMargin
                    target.contentY=start+451
                    for(let j=0;j<240;++j){
                        const d=(j%2===0?-1:1)*(1+j%17)
                        const old=root.topOffset
                        const y=target.contentY
                        target.contentY+=d
                        if(Math.abs(target.contentY-y-d)>1||Math.abs(root.topOffset-Math.min(root.travel,Math.max(0,old+d)))>1){Qt.exit(196);return}
                    }
                    target.contentY-=165
                    const saved=root.cardTravel
                    root.toggleFilters();root.toggleFilters()
                    if(Math.abs(root.cardTravel-saved)>1){console.log("lost row",style,root.cardTravel,saved);Qt.exit(197);return}
                }
                console.log("PASS reverse drag and filter anchor in all views")
                root.choose(0)
                designProbe.swipe(list,22,-120)
            }
            if(step===24){
                if(root.panel!==0||list.contentY<=list.originY-list.topMargin+40){Qt.exit(198);return}
                console.log("PASS diagonal drag without opening card")
                root.navigate(4)
                if(!root.profile||dock.current!==3){Qt.exit(199);return}
                root.navigate(2)
                if(root.profile||root.tab!==2||dock.current!==2){Qt.exit(200);return}
                root.navigate(0);root.pinSearch(false);root.top()
                list.contentY=list.originY-list.topMargin+350
                if(root.topOffset!==90){Qt.exit(201);return}
                root.pinSearch(true)
                if(root.topOffset!==44||Math.abs(root.cardTravel-260)>1){Qt.exit(202);return}
                console.log("PASS bottom tabs, pinned search and unpinned search")
                console.log("PASS phone, fold, settings, sort, views, sizing, detail, paging, drives, filters and favorites, deferred search");Qt.quit()
            }
            step++
        }
    }
    function demoStep(i){
        if(!demoMode)return
        if(i===1){width=320;height=720;setSize(0);choose(2)}
        if(i===2)panel=2
        if(i===3){panel=0;width=720;height=740;choose(3)}
        if(i===4){width=390;height=844;show(0)}
    }
}
