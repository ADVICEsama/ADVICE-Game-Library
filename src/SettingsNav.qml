import QtQuick
import QtQuick.Controls.Basic as Basic

Item {
    id:nav
    required property var sections
    property int current:0
    property bool compact:false
    property bool searchable:!compact
    readonly property int count:sections?sections.length:0
    readonly property int railHeight:compact?60:77
    readonly property real unit:width/Math.max(count,1)
    readonly property bool animated:root.motionMode!==2
    readonly property var results:{
        const key=find.text.trim().toLowerCase()
        const out=[]
        if(key)for(let i=0;i<count;i++)
            if((sections[i][0]+" "+sections[i][2]).toLowerCase().includes(key))out.push(i)
        return out
    }
    signal picked(int n)
    function select(i){
        if(i<0||i>=count)return
        current=i
        picked(i)
    }
    function reset(){find.clear();current=0}
    function itemAt(i){return tabs.itemAt(i)}
    implicitHeight:railHeight+(searchable?42:0)
    Rectangle {width:parent.width;height:1;color:root.line}
    Image {
        width:parent.width;height:nav.railHeight;fillMode:Image.Tile;opacity:.055
        source:"data:image/svg+xml,"+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="6" height="6"><path d="M0 6L6 0" stroke="'+root.ink+'"/></svg>')
    }
    Rectangle {width:parent.width;height:1;y:nav.railHeight-1;color:root.line}
    Item {
        id:plate;visible:width>0
        property real position:nav.current
        x:Math.round(position*nav.unit);width:Math.ceil(nav.unit);height:nav.railHeight
        Behavior on position {
            enabled:nav.visible&&nav.animated
            NumberAnimation {duration:root.lite?85:130;easing.type:Easing.BezierSpline;easing.bezierCurve:[.2,.8,.2,1,1,1]}
        }
        Image {
            anchors.fill:parent
            source:width<=0?"":"data:image/svg+xml,"+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="'+width+'" height="'+height+'"><path fill="#ffef01" stroke="#121713" stroke-width="2" d="M1 11L11 1H'+(width-1)+'V'+(height-7)+'L'+(width-7)+' '+(height-1)+'H1Z"/></svg>')
        }
        Image {anchors.fill:parent;anchors.margins:4;source:"qrc:/terrain.svg";fillMode:Image.PreserveAspectCrop;opacity:.21}
    }
    Repeater {
        id:tabs;model:nav.count
        Basic.AbstractButton {
            id:tab
            required property int index
            readonly property bool lit:Math.abs(plate.position-index)<.5
            x:Math.round(nav.unit*index);width:Math.round(nav.unit*(index+1))-x;height:nav.railHeight
            text:nav.sections[index][0];Accessible.name:text;Accessible.role:Accessible.PageTab;Accessible.selected:nav.current===index
            hoverEnabled:true;focusPolicy:Qt.StrongFocus
            onClicked:nav.select(index)
            Keys.onLeftPressed:{const n=(index+nav.count-1)%nav.count;nav.select(n);nav.itemAt(n).forceActiveFocus()}
            Keys.onRightPressed:{const n=(index+1)%nav.count;nav.select(n);nav.itemAt(n).forceActiveFocus()}
            HoverHandler {cursorShape:Qt.PointingHandCursor}
            background:Rectangle {color:root.ink;opacity:tab.hovered&&!tab.lit?.08:0}
            contentItem:Item {
                Column {anchors.centerIn:parent;spacing:nav.compact?4:7
                    Glyph {anchors.horizontalCenter:parent.horizontalCenter;symbol:nav.sections[tab.index][1]
                        width:nav.compact?20:26;weight:2.25;ink:caption.color
                        scale:!nav.animated||root.lite?1:tab.down?.86:tab.hovered||tab.visualFocus?1.08:1
                        Behavior on scale {ControlEase {over:tab.hovered||tab.visualFocus;down:tab.down}}
                    }
                    Label {id:caption;text:tab.text;anchors.horizontalCenter:parent.horizontalCenter
                        font.pixelSize:nav.compact?11:13;font.bold:tab.lit;color:tab.lit?"#171c16":tab.hovered?root.ink:root.dim}
                }
                Rectangle {visible:tab.visualFocus;anchors.horizontalCenter:parent.horizontalCenter;y:parent.height-6;width:24;height:2;color:root.ink}
            }
        }
    }
    Item {
        visible:nav.searchable;y:nav.railHeight;width:parent.width;height:42
        Glyph {symbol:"search";x:6;y:12;ink:root.dim}
        Basic.TextField {
            id:find;x:30;width:Math.max(0,parent.width-202);height:41
            placeholderText:"搜索设置";placeholderTextColor:root.dim;color:root.ink;font.pixelSize:13
            background:Item {}
            selectByMouse:true;maximumLength:64
            onTextEdited:if(nav.results.length)nav.select(nav.results[0])
            onAccepted:if(nav.results.length)nav.select(nav.results[(nav.results.indexOf(nav.current)+1)%nav.results.length])
            Keys.onEscapePressed:{clear();nav.forceActiveFocus()}
        }
        Label {anchors.right:parent.right;anchors.rightMargin:41;height:41;text:find.text?(nav.results.length?nav.results.length+" 个分类  ·  回车切换":"没有匹配的设置"):"";color:root.dim;font.pixelSize:12}
        Command {anchors.right:parent.right;visible:!!find.text;symbol:"close";hint:"清空搜索";flat:true;onClicked:{find.clear();find.forceActiveFocus()}}
        Rectangle {width:parent.width;height:1;y:41;color:find.activeFocus?root.ink:root.line}
    }
}
