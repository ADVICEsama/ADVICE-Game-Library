import QtQuick

// Change content in place. Never move the navigation buttons or reset the modal backdrop.
Translate {
    id:turn
    property real fraction:1
    property int direction:0
    readonly property bool full:root.motionMode===0&&!root.lite
    readonly property real alpha:1-(1-fraction)*.42
    x:direction*(1-fraction)*16
    property NumberAnimation travel:NumberAnimation {
        target:turn;property:"fraction";from:0;to:1;duration:180
        easing.type:Easing.BezierSpline;easing.bezierCurve:[.16,1,.3,1,1,1]
    }
    function run(delta){
        travel.stop()
        direction=delta
        fraction=1
        if(full&&direction){fraction=0;travel.start()}
    }
    onFullChanged:if(!full&&travel)run(0)
}
