import QtQuick

// Keep the outgoing catalogue still until the verified replacement is ready.
// Fast switches never create the password / import form or flash its background.
FocusScope {
    id:status
    visible:reader.visible&&reader.restoring
    anchors.fill:parent
    z:9999
    focus:visible
    onVisibleChanged:if(visible)forceActiveFocus()
    Keys.onPressed:event=>event.accepted=true
    MouseArea {anchors.fill:parent;onWheel:event=>event.accepted=true}
    Timer {
        interval:130;running:status.visible
        onRunningChanged:if(running)hint.visible=false
        onTriggered:hint.visible=true
    }
    Rectangle {
        id:hint;visible:false
        width:Math.min(224,parent.width-32);height:52;anchors.centerIn:parent
        color:root.sheet;border.color:root.line
        Rectangle {width:4;height:parent.height;color:root.yellow}
        Label {anchors.centerIn:parent;text:"正在打开游戏库…";font.bold:true}
    }
}
