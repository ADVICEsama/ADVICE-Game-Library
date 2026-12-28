import QtQuick
import "Batch.js" as Batch
import QtQuick.Controls.Basic as Basic

Item {
    id:form
    property bool embedded:false
    readonly property alias viewport:scroller
    readonly property alias rail:editBar
    readonly property bool compact:width<735
    readonly property bool showActions:!embedded&&(!!uid||drafts.length>1||!!imagePath||recommend||src>0||plat>0||
        inputs.some(item=>!!String(item.values===undefined?item.text:item.values).trim()))
    function roll(x,y,angle,pixels){
        if(conflict||platformPick.expanded||sourcePick.expanded)return false
        if(!root.under(scroller,x,y))return false
        // Unfocused inputs always pass through. A focused long text can scroll to its edge.
        for(let area of [summary,raw,images,note,review,links,zh,promptPreview]){
            if(area.editing&&root.under(area,x,y)&&root.glide(area.contentItem,angle,pixels))return true
        }
        return root.glide(scroller,angle,pixels)
    }

    readonly property real fullHeight:cols.height+6
    readonly property alias platformMenu:platformPick
    property bool promptOpen:false
    function draftValue(){return Object.assign(value(),{imagePath:imagePath,raw:raw.text})}
    property int translating:0
    property string translationNote:""
    property var originalTags:null
    property bool useZh:false
    property string dropNote:""
    property int pendingDrop:0
    property string coverNote:""
    readonly property alias importsPane:imports
    readonly property alias translationPane:translation
    function beginDrop(address){
        pendingDrop=catalog.takeDrop(address)
        coverNote="正在后台读取封面，可以继续填写资料"
    }
    function cancelDrop(){pendingDrop=0;coverNote=""}
    onImagePathChanged:cancelDrop()
    function finishDrop(token,path,problem){
        if(!pendingDrop||token!==pendingDrop||!visible)return
        pendingDrop=0
        if(problem||!path){coverNote=problem||"图片无法读取，请换一张重试";return}
        imagePath=path;dirty();coverNote="已选择封面，保存后生效"
    }
    readonly property bool foreignText:/[\u3040-\u30ff\uac00-\ud7af\u1100-\u11ff]/.test(summary.text)||(/[A-Za-z]{2,}/.test(summary.text)&&!(/[\u4e00-\u9fff]/.test(summary.text)))
    function translate(){
        autoZh.stop()
        if(!visible||catalog.busy||translating||!summary.text.trim())return
        if(!catalog.settings.ai.hasKey){translationNote="请先在设置里填写 DeepSeek API Key";return}
        translating=catalog.translateSummary(summary.text)
        translationNote=translating?"正在翻译，完成前请留在这一条。":"未发送翻译请求"
    }
    function translationResult(serial,text,problem){
        if(serial!==translating||!serial)return
        translating=0
        if(problem||!text){translationNote=problem||"没有收到译文，原文已保留";return}
        zh.text=text;useZh=true;translationNote="已保留原文，可校对译文或切回原文。";dirty()
    }
    function sourceChanged(){
        if(filling)return
        translating=0;autoZh.stop();useZh=false
        translationNote=zh.text?"原文已更改，当前分享原文。请核对或重新翻译。":""
        if(root.autoTranslate&&foreignText&&!zh.text)autoZh.restart()
    }
    onVisibleChanged:if(!visible){cancelDrop();translating=0;autoZh.stop();translationNote=""}
    Timer {id:autoZh;interval:1800;onTriggered:if(root.autoTranslate&&form.foreignText&&form.visible&&!zh.text)form.translate()}
    function appendPictures(links){
        if(!links.length){dropNote="没有可用的公开图片网址。请复制图片地址，或将本地文件拖到上方封面区。";return}
        let existing=urls(),combined=Array.from(new Set(existing.concat(links)))
        if(combined.length>81){dropNote="最多 1 张封面和 80 张预览图，请分批核对。";return}
        let added=combined.length-existing.length
        if(!added){dropNote="图片链接已经在列表中";return}
        images.text=combined.join("\n")
        dropNote="已追加 "+added+" 张，当前共 "+combined.length+" 张。"
    }
    function webPictures(drop){
        // Browser file promises can block while the source downloads an image.
        // Prefer the original HTML link and never request a second MIME format if it suffices.
        const html=drop.hasHtml?drop.html:""
        let links=html?catalog.imageLinks(html,[],""):[]
        if(links.length)return links
        const text=drop.hasText?drop.text:""
        links=text?catalog.imageLinks(html,[],text):[]
        return links.length||!drop.hasUrls?links:catalog.imageLinks(html,Array.from(drop.urls,u=>String(u)),"")
    }
    function showTranslation(){translation.expanded=true;Qt.callLater(positionTranslation)}
    function positionTranslation(){if(!translation.expanded)return;scroller.contentY=Math.max(0,Math.min(scroller.contentHeight-scroller.height,summary.mapToItem(cols,0,0).y-34))}
    function focusLinks(){scroller.contentY=Math.max(0,Math.min(scroller.contentHeight-scroller.height,images.mapToItem(cols,0,0).y-70))}
    property string uid:""
    property string imagePath:""
    property string originalThumb:""
    property var pending:null
    property var candidates:[]
    property var previews:({})
    function showCandidates(list){
        candidates=Array.from(new Set(list.map(c=>typeof c==="string"?c:c.url).filter(Boolean)))
        previews={}
    }
    function pickCandidate(url,cover){
        let a=urls().filter(v=>v!==url)
        if(cover){cancelDrop();a.unshift(url);imagePath=previews[url]}
        else a.push(url)
        images.text=a.join("\n");dirty()
    }
    property bool continueAdding:false
    function closePicker(){
        for(let picker of [sourcePick,platformPick]){
            if(picker.expanded){picker.dismiss();return true}
        }
        return false
    }
    function focusField(field,msg){
        error=msg
        scroller.contentY=Math.max(0,Math.min(scroller.contentHeight-scroller.height,field.mapToItem(cols,0,0).y-42))
        field.forceActiveFocus()
    }
    property var drafts:[{}]
    property int activeDraft:0
    property bool draftReady:false
    function readDrafts(){
        if(draftReady)return
        try{
            let saved=JSON.parse(catalog.read("workspace43","null"))
            if(saved&&Array.isArray(saved.items)&&saved.items.length){
                drafts=saved.items;activeDraft=Math.max(0,Math.min(drafts.length-1,Number(saved.index)||0))
            }else drafts=[JSON.parse(catalog.read("draft","{}"))||{}]
        }catch(e){drafts=[{}];activeDraft=0}
        draftReady=true
    }
    function persistDrafts(){
        catalog.remember("workspace43",JSON.stringify({items:drafts,index:activeDraft}))
    }
    function switchDraft(index){
        if(uid||index<0||index>drafts.length)return
        store();saveDraft.stop()
        if(index===drafts.length)drafts=drafts.concat([{}])
        activeDraft=index;setData(drafts[index]);persistDrafts()
    }
    function removeDraft(){
        saveDraft.stop()
        let list=drafts.slice();list.splice(activeDraft,1)
        drafts=list.length?list:[{}];activeDraft=Math.min(activeDraft,drafts.length-1)
        setData(drafts[activeDraft]);persistDrafts()
    }
    property bool filling:false
    property bool touched:false
    property bool confirmClear:false
    property string error:""
    property int src:0
    property int plat:0
    property bool recommend:false
    readonly property var platforms:["","pc","android","both"]
    readonly property var keys:["genres","styles","features","themes","extraTags"]
    readonly property var tagBoxes:[genres,styles,features,themes,extras]
    readonly property var inputs:[name,number,rating,aliases,summary,website,review,note,images,links,genres,styles,features,themes,extras,raw]
    function split(s){return s.split(/[\n,，、]+/).map(x=>x.trim()).filter(Boolean)}
    function urls(){return images.text.trim().split(/[\s，、]+/).filter(Boolean)}
    function setData(d,keepPosition=false){
        tagHint.text="";cancelDrop();if(!keepPosition){imports.expanded=false;translation.expanded=false;promptOpen=false}
        root.stopWheel();scroller.cancelFlick();closePicker()
        filling=true;autoZh.stop();translating=0;translationNote="";dropNote="";showCandidates([]);uid=d.id||"";error="";confirmClear=false
        originalTags=d.id?d:null
        name.text=d.name||"";number.text=String(d.legacyId||"");rating.text=d.rating==null?"":String(d.rating)
        aliases.text=(d.aliases||[]).join("、")
        summary.text=d.summary||"";zh.text=d.summaryZh||"";useZh=!!(d.useTranslated&&zh.text);note.text=d.note||"";review.text=d.publicReview||""
        gameDrives.fill(d.download);recommend=!!d.recommended;website.text=d.website||"";pending=d.aiPending||null
        let path=d.imagePath||"",pictures=[d.remoteCover,...(d.previewUrls||[])].filter(Boolean)
        if(/^https?:\/\//i.test(path)){if(!d.remoteCover)pictures.unshift(path);else pictures.push(path);path=""}
        images.text=Array.from(new Set(pictures)).join("\n")
        links.text=(d.links||[]).map(x=>(x.title||x.t||"")+" | "+(x.url||x.u||"")).join("\n")
        plat=Math.max(0,platforms.indexOf(d.platform||""));src=Math.max(0,catalog.sourceIds.indexOf(d.source||"S1"))
        for(let i=0;i<4;i++)tagBoxes[i].values=(d[keys[i]]||[]).join("、")
        extras.text=(d.extraTags||[]).join("、")
        originalThumb=d.cover&&d.cover.thumb?String(baseUrl)+d.cover.thumb:"";imagePath=path
        raw.text=d.raw||"";if(!keepPosition)scroller.contentY=0;filling=false;touched=false
    }
    function value(){
        let list=urls(),d={id:uid,name:name.text.trim(),legacyId:number.text.trim(),rating:rating.text.trim(),
            aliases:split(aliases.text),source:catalog.sourceIds[src]||"S1",platform:platforms[plat],
            summary:summary.text,summaryZh:zh.text,useTranslated:useZh&&!!zh.text.trim(),note:note.text,publicReview:review.text,recommended:recommend,website:website.text.trim(),
            download:gameDrives.value(),remoteCover:list.shift()||"",previewUrls:list,links:[]}
        for(let i=0;i<4;i++)d[keys[i]]=split(tagBoxes[i].values)
        d.extraTags=split(extras.text)
        for(let line of links.text.split("\n")){
            if(!line.trim())continue
            let v=line.split("|"),u=v.pop().trim()
            d.links.push({url:u,title:v.join("|").trim()})
        }
        return d
    }
    function store(){
        if(!uid&&touched&&draftReady){
            drafts[activeDraft]=draftValue()
            persistDrafts()
        }
    }
    function start(d){
        store()
        if(!d){
            if(draftReady&&!uid&&form.visible===false){name.forceActiveFocus();return}
            readDrafts();d=drafts[activeDraft]
        }
        setData(d);name.forceActiveFocus()
    }
    function dirty(){if(!filling){root.currentNotice=false;touched=true;confirmClear=false;error="";if(embedded)root.batchChanged();else saveDraft.restart()}}
    Timer {id:saveDraft;interval:550;onTriggered:form.store()}
    property string conflict:""
    property bool wholeGroup:false
    function submit(allow){
        conflict=""
        if(wholeGroup)catalog.saveDrafts(drafts,allow)
        else catalog.commit(value(),imagePath,allow)
    }
    function showIssue(problem,prefix=""){
        const target=({name:name,number:number,rating:rating,website:website,images:images,links:links})[problem.field]
        if(target===website)imports.expanded=true
        root.stopWheel();scroller.cancelFlick()
        focusField(target,prefix+problem.message)
    }
    function saveGroup(){
        if(pendingDrop){error="请等待封面读取完成，或取消读取后保存";return}
        if(translating){error="请等待翻译完成或取消翻译";return}
        store();wholeGroup=true;error=""
        for(let i=0;i<drafts.length;i++){
            let d=drafts[i],problem=Batch.issue(d),tagError=root.invalidTag(d)
            if(problem||tagError){
                if(i!==activeDraft)switchDraft(i)
                const prefix="草稿 "+(i+1)+" · "
                if(problem)showIssue(problem,prefix)
                else error=prefix+tagError
                return
            }
        }
        conflict=catalog.conflicts(drafts)
        if(!conflict)submit(false)
    }
    function save(again){
        if(pendingDrop){error="封面仍在读取，可等待完成或取消读取后保存";return}
        if(translating){error="请等待翻译完成或取消翻译";return}
        let d=value(),problem=Batch.issue(d)
        if(problem){showIssue(problem);return}
        error=root.invalidTag(d,originalTags)
        if(error)return
        continueAdding=again;store();wholeGroup=false
        conflict=catalog.conflicts([d],uid)
        if(!conflict)submit(false)
    }
    function applyFields(d,more){
        let current=value()
        for(let key of keys)if(d[key]?.length)current[key]=Array.from(new Set(current[key].concat(d[key])))
        for(let key of ["name","legacyId","website","summary","rating","platform","aliases"]){
            if(d[key]!=null&&d[key]!==""&&(!current[key]||!current[key].length))current[key]=d[key]
        }
        let pics=[...urls(),d.remoteCover,...(d.previewUrls||[]),...more].filter(Boolean)
        pics=pics.filter((s,i)=>pics.indexOf(s)===i);current.remoteCover=pics.shift()||"";current.previewUrls=pics
        let imported=!summary.text&&!!current.summary
        let old=originalThumb,priorTags=originalTags;setData(Object.assign(current,{raw:raw.text,imagePath:imagePath,aiPending:pending}),true);originalThumb=old;originalTags=priorTags;dirty();if(imported)sourceChanged()
    }
    function mergeExplicit(parts){
        if(!parts.count)return
        for(let i=0;i<keys.length;i++){
            let incoming=parts[keys[i]]
            if(!incoming?.length)continue
            let box=tagBoxes[i],old=i===4?extras.text:box.values
            let merged=Array.from(new Set(split(old).concat(incoming))).join("、")
            if(i===4)extras.text=merged;else box.values=merged
        }
        tagHint.text="已识别 "+parts.count+" 个标签，其中 "+(parts.extraTags||[]).length+" 个归入额外标签"
    }
    function recognize(){
        let tags=catalog.splitHashtags(raw.text)
        if(Batch.sheet(raw.text)||!tags.body.trim()){parse();return}
        catalog.post("ai/parse-games",{text:raw.text})
    }
    function parse(){
        if(Batch.sheet(raw.text)){
            if(embedded)root.requestPaste(raw.text)
            else if(uid)error="这是批量表格。请先保存当前作品，再到「批量添加」粘贴表格。"
            else root.pasteSheet(raw.text)
            return
        }
        let tags=catalog.splitHashtags(raw.text)
        mergeExplicit(tags)
        if(!tags.body.trim())return
        let lines=tags.body.replace(/\r/g,"").split("\n"),d={},body=[],pics=[]
        const fields={"名称":"name","游戏名":"name","游戏名称":"name","标题":"name","编号":"legacyId","游戏编号":"legacyId","别名":"aliases","玩法":"genres","画面":"styles","特性":"features","题材":"themes","标签":"extraTags","评分":"rating","网址":"website","平台":"platform"}
        let started=false
        for(let l of lines){
            let m=l.match(/^\s*([^:：]{1,8})[:：]\s*(.*)$/),z=l.replace(/^\s*(封面图?|图片|预览图?)[:：]\s*/,"").trim()
            if(/^https?:\/\/\S+$/i.test(z)&&(/\.(webp|jpe?g|gif|png|bmp)([?#]|$)/i.test(z)||z!==l.trim())){pics.push(z);continue}
            if(m&&fields[m[1]]){
                let key=fields[m[1]]
                d[key]=key==="platform"?(/双端|PC.*安卓/i.test(m[2])?"both":/安卓|android/i.test(m[2])?"android":"pc"):keys.includes(key)||key==="aliases"?split(m[2]):m[2]
            }else if(m&&["简介","游戏简介","游戏介绍","介绍"].includes(m[1])){started=true;if(m[2])body.push(m[2])}
            else if(!started&&!d.name&&!name.text&&l.trim()&&l.length<90){d.name=l.trim()}
            else body.push(l)
        }
        d.summary=body.join("\n").replace(/^\n+|\n+$/g,"")
        applyFields(d,pics)
    }
    Connections {
        target:catalog
        function onDroppedCover(token,path,problem){form.finishDrop(token,path,problem)}
        function onTranslated(serial,text,problem){form.translationResult(serial,text,problem)}
        function onCandidateReady(url,path){
            if(form.visible&&form.candidates.includes(url))form.previews=Object.assign({},form.previews,{[url]:path})
        }
        function onCoverReady(result){
            if(!form.visible)return
            if(result.localImage){form.cancelDrop();form.imagePath=result.localImage;form.dirty()}
            else if(result.covers)form.showCandidates(result.covers)
        }
        function onReviewed(){if(form.visible){form.touched=false;root.page=root.section===3?3:0}}
        function onClassicDrafts(items){
            if(form.embedded)return
            if(items.length===1&&!items[0].legacyId&&items[0].raw&&Batch.sheet(items[0].raw)&&items[0].name.startsWith("编号\t")){
                root.pasteSheet(items[0].raw);return
            }
            form.store();saveDraft.stop()
            let list=form.drafts.slice()
            if(list.length===1&&!Object.keys(list[0]).length)list=[]
            form.activeDraft=list.length;form.drafts=list.concat(items)
            form.setData(form.drafts[form.activeDraft]);form.persistDrafts()
        }
        function onDraftsDone(skipped){
            if(form.embedded)return
            saveDraft.stop();form.drafts=skipped.length?Array.from(skipped,d=>Object.assign({},d)):[{}];form.activeDraft=0
            form.setData(form.drafts[0]);form.persistDrafts();catalog.remember("draft","{}")
            if(!skipped.length)root.page=0
            else form.error="未保存的草稿已保留 · "+skipped[0].reason
        }
        function onAccepted(){
            if(form.embedded)return
            if(!form.uid){form.removeDraft();catalog.remember("draft","{}")}
            form.touched=false;saveDraft.stop()
            if(form.continueAdding)name.forceActiveFocus();else root.page=root.section===3?3:0
        }
        function onExtracted(result){
            if(!form.visible)return
            if(result.localImage&&!imagePath&&!originalThumb){imagePath=result.localImage;form.dirty()}
            if(result.fields){
                form.applyFields(result.fields,(result.covers||[]).map(c=>typeof c==="string"?c:c.url))
                form.showCandidates(result.covers||[])
            }
            else if(result.games&&result.games.length===1)form.applyFields(result.games[0],[])
            else form.error="识别出多部作品，请使用批量添加"
        }
    }
    component TagPick:Action {
        required property int groupIndex
        property string values:""
        width:parent.width;height:40;alignLeft:true;size:13
        Accessible.name:root.categories[groupIndex]+" "+(values||"选择标签")
        Label {x:12;height:parent.height;width:parent.width-44;font.pixelSize:13;text:parent.Accessible.name}
        onValuesChanged:form.dirty()
        onClicked:root.openTags(groupIndex)
        Glyph {symbol:"down";width:15;anchors.right:parent.right;anchors.rightMargin:10;anchors.verticalCenter:parent.verticalCenter}
    }
    component Field:Basic.TextField {
        renderType:Text.QtRendering
        implicitHeight:40;rightPadding:9;color:root.ink;font.pixelSize:14;placeholderTextColor:root.dim
        background:Rectangle {color:root.input;border.color:parent.activeFocus?root.ink:root.line}
        leftPadding:10;selectByMouse:true;onTextChanged:form.dirty()
    }
    component Area:Basic.ScrollView {
        id:area
        readonly property bool editing:input.activeFocus
        property alias text:input.text
        property alias readOnly:input.readOnly
        property alias placeholderText:input.placeholderText
        property int linesHeight:86
        width:parent.width;height:form.embedded?linesHeight:Math.min(214,Math.max(linesHeight,input.contentHeight+24))
        contentWidth:availableWidth;clip:true
        background:Rectangle {color:root.input;border.color:input.activeFocus?root.ink:root.line}
        Basic.ScrollBar.horizontal.policy:Basic.ScrollBar.AlwaysOff
        Basic.ScrollBar.vertical:Basic.ScrollBar {
            parent:area;z:2;anchors.right:parent.right;anchors.top:parent.top;anchors.bottom:parent.bottom
            width:11;interactive:true;visible:area.contentItem.contentHeight>area.height;policy:Basic.ScrollBar.AlwaysOn
            contentItem:Rectangle {implicitWidth:6;color:parent.pressed?root.ink:root.dim;opacity:.62}
        }
        Component.onCompleted:contentItem.boundsBehavior=Flickable.StopAtBounds
        Basic.TextArea {
            id:input;renderType:Text.QtRendering;width:area.availableWidth;wrapMode:TextEdit.Wrap;selectByMouse:true;color:root.ink
            font.pixelSize:14;placeholderTextColor:root.dim;rightPadding:17;padding:11;background:null
            onTextChanged:if(!readOnly)form.dirty()
        }
    }
    component Caption:Label {height:21;font.bold:true;font.pixelSize:13}
    transform:Arrival {id:editorIn;shown:form.visible;epoch:form.activeDraft;distance:7;durationMs:240}
    opacity:.84+editorIn.progress*.16
    Flickable {
        id:scroller;width:parent.width;height:parent.height-(form.showActions?82:0);clip:true;pixelAligned:true;contentHeight:cols.height+14
        boundsBehavior:Flickable.StopAtBounds
        Basic.ScrollBar.vertical:Basic.ScrollBar {
            id:editBar;width:12;minimumSize:.07;interactive:true;visible:size<1;policy:Basic.ScrollBar.AlwaysOn
            background:Rectangle {color:root.hover;opacity:.45}
            contentItem:Rectangle {implicitWidth:8;color:parent.pressed?root.ink:root.dim;opacity:parent.hovered||parent.pressed?1:.68}
        }
        Grid {
            id:cols;width:parent.width-16;spacing:12;columns:form.compact?1:2
            Column {
                id:left;width:form.compact?cols.width:Math.floor((cols.width-12)*.56);spacing:12
                Flow {width:parent.width;spacing:7;visible:!form.uid&&!form.embedded
                    Action {text:"‹";enabled:form.activeDraft>0;onClicked:form.switchDraft(form.activeDraft-1)}
                    Label {height:38;text:"草稿 "+(form.activeDraft+1)+" / "+form.drafts.length;font.bold:true}
                    Action {text:"›";enabled:form.activeDraft+1<form.drafts.length;onClicked:form.switchDraft(form.activeDraft+1)}
                    Command {symbol:"plus";title:"添加草稿";onClicked:form.switchDraft(form.drafts.length)}
                    Action {text:"迁移旧草稿";flat:true;size:12;onClicked:catalog.importDrafts()}
                    Action {text:"全部入库";visible:form.drafts.length>1;selected:true;onClicked:form.saveGroup()}
                }
                SectionPane {id:identity;heading:"基本信息";symbol:"library";marker:"01  /  PROFILE"
                    Row {spacing:12
                        Column {width:identity.bodyWidth-numberBlock.width-12;spacing:5
                            Caption {text:"游戏名称  *"}
                            Field {id:name;width:parent.width;placeholderText:"请输入名称"}
                        }
                        Column {id:numberBlock;width:Math.min(182,Math.round(identity.bodyWidth*.38));spacing:5
                            Caption {text:"游戏编号  *"}
                            Item {width:parent.width;height:40
                                Field {id:number;anchors.fill:parent;placeholderText:"填写编号";font.pixelSize:text?21:15;font.bold:true;leftPadding:46
                                    background:Rectangle {color:root.input;border.width:number.activeFocus?2:1;border.color:root.dark?root.yellow:"#242621"}}
                                Rectangle {x:1;y:1;width:36;height:38;color:root.yellow
                                    Label {anchors.centerIn:parent;text:"#";font.bold:true;font.pixelSize:22;color:"#181b19"}}
                            }
                        }
                    }
                    Row {spacing:12
                        Column {width:(identity.bodyWidth-12)/2;spacing:5
                            Caption {text:"来源"}
                            SortMenu {id:sourcePick;choices:catalog.sources;current:form.src;width:parent.width;height:40
                                onPicked:i=>{form.src=i;form.dirty()}}
                        }
                        Column {width:(identity.bodyWidth-12)/2;spacing:5
                            Caption {text:"支持平台"}
                            SortMenu {id:platformPick;choices:["自动识别","仅 PC","仅安卓","双端"];current:form.plat;width:parent.width;height:40
                                onPicked:i=>{form.plat=i;form.dirty()}}
                        }
                    }
                    Caption {text:"别名"}
                    Field {id:aliases;placeholderText:"原名、英文名等，用顿号分隔";width:parent.width}
                }
                SectionPane {id:gameDownloads;heading:"下载入口";symbol:"source";marker:"01B  /  DOWNLOAD"
                    DriveEditor {id:gameDrives;width:gameDownloads.bodyWidth;defaults:catalog.settings.drives||{};onEdited:form.dirty()}
                }
                SectionPane {id:imports;heading:"调用 DeepSeek";symbol:"ai";collapsible:true;detail:raw.text||website.text?"已填写":"网址 / 原文"
                Row {spacing:6
                    Field {id:website;width:imports.bodyWidth-212;placeholderText:"游戏详情网址"}
                    Command {symbol:"preview";title:"手动验证";size:13;width:100;onClicked:catalog.browse(website.text,number.text)}
                    Command {symbol:"search";title:"读取网站";size:13;width:100;onClicked:catalog.post("ai/website",{url:website.text,number:number.text})}
                }
                Label {width:parent.width;wrapMode:Text.Wrap;text:"配置 AI 后，读取网站、手动验证和 DeepSeek 识别会将网页或原文发给接口，可能产生费用。";color:root.dim;font.pixelSize:12}
                Area {id:raw;placeholderText:"粘贴标题、简介、#标签或图片网址";linesHeight:85
                    onTextChanged:{
                        tagHint.text=""
                        if(!form.filling&&text.length<30001&&Math.abs(text.length-lastLength)>1&&/^[#＃]/.test(text.trim())){
                            const parts=catalog.splitHashtags(text)
                            if(!parts.body.trim())form.mergeExplicit(parts)
                        }
                        lastLength=text.length
                    }
                    property int lastLength:0
                }
                Label {id:tagHint;visible:!!text;width:parent.width;wrapMode:Text.Wrap;color:root.dim;font.pixelSize:13}
                Flow {width:parent.width;spacing:6
                    Command {symbol:"source";title:"导入 HTML";size:13;onClicked:{let t=catalog.choose(true);if(t){raw.text=t;form.parse()}}}
                    Command {symbol:"split";title:"本地识别";size:13;onClicked:form.parse()}
                    Command {symbol:"ai";title:"DeepSeek";size:13;onClicked:form.recognize()}
                    Command {symbol:"clear";title:"清空原文";flat:true;size:13;enabled:!!raw.text;onClicked:raw.text=""}
                }
                Flow {width:parent.width;spacing:5
                    Command {symbol:"guide";title:form.promptOpen?"收起识别提示词":"查看提示词与标签";flat:true;size:12;onClicked:form.promptOpen=!form.promptOpen}
                    Command {symbol:"copy";title:"复制提示词";visible:form.promptOpen;flat:true;size:12;onClicked:catalog.copy(promptPreview.text)}
                    Command {symbol:"settings";title:"AI 接口设置";visible:!form.uid&&!form.embedded;size:12;flat:true;onClicked:root.openApiSettings()}
                }
                Area {id:promptPreview;visible:form.promptOpen;readOnly:true;text:visible?catalog.importPrompt():"";linesHeight:100
                }
                }
                SectionPane {id:translation;heading:"待翻译的游戏简介";symbol:"guide";collapsible:true;detail:zh.text?"有译文":summary.text?"有原文":"原文 / 翻译"
                Caption {text:"简介原文 · 可直接填写中文"}
                Area {id:summary;placeholderText:"保留原文与换行";linesHeight:145;onTextChanged:form.sourceChanged()}
                Flow {width:parent.width;spacing:6
                    Command {symbol:"ai";size:13;title:form.translating?"翻译中…":zh.text?"重新翻译":"翻译成中文";enabled:!!summary.text.trim()&&!form.translating;onClicked:form.translate()}
                    Action {visible:!!form.translating;size:13;text:"取消翻译";onClicked:{form.translating=0;form.translationNote="已取消接收此次译文，已发送的请求可能计费。"}}
                    Action {size:13;text:root.autoTranslate?"自动翻译已开":"自动翻译已关";selected:root.autoTranslate;onClicked:{
                        root.autoTranslate=!root.autoTranslate;catalog.remember("translateOnInput",root.autoTranslate)
                        if(root.autoTranslate&&form.foreignText&&!zh.text)form.translate()
                        else autoZh.stop()
                    }}
                }
                Label {width:parent.width;wrapMode:Text.Wrap;color:root.dim;font.pixelSize:12
                    text:"使用所设 AI 接口，可能产生费用。开启后，输入英、日、韩文简介并停顿 1.8 秒会自动翻译。"}
                Label {visible:!!text;width:parent.width;wrapMode:Text.Wrap;color:root.dim;text:form.translationNote}
                Row {visible:!!zh.text;spacing:6
                    Caption {text:"中文译文";height:36}
                    Action {size:12;text:"分享原文";height:36;selected:!form.useZh;onClicked:{form.useZh=false;form.dirty()}}
                    Action {size:12;text:"分享译文";height:36;selected:form.useZh;onClicked:{form.useZh=true;form.dirty()}}
                }
                Area {id:zh;visible:!!text;linesHeight:120;readOnly:!!form.translating}

                }
                SectionPane {heading:"评价与备注";symbol:"review";marker:"03  /  REVIEW"
                Caption {text:"公开评价"}
                Area {id:review;linesHeight:85}
                Caption {text:"管理员备注 · 仅本机"}
                Area {id:note;linesHeight:85}
                }
            }
            Column {
                id:right;width:form.compact?cols.width:cols.width-left.width-12;spacing:12
                SectionPane {id:artwork;heading:"封面与预览图";symbol:"cover";marker:"04  /  COVER"
                Rectangle {
                    width:parent.width;height:Math.min(188,width*.53);color:root.hover;clip:true
                    Image {id:localPicture;anchors.fill:parent;source:form.imagePath?catalog.localUrl(form.imagePath):form.originalThumb;asynchronous:true;cache:false;sourceSize.width:380;fillMode:Image.PreserveAspectFit}
                    Column {visible:localPicture.status===Image.Null||localPicture.status===Image.Error;anchors.centerIn:parent;spacing:8
                        Glyph {symbol:"cover";width:37;ink:root.dim;anchors.horizontalCenter:parent.horizontalCenter}
                        Label {text:form.imagePath?"封面失效，请重新选择或拖入":"点击或拖入本地封面";font.bold:true;anchors.horizontalCenter:parent.horizontalCenter}
                        Label {text:form.imagePath?"原草稿已保留":"保存后生效";font.pixelSize:12;color:root.dim;anchors.horizontalCenter:parent.horizontalCenter}
                    }
                    MouseArea {anchors.fill:parent;cursorShape:Qt.PointingHandCursor;onClicked:{let p=catalog.choose(false);if(p){form.cancelDrop();form.imagePath=p;form.dirty()}}}
                    DropArea {
                        id:zone;objectName:"coverDrop";anchors.fill:parent
                        onEntered:drag=>{drag.accepted=drag.hasUrls||drag.hasText||drag.hasHtml}
                        onDropped:drop=>{
                            let pics=form.webPictures(drop)
                            if(pics.length){form.appendPictures(pics);form.beginDrop(pics[0])}
                            else if(drop.hasUrls&&drop.urls.length)form.beginDrop(drop.urls[0])
                            else if(drop.hasText)form.beginDrop(drop.text.trim())
                            else return
                            drop.accept(Qt.CopyAction)
                        }
                        Rectangle {anchors.fill:parent;visible:zone.containsDrag;opacity:.9;color:root.yellow
                            Label {anchors.centerIn:parent;color:"#191919";text:"松开替换封面";font.bold:true}
                        }
                    }
                }
                Row {visible:!!form.coverNote;width:parent.width;spacing:5
                    Label {width:parent.width-cancelLoad.width-5;wrapMode:Text.Wrap;text:form.coverNote;color:root.dim;font.pixelSize:13}
                    Action {id:cancelLoad;text:"取消读取";visible:!!form.pendingDrop;size:12;height:28;onClicked:form.cancelDrop()}
                }
                Label {width:parent.width;wrapMode:Text.Wrap;color:root.dark?"#ff8578":"#a42c3a"
                    visible:!!form.imagePath&&localPicture.status===Image.Error
                    text:"本地封面不可用，请重新选图，或点「撤销选图」保留在线链接。"}
                Flow {width:parent.width;spacing:6
                    Action {text:"抓取候选图";enabled:!!website.text.trim();size:12;onClicked:catalog.post("cover/list",{url:website.text.trim()})}
                    Action {text:"粘贴图片";size:12;onClicked:{let p=catalog.pastedImage();if(p){form.cancelDrop();form.imagePath=p;form.dirty()}}}
                    Action {text:"撤销选图";enabled:!!form.imagePath;size:12;onClicked:{form.imagePath="";form.dirty()}}
                }
                Label {visible:form.candidates.length>0;text:"网页候选图  "+form.candidates.length+" 张   ·   点击载入，左右滑动查看更多";color:root.dim;font.pixelSize:12;width:parent.width}
                ListView {
                    id:strip;visible:form.candidates.length>0;width:parent.width;height:visible?156:0
                    orientation:ListView.Horizontal;model:form.candidates;spacing:8;clip:true
                    Basic.ScrollBar.horizontal:Basic.ScrollBar {policy:Basic.ScrollBar.AlwaysOn}
                    delegate:Column {
                        id:candidate;required property string modelData;required property int index
                        readonly property string path:form.previews[modelData]||""
                        width:188;spacing:3
                        Rectangle {width:188;height:97;color:root.hover
                            Image {anchors.fill:parent;source:candidate.path?catalog.localUrl(candidate.path):"";fillMode:Image.PreserveAspectFit;asynchronous:true;sourceSize.width:200}
                            Label {width:parent.width-16;anchors.centerIn:parent;visible:!candidate.path;horizontalAlignment:Text.AlignHCenter;elide:Text.ElideMiddle;text:"加载图 "+(candidate.index+1)+"\n"+candidate.modelData}
                            MouseArea {anchors.fill:parent;cursorShape:Qt.PointingHandCursor;onClicked:catalog.previewCandidate(candidate.modelData)}
                        }
                        Row {spacing:4
                            Action {width:92;height:31;size:12;text:"设为封面";enabled:!!candidate.path;onClicked:form.pickCandidate(candidate.modelData,true)}
                            Action {width:92;height:31;size:12;text:form.urls().length?"加入预览":"首张链接";onClicked:form.pickCandidate(candidate.modelData,false)}
                        }
                    }
                }
                Caption {text:"在线图片链接  ·  首张封面，其余预览"}
                Item {width:parent.width;height:images.height
                    Area {id:images;linesHeight:94;placeholderText:"从浏览器拖入图片，或每行粘贴一个图片网址";onTextChanged:form.dropNote=""}
                    DropArea {
                        objectName:"linksDrop";id:imageDrop;anchors.fill:parent;z:10
                        onEntered:drag=>{drag.accepted=drag.hasUrls||drag.hasText||drag.hasHtml}
                        onDropped:drop=>{form.appendPictures(form.webPictures(drop));drop.accept(Qt.CopyAction)}
                        Rectangle {anchors.fill:parent;visible:imageDrop.containsDrag;color:root.yellow;opacity:.94
                            Label {anchors.centerIn:parent;color:"#191919";text:"松开追加图片链接";font.bold:true}}
                    }
                }
                Label {visible:!!text;text:form.dropNote;font.pixelSize:12;width:parent.width;wrapMode:Text.Wrap;color:root.dim}
                Label {visible:!!images.text.trim()&&catalog.settings.viewer&&!catalog.settings.viewer.onlineCovers
                    text:"卡片包当前仅显示本地封面。可在设置中开启在线封面，或将首图保存到本地。";width:parent.width;wrapMode:Text.Wrap;font.pixelSize:12;color:root.dim}
                Action {text:"将首张链接图片用作本地封面";visible:!!images.text.trim();size:12;onClicked:catalog.post("cover/local",{url:form.urls()[0]})}
                Flow {width:parent.width;spacing:4
                    Repeater {model:Math.max(0,form.urls().length-1)
                        Action {required property int index;text:"图 "+(index+2)+" 设为封面";size:12;height:30;onClicked:{let a=form.urls();a.unshift(a.splice(index+1,1)[0]);images.text=a.join("\n")}}
                    }
                }
                }
                SectionPane {id:classify;heading:"评分与分类";symbol:"tag";marker:"05  /  TAGS"
                Row {spacing:6
                    Field {id:rating;placeholderText:"评分 0–10";width:Math.min(126,classify.bodyWidth-118)}
                    Action {text:form.recommend?"★ 已推荐":"☆ 加入推荐";selected:form.recommend;size:12;onClicked:{form.recommend=!form.recommend;form.dirty()}}
                }
                Caption {text:"分类标签 · 点击多选"}
                TagPick {id:genres;groupIndex:0}
                TagPick {id:styles;groupIndex:1}
                TagPick {id:features;groupIndex:2}
                TagPick {id:themes;groupIndex:3}
                Field {id:extras;width:parent.width;placeholderText:"额外标签 · 可用顿号分隔"}
                Area {id:links;placeholderText:"其他链接，每行一条，标题 | 网址";linesHeight:78}
                }
                SectionPane {visible:!!form.pending;heading:"待审核建议";symbol:"ai";marker:"07  /  ASSIST"
                Row {visible:!!form.pending;spacing:6
                    Action {text:"采纳建议";selected:true;enabled:!form.touched&&!catalog.busy;onClicked:catalog.post("ai/apply",{id:form.uid})}
                    Action {text:"忽略";enabled:!form.touched&&!catalog.busy;onClicked:catalog.post("ai/dismiss",{id:form.uid})}
                }
                Label {visible:!!form.pending&&form.touched;text:"保存修改后再审核建议";color:root.dim}
                Label {visible:!!form.pending;text:{
                    if(!form.pending)return ""
                    let d=form.pending.data,keys=["aliases","genres","styles","features","themes","rating","summary"],names=["别名","玩法","画面","特性","题材","评分","简介"]
                    return keys.map((key,i)=>{let v=d[key];if(Array.isArray(v))v=v.join("、");return v!=null&&v!==""?names[i]+"    "+v:""}).filter(Boolean).join("\n")
                }
                    width:parent.width;wrapMode:Text.Wrap}
                }
            }
        }
    }
    Rectangle {
        visible:form.showActions;anchors.bottom:parent.bottom;width:parent.width-16;height:74;color:root.sheet;border.color:root.line
        Row {
            anchors.centerIn:parent;spacing:10
            Command {symbol:"prev";title:form.uid?"取消":"返回";stacked:true;onClicked:root.leaveEditor()}
            Command {symbol:"save";title:form.uid?"保存修改":"保存并返回游戏库";selected:true;stacked:true;onClicked:form.save(false)}
            Command {symbol:"plus";title:"保存并继续";visible:!form.uid;stacked:true;onClicked:form.save(true)}
            Command {symbol:"delete";stacked:true;title:form.confirmClear?"确认移除":"移除当前草稿";visible:!form.uid;flat:true;danger:true;onClicked:{if(form.confirmClear)form.removeDraft();else form.confirmClear=true}}
        }
    }
    Basic.Popup {
        anchors.centerIn:parent;modal:true;visible:!!form.conflict;closePolicy:Basic.Popup.CloseOnEscape
        onClosed:form.conflict=""
        width:Math.min(600,form.width-12);height:Math.min(form.height,Math.max(186,Math.min(390,matches.implicitHeight+131)));padding:18
        background:Rectangle {color:root.sheet;border.color:root.line}
        contentItem:Column {
            spacing:12
            Caption {text:"发现同名或同号作品，请核对后保存"}
            Flickable {id:matchView;clip:true;width:parent.width;height:parent.height-95;contentHeight:matches.height
                Basic.ScrollBar.vertical:Basic.ScrollBar {}
                Label {id:matches;width:parent.width-16;text:form.conflict;wrapMode:Text.Wrap;elide:Text.ElideNone;onTextChanged:matchView.contentY=0}
            }
            Row {spacing:8;anchors.horizontalCenter:parent.horizontalCenter
                Command {symbol:"prev";title:"返回修改";onClicked:form.conflict=""}
                Command {symbol:"next";visible:form.wholeGroup;title:"跳过并保留草稿";onClicked:form.submit(false)}
                Command {symbol:"save";title:form.uid?"仍然保存修改":"仍然新增";onClicked:form.submit(true)}
            }
        }
    }
    Rectangle {visible:!!form.error;anchors.bottom:parent.bottom;anchors.bottomMargin:form.showActions?74:0;width:parent.width-15;height:34;color:root.sheet
        Label {x:12;height:34;width:parent.width-24;color:root.dark?"#ff8578":"#a42c3a";text:form.error}
    }
}
