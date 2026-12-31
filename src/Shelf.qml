import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.Popup {
    id:shelf
    objectName:"libraryShelf"
    property bool mobile:false
    readonly property bool slim:parent.width<610
    readonly property int pad:slim?16:26
    readonly property bool small:height<500
    property bool hiddenList:false
    property var book:({})
    property string mode:"list"
    property string problem:""
    modal:true;focus:true;padding:0
    anchors.centerIn:parent
    width:slim?parent.width:Math.min(inspecting?910:740,parent.width-36)
    height:mode==="transfer"?Math.min(slim?550:460,parent.height-18):slim?parent.height:Math.min(650,parent.height-36)
    closePolicy:Basic.Popup.NoAutoClose
    background:Rectangle {color:root.sheet}
    Basic.Overlay.modal:Rectangle {color:"#97111215"}
    readonly property bool comparing:mode==="duplicates"
    readonly property bool inspecting:mode==="pair"
    function inspect(index){
        if(reader.busy||reader.scanning)return
        mode="pair";pairLoader.item.show(index,0)
    }
    readonly property var report:reader.duplicateInfo||({})
    property bool byNumber:false
    function compareLibraries(number){
        Qt.inputMethod.hide();delay.stop();byNumber=number;mode="duplicates"
        reader.scanDuplicates(number);books.positionViewAtBeginning()
    }
    function refresh(){reader.scan(search.text,hiddenList)}
    property var selectedIds:[]
    readonly property bool transferring:selectedIds.length>0
    property bool moving:false
    property bool finished:false
    readonly property bool syncing:mode==="sync"
    property int batchCount:0
    property bool reloadAfter:false
    property bool stopping:false
    property bool logOpen:false
    property bool logError:false
    property var logEntries:[]
    function showLog(){
        if(reader.busy)return
        Qt.inputMethod.hide()
        const names=new Map()
        for(const row of reader.libraries)names.set(row.slot,row.title)
        logEntries=reader.updateHistory().map(entry=>{
            entry.title=names.get(entry.slot)||"其他本地库"
            return entry
        })
        logOpen=true
        history.positionViewAtBeginning()
        history.forceActiveFocus()
    }
    property int failureCount:0
    function retryFailed(){
        if(reader.busy||!finished||!failureCount)return
        batchCount=0;stopping=false;problem=""
        let first=null
        for(let i=0;i<hosts.count;++i){
            let row=hosts.itemAt(i)
            row.checked=row.failed
            row.failed=false
            if(row.checked){
                if(!first)first=row
                ++batchCount
            }
        }
        finished=false
        Qt.callLater(function(){
            if(!first||!shelf.visible||!shelf.syncing)return
            details.contentY=Math.min(Math.max(0,details.contentHeight-details.height),Math.max(0,first.y-8))
        })
    }
    function beginSync(){
        logOpen=false;logError=false;failureCount=0;finished=false;batchCount=0;problem="";stopping=false;mode="sync"
    }
    function checkUpdates(){
        let jobs=[]
        for(let i=0;i<hosts.count;++i){
            let row=hosts.itemAt(i)
            if(!row.checked)continue
            if(!row.login||(row.password||row.login).length<4){
                problem=row.info.title+" · 请填写访问密码和至少 4 位卡片密码。"
                details.contentY=Math.min(Math.max(0,details.contentHeight-details.height),row.y)
                row.status=problem;return
            }
            jobs.push({slot:row.info.slot,server:row.info.server,login:row.login,password:row.password||row.login})
        }
        if(!jobs.length)return
        problem="";logError=false
        for(let i=0;i<hosts.count;++i){
            let row=hosts.itemAt(i)
            row.login="";row.password=""
            row.failed=false
            if(row.checked)row.status="等待检查"
        }
        details.contentY=0
        reader.updateLibraries(jobs)
    }
    function present(ids){
        selectedIds=ids||[];moving=false;finished=false
        mode="list";hiddenList=false;problem="";book={};search.clear();delay.stop()
        open();refresh();surface.forceActiveFocus()
    }
    // Closing releases every delegate. Keep the hand-off in the popup's context.
    function choose(entry){
        if(transferring){book=entry;mode="transfer";moving=false;problem="";return}
        const slot=entry.slot,game=entry.gameId||""
        reader.switchLibrary(slot,game,false)
        close()
    }
    function back(){
        if(reader.busy)return
        if(logOpen){logOpen=false;logEntries=[];logButton.forceActiveFocus();return}
        if(inspecting){pairLoader.item.back();return}
        if(finished){close();return}
        if(comparing){mode="list";refresh();books.positionViewAtBeginning();return}
        if(mode==="restore"){mode="edit";return}
        if(mode!=="list"){mode="list";problem="";Qt.inputMethod.hide();return}
        close()
    }
    property string customArt:""
    function modify(entry){
        customArt=entry.labels.image||""
        book=entry
        titleField.text=entry.labels.title||""
        keeper.text=entry.labels.keeper||""
        about.text=entry.labels.about||""
        pinned.selected=entry.pin
        hide.selected=hiddenList
        mode="edit";problem=""
    }
    function apply(){
        if(reader.busy)return
        Qt.inputMethod.hide()
        if(syncing){checkUpdates();return}
        if(mode==="transfer"){
            problem="";reader.transferGames(selectedIds,book.slot,moving)
        }else if(mode==="create"){
            reader.createLibrary(titleField.text)
        }else if(mode==="restore"){
            const key=book.slot
            close();reader.switchLibrary(key,"",true)
        }else{
            reader.configure(book.slot,pinned.selected,hide.selected,titleField.text,keeper.text,about.text,customArt)
            if(reader.shelfError){problem=reader.shelfError;return}
            mode="list"
        }
    }
    onClosed:{delay.stop();reader.closeShelf();Qt.inputMethod.hide();if(reloadAfter)reader.useLast()}
    Connections {
        target:reader;enabled:shelf.visible
        function onShelfArt(image,error){
            if(shelf.mode!=="edit")return
            shelf.problem=error
            if(image)shelf.customArt=image
            details.contentY=0
        }
        function onFileSelected(){shelf.close()}
        function onImported(){if(!shelf.transferring&&!shelf.inspecting)shelf.close()}
        function onLibraryProgress(slot,text,updated){
            for(let i=0;i<hosts.count;++i){
                let row=hosts.itemAt(i)
                if(row.info.slot!==slot)continue
                row.status=text
                if(updated&&row.info.active)shelf.reloadAfter=true
            }
        }
        function onLibraryOutcome(slot,state){
            for(let i=0;i<hosts.count;++i){
                let row=hosts.itemAt(i)
                if(row.info.slot===slot)row.failed=state==="failed"
            }
        }
        function onHistoryNotSaved(){shelf.logError=true}
        function onUpdatesFinished(){
            shelf.failureCount=0
            details.contentY=0
            for(let i=0;i<hosts.count;++i){
                let row=hosts.itemAt(i)
                if(row.failed)++shelf.failureCount
                if(row.status==="等待检查")row.status="已取消"
            }
            shelf.finished=true
        }
        function onTransferFinished(done,text){
            shelf.problem=text;shelf.finished=done
            if(done)picker.cancel()
        }
        function onEditFinished(error){if(shelf.mode==="create")shelf.problem=error}
    }
    component Field:Basic.TextField {
        width:parent.width;height:46;selectByMouse:true
        leftPadding:12;rightPadding:12;color:root.ink;font.pixelSize:15;placeholderTextColor:root.dim
        background:Rectangle {color:catalog.dark?"#1a1d1e":"white";border.color:parent.activeFocus?root.ink:root.line}
    }
    component Caption:Label {width:parent.width;font.bold:true;font.pixelSize:14}
    contentItem:FocusScope {
        id:surface
        Keys.onEscapePressed:shelf.back()
        Rectangle {
            id:banner;width:parent.width;height:shelf.small?54:shelf.slim?76:90;color:"#1c2021";clip:true
            Image {anchors.fill:parent;source:"qrc:/terrain.svg";sourceSize.width:710;asynchronous:true;fillMode:Image.PreserveAspectCrop;opacity:root.lite?0:.26}
            Rectangle {height:3;width:parent.width;color:root.yellow
                Rectangle {x:parent.width*.5;width:parent.width*.25;height:3;color:"#00d5ff"}
                Rectangle {x:parent.width*.75;width:parent.width*.25;height:3;color:"#fc54f6"}
            }
            Rectangle {x:shelf.pad;y:parent.height*.5-height*.5;width:5;height:shelf.small?24:38;color:root.yellow;rotation:9}
            Column {x:shelf.pad+17;anchors.verticalCenter:parent.verticalCenter;spacing:3
                Label {font.pixelSize:shelf.small?19:23;font.bold:true;color:"#f5f6ee"
                    text:shelf.transferring?(shelf.mode==="list"?"选择目标库":shelf.finished?"转库结果":"作品转库"):({list:"我的书架",duplicates:"跨库查重",pair:"作品对比",sync:shelf.logOpen?"更新记录":"多库更新",edit:"管理游戏库",restore:"恢复上一版",create:"新建游戏库"})[shelf.mode]}
                Label {visible:!shelf.small;text:"L I B R A R Y   /   0 5 . 1";font.pixelSize:10;color:"#b7c0c1";font.bold:true}
            }
            Image {visible:!shelf.small&&shelf.width>345;anchors.right:exit.left;anchors.rightMargin:14;anchors.verticalCenter:parent.verticalCenter
                source:"qrc:/browse.svg";width:shelf.slim?72:104;height:parent.height-12;fillMode:Image.PreserveAspectFit;asynchronous:true}
            Basic.AbstractButton {
                id:exit;enabled:!reader.busy;anchors.right:parent.right;anchors.rightMargin:9;anchors.verticalCenter:parent.verticalCenter
                width:48;height:48;text:shelf.mode==="list"?"关闭":"返回";hoverEnabled:true;onClicked:shelf.back()
                background:Rectangle {color:exit.hovered?"#373d3d":"transparent";border.color:exit.visualFocus?root.yellow:"transparent"}
                Glyph {anchors.centerIn:parent;symbol:shelf.mode==="list"?"close":"prev";width:21;ink:"#f5f6ef"}
            }
        }
        Item {
            anchors.top:banner.bottom;anchors.bottom:footer.top;x:shelf.pad;width:parent.width-2*x;visible:shelf.mode==="list"||shelf.comparing
            Row {
                id:filter;visible:!shelf.transferring&&!shelf.comparing;height:46;y:shelf.small?8:16;width:parent.width;spacing:8
                Field {
                    id:search;objectName:"shelfSearch";width:parent.width-archive.width-8;maximumLength:90;leftPadding:38;rightPadding:text?40:8
                    placeholderText:shelf.slim?"库名、游戏、#编号":"搜索全部游戏库的作品、别名、标签或 #编号"
                    onTextChanged:if(shelf.visible)delay.restart()
                    onAccepted:{delay.stop();shelf.refresh();Qt.inputMethod.hide()}
                    Glyph {x:11;anchors.verticalCenter:parent.verticalCenter;symbol:"search";width:18;ink:root.dim}
                    Command {visible:!!search.text;anchors.right:parent.right;symbol:"close";hint:"清空";flat:true;width:42;height:46;onClicked:search.clear()}
                }
                Command {id:archive;symbol:"packBox";height:46;title:shelf.slim?"":shelf.hiddenList?"返回书架":"已收起"
                    hint:shelf.hiddenList?"返回书架":"已收起";width:shelf.slim?48:114;selected:shelf.hiddenList
                    onClicked:{shelf.hiddenList=!shelf.hiddenList;search.clear();delay.stop();shelf.refresh()}}
            }
            Row {
                visible:shelf.comparing;y:filter.y;width:parent.width;spacing:6
                Command {width:(parent.width-6)/2;height:46;symbol:"search";selected:!shelf.byNumber;title:"同名作品";onClicked:shelf.compareLibraries(false)}
                Command {width:(parent.width-6)/2;height:46;symbol:"copy";selected:shelf.byNumber;title:"相同编号";onClicked:shelf.compareLibraries(true)}
            }
            Row {
                id:tools;anchors.right:parent.right;anchors.verticalCenter:status.verticalCenter;spacing:6
                visible:!shelf.hiddenList&&!search.text&&!shelf.transferring&&!shelf.comparing
                enabled:!reader.scanning&&!delay.running
                Command {symbol:"copy";title:shelf.slim?"查重":"跨库查重";width:shelf.slim?76:110;gap:5;height:46;onClicked:shelf.compareLibraries(false)}
                Command {symbol:"packSwap";title:shelf.slim?"更新":"多库更新";width:shelf.slim?76:110;gap:5;height:46;onClicked:shelf.beginSync()}
            }
            Label {visible:shelf.transferring;width:parent.width;anchors.top:filter.top;height:46;font.bold:true
                text:"已选 "+shelf.selectedIds.length+" 部  /  "+(reader.localTitle||catalog.profile.title)}
            Timer {id:delay;interval:220;onTriggered:shelf.refresh()}
            Label {id:status;anchors.top:filter.bottom;width:parent.width-(tools.visible?tools.width+5:0)
                height:tools.visible?62:shelf.comparing?54:shelf.small?27:38;color:root.dim;font.pixelSize:13
                text:shelf.comparing?(reader.scanning?"正在比对本机索引…":
                    (shelf.report.scanned||0)+" 个库  ·  "+(shelf.report.groups||0)+" 组  /  "+(shelf.report.total||0)+" 条"+(shelf.report.skipped?"  ·  跳过 "+shelf.report.skipped+" 库":"")+"\n"+
                    (shelf.byNumber?"同号可能是不同作品，点按查看详情":"忽略大小写及全半角差异，点按查看详情")):
                    shelf.transferring?"请选择已打开过的其他游戏库。":reader.scanning||delay.running?"正在查找…":search.text?"匹配 "+books.count+" 项 · 每库最多显示 30 部":
                    (shelf.hiddenList?"已收起  ":"本机游戏库  ")+books.count}
            ListView {
                id:books;objectName:"shelfList"
                anchors.top:status.bottom;anchors.bottom:parent.bottom;anchors.bottomMargin:6
                width:parent.width;clip:true;spacing:8;cacheBuffer:root.lite?0:124
                boundsBehavior:Flickable.StopAtBounds;model:shelf.transferring?reader.libraries.filter(r=>!r.active&&r.allowed):reader.libraries
                enabled:!reader.busy&&!reader.scanning&&!delay.running
                Basic.ScrollBar.vertical:Basic.ScrollBar {}
                delegate:Rectangle {
                    id:tile;required property var modelData
                    readonly property var row:modelData
                    readonly property bool hit:!!row.gameId
                    width:books.width-6;height:hit?72:shelf.slim?98:108
                    color:openBook.hovered||openBook.down?root.hover:catalog.dark?"#2d3234":"#e9ebe5"
                    border.color:openBook.visualFocus?root.ink:row.active&&!hit?root.dim:root.line
                    Rectangle {visible:!!tile.row.group;x:1;y:1;width:3;height:parent.height-2;color:tile.row.group%2?root.yellow:"#00cde9"}
                    Rectangle {visible:!!tile.row.active&&!tile.hit;x:1;y:1;width:4;height:parent.height-2;color:root.yellow}
                    Basic.AbstractButton {
                        id:openBook;objectName:"shelfEntry_"+tile.row.slot;hoverEnabled:true;anchors.fill:parent;anchors.rightMargin:tile.row.group?68:tile.hit||shelf.transferring?0:50
                        text:tile.hit?tile.row.game:tile.row.title
                        onClicked:shelf.choose(tile.row)
                        HoverHandler {cursorShape:Qt.PointingHandCursor}
                    }
                    Rectangle {
                        id:photo;x:shelf.slim?10:14;anchors.verticalCenter:parent.verticalCenter
                        width:tile.hit?54:shelf.slim?Math.min(104,Math.round(tile.width*.29)):144
                        height:tile.hit?46:shelf.slim?66:82
                        readonly property int tone:((tile.row.title||"M").charCodeAt(0)+Math.max(0,tile.row.count||0))%4
                        readonly property color accent:["#ffe915","#74e6ed","#ff99ed","#a3c6ff"][tone]
                        color:tile.hit?(catalog.dark?"#1b2020":"#d7dcd5"):catalog.dark?"#171c1e":"#dce1db"
                        clip:true
                        Image {anchors.fill:parent;source:"qrc:/terrain.svg";visible:!tile.hit&&!root.lite;sourceSize.width:196;opacity:.36;asynchronous:true;fillMode:Image.PreserveAspectCrop}
                        Image {id:art;anchors.fill:parent;visible:!tile.hit&&!!tile.row.image;source:visible?tile.row.image:""
                            fillMode:Image.PreserveAspectFit;sourceSize:Qt.size(288,166);asynchronous:true;cache:false}
                        Rectangle {
                            visible:!tile.hit&&(!tile.row.image||art.status===Image.Error)
                            anchors.fill:parent;color:"#212928"
                            Rectangle {width:parent.width*.57;height:parent.height*1.6;rotation:24;x:parent.width*.67;y:-height*.2;color:photo.accent}
                            Rectangle {height:parent.height-18;x:7;y:9;width:2;color:photo.accent}
                            Label {x:14;y:5;width:parent.width*.58;height:parent.height-12;color:"#f7f8ef";text:(tile.row.title||"M").slice(0,1).toUpperCase()
                                font.bold:true;font.pixelSize:shelf.slim?28:40;horizontalAlignment:Text.AlignHCenter}
                            Rectangle {x:parent.width*.74;y:parent.height-12;height:2;width:parent.width*.19;color:"#202927"}
                        }
                        Label {visible:tile.hit;text:"#"+(tile.row.number||"—");width:parent.width-4;anchors.centerIn:parent;
                            font.bold:true;fontSizeMode:Text.HorizontalFit;minimumPixelSize:10;horizontalAlignment:Text.AlignHCenter}
                    }
                    Column {
                        x:photo.x+photo.width+(shelf.slim?10:17);anchors.verticalCenter:parent.verticalCenter
                        width:tile.width-x-(tile.row.group?70:tile.hit?30:46);spacing:5
                        Row {spacing:5;width:parent.width
                            Rectangle {id:badge;visible:!tile.hit&&(tile.row.active||tile.row.pin)
                                color:tile.row.active?root.yellow:root.ink;width:36;height:21
                                Label {anchors.centerIn:parent;text:tile.row.active?"当前":"置顶";color:tile.row.active?"#181b1a":root.sheet;font.bold:true;font.pixelSize:12}}
                            Label {text:tile.hit?tile.row.game:tile.row.title;width:parent.width-(badge.visible?41:0);font.bold:true;font.pixelSize:shelf.slim?16:18;height:22}
                        }
                        Label {width:parent.width;color:root.dim;font.pixelSize:13
                            text:tile.hit?(tile.row.group?"第 "+tile.row.group+" 组   /   ":"")+tile.row.title:(tile.row.count<0?"待打开":tile.row.count+" 部")+"  /  "+(shelf.slim&&tile.row.keeper?tile.row.keeper:tile.row.date+(!shelf.slim&&tile.row.keeper?"   ·   "+tile.row.keeper:""))}
                        Label {width:parent.width;font.pixelSize:13;color:root.dim;visible:!tile.hit&&!!text;text:tile.row.about||""}
                    }
                    Command {anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;visible:!tile.hit&&!shelf.transferring
                        symbol:"more";hint:"管理 "+tile.row.title;width:48;height:48;flat:true;onClicked:shelf.modify(tile.row)}
                    Action {anchors.right:parent.right;anchors.rightMargin:7;anchors.verticalCenter:parent.verticalCenter
                        visible:!!tile.row.group;objectName:"inspect_"+tile.row.matchIndex;width:56;height:46;text:"对比"
                        onClicked:shelf.inspect(tile.row.matchIndex)}
                    Glyph {anchors.right:parent.right;anchors.rightMargin:8;anchors.verticalCenter:parent.verticalCenter;visible:!tile.row.group&&(tile.hit||shelf.transferring);symbol:"chevronR";ink:root.dim;width:16}
                }
                Label {anchors.centerIn:parent;width:parent.width-12;wrapMode:Text.Wrap;color:root.dim;horizontalAlignment:Text.AlignHCenter
                    visible:books.count===0&&!reader.scanning&&!delay.running
                    text:shelf.comparing?(shelf.report.scanned<2?"至少需要两个已打开、未收起的游戏库。":"没有找到跨库重复项。") :shelf.transferring?"没有可用的目标库。请先在书架导入或打开另一个库。":search.text?"没有匹配结果，试试其他名称或编号。":shelf.hiddenList?"没有收起的游戏库。":"书架还是空的，导入一个 .mmcards 开始吧。"}
            }
        }
        Loader {id:pairLoader;anchors.top:banner.bottom;anchors.bottom:parent.bottom;width:parent.width
            active:shelf.inspecting;source:active?"MatchPane.qml":""
            onLoaded:item.leave.connect(function(refresh){
                reader.releasePair()
                if(refresh)shelf.compareLibraries(shelf.byNumber)
                else shelf.mode="duplicates"
            })
        }
        ListView {
            id:history
            visible:shelf.logOpen
            anchors.top:banner.bottom;anchors.bottom:footer.top
            x:shelf.pad;width:parent.width-2*x
            clip:true;boundsBehavior:Flickable.StopAtBounds
            model:shelf.logEntries
            Basic.ScrollBar.vertical:Basic.ScrollBar {}
            header:Label {
                width:history.width;height:48;text:"仅保存在本机   /   最近 100 条";color:root.dim
            }
            Label {visible:!history.count;anchors.centerIn:parent;text:"还没有更新记录";color:root.dim}
            delegate:Item {
                id:eventRow
                required property var modelData
                readonly property var entry:modelData
                readonly property bool failed:entry.state==="failed"
                width:history.width-10;height:84
                Rectangle {width:4;height:48;y:18;color:eventRow.failed?(catalog.dark?"#ffabab":"#b33131"):
                    eventRow.entry.state==="updated"?root.yellow:root.line}
                Label {x:15;y:14;width:result.x-x-8;height:26
                    text:eventRow.entry.title;textFormat:Text.PlainText;elide:Text.ElideRight;font.bold:true;font.pixelSize:16}
                Label {id:result;y:14;height:26;anchors.right:parent.right;font.bold:true
                    text:({updated:"已更新",current:"已是最新",failed:"失败",skipped:"已跳过",stopped:"已停止"})[eventRow.entry.state]||"未知"
                    color:eventRow.failed?(catalog.dark?"#ffabab":"#a12626"):root.ink}
                Label {x:15;y:43;height:25;width:parent.width-x
                    text:eventRow.entry.time+(eventRow.entry.retried?"   ·   已重试":"")+(eventRow.entry.detail?"   ·   "+eventRow.entry.detail:"")
                    textFormat:Text.PlainText;elide:Text.ElideRight;color:root.dim;font.pixelSize:13}
                Rectangle {anchors.bottom:parent.bottom;width:parent.width;height:1;color:root.line}
            }
        }
        Flickable {
            id:details;anchors.top:banner.bottom;anchors.bottom:footer.top;x:shelf.pad;width:parent.width-2*x
            visible:!shelf.logOpen&&shelf.mode!=="list"&&!shelf.comparing&&!shelf.inspecting;enabled:!reader.busy||shelf.syncing;contentHeight:form.height+32;clip:true;boundsBehavior:Flickable.StopAtBounds
            Basic.ScrollBar.vertical:Basic.ScrollBar {}
            onVisibleChanged:contentY=0
            Column {id:form;width:parent.width-8;y:16;spacing:10
                Column {
                    visible:shelf.syncing;width:parent.width;spacing:10
                    Row {
                        spacing:8;width:parent.width
                        Column {
                            width:parent.width-logButton.width-parent.spacing
                            anchors.verticalCenter:parent.verticalCenter;spacing:4
                            Caption {text:shelf.finished?(shelf.failureCount?"有 "+shelf.failureCount+" 个库未更新":"本轮检查已结束"):
                                reader.busy?"正在检查 "+shelf.batchCount+" 个库":hosts.count?"已选 "+shelf.batchCount+" / "+hosts.count+" 个库":"暂无联网游戏库"}
                            Label {width:parent.width;wrapMode:Text.Wrap;elide:Text.ElideNone;color:root.dim;font.pixelSize:13
                                text:shelf.logError?"本次记录未保存，请检查本机空间。":shelf.finished?(shelf.failureCount?"重试时只勾选失败项。":"密码已清空。"):
                                    !hosts.count?"从书架「导入 / 在线更新」添加。":reader.busy?"可逐库确认或跳过。":shelf.failureCount?"重试前请重新输入密码。":"优先增量，逐库确认。密码仅本次使用。"}
                        }
                        Command {id:logButton;title:"更新记录";symbol:"clock";height:46;width:shelf.slim?102:116
                            enabled:!reader.busy;onClicked:shelf.showLog()}
                    }
                    Repeater {
                        id:hosts;model:shelf.syncing?reader.libraries.filter(r=>!!r.server):[]
                        delegate:Rectangle {
                            id:host;required property var modelData
                            readonly property var info:modelData
                            property bool checked:false
                            property bool failed:false
                            property string status:""
                            property string login:""
                            property string password:""
                            visible:!shelf.finished||checked
                            width:parent.width;height:address.height+20;color:catalog.dark?"#1c2021":"#fafbf8"
                            border.color:checked?root.ink:root.line
                            Column {id:address;y:6;x:12;width:parent.width-24;spacing:6
                                Basic.AbstractButton {
                                    id:tick;objectName:"update_"+host.info.slot;width:parent.width;height:46;enabled:!!host.info.clean&&!reader.busy&&!shelf.finished
                                    text:host.info.title;Accessible.checked:host.checked;hoverEnabled:true
                                    onClicked:{host.checked=!host.checked;shelf.batchCount+=host.checked?1:-1;shelf.problem=""
                                        if(!host.checked){host.login="";host.password="";host.status=""}}
                                    background:Rectangle {color:tick.hovered?root.line:"transparent";border.color:tick.visualFocus?root.ink:"transparent"}
                                    Rectangle {width:22;height:22;anchors.verticalCenter:parent.verticalCenter
                                        color:host.checked?root.yellow:"transparent";border.color:tick.enabled?root.ink:root.line
                                        Glyph {visible:host.checked;anchors.centerIn:parent;symbol:"check";width:17;ink:"#242922"}}
                                    Label {x:34;width:parent.width-35;height:parent.height;text:tick.text;textFormat:Text.PlainText;elide:Text.ElideRight;font.bold:true;font.pixelSize:16}
                                }
                                Label {width:parent.width;text:host.info.server;textFormat:Text.PlainText;wrapMode:Text.WrapAnywhere;elide:Text.ElideNone;font.pixelSize:13;color:root.dim}
                                Loader {
                                    active:host.checked&&!shelf.finished&&!reader.busy;visible:active;width:parent.width
                                    sourceComponent:Grid {
                                        spacing:6;columns:shelf.slim?1:2
                                        Field {id:userKey;placeholderText:"服务器访问密码";width:shelf.slim?parent.width:(parent.width-6)/2
                                            maximumLength:128;echoMode:TextInput.Password;onTextEdited:host.login=text;onAccepted:packageKey.forceActiveFocus()}
                                        Field {id:packageKey;placeholderText:"卡片包密码 · 相同可留空";width:userKey.width
                                            maximumLength:128;echoMode:TextInput.Password;onTextEdited:host.password=text;onAccepted:shelf.apply()}
                                    }
                                }
                                Label {width:parent.width;visible:!!text;wrapMode:Text.Wrap;elide:Text.ElideNone;font.bold:true
                                    textFormat:Text.PlainText;color:host.failed?(catalog.dark?"#ffabab":"#a12626"):root.ink
                                    text:host.info.clean?host.status:"已跳过 · 有本地修改或缺少版本信息"}
                            }
                        }
                    }
                }
                Column {visible:shelf.transferring;width:parent.width;spacing:14
                    Row {width:parent.width;spacing:10
                        Column {width:(parent.width-44)/2;spacing:6
                            Label {text:"原库  /  已选 "+shelf.selectedIds.length+" 部";font.pixelSize:12;color:root.dim}
                            Caption {text:reader.localTitle||catalog.profile.title;width:parent.width;elide:Text.ElideRight;font.pixelSize:shelf.slim?16:19}
                        }
                        Glyph {width:24;anchors.verticalCenter:parent.verticalCenter;symbol:"chevronR";ink:root.dim}
                        Column {width:(parent.width-44)/2;spacing:6
                            Label {text:"目标库  /  "+(shelf.book.count||0)+" 部";font.pixelSize:12;color:root.dim}
                            Caption {text:shelf.book.title||"";width:parent.width;elide:Text.ElideRight;font.pixelSize:shelf.slim?16:19}
                        }
                    }
                    Row {visible:!shelf.finished;spacing:6;width:parent.width
                        Command {symbol:"copy";title:"复制";width:(parent.width-6)/2;height:48;selected:!shelf.moving;onClicked:shelf.moving=false}
                        Command {symbol:"chevronR";title:"移动";width:(parent.width-6)/2;height:48;selected:shelf.moving;onClicked:shelf.moving=true}
                    }
                    Label {visible:!shelf.finished;width:parent.width;wrapMode:Text.Wrap;lineHeight:1.35
                        text:(shelf.moving?"写入并核对目标库后，从原库移除成功的作品。":"原库保留全部作品。")+"同来源同编号会跳过。"}
                    Label {visible:!shelf.finished;width:parent.width;wrapMode:Text.Wrap;lineHeight:1.35;color:root.dim
                        text:"作品保留独立链接，通用网盘沿用目标库。可在书架恢复上一版。原卡片包和管理端文件夹不受影响。"}
                }
                Caption {visible:!shelf.syncing&&!shelf.transferring;text:shelf.mode==="create"?"游戏库名称":shelf.book.title||"";font.pixelSize:18}
                Label {visible:!shelf.syncing&&!shelf.transferring;width:parent.width;wrapMode:Text.Wrap;color:root.dim;lineHeight:1.3
                    text:shelf.mode==="restore"?"将恢复上一次写入前的内容。当前版本会成为新备份，原始卡片包不变。":
                         shelf.mode==="create"?"新库保存在本机，可在「我的」中添加作品并导出。":"这些设置只在本机显示，留空则沿用库内资料。"}
                Column {visible:!shelf.syncing&&shelf.mode!=="restore"&&!shelf.transferring;width:parent.width;spacing:9
                    Row {visible:shelf.mode==="edit"&&!!shelf.book.allowed;width:parent.width;spacing:12
                        Rectangle {
                            width:Math.min(174,parent.width*.43);height:100;clip:true
                            color:catalog.dark?"#191d1e":"#e3e6de"
                            Image {id:customPhoto;anchors.fill:parent;asynchronous:true;fillMode:Image.PreserveAspectFit
                                source:parent.visible?(shelf.customArt||shelf.book.automatic||(shelf.book.labels?.image?"":shelf.book.image)||""):""}
                            Caption {visible:!customPhoto.source.toString();anchors.centerIn:parent;text:(shelf.book.title||"").slice(0,1)
                                font.pixelSize:36;horizontalAlignment:Text.AlignHCenter}
                            Rectangle {x:0;y:0;width:50;height:20;color:root.yellow
                                Label {anchors.centerIn:parent;text:shelf.customArt?"自定义":"自动";font.bold:true;font.pixelSize:12;color:"#202520"}}
                        }
                        Column {spacing:8;width:parent.width-parent.children[0].width-12
                            Command {symbol:"cover";title:shelf.customArt?"更换封面":"选择封面";height:46;width:parent.width
                                onClicked:{Qt.inputMethod.hide();reader.pickShelfArt()}}
                            Command {symbol:"packSwap";title:"恢复自动";enabled:!!shelf.customArt;height:46;width:parent.width;onClicked:{shelf.customArt="";shelf.problem=""}}
                        }
                    }
                    Label {visible:shelf.mode==="edit"&&!!shelf.problem;text:shelf.problem;width:parent.width;wrapMode:Text.Wrap;color:catalog.dark?"#ffabab":"#a12626"}
                    Field {id:titleField;placeholderText:shelf.mode==="create"?"输入游戏库名称":"本地显示名称";maximumLength:32}
                    Field {id:keeper;visible:shelf.mode==="edit";placeholderText:"维护者";maximumLength:32}
                    Field {id:about;visible:shelf.mode==="edit";placeholderText:"简介";maximumLength:120}
                    Row {visible:shelf.mode==="edit";width:parent.width;spacing:8
                        Command {id:pinned;symbol:"star";title:selected?"已置顶":"置顶";width:(parent.width-8)/2;height:46;onClicked:selected=!selected}
                        Command {id:hide;symbol:"packBox";title:selected?"已收起":"收起";enabled:!shelf.book.active;width:pinned.width;height:46;onClicked:selected=!selected}}
                    Label {visible:shelf.mode==="edit";width:parent.width;wrapMode:Text.Wrap;color:root.dim
                        text:shelf.book.active?"切换到其他游戏库后，可收起此库。":"收起后可在「已收起」中找回，数据会保留。"}
                    Command {visible:shelf.mode==="edit"&&!!shelf.book.backup;symbol:"clock";title:"恢复上一版";width:parent.width;height:46;onClicked:shelf.mode="restore"}
                }
                Label {visible:shelf.mode!=="edit"&&!!text;width:parent.width;wrapMode:Text.Wrap;text:shelf.problem;color:shelf.finished?root.ink:catalog.dark?"#ffabab":"#a12626"}
            }
        }
        Item {
            id:footer;visible:!shelf.inspecting;width:parent.width;height:shelf.small?60:80;anchors.bottom:parent.bottom
            Rectangle {width:parent.width;height:1;color:root.line}
            Row {visible:shelf.comparing;anchors.verticalCenter:parent.verticalCenter;x:shelf.pad;width:parent.width-2*x;spacing:6
                Command {height:48;width:84;symbol:"prev";title:"返回";onClicked:shelf.back()}
                Item {width:parent.width-84-96-18;height:48
                    Label {anchors.centerIn:parent;text:shelf.report.pages?(shelf.report.page+1)+"   /   "+shelf.report.pages:"…";font.bold:true}}
                Command {height:48;width:48;symbol:"prev";hint:"上一页";enabled:shelf.report.page>0;onClicked:{reader.duplicatePage(shelf.report.page-1);books.positionViewAtBeginning()}}
                Command {height:48;width:48;symbol:"chevronR";hint:"下一页";enabled:shelf.report.page+1<shelf.report.pages;onClicked:{reader.duplicatePage(shelf.report.page+1);books.positionViewAtBeginning()}}
            }
            Command {visible:shelf.logOpen;anchors.centerIn:parent;width:Math.min(parent.width-2*shelf.pad,280)
                title:"返回多库更新";symbol:"prev";height:48;onClicked:shelf.back()}
            Row {visible:!shelf.logOpen&&!shelf.comparing;anchors.verticalCenter:parent.verticalCenter;x:shelf.pad;width:parent.width-x*2;spacing:10;enabled:!reader.busy||shelf.syncing
                Command {id:retry;visible:shelf.syncing&&shelf.finished&&shelf.failureCount>0
                    symbol:"packSwap";title:"重试失败项 · "+shelf.failureCount;width:Math.min(190,parent.width*.56);height:48
                    onClicked:shelf.retryFailed()}
                Command {visible:!shelf.finished&&(shelf.mode!=="list"||shelf.mobile)&&!(shelf.transferring&&shelf.mode==="list");symbol:shelf.mode==="list"?"plus":"prev";enabled:!shelf.stopping;title:shelf.syncing&&reader.busy?(shelf.stopping?"停止中":"停止后续"):shelf.mode==="list"?"新建库":"返回"
                    width:Math.min(142,parent.width*.36);height:48;onClicked:{if(shelf.syncing&&reader.busy){shelf.stopping=true;reader.stopUpdates();return}if(shelf.mode!=="list"){shelf.back();return}
                        titleField.clear();shelf.mode="create";shelf.problem="";titleField.forceActiveFocus()}}
                Item {visible:shelf.mode==="list"&&!shelf.mobile&&!shelf.transferring;width:parent.width-230;height:48
                    Label {width:parent.width;height:48;color:root.dim;text:"同一库再次导入时，自动保留更新前的版本。"}}
                ShareAction {endSymbol:shelf.transferring?"check":shelf.mode==="list"?"plus":"check";width:retry.visible?parent.width-retry.width-10:(shelf.finished||shelf.transferring&&shelf.mode==="list")?parent.width:shelf.mode==="list"&&!shelf.mobile?218:parent.width-Math.min(142,parent.width*.36)-12;height:48
                    text:reader.busy?"处理中…":shelf.finished?"完成":shelf.syncing?"检查更新 · "+shelf.batchCount:shelf.transferring?(shelf.mode==="list"?"返回选择作品":(shelf.moving?"确认移动 ":"确认复制 ")+shelf.selectedIds.length+" 部"):shelf.mode==="list"?"导入 / 在线更新":shelf.mode==="create"?"创建并打开":shelf.mode==="restore"?"确认恢复":"保存设置"
                    enabled:!reader.busy&&(shelf.syncing?shelf.batchCount>0:shelf.mode!=="create"||!!titleField.text.trim());opacity:enabled?1:.5
                    onClicked:{if(shelf.finished||shelf.transferring&&shelf.mode==="list"){shelf.close();return}if(shelf.mode==="list"){shelf.close();reader.open()}else shelf.apply()}}
            }
        }
    }
}
