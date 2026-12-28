import QtQuick
import QtQuick.Controls.Basic as Basic

Column {
    id:box
    property bool global:false
    property bool separateHeader:false
    property bool showGlobal:true
    property bool custom:false
    property bool mobile:false
    property var records:[]
    property var defaults:({})
    signal edited()
    spacing:8
    function fill(d){
        d=d||{}
        showGlobal=d.showGlobal!==false
        custom=!!d.custom
        records=(d.entries||[]).map(e=>({id:e.id||"",name:e.name||"",url:e.url||""}))
        unpack.text=d.code||""
    }
    function value(){
        if(!global&&!custom)return {custom:false}
        let result={entries:records.map(e=>({name:e.name.trim(),id:e.id.trim(),url:e.url.trim()})),code:unpack.text.trim()}
        if(!global)result.custom=true
        else result.showGlobal=showGlobal
        return result
    }
    function kind(url){
        let host=(url.trim().match(/^https:\/\/([^\/?#:]+)/i)||[])[1]||""
        host=host.toLowerCase()
        if(/(^|\.)lanzou[a-z]?\.(cn|com|net)$/.test(host))return "lanzou"
        return ({"pan.baidu.com":"baidu","yun.baidu.com":"baidu","pan.quark.cn":"quark","drive.uc.cn":"uc","fast.uc.cn":"uc","mega.nz":"mega","mega.co.nz":"mega","mega.io":"mega"})[host]||"other"
    }
    component Input: Basic.TextField {
        height:box.mobile?46:38
        leftPadding:10;rightPadding:8;selectByMouse:true
        font.pixelSize:box.mobile?15:14;color:root.ink;placeholderTextColor:root.dim
        background:Rectangle {color:root.color;border.color:parent.activeFocus?root.ink:root.line}
    }
    Action {
        objectName:"showGlobalDrives";visible:box.global&&!box.separateHeader;width:parent.width;alignLeft:true
        height:box.mobile?46:38;selected:box.showGlobal
        text:(box.showGlobal?"☑  ":"□  ")+"显示全库网盘入口"
        onClicked:{box.showGlobal=!box.showGlobal;box.edited()}
    }
    Label {
        visible:box.global&&!box.separateHeader;width:parent.width;color:root.dim;wrapMode:Text.Wrap;elide:Text.ElideNone;font.pixelSize:13
        text:box.showGlobal?"适合多个网盘存放同一套资源。单作链接在「编辑游戏 → 下载入口」中设置。":"仅在游戏详情和分享图中展示下载入口。勾选沿用的游戏仍使用下方链接，全部留空可取消默认链接。"
    }
    Action {
        objectName:"inheritDownloads";visible:!box.global;width:parent.width;alignLeft:true
        height:box.mobile?46:38;selected:!box.custom
        text:(box.custom?"□  ":"☑  ")+"沿用全库网盘和解压码"
        onClicked:{box.custom=!box.custom;if(box.custom&&!box.records.length)box.records=[{id:"",name:"",url:""}];box.edited()}
    }
    Label {
        width:parent.width;color:root.dim;wrapMode:Text.Wrap;elide:Text.ElideNone;font.pixelSize:13
        visible:!box.separateHeader
        text:!box.global&&!box.custom?(((box.defaults.entries||[]).map(e=>e.name).join("   ·   ")||"尚未设置全库网盘")+"  ·  取消勾选可填写本作专属链接。"):
            (box.global?"链接随卡片包公开。":"只显示本作的入口。留空可隐藏下载。")+" 名称和 ID 可自动生成，同组 ID 不可重复。"
    }
    Column {
        visible:box.custom||box.global;width:parent.width;spacing:9
        Row {
            visible:box.records.length>0;width:parent.width;spacing:6
            Item {width:22;height:1}
            Label {text:"入口名称";font.bold:true;font.pixelSize:13;width:Math.floor((parent.width-78)*.55)}
            Label {text:"入口 ID";font.bold:true;font.pixelSize:13}
        }
        Repeater {
            model:box.records
            Column {
                id:row
                required property int index
                required property var modelData
                width:parent.width;spacing:5
                Row {
                    width:parent.width;spacing:6
                    DriveIcon {provider:box.kind(address.text);anchors.verticalCenter:parent.verticalCenter}
                    Input {width:Math.floor((row.width-78)*.55);text:row.modelData.name;maximumLength:16;placeholderText:"入口名称"
                        onTextEdited:{box.records[row.index].name=text;box.edited()}}
                    Input {width:row.width-78-Math.floor((row.width-78)*.55);text:row.modelData.id;maximumLength:24;placeholderText:"入口 ID"
                        onTextEdited:{box.records[row.index].id=text;box.edited()}}
                    Action {width:38;height:box.mobile?46:38;text:"×";size:19;danger:true;Accessible.name:"移除入口"
                        onClicked:{box.records=box.records.filter((e,i)=>i!==row.index);box.edited()}}
                }
                Input {id:address;objectName:"driveUrl";width:parent.width;maximumLength:2048;placeholderText:"粘贴 HTTPS 网盘分享链接";text:row.modelData.url
                    onTextEdited:{box.records[row.index].url=text;box.edited()}}
            }
        }
        Action {width:parent.width;visible:box.records.length<6;text:"＋  添加网盘入口    "+box.records.length+" / 6"
            onClicked:{box.records=box.records.concat([{name:"",id:"",url:""}]);box.edited()}}
        Input {id:unpack;width:parent.width;placeholderText:"解压码（可选）";maximumLength:80;onTextEdited:box.edited()}
    }
}
