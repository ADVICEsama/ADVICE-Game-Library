import QtQuick
Rectangle {
    id: btn
    property string text
    property string icon:""
    property bool selected: false
    property bool flat: false
    property bool pill: false
    property bool danger: false
    property int size: 14
    property bool alignLeft: false
    signal clicked()
    implicitHeight: 38
    implicitWidth: Math.max(38, caption.implicitWidth+26+(icon?20:0))
    radius: pill ? height/2 : 0
    color: mouse.pressed ? root.dim : mouse.containsMouse && danger ? "#bc3345" :
        selected ? root.yellow : mouse.containsMouse ? root.hover : flat ? "transparent" : root.sheet
    border.width: selected && !pill ? 1 : flat || selected ? 0 : 1
    border.color: selected && !pill ? "#191b19" : root.line
    opacity: enabled?1:0.45
    Behavior on color {ColorAnimation {duration: root.lite?0:typeof root.motionMode!=="undefined"?[90,50,0][root.motionMode]:catalog.motion===2?0:catalog.simple?50:90}}
    Label {
        id: caption
        anchors.fill: parent
        anchors.leftMargin: btn.icon?23:btn.alignLeft?12:2
        anchors.rightMargin: 2
        horizontalAlignment: btn.alignLeft?Text.AlignLeft:Text.AlignHCenter
        font.pixelSize: btn.size
        font.bold: btn.selected || btn.pill
        text: btn.text
        color: mouse.pressed || (mouse.containsMouse && btn.danger) ? "#ffffff" : btn.selected?"#191b19":root.ink
    }
    Loader {
        active:!!btn.icon
        x:8;anchors.verticalCenter:parent.verticalCenter
        sourceComponent:Component {Text {text:btn.icon;font.family:"Segoe UI Symbol";font.pixelSize:15;color:caption.color;renderType:Text.NativeRendering}}
    }
    activeFocusOnTab: true
    Keys.onSpacePressed: clicked()
    Keys.onReturnPressed: clicked()
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: clicked()
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
