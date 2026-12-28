import QtQuick
import QtQuick.Controls.Basic as Basic

// Keep the hit area fixed, including while a neighbour is expanding.
Basic.AbstractButton {
    id:tab
    required property string symbol
    required property bool selected
    required property bool folded
    readonly property bool full:!root.lite&&root.motionMode===0
    readonly property real gutter:Math.min(19,width*.24)
    property real phase:0
    property real fillAmount:0
    property real edge:0
    property real growth:0
    property bool ready:false
    readonly property bool animating:sweep.running||retire.running
    readonly property int tick:Math.min(10,Math.floor(phase*10))
    readonly property bool stripeMotion:full&&selected&&visible&&root.active&&!root.pop&&!(poster&&poster.opened)
    property int stripeOffset:0
    Timer {
        interval:125;repeat:true;running:tab.stripeMotion
        onTriggered:tab.stripeOffset=(tab.stripeOffset+1)%8
    }
    readonly property color foreground:selected?"#232923":root.ink
    hoverEnabled:true
    focusPolicy:Qt.StrongFocus
    Accessible.selected:selected
    Accessible.name:text
    Basic.ToolTip.visible:folded&&hovered
    Basic.ToolTip.text:text
    Basic.ToolTip.delay:400
    HoverHandler {cursorShape:Qt.PointingHandCursor}
    function updateMotion(animate){
        if(!ready)return
        sweep.stop()
        retire.stop()
        stripeOffset=0
        phase=fillAmount=edge=selected?1:0
        if(!full||!visible||!animate){growth=selected?1:0;return}
        if(!selected){retire.start();return}
        phase=fillAmount=edge=0
        sweep.start()
    }
    Component.onCompleted:{ready=true;updateMotion(false)}
    onSelectedChanged:updateMotion(true)
    onFullChanged:updateMotion(false)
    onVisibleChanged:updateMotion(false)
    component Ease:NumberAnimation {
        target:tab;to:1
        easing.type:Easing.BezierSpline;easing.bezierCurve:[.2,.75,.25,1,1,1]
    }
    Ease {id:retire;property:"growth";to:0;duration:180}
    ParallelAnimation {
        id:sweep
        NumberAnimation {target:tab;property:"phase";from:0;to:1;duration:300}
        Ease {property:"fillAmount";duration:246}
        SequentialAnimation {
            PauseAnimation {duration:13}
            Ease {property:"growth";duration:152}
        }
        SequentialAnimation {
            PauseAnimation {duration:246}
            Ease {property:"edge";duration:54}
        }
    }
    background:Item {
        Rectangle {
            id:stripe;visible:tab.selected
            x:-Math.min(15,tab.gutter);height:face.height;y:face.y
            width:Math.round((face.width-x+face.x)*tab.fillAmount)
            color:root.yellow;clip:true
            Image {x:tab.stripeOffset-8;width:parent.width+8;height:parent.height;fillMode:Image.Tile
                source:"data:image/svg+xml,"+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="8" height="8"><path d="M-1 1L1 -1M0 8L8 0M7 9L9 7" stroke="#343900" stroke-opacity=".22" stroke-width="1.5"/></svg>')}
        }
        Rectangle {
            id:face
            anchors.centerIn:parent
            width:Math.round(parent.width-8+tab.growth*12)
            height:Math.round(parent.height-10+tab.growth*14)
            color:tab.selected?"#f5f4f3":tab.down?root.line:tab.hovered?root.hover:root.sheet
            border.width:tab.selected?0:1;border.color:tab.visualFocus?root.ink:root.line
            Image {anchors.fill:parent;visible:tab.selected;fillMode:Image.Tile
                source:"data:image/svg+xml,"+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="6" height="6"><circle cx="3" cy="3" r=".78" fill="#667460" fill-opacity=".18"/></svg>')}
            Rectangle {anchors.right:parent.right;anchors.rightMargin:-3;width:4;height:Math.round(parent.height*tab.edge);color:root.yellow}
            Item {
                visible:tab.selected&&!tab.folded
                x:5;width:16;height:20;anchors.verticalCenter:parent.verticalCenter
                opacity:Math.max(0,Math.min(1,(tab.phase-.0435)/.0465))
                Glyph {visible:tab.tick===10;anchors.centerIn:parent;width:11;symbol:"down";rotation:-90;ink:"#30372e"}
                Label {
                    visible:tab.tick<10;anchors.centerIn:parent;font.pixelSize:12;font.bold:true;color:"#30372e"
                    text:["+","×","~","/","□","#","↗","=","?","◇",""][tab.tick]
                }
            }
            Label {visible:tab.selected&&!tab.folded&&tab.width>=125;anchors.right:parent.right;anchors.rightMargin:6;anchors.bottom:parent.bottom;anchors.bottomMargin:2
                color:"#667460";font.pixelSize:9;font.bold:true;font.family:"Consolas"
                text:tab.full?["7#X","K/4","#2?","9X/","?7K","4#2","X/9","2?7","A?L","AG/","AGL"][tab.tick]:"AGL"}
        }
        Rectangle {visible:tab.visualFocus;anchors.fill:parent;anchors.margins:3;color:"transparent";border.color:tab.foreground}
    }
    contentItem:Column {
        spacing:3;topPadding:Math.max(0,Math.round((height-(tab.folded?21:43))/2))
        Glyph {width:21;symbol:tab.symbol;ink:tab.foreground;anchors.horizontalCenter:parent.horizontalCenter
            scale:tab.down?.86:tab.hovered&&!tab.selected?1.08:1+tab.growth*.16
            Behavior on scale {enabled:tab.full&&!sweep.running&&!retire.running;NumberAnimation {duration:tab.down?70:tab.hovered?120:160;easing.type:Easing.BezierSpline;easing.bezierCurve:[.2,.75,.25,1,1,1]}}}
        Label {visible:!tab.folded;text:tab.text;anchors.horizontalCenter:parent.horizontalCenter;height:19;font.pixelSize:tab.selected?14:13;font.bold:tab.selected;color:tab.foreground}
    }
}
