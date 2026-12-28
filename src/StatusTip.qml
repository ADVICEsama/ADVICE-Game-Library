import QtQuick

Rectangle {
    id:notice
    property int clearance:24
    property bool blocked:false
    property string message:""
    function show(text){
        if(!text||blocked||(!root.visible))return
        if(timer.running&&message===text)return
        message=text
        timer.restart()
    }
    readonly property bool animated:!root.lite&&root.motionMode===0
    onBlockedChanged:if(blocked)timer.stop()
    Timer {id:timer;interval:2600}
    opacity:timer.running?1:0
    Behavior on opacity {
        enabled:notice.animated&&!notice.blocked
        NumberAnimation {duration:250;easing.type:Easing.BezierSpline;easing.bezierCurve:[.25,.1,.25,1,1,1]}
    }
    enabled:false;visible:!blocked&&opacity>0
    anchors.horizontalCenter:parent.horizontalCenter
    anchors.bottom:parent.bottom;anchors.bottomMargin:clearance
    width:Math.min(640,parent.width-32,Math.max(124,caption.implicitWidth+36))
    height:Math.max(38,caption.implicitHeight+16)
    radius:height/2;color:root.sheet;border.color:root.dim
    Rectangle {
        anchors.fill:parent;anchors.margins:-2;radius:height/2;border.color:"#19000000";border.width:2;color:"transparent"
    }
    Label {
        id:caption;anchors.centerIn:parent;width:parent.width-36
        font.pixelSize:13;font.weight:Font.DemiBold;text:notice.message
        horizontalAlignment:Text.AlignHCenter;wrapMode:Text.Wrap;maximumLineCount:3;lineHeight:1.4
    }
}
