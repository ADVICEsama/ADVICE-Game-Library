import QtQuick
import QtQuick.Controls.Basic as Basic

ListView {
    id:list
    property bool choosing:false
    property bool useB:false
    property var picks:({})
    signal choose(string field,string side)
    property string leftLabel:"A"
    property string rightLabel:"B"
    readonly property bool narrow:width<540
    clip:true;spacing:6;boundsBehavior:Flickable.StopAtBounds
    cacheBuffer:root.lite?0:132
    Basic.ScrollBar.vertical:Basic.ScrollBar {}
    onModelChanged:positionViewAtBeginning()
    delegate:Rectangle {
        id:row;required property var modelData
        property bool expanded:false
        readonly property bool stack:list.narrow&&(first.implicitWidth>width*.4||second.implicitWidth>width*.4)
        width:list.width-8;height:body.height+20
        color:catalog.dark?"#2c3133":"#e9ece5"
        Rectangle {visible:!!row.modelData.changed;width:3;height:20;y:9;color:root.yellow}
        Column {
            id:body;x:12;y:9;width:parent.width-24;spacing:7
            Label {text:row.modelData.label+(row.modelData.changed&&row.modelData.a===row.modelData.b?"  ·  内容有变化":"")
                width:parent.width;color:root.dim;font.bold:true;font.pixelSize:13}
            Item {
                id:pair;width:parent.width;height:row.stack?second.y+second.height:Math.max(first.height,second.height)
                component Value:Item {
                    id:cell
                    property string tag
                    property string value
                    property color accent
                    readonly property bool cut:copy.truncated
                    implicitWidth:copy.implicitWidth+badge.width+8
                    width:row.stack?pair.width:(pair.width-12)/2;height:Math.max(21,copy.height)
                    Rectangle {id:badge;visible:!!cell.tag;width:visible?Math.max(21,tagText.implicitWidth+10):0;height:20;color:cell.accent
                        Label {id:tagText;anchors.centerIn:parent;text:cell.tag;color:"#1d2322";font.bold:true;font.pixelSize:12}}
                    Label {id:copy;x:badge.visible?badge.width+7:0;width:parent.width-x;text:cell.value||"—"
                        font.pixelSize:14;wrapMode:Text.Wrap;maximumLineCount:row.expanded?2147483647:5;lineHeight:1.18}
                }
                Value {id:first;tag:list.leftLabel;value:row.modelData.a;accent:root.yellow}
                Value {id:second;tag:list.rightLabel;value:row.modelData.b;accent:"#74e6ed"
                    x:row.stack?0:first.width+12;y:row.stack?first.height+8:0}
            }
            Action {visible:row.expanded||first.cut||second.cut;text:row.expanded?"收起":"查看全文";flat:true;height:44;width:parent.width
                onClicked:row.expanded=!row.expanded}
            Row {
                id:buttons;visible:list.choosing;width:parent.width;spacing:6
                readonly property string picked:list.picks[row.modelData.key]||(row.modelData.multi?"union":list.useB?"b":"a")
                Repeater {
                    model:!list.choosing?[]:row.modelData.multi?["a","union","b"]:["a","b"]
                    Action {
                        required property string modelData
                        width:row.modelData.multi?(buttons.width-12)/3:(buttons.width-6)/2;height:44
                        text:modelData==="union"?"合并":modelData==="a"?"选 A":"选 B"
                        selected:buttons.picked===modelData
                        color:pushed?root.dim:selected?(modelData==="b"?"#74e6ed":modelData==="union"?"#b5ecc6":root.yellow):over?root.hover:root.sheet
                        onClicked:list.choose(row.modelData.key,modelData)
                    }
                }
            }
        }
    }
}
