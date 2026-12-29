import QtQuick

// One non-interactive overlay per window. Only the star's position is sampled.
Loader {
    id:burst
    z:9000;active:false;enabled:false
    readonly property bool allowed:root.motionMode!==2&&!root.lite
    property real unit:1
    function play(anchor,added){
        active=false
        if(!allowed||!anchor||!anchor.visible||!catalog.systemMotionAllowed())return
        if(anchor.pulse&&root.motionMode===0)anchor.pulse(added)
        if(!added)return
        const p=anchor.mapToItem(parent,anchor.width/2,anchor.height/2)
        x=p.x;y=p.y
        unit=Math.max(.75,Math.min(1.2,Math.min(anchor.width,anchor.height)/32))
        active=true
    }
    onAllowedChanged:if(!allowed)active=false
    sourceComponent:Item {
        id:field
        readonly property bool full:root.motionMode===0
        onFullChanged:if(burst.item===field)burst.active=false
        property real phase:0
        NumberAnimation on phase {
            from:0;to:1;duration:field.full?270:160
            onFinished:burst.active=false
        }
        Rectangle {
            width:56*burst.unit;height:width;x:-width/2;y:x
            radius:width/2;color:"transparent";border.color:"#ffe765";border.width:2
            opacity:.8*(1-field.phase)
            scale:field.full?.52+.48*field.spread:.74
        }
        property real spread:0
        NumberAnimation on spread {
            running:field.full;from:0;to:1;duration:240
            easing.type:Easing.BezierSpline;easing.bezierCurve:[.2,.75,.25,1,1,1]
        }
        Repeater {
            model:field.full?8:0
            Glyph {
                id:parentStar
                required property int index
                readonly property bool accent:index%2===0
                readonly property real angle:index*Math.PI/4
                readonly property real reach:(accent?48:36)*burst.unit
                symbol:"star";solid:true;ink:accent?"#ffcc19":"#ffef01"
                width:accent?10:7;x:-width/2;y:-height/2
                transform:Translate {
                    x:Math.cos(parentStar.angle)*parentStar.reach*field.spread
                    y:Math.sin(parentStar.angle)*parentStar.reach*field.spread
                }
                scale:burst.unit*(1-.55*field.phase)
                opacity:Math.min(1,field.phase*10,2*(1-field.phase))
            }
        }
    }
}
