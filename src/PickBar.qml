import QtQuick
Item {
    id:bar
    property bool picking:false
    property var chosen:({})
    property int epoch:0
    readonly property int count:{let n=epoch;return Object.keys(chosen).length}
    property bool mobile:false
    readonly property bool narrow:width<410
    readonly property bool canTransfer:reader.canSaveAs
    function active(id){let tick=epoch;return !!chosen["g"+id]}
    function toggle(row){
        let game=catalog.get(row)
        if(!game.id)return
        let key="g"+game.id
        if(chosen[key])delete chosen[key]
        else chosen[key]=game
        epoch++
    }
    function selectPage(){
        // Ask before selecting a continuous list by keeping this command page-only.
        for(let i=0;i<catalog.count;i++){
            let item=catalog.get(i)
            if(item.id)chosen["g"+item.id]=item
        }
        epoch++
    }
    function cancel(){picking=false;chosen={};epoch++}
    function share(){
        const keys=Object.keys(chosen)
        if(keys.length)poster.showBatch(keys.map(k=>chosen[k]),catalog.drives)
    }
    Connections {target:catalog;function onLibraryChanged(){bar.cancel()}}
    height:40
    Command {
        anchors.right:parent.right;visible:!bar.picking;symbol:"export";hint:bar.canTransfer?"多选 · 转库或分享":"批量分享"
        title:bar.mobile?(bar.width<67?"":"多选"):(bar.width<92?"":bar.canTransfer?"多选":"批量分享")
        width:bar.width;height:39;size:13;gap:4
        onClicked:{bar.picking=true;if(!bar.mobile)root.clearPreview()}
    }
    Row {
        visible:bar.picking;spacing:5
        Action {text:"取消";width:bar.narrow?48:62;size:13;onClicked:bar.cancel()}
        Action {visible:root.paged;text:"选本页";width:bar.narrow?59:79;size:13;onClicked:bar.selectPage()}
        Label {text:(bar.width<340?"":"已选 ")+bar.count;font.bold:true;height:38
            width:Math.max(24,bar.width-shareBtn.width-(bar.narrow?58:72)-(root.paged?(bar.narrow?64:84):0)-(transfer.visible?transfer.width+5:0))
            horizontalAlignment:Text.AlignHCenter;fontSizeMode:Text.HorizontalFit;minimumPixelSize:10}
        Command {id:transfer;visible:bar.canTransfer;symbol:"library";title:bar.width<340?"":"转库";hint:"复制或移动到其他游戏库"
            width:bar.width<340?44:bar.narrow?70:88;gap:4;enabled:bar.count>0&&!reader.busy
            onClicked:root.openShelf(Object.keys(bar.chosen).map(k=>bar.chosen[k].id))}
        Command {id:shareBtn;symbol:"export";title:bar.narrow?"分享":"批量分享";width:bar.width<340?68:bar.narrow?78:111;gap:4;selected:true;enabled:bar.count>0;onClicked:bar.share()}
    }
}
