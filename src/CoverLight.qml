import QtQuick

Rectangle {
    id:light
    required property bool active
    anchors.bottom:parent.bottom
    width:parent.width;height:3
    Rectangle {
        visible:!root.lite
        anchors.bottom:parent.bottom;width:parent.width;height:38
        gradient:Gradient {
            GradientStop {position:0;color:Qt.alpha(light.color,0)}
            GradientStop {position:.65;color:Qt.alpha(light.color,.095)}
            GradientStop {position:.84;color:Qt.alpha(light.color,.24)}
            GradientStop {position:1;color:Qt.alpha(light.color,.55)}
        }
    }
    // The static line stays visible during scrolling. Only the active cover pays for motion.
    Loader {
        active:light.active&&light.visible&&!root.lite&&root.motionMode===0
        width:parent.width;height:38;anchors.bottom:parent.bottom
        sourceComponent:Item {
            clip:true
            NumberAnimation on opacity {from:0;to:1;duration:160;easing.type:Easing.OutCubic}
            Image {
                width:parent.width+160;height:parent.height;fillMode:Image.Tile
                // Slanted bands with a soft falloff, tiled by an exact period.
                source:"data:image/svg+xml,"+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="80" height="38"><defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop stop-color="white" stop-opacity="0"/><stop offset=".6" stop-color="white" stop-opacity=".08"/><stop offset="1" stop-color="white" stop-opacity=".38"/></linearGradient></defs><g fill="url(#g)" fill-opacity=".2"><path d="M22 0H47L33 38H8Z"/><path d="M24 0H44L30 38H10Z"/><path d="M26 0H40L26 38H12Z"/><path d="M28 0H36L22 38H14Z"/><path d="M29 0H33L19 38H15Z"/></g></svg>')
                NumberAnimation on x {from:0;to:-160;duration:4800;loops:Animation.Infinite}
            }
        }
    }
}
