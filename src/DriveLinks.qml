import QtQuick
import QtQuick.Controls.Basic as Basic

Flow {
    id:list
    property var group:({})
    property bool copyLink:false
    property bool compact:false
    readonly property var rows:group?.entries||[]
    readonly property int items:rows.length+(group?.code?1:0)
    readonly property int columns:Math.max(1,Math.min(compact?rows.length:items,compact?3:width>=630?4:width>=460?3:2))
    spacing:0
    visible:items>0
    Repeater {
        model:list.items
        Item {
            id:cell;required property int index
            readonly property var entry:list.rows[index]
            readonly property bool customId:!!entry?.id&&entry.id!==entry.provider
            readonly property bool codeOnly:!entry
            readonly property bool narrow:list.compact||width<160
            width:list.compact&&codeOnly?list.width:Math.floor(list.width/list.columns)
            height:list.compact?34:52
            Rectangle {
                visible:!list.compact||(!cell.codeOnly&&cell.index%list.columns!==0)
                width:1;height:parent.height*.57;anchors.verticalCenter:parent.verticalCenter;color:root.line
            }
            Action {
                id:openButton
                x:list.compact?2:6
                width:cell.width-x*2-(copyButton.visible?copyButton.width:0)
                height:cell.height-6;anchors.verticalCenter:parent.verticalCenter
                flat:true
                Accessible.name:cell.entry?"打开 "+cell.entry.name+" "+cell.entry.id:"复制解压码"
                Row {
                    visible:!!cell.entry;anchors.centerIn:parent;spacing:cell.narrow?4:10
                    DriveIcon {width:list.compact?17:cell.narrow?20:26;height:width;provider:cell.entry?.provider||"other";anchors.verticalCenter:parent.verticalCenter}
                    Column {
                        anchors.verticalCenter:parent.verticalCenter
                        readonly property int available:Math.max(12,openButton.width-(list.compact?23:cell.narrow?32:61))
                        Label {text:cell.entry?.name||"";font.bold:true;font.pixelSize:list.compact?12:cell.narrow?14:16
                            width:Math.min(implicitWidth,parent.available)}
                        Label {visible:!list.compact&&cell.customId;text:cell.entry?.id||"";font.pixelSize:11;color:root.dim;width:Math.min(implicitWidth,parent.available)}
                    }
                    Glyph {symbol:"share";visible:!cell.narrow;width:13;weight:2.5;anchors.verticalCenter:parent.verticalCenter}
                }
                Row {
                    visible:cell.codeOnly;anchors.centerIn:parent;spacing:6
                    Label {text:"解压码";font.pixelSize:list.compact?12:13;color:root.dim;anchors.verticalCenter:parent.verticalCenter}
                    Rectangle {
                        width:Math.max(25,Math.min(keyLabel.implicitWidth+16,openButton.width-55));height:list.compact?21:26;color:root.yellow
                        Label {id:keyLabel;anchors.fill:parent;horizontalAlignment:Text.AlignHCenter;text:list.group?.code||""
                            font.pixelSize:list.compact?12:15;font.bold:true;color:"#212520"}
                    }
                }
                Basic.ToolTip.visible:hint.hovered
                Basic.ToolTip.delay:500
                Basic.ToolTip.text:cell.entry?"打开 "+cell.entry.name+"  /  "+cell.entry.id:"复制解压码 "+(list.group?.code||"")
                HoverHandler {id:hint}
                onClicked:if(!cell.entry)root.copy(list.group.code);else catalog.openLink(cell.entry.url)
            }
            Command {
                id:copyButton;visible:list.copyLink&&!!cell.entry;symbol:"copy";hint:"复制"+(cell.entry?.name||"")+"链接"
                flat:true;width:cell.narrow?30:38;height:40;extent:16
                anchors.right:parent.right;anchors.rightMargin:cell.narrow?3:10;anchors.verticalCenter:parent.verticalCenter
                onClicked:root.copy(cell.entry.url)
            }
        }
    }
}
