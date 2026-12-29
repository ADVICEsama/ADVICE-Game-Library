import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.AbstractButton {
    id:stepper
    required property int direction
    readonly property bool rightEdge:direction>0
    width:58;height:100
    x:rightEdge?parent.width-width:0
    opacity:enabled?1:.24
    hoverEnabled:true;focusPolicy:Qt.StrongFocus
    readonly property bool hot:enabled&&(hovered||visualFocus||down)
    Accessible.name:rightEdge?"下一款游戏":"上一款游戏"
    background:Item {
        Rectangle {
            anchors.centerIn:parent;width:40;height:40;radius:20;visible:stepper.hot
            color:root.yellow
        }
    }
    contentItem:Item {
        Glyph {
            anchors.centerIn:parent
            symbol:stepper.rightEdge?"chevronR":"chevronL"
            width:30;weight:2.35
            ink:stepper.hot?"#222624":root.ink
        }
    }
    HoverHandler {enabled:stepper.enabled;cursorShape:Qt.PointingHandCursor}
}
