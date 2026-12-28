import QtQuick

Rectangle {
    id:panel
    default property alias contents:stack.data
    property bool collapsible:false
    property bool expanded:false
    property string detail
    readonly property bool open:!collapsible||expanded
    property string heading
    property string symbol
    property string marker
    property int inset:width<360?12:16
    property int gap:9
    readonly property real bodyWidth:stack.width
    width:parent.width
    implicitHeight:open?stack.y+stack.implicitHeight+inset:50
    color:root.sheet;border.color:root.line
    Rectangle {x:1;y:15;width:4;height:19;color:root.yellow}
    Row {
        x:panel.inset;y:11;height:27;spacing:8
        Glyph {symbol:panel.symbol;anchors.verticalCenter:parent.verticalCenter;width:18}
        Label {text:panel.heading;font.bold:true;font.pixelSize:16;height:27}
    }
    Label {
        anchors.right:parent.right;anchors.rightMargin:panel.inset+(panel.collapsible?32:0);y:11;height:27
        text:panel.collapsible?panel.detail:panel.marker;font.pixelSize:11;font.family:"Consolas";font.bold:true;color:root.dim
        visible:panel.width>285
    }
    Glyph {visible:panel.collapsible;symbol:"down";rotation:panel.open?180:0;width:16;y:17;anchors.right:parent.right;anchors.rightMargin:panel.inset}
    MouseArea {
        visible:panel.collapsible;width:parent.width;height:48;cursorShape:Qt.PointingHandCursor;activeFocusOnTab:true
        Accessible.role:Accessible.Button
        Accessible.name:panel.heading+(panel.expanded?"，收起":"，展开")
        onClicked:panel.expanded=!panel.expanded
        Keys.onReturnPressed:clicked(null)
        Keys.onSpacePressed:clicked(null)
        Accessible.onPressAction:panel.expanded=!panel.expanded
    }
    Rectangle {visible:panel.open;x:panel.inset;width:stack.width;height:1;y:45;color:root.line}
    Column {id:stack;visible:panel.open;x:panel.inset;y:58;width:panel.width-2*panel.inset;spacing:panel.gap}
}
