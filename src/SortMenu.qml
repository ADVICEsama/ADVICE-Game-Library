import QtQuick

Item {
    id: picker
    required property var choices
    required property int current
    property int cursor: current
    readonly property bool expanded: overlay.visible
    signal picked(int choice)
    width: 148
    height: 38
    function itemAt(i) { return options.itemAt(i) }
    function positionList() {
        let p=picker.mapToItem(overlay,0,0)
        popup.x=Math.round(p.x)
        popup.y=Math.max(6,Math.min(Math.round(p.y),overlay.height-picker.height-16-choices.length*32))
    }
    function openList() {
        positionList()
        cursor=current
        overlay.visible=true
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
        Keys.onUpPressed:picker.cursor=(picker.cursor+picker.choices.length-1)%picker.choices.length
        Keys.onDownPressed:picker.cursor=(picker.cursor+1)%picker.choices.length
        Keys.onReturnPressed:picker.choose(picker.cursor)
        Keys.onSpacePressed:picker.choose(picker.cursor)
        MouseArea {anchors.fill:parent;acceptedButtons:Qt.AllButtons;onPressed:picker.dismiss();onWheel:e=>e.accepted=true}
        Rectangle {
            id:popup;transform:Arrival {shown:overlay.visible;distance:-4;durationMs:180}
            width:picker.width;height:picker.height+6+list.height
            color:"#d4d2d2"
            Rectangle {
                width:parent.width;height:picker.height;radius:height/2;color:"#a4a7a5"
                Label {x:13;height:parent.height;text:picker.choices[picker.current]||"";color:"white";font.bold:true}
                Glyph {symbol:"down";rotation:180;ink:"white";anchors.right:parent.right;anchors.rightMargin:13;anchors.verticalCenter:parent.verticalCenter}
                MouseArea {anchors.fill:parent;onClicked:picker.dismiss()}
            }
            Column {
                id:list;y:picker.height+6
                Repeater {
                    id:options;model:picker.choices
                    delegate:Rectangle {
                        required property string modelData
                        required property int index
                        readonly property bool active:picker.current===index
                        width:popup.width;height:Math.min(43,Math.max(30,Math.floor((overlay.height-popup.y-list.y-10)/picker.choices.length)))
                        color:active?"#5a5e5b":picker.cursor===index?"#ebedeb":"transparent"
                        Rectangle {visible:parent.active;x:4;width:3;height:parent.height*0.55;anchors.verticalCenter:parent.verticalCenter;color:"white"}
                        Label {height:parent.height;x:13;text:parent.modelData;font.bold:true;color:parent.active?"white":"#242725"}
                        Glyph {visible:parent.active;symbol:"check";ink:"white";anchors.right:parent.right;anchors.rightMargin:12;anchors.verticalCenter:parent.verticalCenter}
                        MouseArea {anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.PointingHandCursor
                            onEntered:picker.cursor=parent.index
                            onClicked:picker.choose(parent.index)
                        }
                    }
                }
            }
        }
    }
}
