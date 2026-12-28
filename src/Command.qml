import QtQuick
import QtQuick.Controls.Basic as Basic
Action {
    id: command
    required property string symbol
    property string title
    property string hint: title
    property bool stacked:false
    property real contentProgress:1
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
        anchors.verticalCenterOffset:Math.round((command.contentProgress-1)*6)
        opacity:.25+.75*command.contentProgress
        Glyph {symbol:command.symbol;width:command.extent;scale:command.iconScale;opacity:command.pushed?.72:1
            Behavior on scale {ControlEase {over:command.over;down:command.pushed}}
            Behavior on opacity {ControlEase {over:command.over;down:command.pushed}}
            ink:caption.color;anchors.verticalCenter:parent.verticalCenter}
        Label {
            id:caption;visible:!!text;text:command.title;height:command.height
            font.pixelSize:command.size;font.bold:command.selected||command.pill
            color:command.selected?"#1b1e1b":command.danger&&command.color=="#bc3345"?"white":root.ink
        }
    }
    Column {
        visible:command.stacked;spacing:3;anchors.centerIn:parent
        anchors.verticalCenterOffset:Math.round((command.contentProgress-1)*6)
        opacity:.25+.75*command.contentProgress
        Glyph {width:21;scale:command.iconScale;opacity:command.pushed?.72:1
            Behavior on scale {ControlEase {over:command.over;down:command.pushed}}
            Behavior on opacity {ControlEase {over:command.over;down:command.pushed}}
            anchors.horizontalCenter:parent.horizontalCenter;symbol:command.symbol;ink:caption.color}
        Label {id:stackLabel;anchors.horizontalCenter:parent.horizontalCenter;text:command.title;height:19;font.pixelSize:13;font.bold:command.selected;color:caption.color}
    }
}
