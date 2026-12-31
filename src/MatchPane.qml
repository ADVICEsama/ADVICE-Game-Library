import QtQuick
import QtQuick.Controls.Basic as Basic

Item {
    id:pane
    objectName:"matchPane"
    signal leave(bool refresh)
    property bool planning:false
    property bool merging:false
    property bool useB:false
    property bool chosen:false
    property bool removeOther:false
    property bool finished:false
    readonly property var changes:ready?(useB?pair.intoB:pair.intoA):[]
    function plan(merge){
        merging=merge;removeOther=!merge;useB=false;chosen=merge;planning=true
    }
    property var pair:({})
    property string problem:""
    property bool different:false
    readonly property bool narrow:width<610
    readonly property bool shortView:height<410
    readonly property int pad:narrow?16:26
    readonly property bool ready:!!pair.a&&!problem
    function show(index,other){
        problem="";pair={};different=false
        reader.comparePair(index,other)
    }
    function back(){
        if(reader.busy)return
        if(planning){planning=false;return}
        leave(finished||!!problem)
    }
    Connections {
        target:reader
        function onPairSaved(written,text){pane.planning=false;pane.finished=written;pane.problem=text}
        function onPairReady(result,error){pane.pair=result;pane.problem=error}
    }
    Column {
        id:head;x:pane.pad;y:pane.shortView?6:14;width:parent.width-2*x;spacing:7;visible:pane.ready
        Row {
            width:parent.width;spacing:10
            Repeater {
                model:pane.ready?[pane.pair.a,pane.pair.b]:[]
                delegate:Rectangle {
                    id:card
                    required property var modelData
                    required property int index
                    width:(head.width-10)/2;height:pane.shortView?52:pane.narrow?94:99
                    color:catalog.dark?"#333839":"#e5e8e1"
                    Image {id:cover;visible:!pane.shortView&&!!source.toString()
                        x:9;y:pane.narrow?11:10;width:pane.narrow?36:Math.min(112,card.width*.32);height:pane.narrow?30:parent.height-20
                        source:card.modelData.image||"";asynchronous:true;fillMode:Image.PreserveAspectFit}
                    Row {id:top;x:cover.visible?cover.width+17:9;y:pane.shortView?4:10;spacing:5
                        Rectangle {width:22;height:21;color:card.index?"#74e6ed":root.yellow
                            Label {anchors.centerIn:parent;font.bold:true;text:card.index?"B":"A";color:"#171c1b"}}
                        Label {width:card.width-top.x-35;height:21;font.bold:true;text:"#"+(card.modelData.number||"—")}}
                    Column {x:pane.narrow?9:top.x;width:parent.width-x-7;y:pane.shortView?27:40;spacing:4
                        Label {width:parent.width;font.bold:true;font.pixelSize:pane.narrow?14:16;text:card.modelData.name}
                        Label {visible:!pane.shortView;width:parent.width;font.pixelSize:13;color:root.dim;text:card.modelData.library}}
                }
            }
        }
        Row {width:parent.width;spacing:6;visible:!pane.planning
            Action {width:pane.pair.choices>1?Math.round(parent.width*.45):parent.width;height:44
                text:pane.different?"显示全部":"只看差异";selected:pane.different;onClicked:pane.different=!pane.different}
            Command {visible:pane.pair.choices>1;width:parent.width-parent.children[0].width-6;height:44;symbol:"packSwap"
                title:"换一份 "+(pane.pair.other+1)+"/"+pane.pair.choices
                onClicked:pane.show(pane.pair.index,(pane.pair.other+1)%pane.pair.choices)}
        }
    }
    WorkDiff {
        id:diff;visible:pane.ready&&!pane.planning;anchors.top:head.bottom;anchors.topMargin:8;anchors.bottom:actions.top
        x:pane.pad;width:parent.width-2*x
        model:pane.ready?(pane.different?pane.pair.fields.filter(f=>f.changed):pane.pair.fields):[]
    }
    Column {
        id:options;visible:pane.planning;anchors.top:head.bottom;anchors.topMargin:8
        x:pane.pad;width:parent.width-2*x;spacing:7
        Row {width:parent.width;spacing:8
            Repeater {model:["A","B"]
                Action {required property int index;required property string modelData
                    width:(options.width-8)/2;height:44;enabled:!reader.busy
                    text:(pane.merging?"合并至 ":"只保留 ")+modelData
                    selected:pane.chosen&&pane.useB===(index===1)
                    onClicked:{pane.useB=index===1;pane.chosen=true}}
            }
        }
    }
    WorkDiff {
        visible:pane.planning;anchors.top:options.bottom;anchors.topMargin:6;anchors.bottom:actions.top
        x:pane.pad;width:parent.width-2*x;leftLabel:"原有";rightLabel:"合并后"
        model:pane.planning&&pane.merging?pane.changes:[]
        header:Column {
            width:parent.width-8;spacing:6
            Label {width:parent.width;wrapMode:Text.Wrap;elide:Text.ElideNone;lineHeight:1.2;font.bold:true
                text:!pane.ready?"":!pane.chosen?"请先选择要保留的版本":(pane.merging?"写入":"保留")+"「"+(pane.useB?pane.pair.b:pane.pair.a).library+"」的《"+(pane.useB?pane.pair.b:pane.pair.a).name+"》"}
            Label {width:parent.width;color:root.dim;wrapMode:Text.Wrap;elide:Text.ElideNone
                text:!pane.merging?"同名或同编号也可能是不同作品，请核对后再移除。":pane.changes.length?
                    "补齐空项，合并标签、平台、别名和链接。冲突时沿用所选版本。":"当前版本已包含可合并的资料，可换另一份或返回。"}
            Row {visible:pane.merging&&pane.changes.length>0;enabled:!reader.busy;width:parent.width;spacing:6
                Action {width:(parent.width-6)/2;height:44;text:"保留另一份";selected:!pane.removeOther;onClicked:pane.removeOther=false}
                Action {width:(parent.width-6)/2;height:44;text:"移除另一份";selected:pane.removeOther;onClicked:pane.removeOther=true}
            }
            Label {visible:pane.chosen&&pane.removeOther&&pane.ready;width:parent.width;font.bold:true;wrapMode:Text.Wrap;elide:Text.ElideNone
                text:!pane.ready?"":"将从「"+(pane.useB?pane.pair.a:pane.pair.b).library+"」移除《"+(pane.useB?pane.pair.a:pane.pair.b).name+"》"}
            Label {width:parent.width;color:root.dim;wrapMode:Text.Wrap;elide:Text.ElideNone
                text:"只改本机书架，写入前会替换该库的上一版备份。"}
            Item {height:2;width:1}
        }
    }
    Label {visible:!pane.ready||(!pane.planning&&diff.count===0);text:pane.problem||(reader.busy?"正在读取两份作品…":"可对比的资料相同。")
        width:parent.width-2*pane.pad;anchors.horizontalCenter:parent.horizontalCenter;y:pane.ready?head.y+head.height+16:parent.height*.35
        horizontalAlignment:Text.AlignHCenter;wrapMode:Text.Wrap;elide:Text.ElideNone;color:root.dim}
    Item {
        id:actions;anchors.bottom:parent.bottom;width:parent.width;height:pane.shortView?60:76
        Rectangle {width:parent.width;height:1;color:root.line}
        Row {
            anchors.centerIn:parent;spacing:6;width:Math.min(550,parent.width-2*pane.pad)
            enabled:!reader.busy
            Action {height:46;width:pane.ready?(pane.planning?parent.width*.32:(parent.width-12)/3):parent.width
                text:pane.planning?"取消":pane.ready?"返回":"返回查重";onClicked:pane.back()}
            Action {visible:pane.ready&&!pane.planning;width:(parent.width-12)/3;height:46;text:"保留一份";onClicked:pane.plan(false)}
            Action {visible:pane.ready;height:46;width:pane.planning?parent.width*.68-6:(parent.width-12)/3
                enabled:!pane.planning||(pane.chosen&&(!pane.merging||pane.changes.length>0));selected:true
                text:reader.busy?"处理中…":!pane.planning?"合并信息":pane.merging?(pane.removeOther?"合并并移除":"确认合并"):!pane.chosen?"确认移除":"确认移除 "+(pane.useB?"A":"B")
                onClicked:if(!pane.planning)pane.plan(true);else reader.resolvePair(pane.useB,pane.merging,pane.removeOther)}
        }
    }
}
