import QtQuick

// Occupy the free space in the header. Never cover fields or intercept a click.
Item {
    id:ribbon
    required property bool dirty
    readonly property bool full:!root.lite&&root.motionMode===0
    readonly property bool moving:full&&root.active&&!root.pop
    enabled:false;height:40
    visible:opacity>0
    opacity:dirty?1:0
    Behavior on opacity {enabled:ribbon.full&&!ribbon.dirty;NumberAnimation {duration:150;easing.type:Easing.OutQuad}}
    property real reveal:1
    onDirtyChanged:{
        unfold.stop()
        if(dirty&&full)unfold.start()
        else if(dirty)reveal=1
    }
    onFullChanged:if(!full&&unfold){unfold.stop();reveal=1}
    SequentialAnimation {
        id:unfold
        PropertyAction {target:ribbon;property:"reveal";value:0}
        PauseAnimation {duration:38}
        NumberAnimation {
            target:ribbon;property:"reveal";to:1;duration:152
            easing.type:Easing.BezierSpline;easing.bezierCurve:[.18,.75,.25,1,1,1]
        }
    }
    Item {
        anchors.centerIn:parent;clip:true;width:parent.width;height:Math.round(1+18*ribbon.reveal)*2
        Rectangle {
            width:parent.width;height:38;anchors.centerIn:parent
            gradient:Gradient {
                orientation:Gradient.Horizontal
                GradientStop {position:0;color:"#006f2020"}
                GradientStop {position:.18;color:"#b8782222"}
                GradientStop {position:.39;color:"#db7d2323"}
                GradientStop {position:.61;color:"#db7d2323"}
                GradientStop {position:.82;color:"#b8782222"}
                GradientStop {position:1;color:"#006f2020"}
            }
            Loader {
                anchors.fill:parent;active:ribbon.visible&&ribbon.full
                sourceComponent:Item {
                    Image {
                        anchors.fill:parent;fillMode:Image.Tile
                        source:"data:image/svg+xml,"+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="32" height="38"><path stroke="#ffd9cd" stroke-opacity=".09" stroke-width="5" d="M-14 38L24 0M18 38L56 0"/></svg>')
                    }
                    Image {
                        width:parent.width+96;height:parent.height;fillMode:Image.Tile;opacity:0
                        source:"data:image/svg+xml,"+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="96" height="38"><path fill="none" stroke="#ffe6df" stroke-width="1.6" d="M35 6H53L60 13V32H35ZM40 6V15H53V6M42 32V22H54V32M12 16L16 20 12 24M77 16L81 20 77 24"/></svg>')
                        SequentialAnimation on opacity {
                            PauseAnimation {duration:190}
                            NumberAnimation {to:.12;duration:300}
                        }
                        NumberAnimation on x {from:-96;to:0;duration:10000;loops:Animation.Infinite;paused:!ribbon.moving}
                    }
                }
            }
            Rectangle {
                anchors.centerIn:parent;height:38;width:Math.min(224,parent.width);color:"#a12828"
                border.color:"#80330f0f"
                Row {
                    anchors.centerIn:parent;spacing:12
                    Glyph {symbol:"save";width:19;ink:"#fff3ed";anchors.verticalCenter:parent.verticalCenter}
                    Label {height:28;text:"有未保存的修改";font.bold:true;color:"#fff3ed"}
                }
            }
        }
    }
}
