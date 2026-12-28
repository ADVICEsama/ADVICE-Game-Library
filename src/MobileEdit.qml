import QtQuick
import QtQuick.Controls.Basic as Basic

Rectangle {
    id:form
    objectName:"mobileEditor"
    required property var record
    required property var labels
    required property var taxonomy
    required property bool exporting
    readonly property string key:record.id||""
    property string sourceKey:record.source||Object.keys(labels)[0]||""
    property var platforms:record.platforms&&record.platforms.length?record.platforms:["pc"]
    property bool recommended:!!record.recommended
    property string imageUri:""
    property var selectedTags:({genres:record.genres||[],styles:record.styles||[],features:record.features||[],themes:record.themes||[]})
    property string expanded:""
    property string error:""
    property int confirmMode:0
    property string snapshot:""
    property bool saving:false
    color:root.color
    focus:true
    MouseArea {anchors.fill:parent;onWheel:function(w){w.accepted=true}}
    function splitTags(value){return [...new Set(value.split(/[,，、\n]/).map(s=>s.trim()).filter(s=>!!s))]}
    function values(){
        let data={download:gameDrives.value(),legacyId:number.text,name:nameField.text,source:sourceKey,platforms:platforms,
            rating:score.text,recommended:recommended,summary:summary.text,note:review.text}
        if(extra.text!==(record.extraTags||[]).join("、"))data.extraTags=splitTags(extra.text)
        if(aliases.text!==(record.aliases||[]).join("、"))data.aliases=splitTags(aliases.text)
        for(const k of Object.keys(selectedTags))data[k]=selectedTags[k]
        return data
    }
    function leave(){
        if(reader.busy||!enabled||confirmIn.leaving)return
        if(confirmMode){confirmIn.leave();return}
        Qt.inputMethod.hide()
        if(!exporting&&(imageUri||snapshot!==JSON.stringify(values())))confirmMode=1
        else root.endEditor("")
    }
    function submit(){
        if(reader.busy||!enabled||confirmMode)return
        saving=true
        Qt.inputMethod.hide()
        error=""
        if(exporting){
            if(password.text!==repeatPass.text){error="两次口令不一致";return}
            reader.exportCards(password.text,{drives:exportDrives.value(),adultOnly:ageFlag.selected,notice:packNote.text,disclaimer:packTerms.text})
        }else reader.saveGame(key,values(),false,imageUri?"selected":"")
    }
    Component.onCompleted:{gameDrives.fill(record.download);exportDrives.fill(catalog.drives);snapshot=JSON.stringify(values())}
    Connections {
        target:reader
        function onCoverSelected(result){
            if(result.startsWith("error"))form.error=result.slice(5)||"无法打开图片选择器"
            else if(result!=="cancel"){form.imageUri=result;form.error=""}
        }
        function onEditFinished(why){
            if(!form.enabled)return
            form.saving=false
            if(why){form.error=why;form.confirmMode=0;return}
            root.endEditor(form.exporting?"卡片包已导出":form.confirmMode===2?"已从本地库删除":"已保存到本地库")
        }
    }
    component Caption: Label {
        width:parent.width;height:24;font.bold:true;font.pixelSize:15
    }
    component Help: Label {
        width:parent.width;color:root.dim;font.pixelSize:13;wrapMode:Text.Wrap;elide:Text.ElideNone;lineHeight:1.22
    }
    component Field: Basic.TextField {
        width:parent.width;height:48;font.pixelSize:16;color:root.ink;placeholderTextColor:root.dim
        leftPadding:12;rightPadding:12;selectByMouse:true
        background:Rectangle {color:root.sheet;border.color:parent.activeFocus?root.ink:root.line}
        onActiveFocusChanged:if(activeFocus)scroll.ensure(this)
    }
    component Paragraph: Basic.TextArea {
        width:parent.width;height:Math.max(118,contentHeight+26);padding:12
        wrapMode:TextEdit.Wrap;textFormat:TextEdit.PlainText
        font.pixelSize:16;color:root.ink;placeholderTextColor:root.dim
        background:Rectangle {color:root.sheet;border.color:parent.activeFocus?root.ink:root.line}
        onCursorRectangleChanged:if(activeFocus)scroll.ensure(this)
        onActiveFocusChanged:if(activeFocus)scroll.ensure(this)
    }
    Rectangle {
        id:bar;width:parent.width;height:64;color:root.sheet
        Rectangle {height:3;width:parent.width;color:root.yellow}
        Command {symbol:"close";hint:"返回";x:10;y:11;height:44;width:44;enabled:!reader.busy;onClicked:form.leave()}
        Label {x:68;height:parent.height;width:parent.width-176;font.pixelSize:19;font.bold:true
            text:form.exporting?"导出卡片包":form.key?"编辑游戏":"新增游戏"}
        Action {text:form.exporting?"导出":"保存";selected:true;width:86;height:44;y:11;x:parent.width-width-12
            enabled:!reader.busy&&!form.confirmMode;onClicked:form.submit()}
    }
    Flickable {
        id:scroll;anchors.top:bar.bottom;anchors.bottom:footer.top;anchors.horizontalCenter:parent.horizontalCenter
        width:Math.min(620,parent.width);clip:true;contentWidth:width;contentHeight:body.height+38
        boundsBehavior:Flickable.StopAtBounds;enabled:!reader.busy&&!form.confirmMode
        Basic.ScrollBar.vertical:Basic.ScrollBar {}
        function ensure(input){
            Qt.callLater(function(){
                if(!input||!input.activeFocus)return
                const y=input.mapToItem(body,0,input.cursorRectangle.y).y+16
                if(y<contentY+8)contentY=Math.max(0,y-12)
                else if(y>contentY+height-40)contentY=Math.min(Math.max(0,contentHeight-height),y-height+52)
            })
        }
        onHeightChanged:if(root.activeFocusItem&&root.activeFocusItem.cursorRectangle)ensure(root.activeFocusItem)
        Column {
            id:body;x:16;y:16;width:parent.width-32;spacing:10
            Column {
                visible:form.exporting;width:parent.width;spacing:12
                Caption {text:"另存为 .mmcards"}
                Help {text:"包含当前游戏库的所有卡片、图片、公告和分享入口。请设置新口令，再选择保存位置。"}
                Field {id:password;placeholderText:"口令 · 4 至 128 个字符";maximumLength:128;echoMode:TextInput.Password}
                Field {id:repeatPass;placeholderText:"再次输入口令";maximumLength:128;echoMode:TextInput.Password}
                Help {text:"请妥善保管口令。接收者在电脑或手机上导入时需要填写。"}
                Caption {text:"本次导出的全库网盘"}
                DriveEditor {id:exportDrives;global:true;mobile:true;width:parent.width}
                Caption {text:"卡片包说明"}
                Help {text:"以下设置只写入本次导出的文件。留空并关闭年龄限制时，打开卡片无需确认。"}
                Action {id:ageFlag;width:parent.width;height:46;selected:!!catalog.profile.adultOnly
                    text:selected?"仅限 18 岁以上 · 已开启":"仅限 18 岁以上 · 已关闭";onClicked:selected=!selected}
                Paragraph {id:packNote;text:catalog.profile.notice||"";placeholderText:"卡片包公告（可选，最多 500 字）"}
                Paragraph {id:packTerms;text:catalog.profile.disclaimer||"";placeholderText:"免责声明（可选，最多 1500 字）"}
            }
            Column {
                visible:!form.exporting;width:parent.width;spacing:10
                Row {
                    width:parent.width;spacing:10
                    Column {
                        width:Math.floor(parent.width*.42);spacing:6
                        Caption {text:"游戏编号"}
                        Field {id:number;text:String(form.record.legacyId??"");placeholderText:"编号";font.bold:true;font.pixelSize:23
                            inputMethodHints:Qt.ImhPreferNumbers
                            background:Rectangle {color:root.sheet;border.color:root.ink;Rectangle {width:4;height:parent.height-2;y:1;x:1;color:root.yellow}}}
                    }
                    Column {
                        width:parent.width-10-Math.floor(parent.width*.42);spacing:6
                        Caption {text:"评分与推荐"}
                        Row {width:parent.width;spacing:6
                            Field {id:score;width:parent.width-recommend.width-6;text:String(form.record.rating??"");placeholderText:"0–10";inputMethodHints:Qt.ImhFormattedNumbersOnly}
                            Command {id:recommend;symbol:"star";title:"推荐";height:48;width:82;selected:form.recommended;onClicked:form.recommended=!form.recommended}
                        }
                    }
                }
                Field {id:nameField;placeholderText:"游戏名称（必填）";text:form.record.name||""}
                Caption {text:"下载入口"}
                DriveEditor {id:gameDrives;mobile:true;width:parent.width;defaults:catalog.drives}
                Field {id:aliases;placeholderText:"别名，用顿号分隔";text:(form.record.aliases||[]).join("、")}
                Caption {text:"来源"}
                Flow {width:parent.width;spacing:6
                    Repeater {model:Object.keys(form.labels)
                        Action {required property string modelData;text:form.labels[modelData];height:44;width:Math.min(implicitWidth,body.width)
                            selected:form.sourceKey===modelData;onClicked:form.sourceKey=modelData}
                    }
                }
                Caption {text:"支持平台"}
                Row {width:parent.width;spacing:6
                    Repeater {model:["仅 PC","仅安卓","双端"]
                        Action {required property int index;required property string modelData
                            text:modelData;height:44;width:(body.width-12)/3
                            selected:index===(form.platforms.length>1?2:form.platforms.includes("android")?1:0)
                            onClicked:form.platforms=[["pc"],["android"],["pc","android"]][index]}
                    }
                }
                Row {width:parent.width;spacing:10
                    Rectangle {width:Math.floor(body.width*.45);height:88;color:root.hover
                        Label {visible:!preview.source.toString();anchors.centerIn:parent;text:"暂无封面";color:root.dim}
                        Image {id:preview;anchors.fill:parent;asynchronous:true;sourceSize.width:360;fillMode:Image.PreserveAspectFit
                            source:form.imageUri||(form.key&&root.game.id===form.key?root.game.thumb||"":"")}
                    }
                    Column {width:body.width-Math.floor(body.width*.45)-10;spacing:4
                        Command {symbol:"source";width:parent.width;height:44;title:"选择封面";onClicked:reader.pickCover()}
                        Action {visible:!!form.imageUri;width:parent.width;height:40;text:"撤销换图";onClicked:form.imageUri=""}
                    }
                }
                Caption {text:"分类标签 · 多选"}
                Repeater {
                    model:["genres","styles","features","themes"]
                    Column {
                        required property string modelData
                        required property int index
                        id:group;width:body.width;spacing:6
                        readonly property var chosen:form.selectedTags[modelData]
                        Action {alignLeft:true;width:parent.width;height:46;selected:form.expanded===group.modelData
                            text:(selected?"−  ":"+  ")+["玩法","画面","特性","题材"][group.index]+"    "+(group.chosen.join("、")||"选择标签")
                            onClicked:form.expanded=selected?"":group.modelData}
                        Flow {id:choices;width:parent.width;spacing:6;visible:form.expanded===group.modelData
                            opacity:reveal.opacity
                            transform:Arrival {id:reveal;shown:choices.visible;distance:-6;durationMs:150}
                            Repeater {model:parent.visible?[...new Set([...(form.taxonomy[group.modelData]||[]),...group.chosen])]:[]
                                Action {required property string modelData;height:42;width:Math.min(implicitWidth,body.width);text:modelData;selected:group.chosen.includes(modelData)
                                    onClicked:{
                                        let a=group.chosen.slice()
                                        if(selected)a.splice(a.indexOf(modelData),1);else a.push(modelData)
                                        let next=Object.assign({},form.selectedTags)
                                        next[group.modelData]=a;form.selectedTags=next
                                    }}
                            }
                        }
                    }
                }
                Field {id:extra;text:(form.record.extraTags||[]).join("、");placeholderText:"额外标签，用顿号分隔"}
                Caption {text:"游戏简介"}
                Paragraph {id:summary;objectName:"mobileSummary";text:form.record.summary||"";placeholderText:"保留原文换行"}
                Caption {text:"公开评价"}
                Paragraph {id:review;text:form.record.note||"";placeholderText:"导出后其他人也能看到"}
                Help {text:"保存只更新本机游戏库。要分享修改，请到「我的」导出卡片包。导入其他包会替换本机游戏库。"}
                Action {visible:!!form.key;width:parent.width;height:48;danger:true;text:"从本地库删除";onClicked:{Qt.inputMethod.hide();form.confirmMode=2}}
            }
        }
    }
    Rectangle {
        id:footer;anchors.bottom:parent.bottom;width:parent.width;color:root.sheet
        height:status.visible?status.height+24:0
        Label {id:status;x:16;y:12;width:parent.width-32;visible:!!text;wrapMode:Text.Wrap;elide:Text.ElideNone;font.bold:true
            text:reader.busy?(form.exporting?"正在准备加密卡片包…":form.saving||form.confirmMode?"正在保存到本机…":"正在读取图片…"):form.error}
    }
    Rectangle {
        id:confirmMask;anchors.fill:parent;visible:form.confirmMode!==0
        color:Qt.rgba(0,0,0,.53*confirmIn.opacity)
        MouseArea {anchors.fill:parent;acceptedButtons:Qt.AllButtons;onWheel:w=>w.accepted=true}
        Column {
            anchors.centerIn:parent;width:Math.min(parent.width-28,380);spacing:8
            enabled:!confirmIn.leaving;opacity:confirmIn.opacity
            transform:Arrival {id:confirmIn;shown:confirmMask.visible;dialog:true;onDeparted:form.confirmMode=0}
            Rectangle {width:parent.width;height:76;color:root.sheet
                Label {anchors.centerIn:parent;font.bold:true;text:form.confirmMode===2?"确定从本地库删除这部游戏？":"放弃未保存的修改？"}}
            Row {width:parent.width;spacing:8;enabled:!reader.busy
                Action {text:"取消";width:(parent.width-8)/2;height:48;onClicked:form.leave()}
                Action {text:form.confirmMode===2?"确认删除":"放弃修改";width:(parent.width-8)/2;height:48;selected:true
                    onClicked:if(form.confirmMode===2)reader.saveGame(form.key,{},true,"");else root.endEditor("")}
            }
        }
    }
}
