import QtQuick
import QtQuick.Controls.Basic as Basic

Item {
    id:pane
    objectName:"matchPane"
    signal leave()
    property var pair:({})
    property string problem:""
    property bool different:false
    readonly property bool narrow:width<610
    readonly property bool shortView:height<385
    readonly property int pad:narrow?16:26
    readonly property bool ready:!!pair.a&&!problem
    function show(index,other){
        problem="";pair={};different=false
        reader.comparePair(index,other)
    }
    function back(){if(!reader.busy)leave()}
    Connections {
        target:reader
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
        Row {width:parent.width;spacing:6
            Action {width:pane.pair.choices>1?Math.round(parent.width*.45):parent.width;height:44
                text:pane.different?"显示全部":"只看差异";selected:pane.different;onClicked:pane.different=!pane.different}
            Command {visible:pane.pair.choices>1;width:parent.width-parent.children[0].width-6;height:44;symbol:"packSwap"
                title:"换一份 "+(pane.pair.other+1)+"/"+pane.pair.choices
                onClicked:pane.show(pane.pair.index,(pane.pair.other+1)%pane.pair.choices)}
        }
    }
    WorkDiff {
        id:diff;visible:pane.ready;anchors.top:head.bottom;anchors.topMargin:8;anchors.bottom:actions.top
        x:pane.pad;width:parent.width-2*x
        model:pane.ready?(pane.different?pane.pair.fields.filter(f=>f.changed):pane.pair.fields):[]
    }
    Label {visible:!pane.ready||diff.count===0;text:pane.problem||(reader.busy?"正在读取两份作品…":"可对比的资料相同。")
        width:parent.width-2*pane.pad;anchors.horizontalCenter:parent.horizontalCenter;y:pane.ready?head.y+head.height+16:parent.height*.35
        horizontalAlignment:Text.AlignHCenter;wrapMode:Text.Wrap;color:root.dim}
    Item {
        id:actions;anchors.bottom:parent.bottom;width:parent.width;height:pane.shortView?60:76
        Rectangle {width:parent.width;height:1;color:root.line}
        Command {symbol:"prev";title:"返回查重";width:150;height:48;anchors.centerIn:parent;enabled:!reader.busy;onClicked:pane.back()}
    }
}
