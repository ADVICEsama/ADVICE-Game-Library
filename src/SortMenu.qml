import QtQuick

Item {
    id: picker
    required property var choices
    required property int current
    property int cursor: current
    property bool above:false
    property real room:0
    readonly property int rowHeight:Math.max(32,Math.min(44,Math.floor((room-12)/Math.max(1,choices.length))))
    readonly property bool animate:!root.lite&&root.motionMode===0
    function focusOption(i){
        if(!choices.length)return
        cursor=(i+choices.length)%choices.length
        const top=cursor*rowHeight
        if(top<scroller.contentY)scroller.contentY=top
        else if(top+rowHeight>scroller.contentY+scroller.height)
            scroller.contentY=top+rowHeight-scroller.height
    }
    readonly property bool expanded: overlay.visible
    signal picked(int choice)
    width: 148
    height: 38
    function itemAt(i) { return options.itemAt(i) }
    function positionList() {
        let p=picker.mapToItem(overlay,0,0)
        popup.x=Math.max(0,Math.min(overlay.width-popup.width,Math.round(p.x)))
        popup.y=Math.round(p.y)
        const below=overlay.height-popup.y-picker.height-8
        const upper=popup.y-8
        above=below<choices.length*44+12 && upper>below
        room=Math.max(0,above?upper:below)
        focusOption(current)
    }
    function openList() {
        if(!choices.length)return
        positionList()
        overlay.visible=true
        if(animate)reveal.restart()
        else curtain.progress=1
        overlay.forceActiveFocus()
    }
    function dismiss() { overlay.visible=false; trigger.forceActiveFocus() }
    function choose(i) {
        picker.picked(i)
        dismiss()
    }
    onVisibleChanged:if(!visible)overlay.visible=false
    onEnabledChanged:if(!enabled)overlay.visible=false
    Connections {
        target:root
        function onWidthChanged(){if(picker.expanded)Qt.callLater(picker.positionList)}
        function onHeightChanged(){if(picker.expanded)Qt.callLater(picker.positionList)}
    }
    Action {
        id:trigger;anchors.fill:parent;pill:true;alignLeft:true
        text:picker.choices[picker.current]||"";size:14
        onClicked:picker.openList()
        Keys.onDownPressed:picker.openList()
        Glyph {symbol:"down";anchors.right:parent.right;anchors.rightMargin:13;anchors.verticalCenter:parent.verticalCenter}
    }
    Item {
        id:overlay;parent:root.contentItem;anchors.fill:parent;visible:false;z:70
        Keys.onEscapePressed:picker.dismiss()
        Keys.onUpPressed:picker.focusOption(picker.cursor-1)
        Keys.onDownPressed:picker.focusOption(picker.cursor+1)
        Keys.onReturnPressed:picker.choose(picker.cursor)
        Keys.onSpacePressed:picker.choose(picker.cursor)
        MouseArea {anchors.fill:parent;acceptedButtons:Qt.AllButtons;onPressed:picker.dismiss();onWheel:e=>e.accepted=true}
        Item {
            id:popup;width:picker.width;height:picker.height
            Item {
                id:curtain
                property real progress:1
                readonly property int extent:Math.min(picker.room,picker.choices.length*picker.rowHeight+12)
                width:parent.width;height:Math.round(extent*progress);clip:true
                y:picker.above?-height:picker.height
                opacity:progress
                NumberAnimation {
                    id:reveal;target:curtain;property:"progress";from:0;to:1
                    duration:picker.animate?150:0
                    easing.type:Easing.BezierSpline;easing.bezierCurve:[0,0,.58,1,1,1]
                }
                Rectangle {
                    y:picker.above?parent.height-height:0
                    width:parent.width;height:curtain.extent
                    color:"#d4d2d2";border.color:"#8b8b8b"
                    Flickable {
                        id:scroller;x:1;y:picker.above?3:9;width:parent.width-2;height:Math.max(0,parent.height-12)
                        clip:true;contentHeight:picker.choices.length*picker.rowHeight
                        boundsBehavior:Flickable.StopAtBounds
                        Column {
                            Repeater {
                                id:options;model:picker.choices
                                delegate:Rectangle {
                                    id:option
                                    required property string modelData
                                    required property int index
                                    readonly property bool active:picker.current===index
                                    readonly property bool focused:picker.cursor===index
                                    width:scroller.width;height:picker.rowHeight
                                    color:active?"#5b5d5b":focused?"#bababa":"transparent"
                                    Rectangle {visible:option.active||option.focused;x:option.active?3:0;width:3;height:option.active?parent.height*.5:parent.height;anchors.verticalCenter:parent.verticalCenter;color:"white"}
                                    Rectangle {anchors.bottom:parent.bottom;width:parent.width;height:1;color:"#aaaaaa"}
                                    Label {height:parent.height;x:14;width:parent.width-44;text:option.modelData;font.bold:true;color:option.active?"white":"#242725"}
                                    Glyph {visible:option.active;symbol:"check";ink:"white";anchors.right:parent.right;anchors.rightMargin:10;anchors.verticalCenter:parent.verticalCenter}
                                    MouseArea {anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.PointingHandCursor
                                        onPositionChanged:picker.cursor=option.index
                                        onClicked:picker.choose(option.index)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Rectangle {width:parent.width;height:parent.height/2;y:picker.above?0:height;color:"#d4d2d2";opacity:curtain.progress}
            Rectangle {
                anchors.fill:parent;radius:height/2;color:"#a4a7a5"
                Label {x:13;width:parent.width-42;height:parent.height;text:picker.choices[picker.current]||"";color:"white";font.bold:true}
                Glyph {symbol:"down";rotation:curtain.progress*180;ink:"white";anchors.right:parent.right;anchors.rightMargin:13;anchors.verticalCenter:parent.verticalCenter}
                MouseArea {anchors.fill:parent;onClicked:picker.dismiss()}
            }
        }
    }
}
