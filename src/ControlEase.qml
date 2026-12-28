import QtQuick

NumberAnimation {
    property bool over:false
    property bool down:false
    readonly property int mode:typeof root.motionMode==="number"?root.motionMode:0
    duration:root.lite||mode===2?0:mode===1?75:down?70:over?120:160
    easing.type:Easing.BezierSpline
    easing.bezierCurve:[.2,.75,.25,1,1,1]
}
