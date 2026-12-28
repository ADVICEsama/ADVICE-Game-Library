import QtQuick

// Animate compositor offsets only. Never change a scroll view's layout or model.
Translate {
    id: effect
    property int epoch: 0
    property bool shown: true
    property bool lightweight: false
    property int distance: 6
    property int durationMs: 200
    readonly property int time: root.motionMode===2 ? 0 : root.lite ? (lightweight?85:0) : root.motionMode===1 ? 115 : durationMs
    property real progress: 1
    property bool ready: false
    readonly property bool running: animation.running
    y: Math.round((1-progress)*(root.lite||root.motionMode===1?2:distance))
    property NumberAnimation animation: NumberAnimation {
        target:effect;property:"progress";from:0;to:1
        duration:effect.time;easing.type:Easing.BezierSpline;easing.bezierCurve:[0.2,0.8,0.2,1,1,1]
    }
    function play(){
        animation.stop()
        if(ready&&shown&&time>0)animation.start()
        else progress=1
    }
    onTimeChanged:if(ready){animation.stop();progress=1}
    onEpochChanged:if(ready)play()
    onShownChanged:if(ready)play()
    Component.onCompleted:{ready=true;if(shown&&epoch)play()}
}
