import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.Popup {
    id:dialog
    objectName:"libraryUpdatePreview"
    modal:true;focus:true;padding:0;z:12000
    closePolicy:Basic.Popup.NoAutoClose
    anchors.centerIn:parent
    width:Math.min(inspecting?830:650,parent.width-(parent.width<550?0:32))
    // Keep the buttons still when switching categories, even for short lists.
    readonly property int longest:Math.max(tabs[0]?.count||0,tabs[1]?.count||0,tabs[2]?.count||0)
    height:Math.min(inspecting?650:322+Math.min(5,Math.max(1,longest))*62,parent.height-(parent.height<600?0:32))
    readonly property int pad:width<500?16:26
    readonly property bool compact:parent.height<425
    readonly property var info:reader.updatePreview
    readonly property var tabs:info.sections||[]
    readonly property var names:["新增","修改","移除"]
    property int tab:0
    readonly property var section:tabs[tab]||({})
    property int page:0
    readonly property bool pages:!!info.consented&&section.count>40
    readonly property var entries:page===0?(section.items||[]):reader.reviewPage(tab,page)
    property bool inspecting:false
    property string title:""
    property var changes:[]
    property int lastIndex:-1
    function showDetails(index){
        if(!info.consented||index>=entries.length)return
        lastIndex=index
        title=index<0?"游戏库资料":(entries[index].number?"#"+entries[index].number+"   ":"")+entries[index].name
        changes=reader.reviewFields(index<0?3:tab,page*40+index)
        inspecting=true
        returnButton.forceActiveFocus()
    }
    function back(){
        if(!inspecting){reader.decideUpdate(false);return}
        inspecting=false;changes=[]
        if(lastIndex<0)metaButton.forceActiveFocus()
        else if(list.itemAtIndex(lastIndex))list.itemAtIndex(lastIndex).forceActiveFocus()
    }
    onTabChanged:{page=0;list.positionViewAtBeginning()}
    onPageChanged:list.positionViewAtBeginning()
    onOpened:{
        tab=tabs[0]?.count?0:tabs[1]?.count?1:tabs[2]?.count?2:0
        cancel.forceActiveFocus()
    }
    background:Rectangle {color:root.sheet}
    Basic.Overlay.modal:Rectangle {color:"#ad111215"}
    contentItem:FocusScope {
        Keys.onEscapePressed:dialog.back()
        Rectangle {
            id:banner;width:parent.width;height:dialog.compact?48:74;color:"#1c2021";clip:true
            Image {anchors.fill:parent;source:root.lite?"":"qrc:/terrain.svg";sourceSize.width:660;asynchronous:true;fillMode:Image.PreserveAspectCrop;opacity:.22}
            Rectangle {width:parent.width;height:3;color:root.yellow
                Rectangle {x:parent.width*.5;width:parent.width*.25;height:3;color:"#00d5ff"}
                Rectangle {x:parent.width*.75;width:parent.width*.25;height:3;color:"#fc54f6"}}
            Rectangle {x:dialog.pad;width:5;height:24;color:root.yellow;rotation:9;anchors.verticalCenter:parent.verticalCenter}
            Label {x:dialog.pad+16;text:dialog.inspecting?"变更明细":"更新预览";color:"#f5f6ee";font.bold:true;font.pixelSize:21;anchors.verticalCenter:parent.verticalCenter}
            Label {anchors.right:parent.right;anchors.rightMargin:dialog.pad;anchors.verticalCenter:parent.verticalCenter
                text:dialog.info.incremental?"增量包":"完整包";font.bold:true;color:root.yellow}
        }
        Column {
            id:summary;visible:!dialog.inspecting;anchors.top:banner.bottom;anchors.topMargin:dialog.compact?6:16
            x:dialog.pad;width:parent.width-x*2;spacing:dialog.compact?5:10
            Row {width:parent.width;spacing:8
                Label {width:parent.width-sizeLabel.width-8;height:26;font.bold:true;font.pixelSize:18;text:dialog.info.title||""}
                Label {id:sizeLabel;height:26;text:(dialog.info.before||0)+"  →  "+(dialog.info.after||0)+" 部";font.bold:true;color:root.dim;font.pixelSize:13}}
            Row {
                width:parent.width;spacing:6
                Repeater {
                    model:dialog.tabs
                    delegate:Basic.AbstractButton {
                        id:category;required property int index;required property var modelData
                        width:(parent.width-12)/3;height:48;hoverEnabled:true
                        text:dialog.names[index]+"  "+modelData.count
                        readonly property bool current:dialog.tab===index
                        onClicked:{dialog.tab=index;list.positionViewAtBeginning()}
                        background:Rectangle {color:category.current?root.yellow:category.hovered?root.hover:root.sheet
                            border.width:category.visualFocus?2:1;border.color:category.current?"#191d19":category.visualFocus?root.ink:root.line}
                        contentItem:Label {text:category.text;font.bold:true;horizontalAlignment:Text.AlignHCenter
                            fontSizeMode:Text.HorizontalFit;minimumPixelSize:11;color:category.current?"#191d19":root.ink}
                    }
                }
            }
            Row {width:parent.width;spacing:6
                Label {width:parent.width-(metaButton.visible?metaButton.width+6:0);font.pixelSize:13;color:root.dim
                    height:metaButton.visible?44:20
                    text:!dialog.info.consented?"确认声明前仅显示数量":(dialog.info.fields&&!metaButton.visible?"含"+dialog.info.fields+"变更  ·  ":"")+"点作品查看变更"}
                Action {id:metaButton;visible:!!dialog.info.metadata;width:116;height:44;text:"库资料变更";onClicked:dialog.showDetails(-1)}
            }
        }
        ListView {
            id:list;visible:!dialog.inspecting;clip:true;x:dialog.pad;width:parent.width-2*x
            anchors.top:summary.bottom;anchors.topMargin:7;anchors.bottom:paging.top
            boundsBehavior:Flickable.StopAtBounds;model:dialog.entries
            Basic.ScrollBar.vertical:Basic.ScrollBar {}
            delegate:Basic.AbstractButton {
                id:record
                required property int index
                required property var modelData
                hoverEnabled:true;text:modelData.name
                onClicked:dialog.showDetails(index)
                background:Rectangle {color:record.down||record.hovered?root.hover:root.sheet;border.width:record.visualFocus?2:0;border.color:root.ink}
                Glyph {anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;symbol:"chevronR";ink:root.dim;width:16}
                width:list.width-7;height:62
                Rectangle {width:parent.width;height:1;color:root.line}
                Rectangle {width:Math.min(90,parent.width*.24);height:31;y:15;color:catalog.dark?"#343a3a":"#e4e6df"
                    Label {anchors.fill:parent;anchors.margins:3;font.bold:true;horizontalAlignment:Text.AlignHCenter;text:modelData.number?"#"+modelData.number:"无编号"}}
                Column {x:Math.min(90,parent.width*.24)+12;anchors.verticalCenter:parent.verticalCenter;width:parent.width-x-25;spacing:3
                    Label {text:modelData.name;font.bold:true;font.pixelSize:15;width:parent.width}
                    Label {text:modelData.detail;color:root.dim;font.pixelSize:13;width:parent.width}}
            }
            Label {visible:!list.count;anchors.centerIn:parent;width:parent.width;wrapMode:Text.Wrap;horizontalAlignment:Text.AlignHCenter;color:root.dim
                text:dialog.section.count&&!dialog.info.consented?"阅读并接受库内声明后可查看作品名称。":"本次没有"+dialog.names[dialog.tab]+"作品"}
        }
        Item {
            id:paging;anchors.bottom:footer.top;width:parent.width;height:visible?48:0
            visible:dialog.pages&&!dialog.inspecting
            Row {anchors.centerIn:parent;spacing:7
                Action {width:80;height:44;enabled:dialog.page>0;text:"上一页";onClicked:--dialog.page}
                Label {height:44;width:94;horizontalAlignment:Text.AlignHCenter;text:(dialog.page+1)+" / "+Math.ceil(dialog.section.count/40)}
                Action {width:80;height:44;enabled:(dialog.page+1)*40<dialog.section.count;text:"下一页";onClicked:++dialog.page}
            }
        }
        Label {id:work;visible:dialog.inspecting;anchors.top:banner.bottom;height:54;x:dialog.pad;width:parent.width-x*2
            text:dialog.title;font.pixelSize:17;font.bold:true}
        WorkDiff {visible:dialog.inspecting;anchors.top:work.bottom;anchors.bottom:footer.top
            x:dialog.pad;width:parent.width-x*2;leftLabel:"更新前";rightLabel:"更新后";model:dialog.changes}
        Label {visible:dialog.inspecting&&!dialog.changes.length;anchors.centerIn:parent;wrapMode:Text.Wrap;width:parent.width-2*dialog.pad
            horizontalAlignment:Text.AlignHCenter;text:"版本记录有变化，公开资料相同。"}
        Item {
            id:footer;anchors.bottom:parent.bottom;width:parent.width;height:dialog.compact?62:80
            Rectangle {width:parent.width;height:1;color:root.line}
            Command {id:returnButton;visible:dialog.inspecting;height:48;width:156;anchors.centerIn:parent;symbol:"prev";title:"返回预览";onClicked:dialog.back()}
            Row {visible:!dialog.inspecting;anchors.verticalCenter:parent.verticalCenter;x:dialog.pad;width:parent.width-2*x;spacing:12
                Basic.AbstractButton {id:cancel;objectName:"skipUpdate";width:Math.min(158,parent.width*.36);height:48;text:dialog.info.batch?"跳过此库":"取消"
                    onClicked:reader.decideUpdate(false)
                    background:Rectangle {color:cancel.hovered?root.hover:root.sheet;border.color:cancel.visualFocus?root.ink:root.line;border.width:cancel.visualFocus?2:1}
                    contentItem:Label {text:cancel.text;horizontalAlignment:Text.AlignHCenter}}
                ShareAction {objectName:"applyUpdate";height:48;width:parent.width-cancel.width-12;endSymbol:"check"
                    text:"确认更新";textSize:dialog.width<380?14:16;onClicked:reader.decideUpdate(true)}
            }
        }
    }
}
