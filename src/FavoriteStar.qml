import QtQuick

Glyph {
    id:icon
    symbol:"star"
    required property string gameKey
    readonly property bool allowed:visible&&!root.lite&&root.motionMode===0
    function pulse(added){
        beat.stop()
        if(!allowed)return
        beat.from=added?1.24:.86
        beat.duration=added?240:160
        beat.start()
    }
    onGameKeyChanged:beat.stop()
    onAllowedChanged:if(!allowed)beat.stop()
    transform:Scale {
        id:pulseScale
        origin.x:icon.width/2;origin.y:icon.height/2
        yScale:xScale
    }
    NumberAnimation {
        id:beat;target:pulseScale;property:"xScale";to:1
        easing.type:Easing.BezierSpline;easing.bezierCurve:[.2,.75,.25,1,1,1]
        onStopped:pulseScale.xScale=1
    }
}
