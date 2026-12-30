import QtQuick
import QtQuick.Controls.Basic as Basic

Column {
    id:extras
    property int expanded:0
    property bool adult:false
    property int rowHeight:50
    signal revealed(Item item)
    function reset(){
        expanded=0
        drives.fill(catalog.drives)
        note.text=catalog.profile.notice||""
        terms.text=catalog.profile.disclaimer||""
        adult=!!catalog.profile.adultOnly
    }
    function options(){
        return {drives:drives.value(),notice:note.text,disclaimer:terms.text,adultOnly:adult}
    }
    component Setting:Basic.AbstractButton {
        id:setting
        required property int index
        required property string symbol
        required property string status
        width:parent.width;height:extras.rowHeight
        Accessible.name:text+" "+status
        onClicked:{
            Qt.inputMethod.hide()
            if(index===3){extras.adult=!extras.adult;return}
            extras.expanded=extras.expanded===index?0:index
            if(extras.expanded)extras.revealed(setting)
        }
        background:Rectangle {
            color:setting.visualFocus||setting.down?root.hover:"transparent"
            Rectangle {width:parent.width;height:1;color:root.line}
        }
        contentItem:Item {
            Glyph {symbol:setting.symbol;anchors.verticalCenter:parent.verticalCenter;width:19;ink:root.dim}
            Label {x:29;height:parent.height;text:setting.text;font.bold:true;font.pixelSize:15}
            Label {width:parent.width-24;height:parent.height;horizontalAlignment:Text.AlignRight;text:setting.status;color:root.dim}
            Glyph {anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;width:16;ink:root.dim
                symbol:setting.index===3?(extras.adult?"check":"plus"):"chevronR"
                rotation:setting.index===extras.expanded?90:0}
        }
    }
    Setting {index:1;symbol:"cloud";text:"网盘入口";status:drives.records.length?"已设置 "+drives.records.length+" 个":"未设置"}
    DriveEditor {id:drives;visible:extras.expanded===1;width:parent.width;global:true;mobile:true;bottomPadding:10}
    Setting {index:2;symbol:"review";text:"公告与声明";status:note.text||terms.text?"已填写":"未填写"}
    component Paragraph:Basic.TextArea {
        width:parent.width;height:Math.max(100,contentHeight+24);wrapMode:TextEdit.Wrap
        color:root.ink;placeholderTextColor:root.dim;font.pixelSize:15;padding:10;selectByMouse:true
        Accessible.name:placeholderText
        background:Rectangle {color:root.color;border.color:parent.activeFocus?root.ink:root.line}
    }
    Column {
        width:parent.width;visible:extras.expanded===2;spacing:10;bottomPadding:12
        Label {width:parent.width;text:"只写入本次导出的文件。";color:root.dim}
        Paragraph {id:note;placeholderText:"卡片包公告（最多 500 字）"}
        Paragraph {id:terms;placeholderText:"免责声明（最多 1500 字）"}
    }
    Setting {index:3;symbol:"packSafe";text:"年龄限制";status:extras.adult?"仅限 18 岁以上":"未开启"}
}