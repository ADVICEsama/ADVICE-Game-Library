import QtQuick
import QtQuick.Controls.Basic as Basic
Action {
    id: command
    required property string symbol
    property string title
    property string hint: title
    property bool stacked:false
    property int gap: 7
    property int extent: 17
    implicitWidth:stacked?Math.max(68,stackLabel.implicitWidth+20):Math.max(38,body.width+22)
    implicitHeight:stacked?60:38
    Accessible.name:hint
    HoverHandler {id:tipHot;enabled:!command.title&&!!command.hint}
    Basic.ToolTip.visible:tipHot.hovered
    Basic.ToolTip.delay:450
    Basic.ToolTip.text:hint
    Row {
        id:body;visible:!command.stacked;spacing:command.gap;anchors.centerIn:parent
        Glyph {symbol:command.symbol;width:command.extent;ink:caption.color;anchors.verticalCenter:parent.verticalCenter}
        Label {
            id:caption;visible:!!text;text:command.title;height:command.height
            font.pixelSize:command.size;font.bold:command.selected||command.pill
            color:command.selected?"#1b1e1b":command.danger&&command.color=="#bc3345"?"white":root.ink
        }
    }
    Column {
        visible:command.stacked;spacing:3;anchors.centerIn:parent
        Glyph {width:21;anchors.horizontalCenter:parent.horizontalCenter;symbol:command.symbol;ink:caption.color}
        Label {id:stackLabel;anchors.horizontalCenter:parent.horizontalCenter;text:command.title;height:19;font.pixelSize:13;font.bold:command.selected;color:caption.color}
    }
}
