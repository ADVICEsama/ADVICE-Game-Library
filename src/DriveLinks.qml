import QtQuick
import QtQuick.Controls.Basic as Basic

Flow {
    id:list
    property var group:({})
    property bool copyLink:false
    property bool compact:false
    readonly property var rows:group?.entries||[]
    readonly property int items:rows.length+(group?.code?1:0)
    readonly property int columns:Math.max(1,Math.min(compact?rows.length:items,compact?3:width>680?4:width>420?3:2))
    spacing:compact?4:6
    visible:items>0
    Repeater {
        model:list.items
        Row {
            id:cell;required property int index
            readonly property var entry:list.rows[index]
            width:list.compact&&!entry?list.width:Math.floor((list.width+list.spacing)/list.columns)-list.spacing
            height:list.compact?34:46
            Action {
                id:openButton
                width:cell.width-(copyButton.visible?copyButton.width:0)
                height:cell.height
                text:cell.entry?"":"解压码  "+(list.group?.code||"");size:list.compact?12:13
                Accessible.name:cell.entry?"打开 "+cell.entry.name+" "+cell.entry.id:text
                Row {
                    visible:!!cell.entry;anchors.centerIn:parent;spacing:4
                    DriveIcon {width:list.compact?16:20;height:width;provider:cell.entry?.provider||"other";anchors.verticalCenter:parent.verticalCenter}
                    Column {
                        Label {text:(cell.entry?.name||"")+(list.compact?"":"  ↗");font.bold:true;font.pixelSize:list.compact?12:14
                            width:Math.min(implicitWidth,Math.max(20,openButton.width-31))}
                        Label {visible:!list.compact;text:cell.entry?.id||"";font.pixelSize:11;color:root.dim;width:Math.min(implicitWidth,Math.max(20,openButton.width-31))}
                    }
                }
                Basic.ToolTip.visible:hint.hovered
                Basic.ToolTip.delay:500
                Basic.ToolTip.text:cell.entry?"打开 "+cell.entry.name+"  /  "+cell.entry.id:"复制解压码"
                HoverHandler {id:hint}
                onClicked:if(!cell.entry)root.copy(list.group.code);else catalog.openLink(cell.entry.url)
            }
            Command {
                id:copyButton;visible:list.copyLink&&!!cell.entry;symbol:"copy";hint:"复制"+(cell.entry?.name||"")+"链接"
                width:40;height:cell.height;onClicked:root.copy(cell.entry.url)
            }
        }
    }
}
