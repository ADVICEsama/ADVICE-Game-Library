import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Window

Window {
    id: root
    Loader {active:(!!poster && poster.opened);anchors.fill:parent;z:9900;source:active?(poster.batch?"BatchPoster.qml":"Share.qml"):"";focus:active}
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
                details.item.shareButton.clicked()
            }
        }
    }
    width: demoMode?1250:1420; height: demoMode?800:900
    minimumWidth: 930; minimumHeight: 630
    visible: true
    readonly property bool showDrives:catalog.drives.showGlobal!==false&&!!((catalog.drives.entries||[]).length||catalog.drives.code)
    readonly property string resourceTitle:showDrives?((catalog.profile.groups||[]).length?"网盘与群聊":"全库网盘"):"QQ 交流群"
    Loader {active:reader.visible;anchors.fill:parent;z:9999;source:"Welcome.qml";focus:active}
    component WindowButtons: Row {
        spacing:6
        Command {symbol:"minimize";hint:"最小化";flat:true;onClicked:root.showMinimized()}
        Command {symbol:root.visibility===Window.Maximized?"restore":"maximize";hint:"最大化或还原";flat:true;onClicked:root.maximize()}
        Command {objectName:"exitViewer";symbol:"close";hint:"退出猫猫游戏库";flat:true;danger:true;onClicked:root.close()}
    }
    Item {
        visible:reader.visible;z:10000;width:root.width;height:52
        MouseArea {anchors.fill:parent;onPressed:root.startSystemMove();onDoubleClicked:root.maximize()}
        WindowButtons {anchors.right:parent.right;anchors.rightMargin:8;y:9}
    }
    Connections {target:reader
        function onImported(){poster.close();panels.close();root.tab=0;root.order=8;root.reset()}
    }
    Component.onCompleted:if(benchMode)console.log("root-ready")
    flags: Qt.Window | Qt.FramelessWindowHint
    title: "猫猫游戏库  /  V5.0.0  /  原生浏览"
    readonly property color yellow: "#ffef01"
    readonly property color sheet: catalog.dark?"#24272a":"#f4f5f1"
    readonly property color ink: catalog.dark?"#f2f3ed":"#20241f"
    readonly property color dim: catalog.dark?"#b2b8ba":"#586258"
    readonly property color hover: catalog.dark?"#34393c":"#d6dbd3"
    readonly property color line: catalog.dark?"#454b4d":"#c6cbc3"
    readonly property var tones: ["#58dbe7","#ffef01","#ef82c1","#8996f7"]
    property bool startupReady:false
    Timer {running:true;interval:70;onTriggered:root.startupReady=true}
    readonly property int motionMode:catalog.motion
    property int tab: 0
    property int mode: Math.max(0,Math.min(3,catalog.option("mode",0)))
    property int density: catalog.option("density",0)
    property bool lite: benchMode?liteBench:!!catalog.option("lite",defaultLite?1:0)
    property bool paged: !!catalog.option("paged",0)
    property bool online: !!catalog.option("online",1)
    property int engine: catalog.option("engine",1)
    property int coverFilter: 0
    property int revision: 0
    property int slide: 0
    property var selectedKeys: []
    property string message: ""
    property bool waitingManager:false
    function notify(text){message=text;tip.visible=true;tipTime.restart()}
    function filterCode(){
        let tags=[]
        for(let group of catalog.groups)
            for(let item of group.items)if(selectedKeys.includes(item.key))tags.push([group.name,item.label])
        return "maomao://filter/"+encodeURIComponent(JSON.stringify({tags,q:query.text,pc,android,order,cover:coverFilter}))
    }
    function importFilter(code){
        if(!code.startsWith("maomao://filter/"))return false
        try{
            if(code.length>65536)throw Error()
            let data=JSON.parse(decodeURIComponent(code.slice("maomao://filter/".length)))
            if(typeof data.q!=="string"||data.q.startsWith("maomao://filter/")||!Array.isArray(data.tags)||
               !Number.isInteger(data.order)||data.order<0||data.order>=sorts.length||
               ![0,1,2].includes(data.cover)||typeof data.pc!=="boolean"||typeof data.android!=="boolean")throw Error()
            let byName=new Map()
            for(let group of catalog.groups)
                for(let item of group.items)byName.set(JSON.stringify([group.name,item.label]),item.key)
            let selected=data.tags.map(x=>byName.get(JSON.stringify(x)))
            if(selected.includes(undefined))throw Error()
            tab=0;pc=data.pc;android=data.android;selectedKeys=selected;order=data.order;coverFilter=data.cover
            query.text=data.q;grid.forceActiveFocus();apply();notify("已应用分享的筛选条件")
        }catch(e){query.clear();notify("筛选链接无效或分类已更改")}
        return true
    }
    function reset(){
        pc=false;android=false;selectedKeys=[];coverFilter=0;query.clear();apply()
    }
    function refreshLibrary(){
        if(root.opened>=0)root.dismiss()
        if(!catalog.reload()){notify("目录读取失败，保留原来的列表");return}
        selectedKeys=[];apply();notify("已更新目录")
    }
    onActiveChanged:if(active&&waitingManager){waitingManager=false;refreshLibrary()}
    readonly property int pageCount:Math.max(1,Math.ceil(catalog.total/catalog.pageSize))
    // One notch follows the current layout. Keep the animation alive across
    // successive events so bursts also move on slower software renderers.
    FrameAnimation {
        id:wheelMotion
        property var view:null
        property real destination:0
        property real remaining:0
        onTriggered:{
            if(!view || !view.visible || view.dragging){root.stopWheel();return}
            const dt=Math.min(remaining,Math.max(0.001,frameTime))
            const ratio=1-dt/remaining
            const next=destination+(view.contentY-destination)*ratio*ratio*ratio
            remaining-=dt
            if(remaining<=0 || Math.abs(next-destination)<0.5){
                view.contentY=destination
                root.stopWheel()
            }else view.contentY=next
        }
    }
    function stopWheel(){
        wheelMotion.stop()
        wheelMotion.view=null
    }
    function flowStep(x,top,down){
        // Find the tile crossing the leading edge in the hovered column.
        const y=Math.max(0,Math.floor(top)-(down?0:1))
        const colX=Math.min(x,Math.max(0,flow.width-10))
        for(let i=catalog.firstAt(y-catalog.flowBuffer());i<catalog.count;i++){
            const r=catalog.rectAt(i)
            if(r.y>y)break
            if(r.x<=colX&&colX<r.x+r.width&&y<r.y+r.height)return r.height
        }
        return Math.max(1,catalog.rectAt(Math.min(catalog.count-1,catalog.firstAt(y))).height)
    }
    function scrollGames(view,event){
        const pixels=event.pixelDelta.y,angle=event.angleDelta.y
        if((!pixels&&!angle)||event.buttons!==Qt.NoButton){event.accepted=false;return}
        event.accepted=true
        clearPreview()
        const top=view.originY, bottom=top+Math.max(0,view.contentHeight-view.height)
        if(bottom<=top||!catalog.count){stopWheel();return}
        const current=view.contentY
        const forward=(pixels||angle)<0
        const continuing=wheelMotion.running&&wheelMotion.view===view&&
                         (wheelMotion.destination-current)*(forward?1:-1)>0
        const start=continuing&&!pixels?wheelMotion.destination:current
        const stride=view===flow?flowStep(event.x,start-top,forward):grid.cellHeight*(mode===2?2:1)
        const target=Math.max(top,Math.min(bottom,start-(pixels||angle/120*stride)))
        view.cancelFlick()
        if(pixels||motionMode===2||Math.abs(current-target)<0.5){
            stopWheel();view.contentY=target;return
        }
        wheelMotion.view=view
        wheelMotion.destination=target
        wheelMotion.remaining=(motionMode===1||lite)?0.18:0.26
        if(!wheelMotion.running)wheelMotion.start()
    }
    component GameWheel: WheelHandler {
        required property Flickable viewport
        target:null
        acceptedDevices:PointerDevice.Mouse|PointerDevice.TouchPad
        enabled:viewport.visible&&root.opened<0&&!panels.opened&&!sorter.expanded&&!quick.active
        onWheel:event=>root.scrollGames(viewport,event)
    }
    onWidthChanged:stopWheel()
    onHeightChanged:stopWheel()
    onMotionModeChanged:stopWheel()
    function turnPage(i){
        stopWheel()
        clearPreview();quick.active=false
        grid.cancelFlick();flow.cancelFlick()
        catalog.go(i);grid.positionViewAtBeginning();flow.contentY=0
        jump.text=Qt.binding(()=>String(catalog.page+1))
    }
    function jumpToPage(){
        if(!jump.acceptableInput||!catalog.total)return
        turnPage(Number(jump.text)-1);grid.forceActiveFocus()
    }
    Connections {
        target:catalog
        function onResultsChanged(){root.stopWheel();if(root.mode===3)flow.arrange(0);root.revision++}
        function onDataChanged(){root.revision++}
    }
    property int order: 8
    property int beforeHistory:8
    property bool pc: false
    property bool android: false
    property bool collapsed: false
    property int opened: -1
    readonly property bool canPrevious:opened>0||(paged&&catalog.page>0)
    readonly property bool canNext:opened+1<catalog.count||(paged&&(catalog.page+1)*catalog.pageSize<catalog.total)
    readonly property bool multipleImages:!!game.images&&game.images.length>1
    property bool pendingSearch:false
    onOpenedChanged:if(opened<0&&pendingSearch){pendingSearch=false;apply()}
    property var game: ({})
    property int loaded: 0
    property int failed: 0
    readonly property var pages: ["全部游戏","我的收藏","最近浏览","推荐作品"]
    readonly property var sorts: ["原始顺序","评分 高→低","评分 低→高","名称 A→Z","名称 Z→A","最新加入","最早加入","编号 小→大","编号 大→小","随机"]
    color: catalog.dark?"#17191b":"#e3e5df"
    function apply() {
        stopWheel()
        debounce.stop();pendingSearch=false
        clearPreview();quick.active=false
        if(importFilter(query.text))return
        if(grid.visible)grid.positionViewAtBeginning()
        catalog.filter(tab, query.text, pc, android, selectedKeys, order,coverFilter,paged,online)
    }
    function changeMode(i) {
        stopWheel()
        let anchor = mode===3?catalog.firstAt(flow.contentY):Math.floor(Math.max(0,grid.contentY-grid.originY)/grid.cellHeight)*grid.cols
        mode=i;catalog.remember("mode",i)
        anchor=Math.max(0,Math.min(catalog.count-1,anchor))
        if(mode===3){flow.arrange(anchor);return}
        grid.forceLayout()
        if(catalog.count>0)grid.positionViewAtIndex(anchor,GridView.Beginning)
    }
    function show(r) {
        if(picker.picking){picker.toggle(r);return}
        stopWheel()
        if(paged&&r===-1&&catalog.page>0){turnPage(catalog.page-1);r=catalog.count-1}
        if(paged&&r===catalog.count&&(catalog.page+1)*catalog.pageSize<catalog.total){turnPage(catalog.page+1);r=0}
        if(r<0||r>=catalog.count)return
        clearPreview();quick.active=false;grid.forceActiveFocus()
        if(query.text)catalog.rememberSearch(query.text)
        slide=0;game=catalog.get(r)
        opened=r;catalog.visit(r)
        details.active=true
        if(details.item)details.item.present()
    }
    function dismiss() {opened=-1;zoom.visible=false;slide=0;game={};grid.forceActiveFocus()}
    function favorite(r){
        catalog.favorite(r)
        if(opened>=0){
            if(tab===1)dismiss()
            else game=catalog.get(opened)
        }
    }
    function copy(value) {
        if(!value)return
        catalog.copy(value);notify("已复制到剪贴板")
    }
    function maximize(){if(visibility===Window.Maximized)showNormal();else showMaximized()}
    Shortcut {sequence:"Escape"; onActivated: {if((!!poster && poster.opened))poster.close();else if(reader.visible)reader.cancel();else if(sorter.expanded)sorter.dismiss();else if(quick.active)quick.active=false;else if(panels.opened)panels.close();else if(zoom.visible)zoom.visible=false;else if(root.opened>=0)root.dismiss();else if(picker.picking)picker.cancel();else {grid.forceActiveFocus()}}}
    Shortcut {sequence:"Left";enabled:!(!!poster && poster.opened)&&!reader.visible&&root.opened>=0;onActivated:root.advance(-1)}
    Shortcut {sequence:"Right";enabled:!(!!poster && poster.opened)&&!reader.visible&&root.opened>=0;onActivated:root.advance(1)}
    Shortcut {sequence:"Ctrl+F";enabled:!(!!poster && poster.opened)&&!reader.visible&&root.opened<0&&!panels.opened;onActivated:{query.forceActiveFocus();query.selectAll()}}
    function advance(delta){
        if(zoom.visible&&game.images&&game.images.length>1)slide=(slide+delta+game.images.length)%game.images.length
        else show(opened+delta)
    }
    Shortcut {sequence:"F5";enabled:!(!!poster && poster.opened)&&!reader.visible&&root.opened<0&&!panels.opened;onActivated:root.refreshLibrary()}
    Shortcut {sequence:"PgDown";enabled:!(!!poster && poster.opened)&&!reader.visible&&root.paged&&root.opened<0&&!panels.opened;onActivated:root.turnPage(catalog.page+1)}
    Shortcut {sequence:"PgUp";enabled:!(!!poster && poster.opened)&&!reader.visible&&root.paged&&root.opened<0&&!panels.opened;onActivated:root.turnPage(catalog.page-1)}
    Timer {id:debounce;interval:105;onTriggered:{if(root.opened>=0)root.pendingSearch=true;else root.apply()}}
    Image {source:root.startupReady?"qrc:/terrain.svg":"";asynchronous:true;fillMode:Image.PreserveAspectCrop;anchors.fill:parent;opacity:catalog.dark?0.14:0.19}
    component Stripe: Row {
        height:3
        Rectangle {width:parent.width*0.5;height:3;color:root.yellow}
        Rectangle {width:parent.width*0.25;height:3;color:"#00d5ff"}
        Rectangle {width:parent.width*0.25;height:3;color:"#fc54f6"}
    }
    Rectangle {
        width:root.width;height:72;color:root.sheet
        MouseArea {anchors.fill:parent;onPressed:root.startSystemMove();onDoubleClicked:root.maximize()}
        Stripe {width:parent.width}
        Row {
            x:20;anchors.verticalCenter:parent.verticalCenter;spacing:11
            Image {source:catalog.profile.logo?"data:image/png;base64,"+catalog.profile.logo:"qrc:/app.png";fillMode:Image.PreserveAspectFit;width:38;height:38}
            Label {text:catalog.profile.title||"猫猫游戏库";width:108;font.pixelSize:21;font.bold:true;height:38}
        }
        Row {
            id:primaryTabs;x:root.width<1100?182:197;height:69;y:3
            Repeater {
                model:["目录","收藏","最近","推荐"]
                delegate: Command {
                    required property int index
                    required property string modelData
                    symbol:["library","star","clock","award"][index]
                    title:modelData;flat:true;width:root.width<1100?62:82;height:69;size:14
                    Rectangle {width:parent.width;height:3;anchors.bottom:parent.bottom;color:root.yellow;visible:root.tab===parent.index}
                    Rectangle {anchors.fill:parent;color:root.yellow;opacity:root.tab===parent.index ? 0.105 : 0}
                    onClicked:{if(index===2&&root.tab!==2){root.beforeHistory=root.order;root.order=0}else if(index!==2&&root.tab===2&&root.order===0)root.order=root.beforeHistory;root.tab=index;root.apply()}
                }
            }
        }
        Rectangle {
                id:searchBox;y:18;anchors.right:windowTools.left;anchors.rightMargin:8
                width:Math.min(360,Math.floor(windowTools.x-primaryTabs.x-primaryTabs.width-22));height:38;color:root.color;border.color:query.activeFocus?root.dim:root.line
                Glyph {x:12;anchors.verticalCenter:parent.verticalCenter;symbol:"search";ink:root.dim}
                Label {x:37;width:parent.width-45;height:parent.height;text:parent.width<196?"搜索游戏或编号":"搜索名称、标签或 #编号";visible:!query.text&&!query.activeFocus;color:root.dim;font.pixelSize:13}
                TextInput {
                        renderType:Text.QtRendering
                    id:query;anchors.fill:parent;anchors.leftMargin:37;anchors.rightMargin:34
                    verticalAlignment:TextInput.AlignVCenter;clip:true;color:root.ink;selectByMouse:true
                    onTextChanged:debounce.restart()
                    onAccepted:{root.apply();if(text)catalog.rememberSearch(text);grid.forceActiveFocus()}
                }
                Action {text:"×";width:32;flat:true;anchors.right:parent.right;visible:query.text.length>0;onClicked:query.clear()}
            }
        Row {
            id:windowTools;anchors.right:parent.right;anchors.rightMargin:8;y:18;spacing:6
            Command {symbol:"theme";title:root.width<1100?"":catalog.dark?"浅色":"深色";hint:"切换主题";flat:true;onClicked:catalog.dark=!catalog.dark}
            Command {visible:(catalog.profile.groups||[]).length>0||root.showDrives;symbol:"source";title:root.width<1100?"":root.showDrives?"网盘":"群聊";hint:root.resourceTitle;flat:true;onClicked:panels.open(2)}
            Command {symbol:"settings";title:"设置";flat:true;onClicked:panels.open(1)}
            Rectangle {height:22;width:1;y:8;color:root.line}
            WindowButtons {}
        }
        Rectangle {anchors.bottom:parent.bottom;width:parent.width;height:1;color:root.line}
    }
    Item {
        id:body
        y:92;height:root.height-y-10;width:Math.min(1540,root.width-48);anchors.horizontalCenter:parent.horizontalCenter
        Item {
            id:side;width:root.collapsed?32:212;height:parent.height
            Action {text:root.collapsed?"›":"‹";width:30;height:32;anchors.right:parent.right;onClicked:root.collapsed=!root.collapsed}
            Glyph {symbol:"filter";visible:!root.collapsed;y:7}
            Label {x:24;text:"条件筛选";visible:!root.collapsed;font.bold:true;font.pixelSize:18;height:32}
            Action {
                text:"重置";flat:true;height:32;x:116;visible:!root.collapsed
                onClicked:root.reset()
            }
            Flickable {
                    pixelAligned:true;
                y:48;height:parent.height-y-(sideLinks.visible?sideLinks.height:0)-18;width:parent.width;clip:true;visible:!root.collapsed
                contentHeight:filters.height+18;boundsBehavior:Flickable.StopAtBounds
                Column {
                    id:filters;width:parent.width-8;spacing:8
                    component Heading: Column {
                        property string title
                        width:filters.width;spacing:17
                        Rectangle {width:parent.width;height:1;color:root.line}
                        Label {text:"◇  "+parent.title;font.bold:true;height:25}
                    }
                    Action {width:parent.width;height:32;size:13;text:"复制筛选链接";onClicked:{root.copy(root.filterCode());root.notify("已复制，粘贴到观众端搜索框可还原")}}
                    Heading {title:"平台"}
                    Row {
                        spacing:6
                        Action {text:"PC";width:98;selected:root.pc;onClicked:{root.pc=!root.pc;root.apply()}}
                        Action {text:"安卓";width:98;selected:root.android;onClicked:{root.android=!root.android;root.apply()}}
                    }
                    Label {text:"同时勾选只看双端";color:root.dim;font.pixelSize:12;height:27}
                    Heading {title:"封面"}
                    Row {
                        spacing:6
                        Repeater {model:["有封面","缺封面"]
                            Action {required property int index;required property string modelData;width:98;text:modelData;selected:root.coverFilter===index+1;onClicked:{root.coverFilter=selected?0:index+1;root.apply()}}
                        }
                    }
                    Repeater {
                        model:root.collapsed||!root.startupReady?[]:catalog.groups
                        delegate: Column {
                            id:group
                            required property var modelData
                            property bool expanded:false
                            width:filters.width;spacing:7
                            Heading {title:group.modelData.name}
                            Grid {
                                columns:group.modelData.name==="来源"?1:2;spacing:5
                                Repeater {
                                    model:group.expanded?group.modelData.items:group.modelData.items.slice(0,10)
                                    delegate:Action {
                                        required property var modelData
                                        width:group.modelData.name==="来源"?201:98;height:34;size:12
                                        text:modelData.label+"  "+(root.revision>=0?catalog.amount(modelData.key):0)
                                        selected:root.selectedKeys.includes(modelData.key)
                                        onClicked:{
                                            let k=modelData.key
                                            root.selectedKeys=selected?root.selectedKeys.filter(f=>f!==k):root.selectedKeys.concat([k])
                                            root.apply()
                                        }
                                    }
                                }
                            }
                            Action {visible:group.modelData.items.length>10;flat:true;height:28;size:12;text:group.expanded?"收起":"展开全部  "+group.modelData.items.length;onClicked:group.expanded=!group.expanded}
                        }
                    }
                }
                Basic.ScrollBar.vertical: Basic.ScrollBar {width:5}
            }
            Column {
                id:sideLinks;width:parent.width-10;visible:!root.collapsed&&(root.showDrives||(catalog.profile.groups||[]).length>0);anchors.bottom:parent.bottom;anchors.bottomMargin:6;spacing:5
                Rectangle {width:parent.width;height:1;color:root.line}
                DriveLinks {width:parent.width;group:root.showDrives?catalog.drives:{};compact:true}
                Command {visible:(catalog.profile.groups||[]).length>0;symbol:"batch";title:"QQ 交流群";width:parent.width;height:34;onClicked:panels.open(2)
                    Rectangle {width:4;height:parent.height;color:root.yellow}
                }
            }
        }
        Item {
            id:content;x:side.width+24;width:parent.width-x;height:parent.height
            Row {
                id:heading;visible:!picker.picking;spacing:12;height:40
                transform:Arrival {id:headingTransition;lightweight:true;epoch:root.tab*10+root.mode}
                opacity:root.lite?1:0.65+headingTransition.progress*.35
                Rectangle {width:6;height:23;y:9;rotation:10;color:root.yellow}
                Label {text:root.pages[root.tab];font.pixelSize:24;font.bold:true;height:40}
                Label {text:catalog.total.toLocaleString(Qt.locale("en_US"),'f',0);color:root.dim;font.bold:true;height:40}

            }
            Row {
                id:viewButtons;visible:!picker.picking;anchors.right:parent.right;anchors.rightMargin:12;spacing:12
                Row {
                    Repeater {
                        model:["封面","列表","紧凑","瀑布流"]
                        delegate: Command {
                            required property int index
                            required property string modelData
                            symbol:["library","list","compact","flow"][index];hint:modelData
                            width:content.width<710?35:40;selected:root.mode===index;onClicked:root.changeMode(index)
                        }
                    }
                }
                Command {symbol:"shuffle";hint:"随机打开一款游戏";enabled:catalog.count>0;width:40;onClicked:root.show(catalog.randomRow())}
                SortMenu {id:sorter;choices:root.sorts;current:root.order
                    onPicked:i=>{root.order=i;root.apply();grid.forceActiveFocus()}
                }
            }
            PickBar {id:picker;width:picking?Math.min(460,content.width):content.width<710?44:100;x:picking?0:viewButtons.x-width-8}
            Label {anchors.centerIn:parent;visible:!catalog.count;text:["没有找到匹配的游戏","还没有收藏","还没有浏览记录","暂时没有推荐作品"][root.tab];font.pixelSize:20}
            Rectangle {
                id:lookupBar;y:46;width:parent.width-14;height:40;color:root.sheet;visible:catalog.lookupInfo.length>0
                Rectangle {width:4;height:parent.height;color:root.yellow}
                Label {x:12;height:40;width:parent.width-lookupActions.width-24;text:catalog.lookupInfo}
                Row {id:lookupActions;anchors.right:parent.right
                    Action {visible:catalog.hiddenMatches;text:"在全部中查找";flat:true;onClicked:{root.tab=0;root.pc=false;root.android=false;root.selectedKeys=[];root.coverFilter=0;root.apply()}}
                    Action {visible:catalog.missing.length>0;text:"复制未找到的编号";onClicked:root.copy(catalog.missing)}
                }
            }
            GridView {
                    pixelAligned:true
                GameWheel {viewport:grid}
                PointHandler {parent:grid;onActiveChanged:if(active)root.stopWheel()}
                id:grid;onMovementStarted:root.clearPreview();y:lookupBar.visible?96:52;width:parent.width;height:parent.height-y-(root.paged?52:0);clip:true
                visible:root.mode!==3;model:visible?catalog:null
                readonly property int cols:root.mode===0?Math.max(2,Math.floor(width/[245,197,306][root.density])):1
                cellWidth:Math.floor(width/cols)
                cellHeight:root.mode===0?Math.round((cellWidth-16)*9/16)+93:root.mode===1?108:57
                cacheBuffer:startupReady?cellHeight*(root.lite?2:3):0
                reuseItems:true;boundsBehavior:Flickable.StopAtBounds
                keyNavigationEnabled:true
                Keys.onReturnPressed:root.show(currentIndex)
                Basic.ScrollBar.vertical: Basic.ScrollBar {
                    width:9;policy:Basic.ScrollBar.AsNeeded
                    contentItem: Rectangle {implicitWidth:6;color:parent.pressed?root.ink:root.dim;opacity:parent.active?0.8:0.45}
                }
                delegate: LibraryTile {
                    required property int index
                    row:index;width:grid.cellWidth;height:grid.cellHeight
                }
            }
            Flickable {
                    pixelAligned:true;
                GameWheel {viewport:flow}
                PointHandler {parent:flow;onActiveChanged:if(active)root.stopWheel()}
                id:flow;onMovementStarted:root.clearPreview();
                visible:root.mode===3;clip:true
                y:grid.y;width:grid.width;height:grid.height
                boundsBehavior:Flickable.StopAtBounds
                property int first:0
                property int capacity:0
                property int generation:0
                function arrange(index){
                    if(!visible)return
                    root.stopWheel()
                    resizeFlow.stop()
                    contentHeight=catalog.layoutFlow(Math.floor(width),Math.max(2,Math.floor(width/[245,197,306][root.density])))
                    generation++
                    contentY=Math.max(0,Math.min(contentHeight-height,catalog.rectAt(index).y))
                    sync()
                }
                function sync(){
                    if(!visible)return
                    const top=catalog.firstAt(contentY-160-catalog.flowBuffer())
                    const end=Math.min(catalog.count,catalog.firstAt(contentY+height+160)+1)
                    capacity=Math.max(capacity,end-top)
                    first=top
                }
                onContentYChanged:sync()
                onWidthChanged:if(visible)resizeFlow.restart()
                onHeightChanged:sync()
                Timer{id:resizeFlow;interval:65;onTriggered:flow.arrange(Math.min(catalog.count-1,catalog.firstAt(flow.contentY)))}
                Component.onCompleted:if(visible)arrange(0)
                Basic.ScrollBar.vertical:Basic.ScrollBar {width:9}
                Repeater {
                    id:flowTiles;model:flow.visible?flow.capacity:0
                    delegate:LibraryTile {
                        required property int index
                        row:flow.first+(index-flow.first%flow.capacity+flow.capacity)%flow.capacity
                        property rect frame:flow.generation>=0?catalog.rectAt(row):Qt.rect(0,0,0,0)
                        entry:root.revision>=0&&row<catalog.count?catalog.tile(row):({})
                        visible:row<catalog.count&&frame.width>0
                        x:frame.x;y:frame.y;width:frame.width;height:frame.height
                    }
                }
            }
            Row {
                visible:root.paged;spacing:8;anchors.bottom:parent.bottom;anchors.horizontalCenter:parent.horizontalCenter
                Action {visible:parent.parent.width>540;text:"首页";enabled:catalog.page>0;onClicked:root.turnPage(0)}
                Action {text:"上一页";enabled:catalog.page>0;onClicked:root.turnPage(catalog.page-1)}
                Rectangle {
                    width:66;height:38;color:root.sheet
                    border.color:jump.activeFocus&&!jump.acceptableInput?"#d85047":jump.activeFocus?root.ink:root.line
                    TextInput {
                        renderType:Text.QtRendering
                        id:jump;anchors.fill:parent;color:root.ink;selectByMouse:true
                        horizontalAlignment:TextInput.AlignHCenter;verticalAlignment:TextInput.AlignVCenter
                        text:String(catalog.page+1);validator:IntValidator {bottom:1;top:root.pageCount}
                        onActiveFocusChanged:if(activeFocus)selectAll()
                        onAccepted:root.jumpToPage()
                        Keys.onEscapePressed:{text=Qt.binding(()=>String(catalog.page+1));grid.forceActiveFocus()}
                    }
                }
                Label {height:38;color:root.dim;text:" / "+root.pageCount+" 页"}
                Action {id:jumpButton;text:"跳转";enabled:jump.acceptableInput&&catalog.total>0;onClicked:root.jumpToPage()}
                Action {text:"下一页";enabled:catalog.page+1<root.pageCount;onClicked:root.turnPage(catalog.page+1)}
                Action {visible:parent.parent.width>540;text:"末页";enabled:catalog.page+1<root.pageCount;onClicked:root.turnPage(root.pageCount-1)}
            }
        }
    }
    Loader {
        id:hints
        active:query.activeFocus&&query.text.length>0&&!debounce.running&&catalog.count>0&&!panels.opened&&root.opened<0
        width:searchBox.width;x:searchBox.mapToItem(root.contentItem,0,0).x;y:60
        sourceComponent:Column {
            Repeater {
                model:Math.min(5,catalog.count)
                delegate:Action {
                    required property int index
                    property var hit:root.revision>=0?catalog.tile(index):({})
                    width:hints.width;alignLeft:true;size:13
                    text:"#"+(hit.number||"")+"    "+(hit.name||"")
                    onClicked:root.show(index)
                }
            }
        }
    }
    Timer {
        id:hoverCard;interval:520;property var tile:null
        onTriggered:{
            if(!tile||!tile.visible||root.lite||wheelMotion.running||grid.moving||flow.moving||root.opened>=0||panels.opened||sorter.expanded||quick.active)return
            let d=catalog.get(tile.row)
            if(!d.name)return
            let p=tile.mapToItem(root.contentItem,tile.width-12,0)
            peek.x=p.x+peek.width<root.width?p.x:Math.max(8,p.x-tile.width-peek.width+12)
            peek.y=Math.min(root.height-220,Math.max(8,p.y))
            peek.dataItem=d;peek.active=true
        }
    }
    Loader {
        id:peek;active:false;width:316;height:204;property var dataItem:({})
        sourceComponent:Rectangle {
            color:root.sheet;border.color:root.dim
            Rectangle {width:parent.width;height:3;color:root.yellow}
            Column {x:14;y:15;width:parent.width-28;spacing:8
                Label {width:parent.width;font.bold:true;text:"#"+peek.dataItem.number+"   "+peek.dataItem.name;height:24}
                Label {width:parent.width;text:peek.dataItem.source+"  /  "+peek.dataItem.platform;color:root.dim}
                Label {width:parent.width;text:peek.dataItem.tags||"暂无标签";color:root.dim}
                Label {width:parent.width;text:peek.dataItem.summary||peek.dataItem.note||"暂无简介";wrapMode:Text.Wrap;maximumLineCount:4;height:88;verticalAlignment:Text.AlignTop}
            }
        }
    }
    function clearPreview(){hoverCard.stop();hoverCard.tile=null;peek.active=false}
    function trackTile(tile,inside){
        if(picker.picking)return
        if(!inside){if(hoverCard.tile===tile)clearPreview();return}
        if(root.lite||wheelMotion.running||grid.moving||flow.moving)return
        clearPreview();hoverCard.tile=tile;hoverCard.restart()
    }
    function quickMenu(row,point){
        stopWheel()
        clearPreview();quick.row=row;quick.game=catalog.tile(row)
        quick.menuX=Math.min(point.x,root.width-168);quick.menuY=Math.min(point.y,root.height-166);quick.active=true
    }
    Loader {
        id:quick;anchors.fill:parent;active:false
        property int row:0;property var game:({});property int menuX:0;property int menuY:0
        sourceComponent:Item {
            MouseArea {anchors.fill:parent;acceptedButtons:Qt.AllButtons;onClicked:quick.active=false;onWheel:wheel=>wheel.accepted=true}
            Column {x:quick.menuX;y:quick.menuY
                Action {width:158;text:"查看详情";onClicked:root.show(quick.row)}
                Action {width:158;text:"复制编号  #"+quick.game.number;onClicked:{root.copy(quick.game.number);quick.active=false}}
                Action {width:158;text:"复制名称";onClicked:{root.copy(quick.game.name);quick.active=false}}
                Action {width:158;text:quick.game.favorite?"取消收藏":"加入收藏";onClicked:{root.favorite(quick.row);quick.active=false}}
            }
        }
    }
    Loader {
        id:details;anchors.fill:parent;active:false;visible:root.opened>=0
        sourceComponent: Rectangle {
        id:detail;anchors.fill:parent;color:"#900e1115"
        readonly property alias shareButton:detailShare
        function present(){
            description.cancelFlick();description.contentY=0
            forceActiveFocus()
            appear.play()
        }
        MouseArea {anchors.fill:parent;onClicked:root.dismiss()}
        Rectangle {
            id:sheetBox
            width:Math.min(1170,parent.width-48);height:Math.min(718,parent.height-36)
            color:root.sheet;anchors.centerIn:parent
            readonly property bool dense:height<640||detailDrives.implicitHeight>60
            MouseArea {anchors.fill:parent}
            Image {anchors.fill:parent;source:"qrc:/terrain.svg";fillMode:Image.PreserveAspectCrop;opacity:0.095;asynchronous:true}
            Image {
                anchors.fill:parent;fillMode:Image.Tile;opacity:catalog.dark?.04:.032
                source:"data:image/svg+xml,"+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><path d="M0 10L10 0" stroke="'+root.ink+'"/></svg>')
            }
            Stripe {width:parent.width}
            Column {
                y:4
                Repeater {model:["#f352ff",root.yellow,"#00d9ff"]
                    Rectangle {required property var modelData;color:modelData;width:6;height:70}}
            }
            transform:Arrival {id:appear;distance:7;durationMs:240}
            opacity:0.72+appear.progress*.28
            Image {
                x:43;y:sheetBox.dense?16:23;width:sheetBox.dense?156:192;height:width/4
                source:"image://poster/wordmark-"+(catalog.dark?"dark":"light")
                sourceSize.width:Math.round(width*Screen.devicePixelRatio)
                fillMode:Image.PreserveAspectFit
            }
            Command {symbol:"close";hint:"关闭详情";anchors.right:parent.right;anchors.rightMargin:14;y:12;width:44;height:44;extent:24;flat:true;onClicked:root.dismiss()}
            Row {
                anchors.right:parent.right;anchors.rightMargin:76;y:sheetBox.dense?12:18;spacing:16
                Label {height:code.height;text:"GAME  NO.";font.letterSpacing:1.3;font.bold:true;color:root.dim}
                Action {
                    id:code;height:sheetBox.dense?44:53;width:Math.max(134,Math.min(260,digits.implicitWidth+36))
                    selected:true;onClicked:root.copy(root.game.number)
                    Accessible.name:"复制编号 "+digits.text
                    Label {id:digits;anchors.fill:parent;anchors.margins:3;text:"#"+(root.game.number||"");font.bold:true
                        font.pixelSize:sheetBox.dense?29:35;minimumPixelSize:14;fontSizeMode:Text.HorizontalFit;horizontalAlignment:Text.AlignHCenter;color:"#1b211f"}
                }
            }
            Action {width:44;height:88;anchors.verticalCenter:parent.verticalCenter;text:"‹";size:38;enabled:root.canPrevious;onClicked:root.show(root.opened-1)}
            Action {width:44;height:88;anchors.verticalCenter:parent.verticalCenter;anchors.right:parent.right;text:"›";size:38;enabled:root.canNext;onClicked:root.show(root.opened+1)}
            Item {
                id:spread
                x:60;y:sheetBox.dense?72:92;width:parent.width-120
                height:(accessBar.visible?accessBar.y-15:bottomRule.y-15)-y
                Rectangle {
                    id:coverPreview;width:Math.floor(parent.width*.44);height:parent.height-(slideNav.visible?48:0);color:"transparent";clip:true
                    Image {
                        anchors.fill:parent;opacity:.23;fillMode:Image.Tile
                        source:"data:image/svg+xml,"+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="9" height="9"><circle cx="2" cy="2" r="1.1" fill="'+root.ink+'"/></svg>')
                    }
                    Rectangle {width:parent.width*.26;height:width;rotation:-12;color:root.yellow;opacity:.45;x:18;y:20}
                    Rectangle {width:parent.width*.24;height:width;rotation:14;color:root.dim;opacity:.23;anchors.right:parent.right;anchors.bottom:parent.bottom;anchors.margins:14}
                    Image {anchors.fill:parent;id:posterArt;source:detail.visible&&root.game.images?(root.game.images[root.slide]||""):"";fillMode:Image.PreserveAspectFit;asynchronous:true;sourceSize.width:root.lite?620:860}
                    Image {anchors.fill:parent;visible:posterArt.status!==Image.Ready;source:detail.visible&&root.slide===0&&root.game.backup!==root.game.full?(root.game.backup||""):"";asynchronous:true;sourceSize.width:620;fillMode:Image.PreserveAspectFit}
                    Column {
                        visible:!root.game.full||(posterArt.status===Image.Error&&(root.slide!==0||!root.game.backup))
                        anchors.centerIn:parent;spacing:10
                        Image {source:"qrc:/app.png";width:Math.min(112,coverPreview.height*.44);height:width;anchors.horizontalCenter:parent.horizontalCenter}
                        Label {anchors.horizontalCenter:parent.horizontalCenter;text:root.game.full?"预览图无法加载":"暂无封面";font.bold:true;color:root.dim}
                    }
                    MouseArea {anchors.fill:parent;enabled:!!root.game.full;cursorShape:Qt.PointingHandCursor;onClicked:zoom.visible=true}
                }
                Item {
                    anchors.left:coverPreview.right;anchors.leftMargin:32;anchors.right:parent.right
                    height:parent.height
                    Flickable {
                        pixelAligned:true
                        id:description;anchors.fill:parent;clip:true;contentHeight:notes.implicitHeight+5
                        boundsBehavior:Flickable.StopAtBounds;flickableDirection:Flickable.VerticalFlick
                        Column {
                            id:notes;width:description.width-12;spacing:sheetBox.dense?10:15
                            GameTitle {
                                original:root.game.name||"";width:parent.width
                                height:mixed?Math.max(92,implicitHeight):implicitHeight
                                font.pixelSize:sheetBox.dense?29:36;font.bold:true;wrapMode:Text.Wrap;elide:Text.ElideNone
                            }
                            Rectangle {
                                width:parent.width;height:31;color:root.yellow
                                Label {x:11;width:parent.width-22;height:parent.height;color:"#202621";font.bold:true
                                    text:[root.game.source,root.game.platform,root.game.id,root.game.rating>=0?"★ "+root.game.rating:""].filter(Boolean).join("    /    ")}
                            }
                            Label {visible:!!text;width:parent.width;text:root.game.tags||"";color:root.dim;font.bold:true;wrapMode:Text.Wrap}
                            Rectangle {
                                visible:!!(root.game.summary||root.game.note||root.game.aliases)
                                width:180;height:34;color:root.ink
                                Rectangle {width:6;height:parent.height;color:root.yellow}
                                Label {x:16;height:parent.height;text:"游戏简介   /   STORY";font.bold:true;font.pixelSize:16;color:root.sheet}
                            }
                            Label {visible:!!text;width:parent.width;text:root.game.aliases||"";color:root.dim;wrapMode:Text.Wrap}
                            Label {visible:!!text;width:parent.width;text:root.game.note||"";wrapMode:Text.Wrap;lineHeight:1.34;elide:Text.ElideNone;font.pixelSize:15}
                            Label {visible:!!text;width:parent.width;text:root.game.summary||"";wrapMode:Text.Wrap;lineHeight:1.34;elide:Text.ElideNone;font.pixelSize:15}
                            Action {visible:!!root.game.website;text:"打开作品网站 ↗";onClicked:catalog.openLink(root.game.website)}
                            Repeater {model:root.game.links||[]
                                Action {required property var modelData;text:modelData.title+" ↗";width:notes.width;onClicked:catalog.openLink(modelData.url)}
                            }
                        }
                        Basic.ScrollBar.vertical: Basic.ScrollBar {}
                    }
                }
                Row {
                    id:slideNav;anchors.horizontalCenter:coverPreview.horizontalCenter;anchors.bottom:parent.bottom;spacing:10
                    visible:!!root.game.images&&root.game.images.length>1
                    Action {text:"‹";onClicked:root.slide=(root.slide+root.game.images.length-1)%root.game.images.length}
                    Label {height:38;text:(root.slide===0?"封面":"预览图")+"   "+(root.slide+1)+" / "+(root.game.images?root.game.images.length:0)}
                    Action {text:"›";onClicked:root.slide=(root.slide+1)%root.game.images.length}
                }
            }
            Item {
                id:accessBar;visible:detailDrives.items>0
                x:60;width:parent.width-120;height:Math.max(48,detailDrives.implicitHeight)
                anchors.bottom:bottomRule.top;anchors.bottomMargin:10
                Rectangle {width:parent.width;height:1;color:root.line}
                Column {anchors.verticalCenter:parent.verticalCenter;spacing:1
                    Label {text:"下载入口";font.bold:true;font.pixelSize:16}
                    Label {text:"DOWNLOAD";font.bold:true;color:root.dim;font.pixelSize:10;font.letterSpacing:1}
                }
                DriveLinks {
                    id:detailDrives;x:100;width:parent.width-100;anchors.verticalCenter:parent.verticalCenter
                    group:root.game.download||catalog.drives;copyLink:true
                }
            }
            Rectangle {id:bottomRule;x:26;y:parent.height-84;width:parent.width-52;height:1;color:root.line}
            component DetailButton: Basic.AbstractButton {
                id:button
                required property string symbol
                property bool primary:false
                width:Math.floor((parent.width-4*parent.spacing)/5);height:48
                hoverEnabled:true;focusPolicy:Qt.StrongFocus
                HoverHandler {cursorShape:Qt.PointingHandCursor}
                transform:Translate {
                    y:button.down?2:button.hovered?-2:0
                    Behavior on y {enabled:!root.lite&&catalog.motion!==2;NumberAnimation {duration:110;easing.type:Easing.OutCubic}}
                }
                background:Item {
                    Repeater {
                        model:3
                        Rectangle {required property int index
                            x:-index;y:2;width:parent.width+index*2;height:parent.height+index
                            radius:height/2;color:"#11000000";visible:!button.down}
                    }
                    Rectangle {
                        anchors.fill:parent;radius:height/2
                        color:button.primary?(button.down?"#ecdc00":root.yellow):button.down?"#323532":button.hovered?"#393d39":"#484b46"
                        border.width:1;border.color:button.visualFocus||button.hovered?root.ink:"transparent"
                        Rectangle {anchors.fill:parent;anchors.margins:2;radius:height/2;color:"transparent";border.color:"#29ffffff"}
                        Image {
                            anchors.right:parent.right;anchors.rightMargin:2;anchors.verticalCenter:parent.verticalCenter
                            width:132;height:44;sourceSize.width:264;sourceSize.height:88
                            opacity:button.hovered?.28:.16
                            source:"data:image/svg+xml,"+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="132" height="44" viewBox="0 0 132 44"><g stroke="'+(button.primary?"#655f08":"#ffffff")+'" fill="none" stroke-width=".85"><path d="M6 1c14 9 9 21 20 27s16 4 23 15M17 1c15 13 4 20 25 25s11 13 26 16M32 1c5 16 5 15 19 21s8 15 28 21M42 1c4 19 19 9 26 26s19 10 26 16M57 1c7 12 18 3 20 23s16 7 28 18M67 1c23 4 17 15 22 22s18 4 23 17M85 1c11 4 7 12 15 18s17 6 19 15M98 1c3 10 24 11 28 23"/></g></svg>')
                        }
                    }
                }
                contentItem:Item {
                    Label {anchors.centerIn:parent;text:button.text;font.bold:true;font.pixelSize:sheetBox.width<990?14:16
                        color:button.primary?"#202622":"#f2f2ec"}
                    Rectangle {anchors.right:parent.right;anchors.rightMargin:8;anchors.verticalCenter:parent.verticalCenter;width:28;height:28;radius:14
                        color:button.primary?"#353b11":"#f2f2ec"
                        Glyph {anchors.centerIn:parent;symbol:button.symbol;ink:button.primary?root.yellow:"#484b46";width:22;weight:3.2;solid:button.symbol==="star"}
                    }
                }
            }
            Row {
                x:26;width:parent.width-52;y:parent.height-66;spacing:12
                DetailButton {symbol:"star";text:root.game.favorite?"已收藏":"收藏";onClicked:root.favorite(root.opened)}
                DetailButton {symbol:"copy";text:"复制名称";onClicked:root.copy(root.game.name)}
                DetailButton {symbol:"search";text:"搜索作品";onClicked:catalog.search(root.game.name,root.engine)}
                DetailButton {symbol:"share";text:"复制分享";onClicked:root.copy("#"+root.game.number+" "+root.game.name)}
                DetailButton {id:detailShare;symbol:"export";text:"分享图片";primary:true;onClicked:poster.show(root.game,catalog.drives)}
            }
        }
    }
    }
    Loader {
        id:zoom;anchors.fill:parent;active:visible;visible:false
        sourceComponent:Rectangle {
        id:zoomBody;anchors.fill:parent;color:"#e5111416"
        property real factor:1
        property real dx:0
        property real dy:0
        function resetImage(){factor=1;dx=0;dy=0}
        function clampImage(){
            let mx=Math.max(0,(large.paintedWidth*factor-width)/2+32)
            let my=Math.max(0,(large.paintedHeight*factor-height)/2+32)
            dx=Math.max(-mx,Math.min(mx,dx));dy=Math.max(-my,Math.min(my,dy))
        }
        function scaleAt(n,u,v){
            let next=Math.max(.3,Math.min(6,n)),ratio=next/factor
            dx=u-(u-dx)*ratio;dy=v-(v-dy)*ratio;factor=next;clampImage()
        }
        onVisibleChanged:resetImage()
        onWidthChanged:if(visible)clampImage()
        onHeightChanged:if(visible)clampImage()
        Item {width:parent.width-70;height:parent.height-70;x:35+zoomBody.dx;y:35+zoomBody.dy;scale:zoomBody.factor
        Image {id:large;anchors.fill:parent;onSourceChanged:zoomBody.resetImage();source:zoom.visible&&root.game.images?(root.game.images[root.slide]||""):"";asynchronous:true;sourceSize.width:root.lite?1320:2200;fillMode:Image.PreserveAspectFit}
        Image {id:largeFallback;anchors.fill:large;source:zoom.visible&&large.status!==Image.Ready&&root.slide===0&&root.game.backup!==root.game.full?(root.game.backup||""):"";sourceSize.width:620;asynchronous:true;fillMode:Image.PreserveAspectFit}
        Label {anchors.centerIn:parent;color:"white";visible:zoom.visible&&(!root.game.full||(large.status===Image.Error&&largeFallback.status!==Image.Ready));text:root.game.full?"预览图无法加载":"暂无封面"}
        }
        MouseArea {
            anchors.fill:parent
            property real px
            property real py
            property real x0
            property real y0
            property bool moved
            onPressed:mouse=>{px=mouse.x;py=mouse.y;x0=zoomBody.dx;y0=zoomBody.dy;moved=false}
            onPositionChanged:mouse=>{
                if(!pressed)return
                moved=moved||Math.abs(mouse.x-px)+Math.abs(mouse.y-py)>5
                if(moved){zoomBody.dx=x0+mouse.x-px;zoomBody.dy=y0+mouse.y-py;zoomBody.clampImage()}
            }
            onWheel:event=>zoomBody.scaleAt(zoomBody.factor*(event.angleDelta.y>0?1.16:1/1.16),event.x-width/2,event.y-height/2)
            onClicked:if(!moved)zoom.visible=false
        }
        Row {
            anchors.bottom:parent.bottom;anchors.bottomMargin:14;anchors.horizontalCenter:parent.horizontalCenter;spacing:5
            Action {text:"−";onClicked:zoomBody.scaleAt(zoomBody.factor/1.25,0,0)}
            Action {text:"适应窗口";onClicked:zoomBody.resetImage()}
            Action {text:"原始比例";enabled:large.status===Image.Ready;onClicked:{zoomBody.resetImage();zoomBody.scaleAt(large.sourceSize.width/Math.max(1,large.paintedWidth),0,0)}}
            Action {text:"＋";onClicked:zoomBody.scaleAt(zoomBody.factor*1.25,0,0)}
        }
        Action {text:"‹";size:32;width:48;height:86;anchors.verticalCenter:parent.verticalCenter;enabled:root.multipleImages||root.canPrevious;onClicked:root.advance(-1)}
        Action {text:"›";size:32;width:48;height:86;anchors.verticalCenter:parent.verticalCenter;anchors.right:parent.right;enabled:root.multipleImages||root.canNext;onClicked:root.advance(1)}
        Action {text:"关闭";anchors.right:parent.right;onClicked:zoom.visible=false}
    }
    }
    Loader {
        id:panels;anchors.fill:parent;active:false
        property bool opened:!!item&&item.panel>0
        sourceComponent:Component{Panels {onPickSearch:function(t){query.text=t;root.apply()}}}
        function open(i){active=true;if(item)item.open(i)}
        function close(){if(item)item.close()}
    }
    Rectangle {
        id:tip;z:30;transform:Arrival {shown:tip.visible;distance:12}
        y:parent.height-65;visible:false;anchors.horizontalCenter:parent.horizontalCenter;width:280;height:40;color:root.yellow
        Label {anchors.centerIn:parent;color:"#20241f";text:root.message;font.bold:true}
        Timer {id:tipTime;interval:1200;onTriggered:tip.visible=false}
    }
    ResizeFrame {host:root;z:reader.visible?10001:1000}
    function demoStep(i){
        if(!demoMode)return
        if(i===1){root.width=940;root.height=660;root.changeMode(3)}
        if(i===2)panels.open(1)
        if(i===3){panels.close();catalog.dark=true;root.show(0)}
        if(i===4){root.dismiss();root.lite=true;root.paged=true;root.changeMode(1);root.apply()}
    }
    Timer {
        running:benchMode&&typeof designProbe!=="undefined";interval:410;repeat:true
        property int step:0
        function shot(n){if(!designProbe.shot(root,n))Qt.exit(118)}
        onTriggered:{
            if(searchBox.x<primaryTabs.x+primaryTabs.width||searchBox.width<125){console.log("header collision",root.width,searchBox.x,searchBox.width);Qt.exit(124);return}
            if(step===0){shot(40);root.lite=false;catalog.motion=0;panels.open(1)}
            if(step===1){if(!panels.opened){Qt.exit(119);return};shot(10);panels.close();root.show(0)}
            if(step===2){if(root.opened!==0){Qt.exit(120);return};shot(11);root.advance(1)}
            if(step===3){if(root.opened!==1){Qt.exit(121);return};root.dismiss();catalog.dark=true;root.width=960;root.height=650;panels.open(2)}
            if(step===4){shot(12);panels.close();root.lite=true;catalog.motion=2;root.changeMode(2)}
            if(step===5){if(headingTransition.running){Qt.exit(122);return};shot(13);designProbe.corner(root,90,65)}
            if(step===6){if(Math.abs(root.width-1050)>2||Math.abs(root.height-715)>2){console.log("resize failure",root.width,root.height);Qt.exit(123);return}
                root.width=930}
            if(step===7)root.width=1100
            if(step===8){
                root.paged=true;root.apply()
                root.show(catalog.count-1);root.advance(1)
                if(root.opened!==0||catalog.page!==1||root.game.id!==catalog.get(0).id){Qt.exit(171);return}
            }
            if(step===9){
                shot(14)
                if(grid.itemAtIndex(0)?.entry.id!==root.game.id||grid.itemAtIndex(0)?.entry.thumb!==root.game.thumb){Qt.exit(172);return}
                root.advance(-1)
                if(catalog.page!==0||root.opened!==catalog.count-1){Qt.exit(173);return}
                query.text="qa-no-match-474"
            }
            if(step===10){
                if(!root.pendingSearch||catalog.get(root.opened).id!==root.game.id){Qt.exit(174);return}
                root.favorite(root.opened)
                if(!root.game.favorite){Qt.exit(175);return}
                root.dismiss()
                if(catalog.count||root.pendingSearch){Qt.exit(176);return}
                root.paged=false;root.reset();root.show(catalog.count-1)
                if(root.canNext){Qt.exit(177);return}
                root.dismiss();root.paged=true;root.apply()
            }
            if(step===11){
                jump.text=String(root.pageCount+1);if(jumpButton.enabled){Qt.exit(183);return}
                jump.text=String(root.pageCount);designProbe.send(jumpButton,0)
            }
            if(step===12){
                if(catalog.page!==root.pageCount-1||grid.itemAtIndex(0)?.entry.id!==catalog.get(0).id){Qt.exit(184);return}
                shot(55)
                console.log("PASS desktop settings, details, navigation, resources, motion off, resize, header, paging and deferred search");Qt.quit()
            }
            step++
        }
    }
    readonly property bool wheelTest:benchMode&&Qt.application.arguments.includes("--wheel")
    Timer {
        running:root.wheelTest&&typeof pointerProbe!=="undefined";repeat:true;interval:85
        property int step:0
        property int modeIndex:0
        property real stride:0
        property real first:0
        property real second:0
        onTriggered:{
            if(!root.startupReady||(step===0&&catalog.count<1))return
            const view=root.mode===3?flow:grid
            if(step===0){
                root.lite=false;catalog.motion=0;root.paged=false;root.changeMode(modeIndex);root.apply()
            }else if(step===2){
                stride=root.mode===3?root.flowStep(flow.width/2,0,true):grid.cellHeight*(root.mode===2?2:1)
                pointerProbe.send(view,-120)
                if(!wheelMotion.running||Math.abs(wheelMotion.destination-view.originY-stride)>1){
                    console.log("wheel start failed",root.mode,stride,view.contentY,wheelMotion.destination,wheelMotion.running);Qt.exit(101);return
                }
            }else if(step===3)first=view.contentY-view.originY
            else if(step===4)second=view.contentY-view.originY
            else if(step===6){
                console.log("wheel mode",root.mode,"stride",stride,"samples",first,second,view.contentY-view.originY)
                if(first<=0||second<first||Math.abs(view.contentY-view.originY-stride)>1||wheelMotion.running){Qt.exit(102);return}
                pointerProbe.send(view,120)
            }else if(step===10){
                if(Math.abs(view.contentY-view.originY)>1){Qt.exit(103);return}
                if(++modeIndex<4){step=0;return}
                root.changeMode(0);root.apply();root.lite=true
            }else if(step===12){
                for(let k=0;k<3;k++)pointerProbe.send(grid,-120)
            }else if(step===16){
                if(Math.abs(grid.contentY-grid.originY-3*grid.cellHeight)>1){Qt.exit(104);return}
                pointerProbe.send(grid,-120)
            }else if(step===17){
                first=grid.contentY
                pointerProbe.send(grid,120)
                if(wheelMotion.destination>=first){Qt.exit(105);return}
            }else if(step===21){
                if(Math.abs(grid.contentY-first+grid.cellHeight)>1){Qt.exit(106);return}
                first=grid.contentY;pointerProbe.send(grid,0,-11)
                if(Math.abs(grid.contentY-first-11)>1||wheelMotion.running){Qt.exit(107);return}
                catalog.motion=2;first=grid.contentY;pointerProbe.send(grid,-120)
                if(Math.abs(grid.contentY-first-grid.cellHeight)>1||wheelMotion.running){Qt.exit(108);return}
                grid.positionViewAtEnd()
            }else if(step===23){
                first=grid.contentY;pointerProbe.send(grid,-120)
                if(Math.abs(grid.contentY-first)>1||wheelMotion.running){Qt.exit(109);return}
                catalog.motion=0;root.paged=true;root.apply()
            }else if(step===25){
                pointerProbe.send(grid,-120);root.turnPage(1)
            }else if(step===29){
                if(catalog.page!==1||!grid.atYBeginning||wheelMotion.running){Qt.exit(110);return}
                console.log("PASS viewer wheel, 4 layouts, burst, reverse, pixels, motion off, edge and paging");Qt.quit()
            }
            step++
        }
    }
    // No automation runs during a normal launch. This path never writes user preferences.
    Timer {
        running:benchMode && !root.wheelTest && typeof pointerProbe!=="undefined";repeat:true;interval:180
        property int step:0
        property var choices:[8,7,3,4,1,2,5,6,9,0,8,7,0]
        property string before:""
        onTriggered:{
            let n=Math.floor(step/3),i=choices[n]
            if(step===0&&(!root.startupReady||!grid.itemAtIndex(0)))return
            if(step%3===0){
                before=catalog.get(0).id
                pointerProbe.send(sorter,0)
            }else if(step%3===1){
                if(!sorter.expanded||!sorter.itemAt(i)){pointerProbe.capture(root,false);console.log("MENU FAILED",sorter.expanded,sorter.itemAt(i),sorter.x,sorter.y);Qt.exit(82);return}
                if(!n||n===6)pointerProbe.capture(root,false)
                pointerProbe.send(sorter.itemAt(i),0)
            }else{
                let first=root.mode===3?flowTiles.itemAt(0):grid.itemAtIndex(0),id=catalog.get(0).id
                console.log("mouse sort",i,root.order,before,id,catalog.get(0).number,first?first.entry.id:"none")
                if(sorter.expanded||root.order!==i||!first||first.entry.id!==id||catalog.page!==0||(i===8&&before===id)){Qt.exit(83);return}
                if(n===4){root.width=930;root.height=630;catalog.dark=true;root.changeMode(1)}
                if(n===7){root.paged=true;root.apply();root.changeMode(2)}
                if(n===9){root.changeMode(3);root.turnPage(1)}
                if(n===choices.length-1){console.log("PASS menu clicks");Qt.quit();return}
            }
            step++
        }
    }
    Timer {
        running:benchMode && !Qt.application.arguments.includes("--test-share") && !Qt.application.arguments.includes("--qa-consent") && !Qt.application.arguments.includes("--qa-incoming") && typeof pointerProbe==="undefined" && typeof designProbe==="undefined";repeat:true;interval:300
        property int phase:0
        property int step:0
        property int trial:0
        property int blank:0
        property int samples:0
        property double lastTick:0
        property int worst:0
        property var intervals:[]
        onTriggered:{
            if(phase===0){
                console.log("start",catalog.count,root.loaded)
                if(catalog.count<2156){Qt.exit(6);return}
                root.android=true;root.apply()
                if(catalog.count<23){Qt.exit(7);return}
                root.pc=true;root.apply()
                if(catalog.count<23){Qt.exit(8);return}
                root.pc=false;root.android=false;query.text="#46";root.apply()
                let token=root.filterCode()
                root.reset();query.text=token;root.apply()
                if(query.text!=="#46"){Qt.exit(55);return}
                root.quickMenu(0,Qt.point(40,40));quick.active=false
                console.log("filter-link-ok")
                if(catalog.get(0).number!=="46"){Qt.exit(9);return}
                root.favorite(0);root.tab=1;root.apply()
                if(catalog.count!==1){Qt.exit(10);return}
                root.favorite(0);root.tab=0;query.clear();root.apply()
                console.log("filters-ok");root.showMaximized()
            }else if(phase===1){console.log("restore",root.width,root.height);root.showNormal()}
            else if(phase===2){console.log("maximize");root.showMaximized()}
            else if(phase===3){console.log("scroll-start",root.width,root.height);interval=23}
            else if(phase===4){
                let now=Date.now()
                if(lastTick>0){worst=Math.max(worst,now-lastTick);intervals.push(now-lastTick)}
                lastTick=now
                let extent=Math.max(0,grid.contentHeight-grid.height)
                grid.contentY=grid.originY+extent*(step<=400?step/400:(800-step)/400)
                let tile=grid.itemAt(100,grid.contentY+grid.height*.6)
                if(tile && tile.entry.thumb){samples++;if(tile.sample.status!==Image.Ready)blank++}
                if(step===400)console.log("bottom",grid.contentY,catalog.get(catalog.count-1).id)
                if(++step<=800)return
                console.log("scroll-end",worst,root.loaded,root.failed,samples,blank);intervals.sort((a,b)=>a-b);console.log("timer intervals p50 p95 p99",intervals[400],intervals[760],intervals[792])
                interval=290
            }else if(phase<=10){console.log("mode",phase);root.changeMode((phase-4)%3)}
            else if(phase<=20){if(phase%2){console.log("open");root.show(phase)}else {console.log("dismiss");root.dismiss()}}
            else if(phase===21){
                console.log("baseline-end")
                if(compareOnly){if(root.failed||root.loaded<100)Qt.exit(11);else root.close();return}
                root.changeMode(3)
            }else if(phase===22){
                if(flow.capacity<4||flow.capacity>=150||flow.contentHeight<=flow.height){Qt.exit(12);return}
                flow.contentY=flow.contentHeight-flow.height
            }else if(phase===23){
                console.log("flow-pool",flow.capacity,flow.first)
                if(flow.first<1900){Qt.exit(13);return}
                root.paged=true;console.log("paging");root.apply();console.log("paged-on")
                if(catalog.count!==24){Qt.exit(14);return}
                root.turnPage(1);console.log("page-next")
                if(catalog.page!==1||catalog.count!==24){Qt.exit(15);return}
                root.turnPage(999);console.log("page-last")
                if(catalog.count!==((catalog.total-1)%24+1)){Qt.exit(16);return}
                root.paged=false;root.apply();console.log("pages-off")
                root.changeMode(0);console.log("grid-again")
            }else if(phase===24){
                if(trial>0){
                    let first=grid.itemAtIndex(0)
                    if(!first||!first.visible||first.entry.id!==catalog.get(0).id){Qt.exit(64);return}
                }
                if(trial<20){
                    root.order=(trial+1)%10;trial++
                    console.log("sort-begin",trial,root.order);root.apply()
                    return
                }
                const fullCount=catalog.total
                let delays=[]
                for(let i=0;i<10;i++){
                    let start=Date.now()
                    root.order=i;root.apply();delays.push(Date.now()-start)
                    if(catalog.total!==fullCount||!catalog.get(0).id){Qt.exit(17);return}
                    if(i===7&&Number(catalog.get(0).number)>Number(catalog.get(catalog.count-1).number)){Qt.exit(61);return}
                }
                console.log("sort-model-ms",delays.join(","))
                let missingCovers=0
                for(let i=0;i<catalog.count;i++)if(!catalog.get(i).thumb)missingCovers++
                root.order=0;query.text="#46 #1";root.apply()
                if(catalog.count<2||catalog.get(0).number!=="46"){Qt.exit(18);return}
                query.text="#46 #999999";root.apply();if(catalog.missing!=="#999999"){Qt.exit(21);return}
                query.clear();root.coverFilter=2;root.apply()
                console.log("cover counts",fullCount,missingCovers,catalog.total)
                if(catalog.total!==missingCovers){Qt.exit(19);return}
                for(let i=0;i<catalog.count;i++)if(catalog.get(i).thumb){Qt.exit(19);return}
                root.coverFilter=1;root.apply()
                if(catalog.total!==fullCount-missingCovers){Qt.exit(19);return}
                root.reset();root.selectedKeys=[catalog.groups[0].items[0].key];root.apply()
                if(catalog.total>=fullCount||!catalog.total){Qt.exit(20);return}
                root.reset();panels.open(1)
            }else if(phase===25){panels.open(2)}
            else if(phase===26){panels.close();root.showMinimized()}
            else if(phase===27){root.showNormal();root.width=960;root.height=640}
            else if(phase===28){root.show(10);zoom.visible=true;zoom.item.scaleAt(2,25,25);if(zoom.item.factor!==2){Qt.exit(27);return};zoom.item.resetImage();catalog.chooseTheme(2);if(!catalog.automaticTheme){Qt.exit(28);return}}
            else if(phase===29){root.dismiss();console.log("extended-ok")}
            else{
                console.log("quit",root.loaded,root.failed)
                if(root.failed||root.loaded<100){Qt.exit(11);return}
                root.close()
            }
            phase++
        }
    }
}
