import QtQuick
import QtQuick.Controls.Basic as Basic

Rectangle {
    id:track
    required property var choices
    required property int current
    signal picked(int choice)
    width:parent.width;implicitHeight:40;height:implicitHeight
    radius:height/2;color:Qt.alpha(root.ink,.23)
    readonly property real unit:width/Math.max(1,choices.length)
    readonly property bool animate:visible&&!root.lite&&root.motionMode===0
    Rectangle {
        id:thumb
        property real position:track.current
        x:Math.round(position*track.unit);width:Math.round(track.unit)
        height:parent.height;radius:height/2;color:"#ececec"
        Behavior on position {
            enabled:track.animate
            NumberAnimation {duration:240;easing.type:Easing.BezierSpline;easing.bezierCurve:[.2,.75,.25,1,1,1]}
        }
    }
    Repeater {
        id:options;model:track.choices
        Basic.AbstractButton {
            id:choice
            required property int index
            required property string modelData
            readonly property bool selected:track.current===index
            text:modelData;Accessible.selected:selected
            x:Math.round(track.unit*index);width:Math.round(track.unit*(index+1))-x;height:track.height
            onClicked:track.picked(index)
            focusPolicy:Qt.StrongFocus
            HoverHandler {id:hot;cursorShape:Qt.PointingHandCursor}
            function move(delta){
                const next=(index+delta+options.count)%options.count
                options.itemAt(next).forceActiveFocus(Qt.TabFocusReason)
                track.picked(next)
            }
            Keys.onLeftPressed:move(-1)
            Keys.onRightPressed:move(1)
            background:Rectangle {
                radius:height/2
                color:choice.down?"#22000000":hot.hovered&&!choice.selected?"#19ffffff":"transparent"
                border.color:choice.visualFocus?root.ink:"transparent"
                border.width:2
            }
            contentItem:Label {
                text:choice.text
                horizontalAlignment:Text.AlignHCenter
                font.pixelSize:track.width<300?13:15;font.weight:Font.DemiBold
                color:choice.selected?"#333333":root.ink
                Behavior on color {enabled:track.animate;ColorAnimation {duration:180;easing.type:Easing.BezierSpline;easing.bezierCurve:[.25,.1,.25,1,1,1]}}
            }
        }
    }
}
