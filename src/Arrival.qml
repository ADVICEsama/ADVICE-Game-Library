import QtQuick

// Animate offsets without relaying out cards or changing the scroll position.
Translate {
    id:effect
    property int epoch:0
    property bool shown:true
    property bool lightweight:false
    property bool pageEntry:false
    property bool dialog:false
    property int sequence:0
    property int distance:6
    property int durationMs:200
    property real progress:1
    property bool ready:false
    readonly property bool reduced:root.lite||root.motionMode===1
    readonly property int time:root.motionMode===2?0:root.lite?(lightweight?85:0):
        root.motionMode===1?115:dialog?180:pageEntry?230:durationMs
    readonly property bool running:animation.running
    signal departed()
    readonly property bool leaving:outgoing.running
    property real fromX:-14
    property real fromAlpha:0
    property real exitPhase:0
    readonly property real opacity:(fromAlpha+(1-fromAlpha)*progress)*(1-exitPhase)
    x:dialog?fromX*(1-progress)*(1-exitPhase)+(reduced?4:12)*exitPhase:0
    property NumberAnimation outgoing:NumberAnimation {
        target:effect;property:"exitPhase";from:0;to:1;duration:110
        easing.type:Easing.BezierSpline;easing.bezierCurve:[.55,.05,.8,.5,1,1]
        onFinished:effect.departed()
    }
    function leave(){
        if(leaving)return
        if(!dialog||time===0||root.lite){departed();return}
        animation.stop()
        outgoing.start()
    }
    y:dialog?0:(1-progress)*(pageEntry?(reduced?-3:-14):reduced?2:distance)
    property SequentialAnimation animation:SequentialAnimation {
        PauseAnimation {duration:effect.pageEntry&&!effect.reduced?Math.min(122,18*effect.sequence):0}
        NumberAnimation {
            target:effect;property:"progress";from:0;to:1
            duration:effect.time;easing.type:Easing.BezierSpline
            easing.bezierCurve:effect.dialog?[.16,1,.3,1,1,1]:effect.pageEntry?[.2,.75,.25,1,1,1]:[.2,.8,.2,1,1,1]
        }
    }
    function play(){
        // Reopening during exit must resume at the currently displayed position.
        const reverse=dialog&&shown&&leaving
        const oldX=x, oldAlpha=opacity
        animation.stop();outgoing.stop()
        fromX=reverse?oldX:(reduced?-4:-14)
        fromAlpha=reverse?oldAlpha:0
        exitPhase=0
        if(ready&&shown&&time>0){progress=0;animation.start()}
        else progress=1
    }
    onTimeChanged:if(ready){animation.stop();progress=1;if(leaving){outgoing.stop();departed()}}
    onEpochChanged:if(ready)play()
    onShownChanged:if(ready)play()
    Component.onCompleted:{ready=true;if(shown&&(epoch||pageEntry||dialog))play()}
}
