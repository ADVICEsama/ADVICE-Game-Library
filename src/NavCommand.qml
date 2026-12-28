import QtQuick

// Move the contents only. The hit rectangle stays aligned with its neighbours.
Command {
    id:nav
    required property bool current
    property bool ready:false
    readonly property bool canEnter:visible&&current&&root.motionMode===0&&!root.lite
    Accessible.role:Accessible.PageTab
    Accessible.selected:current
    Component.onCompleted:ready=true
    onCanEnterChanged:if(ready&&!canEnter){enter.stop();contentProgress=1}
    onCurrentChanged:if(ready&&current&&visible&&root.motionMode===0&&!root.lite){
        enter.stop()
        contentProgress=0
        enter.start()
    }
    NumberAnimation {
        id:enter;target:nav;property:"contentProgress";from:0;to:1
        duration:180;easing.type:Easing.BezierSpline
        easing.bezierCurve:[.2,.75,.25,1,1,1]
    }
}
