import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic as Basic

Window {
    id: root
    visible:true; width:836; height:554; minimumWidth:670; minimumHeight:530
    flags:Qt.Window|Qt.FramelessWindowHint
    property bool managing:false
    title:Qt.application.displayName+(managing?" · 选择游戏库":"")
    function openManager(){issue="";managing=true;pick(setup.recent?1:0)}
    function backHome(){if(!busy){packPassword.clear();packPath="";issue="";managing=false;picker.forceActiveFocus()}}
    Shortcut {sequence:"Escape";enabled:!root.busy;onActivated:if(root.matches.length)root.matches=[];else if(root.managing)root.backHome();else root.close()}
    color:"#e6e8e2"
    readonly property color sheet:"#f6f7f3"
    readonly property color ink:"#1b221f"
    readonly property color line:"#bcc3b9"
    readonly property color hover:"#e3e6df"
    readonly property color dim:"#57635b"
    readonly property color yellow:"#ffed00"
    readonly property bool lite:setup.lite
    readonly property int motionMode:setup.motion
    property bool busy:false
    property string issue:""
    property int mode:setup.recent?1:0
    function submit(){
        issue="";busy=true
        if(mode===4)setup.start(4,folder.text,nameField.text,packPath,packPassword.text)
        else setup.start(mode,folder.text,nameField.text,oldPath.text)
    }
    function pick(n){
        mode=n;issue="";folder.text=n===1?setup.recent:setup.suggested
        nameField.text=["我的游戏库","","旧库副本","示例游戏库"][n]
        folder.cursorPosition=0
    }
    onClosing:e=>{e.accepted=!busy;if(!busy)setup.canceled()}
    property string packPath:""
    property bool lockedPack:false
    property bool recentList:false
    property var matches:[]
    onMatchesChanged:if(!matches.length)recentList=false
    Connections {
        target:setup
        function onFailed(error){root.busy=false;root.issue=error}
        function onEditPack(path,locked){
            root.mode=4;root.packPath=path;root.lockedPack=locked;root.managing=true;root.busy=false;root.issue=""
            folder.text=setup.suggested;folder.cursorPosition=0
            nameField.text=path.split(/[\/\\]/).pop().replace(/\.(mmcards|mmpack)$/i,"").slice(0,21)+"-编辑-"+Qt.formatTime(new Date(),"hhmmss")
            packPassword.clear()
            if(locked)packPassword.forceActiveFocus()
        }
        function onChoices(paths){root.busy=false;root.matches=paths}
    }
    Rectangle {width:parent.width;height:4;color:root.yellow
        Rectangle {x:parent.width/2;width:parent.width/4;height:4;color:"#00cdf7"}
        Rectangle {x:parent.width*.75;width:parent.width/4;height:4;color:"#f04ee9"}
    }
    MouseArea {width:parent.width;height:68;onPressed:root.startSystemMove()}
    Row {x:28;y:21;spacing:12
        Image {width:32;height:32;source:"qrc:/app.png"}
        Label {text:Qt.application.displayName;height:32;font.bold:true;font.pixelSize:20}
        Label {text:root.managing?"管理端   /   V5.1":(Qt.application.displayName==="猫猫游戏库"?"ADVICE's Game Library   /   V5.1":"V5.1   /   ALPHA");height:32;color:root.dim;font.pixelSize:12}
    }
    Row {anchors.right:parent.right;anchors.rightMargin:12;y:17
        Command {symbol:"minimize";hint:"最小化";flat:true;onClicked:root.showMinimized()}
        Command {symbol:"close";hint:"退出";flat:true;danger:true;enabled:!root.busy;onClicked:root.close()}
    }
    component Input:Basic.TextField {
        height:40;selectByMouse:true;padding:10;color:root.ink;font.pixelSize:14
        background:Rectangle {color:"#ffffff";border.color:parent.activeFocus?root.ink:root.line}
    }
    component Browse:Command {
        required property var field
        symbol:"source";title:"选择文件夹";height:40;width:118
        onClicked:{field.text=setup.browse(field.text);field.cursorPosition=0}
    }
    Rectangle {
        visible:root.managing
        transform:Arrival {id:setupIn;shown:root.managing;pageEntry:true}
        opacity:setupIn.progress
        anchors.fill:parent;anchors.margins:28;anchors.topMargin:70
        color:root.sheet;border.color:root.line
        Column {
            x:24;y:19;width:parent.width-48;spacing:11;enabled:!root.busy
            Row {spacing:10
                Command {symbol:"prev";title:"返回";height:28;onClicked:root.backHome()}
                Rectangle {width:4;height:28;color:root.yellow}
                Label {height:28;font.pixelSize:19;font.bold:true;text:root.mode===4?"编辑卡片包":"选择游戏库"}
                Command {flat:true;symbol:"clock";title:"最近的源库";height:28;visible:root.mode!==4&&setup.sources.length>0;onClicked:{root.pick(1);root.matches=setup.sources;root.recentList=true}}
            }
            Row {width:parent.width;visible:root.mode!==4
                Repeater {model:["新建游戏库","打开已有","复制旧库","体验示例"]
                    Action {required property int index; required property string modelData
                        width:Math.floor(parent.width/4);text:modelData;selected:root.mode===index;onClicked:root.pick(index)}
                }
            }
            Label {visible:root.mode===4;width:parent.width;height:23;font.bold:true;elide:Text.ElideMiddle;text:root.packPath}
            Label {width:parent.width;height:41;wrapMode:Text.Wrap;color:root.dim
                text:["新建一个空白库。你可以离线添加游戏、导入表格和制作分享卡片。",
                      "打开原来的 V5 源库，编辑后重新导出 .mmcards。请选择包含 data 和 site 的文件夹。",
                      "复制游戏资料、管理员备注及封面。原库保持不变。设置、凭据、草稿、回收站和备份不复制。",
                      "创建一个独立的体验库，包含三款虚构游戏。",
                      "从完整包创建可编辑的本地源库，原包不变。副本文件夹不加密，请妥善保管。只包含发布时提供的资料与图片，保留原库标识。"][root.mode]}
            Input {id:packPassword;objectName:"sourcePassword";visible:root.mode===4&&root.lockedPack
                width:parent.width;placeholderText:"输入卡片包密码";echoMode:TextInput.Password;onAccepted:if(text.length)root.submit()}
            Row {spacing:8;width:parent.width;visible:root.mode===2
                Input {id:oldPath;width:parent.width-126;placeholderText:"原游戏库目录，包含 data 文件夹"}
                Browse {field:oldPath}
            }
            Input {id:nameField;objectName:"sourceName";visible:root.mode!==1;width:parent.width;maximumLength:32;placeholderText:"新游戏库名称"}
            Label {text:root.mode===1?"游戏库文件夹":"保存位置 · 将在下方目录中新建同名文件夹";font.bold:true}
            Row {spacing:8;width:parent.width
                Input {id:folder;objectName:"sourceFolder";width:parent.width-126;placeholderText:"选择文件夹或填写路径";onAccepted:root.submit()}
                Browse {field:folder}
            }
        }
        Label {x:24;y:parent.height-108;height:42;width:parent.width-48;text:root.issue;wrapMode:Text.Wrap;color:"#a62b21"}
        Command {anchors.horizontalCenter:parent.horizontalCenter;y:parent.height-63;height:46;width:164
            selected:true;enabled:!root.busy&&(root.mode!==4||!root.lockedPack||!!packPassword.text);symbol:"library"
            title:root.busy?"正在准备…":["创建并打开","打开游戏库","复制并打开","创建体验库","创建副本并编辑"][root.mode]
            onClicked:root.submit()}
    }
    RolePicker {
        id:picker;visible:!root.managing;enabled:!root.busy&&!root.matches.length;anchors.fill:parent;anchors.topMargin:70
        onManage:root.openManager()
    }
    Rectangle {
        transform:Arrival {id:matchesIn;shown:root.matches.length>0;dialog:true}
        opacity:matchesIn.progress
        visible:root.matches.length>0;anchors.fill:parent;anchors.topMargin:66;color:root.sheet
        MouseArea {anchors.fill:parent}
        Label {x:26;y:14;font.bold:true;font.pixelSize:19;text:root.recentList?"最近的源库":root.managing?"选择要编辑的源库":"选择要浏览的卡片包或游戏库"}
        Action {anchors.right:parent.right;anchors.rightMargin:26;y:10;text:"取消";onClicked:root.matches=[]}
        ListView {
            x:26;y:66;width:parent.width-52;height:parent.height-90;clip:true;spacing:6
            model:root.matches
            Basic.ScrollBar.vertical:Basic.ScrollBar {}
            delegate:Action {
                required property int index
                required property string modelData
                width:ListView.view.width-14;height:48
                Label {anchors.fill:parent;anchors.margins:10;text:modelData;elide:Text.ElideMiddle}
                onClicked:{
                    if(root.recentList){folder.text=modelData;folder.cursorPosition=0;root.matches=[];return}
                    const i=index;root.busy=true;root.matches=[];setup.chooseDrop(i)
                }
            }
        }
    }
    ResizeFrame {host:root}
    Component.onCompleted:pick(mode)
}
