import QtQuick
import QtQuick.Window

// Use screen coordinates, since the left and top edges move with the window.
Item {
    id:frame
    required property Window host
    anchors.fill:parent
    z:1000
    visible:host.visibility===Window.Windowed
    Repeater {
        model:[Qt.LeftEdge,Qt.RightEdge,Qt.TopEdge,Qt.BottomEdge,Qt.LeftEdge|Qt.TopEdge,Qt.LeftEdge|Qt.BottomEdge,Qt.RightEdge|Qt.TopEdge,Qt.RightEdge|Qt.BottomEdge]
        MouseArea {
            required property int modelData
            readonly property bool leftSide:!!(modelData&Qt.LeftEdge)
            readonly property bool topSide:!!(modelData&Qt.TopEdge)
            readonly property bool horizontal:leftSide||!!(modelData&Qt.RightEdge)
            readonly property bool vertical:topSide||!!(modelData&Qt.BottomEdge)
            readonly property bool corner:horizontal&&vertical
            width:horizontal?(corner?14:7):frame.width
            height:vertical?(corner?14:7):frame.height
            x:horizontal&&!leftSide?frame.width-width:0
            y:vertical&&!topSide?frame.height-height:0
            cursorShape:corner?(leftSide===topSide?Qt.SizeFDiagCursor:Qt.SizeBDiagCursor):horizontal?Qt.SizeHorCursor:Qt.SizeVerCursor
            preventStealing:true
            hoverEnabled:true
            property point origin
            property rect initial
            onPressed:event=>{
                origin=mapToGlobal(event.x,event.y)
                initial=Qt.rect(frame.host.x,frame.host.y,frame.host.width,frame.host.height)
            }
            onPositionChanged:event=>{
                if(!pressed)return
                let p=mapToGlobal(event.x,event.y),w=frame.host
                if(horizontal){
                    w.width=Math.max(w.minimumWidth,initial.width+Math.round((p.x-origin.x)*(leftSide?-1:1)))
                    if(leftSide)w.x=initial.x+initial.width-w.width
                }
                if(vertical){
                    w.height=Math.max(w.minimumHeight,initial.height+Math.round((p.y-origin.y)*(topSide?-1:1)))
                    if(topSide)w.y=initial.y+initial.height-w.height
                }
            }
        }
    }
}
