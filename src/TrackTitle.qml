import QtQuick

// Only overflowing titles inside the actual viewport need a timeline.
// Keep the ordinary label in place while a delegate is recycled or moving.
Item {
    id:track
    property alias original:label.original
    property alias font:label.font
    required property bool inView
    readonly property real offset:roller.item?roller.item.distance:0
    GameTitle {
        id:label
        anchors.fill:parent
        visible:!roller.active
    }
    TextMetrics {
        id:measure
        font:label.font
        text:track.original
    }
    Loader {
        id:roller
        anchors.fill:parent
        active:track.visible && track.width>0 && !root.lite && root.motionMode===0
            && root.visibility!==Window.Minimized && root.visible && track.inView
            && measure.advanceWidth>track.width+2
        sourceComponent:Item {
            id:viewport
            clip:true
            readonly property real distance:-full.x
            readonly property int travel:Math.max(0,Math.ceil(measure.advanceWidth-width))
            function rewind(){
                slide.stop()
                full.x=0
                if(travel>2)slide.start()
            }
            onTravelChanged:if(slide)rewind()
            Connections {target:track;function onOriginalChanged(){viewport.rewind()}}
            Component.onCompleted:rewind()
            GameTitle {
                id:full
                original:track.original
                font:label.font
                width:viewport.width+viewport.travel+1;height:viewport.height
                elide:Text.ElideNone
            }
            SequentialAnimation {
                id:slide;loops:Animation.Infinite
                PropertyAction {target:full;property:"x";value:0}
                PauseAnimation {duration:350}
                NumberAnimation {target:full;property:"x";from:0;to:-viewport.travel;duration:Math.round(viewport.travel*1000/70)}
                PauseAnimation {duration:250}
            }
        }
    }
}
