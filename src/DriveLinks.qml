import QtQuick
import QtQuick.Controls.Basic as Basic

Flow {
    id:list
    property var group:({})
    property bool copyLink:false
    property bool compact:false
    property bool detailStyle:false
    property bool stacked:false
    readonly property var rows:group?.entries||[]
    readonly property int items:rows.length+(group?.code?1:0)
    readonly property int columns:Math.max(1,Math.min(compact?rows.length:items,compact?3:width>=630?4:width>=460?3:2))
    spacing:0
    visible:items>0
    component BrandMark: Image {
        required property string provider
        required property bool highlighted
        width:provider==="quark"||provider==="baidu"?24:18
        height:width
        mipmap:true
        source:!visible?"":highlighted?"qrc:/drives/"+provider+".png":
            "image://poster/drive/"+provider+(catalog.dark?"/dark":"/light")
    }
    function branded(provider){
        return ["quark","uc","baidu","mega","lanzou"].includes(provider)
    }
    // A phone row fits three mirrors and a code without a second set of copy buttons.
    Repeater {
        model:list.stacked?list.items:0
        Basic.AbstractButton {
            id:tile
            required property int index
            readonly property var entry:list.rows[index]
            readonly property int across:Math.max(1,Math.min(list.items,4,Math.floor(list.width/64)))
            readonly property bool hasMark:!!entry&&list.branded(entry.provider)
            readonly property string copyValue:entry?entry.url:list.group?.code||""
            property bool copied:false
            width:Math.floor(list.width/across);height:56
            focusPolicy:Qt.StrongFocus
            Accessible.name:entry?"打开 "+entry.name+" "+(entry.id||""):"复制解压码"
            Accessible.description:entry?"长按复制链接":""
            background:Rectangle {
                color:tile.down||tile.visualFocus?root.hover:"transparent"
            }
            contentItem:Column {
                spacing:2;topPadding:5
                Item {
                    width:parent.width;height:25
                    BrandMark {
                        anchors.centerIn:parent;visible:tile.hasMark
                        provider:tile.entry?.provider||"other";highlighted:tile.down||tile.visualFocus
                    }
                    DriveIcon {visible:!!tile.entry&&!tile.hasMark;anchors.centerIn:parent}
                    Label {
                        visible:!tile.entry;anchors.centerIn:parent;text:"解压码"
                        color:root.dim;font.pixelSize:12
                    }
                }
                Label {
                    width:parent.width;height:20;horizontalAlignment:Text.AlignHCenter
                    text:tile.entry?tile.entry.name:tile.copyValue
                    font.pixelSize:13;font.bold:true
                }
            }
            onPressed:copied=false
            onPressAndHold:{copied=true;root.copy(copyValue)}
            onClicked:{
                if(copied)return
                if(entry)catalog.openDrive(entry.url)
                else root.copy(copyValue)
            }
            Keys.onPressed:event=>{
                if(event.matches(StandardKey.Copy)){root.copy(copyValue);event.accepted=true}
            }
        }
    }
    Repeater {
        model:list.stacked?0:list.items
        Item {
            id:cell;required property int index
            readonly property var entry:list.rows[index]
            readonly property bool customId:!!entry?.id&&entry.id!==entry.provider
            readonly property bool codeOnly:!entry
            readonly property bool narrow:list.compact||width<160
            readonly property bool branded:list.detailStyle&&list.branded(entry?.provider)
            readonly property int inset:list.detailStyle&&!codeOnly?Math.max(2,Math.floor((width-184)/2)):list.compact?2:6
            width:list.compact&&codeOnly?list.width:Math.floor(list.width/list.columns)
            height:list.compact?34:52
            Rectangle {
                visible:!list.compact||(!cell.codeOnly&&cell.index%list.columns!==0)
                width:1;height:parent.height*.57;anchors.verticalCenter:parent.verticalCenter;color:root.line
            }
            Action {
                id:openButton
                x:cell.inset
                width:cell.width-x*2-(copyButton.visible?copyButton.width:0)
                height:cell.height-6;anchors.verticalCenter:parent.verticalCenter
                flat:true
                Accessible.name:cell.entry?"打开 "+cell.entry.name+" "+cell.entry.id:"复制解压码"
                Row {
                    visible:!!cell.entry;anchors.centerIn:parent;spacing:cell.narrow?4:list.detailStyle?8:10
                    BrandMark {
                        visible:cell.branded;anchors.verticalCenter:parent.verticalCenter
                        provider:cell.entry?.provider||"other";highlighted:openButton.over
                    }
                    DriveIcon {visible:!cell.branded;width:list.compact?17:cell.narrow||list.detailStyle?20:26;height:width;provider:cell.entry?.provider||"other";anchors.verticalCenter:parent.verticalCenter}
                    Column {
                        anchors.verticalCenter:parent.verticalCenter
                        readonly property int available:Math.max(12,openButton.width-(list.compact?23:cell.narrow?32:61))
                        Label {text:cell.entry?.name||"";font.bold:true;font.pixelSize:list.compact?12:cell.narrow?14:16
                            width:Math.min(implicitWidth,parent.available)}
                        Label {visible:!list.compact&&cell.customId;text:cell.entry?.id||"";font.pixelSize:11;color:root.dim;width:Math.min(implicitWidth,parent.available)}
                    }
                    Glyph {symbol:"share";visible:!cell.narrow;width:list.detailStyle?12:13;weight:list.detailStyle?2:2.5;ink:list.detailStyle?root.dim:root.ink;anchors.verticalCenter:parent.verticalCenter}
                }
                Row {
                    visible:cell.codeOnly;anchors.centerIn:parent;spacing:6
                    Label {text:"解压码";font.pixelSize:list.compact?12:13;color:root.dim;anchors.verticalCenter:parent.verticalCenter}
                    Rectangle {
                        width:Math.max(25,Math.min(keyLabel.implicitWidth+16,openButton.width-55));height:list.compact?21:26;color:list.detailStyle?root.hover:root.yellow
                        Label {id:keyLabel;anchors.fill:parent;horizontalAlignment:Text.AlignHCenter;text:list.group?.code||""
                            font.pixelSize:list.compact?12:15;font.bold:true;color:list.detailStyle?root.ink:"#212520"}
                    }
                }
                Basic.ToolTip {
                    visible:openButton.over
                    delay:500
                    text:cell.entry?"打开 "+cell.entry.name+"  /  "+cell.entry.id:"复制解压码 "+(list.group?.code||"")
                }
                onClicked:if(!cell.entry)root.copy(list.group.code);else catalog.openDrive(cell.entry.url)
            }
            Command {
                id:copyButton;visible:list.copyLink&&!!cell.entry;symbol:"copy";hint:"复制"+(cell.entry?.name||"")+"链接"
                flat:true;width:list.detailStyle?44:cell.narrow?30:38;height:list.detailStyle?44:40;extent:16
                anchors.right:parent.right;anchors.rightMargin:list.detailStyle?cell.inset:cell.narrow?3:10;anchors.verticalCenter:parent.verticalCenter
                onClicked:root.copy(cell.entry.url)
            }
        }
    }
}
