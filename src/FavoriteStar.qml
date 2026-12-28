import QtQuick

Glyph {
    id:icon
    symbol:"star"
    required property string gameKey
    property bool adding:false
    property real seconds:0
    function pulse(added){
        adding=added
        beat.restart()
    }
    onGameKeyChanged:beat.stop()
    onVisibleChanged:if(!visible)beat.stop()
    readonly property bool allowed:!root.lite&&root.motionMode===0
    onAllowedChanged:if(!allowed)beat.stop()
    NumberAnimation {
        id:beat;target:icon;property:"seconds";from:0
        to:icon.adding?2.25:.7;duration:to*1000
    }
    transform:Scale {
        origin.x:icon.width/2;origin.y:icon.height/2
        yScale:xScale
        xScale:{
            if(!beat.running)return 1
            const t=icon.seconds
            const down=1-.07*Math.exp(-9*t)*Math.cos(16*t)
            if(!icon.adding)return down*(1-.12*Math.exp(-10*t)*Math.sin(14*t+.6))
            const delay=t-.9, phase=delay%1.15
            const echo=delay>0?.075*Math.exp(-7*phase)*Math.sin(15*phase)*Math.min(1,delay*3):0
            return down*(1+.42*Math.exp(-6.5*t)*Math.sin(17*t)+Math.max(0,echo))
        }
    }
}
