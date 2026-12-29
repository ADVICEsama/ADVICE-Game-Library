import QtQuick
Item {
    id: cell
    required property var entry
    required property int row
    required property bool inView
    readonly property real titleOffset:ticker.offset
    property alias sample: thumbImage
    readonly property alias favoriteButton:starButton
    readonly property bool cover: root.mode===0||root.mode===3
    readonly property bool compact: root.mode===2
    Rectangle {
        id:card;width:cell.width-16;height:cell.height-(cell.cover?16:8)
        readonly property bool raised:hot.hovered&&!root.scrolling&&root.opened<0&&!picker.picking
        y:raised&&!root.lite&&root.motionMode===0?-1:0
        Behavior on y {enabled:!root.scrolling;ControlEase {}}
        color:root.sheet;border.color:raised?root.dim:root.line
        Rectangle {
            visible:picker.picking;anchors.fill:parent;z:12
            readonly property bool picked:visible&&picker.active(cell.entry.id)
            color:picked?"#20ffef01":"transparent";border.width:picked?3:1;border.color:picked?root.yellow:root.line
            Rectangle {
                anchors.right:parent.right;anchors.rightMargin:7;y:7;width:34;height:34
                color:parent.picked?root.yellow:root.sheet;border.color:"#20241f"
                Glyph {visible:parent.parent.picked;symbol:"check";anchors.centerIn:parent;width:21;ink:"#20241f"}
            }
            MouseArea {anchors.fill:parent;cursorShape:Qt.PointingHandCursor;onClicked:picker.toggle(cell.row)}
        }
        HoverHandler {id:hot;parent:cell;cursorShape:Qt.PointingHandCursor}
        // Restrict list previews to the cover (or the number in compact mode).
        // Never let the preview obscure the pointer while reading a title or starring a game.
        readonly property bool previewing:hot.hovered&&!starButton.over&&!picker.picking
            &&hot.point.position.x<(cell.cover?card.width:cell.compact?88:166)
            &&hot.point.position.y<card.height
        onPreviewingChanged:root.trackTile(cell,previewing)
        MouseArea {anchors.fill:parent;acceptedButtons:Qt.LeftButton|Qt.RightButton
            onClicked:mouse=>{
                if(mouse.button===Qt.RightButton)root.quickMenu(cell.row,mapToItem(root.contentItem,mouse.x,mouse.y))
                else root.show(cell.row)
            }
        }
        Rectangle {
            id:art;x:1;y:1;clip:true;visible:!cell.compact
            width:cell.cover?parent.width-2:cell.compact?0:165
            height:cell.cover?parent.height-76:parent.height-2
            color:root.hover
            Label {visible:thumbImage.status!==Image.Ready;anchors.centerIn:parent;text:cell.entry.id||"";color:root.dim;font.pixelSize:18;font.bold:true}
            Loader {
                active:demoMode;anchors.fill:parent
                sourceComponent:Rectangle {
                    gradient:Gradient {GradientStop{position:0;color:["#315873","#824450","#245857","#454e76"][cell.row%4]||"#444"} GradientStop{position:1;color:"#e4c5a3"}}
                    Rectangle {width:parent.width*0.13;height:width;radius:width/2;x:parent.width*0.64;y:parent.height*0.21;color:"#fce2ac"}
                    Repeater {model:3;delegate: Rectangle {required property int index;width:art.width*.8;height:width;x:art.width*(index*.38-.28);y:art.height*(.61+index*.1);rotation:45;color:["#637683","#465b68","#263e48"][index]}}
                }
            }
            Image {
                id:thumbImage;anchors.fill:parent;source:cell.compact?"":(cell.entry.thumb||"")
                sourceSize.width:root.lite?(cell.cover?244:164):340
                asynchronous:true;cache:true;fillMode:Image.PreserveAspectCrop
                onStatusChanged:if(benchMode){if(status===Image.Ready)root.loaded++;if(status===Image.Error)root.failed++}
            }
            CoverLight {active:card.raised;color:root.tones[cell.entry.tone||0]}
        }
        Rectangle {
            x:10;y:cell.compact?9:10;height:30;width:Math.max(60,num.implicitWidth+20);color:"#e6212428"
            Rectangle {width:3;height:parent.height;color:root.yellow}
            Label {id:num;anchors.centerIn:parent;text:"#"+(cell.entry.number||"");color:"white";font.bold:true}
            MouseArea {anchors.fill:parent;cursorShape:Qt.PointingHandCursor;onClicked:root.copy(cell.entry.number)}
        }
        Item {
            x:cell.cover?12:cell.compact?96:181
            y:cell.cover?art.height+10:cell.compact?0:17
            width:parent.width-x-(cell.cover?12:60);height:cell.compact?parent.height:58
            TrackTitle {id:ticker;inView:!root.scrolling&&root.opened<0&&!panels.opened&&!picker.picking&&cell.inView;original:cell.entry.name||"";font.bold:true;font.pixelSize:cell.compact?15:16;width:parent.width-(cell.compact?info.width+10:0);height:cell.compact?parent.height:25}
            Rectangle {
                visible:!cell.compact&&!!cell.entry.tags&&width>25;y:29;height:23
                width:Math.max(0,Math.min(tags.implicitWidth+12,parent.width-info.width-6))
                color:root.color;border.color:root.line
                Label {id:tags;x:6;height:parent.height;width:Math.max(0,parent.width-12);text:cell.entry.tags||"";font.pixelSize:13}
            }
            Label {id:info;anchors.right:parent.right;height:cell.compact?parent.height:23;y:cell.compact?0:29;width:Math.min(implicitWidth,parent.width*(cell.compact?.46:.68));font.pixelSize:13;color:root.dim;text:(cell.entry.platform||"")+"   /   "+(cell.entry.source||"")}
        }
        Action {
            id:starButton;width:32;height:32;anchors.right:parent.right;anchors.rightMargin:8;y:8
            flat:true;color:cell.entry.favorite?root.yellow:"#df202428"
            visible:!picker.picking
            enabled:visible
            activeFocusOnTab:cell.inView
            onActiveFocusOnTabChanged:if(!activeFocusOnTab&&activeFocus)focus=false
            Accessible.name:cell.entry.favorite?"取消收藏":"加入收藏"
            Accessible.checkable:true
            Accessible.checked:!!cell.entry.favorite
            Keys.onEnterPressed:event=>{if(!event.isAutoRepeat)clicked()}
            Rectangle {
                anchors.fill:parent;anchors.margins:-4;visible:starButton.activeFocus
                color:"transparent";border.width:2;border.color:"#191b19"
                Rectangle {
                    anchors.fill:parent;anchors.margins:2;color:"transparent"
                    border.width:2;border.color:root.yellow
                }
            }
            FavoriteStar {id:starIcon;gameKey:cell.entry.id||"";solid:!!cell.entry.favorite;anchors.centerIn:parent;width:18;scale:starButton.iconScale
                Behavior on scale {ControlEase {down:starButton.pushed;over:starButton.over}}
                ink:cell.entry.favorite?"#1b1e1b":"white"}
            onClicked:if(enabled)root.favorite(cell.row,starIcon)
        }
    }
}
