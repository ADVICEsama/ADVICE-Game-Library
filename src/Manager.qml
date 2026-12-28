import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Window
import "Batch.js" as Batch
Window {
    id:root;visible:true;title:"猫猫游戏库 · V5 管理端"
    width:Math.min(1420,Screen.desktopAvailableWidth);height:Math.min(900,Screen.desktopAvailableHeight)
    minimumWidth:880;minimumHeight:600
    flags:Qt.Window|Qt.FramelessWindowHint
    property bool dark:catalog.read("dark",false)
    property bool lite:catalog.read("lite",false)
    readonly property color yellow:"#ffef01"
    readonly property color sheet:dark?"#24272a":"#f4f5f1"
    readonly property color ink:dark?"#f2f3ed":"#20241f"
    readonly property color dim:dark?"#b2b8ba":"#586258"
    readonly property color hover:dark?"#34393c":"#d6dbd3"
    readonly property color line:dark?"#454b4d":"#c6cbc3"
    color:dark?"#17191b":"#e3e5df"
    property int page:0
    // One moving viewport at a time. A wheel burst keeps its destination across field boundaries.
    property var wheelView:null
    property real wheelTarget:0
    NumberAnimation {id:coast;property:"contentY";easing.type:Easing.OutCubic}
    function stopWheel(){coast.stop();wheelView=null}
    property bool alertsReady:false
    Timer {interval:800;running:catalog.ready&&!root.alertsReady;onTriggered:root.alertsReady=true}
    property bool currentNotice:false
    onPageChanged:{currentNotice=false;stopWheel();if(page!==2&&queueFind)queueFind.clear()}
    onBatchSizeChanged:if(batchSize<2&&queueFind)queueFind.clear()
    function under(item,x,y){
        if(!item||!item.visible)return false
        let p=item.mapFromItem(null,x,y)
        return p.x>=0&&p.y>=0&&p.x<item.width&&p.y<item.height
    }
    function glide(view,angle,pixels){
        if(!view||!view.visible||!view.height)return false
        let top=view.originY, bottom=top+Math.max(0,view.contentHeight-view.height)
        let delta=pixels||angle*(view===grid?1:.72)
        if(!delta||bottom-top<1)return false
        let current=view.contentY
        let start=coast.running&&view===wheelView&&!pixels&&(wheelTarget-current)*delta<0?wheelTarget:current
        let dest=Math.max(top,Math.min(bottom,start-delta))
        if(Math.abs(dest-current)<.1)return false
        stopWheel();view.cancelFlick()
        if(pixels||motionMode===2){view.contentY=dest;return true}
        wheelView=view;wheelTarget=dest
        coast.target=view;coast.from=current;coast.to=dest
        coast.duration=Math.round(Math.min(240,(lite?128:165)+Math.abs(dest-current)*.12))
        coast.start();return true
    }
    Loader {id:shareWindow;active:(!!poster && poster.opened);anchors.fill:parent;z:9900;source:active?(poster.batch?"BatchPoster.qml":"Share.qml"):"";focus:active}
    Timer {
        running:qaMode&&Qt.application.arguments.includes("--test-share")
        interval:200;repeat:true;property int ticks:0
        onTriggered:{
            if(++ticks>100){Qt.exit(89);return}
            if((!!poster && poster.opened))return
            let row=catalog.get(0)
            if(!row.id)return
            row.note="DO_NOT_SHARE"
            let data=catalog.shareGame(row)
            if(data.note==="DO_NOT_SHARE"||data.number!==String(row.legacyId)){Qt.exit(83);return}
            if(Qt.application.arguments.includes("--test-batch")){
                catalog.select(1,0,4)
                poster.showBatch(catalog.shareSelection(),catalog.settings.drives)
            }else poster.show(data,catalog.settings.drives)
        }
    }
    function routeWheel(x,y,angle,pixels){
        if((!!poster && poster.opened))return false
        if(!catalog.ready||catalog.busy||pop||!under(main,x,y)||adminSort.expanded)return false
        if(page===1)return editor.roll(x,y,angle,pixels)
        if(page===2){
            if(under(batchView,x,y))return glide(batchView,angle,pixels)
            if(rowEditor&&under(rowEditor,x,y))return rowEditor.roll(x,y,angle,pixels)
            if(under(batchScroll,x,y))return glide(batchScroll.contentItem,angle,pixels)
            return false
        }
        if(page===0||page===3)return !under(inspector,x,y)&&glide(grid,angle,pixels)
        if(page===5&&(motionChoice.expanded||runtimeChoice.expanded||coverChoice.expanded||qualityChoice.expanded))return false
        return glide(tools,angle,pixels)
    }
    component Rail:Basic.ScrollBar {
        width:12;interactive:true;minimumSize:.065;policy:Basic.ScrollBar.AlwaysOn
        visible:size<1
        background:Rectangle {color:root.hover;opacity:.45}
        contentItem:Rectangle {implicitWidth:8;color:parent.pressed?root.ink:root.dim;opacity:parent.hovered||parent.pressed?1:.68}
    }

    readonly property color input:dark?"#15181a":"#fcfdfa"
    property int returnPage:0
    function enterEditor(d){returnPage=page===3?3:0;editor.start(d);page=1;editor.forceActiveFocus()}
    function leaveEditor(){navigate(returnPage)}
    property int mode:catalog.read("mode",0)
    property int section:0
    property bool autoApply:false
    property int aiScope:0
    function openAi(scope){autoApply=false;aiScope=scope;aiLimit.text=scope?"10":"";pop=12}
    property bool compactExport:false
    property bool revealPass:false
    function openExport(){
        revealPass=false;packPassword.text=catalog.exportPassword()
        exportPath.text=catalog.exportFolder
        exportPath.cursorPosition=0
        pop=10;dialogBody.forceActiveFocus()
    }
    function beginExport(){
        if(catalog.busy||!exportPath.text.trim())return
        if(packPassword.text.length<4)return
        pop=21;dialogBody.forceActiveFocus()
        catalog.post("export",{mode:"cards",packPassword:packPassword.text,output:exportPath.text.trim(),compact:compactExport})
    }
    property int pop:0
    property int sort:3
    property int platform:0
    property int src:0
    property bool foldChoice:catalog.read("folded",false)
    readonly property bool folded:root.width<980||foldChoice
    property var criteria:["","","",""]
    property var pendingCriteria:[]
    property int filterSource:0
    property int filterPlatform:0
    property int filterGroup:0
    property int taxGroup:0
    property var taxonomyData:({})
    property var selectedTags:[]
    property bool autoTranslate:catalog.read("translateOnInput",false)
    property int quickTagRow:-1
    property int tagsRevision:0
    property bool bulkTags:false
    readonly property var enabledTags:keys.map(key=>new Set(((catalog.settings.taxonomy||{})[key]||[]).filter(t=>t.enabled).map(t=>t.value)))
    function invalidTag(row,original){
        for(let i=0;i<keys.length;i++){
            let k=keys[i],existing=original&&original[k]||[]
            let outside=(row[k]||[]).find(t=>!enabledTags[i].has(t)&&!existing.includes(t))
            if(outside)return categories[i]+"标签「"+outside+"」未启用，请改选或在设置中启用"
        }
        return ""
    }
    function openTags(index,quick=-1,bulk=false){
        filterGroup=index;quickTagRow=quick;bulkTags=bulk;filterSearch.clear()
        selectedTags=bulk?editor.split(tagFields.itemAt(index).values):
            quick>=0&&quick!==expandedRow?(batchList[quick].genres||[]).slice():editor.split((rowEditor||editor).tagBoxes[index].values)
        pop=17;categoryList.positionViewAtBeginning()
    }
    function finishTags(){
        if(bulkTags){
            tagFields.itemAt(filterGroup).values=selectedTags.join("、")
            pop=3
        }else if(quickTagRow>=0&&quickTagRow!==expandedRow){
            batchList[quickTagRow].genres=selectedTags.slice();tagsRevision++;batchChanged()
        }else (rowEditor||editor).tagBoxes[filterGroup].values=selectedTags.join("、")
    }
    function dismissDialog(){if(pop===21)return;removalIndex=-1;pop=pop===17&&bulkTags?3:0}
    function modifyTag(n){
        let data=taxonomyData,key=keys[taxGroup],items=data[key]
        if(n<0){
            let name=newTag.text.trim()
            if(!name||items.length>=500||items.some(o=>o.value===name))return
            items.unshift({value:name,enabled:true});newTag.clear()
        }else items[n].enabled=!items[n].enabled
        taxonomyData=Object.assign({},data);taxonomyEdited=true
    }
    property int limit:catalog.read("pageSize",0)
    readonly property int pages:limit?Math.max(1,Math.ceil(catalog.matches/limit)):1
    readonly property var categories:["玩法","画面","特性","题材"]
    readonly property var keys:["genres","styles","features","themes"]
    readonly property var sorts:["原始顺序","最新加入","编号 ↑","编号 ↓","评分 ↓","名称 ↑","最早加入","名称 ↓","评分 ↑","随机"]
    readonly property int filters:criteria.filter(x=>!!x).length+(src?1:0)+(platform?1:0)
    function openFilter(){
        pendingCriteria=criteria.slice();filterSource=src;filterPlatform=platform;filterSearch.clear();pop=1
    }
    function applyFilter(){criteria=pendingCriteria.slice();src=filterSource;platform=filterPlatform;apply()}
    function turn(n){
        if(n<0||n>=pages||!limit)return
        stopWheel();grid.cancelFlick();catalog.go(n);grid.positionViewAtBeginning();inspect(0)
        jump.text=Qt.binding(()=>String(catalog.pageNo+1));grid.forceActiveFocus()
    }
    function choosePage(action){if(limit)catalog.select(action);else catalog.select(action,grid.begin,grid.end)}
    property int motionMode:catalog.read("motion",0)
    property bool showInfo:catalog.read("inspector",false)
    property bool pinned:false
    property var inspectData:({})
    function inspect(row){if(showInfo&&!pinned)inspectData=row>=0&&row<catalog.count?catalog.get(row):({})}
    function review(d){
        if(!d.id)return
        reviewId=d.id;reviewName=d.name;reviewText.text=d.publicReview||""
        score.text=d.rating==null?"":String(d.rating);recommend=!!d.recommended;pop=13
    }
    property string reviewId:""
    property string reviewName:""
    property bool recommend:false
    property bool allowDuplicates:false
    property bool closing:false
    property bool returningHome:false
    readonly property int homeTarget:-2
    property int targetPage:0
    property var batchList:[]
    property int batchSize:0
    property string batchMessage:""
    property bool allowNumbers:false
    property var conflictsByRow:({})
    readonly property var conflictIndices:Object.keys(conflictsByRow).map(Number).sort((a,b)=>a-b)
    readonly property string batchConflict:conflictsByRow[expandedRow]||conflictsByRow[conflictIndices[0]]||""
    function refreshConflicts(){
        let seen=new Map(),clashes={}
        for(let i=0;i<batchList.length;i++){
            let d=batchList[i]
            let serial=String(d.legacyId??"").trim()
            if(!serial)continue
            let source=String(d.source||"").trim()||"S1"
            let key=source+"\t"+serial.toLowerCase()
            let hit=catalog.sameNumber(serial,source)
            if(hit||seen.has(key))clashes[i]="#"+serial+"   "+(hit||"表内同号 · 第 "+(seen.get(key)+1)+" 条")
            if(!seen.has(key))seen.set(key,i)
        }
        conflictsByRow=clashes
        allowNumbers=false
    }
    function locateConflict(){
        flushRow()
        if(!conflictIndices.length)return
        const next=conflictIndices.find(i=>i>expandedRow)
        expandRow(next===undefined?conflictIndices[0]:next)
        positionRow()
        if(rowEditor)rowEditor.inputs[1].forceActiveFocus()
    }
    property int expandedRow:-1
    property bool batchEdited:false
    readonly property bool hasBatch:batchSize>0||batch.text.length>0
    property bool updatingRaw:false
    property var oldSheet:null
    property string pasteIssue:""
    property string appendPreview:""
    property bool checkingBatch:false
    readonly property var rowEditor:expandedRow>=0?batchDetails.item:null
    function batchChanged(){
        currentNotice=false
        batchEdited=true
        if(checkingBatch){checkingBatch=false;batchMessage=""}
        draftSave.restart()
    }
    function flushRow(){
        if(!rowEditor||!rowEditor.touched||expandedRow<0||expandedRow>=batchSize)return
        let previous=batchList[expandedRow], updated=rowEditor.draftValue()
        let numbersChanged=String(previous.legacyId)!==updated.legacyId||(previous.source||"S1")!==updated.source
        if((numbersChanged&&previous.reason==="同来源已有该编号")||
           (previous.name!==updated.name&&previous.reason==="已存在同名游戏")||
           ((previous.imagePath||"")!==updated.imagePath&&previous.reason?.includes("图片")))delete previous.reason
        Object.assign(previous,updated);tagsRevision++
        rowEditor.touched=false
        if(numbersChanged)refreshConflicts()
    }
    function expandRow(i){
        if(catalog.busy||i>=batchSize)return
        if(i===expandedRow)return
        stopWheel();flushRow()
        if(checkingBatch){checkingBatch=false;batchMessage=""}
        expandedRow=i
        if(i>=0){
            batchView.currentIndex=i
            if(batchDetails.item){
                batchDetails.item.forceActiveFocus()
                batchDetails.item.setData(batchList[i])
            }
            Qt.callLater(positionRow)
        }else saveBatch()
    }
    function positionRow(){
        if(page!==2||!batchSize||expandedRow<0)return
        batchView.forceLayout()
        batchView.positionViewAtIndex(expandedRow,ListView.Contain)
    }
    function addBatchRow(){
        if(batchSize>=500){batchMessage="每次最多 500 部，请分批入库";return}
        autoSplit.stop()
        flushRow();batchList=batchList.concat([{legacyId:"",name:"",genres:[]}])
        batchSize=batchList.length;batchChanged();expandRow(batchSize-1)
    }
    property int removalIndex:-1
    function requestRemoval(i){
        if(i<0||i>=batchSize||catalog.busy)return
        flushRow();removalIndex=i;pop=18
    }
    function removeBatchRow(){requestRemoval(expandedRow)}
    function confirmRemoval(){
        let i=removalIndex
        removalIndex=-1
        if(i<0||i>=batchSize||catalog.busy)return
        flushRow()
        checkingBatch=false
        let current=expandedRow
        let list=batchList.slice();list.splice(i,1)
        if(!list.length){clearBatch();return}
        if(i===current)expandedRow=-1
        else if(i<current)expandedRow=current-1
        batchList=list;batchSize=list.length;batchChanged();refreshConflicts()
        batchMessage="已移除第 "+(i+1)+" 条，剩余 "+batchSize+" 条"
        if(i===current)expandRow(Math.min(i,batchSize-1))
        else if(expandedRow>=0)batchView.currentIndex=expandedRow
        saveBatch()
    }
    function setBatchText(text){
        autoSplit.stop();draftSave.stop()
        updatingRaw=true;batch.text=text;updatingRaw=false
        batchScroll.contentItem.contentY=0
    }
    function clearBatch(message="已清空本批草稿，游戏库未变动"){
        stopWheel();batchView.cancelFlick()
        expandedRow=-1;removalIndex=-1;quickTagRow=-1;checkingBatch=false
        batchEdited=false;batchSize=0;batchList=[];conflictsByRow={}
        allowNumbers=false;allowDuplicates=false
        setBatchText("")
        batchView.currentIndex=-1
        extraTable.clear();pasteIssue="";appendPreview="";previewPaste.stop()
        if(oldSheet)catalog.remember("recoveredSheet",oldSheet.key)
        oldSheet=null;batchMessage=message
        saveBatch()
    }
    function requestPaste(provided=""){
        if(catalog.busy)return
        if(!hasBatch){
            batch.forceActiveFocus()
            if(provided)batch.text=provided
            else if(batch.canPaste)batch.paste()
            else batchMessage="请复制表格，或在下方输入内容"
            return
        }
        if(!batchSize){
            batch.forceActiveFocus()
            batchMessage="原文尚未拆分，请在下方继续粘贴或先全部清空"
            return
        }
        flushRow();pasteIssue="";appendPreview="";pop=20;extraTable.text=provided
        Qt.callLater(function(){
            if(root.pop!==20)return
            extraTable.forceActiveFocus()
            if(!provided&&!qaMode&&extraTable.canPaste)extraTable.paste()
        })
    }
    function inspectPaste(){
        pasteIssue="";appendPreview=""
        if(!extraTable.text.trim())return null
        try{
            const result=Batch.additions(extraTable.text,batchList,allowDuplicates)
            const n=result.fresh.length
            if(!n)throw Error(result.skipped?"这 "+result.skipped+" 条与本批草稿完全相同，无需追加。":"请先粘贴表格")
            if(n+batchSize>500)throw Error("本批已有 "+batchSize+" 条，最多还能追加 "+(500-batchSize)+" 条。")
            appendPreview="可追加 "+n+" 条"+(result.skipped?"  ·  跳过重复 "+result.skipped+" 条":"")+"  ·  合计 "+(batchSize+n)+" 条"
            if(result.custom.length)appendPreview+="  ·  请核对类型 "+result.custom.slice(0,3).join("、")
            return result
        }catch(e){pasteIssue=e.message;return null}
    }
    function appendSheet(){
        previewPaste.stop();flushRow()
        const result=inspectPaste()
        if(!result)return
        let additions=result.fresh
        let first=batchSize
        setBatchText(batch.text+(batch.text&&!batch.text.endsWith("\n")?"\n":"")+extraTable.text)
        batchList=batchList.concat(additions);batchSize=batchList.length
        batchChanged();refreshConflicts()
        pop=0;extraTable.clear();pasteIssue=""
        batchMessage="已追加 "+additions.length+" 部，当前共 "+batchSize+" 部"+(result.skipped?"  ·  跳过完全重复 "+result.skipped+" 条":"")
        expandRow(first);saveBatch()
    }
    function loadBatch(){
        recoveryChecked=true
        const savedText=catalog.read("batch","")
        const data=catalog.recoverSheet()
        if(savedText)setBatchText(savedText)
        let restored=restoreBatch(catalog.read("batchRows",""))
        if(!restored&&Batch.sheet(savedText))readBatch()
        // Do not put an old spreadsheet back in the queue merely because it still exists.
        if(data.text&&Batch.sheet(data.text)){
            let rows=[]
            try{rows=Batch.parse(data.text,{})}catch(e){}
            let covered=rows.length&&rows.every(d=>!!catalog.sameNumber(String(d.legacyId),d.source||data.source||"S1"))
            if(covered&&!batchEdited&&savedText===data.text){
                clearBatch("旧表编号均已在库，未重新导入")
                restored=false
            }else if(!data.handled&&!covered&&!hasBatch&&rows.length)oldSheet=data
        }
        return restored
    }
    function restoreOldSheet(){
        if(!oldSheet||hasBatch)return
        const data=oldSheet;oldSheet=null
        setBatchText(data.text);readBatch()
        if(batchSize){
            batchMessage="已恢复旧表 · "+batchMessage
            catalog.remember("recoveredSheet",data.key);saveBatch()
        }
    }
    function submitBatch(){
        if(rowEditor&&rowEditor.pendingDrop){rowEditor.error="请等待封面读取完成，或取消读取后入库";return}
        if(rowEditor&&rowEditor.translating){batchMessage="正在翻译，完成后再入库，或取消本次翻译";return}
        flushRow()
        for(let i=0;i<batchSize;i++){
            let d=batchList[i],problem=Batch.issue(d),error=problem?problem.message:invalidTag(d)
            if(error){
                expandRow(i)
                if(rowEditor&&problem)rowEditor.showIssue(problem)
                checkingBatch=true;batchMessage="第 "+(i+1)+" 条 · "+error
                return
            }
        }
        saveBatch()
        catalog.batch(batchList,allowDuplicates,allowNumbers)
    }
    function openApiSettings(){
        navigate(5)
        Qt.callLater(function(){if(root.page===5)root.scrollSettings(apiPanel)})
    }
    function saveBatch(){
        if(!recoveryChecked)return
        flushRow()
        catalog.remember("batch",batch.text)
        catalog.remember("batchRows",batchState())
    }
    function batchState(){
        return batchSize?JSON.stringify({raw:batch.text,items:batchList,edited:batchEdited}):""
    }
    function restoreBatch(encoded){
        let saved=null
        try{saved=JSON.parse(encoded)}catch(e){return false}
        if(!saved||saved.raw!==batch.text||!Array.isArray(saved.items)||!saved.items.length)return false
        autoSplit.stop();batchEdited=saved.edited!==false;batchList=saved.items;batchSize=batchList.length;refreshConflicts()
        batchMessage="已恢复 "+batchSize+" 条待核对记录"
        return true
    }
    property int coverPack:0
    property bool online:false
    property int bulkSource:0
    property int selectionEpoch:0
    property bool recoveryChecked:false
    readonly property var nav:["游戏库","新增游戏","批量添加","AI 补全","数据体检","设置","新手教程"]
    readonly property var packs:["auto","lite","mini"]
    function apply(){
        stopWheel()
        debounce.stop();catalog.filter(search.text,section,sort,["","pc","android","both"][platform],src?catalog.sourceIds[src-1]:"",criteria,limit);grid.positionViewAtBeginning();inspect(0)
    }
    function navigate(i){
        if(catalog.busy||!catalog.ready)return
        if(page===1&&editor.uid&&editor.touched){targetPage=i;pop=6;return}
        if(page===1)editor.store()
        if(page===2&&expandedRow>=0)expandRow(-1)
        tools.contentY=0
        if(i===1){returnPage=page===3?3:0;editor.start(null)}
        if(i===5&&page!==5){taxonomyEdited=false;fillSettings();settingsNav.reset()}
        if(i===2&&!recoveryChecked){
            if(loadBatch()){page=i;expandRow(0);return}
        }
        if(i===0&&(section===3||section>=6)){section=0;apply()}
        if(i===3){section=3;apply()}
        page=i
        if(i===2&&batchSize&&batchEdited)expandRow(Math.max(0,batchView.currentIndex))
    }
    function edit(i){if(!catalog.busy&&i>=0&&i<catalog.count){enterEditor(catalog.get(i))}}
    property bool taxonomyEdited:false
    function scrollSettings(section){
        tools.cancelFlick()
        const index=[appearance,coverOptions,libraryPanel,drivesPanel,apiPanel,directoryPanel,tagsPanel].indexOf(section)
        if(index>=0)settingsNav.select(index)
    }
    function closeSettingsPickers(){
        for(let p of [runtimeChoice,motionChoice,coverChoice,qualityChoice])if(p.expanded){p.dismiss();return true}
        return false
    }
    property var brandFiles:["",""]
    property var qrFiles:["","",""]
    readonly property var groupIds:profileGroups.text.split(/[ 、，,]+/).filter(x=>x.length)
    function fillSettings(){
        const s=catalog.settings
        if(!s.ai)return
        base.text=s.ai.baseUrl;modelName.text=s.ai.model;keyField.text=""
        brandFiles=["",""];profileTitle.text=s.profile.title;profileAbout.text=s.profile.about||"";profileNote.text=s.profile.notice;profileDisclaimer.text=s.profile.disclaimer||"";ageFlag.selected=!!s.profile.adultOnly;profileGroups.text=s.profile.groups.join("、");qrFiles=["","",""]
        globalDrives.fill(s.drives)
        online=s.viewer.onlineCovers;coverPack=Math.max(0,packs.indexOf(s.viewer.pack))
        taxonomyData=JSON.parse(JSON.stringify(s.taxonomy))
    }
    function wide(){if(visibility===Window.Maximized)showNormal();else showMaximized()}
    function readBatch(){
        if(batchEdited)return
        autoSplit.stop();batchList=[];batchSize=0
        try{
            let report={}
            let items=Batch.parse(batch.text,report)
            if(items.length>500)throw Error("每次最多 500 部，请分批粘贴")
            batchList=items;batchSize=items.length;refreshConflicts()
            draftSave.restart();batchMessage="已识别 "+batchSize+" 部，核对后入库"
            if(report.duplicates&&report.duplicates.length)batchMessage+="  ·  跳过完全重复的 #"+report.duplicates.join("、#")
            if(report.custom&&report.custom.length)batchMessage+="  ·  请核对类型 "+report.custom.join("、")
        }catch(e){batchMessage=e.message}
    }
    function pasteSheet(text){
        navigate(2)
        if(page!==2)return
        if(batchSize){requestPaste(text);return}
        if(batch.text.trim()&&batch.text!==text){batchMessage="批量区已有内容，已保留。请核对后再粘贴表格";return}
        batch.text=text;readBatch()
    }
    onClosing:function(event){
        if(catalog.busy&&catalog.ready){returningHome=false;event.accepted=false;return}
        if(page===1&&editor.touched&&!closing&&editor.uid){
            targetPage=returningHome?homeTarget:-1
            returningHome=false
            pop=6;event.accepted=false;return
        }
        editor.store();saveBatch()
    }
    Connections {
        target:catalog
        function onState(){
            root.currentNotice=true
            if(root.alertsReady&&!catalog.busy&&catalog.ready&&catalog.status)feedback.show(catalog.status)
        }
        function onSelection(){root.selectionEpoch++}
        function onLoaded(){
            if(root.batchSize){
                root.refreshConflicts()
                if(root.page===2&&root.expandedRow<0&&!batch.text&&root.batchList[0].reason)root.expandRow(0)
            }
            if(root.page===5&&!root.taxonomyEdited&&catalog.settings.taxonomy)root.taxonomyData=JSON.parse(JSON.stringify(catalog.settings.taxonomy))
            if(root.showInfo){root.pinned=false;root.inspect(grid.begin)}
        }
        function onExported(){packPassword.clear();root.pop=7}
        function onExportFailed(){root.pop=22}
        function onBatchDone(skipped){
            if(!skipped.length){root.clearBatch("全部导入完成");return}
            root.expandedRow=-1;root.checkingBatch=false;root.batchEdited=true
            root.setBatchText("")
            // Qt's signal carries QVariantMap values. Keep edits on persistent JS rows.
            root.batchList=Array.from(skipped,d=>Object.assign({},d));root.batchSize=skipped.length;root.conflictsByRow={};root.allowNumbers=false
            root.batchMessage="仅保留 "+skipped.length+" 条未入库草稿，点击左侧记录核对"
            root.saveBatch()
        }
        function onExtracted(result){
            if(root.page!==2||root.expandedRow>=0||!result.games)return
            root.batchEdited=true;draftSave.restart()
            root.batchList=Array.from(result.games,d=>Object.assign({},d));root.batchSize=result.games.length;root.refreshConflicts();root.batchMessage="识别到 "+root.batchSize+" 部，请核对后入库"
        }
    }
    component Field:Basic.TextField {
        renderType:Text.QtRendering
        implicitHeight:38;leftPadding:10;color:root.ink;font.pixelSize:14;placeholderTextColor:root.dim
        background:Rectangle {color:root.input;border.color:parent.activeFocus?root.ink:root.line}
        selectByMouse:true
    }
    component Area:Basic.TextArea {
        renderType:Text.QtRendering
        width:parent.width;wrapMode:TextEdit.Wrap;selectByMouse:true;color:root.ink;font.pixelSize:14;placeholderTextColor:root.dim
        padding:10;background:Rectangle {color:root.sheet;border.color:parent.activeFocus?root.ink:root.line}
    }
    component Title:Label {height:34;leftPadding:12;font.bold:true;font.pixelSize:16
        Rectangle {width:3;height:20;y:7;color:root.yellow}
    }
    component Group:Row {
        id:group;property var options;property int current;property int unit:76;signal pick(int n)
        Repeater {model:group.options
            Action {required property int index;required property string modelData;width:group.unit;text:modelData;selected:index===group.current;size:13;onClicked:group.pick(index)}
        }
    }
    Timer {id:debounce;interval:120;onTriggered:root.apply()}
    Shortcut {sequence:"PgDown";enabled:!(!!poster && poster.opened)&&(page===0||page===3)&&!!limit&&!pop&&!adminSort.expanded;onActivated:turn(catalog.pageNo+1)}
    Shortcut {sequence:"PgUp";enabled:!(!!poster && poster.opened)&&(page===0||page===3)&&!!limit&&!pop&&!adminSort.expanded;onActivated:turn(catalog.pageNo-1)}
    Shortcut {sequence:"F1";enabled:!(!!poster && poster.opened)&&!pop;onActivated:root.navigate(6)}
    Shortcut {sequence:"Ctrl+F";enabled:!(!!poster && poster.opened)&&page===0&&!pop;onActivated:{search.forceActiveFocus();search.selectAll()}}
    Shortcut {sequence:"Ctrl+F";enabled:!(!!poster && poster.opened)&&page===2&&batchSize>1&&!pop&&!catalog.busy;onActivated:{queueFind.forceActiveFocus();queueFind.selectAll()}}
    Shortcut {sequence:"Ctrl+N";enabled:!(!!poster && poster.opened)&&!pop;onActivated:root.navigate(1)}
    Shortcut {sequence:"Ctrl+A";enabled:!(!!poster && poster.opened)&&page===0&&!pop&&!search.activeFocus&&!jump.activeFocus;onActivated:catalog.selectMatches()}
    Shortcut {sequence:"F2";enabled:!(!!poster && poster.opened)&&!pop&&!page&&catalog.selected===1;onActivated:root.editorSelected()}
    Shortcut {sequence:"Delete";enabled:!(!!poster && poster.opened)&&!pop&&!page&&catalog.selected>0&&!search.activeFocus&&!jump.activeFocus;onActivated:root.pop=5}
    Shortcut {sequence:"Ctrl+S";enabled:!(!!poster && poster.opened)&&page===1&&editor.showActions&&!pop&&!catalog.busy;onActivated:editor.save(false)}
    Shortcut {sequence:"Escape";onActivated:{if((!!poster && poster.opened)){shareWindow.item?.dismiss();return}if(page===2&&!pop&&queueFind.activeFocus){queueFind.clear();batchView.forceActiveFocus();return}if(adminSort.expanded)adminSort.dismiss();else if(page===5&&closeSettingsPickers())return;else if(page===1&&editor.closePicker())return;else if(page===2&&rowEditor&&!pop){if(!rowEditor.closePicker())expandRow(-1);return}else if(pop){if(pop!==21)popIn.leave()}else if(page===1)leaveEditor();else if(page)navigate(0);else catalog.select(0)}}
    Image {anchors.fill:parent;source:"qrc:/terrain.svg";asynchronous:true;fillMode:Image.PreserveAspectCrop;opacity:root.dark?.14:.19}
    Rectangle {
        width:parent.width;height:56;color:root.sheet;z:root.pop===21?3:0
        Rectangle {width:parent.width;height:1;anchors.bottom:parent.bottom;color:root.line}
        MouseArea {anchors.fill:parent;onPressed:root.startSystemMove();onDoubleClicked:root.wide()}
        Rectangle {height:3;width:parent.width;color:root.yellow}
        Rectangle {height:3;x:parent.width*.5;width:parent.width*.25;color:"#00d5ff"}
        Rectangle {height:3;x:parent.width*.75;width:parent.width*.25;color:"#fc54f6"}
        Row {x:18;y:12;spacing:10
            Image {source:catalog.settings.profile?.logo?"data:image/png;base64,"+catalog.settings.profile.logo:"qrc:/app.png";width:34;height:34;fillMode:Image.PreserveAspectFit}
            Label {text:catalog.settings.profile?.title||"猫猫游戏库";width:Math.min(implicitWidth,root.width<1100?118:245);font.bold:true;font.pixelSize:21;height:34}
            Label {text:"管理端   /   V5.0.0";color:root.dim;height:34}
        }
        Row {anchors.right:parent.right;anchors.rightMargin:8;y:5;spacing:4
            Command {
                id:leaveManager;stacked:true;height:49;symbol:"leave";title:"退出管理端";flat:true
                hint:"退出管理端，返回首页";enabled:catalog.ready&&!catalog.busy
                onClicked:{root.returningHome=true;root.close()}
            }
            Command {stacked:true;height:49;symbol:"guide";title:"新手教程";flat:true;onClicked:root.navigate(6)}
            Command {stacked:true;height:49;symbol:"theme";title:root.dark?"浅色":"深色";flat:true;onClicked:{root.dark=!root.dark;catalog.remember("dark",root.dark)}}
            Command {stacked:true;height:49;symbol:"preview";title:"预览观众端";flat:true;onClicked:catalog.openViewer()}
            Command {id:exportCommand;stacked:true;height:49;symbol:"export";title:"导出卡片包";border.width:1;border.color:"#20241f";selected:true;enabled:!catalog.busy&&catalog.ready;onClicked:root.openExport()}
            Rectangle {y:8;height:22;width:1;color:root.line}
            Command {y:6;symbol:"minimize";hint:"最小化";flat:true;onClicked:root.showMinimized()}
            Command {y:6;symbol:root.visibility===Window.Maximized?"restore":"maximize";hint:"最大化或还原";flat:true;onClicked:root.wide()}
            Command {y:6;symbol:"close";enabled:root.pop!==21;hint:"退出猫猫游戏库";flat:true;danger:true;onClicked:root.close()}
        }
    }
    Item {
        id:layout;y:68;anchors.horizontalCenter:parent.horizontalCenter;width:Math.min(1680,parent.width-34);height:parent.height-y-52
        Item {
            id:side;width:root.folded?50:root.width<1150?128:146;height:parent.height
            Rectangle {x:1;y:4;height:navBar.height-6;width:1;color:root.line}
            Column {
                id:navBar;width:parent.width;spacing:root.height<760?6:11
                Item {width:parent.width;height:28
                    Label {visible:!root.folded;x:16;height:28;text:"馆藏管理";font.bold:true;font.pixelSize:12;color:root.dim;font.letterSpacing:2}
                    Rectangle {visible:!root.folded;x:90;y:14;width:parent.width-126;height:1;color:root.line}
                    Action {width:26;height:26;anchors.right:parent.right;text:root.folded?"›":"‹";visible:root.width>=980;onClicked:{root.foldChoice=!root.foldChoice;catalog.remember("folded",root.foldChoice)}}
                }
                Repeater {id:navItems;model:root.nav
                    Column {
                        required property string modelData;required property int index
                        id:navEntry;width:side.width;spacing:6
                        readonly property alias tab:sectionTab
                        Item {width:parent.width;height:root.height<760?18:31;visible:navEntry.index===3&&!root.folded
                            Label {x:16;height:parent.height;text:"维护工具";font.bold:true;font.pixelSize:12;font.letterSpacing:2;color:root.dim}
                            Rectangle {x:90;anchors.verticalCenter:parent.verticalCenter;width:parent.width-90;height:1;color:root.line}
                        }
                        ManagerTab {
                            id:sectionTab
                            selected:navEntry.index===root.page
                            width:side.width;height:root.height<760?50:66
                            symbol:["library","newgame","add","ai","health","settings","guide"][navEntry.index]
                            text:navEntry.modelData;folded:root.folded
                            onClicked:root.navigate(navEntry.index)
                        }
                    }
                }
            }
            Row {visible:!root.folded&&side.height>navBar.height+45;anchors.bottom:parent.bottom
                Repeater {model:["浅色","深色"]
                    Action {required property int index;required property string modelData;text:modelData;width:side.width/2;height:33;selected:root.dark===(index===1);onClicked:{root.dark=index===1;catalog.remember("dark",root.dark)}}
                }
            }
        }
        Item {
            id:main;x:side.width+19;width:parent.width-x;height:parent.height;enabled:catalog.ready&&!catalog.busy
            Row {height:40;spacing:10
                transform:Arrival {id:titleIn;lightweight:true;epoch:root.page;pageEntry:true}
                opacity:root.lite?1:titleIn.progress
                Rectangle {width:6;height:23;rotation:10;y:9;color:root.yellow}
                Label {text:root.page===1&&editor.uid?"编辑游戏":!root.page&&root.section>=6?["重名作品","缺玩法","缺简介","有官网","有评分"][root.section-6]:root.nav[root.page];font.pixelSize:24;font.bold:true;height:40}
                Label {visible:!root.page||root.page===3;text:catalog.matches+" / "+catalog.total+" 部";height:40;color:root.dim}
            }
            Row {visible:root.page===2;anchors.right:parent.right;spacing:8
                Command {id:pasteBatch;symbol:"paste";stacked:true;title:"粘贴表格";onClicked:root.requestPaste()}
                Command {symbol:"guide";stacked:true;title:root.expandedRow>=0?"查看原文":"返回编辑";visible:root.batchSize>0&&!!batch.text
                    onClicked:root.expandRow(root.expandedRow>=0?-1:Math.max(0,batchView.currentIndex))}
                Command {symbol:"split";stacked:true;title:"本地拆分";enabled:!root.batchEdited&&!!batch.text.trim();onClicked:{root.expandRow(-1);root.readBatch()}}
                Command {symbol:"ai";stacked:true;title:"AI 识别";enabled:!root.batchEdited&&!!batch.text.trim();onClicked:{root.expandRow(-1);if(Batch.sheet(batch.text))root.readBatch();else catalog.post("ai/parse-games",{text:batch.text})}}
                Command {symbol:"plus";stacked:true;title:"添加一条";enabled:!autoSplit.running;onClicked:root.addBatchRow()}
                Command {id:clearAll;stacked:true;symbol:"delete";title:"全部清空";danger:true;enabled:root.hasBatch;onClicked:root.pop=19}
                Command {symbol:"save";stacked:true;title:root.batchList.length&&root.batchList[0].reason?"重试入库":"确认入库";selected:true;enabled:root.batchSize>0;onClicked:root.submitBatch()}
            }
            Command {visible:root.page===3;anchors.right:parent.right;stacked:true;symbol:"ai";title:"开始批量补全";selected:true;onClicked:root.openAi(1)}
            UnsavedRibbon {
                id:dirtyNotice;anchors.horizontalCenter:parent.horizontalCenter
                width:Math.min(520,parent.width-350)
                dirty:root.page===1&&!!editor.uid&&editor.touched
            }
            Row {visible:root.page===1;anchors.right:parent.right;spacing:10
                Label {height:38;text:editor.uid?"内部 ID  "+editor.uid:"草稿自动保存在本机";color:root.dim;font.pixelSize:13}
                Command {symbol:"close";hint:"关闭编辑";onClicked:root.leaveEditor()}
            }
            Row {visible:root.page===0;anchors.right:parent.right;spacing:8
                Command {stacked:true;symbol:"split";title:"资料栏";selected:root.showInfo;onClicked:{root.showInfo=!root.showInfo;catalog.remember("inspector",root.showInfo);root.pinned=false;root.inspect(grid.begin)}}
                Command {stacked:true;symbol:"batch";title:"批量添加";onClicked:root.navigate(2)}
                Command {stacked:true;symbol:"plus";title:"新增游戏";selected:true;onClicked:root.navigate(1)}
            }
            Item {
                transform:Arrival {id:libraryIn;shown:library.visible;epoch:root.page;pageEntry:true}
                id:library;visible:root.page===0||root.page===3;y:66;width:parent.width;height:parent.height-y
                Row {spacing:5
                    Group {options:["全部","有封面","缺封面","AI 待审","低清","推荐"];current:root.section;unit:library.width<900?63:76
                        onPick:n=>{root.section=n;root.page=n===3?3:0;root.apply()}}
                    Action {text:root.limit?"选本页":"选本屏";flat:true;size:12;onClicked:root.choosePage(1)}
                    Action {text:"反选";flat:true;size:12;onClicked:root.choosePage(2)}
                    Action {text:"全选结果";flat:true;size:12;onClicked:catalog.selectMatches()}
                }
                Row {y:46;spacing:7
                    Field {id:search;width:library.width-modes.width-246;placeholderText:"搜索名称、标签、编号或备注";onTextChanged:debounce.restart()}
                    Command {symbol:"filter";title:"筛选"+(root.filters?" "+root.filters:"");selected:root.filters>0;width:72;onClicked:root.openFilter()}
                    SortMenu {id:adminSort;width:135;choices:root.sorts;current:root.sort
                        onPicked:i=>{if(i===9)catalog.reshuffle();root.sort=i;root.apply()}
                    }
                    Group {id:modes;options:["封面","列表","紧凑","大图"];unit:54;current:root.mode;onPick:n=>{root.mode=n;catalog.remember("mode",n)}}
                }
                GridView {
                    id:grid;pixelAligned:true;y:96;width:parent.width-(inspector.visible?inspector.width+8:0);height:parent.height-y-46-(catalog.selected>0?65:0);clip:true
                    interactive:visible
                    currentIndex:-1
                    model:catalog;reuseItems:true;boundsBehavior:Flickable.StopAtBounds
                    readonly property bool gallery:root.mode===0||root.mode===3
                    readonly property int cols:gallery?Math.max(2,Math.floor(width/(root.mode===3?302:212))):1
                    readonly property int begin:Math.max(0,Math.floor((contentY-originY)/cellHeight)*cols)
                    readonly property int end:Math.ceil((contentY-originY+height)/cellHeight)*cols-1
                    cellWidth:Math.floor(width/cols);cellHeight:gallery?Math.round((cellWidth-14)*.5625)+106:root.mode===1?102:56
                    cacheBuffer:Math.round(cellHeight*(root.lite?0.75:2))
                    Basic.ScrollBar.vertical:Rail {}
                    delegate:Item {
                        id:cell;required property int index
                        required property string gameId;required property string caption;required property string serial
                        required property string thumb;required property string sourceLine;required property string tagLine
                        required property int tone;readonly property bool marked:root.selectionEpoch>=0&&catalog.picked(gameId);required property bool pending
                        width:grid.cellWidth;height:grid.cellHeight
                        Rectangle {
                            id:card;width:parent.width-12;height:parent.height-9;color:root.sheet
                            readonly property bool raised:hot.hovered&&!grid.moving&&!coast.running&&!root.pop
                            y:raised&&!root.lite&&root.motionMode===0?-1:0
                            Behavior on y {enabled:!grid.moving&&!coast.running;ControlEase {}}
                            border.color:cell.marked?root.ink:hot.hovered?root.dim:root.line;border.width:cell.marked?2:1
                            HoverHandler {id:hot;parent:cell;cursorShape:Qt.PointingHandCursor}
                            MouseArea {anchors.fill:parent;acceptedButtons:Qt.LeftButton|Qt.RightButton;onClicked:mouse=>{root.inspect(cell.index);if(mouse.button===Qt.RightButton)root.review(catalog.get(cell.index));else catalog.toggle(cell.index)};onDoubleClicked:mouse=>{if(mouse.button===Qt.LeftButton)root.edit(cell.index)}}
                            Rectangle {
                                id:art;x:2;y:2;clip:true;visible:root.mode!==2;color:root.hover;width:grid.gallery?card.width-4:visible?156:0;height:grid.gallery?card.height-97:card.height-4
                                Label {visible:!cell.thumb||picture.status===Image.Error;text:cell.gameId;color:root.dim;anchors.centerIn:parent;font.pixelSize:19;font.bold:true}
                                Image {id:picture;anchors.fill:parent;source:root.mode===2?"":cell.thumb;cache:true;asynchronous:true;sourceSize.width:root.mode===1?156:root.lite?208:340;smooth:!root.lite||!grid.moving;fillMode:Image.PreserveAspectCrop}
                                CoverLight {active:card.raised;color:["#58dbe7","#ffef01","#ef82c1","#8996f7"][cell.tone]}
                            }
                            Rectangle {x:8;y:8;width:70;height:29;color:cell.marked?root.yellow:"#e1202428"
                                Label {anchors.centerIn:parent;color:cell.marked?"#1b1b1b":"white";text:"#"+cell.serial;font.bold:true}
                            }
                            Column {
                                x:grid.gallery?11:root.mode===1?172:92;y:grid.gallery?art.height+9:root.mode===1?11:11;spacing:5
                                width:card.width-x-(grid.gallery?8:(root.page===3?257:129))
                                TrackTitle {inView:!grid.moving&&!coast.running&&!root.pop&&cell.y+cell.height>grid.contentY&&cell.y<grid.contentY+grid.height;original:cell.caption;width:parent.width;font.bold:true;font.pixelSize:15;height:22}
                                Label {visible:root.mode!==2;width:parent.width;height:19;color:root.dim;font.pixelSize:12;text:cell.sourceLine}
                                Label {visible:root.mode!==2;width:parent.width;height:19;font.pixelSize:12;color:root.dim;text:cell.tagLine}
                            }
                            Loader {
                                active:!grid.gallery;anchors.right:parent.right;anchors.rightMargin:6;anchors.verticalCenter:parent.verticalCenter
                                sourceComponent:Row {spacing:4
                                    Action {visible:root.page===3&&cell.pending;text:"采纳";onClicked:catalog.post("ai/apply",{id:cell.gameId})}
                                    Action {visible:root.page===3&&cell.pending;text:"忽略";onClicked:catalog.post("ai/dismiss",{id:cell.gameId})}
                                    Action {icon:"✎";text:"编辑";flat:true;onClicked:root.edit(cell.index)}
                                }
                            }
                        }
                    }
                }
                Rectangle {
                    id:inspector;visible:root.showInfo&&root.page===0;width:Math.min(290,library.width*.31)
                    anchors.right:parent.right;y:grid.y;height:grid.height;color:root.sheet;border.color:root.line
                    Loader {
                        active:inspector.visible;anchors.fill:parent;anchors.margins:12
                        sourceComponent:Column {spacing:9;property var item:root.inspectData
                            Row {spacing:6
                                Action {text:root.pinned?"取消固定":"固定";enabled:!!item.id;selected:root.pinned;onClicked:{root.pinned=!root.pinned;if(!root.pinned)root.inspect(grid.begin)}}
                                Action {text:"写评价";enabled:!!item.id;onClicked:root.review(item)}
                            }
                            Action {icon:"export";text:"分享游戏";width:parent.width;enabled:!!item.id;onClicked:poster.show(catalog.shareGame(item),catalog.settings.drives)}
                            GameTitle {height:24;original:item.id?"#"+item.legacyId+"   "+item.name:"单击卡片查看资料";width:parent.width;font.bold:true;font.pixelSize:16}
                            Image {asynchronous:true;sourceSize.width:300;width:parent.width;height:width*.55;fillMode:Image.PreserveAspectFit;source:item.cover&&item.cover.thumb?baseUrl+item.cover.thumb:""}
                            Flickable {width:parent.width;height:Math.max(20,inspector.height-y-28);clip:true;contentHeight:desc.height
                                readonly property string currentId:item.id||"";onCurrentIdChanged:contentY=0
                                Label {id:desc;width:parent.width-10;wrapMode:Text.Wrap;text:item.id?[(item.genres||[]).join("  ·  "),item.summary,item.publicReview?"公开评价\n"+item.publicReview:"",item.note?"管理员备注\n"+item.note:""].filter(Boolean).join("\n\n"):""}
                                Basic.ScrollBar.vertical:Basic.ScrollBar {width:6}
                            }
                        }
                    }
                }
                Row {anchors.horizontalCenter:parent.horizontalCenter;y:grid.y+grid.height+4;spacing:6
                    Action {height:36;text:root.limit?"每页 "+root.limit+" 部":"连续滚动";size:13;onClicked:root.pop=14}
                    Action {height:36;visible:!!root.limit;text:"首页";enabled:catalog.pageNo>0;onClicked:root.turn(0)}
                    Command {height:36;visible:!!root.limit;symbol:"prev";title:"上一页";enabled:catalog.pageNo>0;onClicked:root.turn(catalog.pageNo-1)}
                    Field {id:jump;width:60;height:36;visible:!!root.limit;text:String(catalog.pageNo+1);horizontalAlignment:TextInput.AlignHCenter;rightPadding:10;validator:IntValidator{bottom:1;top:root.pages}
                        onActiveFocusChanged:if(activeFocus)selectAll()
                        onAccepted:root.turn(Number(text)-1)}
                    Label {height:36;visible:!!root.limit;text:" / "+root.pages+" 页"}
                    Action {height:36;visible:!!root.limit;text:"跳转";enabled:jump.acceptableInput;onClicked:root.turn(Number(jump.text)-1)}
                    Command {height:36;visible:!!root.limit;symbol:"next";title:"下一页";enabled:catalog.pageNo+1<root.pages;onClicked:root.turn(catalog.pageNo+1)}
                    Action {height:36;visible:!!root.limit;text:"末页";enabled:catalog.pageNo+1<root.pages;onClicked:root.turn(root.pages-1)}
                    Label {visible:!root.limit;height:36;text:"单击选择    双击编辑    右键写评价";color:root.dim}
                }
                Label {anchors.centerIn:grid;visible:!catalog.count;text:root.section===3?"暂无待审建议，选择游戏后可发起 AI 补全":"没有匹配的作品";color:root.dim}
                Row {visible:catalog.selected>0;anchors.horizontalCenter:parent.horizontalCenter;anchors.bottom:parent.bottom;spacing:6
                    Label {height:60;text:"选中 "+catalog.selected+" 部";font.bold:true}
                    Command {stacked:true;symbol:"edit";title:"编辑";enabled:catalog.selected===1;onClicked:editorSelected()}
                    Command {stacked:true;symbol:"export";title:catalog.selected>1?"批量分享":"分享";onClicked:{
                        if(catalog.selected>1)poster.showBatch(catalog.shareSelection(),catalog.settings.drives)
                        else poster.show(catalog.shareGame(catalog.single()),catalog.settings.drives)
                    }}
                    Command {stacked:true;symbol:"review";title:"评价";enabled:catalog.selected===1;onClicked:root.review(catalog.single())}
                    Command {stacked:true;symbol:"tag";title:"标签";onClicked:{for(let i=0;i<tagFields.count;i++)tagFields.itemAt(i).values="";bulkExtras.clear();root.pop=3}}
                    Command {stacked:true;symbol:"source";title:"来源";onClicked:root.pop=4}
                    Command {stacked:true;symbol:"save";visible:root.page===3;title:"采纳所选";onClicked:root.pop=16}
                    Command {stacked:true;symbol:"ai";visible:root.page!==3;title:"AI 补全";onClicked:{if(catalog.selected===1)catalog.suggest();else root.openAi(0)}}
                    Command {stacked:true;symbol:"delete";title:"删除";danger:true;onClicked:root.pop=5}
                    Command {stacked:true;symbol:"clear";title:"取消选择";flat:true;onClicked:catalog.select(0)}
                }
            }
            Editor {id:editor;y:50;width:parent.width;height:parent.height-y;visible:root.page===1}
            Item {
                transform:Arrival {id:batchIn;shown:batchPanel.visible;pageEntry:true;sequence:1}
                opacity:batchIn.progress
                id:batchPanel;y:72;width:parent.width;height:parent.height-y;visible:root.page===2
                readonly property int railWidth:Math.min(330,Math.max(200,Math.floor(width*.257)))
                Rectangle {
                    id:queue;width:batchPanel.railWidth;height:parent.height;color:root.sheet;border.color:root.line
                    Label {x:15;height:46;text:"待入库";font.pixelSize:16;font.bold:true}
                    Label {anchors.right:parent.right;anchors.rightMargin:14;height:46;text:finder.summary||root.batchSize+" 部";font.bold:true;color:finder.term&&!finder.matches.length?(root.dark?"#ffad96":"#a53324"):root.dim}
                    Rectangle {y:45;width:parent.width;height:1;color:root.line}
                    Item {
                        id:finder;visible:root.batchSize>1;x:9;y:46;width:parent.width-18;height:visible?46:0
                        readonly property string term:queueFind.text.trim().toLowerCase()
                        readonly property var matches:{
                            if(!term||!visible)return []
                            const revision=root.tagsRevision,results=[],exact=term.startsWith("#")
                            const query=exact?term.slice(1):term
                            if(!query)return []
                            for(let i=0;i<root.batchSize;i++){
                                const d=root.batchList[i]||{},editorHere=i===root.expandedRow?root.rowEditor:null
                                const serial=String(editorHere?editorHere.inputs[1].text:d.legacyId||"").trim().toLowerCase()
                                const name=String(editorHere?editorHere.inputs[0].text:d.name||"").toLowerCase()
                                if(exact?serial===query:serial.includes(query)||name.includes(query))results.push(i)
                            }
                            return results
                        }
                        readonly property int position:matches.indexOf(root.expandedRow)
                        readonly property string summary:!term?"":!matches.length?"无匹配":
                            "匹配 "+(position<0?matches.length:(position+1)+" / "+matches.length)
                        function move(delta){
                            if(!matches.length||catalog.busy)return
                            const index=position<0?(delta<0?matches.length-1:0):(position+matches.length+delta)%matches.length
                            root.expandRow(matches[index]);root.positionRow()
                            queueFind.forceActiveFocus()
                        }
                        Field {
                            id:queueFind;width:parent.width;y:4;height:36;leftPadding:text?9:30
                            rightPadding:text?controls.width+5:6
                            font.pixelSize:13;placeholderText:width<218?"查找编号或名称":"查找编号或名称   Ctrl+F"
                            Accessible.name:"在本批查找编号或名称，回车定位，# 精确查编号"
                            onAccepted:finder.move(1)
                            Keys.onUpPressed:finder.move(-1)
                            Keys.onDownPressed:finder.move(1)
                        }
                        Glyph {visible:!queueFind.text;x:8;y:14;symbol:"search";ink:root.dim;width:16}
                        Row {
                            id:controls;visible:!!queueFind.text;y:5;anchors.right:parent.right;anchors.rightMargin:1
                            Command {id:prevFound;symbol:"prev";hint:"上一处匹配（↑）";width:28;height:34;enabled:!!finder.matches.length;flat:true;onClicked:finder.move(-1)}
                            Command {id:nextFound;symbol:"next";hint:"下一处匹配（回车）";width:28;height:34;enabled:!!finder.matches.length;flat:true;onClicked:finder.move(1)}
                            Command {id:clearFind;symbol:"clear";hint:"清空查找";width:28;height:34;flat:true;onClicked:{queueFind.clear();queueFind.forceActiveFocus()}}
                        }
                    }
                    ListView {
                        id:batchView;x:1;y:46+finder.height;width:parent.width-2;height:parent.height-y-1
                        model:root.batchSize;clip:true;reuseItems:true;pixelAligned:true
                        boundsBehavior:Flickable.StopAtBounds;highlightFollowsCurrentItem:false;keyNavigationEnabled:false
                        Basic.ScrollBar.vertical:Rail {id:queueBar}
                        delegate:Item {
                            id:entry;required property int index
                            readonly property alias toggle:selectRow
                            readonly property alias meta:queueMeta
                            readonly property bool current:index===root.expandedRow
                            readonly property bool duplicate:!!root.conflictsByRow[index]
                            readonly property var dataRow:{let revision=root.tagsRevision;return root.batchList[index]||{}}
                            readonly property string picture:current&&root.rowEditor?root.rowEditor.imagePath:dataRow.imagePath||""
                            width:batchView.width-(queueBar.visible?13:0);height:72
                            Rectangle {anchors.fill:parent;color:entry.current?root.dark?"#39392c":"#fffce2":selectRow.containsMouse?root.hover:root.sheet
                                border.width:entry.current?1:0;border.color:root.dark?root.yellow:"#23261f"}
                            Rectangle {width:4;height:parent.height;visible:entry.current;color:root.yellow}
                            Rectangle {id:queueImage;anchors.verticalCenter:parent.verticalCenter
                                x:entry.width<225?8:12;width:entry.width<225?(entry.picture?34:22):48;height:width
                                color:!entry.picture&&width<30?"transparent":root.hover;clip:true
                                Glyph {visible:thumb.status!==Image.Ready;symbol:"cover";ink:root.dim;width:22;anchors.centerIn:parent}
                                Image {id:thumb;anchors.fill:parent;asynchronous:true;sourceSize.width:96;fillMode:Image.PreserveAspectCrop;source:entry.picture?catalog.localUrl(entry.picture):""}
                            }
                            Column {x:queueImage.x+queueImage.width+(entry.width<225?6:10);width:parent.width-x-9;y:11;spacing:3
                                Label {id:queueMeta;width:parent.width-24;height:21;font.pixelSize:13;font.bold:true;color:entry.dataRow.reason||entry.duplicate?(root.dark?"#ffad96":"#a53324"):root.dim
                                    text:"#"+((entry.current&&root.rowEditor?root.rowEditor.inputs[1].text:entry.dataRow.legacyId)||"待填写")+"   "+(entry.duplicate?"同号":entry.dataRow.reason?"待处理":entry.current&&root.rowEditor?root.rowEditor.tagBoxes[0].values:(entry.dataRow.genres||[]).join(" · "))}
                                Label {width:parent.width;height:24;font.pixelSize:15;font.bold:entry.current
                                    text:(entry.current&&root.rowEditor?root.rowEditor.inputs[0].text:entry.dataRow.name)||"未命名游戏"}
                            }
                            Rectangle {visible:!entry.current;anchors.bottom:parent.bottom;width:parent.width;height:1;color:root.line}
                            MouseArea {id:selectRow;anchors.fill:parent;hoverEnabled:true;acceptedButtons:Qt.LeftButton|Qt.RightButton
                                cursorShape:Qt.PointingHandCursor
                                onClicked:event=>{if(event.button===Qt.RightButton)root.requestRemoval(entry.index);else root.expandRow(entry.index)}
                            }
                            Command {symbol:"tag";hint:"选择玩法标签";flat:true;width:30;height:30;y:6;anchors.right:parent.right;onClicked:root.openTags(0,entry.index)}
                        }
                        Label {visible:!batchView.count;anchors.centerIn:parent;color:root.dim;text:"等待添加游戏"}
                    }
                    Command {visible:!!root.oldSheet&&!root.hasBatch;anchors.horizontalCenter:parent.horizontalCenter;y:batchView.y+batchView.height/2+24
                        symbol:"restore";title:"恢复旧表";onClicked:root.restoreOldSheet()}
                }
                Item {
                    id:work;x:queue.width+14;width:parent.width-x;height:parent.height
                    Rectangle {
                        id:notice;width:parent.width;color:root.sheet;border.color:root.line
                        height:Math.max(44,hintText.implicitHeight+18)
                        Rectangle {width:4;height:parent.height;color:root.checkingBatch?"#db5a46":root.yellow}
                        Label {id:hintText;x:15;width:parent.width-x-rules.width-14;anchors.verticalCenter:parent.verticalCenter
                            wrapMode:Text.Wrap;font.pixelSize:13
                            readonly property string reason:{let rev=root.tagsRevision;return root.batchList[root.expandedRow]?.reason||""}
                            text:root.checkingBatch?root.batchMessage:root.rowEditor?(reason||("第 "+(root.expandedRow+1)+" / "+root.batchSize+" 条   ·   自动暂存")):
                              root.batchMessage||"粘贴表格或手动添加游戏"}
                        Row {id:rules;anchors.right:parent.right;anchors.rightMargin:6;anchors.verticalCenter:parent.verticalCenter;spacing:6
                            Action {height:31;size:12;text:root.allowDuplicates?"允许同名":"跳过同名";selected:root.allowDuplicates;onClicked:root.allowDuplicates=!root.allowDuplicates}
                            Action {height:31;size:12;visible:!!root.batchConflict;text:root.allowNumbers?"允许同号":"跳过同号";selected:root.allowNumbers;onClicked:root.allowNumbers=!root.allowNumbers}
                        }
                    }
                    Rectangle {
                        id:conflicts;y:notice.height;visible:!!root.batchConflict;height:visible?38:0;width:parent.width
                        color:root.dark?"#382c29":"#f9ece4"
                        Label {x:14;height:parent.height;width:parent.width-x-locateButton.width-14;color:root.dark?"#ffb79d":"#933719";font.pixelSize:13
                            text:root.conflictIndices.length+" 条同号 · "+(root.allowNumbers?"将新增":"默认跳过")+"    "+root.batchConflict}
                        Command {id:locateButton;symbol:"search";title:root.conflictIndices.length>1?"下一处同号":"定位同号"
                            size:12;height:30;anchors.right:parent.right;anchors.rightMargin:6;anchors.verticalCenter:parent.verticalCenter
                            onClicked:root.locateConflict()}
                    }
                    Rectangle {
                        id:pastePanel;visible:root.expandedRow<0;y:conflicts.y+conflicts.height+10;width:parent.width;height:parent.height-y
                        color:root.sheet;border.color:root.line
                        Column {x:18;y:18;spacing:11;width:parent.width-36
                            Item {width:parent.width;height:34
                                Title {text:root.batchEdited?(batch.text?"原始表格   ·   只读":"待核对草稿"):"粘贴表格"}
                                Command {id:clearTable;anchors.right:parent.right;symbol:"delete";title:"全部清空";height:34;size:13;enabled:root.hasBatch;danger:true;onClicked:root.pop=19}
                            }
                            Label {text:"编号     /     名称     /     类型     /     管理员备注";font.bold:true;width:parent.width}
                            Label {width:parent.width;wrapMode:Text.Wrap;color:root.dim;font.pixelSize:13
                                text:root.batchEdited?"点击左侧继续编辑，或点「粘贴表格」追加游戏。":"支持四列表格和 14 列模板，也可用单独一行 --- 分隔多段简介。"}
                            Basic.ScrollView {
                                id:batchScroll;width:parent.width;height:Math.min(212,Math.max(66,pastePanel.height-255));clip:true
                                background:Rectangle {color:root.input;border.color:batch.activeFocus?root.ink:root.line}
                                contentWidth:availableWidth
                                Component.onCompleted:contentItem.boundsBehavior=Flickable.StopAtBounds
                                Basic.ScrollBar.horizontal.policy:Basic.ScrollBar.AlwaysOff
                                Basic.ScrollBar.vertical:Rail {parent:batchScroll;anchors.right:parent.right;anchors.top:parent.top;anchors.bottom:parent.bottom;z:4}
                                Area {id:batch;readOnly:root.batchEdited;background:null;width:batchScroll.availableWidth;rightPadding:18;placeholderText:"46  游戏名\n47  游戏名\n也可以粘贴多段简介，用单独一行 --- 分隔";onTextChanged:{if(root.updatingRaw)return;root.expandedRow=-1;root.batchEdited=false;root.batchSize=0;root.batchList=[];root.batchMessage="";root.conflictsByRow={};root.allowNumbers=false;draftSave.restart();if(text.length<=100000&&Batch.sheet(text))autoSplit.restart();else autoSplit.stop()}}
                            }
                            Label {width:parent.width;wrapMode:Text.Wrap;font.pixelSize:13;color:root.dim
                                text:Batch.sheet(batch.text)?"表格仅在本机拆分。点左侧任意条目补充详情，管理员备注仅自己可见。":"选择 DeepSeek 识别会把原文发送至所设接口，可能产生费用。"}
                            Command {anchors.horizontalCenter:parent.horizontalCenter;visible:root.batchSize>0;symbol:"edit";title:"开始核对";stacked:true;onClicked:root.expandRow(Math.max(0,batchView.currentIndex))}
                            Label {visible:pastePanel.height>478;width:parent.width;wrapMode:Text.Wrap;color:root.dim;font.pixelSize:12;text:"14 列依次为编号、名称、官网、玩法、画面、特性、题材、管理员备注、评分、别名、额外标签、简介、其他链接、封面网址。"}
                        }
                    }
                    Timer {id:autoSplit;interval:280;onTriggered:if(root.page===2&&!catalog.busy)root.readBatch()}
                    Timer {id:draftSave;interval:650;onTriggered:root.saveBatch()}
                    Loader {id:batchDetails;active:root.page===2&&root.batchSize>0;visible:root.expandedRow>=0
                        y:conflicts.y+conflicts.height+10;width:parent.width;height:parent.height-y-68
                        sourceComponent:Component {Editor {embedded:true}}
                        onLoaded:if(root.expandedRow>=0)item.setData(root.batchList[root.expandedRow])
                    }
                    Row {visible:root.expandedRow>=0;anchors.horizontalCenter:parent.horizontalCenter;anchors.bottom:parent.bottom;spacing:10
                        Command {stacked:true;symbol:"prev";title:"上一条";enabled:root.expandedRow>0;onClicked:root.expandRow(root.expandedRow-1)}
                        Command {stacked:true;symbol:"delete";title:"移除此条";danger:true;onClicked:root.removeBatchRow()}
                        Command {stacked:true;symbol:"next";title:"下一条";enabled:root.expandedRow+1<root.batchSize;onClicked:root.expandRow(root.expandedRow+1)}
                    }
                }
            }
            SettingsNav {
                id:settingsNav;visible:root.page===5;y:46;width:parent.width-16
                sections:[["界面外观","theme","主题 浅色 深色 低配 运行模式 动画 性能"],
                          ["封面画质","cover","卡片包 图片 导出 在线 本地 省流 精简"],
                          ["游戏库资料","library","名称 图标 简介 公告 声明 18 年龄 交流群 QQ 二维码 分享"],
                          ["网盘下载","cloud","地址 链接 下载 解压码 夸克 百度 UC MEGA 蓝奏"],
                          ["AI 接口","ai","模型 密钥 API Key DeepSeek 翻译 智能补全"],
                          ["数据位置","source","备份 路径 目录 本地 文件夹"],
                          ["分类词库","tag","标签 玩法 画面 题材 特性"],
                          ["使用声明","guide","关于 软件 许可"]]
                onPicked:n=>{
                    root.stopWheel();root.closeSettingsPickers()
                    tools.cancelFlick();tools.contentY=0
                }
            }
            Flickable {
                id:tools;pixelAligned:true;visible:root.page>=4;y:root.page===5?settingsNav.y+settingsNav.height+5:50;width:parent.width;height:parent.height-y;clip:true
                contentHeight:settingsBody.height+12;boundsBehavior:Flickable.StopAtBounds
                Basic.ScrollBar.vertical:Rail {}
                Column {
                    id:settingsBody;width:parent.width-16;spacing:12
                    transform:Arrival {id:bodyIn;shown:tools.visible&&root.page!==5;epoch:root.page;pageEntry:true;sequence:1}
                    opacity:bodyIn.progress
                    Column {visible:root.page===4;spacing:14;width:parent.width
                        Rectangle {width:parent.width;height:120;color:root.sheet;border.color:root.line
                            Column {x:22;y:17;spacing:9;width:parent.width-44
                                Row {spacing:10
                                    Glyph {symbol:"health";width:22}
                                    Label {text:"本地游戏库";font.pixelSize:17;font.bold:true;height:22}
                                    Label {text:catalog.total+" 部";height:22;color:root.dim}
                                }
                                Item {width:parent.width;height:28
                                    Label {height:28;text:"已收录 "+(catalog.total-catalog.missing)+" 张封面";color:root.dim}
                                    Label {anchors.right:parent.right;height:28;text:"覆盖率   "+(catalog.total?((catalog.total-catalog.missing)*100/catalog.total).toFixed(1):"0")+"%";font.pixelSize:17;font.bold:true}
                                }
                                Rectangle {width:parent.width;height:13;color:root.hover
                                    Rectangle {height:parent.height;width:catalog.total?Math.round(parent.width*(1-catalog.missing/catalog.total)):0;color:root.yellow;border.width:1;border.color:"#20241f"}}
                            }
                        }
                        Grid {columns:4;spacing:12;width:parent.width
                            Repeater {model:["缺封面","低清封面","AI 待审核","重名作品","缺玩法","缺简介","有官网","有评分"]
                                Action {id:stat;required property string modelData;required property int index
                                    width:Math.floor((settingsBody.width-36)/4);height:Math.min(166,Math.max(116,(tools.height-245)/2))
                                    Accessible.name:modelData
                                    Column {anchors.centerIn:parent;spacing:5
                                        Glyph {anchors.horizontalCenter:parent.horizontalCenter;width:25;symbol:["cover","preview","ai","copy","tag","guide","share","star"][stat.index]}
                                        Label {anchors.horizontalCenter:parent.horizontalCenter;text:stat.modelData;color:root.dim;height:22}
                                        Label {anchors.horizontalCenter:parent.horizontalCenter;height:34;font.pixelSize:24;font.bold:true
                                            text:[catalog.missing,catalog.lowres,catalog.pending,(catalog.health.duplicates||0)+" 组",catalog.health.noGenre||0,catalog.health.noSummary||0,catalog.health.websites||0,catalog.health.rated||0][stat.index]}
                                    }
                                    onClicked:{search.clear();root.src=root.platform=0;root.criteria=["","","",""];root.section=[2,4,3,6,7,8,9,10][index];root.page=root.section===3?3:0;root.apply()}
                                }
                            }
                        }
                        Label {width:parent.width;horizontalAlignment:Text.AlignHCenter;text:"点击卡片查看对应作品。低清标记仅管理员可见。";color:root.dim}
                        Command {anchors.horizontalCenter:parent.horizontalCenter;stacked:true;symbol:"restore";title:"恢复最近删除  ·  "+catalog.discarded;enabled:!catalog.busy&&catalog.discarded>0;onClicked:root.pop=11}
                    }
                    Column {id:settingsPanel;visible:root.page===5;width:parent.width;spacing:14
                        SettingsGroup {
                            id:appearance;visible:settingsNav.current===0;heading:"界面外观";marker:"01  /  DISPLAY"
                            description:"这些选项仅影响本机管理端，选择后立即生效。"
                            SettingRow {title:"主题";detail:"切换管理端的浅色和深色界面。"
                                SettingsSwitch {
                                    choices:["浅色","深色"];current:root.dark?1:0
                                    onPicked:i=>{root.dark=i===1;catalog.remember("dark",root.dark)}
                                }
                            }
                            SettingRow {order:2;title:"运行模式";detail:root.lite?"缩小缩略图，减少大面积动画。":"显示更清晰的缩略图，可启用完整动效。"
                                SortMenu {id:runtimeChoice;width:parent.width;choices:["标准","低配"];current:root.lite?1:0
                                    onPicked:i=>{root.lite=!!i;catalog.remember("lite",i)}}
                            }
                            SettingRow {order:3;title:"动画";detail:root.lite&&root.motionMode!==2?"低配模式仅保留标题和选中反馈。":"完整模式包括分行入场、分类切换和弹窗过渡。"
                                SortMenu {id:motionChoice;width:parent.width;choices:["完整","简洁","关闭"];current:root.motionMode
                                    onPicked:i=>{root.motionMode=i;catalog.remember("motion",i)}}
                            }
                        }
                        SettingsGroup {id:coverOptions;visible:settingsNav.current===1;heading:"卡片包封面";marker:"02  /  COVERS"
                            description:"保存后重新导出卡片包，观众才能看到改动。"
                            SettingRow {title:"封面来源";detail:root.online?"允许观众端加载公开图片链接。":"在线链接仅留在管理端。"
                                SortMenu {id:coverChoice;width:parent.width;choices:["仅本地封面","允许在线图片"];current:root.online?1:0;onPicked:i=>root.online=!!i}
                            }
                            SettingRow {order:2;title:"导出画质";detail:"仅影响导出图片，保留本机原图。"
                                SortMenu {id:qualityChoice;width:parent.width;choices:["自动 · 优先标准画质","省流","精简"];current:root.coverPack;onPicked:i=>root.coverPack=i}
                            }
                            Command {anchors.horizontalCenter:parent.horizontalCenter;stacked:true;symbol:"save";title:"保存图片设置";selected:true;onClicked:catalog.post("settings",{viewer:{onlineCovers:root.online,pack:root.packs[root.coverPack]}})}
                        }
                        SettingsGroup {id:libraryPanel;visible:settingsNav.current===2;heading:"游戏库资料";marker:"03  /  PROFILE"
                            description:"仅填写准备公开的资料。保存后重新导出卡片包生效。"
                            SettingRow {title:"游戏库名称";detail:"在观众端和分享时显示，最多 32 字。"
                                Field {id:profileTitle;placeholderText:"猫猫游戏库";maximumLength:32;width:parent.width}
                            }
                            SettingRow {title:"品牌图像";detail:"库图标建议用方图，分享标识建议用横图。每张 PNG 最大 512 KB。";order:2;stacked:true
                            Column {width:parent.width;spacing:6
                            Repeater {model:["游戏库图标","分享图标识"]
                                Row {id:brandRow;required property int index;required property string modelData;spacing:8
                                    Label {width:145;height:38;text:parent.modelData}
                                    Action {text:root.brandFiles[parent.index]==="-"?"待恢复默认":root.brandFiles[parent.index]?"已选择 PNG":"选择 PNG"
                                        onClicked:{let f=catalog.selectPng();if(f){let a=root.brandFiles.slice();a[parent.index]=f;root.brandFiles=a}}}
                                    Action {text:"恢复默认";onClicked:{let a=root.brandFiles.slice();a[parent.index]="-";root.brandFiles=a}}
                                }
                            }
                            }}
                            SettingRow {title:"游戏库简介";order:3;ratio:.61;detail:"介绍这个库收录了什么。"
                                Basic.ScrollView {width:parent.width;height:72;clip:true;contentWidth:availableWidth; Area {id:profileAbout;placeholderText:"最多 500 字"}}
                            }
                            SettingRow {title:"观众公告";order:4;ratio:.61;detail:"填写后，读者需要在打开卡片包时确认。"
                                Basic.ScrollView {width:parent.width;height:80;clip:true;contentWidth:availableWidth; Area {id:profileNote;placeholderText:"可选，最多 500 字"}}
                            }
                            SettingRow {title:"卡片包免责声明";order:5;ratio:.61;detail:"声明仅对当前游戏库生效。"
                                Basic.ScrollView {width:parent.width;height:96;clip:true;contentWidth:availableWidth; Area {id:profileDisclaimer;placeholderText:"由管理员撰写，最多 1500 字。留空不显示。"}}
                            }
                            SettingRow {title:"年龄限制";order:6;detail:"开启后，读者需确认已满 18 岁。"
                                SettingsSwitch {id:ageFlag;property bool selected:false;choices:["开启","关闭"];current:selected?0:1;onPicked:i=>selected=i===0}
                            }
                            SettingRow {title:"QQ 交流群";order:7;detail:"最多三个，留空隐藏。";ratio:.61
                                Field {id:profileGroups;width:parent.width;placeholderText:"用逗号分隔群号";onTextChanged:root.qrFiles=["","",""]}
                            }
                            Repeater {model:root.groupIds.slice(0,3)
                                Row {required property int index;required property string modelData;spacing:8
                                    Label {width:145;height:38;text:parent.modelData}
                                    Action {text:root.qrFiles[parent.index]==="-"?"待移除":root.qrFiles[parent.index]?"已选择 PNG":(catalog.settings.profile?.qr||[]).includes(parent.modelData)?"替换二维码":"选择二维码"
                                        onClicked:{let f=catalog.selectPng();if(f){let a=root.qrFiles.slice();a[parent.index]=f;root.qrFiles=a}}}
                                    Action {text:"仅群号";onClicked:{let a=root.qrFiles.slice();a[parent.index]="-";root.qrFiles=a}}
                                }
                            }
                            Label {text:"仅把准备公开的资料填在这里。更改群号后，请重新核对二维码。";color:root.dim;width:parent.width;wrapMode:Text.Wrap}
                            Command {anchors.horizontalCenter:parent.horizontalCenter;stacked:true;symbol:"save";title:"保存资料";selected:true;onClicked:catalog.post("settings",{profile:{title:profileTitle.text,about:profileAbout.text,notice:profileNote.text,disclaimer:profileDisclaimer.text,adultOnly:ageFlag.selected,groups:root.groupIds},logoPath:root.brandFiles[0],shareLogoPath:root.brandFiles[1],qrFiles:root.qrFiles})}
                        }
                        SettingsGroup {id:drivesPanel;visible:settingsNav.current===3;heading:"全库网盘与解压码";marker:"04  /  STORAGE";description:"设置作品共用的下载入口。单独指定链接的作品仍使用自己的入口。"
                            SettingRow {title:"全库网盘入口"
                                detail:globalDrives.showGlobal?"观众可直接从目录打开网盘。":"隐藏目录入口。沿用默认链接的游戏仍可在详情页下载。"
                                SettingsSwitch {choices:["显示","隐藏"];current:globalDrives.showGlobal?0:1
                                    onPicked:i=>globalDrives.showGlobal=i===0}
                            }
                            SettingRow {title:"默认下载链接";detail:"链接随卡片包公开。名称和 ID 可以自动生成，同组 ID 不可重复。";stacked:true;order:2
                                DriveEditor {id:globalDrives;global:true;separateHeader:true;width:parent.width}
                            }
                            Command {anchors.horizontalCenter:parent.horizontalCenter;stacked:true;symbol:"save";title:"保存网盘设置";selected:true;onClicked:catalog.post("settings",{drives:globalDrives.value()})}
                        }
                        SettingsGroup {id:apiPanel;visible:settingsNav.current===4;heading:"AI 接口";marker:"05  /  DEEPSEEK"
                            description:"接口地址和密钥只保存在本机。填写后可使用识别、翻译和 AI 补全。"
                            SettingRow {title:"接口地址";detail:"API Base URL";ratio:.49
                                Field {id:base;width:parent.width;placeholderText:"https://api.deepseek.com"}
                            }
                            SettingRow {title:"模型";order:2;detail:"填写服务提供方的模型名称。";ratio:.49
                                Field {id:modelName;width:parent.width;placeholderText:"模型名称"}
                            }
                            SettingRow {title:"API Key";order:3;detail:"留空会保留已保存的密钥。";ratio:.49
                                Field {id:keyField;width:parent.width;echoMode:TextInput.Password;placeholderText:catalog.settings.ai&&catalog.settings.ai.hasKey?"已保存，留空保留现有密钥":"请输入 API Key"}
                            }
                            Row {anchors.horizontalCenter:parent.horizontalCenter;spacing:8
                                Command {stacked:true;symbol:"save";title:"保存接口";selected:true;onClicked:{catalog.post("settings",{baseUrl:base.text,model:modelName.text,apiKey:keyField.text});keyField.clear()}}
                                Command {stacked:true;symbol:"health";title:"测试已保存的接口";onClicked:catalog.post("ai/test",{})}
                                Command {stacked:true;symbol:"delete";title:"清除密钥";danger:true;flat:true;onClicked:root.pop=9}
                            }
                        }
                        SettingsGroup {id:directoryPanel;visible:settingsNav.current===5;heading:"数据位置";marker:"06  /  LOCAL"
                            SettingRow {title:"当前游戏库";detail:storagePath
                                Command {width:parent.width;symbol:"source";title:"打开数据目录";onClicked:Qt.openUrlExternally(storageUrl)}
                            }
                            SettingRow {title:"备份";order:2;detail:"查看当前库的历史备份。"
                                Command {width:parent.width;symbol:"source";title:"打开备份目录";onClicked:Qt.openUrlExternally(backupUrl)}
                            }
                        }
                        SettingsGroup {id:tagsPanel;visible:settingsNav.current===6;heading:"分类词库";marker:"07  /  TAGS"
                            SettingRow {title:"标签管理";detail:"点击标签可停用或重新启用。停用后，已有作品的标签仍会保留。";stacked:true
                                Column {width:parent.width;spacing:10
                                    Group {options:root.categories;unit:122;current:root.taxGroup;onPick:n=>root.taxGroup=n}
                                    Row {spacing:8;width:parent.width
                                        Field {id:newTag;width:parent.width-addLabel.width-saveLabels.width-resetLabels.width-24;placeholderText:"输入新选项";onAccepted:root.modifyTag(-1)}
                                        Command {id:addLabel;symbol:"plus";title:"添加";enabled:newTag.text.trim().length>0;onClicked:root.modifyTag(-1)}
                                        Command {id:saveLabels;symbol:"save";title:"保存分类";selected:true;onClicked:{root.taxonomyEdited=false;catalog.post("taxonomy",{taxonomy:root.taxonomyData})}}
                                        Action {id:resetLabels;text:"恢复默认";onClicked:root.pop=15}
                                    }
                                    GridView {width:parent.width;height:Math.min(contentHeight,root.height>=780?320:200);clip:true;cellWidth:width/Math.max(1,Math.floor(width/155));cellHeight:40;reuseItems:true
                                        model:root.page===5?(root.taxonomyData[root.keys[root.taxGroup]]||[]):[]
                                        delegate:Action {required property var modelData;required property int index
                                            id:tagOption;width:GridView.view.cellWidth-7;height:35;onClicked:root.modifyTag(index)
                                            Accessible.role:Accessible.CheckBox;Accessible.name:modelData.value;Accessible.checked:modelData.enabled
                                            Rectangle {x:10;anchors.verticalCenter:parent.verticalCenter;width:16;height:16
                                                color:tagOption.modelData.enabled?root.yellow:"transparent"
                                                border.color:tagOption.modelData.enabled?"#191b19":root.dim
                                                Glyph {anchors.centerIn:parent;width:13;ink:"#191b19";weight:2.5;symbol:"check";visible:tagOption.modelData.enabled}
                                            }
                                            Label {x:35;height:parent.height;width:parent.width-42;text:tagOption.modelData.value;color:tagOption.modelData.enabled?root.ink:root.dim}
                                        }
                                        Basic.ScrollBar.vertical:Basic.ScrollBar{width:6}
                                    }
                                }
                            }
                        }
                        SettingsGroup {visible:settingsNav.current===7;heading:"关于猫猫游戏库";marker:"08  /  ABOUT"
                            Notice {width:parent.width;softwareOnly:true}
                        }
                    }
                    Column {visible:root.page===6;spacing:12;width:parent.width
                        SectionPane {heading:"导入游戏";symbol:"batch";marker:"01  /  IMPORT"
                            Label {width:parent.width;wrapMode:Text.Wrap;text:"新增时填写名称和编号。可粘贴原文并点「本地识别」，或填写网址后点「读取网站」。遇到验证点「手动验证」，完成后自动回填。图片链接每行一条，第一张作封面。"}
                            Label {width:parent.width;wrapMode:Text.Wrap;text:"粘贴表格后，点左侧游戏，在右侧补齐资料。切换条目会暂存修改，核对后点「确认入库」。";color:root.dim}
                            Row {spacing:8
                                Command {stacked:true;symbol:"plus";title:"新增游戏";onClicked:root.navigate(1)}
                                Command {stacked:true;symbol:"batch";title:"批量添加";onClicked:root.navigate(2)}
                            }
                        }
                        SectionPane {heading:"修改资料";symbol:"edit";marker:"02  /  EDIT"
                            Label {width:parent.width;wrapMode:Text.Wrap;text:"单击选择，双击打开编辑页。图片可以拖到封面区。公开评价会随卡片包分享，管理员备注仅自己可见。保存修改后重新导出。"}
                            Command {symbol:"library";title:"打开游戏库";onClicked:root.navigate(0)}
                        }
                        SectionPane {heading:"填写 DeepSeek API";symbol:"ai";marker:"03  /  DEEPSEEK"
                            Label {width:parent.width;wrapMode:Text.Wrap;text:"在设置中核对接口地址和模型，填写自己的 API Key，保存后测试连接。只使用本地识别可以留空。"}
                            Command {symbol:"settings";title:"AI 接口设置";onClicked:root.openApiSettings()}
                        }
                    }
                }
            }
        }
    }

    function editorSelected(){
        let d=catalog.single()
        if(d.id)enterEditor(d)
    }
    readonly property string inputWarning:catalog.busy?"":page===1?editor.error:
        page===2?(checkingBatch?batchMessage:(rowEditor&&rowEditor.error?"第 "+(expandedRow+1)+" 条 · "+rowEditor.error:"")):""
    readonly property string displayStatus:{
        if(inputWarning)return inputWarning
        if(catalog.busy)return catalog.status
        const recent=currentNotice?"   ·   "+catalog.status:""
        if(page===2&&batchSize)return "本批 "+batchSize+" 部待入库"+recent
        if(page===1&&editor.touched)return (editor.uid?"当前修改未保存":"当前草稿未入库")+recent
        if(!currentNotice&&page===2)return batchMessage||"粘贴表格或添加一条草稿"
        if(!currentNotice&&page===1)return editor.uid?"正在编辑游戏":"新增草稿自动保存在本机"
        return catalog.status
    }
    StatusTip {
        id:feedback;z:20
        blocked:root.pop>0||shareWindow.active||catalog.busy
        clearance:root.page===1||root.page===2||(!root.page&&catalog.selected>0)?135:58
    }
    Rectangle {anchors.bottom:parent.bottom;width:parent.width;height:39;color:root.sheet
        Rectangle {x:18;y:15;width:9;height:9;color:catalog.busy?root.yellow:root.inputWarning?"#db5a46":"#42bc89"}
        Label {x:36;height:39;width:parent.width-(catalog.batchActive?340:238);text:root.displayStatus;color:root.dim; font.pixelSize:13}
        Row {anchors.right:parent.right;spacing:4
            Action {text:"停止补全";visible:catalog.batchActive;onClicked:catalog.cancelSuggestions()}
            Action {flat:true;size:12;text:"复制状态";onClicked:catalog.copy(root.displayStatus)}
            Action {flat:true;size:12;text:"导出目录 ↗";onClicked:catalog.showDir()}
        }
    }
    Rectangle {
        visible:root.pop>0;anchors.fill:parent;color:Qt.rgba(.071,.082,.09,.533*popIn.opacity)
        MouseArea {anchors.fill:parent;onClicked:if(root.pop!==21)popIn.leave()}
        Rectangle {
            width:550;height:dialogBody.height+49;color:root.sheet;anchors.centerIn:parent
            transform:Arrival {id:popIn;epoch:root.pop;shown:root.pop>0;dialog:true;onDeparted:root.dismissDialog()}
            enabled:!popIn.leaving
            opacity:popIn.opacity
            MouseArea {anchors.fill:parent}
            Rectangle {width:parent.width;height:4;color:root.yellow}
            Column {id:dialogBody;x:22;y:24;spacing:12;width:parent.width-44
                Title {text:["","筛选条件","排列顺序","添加标签","修改来源","移入回收记录","放弃未保存的修改？","导出完成","","清除 API Key？","导出加密卡片包","恢复最近删除的作品？","批量 AI 补全","写评价","浏览方式","恢复默认分类","批量采纳建议","选择分类标签","从本批移除这条草稿？","全部清空本批草稿？","粘贴表格 · 追加到本批","正在导出卡片包","导出未完成"][root.pop]}
                Column {visible:root.pop===20;width:parent.width;spacing:10
                    Label {width:parent.width;text:"已保留现有 "+root.batchSize+" 条草稿，确认后将新记录加到列表末尾。";color:root.dim}
                    Basic.ScrollView {width:parent.width;height:175;clip:true;contentWidth:availableWidth
                        Basic.ScrollBar.horizontal.policy:Basic.ScrollBar.AlwaysOff
                        Area {id:extraTable;placeholderText:"在此粘贴表格，支持四列和 14 列格式"
                            onTextChanged:{root.pasteIssue="";root.appendPreview="";if(root.pop===20)previewPaste.restart()}}
                    }
                    Timer {id:previewPaste;interval:160;onTriggered:if(root.pop===20)root.inspectPaste()}
                    Label {visible:!!text;width:parent.width;maximumLineCount:3;wrapMode:Text.Wrap
                        text:root.pasteIssue||root.appendPreview;color:root.pasteIssue?(root.dark?"#ff9586":"#982234"):root.ink}
                }
                Column {visible:root.pop===12;spacing:10
                    Group {options:["已选 "+catalog.selected,"缺少简介","有官网缺简介","全部作品"];unit:123;current:root.aiScope;onPick:n=>root.aiScope=n}
                    Label {width:495;wrapMode:Text.Wrap;text:"按库内顺序处理，跳过已有待审建议。将向所设接口发送名称和简介，可能产生费用。"}
                    Field {id:aiLimit;width:354;placeholderText:"限制本次处理部数，留空处理全部所选";validator:IntValidator{bottom:1;top:99999}}
                    Group {options:["逐条审核","直接采纳"];current:root.autoApply?1:0;unit:160;onPick:n=>root.autoApply=!!n}
                    Label {visible:root.autoApply;text:"将更新标签、别名和评分，保留原有简介。";color:root.dim}
                }
                Column {visible:root.pop===10;width:parent.width;spacing:12
                    Label {width:parent.width;wrapMode:Text.Wrap;text:"Windows 和安卓均可导入 .mmcards。请设置 4–128 个字符的口令，并将口令单独告知接收者。"}
                    Row {width:parent.width;spacing:6
                        Label {text:"卡片口令";width:66;height:38}
                        Field {id:packPassword;width:parent.width-240;maximumLength:128;echoMode:root.revealPass?TextInput.Normal:TextInput.Password;placeholderText:"至少 4 个字符"}
                        Action {text:root.revealPass?"隐藏":"显示";width:60;height:38;onClicked:root.revealPass=!root.revealPass}
                        Action {text:"清空";width:96;height:38;onClicked:{packPassword.clear();root.revealPass=false}}
                    }
                    Label {visible:exportQuality.visible;text:"封面画质";font.bold:true}
                    Group {id:exportQuality;options:["沿用设置画质","精简 · 仅缩略图"];unit:Math.floor(parent.width/2);current:root.compactExport?1:0;onPick:n=>root.compactExport=n===1}
                    Label {visible:root.compactExport;width:parent.width;wrapMode:Text.Wrap;color:root.dim;text:"完整保留文字资料，本地封面放大时清晰度会降低。"}
                    Label {text:"保存位置";font.bold:true}
                    Row {spacing:8;width:parent.width
                        Field {id:exportPath;width:parent.width-folderButton.width-parent.spacing;font.pixelSize:13
                            color:activeFocus?root.ink:"transparent"
                            Label {visible:!exportPath.activeFocus;anchors.fill:parent;anchors.leftMargin:10;anchors.rightMargin:8
                                text:exportPath.text;elide:Text.ElideMiddle;font.pixelSize:13}
                            placeholderText:"选择文件夹，或输入完整路径";Accessible.name:"卡片包保存位置"
                            onAccepted:root.beginExport()
                        }
                        Command {id:folderButton;symbol:"source";title:"选择文件夹";onClicked:{
                            exportPath.text=catalog.chooseExportFolder(exportPath.text.trim())
                            exportPath.cursorPosition=0;dialogBody.forceActiveFocus()
                        }}
                    }
                    Label {width:parent.width;wrapMode:Text.Wrap;text:"卡片包含游戏资料、公告、声明和已设置的分享入口。文件名自动附上日期，同一天再次导出会替换同名文件。";color:root.dim}
                }
                Column {visible:root.pop===21;width:parent.width;spacing:12
                    Row {width:parent.width
                        Label {width:parent.width-80;text:catalog.exportStage;height:30;font.bold:true}
                        Label {width:80;height:30;text:catalog.exportPercent+"%";horizontalAlignment:Text.AlignRight;font.pixelSize:21;font.bold:true}
                    }
                    Rectangle {width:parent.width;height:12;color:root.hover;border.color:root.line
                        Rectangle {x:1;y:1;height:parent.height-2;color:root.yellow
                            width:(parent.width-2)*catalog.exportPercent/100
                        }
                    }
                    Label {text:".mmcards   ·   "+exportPath.text;width:parent.width;elide:Text.ElideMiddle;color:root.dim}
                    Label {text:"可以最小化窗口，完成后可直接打开保存目录。";color:root.dim}
                }
                Column {visible:root.pop===7||root.pop===22;width:parent.width;spacing:8
                    Label {text:root.pop===7?catalog.exportFolder:exportPath.text;width:parent.width;wrapMode:Text.Wrap;maximumLineCount:3;color:root.dim}
                    Label {visible:root.pop===22;text:catalog.status;width:parent.width;wrapMode:Text.Wrap;maximumLineCount:7;color:root.dark?"#ffad96":"#a53324"}
                }
                Column {visible:root.pop===1||root.pop===17;spacing:9
                    Group {visible:root.pop===1;options:["不限平台","PC","安卓","双端"];unit:125;current:root.filterPlatform;onPick:n=>root.filterPlatform=n}
                    Group {visible:root.pop===1;options:["不限来源",...catalog.sources];unit:Math.floor(500/(1+catalog.sources.length));current:root.filterSource;onPick:n=>root.filterSource=n}
                    Label {visible:root.pop===17;text:root.categories[root.filterGroup];font.bold:true}
                    Group {visible:root.pop===1;options:root.categories.map((s,i)=>s+(root.pendingCriteria[i]?" · 1":""));unit:125;current:root.filterGroup;onPick:n=>{root.filterGroup=n;filterSearch.clear();categoryList.positionViewAtBeginning()}}
                    Row {spacing:8
                        Field {id:filterSearch;width:384;placeholderText:"搜索"+root.categories[root.filterGroup]}
                        Action {text:"全部清空";onClicked:{if(root.pop===17){root.selectedTags=[];return}root.filterPlatform=root.filterSource=0;root.pendingCriteria=["","","",""];filterSearch.clear()}}
                    }
                    GridView {id:categoryList;width:502;height:Math.min(230,root.height-410);clip:true;cellWidth:125;cellHeight:36
                        model:{
                            let key=root.keys[root.filterGroup]
                            let items=root.pop===1?(catalog.choices[key]||[]):root.pop===17?Array.from(new Set((catalog.settings.taxonomy[key]||[]).filter(o=>o.enabled).map(o=>o.value).concat(root.selectedTags))):[]
                            return items.filter(s=>s.toLowerCase().includes(filterSearch.text.toLowerCase()))
                        }
                        delegate:Action {required property string modelData;text:modelData;size:12;width:120;height:32;selected:root.pop===17?root.selectedTags.includes(modelData):root.pendingCriteria[root.filterGroup]===modelData
                            onClicked:{if(root.pop===17){root.selectedTags=selected?root.selectedTags.filter(t=>t!==modelData):root.selectedTags.concat([modelData]);return}let a=root.pendingCriteria.slice();a[root.filterGroup]=selected?"":modelData;root.pendingCriteria=a}}
                        Basic.ScrollBar.vertical:Basic.ScrollBar{width:6}
                    }
                    Label {width:500;text:root.pop===17?root.selectedTags.join("、"):root.pendingCriteria.filter(Boolean).join("  /  ")||"每类可选一项，再次点击取消";color:root.dim}
                }
                Column {visible:root.pop===13;spacing:9
                    GameTitle {height:27;original:root.reviewName;font.bold:true;width:500}
                    Row {spacing:8
                        Field {id:score;placeholderText:"评分 0–10，留空清除";width:210}
                        Action {text:"★ 加入推荐";selected:root.recommend;onClicked:root.recommend=!root.recommend}
                    }
                    Flickable {width:500;height:150;clip:true;contentHeight:reviewText.height
                        Area {id:reviewText;placeholderText:"公开评价，观众可见";width:490;height:Math.max(150,contentHeight+26)}
                        Basic.ScrollBar.vertical:Basic.ScrollBar{width:6}
                    }
                    Label {visible:score.text.trim()!==""&&!(Number(score.text)>=0&&Number(score.text)<=10);text:"评分应介于 0 和 10 之间";color:"#c44b43"}
                }
                Column {visible:root.pop===14
                    Repeater {model:[0,10,20,30,50,100]
                        Action {required property int modelData;width:506;text:modelData?"每页 "+modelData+" 部":"连续滚动";selected:root.limit===modelData
                            onClicked:{root.limit=modelData;catalog.remember("pageSize",modelData);root.pop=0;root.apply()}}
                    }
                }
                Column {visible:root.pop===3;width:parent.width;spacing:8
                    Label {text:"从管理员启用的分类中多选，只追加，不移除已有标签。";color:root.dim}
                    Repeater {id:tagFields;model:root.categories
                        Action {required property string modelData;required property int index
                            property string values:""
                            width:parent.width;text:modelData+"    "+(values||"选择标签");alignLeft:true
                            onClicked:root.openTags(index,-1,true)
                        }
                    }
                    Field {id:bulkExtras;width:parent.width;placeholderText:"额外标签 · 可用顿号分隔"}
                }
                Group {visible:root.pop===4;options:catalog.sources;current:root.bulkSource;unit:150;onPick:n=>root.bulkSource=n}
                Label {width:parent.width;wrapMode:Text.Wrap;visible:!!text;text:root.pop===19?"将清空粘贴的原文、左侧 "+root.batchSize+" 条草稿和本批暂存的修改。已入库的游戏和单独新增的草稿不受影响。":root.pop===18?("#"+(root.batchList[root.removalIndex]?.legacyId||"待填写")+"   "+(root.batchList[root.removalIndex]?.name||"未命名游戏")+"\n只移除本批草稿，已入库的游戏不受影响。"):root.pop===15?"自定义分类将恢复默认，作品已有标签不变。":root.pop===16?"仅采纳选中作品的待审建议，保留原始简介。":root.pop===5?"将删除选中的 "+catalog.selected+" 部作品。":root.pop===7?catalog.lastExport:""}
                Row {visible:root.pop!==21;spacing:8;anchors.horizontalCenter:parent.horizontalCenter
                    Command {visible:root.pop===7&&!!catalog.pendingFolder;symbol:"copy";title:"复制文件";onClicked:catalog.copyExportFiles()}
                    Command {visible:root.pop===22;symbol:"copy";title:"复制错误";onClicked:catalog.copy(catalog.status)}
                    Action {id:dialogConfirm;text:root.pop===6&&root.targetPage===root.homeTarget?"放弃修改并返回首页":root.pop===22?"返回导出设置":root.pop===10?"开始导出":root.pop===19?"确认清空":root.pop===20?"追加到本批":root.pop===18?"移除草稿":root.pop===7?"打开目录":root.pop===13?"保存评价":"确认";enabled:(root.pop!==10||(!!exportPath.text.trim()&&packPassword.text.length>=4))&&(root.pop!==20||!!extraTable.text.trim()&&!root.pasteIssue)&&(root.pop!==12||((root.aiScope>0||catalog.selected>0)&&(!aiLimit.text||aiLimit.acceptableInput)))&&(root.pop!==13||!score.text.trim()||(Number(score.text)>=0&&Number(score.text)<=10));selected:true;visible:root.pop!==2&&root.pop!==14
                        onClicked:{
                            if(root.pop===10){root.beginExport();return}
                            if(root.pop===22){root.pop=10;return}
                            if(root.pop===20){root.appendSheet();return}
                            let p=root.pop;root.pop=0
                            if(p===19)root.clearBatch()
                            if(p===1)root.applyFilter()
                            if(p===17)root.finishTags()
                            if(p===18)root.confirmRemoval()
                            if(p===13)catalog.saveReview(root.reviewId,score.text.trim(),reviewText.text,root.recommend)
                            if(p===15){root.taxonomyEdited=false;catalog.post("taxonomy/reset",{})}
                            if(p===16)catalog.bulk("accept",{})
                            if(p===3){
                                let fields={}
                                for(let i=0;i<root.keys.length;i++){
                                    let values=editor.split(tagFields.itemAt(i).values)
                                    if(values.length)fields[root.keys[i]]=values
                                }
                                let extras=editor.split(bulkExtras.text)
                                if(extras.length)fields.extraTags=extras
                                if(Object.keys(fields).length)catalog.bulk("add-tags",fields)
                            }
                            if(p===4)catalog.bulk("set-source",{source:catalog.sourceIds[root.bulkSource]})
                            if(p===5)catalog.bulk("delete",{})
                            if(p===6){
                                editor.touched=false
                                if(root.targetPage<0){
                                    root.returningHome=root.targetPage===root.homeTarget
                                    root.closing=true;root.close()
                                }else root.navigate(root.targetPage)
                            }
                            if(p===7)catalog.showDir()
                            if(p===9)catalog.post("settings",{clearKey:true})
                            if(p===11)catalog.post("restore",{})
                            if(p===12)catalog.suggestMany(root.autoApply,Number(aiLimit.text)||0,root.aiScope)
                        }
                    }
                    Action {text:root.pop===7||root.pop===22?"关闭":"取消";flat:true;onClicked:if(root.pop!==21)popIn.leave()}
                }
            }
        }
    }
    ResizeFrame {host:root}
    Timer {
        running:qaMode&&typeof testExportDir!=="undefined"&&typeof designProbe!=="undefined";repeat:true;interval:100
        property int step:0
        property int lastValue:0
        property int ticks:0
        property double lastTick:0
        property real maxGap:0
        property bool captured:false
        // Small card exports can finish between two timer ticks.
        property int progress:running?catalog.exportPercent:0
        property bool sawProgress:false
        onProgressChanged:{
            if(step<11||!running)return
            if(progress<lastValue){Qt.exit(225);return}
            lastValue=progress
            if(progress>0&&progress<100)sawProgress=true
        }
        property int layoutStep:0
        function checkExportLayout(){
            if(root.pop!==10||!packPassword.visible||!exportQuality.visible||
               exportQuality.width>dialogBody.width||dialogBody.height+49>root.height){
                Qt.exit(230);return
            }
            if(layoutStep===0){
                designProbe.shot(root,62)
                root.width=880;root.height=600;root.dark=true
                designProbe.send(exportQuality.children[1])
                return
            }
            if(!root.compactExport){Qt.exit(232);return}
            designProbe.shot(root,66)
            designProbe.send(exportQuality.children[0])
            if(root.compactExport){Qt.exit(233);return}
            console.log("PASS card export layout and both qualities")
            Qt.quit()
        }
        onTriggered:{
            if(!catalog.ready)return
            if(step>=4&&Qt.application.arguments.includes("--export-layout")){
                checkExportLayout();++layoutStep;return
            }
            if(step===0){
                root.navigate(2);designProbe.send(exportCommand)
            }else if(step===4){
                if(root.pop!==10){Qt.exit(229);return}
                designProbe.shot(root,62)
                packPassword.text="demo-500"
                exportPath.text="invalid-relative-dir"
                designProbe.send(dialogConfirm)
            }else if(step===8){
                if(root.pop!==22||catalog.busy){console.log(root.pop,catalog.status);Qt.exit(222);return}
                designProbe.shot(root,63);designProbe.send(dialogConfirm)
            }else if(step===11){
                if(root.pop!==10||exportPath.text!=="invalid-relative-dir"){Qt.exit(223);return}
                exportPath.text=testExportDir
                designProbe.send(dialogConfirm)
                root.dismissDialog()
                if(root.pop!==21){Qt.exit(224);return}
            }else if(step>=12){
                if(root.pop===21){
                    ++ticks
                    const now=Date.now()
                    if(lastTick)maxGap=Math.max(maxGap,now-lastTick)
                    lastTick=now
                    if(catalog.exportPercent<lastValue){Qt.exit(225);return}
                    lastValue=catalog.exportPercent
                    if(lastValue>53&&!captured){designProbe.shot(root,64);captured=true}
                }else if(root.pop===7){
                    if(!sawProgress||catalog.exportPercent!==100||!catalog.exportFolder.endsWith("卡片包 测试")){Qt.exit(226);return}
                    if(step<15){step++;return}
                    designProbe.shot(root,65);root.dismissDialog();root.openExport()
                    if(exportPath.text!==catalog.exportFolder){Qt.exit(227);return}
                    console.log("PASS export UI folder, error, retry, progress and completion, timer ticks",ticks,"max interval ms",maxGap);Qt.quit()
                }else {console.log(root.pop,catalog.status);Qt.exit(228);return}
            }
            ++step
        }
    }
    Timer {
        running:qaMode&&typeof testExportDir==="undefined"&&typeof designProbe!=="undefined";repeat:true;interval:400
        property int step:0
        property real savedY:0
        property int sectionIndex:0
        property int sidebarWaits:0
        property var savedEditor:null
        function shot(n){if(!designProbe.shot(root,n))Qt.exit(91)}
        onTriggered:{
            if(!catalog.ready||catalog.busy)return
            if(Qt.application.arguments.includes("--return-tour")){
                if(step===0){shot(31);root.width=root.minimumWidth;root.edit(0)}
                if(step===1){
                    shot(32);editor.dirty();designProbe.send(leaveManager)
                    if(root.pop!==6||root.returningHome||root.targetPage!==root.homeTarget){Qt.exit(151);return}
                    root.dismissDialog()
                }
                if(step===2){
                    if(!editor.touched||!root.visible||root.pop){Qt.exit(152);return}
                    root.close()
                    if(root.pop!==6||root.targetPage!==-1){Qt.exit(153);return}
                    root.dismissDialog();designProbe.send(leaveManager)
                }
                if(step===3){if(root.pop!==6){Qt.exit(154);return};designProbe.send(dialogConfirm)}
                if(step>3)Qt.exit(157)
                ++step;return
            }
            if(Qt.application.arguments.includes("--sidebar-tour")){
                const first=navItems.itemAt(0).tab, target=navItems.itemAt(5).tab
                if(step===0){
                    if(!first.selected||first.growth!==1){Qt.exit(137);return}
                    root.navigate(5)
                    if(!target.selected||target.edge||target.phase){Qt.exit(138);return}
                }
                if(step===1){
                    // A busy render loop may deliver the probe before the last frame.
                    if((first.animating||target.animating)&&sidebarWaits++<3)return
                    if(first.animating||target.animating||target.growth!==1||target.edge!==1||target.phase!==1||first.growth){
                        console.log("sidebar incomplete",target.phase,target.growth,target.edge,first.growth,sidebarWaits)
                        Qt.exit(139);return
                    }
                    if(!designProbe.shot(root,67)){Qt.exit(140);return}
                    root.navigate(0);root.navigate(5);root.navigate(0)
                    root.motionMode=2
                    if(first.edge!==1||first.growth!==1||target.growth||first.stripeMotion){Qt.exit(141);return}
                    root.motionMode=0;root.lite=true;root.navigate(5)
                    if(target.edge!==1||!target.selected||target.stripeMotion){Qt.exit(142);return}
                    console.log("PASS sidebar entry, rapid reselection, motion off and low load");Qt.quit()
                }
                ++step;return
            }
            if(step===0){
                if(Qt.application.arguments.includes("--settings-tour")&&(root.lite||root.motionMode!==0)){Qt.exit(215);return}
                root.lite=false;root.motionMode=0;root.enterEditor({id:"G0001",legacyId:"46",name:"星海航线",source:"S1",platform:"both",genres:["SLG"],summary:"第一段\n\n第二段",note:"管理员测试",rating:8.5})
                if(!titleIn.running){Qt.exit(92);return}
            }
            if(Qt.application.arguments.includes("--ribbon-tour")){
                if(step===1){if(dirtyNotice.dirty){Qt.exit(228);return};editor.dirty()}
                if(step===2){
                    if(!dirtyNotice.dirty||dirtyNotice.reveal!==1){Qt.exit(229);return}
                    shot(97);root.navigate(5)
                    if(root.pop!==6||root.page!==1){Qt.exit(230);return}
                    root.pop=0;editor.touched=false
                }
                if(step===3){
                    if(dirtyNotice.visible){Qt.exit(231);return}
                    console.log("PASS unsaved notice, navigation guard and removal");Qt.quit()
                }
                step++;return
            }
            if(step===1){shot(1);if(editor.value().summary!=="第一段\n\n第二段"||editor.value().platform!=="both"){Qt.exit(93);return}
                editor.dirty();root.navigate(5);if(root.pop!==6||root.page!==1){Qt.exit(94);return}
                root.pop=0;editor.touched=false;root.navigate(5)}
            if(step===2&&Qt.application.arguments.includes("--settings-tour")){
                if(!settingsNav.visible||tools.contentY!==0||settingsBody.height<=0||settingsNav.current!==sectionIndex){Qt.exit(213);return}
                shot(70+sectionIndex)
                if(++sectionIndex===settingsNav.count){console.log("PASS settings categories, scrolling and layout");Qt.quit();return}
                tools.contentY=Math.max(0,tools.contentHeight-tools.height)
                designProbe.send(settingsNav.itemAt(sectionIndex),0)
                return
            }
            if(step===2){shot(2);designProbe.send(motionChoice,0)}
            if(step===3){if(!motionChoice.expanded){Qt.exit(95);return};designProbe.send(motionChoice.itemAt(2),0)}
            if(step===4){if(root.motionMode!==2){Qt.exit(96);return};root.dark=true;root.width=1000;root.height=650;root.scrollSettings(apiPanel)}
            if(step===5){root.scrollSettings(apiPanel);shot(3);root.navigate(1);if(titleIn.running){Qt.exit(97);return}}
            if(step===6){shot(4);root.lite=true;root.motionMode=1;root.navigate(5);if(titleIn.time!==85){Qt.exit(98);return}}
            if(step===7){
                shot(5);root.navigate(6)
                if(!catalog.importPrompt().includes('"genres"')){Qt.exit(99);return}
                console.log("PASS editor, settings, draft guard, full, off and lite transitions")
            }
            if(step===8){
                shot(6);root.dark=false;root.width=1420;root.height=900;root.navigate(2)
                batch.text="编号\t名称\t类型\t备注\n98765\t星海航线\tSLG\t测试备注\n81009\t春日回声\tRPG\t双端"
                root.readBatch()
            }
            if(step===9){shot(7);designProbe.send(batchView.itemAtIndex(0).toggle,0)}
            if(step===10){
                if(!root.rowEditor||root.rowEditor.value().name!=="星海航线"){Qt.exit(101);return}
                shot(8);designProbe.send(root.rowEditor.platformMenu,0)
            }
            if(step===11){
                if(!root.rowEditor.platformMenu.expanded){Qt.exit(102);return}
                designProbe.send(root.rowEditor.platformMenu.itemAt(2),0)
                root.rowEditor.inputs[4].text="第一段\n\n第二段"
                root.rowEditor.inputs[8].text="https://example.com/a.webp\nhttps://example.com/b.webp"
                root.rowEditor.inputs[6].text="公开测试"
                root.rowEditor.inputs[2].text="8.5";root.rowEditor.recommend=true
                root.rowEditor.inputs[3].text="晨星";root.rowEditor.tagBoxes[1].values="2D"
                root.rowEditor.imagePath=testImage;root.rowEditor.dirty()
                root.rowEditor.promptOpen=true
                root.expandRow(1)
            }
            if(step===12){
                if(root.rowEditor.value().name!=="春日回声"||root.rowEditor.imagePath||root.rowEditor.value().summary){Qt.exit(103);return}
                root.rowEditor.imagePath=testImage;root.rowEditor.inputs[4].text="冲突保留"
                root.rowEditor.inputs[2].text="12";root.submitBatch()
                if(!root.batchMessage.includes("评分")){Qt.exit(104);return}
                root.rowEditor.inputs[2].text="";root.navigate(6)
                let encoded=root.batchState()
                root.batchList=[];root.batchSize=0
                if(!root.restoreBatch(encoded)){Qt.exit(108);return}
                root.navigate(2)
                root.expandRow(0)
            }
            if(step===13){
                const data=root.rowEditor.value()
                if(data.summary!=="第一段\n\n第二段"||data.platform!=="android"||data.previewUrls.length!==1||!root.rowEditor.imagePath){console.log(JSON.stringify(data));Qt.exit(105);return}
                root.width=1000;root.height=650;root.dark=true
            }
            if(step===14){
                shot(9);root.rowEditor.promptOpen=true
                root.rowEditor.viewport.contentY=root.rowEditor.viewport.contentHeight-root.rowEditor.viewport.height
            }
            if(step===15){
                shot(14);root.submitBatch()
            }
            if(step===16){
                if(root.batchSize!==1||root.batchList[0].summary!=="冲突保留"||root.batchList[0].imagePath!==testImage){console.log(catalog.status,root.batchSize);Qt.exit(106);return}
                root.navigate(0);search.text="#98765";root.apply()
                let d=catalog.get(0)
                if(!d.cover.thumb||d.previewUrls.length!==1||!d.recommended||d.publicReview!=="公开测试"||d.platform!=="android"||d.rating!==8.5||d.styles[0]!=="2D"||d.aliases[0]!=="晨星"||d.summary!=="第一段\n\n第二段"||d.note!=="测试备注"){console.log(JSON.stringify(d));Qt.exit(107);return}
                console.log("PASS batch detail, switch, validation, local cover, links, review, tags, conflict retention")
                root.navigate(2);root.clearBatch()
                let rows=["编号\t名称\t类型\t备注"]
                for(let n=0;n<500;n++)rows.push((90000+n)+"\t测试 "+n+"\tACT\t")
                batch.text=rows.join("\n");root.readBatch();root.expandRow(499)
            }
            if(step===17){
                if(!root.rowEditor||root.rowEditor.value().legacyId!=="90499"){Qt.exit(109);return}
                root.rowEditor.inputs[4].text="保留末项";root.expandRow(0)
            }
            if(step===18){
                if(root.rowEditor.value().legacyId!=="90000"||root.rowEditor.value().summary){Qt.exit(110);return}
                root.removeBatchRow();root.pop=0;root.confirmRemoval();root.addBatchRow()
            }
            if(step===19){
                if(!root.rowEditor||root.rowEditor.value().name||root.batchSize!==500||root.batchList[498].summary!=="保留末项"){Qt.exit(111);return}
                root.rowEditor.inputs[0].text="新条目";root.expandRow(-1)
                if(root.batchList[499].name!=="新条目"){Qt.exit(112);return}
                console.log("PASS 500 rows, restore, first/last, remove and add")
                root.width=1420;root.height=900;root.dark=false;root.navigate(1)
                editor.setData({name:"星海航线",legacyId:"99801",summary:"The voyage begins.\n\n海へ。\n출발합니다."})
                editor.focusLinks()
            }
            if(step===20){
                catalog.simulateWebDrop();catalog.simulateWebDrop()
                const d=editor.value()
                if(d.remoteCover!=="https://img.example.org/a.webp?size=12&ver=5"||d.previewUrls.length!==1||d.previewUrls[0]!=="https://img.example.org/b"||editor.imagePath){console.log("drop failed",d.remoteCover,d.previewUrls);Qt.exit(113);return}
                if(!editor.foreignText){Qt.exit(114);return}
                editor.translating=17;editor.translationResult(16,"旧结果","")
                if(editor.value().summaryZh){Qt.exit(115);return}
                editor.translationResult(17,"旅程开始了。\n\n去海边。\n出发了。","")
                if(!editor.value().useTranslated||!editor.value().summary.startsWith("The voyage")){Qt.exit(116);return}
            }
            if(step===21){
                shot(15);editor.showTranslation()
            }
            if(step===22){
                shot(17);editor.focusLinks();designProbe.send(editor.tagBoxes[0],0)
                if(!root.invalidTag({genres:["__not_a_tag__"]})){Qt.exit(124);return}
                if(root.pop!==17||!categoryList.count){console.log("tag menu",root.pop,categoryList.count);Qt.exit(117);return}
                filterSearch.text="SLG"
            }
            if(step===23){designProbe.send(categoryList.itemAtIndex(0),0)}
            if(step===24){
                shot(16);root.pop=0;root.finishTags()
                if(!editor.value().genres.includes("SLG")){Qt.exit(118);return}
                editor.inputs[4].text="Changed"
                if(editor.value().useTranslated){Qt.exit(119);return}
                root.navigate(2)
                root.openTags(0,0);root.selectedTags=["SLG"];root.pop=0;root.finishTags()
                if(root.batchList[0].genres[0]!=="SLG"){Qt.exit(120);return}
                root.openTags(1,-1,true);root.selectedTags=["2D"];root.finishTags()
                if(root.pop!==3||tagFields.itemAt(1).values!=="2D"){Qt.exit(121);return}
                root.pop=0
                console.log("PASS browser HTML drop, deduplication, translation guard and tag pickers")
                catalog.batch([{name:"Lost",legacyId:"99801",imagePath:testImage+".gone"},{name:"Online",legacyId:"99802",imagePath:"https://example.org/a.jpg",previewUrls:["https://example.org/b.jpg"]}],false)
            }
            if(step===25){
                if(root.batchSize!==1||root.batchList[0].name!=="Lost"||!root.batchList[0].reason.includes("不存在")){console.log(catalog.status,root.batchSize);Qt.exit(122);return}
                root.navigate(0);search.text="#99802";root.apply()
                if(catalog.get(0).remoteCover!=="https://example.org/a.jpg"||catalog.get(0).previewUrls.length!==1){Qt.exit(123);return}
                console.log("PASS stale local file retained, online-only sibling committed")
                root.width=1420;root.height=900;root.dark=false;root.lite=false;root.motionMode=0
                root.navigate(1);editor.drafts=[{}];editor.activeDraft=0;editor.setData({})
            }
            if(step===26){
                shot(26)
                if(editor.showActions){console.log("empty form has actions");Qt.exit(124);return}
                designProbe.send(editor.inputs[0],-120)
            }
            if(step===27){
                if(editor.viewport.contentY<=0){Qt.exit(125);return}
                editor.inputs[0].text="滚轮测试";editor.showTranslation()
            }
            if(step===28){
                if(!editor.showActions){Qt.exit(126);return}
                savedY=editor.viewport.contentY;designProbe.send(editor.inputs[4],120)
            }
            if(step===29){
                if(editor.viewport.contentY>=savedY){console.log("summary wheel",savedY,editor.viewport.contentY);Qt.exit(127);return}
                console.log("PASS blank editor, wheel over name and summary")
                root.navigate(4)
            }
            if(step===30){
                shot(30);root.navigate(2);root.clearBatch()
                let entries=["编号\t名称\t类型\t备注"]
                for(let k=0;k<80;k++)entries.push((99700+k)+"\t测试作品 "+(k+1)+"\tSLG\t")
                batch.text=entries.join("\n");root.readBatch();root.expandRow(0)
            }
            if(step===31){
                savedEditor=root.rowEditor;designProbe.dragBar(savedEditor.rail,true)
            }
            if(step===32){
                if(!savedEditor.viewport.atYEnd){console.log("editor end",savedEditor.viewport.contentY,savedEditor.viewport.contentHeight,savedEditor.viewport.height);Qt.exit(128);return}
                savedY=savedEditor.viewport.contentY;root.expandRow(1)
            }
            if(step===33){
                if(root.rowEditor!==savedEditor||!savedEditor.viewport.atYBeginning||savedY<=0){Qt.exit(129);return}
                designProbe.dragBar(savedEditor.rail,false);designProbe.dragBar(queueBar,true)
            }
            if(step===34){
                if(!batchView.atYEnd||!savedEditor.viewport.atYBeginning||root.expandedRow!==1){console.log("queue",batchView.contentY,batchView.contentHeight,savedEditor.viewport.contentY);Qt.exit(130);return}
                console.log("PASS independent rail drags, same editor, top on switch")
                root.navigate(0);search.clear();root.limit=30;root.apply();root.turn(root.pages-1)
            }
            if(step===35){
                if(catalog.pageNo<1||catalog.pageNo+1!==root.pages){Qt.exit(131);return}
                root.turn(0)
                if(catalog.pageNo!==0){Qt.exit(132);return}
                console.log("PASS first and last page")
                root.navigate(1);editor.translationPane.expanded=true;editor.inputs[4].text="长简介测试\n".repeat(90)
            }
            if(step===36){editor.showTranslation()}
            if(step===37){
                let area=editor.inputs[4]
                designProbe.send(area,0);area.contentItem.contentY=0
                savedY=editor.viewport.contentY;designProbe.send(area,-120)
            }
            if(step===38){
                let area=editor.inputs[4]
                if(!area.editing||area.contentItem.contentY<=0||Math.abs(editor.viewport.contentY-savedY)>1){
                    console.log("focused",area.editing,area.contentItem.contentY,savedY,editor.viewport.contentY);Qt.exit(133);return
                }
                area.contentItem.contentY=0;designProbe.send(area,120)
            }
            if(step===39){
                if(editor.viewport.contentY>=savedY){Qt.exit(134);return}
                console.log("PASS focused long text and wheel handoff")
                editor.setData({name:"星海航线",legacyId:"81008",genres:["SLG"],summary:"保留原文",extraTags:["已有"]})
                if(editor.importsPane.expanded||editor.translationPane.expanded){Qt.exit(135);return}
                designProbe.send(editor.importsPane,0)
            }
            if(step===40){
                if(!editor.importsPane.expanded){Qt.exit(136);return}
                editor.inputs[15].text="#3D #官中 #PC #动态 #无码 #露出 #道具 #开放世界 #女主人公"
                editor.recognize()
                let d=editor.value()
                console.log("tag test",JSON.stringify([d.genres,d.styles,d.features,d.themes,d.extraTags]))
                if(!d.genres.includes("SLG")||!d.genres.includes("开放世界")||!d.styles.includes("动态CG")||!d.styles.includes("3D")||
                   !d.features.includes("官方中文")||!d.themes.includes("露出")||d.extraTags.join("、")!=="已有、PC、无码、道具、女主人公"||
                   d.name!=="星海航线"||d.summary!=="保留原文"){Qt.exit(137);return}
                editor.focusLinks()
            }
            if(step===41){
                shot(41);root.navigate(2);root.expandRow(0);batchView.positionViewAtBeginning()
            }
            if(step===42){
                designProbe.rightClick(batchView.itemAtIndex(1).toggle)
                if(root.pop!==18||root.removalIndex!==1||root.expandedRow!==0){Qt.exit(138);return}
            }
            if(step===43){
                shot(43);root.pop=0;root.confirmRemoval()
                if(root.batchSize!==79||String(root.batchList[1].legacyId)!=="99702"||root.rowEditor.value().legacyId!=="99700"){Qt.exit(139);return}
                root.rowEditor.beginDrop(catalog.localUrl(testImage))
                let token=root.rowEditor.pendingDrop;root.expandRow(1)
                root.rowEditor.finishDrop(token,testImage,"")
                if(catalog.busy||root.rowEditor.imagePath){Qt.exit(140);return}
                console.log("PASS right click remove and stale drop")
            }
            if(step===44){
                if(root.rowEditor.imagePath){Qt.exit(141);return}
                for(let i=0;i<8;i++)catalog.simulateDrop()
                if(catalog.busy||!root.rowEditor.pendingDrop){Qt.exit(142);return}
            }
            if(step===45){
                if(root.rowEditor.pendingDrop)return
                if(root.rowEditor.imagePath!==testImage){console.log("drop failed",root.rowEditor.coverNote);Qt.exit(143);return}
                console.log("PASS repeated background drops")
                root.width=1100;root.height=750
            }
            if(step===46)designProbe.corner(root,-190,-130)
            if(step===47){
                console.log("resize",root.width,root.height);shot(47)
                if(Math.abs(root.width-910)>2||Math.abs(root.height-620)>2){Qt.exit(144);return}
                console.log("PASS window resize");root.width=1420;root.height=900
                designProbe.send(pasteBatch,0)
            }
            if(step===48){
                if(root.pop!==20){Qt.exit(146);return}
                extraTable.text="编号\t名称\t类型\t备注\n99097\t追加草稿\tSLG\t核对"
                designProbe.send(dialogConfirm,0)
            }
            if(step===49){
                if(root.batchSize!==80||root.rowEditor.value().legacyId!=="99097"||root.batchList[1].imagePath!==testImage){Qt.exit(147);return}
                shot(49);designProbe.send(clearAll,0)
            }
            if(step===50){
                if(root.pop!==19){Qt.exit(148);return}
                shot(50);root.dismissDialog()
                if(root.batchSize!==80){Qt.exit(149);return}
                root.expandRow(-1)
                const persisted=root.batchState()
                if(!persisted||catalog.read("batchRows","")!==persisted||catalog.read("batch","")!==batch.text){Qt.exit(162);return}
                root.batchList=[];root.batchSize=0;root.batchEdited=false;root.setBatchText("")
                if(!root.loadBatch()||root.batchSize!==80||root.batchList[1].imagePath!==testImage){Qt.exit(163);return}
                console.log("PASS 80 edited drafts restored from isolated INI")
            }
            if(step===51)designProbe.send(clearTable,0)
            if(step===52){
                if(root.pop!==19){Qt.exit(150);return}
                designProbe.send(dialogConfirm,0)
            }
            if(step===53){
                if(root.hasBatch||root.batchState()||root.rowEditor||autoSplit.running||draftSave.running||root.allowDuplicates||root.allowNumbers){Qt.exit(151);return}
                root.navigate(0);root.recoveryChecked=false;root.navigate(2)
                if(root.hasBatch||catalog.read("batchRows","")||catalog.read("batch","")){Qt.exit(153);return}
            }
            if(step===54){
                shot(53)
                batch.text="编号\t名称\t类型\t备注\n99098\t确认入库后清空\tSLG\t"
                root.readBatch();root.submitBatch()
            }
            if(step===55){
                if(root.hasBatch||root.batchState()||!catalog.sameNumber("99098","S1")){Qt.exit(152);return}
                console.log("PASS persistent paste, append, cancel, both clear controls and empty queue after save")
                batch.text="编号\t名称\t类型\t备注\n99096\t同批先入库\tSLG\t\n99096\t同批后核对\tACT\t"
                root.readBatch()
                if(!root.batchConflict.includes("表内同号")){Qt.exit(158);return}
                designProbe.send(locateButton,0)
                if(root.expandedRow!==1){Qt.exit(160);return}
                root.submitBatch()
            }
            if(step===56){
                if(root.batchSize!==1||root.batchList[0].name!=="同批后核对"||!root.batchConflict.includes("同批先入库")){Qt.exit(159);return}
                if(root.expandedRow!==0||root.rowEditor.inputs[1].text!=="99096"){Qt.exit(161);return}
                shot(54)
                root.rowEditor.inputs[1].text="Qa99095";root.flushRow()
                if(root.batchConflict||root.batchList[0].reason||hintText.reason||root.batchList[0].legacyId!=="Qa99095"){
                    console.log("edit after skip",root.batchConflict,root.batchList[0].reason,hintText.reason,root.batchList[0].legacyId);Qt.exit(164);return
                }
                root.submitBatch()
            }
            if(step===57){
                if(root.hasBatch||!catalog.sameNumber("qa99095","S1").includes("同批后核对")||!catalog.sameNumber("99096","S1").includes("同批先入库")){Qt.exit(165);return}
                console.log("PASS same-batch conflict refreshed after partial import")
                root.navigate(0);search.text="#qA99095";root.apply()
                if(catalog.matches!==1||catalog.get(0).name!=="同批后核对"){Qt.exit(168);return}
                console.log("PASS mixed case serial search")
                root.navigate(2)
                batch.text="11221\t未填类型\t\t仅管理员";root.readBatch()
                if(root.batchList[0].note!=="仅管理员"||root.batchList[0].genres.length){Qt.exit(187);return}
                root.pasteSheet(batch.text)
            }
            if(step===58){
                if(root.pop!==20||!root.pasteIssue||dialogConfirm.enabled||root.batchSize!==1){Qt.exit(188);return}
                extraTable.text+="\n11221\t未填类型\t\t有新备注\n11222\t第二款\tRPG\t"
            }
            if(step===59){
                if(!root.appendPreview.includes("可追加 2 条")||!root.appendPreview.includes("跳过重复 1 条")){Qt.exit(189);return}
                shot(57);designProbe.send(dialogConfirm,0)
            }
            if(step===60){
                if(root.batchSize!==3||root.batchList[1].note!=="有新备注"||!root.batchConflict){Qt.exit(190);return}
                console.log("PASS empty type stays private, duplicate preview and changed notes retained")
                root.rowEditor.inputs[15].text="11223\t从原文追加"
                root.rowEditor.recognize()
                if(root.pop!==20||extraTable.text!==root.rowEditor.inputs[15].text){Qt.exit(191);return}
            }
            if(step===61){
                root.dismissDialog()
                if(root.batchSize!==3||root.rowEditor.inputs[15].text!=="11223\t从原文追加"){Qt.exit(192);return}
                console.log("PASS local transfer from row editor and cancel")
                root.navigate(1)
                editor.drafts=[{name:"名称不同的草稿",legacyId:"99096",source:"S1"}]
                editor.activeDraft=0;editor.setData(editor.drafts[0]);editor.save(false)
                if(!editor.conflict.includes("同来源同号")||!editor.conflict.includes("同批先入库")||catalog.busy){Qt.exit(193);return}
            }
            if(step===62){
                shot(58)
                editor.conflict=""
                if(catalog.conflicts([{name:"本地来源测试",legacyId:"99096",source:"S2"}])){Qt.exit(194);return}
                if(!catalog.conflicts([{name:"组内 A",legacyId:"A094"},{name:"组内 B",legacyId:"a094"}]).includes("同来源同号")){Qt.exit(195);return}
                editor.drafts.push({name:"没有冲突的草稿",legacyId:"99092",source:"S1"})
                editor.saveGroup()
                if(!editor.conflict.includes("99096")){Qt.exit(196);return}
                editor.submit(false)
            }
            if(step===63){
                if(editor.drafts.length!==1||editor.value().legacyId!=="99096"||!catalog.sameNumber("99092","S1")){Qt.exit(197);return}
                editor.inputs[1].text="99093";editor.save(false)
            }
            if(step===64){
                if(!catalog.sameNumber("99093","S1").includes("名称不同的草稿")){Qt.exit(198);return}
                search.text="#99093";root.apply()
                const entry=catalog.get(0)
                if(catalog.conflicts([entry],entry.id)){Qt.exit(199);return}
                entry.legacyId="99096"
                if(!catalog.conflicts([entry],entry.id).includes("同来源同号")){Qt.exit(200);return}
                console.log("PASS single draft and edit number checks, cross source, skip and retry group")
                root.navigate(1)
                editor.drafts=[{name:"有效记录",legacyId:"99088",rating:"0"},{name:"评分异常",legacyId:"99089",rating:"11"}]
                editor.activeDraft=0;editor.setData(editor.drafts[0]);editor.saveGroup()
                if(editor.activeDraft!==1||!editor.error.includes("评分")||catalog.busy){Qt.exit(201);return}
            }
            if(step===65){
                if(!editor.inputs[2].activeFocus){Qt.exit(202);return}
                editor.inputs[2].text="10";editor.inputs[5].text="https:///"
                editor.saveGroup()
                if(!editor.error.includes("网址")||!editor.inputs[5].activeFocus||catalog.busy){Qt.exit(203);return}
                if(!root.displayStatus.includes("草稿 2")||!root.displayStatus.includes("网址")){Qt.exit(207);return}
            }
            if(step===66){
                shot(59)
                if(!editor.inputs[5].visible||catalog.sameNumber("99088","S1")){Qt.exit(204);return}
                editor.inputs[5].text="";editor.inputs[9].text="链接 | "
                editor.save(false)
                if(!editor.error.includes("其他链接")||catalog.busy){Qt.exit(205);return}
                root.navigate(2)
                root.expandRow(1)
            }
            if(step===67){
                root.rowEditor.inputs[2].text="-1";root.submitBatch()
                if(root.expandedRow!==1||!root.rowEditor.inputs[2].activeFocus||!batchMessage.includes("评分")||catalog.busy){Qt.exit(206);return}
                if(!root.displayStatus.includes("第 2 条")){Qt.exit(208);return}
                root.expandRow(0)
                if(root.inputWarning||root.checkingBatch){Qt.exit(209);return}
                console.log("PASS field validation for group, single and batch")
                root.clearBatch()
                const lines=[]
                for(let i=0;i<500;i++)lines.push("A"+(1000+i)+"\t"+(i%10===0?"星海":"航线")+" "+i+"\tACT\t")
                batch.text=lines.join("\n");root.readBatch()
                root.expandRow(0);root.rowEditor.inputs[4].text="第一条简介"
                queueFind.forceActiveFocus();queueFind.text="#a1499";designProbe.key(root,Qt.Key_Return)
                if(root.expandedRow!==499||root.batchSize!==500||root.batchList[0].summary!=="第一条简介"){Qt.exit(210);return}
            }
            if(step===68){
                if(!batchView.itemAtIndex(499)||!queueFind.activeFocus){Qt.exit(211);return}
                queueFind.text="星海";designProbe.key(root,Qt.Key_Up)
                if(root.expandedRow!==490||finder.matches.length!==50){Qt.exit(212);return}
                designProbe.key(root,Qt.Key_Down)
                if(root.expandedRow!==0||root.rowEditor.inputs[4].text!=="第一条简介"){Qt.exit(213);return}
                queueFind.text="无此名称";finder.move(1)
                if(root.expandedRow!==0||finder.matches.length){Qt.exit(214);return}
                queueFind.text="星海"
            }
            if(step===69){
                designProbe.send(nextFound)
            }
            if(step===70){
                shot(60)
                if(root.expandedRow!==10||root.batchSize!==500){Qt.exit(215);return}
                if(!root.displayStatus.includes("500 部待入库")){Qt.exit(217);return}
                designProbe.send(prevFound)
                if(root.expandedRow!==0){Qt.exit(218);return}
                designProbe.send(clearFind)
                if(queueFind.text){Qt.exit(219);return}
                root.width=880;root.height=600;root.dark=true
                queueFind.text="#a1499"
            }
            if(step===71){
                designProbe.send(nextFound)
                if(root.expandedRow!==499){Qt.exit(220);return}
            }
            if(step===72){
                shot(61)
                const last=batchView.itemAtIndex(499)
                if(!last||last.meta.truncated||!last.meta.text.includes("ACT")||root.displayStatus.includes("已保存")){console.log("small queue field",last?.meta.text,last?.meta.truncated,root.displayStatus);Qt.exit(221);return}
                root.clearBatch()
                if(queueFind.text||root.hasBatch){Qt.exit(216);return}
                console.log("PASS find 500 drafts exact, wrap, miss and preserve edits");Qt.quit()
            }
            step++
        }
    }
    Timer {
        running:qaMode&&stressMode;repeat:true;interval:55
        property int step:0
        property double start:0
        property int worst:0
        property var delays:[]
        onTriggered:{
            if(!catalog.ready||catalog.busy)return
            if(Qt.application.arguments.includes("--sort-speed")){
                if(step>0){
                    const top=grid.itemAtIndex(0)
                    if(!top||top.gameId!==catalog.get(0).id||top.caption!==catalog.get(0).name||top.marked!==catalog.picked(top.gameId)){Qt.exit(169);return}
                }else catalog.toggle(0)
                const ascending=step%2===0
                const before=Date.now()
                catalog.filter("",0,ascending?5:7,"","",["","","",""],0)
                const elapsed=Date.now()-before
                if(!step)console.log("first name sort ms",elapsed,"first two",catalog.get(0).name,catalog.get(1).name)
                if(catalog.get(0).name!=="测试条目 "+(ascending?1:catalog.total)||catalog.get(1).name!=="测试条目 "+(ascending?2:catalog.total-1)){Qt.exit(167);return}
                if(step)delays.push(elapsed)
                if(catalog.matches!==catalog.total||catalog.get(0).name===catalog.get(catalog.count-1).name){Qt.exit(166);return}
                if(++step===31){
                    delays.sort((a,b)=>a-b)
                    console.log("PASS manager sort",catalog.total,"games repeated name sort ms p50 p95 max",delays[15],delays[28],delays[29])
                    Qt.quit()
                }
                return
            }
            if(Qt.application.arguments.indexOf("--batch-speed")>=0){
                if(!step){
                    root.navigate(2)
                    let items=[]
                    for(let n=0;n<500;n++)items.push({legacyId:"qa-speed-"+n,name:"Test "+n,source:"S1"})
                    root.batchList=items;root.batchSize=items.length
                }
                let t=Date.now()
                for(let n=0;n<4;n++)root.refreshConflicts()
                delays.push((Date.now()-t)/4)
                if(root.batchConflict){Qt.exit(155);return}
                if(++step===15){
                    delays.sort((a,b)=>a-b)
                    root.batchList[0].legacyId=" 81009 "
                    root.refreshConflicts()
                    if(!root.batchConflict.includes("测试条目 4")){Qt.exit(156);return}
                    root.batchList[0].source="S2"
                    root.refreshConflicts()
                    if(root.batchConflict){Qt.exit(157);return}
                    console.log("PASS batch lookup",catalog.total,"games 500 drafts ms p50 max",delays[7],delays[14])
                    Qt.quit()
                }
                return
            }
            let phase=step%6,now=Date.now()
            if(step>0){
                delays.push(now-start);worst=Math.max(worst,now-start)
                if(phase===1||phase===2||phase===5){
                    let first=grid.itemAtIndex(0)
                    if(!grid.visible||!first||!first.visible||!first.caption||first.marked!==(phase===1)){console.log("bad delegate",step);Qt.exit(65);return}
                }
            }
            if(step===360){
                delays.sort((a,b)=>a-b)
                console.log("PASS stress",step,"timer p50 p95 max",delays[180],delays[342],worst)
                Qt.quit();return
            }
            start=now
            if(phase===0){catalog.selectMatches();if(catalog.selected!==catalog.total){Qt.exit(66);return}}
            if(phase===1)catalog.select(0)
            if(phase===2)root.navigate(1)
            if(phase===3)root.navigate(3)
            if(phase===4)root.navigate(0)
            if(phase===5&&step%60===5)console.log("cycle",step,"grid objects",grid.contentItem.children.length)
            let elapsed=Date.now()-start
            if(step<6||elapsed>50)console.log("action-ms",step,elapsed)
            step++
        }
    }
    Timer {
        running:qaMode&&typeof pointerProbe!=="undefined";repeat:true;interval:450
        property int step:0
        property real startY:0
        onTriggered:{
            if(!catalog.ready)return
            if(step===0){root.navigate(2);root.restoreOldSheet()}
            if(step===1){
                startY=batchScroll.contentItem.contentY
                console.log("batch height",batchScroll.contentItem.contentHeight,batchScroll.height,startY)
                pointerProbe.capture(root,true)
                pointerProbe.send(batchScroll,startY>0?120:-120)
            }
            if(step===2){
                let y=batchScroll.contentItem.contentY
                console.log("wheel",startY,y,"outer",tools.contentY)
                if(y===startY||tools.contentY!==0){Qt.exit(84);return}
                pointerProbe.send(batchScroll,startY>0?-120:120)
            }
            if(step===3){
                console.log("back",batchScroll.contentItem.contentY,root.batchSize)
                if(Math.abs(batchScroll.contentItem.contentY-startY)>1||root.batchSize!==10){Qt.exit(85);return}
                console.log("PASS input wheel")
                root.width=1000;root.height=650;root.dark=true
            }
            if(step===4){
                pointerProbe.capture(root,true)
                for(let k=0;k<5;k++)pointerProbe.send(batchScroll,-120)
            }
            if(step===5){
                if(!batchScroll.contentItem.atYEnd||tools.contentY!==0){Qt.exit(86);return}
                for(let k=0;k<5;k++)pointerProbe.send(batchScroll,120)
            }
            if(step===6){
                if(!batchScroll.contentItem.atYBeginning||tools.contentY!==0){Qt.exit(87);return}
                root.navigate(0)
            }
            if(step===7)pointerProbe.send(adminSort,0)
            if(step===8){
                if(!adminSort.expanded){Qt.exit(88);return}
                pointerProbe.send(adminSort.itemAt(3),0)
            }
            if(step===9){
                if(adminSort.expanded||root.sort!==3){Qt.exit(89);return}
                console.log("PASS small wheel and admin sort");Qt.quit()
            }
            step++
        }
    }
    Timer {
        running:qaMode&&!Qt.application.arguments.includes("--test-share")&&!stressMode&&typeof pointerProbe==="undefined"&&typeof designProbe==="undefined";repeat:true;interval:110
        property real phase:0
        property int total:0
        property int misses:0
        property double last:0
        property int worst:0
        property var ticks:[]
        onTriggered:{
            if(!catalog.ready||catalog.busy)return
            if(phase===0){total=catalog.total;console.log("ready",total,catalog.missing);if(!total){Qt.exit(11);return}}
            if(phase===1){
                if(sheetFixture){
                    root.navigate(2)
                    if(root.batchSize||batch.text||!root.oldSheet){Qt.exit(145);return}
                    root.restoreOldSheet()
                    let items=root.batchList
                    if(items.length!==10||items[0].legacyId!=="81001"||items[9].legacyId!=="81010"||
                       items[3].genres[0]!=="ACT"||items[7].genres[0]!=="qaextra"||items[8].platform!=="both"||
                       !items[9].note.includes("Fixture-End")||items.some(d=>d.summary||d.website)){Qt.exit(62);return}
                    console.log("PASS table",root.batchMessage)
                    batch.clear();root.navigate(0)
                }
                let sample=Batch.parse("编号\t名称\n0046\tExample Title\t\tRPG ACT\t2D\t双端\t题材\t私有\t0\tNew Name\t附加\t\"段一\n\n段二\"\t示例|https://example.org\thttps://example.org/c.webp")
                let s=sample[0]
                if(sample.length!==1||s.name!=="Example Title"||s.legacyId!=="0046"||s.summary!=="段一\n\n段二"||s.rating!==0||s.genres.length!==2||s.note!=="私有"||s.links[0].title!=="示例"){Qt.exit(26);return}
                root.limit=10;root.apply()
                if(catalog.count!==10||catalog.matches!==total){Qt.exit(27);return}
                root.showInfo=true;root.pinned=false;root.turn(2)
                if(catalog.pageNo!==2||root.inspectData.id!==catalog.get(0).id){Qt.exit(28);return}
                root.pinned=true;let fixed=root.inspectData.id;root.turn(3)
                if(root.inspectData.id!==fixed||fixed===catalog.get(0).id){Qt.exit(170);return}
                root.pinned=false;root.showInfo=false
                root.openFilter();root.pendingCriteria=[catalog.choices.genres[0],"","",""];root.applyFilter()
                if(!catalog.matches||!catalog.get(0).genres.includes(root.criteria[0])){Qt.exit(29);return}
                root.pop=0;root.limit=0;root.criteria=["","","",""];root.apply()
            }
            if(phase===2){
                root.showInfo=true;root.inspect(0)
                if(root.inspectData.id!==catalog.get(0).id){Qt.exit(33);return}
                root.showInfo=false
                for(let k=1;k<=9;k++){root.sort=k;root.apply();if(catalog.count!==total){Qt.exit(34);return}}
                root.sort=0;root.apply()
            }
            if(phase===4){root.showMaximized();interval=23}
            if(phase>=5&&phase<=205){
                let t=Date.now();if(last){worst=Math.max(worst,t-last);ticks.push(t-last)}last=t
                let n=phase-5;grid.contentY=grid.originY+Math.max(0,grid.contentHeight-grid.height)*(n<=100?n/100:(200-n)/100)
            }
            if(phase===206){ticks.sort((a,b)=>a-b);console.log("scroll",worst,"p50 p95 p99",ticks[100],ticks[190],ticks[198]);interval=200;root.showNormal()}
            if(phase>=207&&phase<=210)root.mode=phase-207
            if(phase===211){root.navigate(5);if(!root.taxonomyData.genres){Qt.exit(31);return};root.modifyTag(0);root.modifyTag(0)}
            if(phase===212){root.navigate(2);batch.text="99992    QA B\n段一\n\n段二\n---\n99993    QA C";root.readBatch();if(root.batchSize!==2||root.batchList[0].summary!=="段一\n\n段二"){Qt.exit(12);return}}
            if(phase===213){root.navigate(1);editor.setData({name:"QA draft",summary:"a\nb"});editor.dirty();editor.switchDraft(1);editor.switchDraft(0);if(editor.value().name!=="QA draft"||editor.value().summary!=="a\nb"){Qt.exit(32);return}editor.removeDraft();root.openTags(0);root.pop=0;editor.setData({name:"QA A",legacyId:"99991",platform:"both",summary:"首段\n\n第二段",note:"QA private",publicReview:"QA public",remoteCover:"https://example.com/a.jpg",previewUrls:["https://example.com/b.jpg"]});catalog.simulateDrop();phase=213.5;return}
            if(phase===213.5){if(editor.pendingDrop)return;if(editor.imagePath!==testImage){Qt.exit(48);return}editor.save(false);phase=214;return}
            if(phase===214){
                if(catalog.total!==total+1){console.log(catalog.status);Qt.exit(13);return}
                search.text="#99991";root.apply()
                let d=catalog.get(0)
                if(catalog.count!==1||d.summary!=="首段\n\n第二段"||d.previewUrls.length!==1||d.platform!=="both"||!d.cover.thumb){Qt.exit(14);return}
                d.name="QA edited";editor.setData(d);editor.save(false)
            }
            if(phase===215){
                if(catalog.get(0).name!=="QA edited"){Qt.exit(15);return}
                catalog.toggle(0);catalog.bulk("add-tags",{genres:["QA Genre"],extraTags:["QA"]})
            }
            if(phase===216){if(!catalog.get(0).genres.includes("QA Genre")||!catalog.get(0).extraTags.includes("QA")){Qt.exit(16);return}catalog.batch(root.batchList,false)}
            if(phase===217){if(catalog.total!==total+3){Qt.exit(17);return}
                if(catalog.count!==1||catalog.get(0).name!=="QA edited"){console.log(catalog.status,catalog.count);Qt.exit(21);return}
                catalog.toggle(0);catalog.bulk("delete",{})}
            if(phase===218){if(catalog.total!==total+2||!catalog.discarded){Qt.exit(18);return}catalog.post("restore",{})}
            if(phase===219){if(catalog.total!==total+3||catalog.get(0).name!=="QA edited"){Qt.exit(19);return}catalog.post("settings",{viewer:{pack:"mini",onlineCovers:true}})}
            if(phase===220){if(!catalog.settings.viewer.onlineCovers||catalog.settings.viewer.pack!=="mini"){Qt.exit(20);return}root.review(catalog.get(0));root.pop=0;catalog.saveReview(root.reviewId,"0","QA review",true)}
            if(phase===221){let d=catalog.get(0);if(!d.recommended||d.rating!==0||d.publicReview!=="QA review"||d.summary!=="首段\n\n第二段"){Qt.exit(30);return}root.navigate(1)
                editor.drafts=[{name:"QA group",legacyId:"98761",imagePath:testImage},{name:"QA edited",legacyId:"98762",imagePath:testImage},{name:"QA group 2",legacyId:"98763",imagePath:testImage}]
                editor.activeDraft=0;editor.setData(editor.drafts[0]);editor.saveGroup()
                if(!editor.conflict.includes("99991")){Qt.exit(49);return}
                editor.submit(false)
            }
            if(phase===222){
                search.text="#98761";root.apply()
                if(catalog.total!==total+5||!catalog.get(0).cover.thumb||editor.drafts.length!==1||editor.value().legacyId!=="98762"){Qt.exit(50);return}
                editor.showCandidates(["https://example.com/1.jpg","https://example.com/2.jpg"])
                editor.pickCandidate(editor.candidates[0],false);editor.pickCandidate(editor.candidates[1],false)
                if(editor.value().previewUrls.length!==1){Qt.exit(51);return}
                editor.save(false);editor.submit(true)
            }
            if(phase===223){
                search.text="#98762";root.apply()
                if(catalog.total!==total+6||!catalog.get(0).cover.thumb){Qt.exit(52);return}
                console.log("PASS group, conflicts, covers");root.navigate(1);catalog.importDrafts()
            }
            if(phase===224){
                console.log("draft migration",catalog.status,editor.value().name,!!editor.imagePath,editor.drafts.length)
                if(editor.value().name!=="QA old"||editor.value().summary!=="a\nb"||!editor.imagePath){Qt.exit(53);return}
                console.log("PASS migrated draft")
                if(!sheetFixture){console.log("PASS management");Qt.quit();return}
                root.navigate(2);batch.text=catalog.recoverSheet().text;root.readBatch()
                catalog.batch(root.batchList,false)
            }
            if(phase===225){
                if(catalog.total!==total+15||root.batchList.length!==1||root.batchList[0].legacyId!=="81009"||!root.batchConflict){console.log("collision failure",catalog.total,root.batchSize,catalog.status);Qt.exit(67);return}
                console.log("PASS skip number")
                catalog.batch(root.batchList,false,true)
            }
            if(phase===226){
                root.navigate(0);search.text="#81009";root.apply()
                let d=catalog.get(catalog.count-1)
                if(catalog.total!==total+16||d.platform!=="both"||d.summary||!d.note.includes("Fixture-Both")||d.genres[0]!=="SLG"){Qt.exit(63);return}
                catalog.remember("recoveredSheet","")
                if(root.hasBatch||root.batchState()||root.loadBatch()||root.oldSheet||root.hasBatch){Qt.exit(154);return}
                console.log("PASS completed legacy sheet stays out of queue")
                console.log("PASS table save and read");root.navigate(4);console.log("PASS management");Qt.quit()
            }
            phase++
        }
    }
}
