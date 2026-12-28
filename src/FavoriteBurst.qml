import QtQuick

// One short-lived effect per window. Never retain a recycled delegate.
Loader {
    id:burst
    z:9000;active:false;enabled:false
    readonly property bool allowed:root.motionMode!==2&&!root.lite
    property real unit:1
    function play(anchor,added){
        active=false
        if(!allowed||!anchor||!anchor.visible)return
        if(anchor.pulse && root.motionMode===0)anchor.pulse(added)
        if(!added)return
        const p=anchor.mapToItem(parent,anchor.width/2,anchor.height/2)
        x=p.x;y=p.y
        unit=Math.max(.75,Math.min(1.2,Math.min(anchor.width,anchor.height)/32))
        active=true
    }
    onAllowedChanged:if(!allowed)active=false
    sourceComponent:Item {
        id:field
        property real age:0
        readonly property bool full:root.motionMode===0
        NumberAnimation on age {
            from:0;to:field.full?2.25:.32;duration:field.full?2250:320
            onFinished:burst.active=false
        }
        Image {
            visible:field.full&&field.age<1.2
            width:180*burst.unit;height:width;x:-width/2;y:x
            source:"data:image/svg+xml,"+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="180" height="180"><defs><radialGradient id="sun"><stop stop-color="#ffef01"/><stop offset=".55" stop-color="#ffef01" stop-opacity=".25"/><stop offset="1" stop-color="#ffef01" stop-opacity="0"/></radialGradient></defs><circle fill="url(#sun)" cx="90" cy="90" r="90"/></svg>')
            opacity:visible?.34*Math.exp(-3.4*field.age):0
            scale:visible?1-46/90*Math.pow(Math.max(0,1-field.age/.6),3):1
        }
        Rectangle {
            readonly property real remaining:Math.pow(Math.max(0,1-field.age/(field.full?.55:.32)),3)
            width:52*burst.unit;height:width;x:-width/2;y:x
            radius:width/2;color:"transparent";border.color:"#ffe765"
            border.width:Math.max(1,(2.6*remaining+.3)*burst.unit)
            opacity:.7*remaining;scale:1-17/26*remaining
        }
        Repeater {
            model:field.full?26:0
            Item {
                id:particle
                required property int index
                readonly property bool dot:index>=18
                readonly property real angle:(Math.random()-.5)*1.9+(Math.random()-.5)*.4
                readonly property real speed:dot?150+215*Math.random():135+200*Math.random()
                readonly property real delay:Math.random()*.09
                readonly property real life:dot?.9+.8*Math.random():1.25+.9*Math.random()
                readonly property real gravity:10+24*Math.random()
                readonly property real wobble:2+Math.random()*2.5
                readonly property real sway:2+5*Math.random()
                readonly property real phase:Math.random()*6.28
                readonly property color tint:["#ffd440","#ffef01","#ffef01","#d99e0d"][index%4]
                readonly property real t:Math.max(0,field.age-delay)
                readonly property real u:Math.min(1,t/life)
                readonly property real travel:(1-Math.exp(-3.3*t))/3.3
                visible:t>0&&u<1
                x:burst.unit*(Math.sin(angle)*speed*travel+Math.sin(wobble*t+phase)*sway*Math.min(1,t/.8))
                y:burst.unit*(-Math.cos(angle)*speed*travel+gravity*(t-travel)-6*t)
                rotation:Math.sin(t*wobble*.8+phase)*13+angle*22
                opacity:Math.min(1,(1-u)*3.2)*(dot?.85:1)
                scale:burst.unit*(1-Math.pow(1-Math.min(1,t/.10),3))*(dot?1-.6*u:Math.pow(1-u,1.15))
                Loader {
                    anchors.centerIn:parent
                    sourceComponent:particle.dot?spark:star
                    Component {id:spark;Rectangle {width:2+Math.random();height:width;radius:width/2;color:particle.tint}}
                    Component {id:star;Glyph {symbol:"star";width:7+Math.floor(Math.random()*9);solid:true;ink:particle.tint}}
                }
            }
        }
    }
}
