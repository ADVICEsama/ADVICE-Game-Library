import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.Popup {
    id:pack
    property bool mobile:false
    property bool manager:false
    property var libraryReader:null
    readonly property bool wide:!mobile||parent.width>=660
    readonly property bool keyboard:mobile&&(Qt.inputMethod.visible||parent.height<480)
    readonly property bool compact:height<(wide?635:810)
    readonly property int margin:wide?27:20
    readonly property int fieldHeight:compact?44:48
    readonly property int sidebar:wide?180:0
    readonly property int gap:manager&&!managing&&!plainExport?(compact?4:9):wide?(compact?9:manager?13:12):(compact?15:22)
    readonly property bool dark:manager?root.dark:catalog.dark
    readonly property color accent:dark?root.yellow:root.ink
    readonly property color input:dark?"#191d1f":"white"
    readonly property color elevated:dark?"#323739":"#e7eae4"
    readonly property bool animate:!root.lite&&root.motionMode!==2
    width:wide?Math.min(668,parent.width-24):parent.width
    height:wide?Math.min(666,parent.height-24):parent.height
    anchors.centerIn:parent
    padding:0
    modal:true;focus:true
    closePolicy:Basic.Popup.NoAutoClose
    Basic.Overlay.modal:Rectangle {color:"#88101213"}
    background:Rectangle {color:root.sheet}

    property bool managing:false
    property bool saveCopy:false
    property bool compactExport:false
    property bool forgot:false
    property bool remember:true
    property string deltaBase:""
    property bool plainExport:false
    property bool removePass:false
    property bool replace:false
    property bool writing:false
    property bool saved:false
    property string issue:""
    property alias destination:folder.text
    property alias exportPassword:exportKey.text
    property alias qualityButton:quality
    property alias submitButton:submit
    property alias manageButton:manageTab
    property alias exportButton:exportTab
    readonly property bool working:packFiles.busy||writing
    readonly property bool finished:managing?packFiles.done:saved
    readonly property bool exportable:manager||!!(libraryReader&&libraryReader.canSaveAs)
    readonly property bool needsOld:managing&&packFiles.locked
    readonly property bool publicOutput:managing?removePass:plainExport
    readonly property bool canApply:managing?
        (!!packFiles.name&&(!needsOld||oldKey.text.length>0)&&(removePass||
          (newKey.text.trim().length>=4&&newKey.text===repeatKey.text))):
        (exportable&&(!manager||!!folder.text.trim()&&(!saveCopy||!!fileName.text.trim()))&&
          (plainExport||exportKey.text.trim().length>=4&&(manager||exportKey.text===confirmExport.text)))
    readonly property string failure:managing?packFiles.error:issue
    signal exportRequested(var options)
    signal cancelled()
    function clearKeys(){
        for(const f of [exportKey,confirmExport,oldKey,newKey,repeatKey]){f.clear();f.reveal=false}
    }
    function showFor(library){
        if(working)return
        packFiles.reset();clearKeys()
        managing=!library;deltaBase="";plainExport=false;removePass=false;replace=false;saved=false;issue=""
        if(manager){
            saveCopy=false;forgot=false;remember=true
            fileName.text="猫猫游戏库-"+Qt.formatDateTime(new Date(),"yyyy-MM-dd-HHmmss")
            exportKey.text=catalog.exportPassword()
            folder.text=catalog.exportFolder;folder.cursorPosition=0
        }
        if(mobile)extras.reset()
        resume()
    }
    function resume(){open();scroll.contentY=0;surface.forceActiveFocus()}
    function dismiss(){
        if(working)return
        Qt.inputMethod.hide()
        clearKeys();packFiles.reset();close();cancelled()
    }
    function changePage(value){
        if(working||value===managing||(!value&&!exportable))return
        Qt.inputMethod.hide();surface.forceActiveFocus()
        managing=value
        scroll.cancelFlick();scroll.contentY=0
        for(const f of [exportKey,confirmExport,oldKey,newKey,repeatKey])f.reveal=false
        pageIn.stop();direction.x=animate?(value?14:-14):0
        if(animate)pageIn.start()
    }
    function selectFile(){
        oldKey.clear();newKey.clear();repeatKey.clear()
        removePass=false;replace=false
        packFiles.select()
    }
    function apply(){
        if(working)return
        if(finished){dismiss();return}
        if(managing&&!packFiles.name){selectFile();return}
        if(!canApply)return
        Qt.inputMethod.hide()
        if(managing){
            packFiles.apply(oldKey.text,removePass?"":newKey.text,removePass,!replace)
        }else if(manager){
            exportRequested({mode:"cards",deltaBase:plainExport?"":deltaBase,packPassword:plainExport?"":exportKey.text,publicPackage:plainExport,
                rememberPassword:remember,saveAs:saveCopy,fileName:fileName.text,output:folder.text.trim(),compact:compactExport})
        }else if(!libraryReader.busy){
            issue="";writing=true
            let options=mobile?extras.options():{}
            options.publicPackage=plainExport
            libraryReader.exportCards(plainExport?"":exportKey.text,options)
        }
    }
    Connections {
        target:pack.libraryReader
        function onEditFinished(error){
            if(!pack.writing)return
            pack.writing=false;pack.issue=error;pack.saved=!error
            if(!error){exportKey.clear();confirmExport.clear()}
        }
    }
    Connections {
        target:packFiles
        function onChanged(){if(packFiles.done){oldKey.clear();newKey.clear();repeatKey.clear()}}
    }
    component Hint:Label {
        width:parent.width;font.pixelSize:13;color:root.dim;wrapMode:Text.Wrap;elide:Text.ElideNone;lineHeight:1.2
    }
    component Tap:Basic.AbstractButton {
        hoverEnabled:true;focusPolicy:Qt.StrongFocus
        opacity:enabled?1:.45
        HoverHandler {cursorShape:Qt.PointingHandCursor}
        background:Rectangle {
            color:parent.down||parent.hovered?"#20848d88":"transparent"
            border.width:parent.visualFocus?1:0;border.color:pack.accent
        }
    }
    component Tab:Tap {
        id:tab
        required property bool passwordPage
        readonly property bool chosen:pack.managing===passwordPage
        width:pack.wide?parent.width:parent.width/2;height:pack.compact?48:52
        enabled:!pack.working&&(passwordPage||pack.exportable)
        text:passwordPage?"管理密码":"导出卡片包"
        onClicked:pack.changePage(passwordPage)
        background:Rectangle {
            color:tab.chosen?"#353a3b":tab.hovered?"#292e30":"transparent"
            border.color:tab.visualFocus?root.yellow:"transparent"
            Rectangle {width:pack.wide?4:parent.width;height:pack.wide?parent.height:3;y:parent.height-height;color:root.yellow;visible:tab.chosen}
        }
        contentItem:Item {
            Row {
                x:pack.wide?15:(parent.width-width)/2;height:parent.height;spacing:9
                Glyph {width:19;anchors.verticalCenter:parent.verticalCenter;symbol:tab.passwordPage?"packKey":"export";ink:tab.chosen?root.yellow:"#bfc6c8"}
                Label {height:parent.height;text:tab.text;font.pixelSize:15;font.bold:true;color:tab.chosen?"#f7f8f3":"#bbc2c2"}
            }
        }
    }
    component Segment:Row {
        id:seg
        required property string first
        required property string second
        required property bool alternate
        signal pick(bool right)
        width:parent.width;height:pack.fieldHeight
        Repeater {model:2
            delegate:Tap {
            id:option
            required property int index
            readonly property bool secondChoice:index===1
            readonly property bool chosen:seg.alternate===secondChoice
            width:seg.width/2;height:seg.height
            text:secondChoice?seg.second:seg.first
            Accessible.checked:chosen
            onClicked:seg.pick(secondChoice)
            background:Rectangle {
                color:pack.input;border.color:option.visualFocus?pack.accent:root.line
                Rectangle {anchors.fill:parent;anchors.margins:3;color:pack.elevated;visible:option.chosen||option.hovered}
            }
            contentItem:Item {
                Row {anchors.centerIn:parent;spacing:7
                    Glyph {visible:option.chosen;symbol:"check";width:16;weight:2.4;ink:pack.accent;anchors.verticalCenter:parent.verticalCenter}
                    Label {text:option.text;font.bold:option.chosen;color:option.chosen?root.ink:root.dim}
                }
            }
        }
        }
    }
    component Input:Basic.TextField {
        width:parent.width;height:pack.fieldHeight
        color:root.ink;font.pixelSize:15;leftPadding:12;rightPadding:12
        placeholderTextColor:root.dim;selectByMouse:true
        background:Rectangle {color:pack.input;border.color:parent.activeFocus?pack.accent:root.line}
    }
    component Secret:Column {
        id:secret
        property string caption
        property string help:""
        property bool reveal:false
        property bool allowClear:false
        property alias text:field.text
        function clear(){field.clear();reveal=false}
        width:parent.width;spacing:pack.compact?6:8
        Item {
            width:parent.width;height:20;visible:!!secret.caption
            Label {text:secret.caption;font.bold:true;height:20;font.pixelSize:15}
            Label {anchors.right:parent.right;height:20;font.pixelSize:13;color:root.dim;text:secret.help}
        }
        Input {
            id:field
            echoMode:secret.reveal?TextInput.Normal:TextInput.Password
            maximumLength:128;rightPadding:secret.allowClear&&text?90:48
            passwordCharacter:"•"
            placeholderText:secret.caption?"":"4–128 个字符"
            Tap {visible:secret.allowClear&&!!field.text;anchors.right:parent.right;anchors.rightMargin:46;width:42;height:parent.height
                Accessible.name:"清空密码";onClicked:secret.clear()
                Glyph {anchors.centerIn:parent;width:16;symbol:"clear";ink:root.dim}}
            inputMethodHints:Qt.ImhSensitiveData|Qt.ImhNoPredictiveText
            Accessible.name:secret.caption||"卡片包密码"
            Tap {
                anchors.right:parent.right;width:46;height:parent.height
                Accessible.name:secret.reveal?"隐藏密码":"显示密码"
                onClicked:secret.reveal=!secret.reveal
                Glyph {anchors.centerIn:parent;width:19;symbol:"packEye";ink:secret.reveal?pack.accent:root.dim}
            }
        }
    }
    component Toggle:Tap {
        id:toggle
        required property string title
        required property bool value
        width:parent.width;height:pack.mobile?46:36
        Accessible.name:title;Accessible.checked:value
        contentItem:Item {
            Label {text:toggle.title;height:parent.height;font.bold:true}
            Rectangle {
                anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter
                width:40;height:22;radius:11;color:toggle.value?root.yellow:root.line;border.color:"#262b22"
                Rectangle {x:toggle.value?21:3;y:3;width:16;height:16;radius:8;color:"#242921"}
            }
        }
    }

    contentItem:Item {
        id:surface
        Keys.onEscapePressed:pack.dismiss()
        Rectangle {
            id:nav
            width:pack.wide?pack.sidebar:parent.width
            height:pack.wide?parent.height:hero.height+navigation.height
            color:"#191d1f";clip:true
            Image {anchors.fill:parent;source:"qrc:/terrain.svg";fillMode:Image.PreserveAspectCrop;opacity:.15}
            Item {
                id:hero;width:parent.width
                height:pack.wide?(pack.height<410?58:110):pack.keyboard?0:pack.compact?70:98
                visible:height>0
                Tap {visible:!pack.wide;anchors.verticalCenter:parent.verticalCenter;width:50;height:50;Accessible.name:"返回";onClicked:pack.dismiss()
                    Glyph {anchors.centerIn:parent;symbol:"prev";width:23;ink:"white"}}
                Column {
                    x:pack.wide?24:54;anchors.verticalCenter:parent.verticalCenter;spacing:4
                    Label {text:"卡片包";font.pixelSize:hero.height<80?22:27;font.bold:true;color:"#f8f9f5"}
                    Label {text:"M M C A R D S";font.pixelSize:11;font.bold:true;color:"#b5bdbd"}
                }
            }
            Grid {
                id:navigation;x:pack.wide?13:14;y:hero.height
                width:parent.width-x*2;columns:pack.wide?1:2;rowSpacing:8
                Tab {id:exportTab;passwordPage:false}
                Tab {id:manageTab;passwordPage:true}
            }
            Image {
                visible:pack.wide?nav.height>=455:!pack.keyboard
                width:pack.wide?168:pack.compact?100:128;height:width*.625
                x:nav.width-width-(pack.wide?6:16)
                y:pack.wide?nav.height-height-83:(hero.height-height)/2
                source:pack.managing?"qrc:/compose.svg":"qrc:/browse.svg"
                sourceSize.width:336;sourceSize.height:210
                fillMode:Image.PreserveAspectFit
            }
            Rectangle {visible:pack.wide&&nav.height>=380;x:22;y:parent.height-62;width:parent.width-44;height:1;color:"#42484a"}
            Label {visible:pack.wide&&nav.height>=380;x:22;y:parent.height-45;color:"#b3b9b8";font.letterSpacing:2;text:"猫猫游戏库";font.pixelSize:13}
        }
        Row {width:parent.width;height:3
            Repeater {model:[root.yellow,"#00d6f8","#f655ec"]
                Rectangle {required property int index;required property color modelData;color:modelData;width:parent.width/(index?4:2);height:3}
            }
        }
        Item {
            id:page
            x:pack.sidebar;y:pack.wide?3:nav.height
            width:parent.width-x;height:parent.height-y
            Item {
                id:headline;width:parent.width;height:pack.wide?(pack.compact?54:74):0;visible:pack.wide
                Label {x:pack.margin;height:parent.height;text:pack.managing?"管理密码":pack.manager||pack.mobile?"导出卡片包":"另存为卡片包";font.pixelSize:23;font.bold:true}
                Tap {anchors.right:parent.right;anchors.rightMargin:12;anchors.verticalCenter:parent.verticalCenter;width:46;height:46;Accessible.name:"关闭";onClicked:pack.dismiss()
                    Glyph {anchors.centerIn:parent;width:21;symbol:"close";ink:root.dim}}
            }
            Flickable {
                id:scroll
                anchors.top:headline.bottom;anchors.bottom:bottom.top
                width:parent.width;contentWidth:width;clip:true
                contentHeight:body.y+body.height+12
                boundsBehavior:Flickable.StopAtBounds
                DragHandler {
                    id:swipe
                    enabled:!pack.wide&&!pack.working&&!pack.keyboard
                    acceptedDevices:PointerDevice.TouchScreen|PointerDevice.TouchPad
                    target:null;yAxis.enabled:false;dragThreshold:24
                    // Qt clears activeTranslation before reporting the release.
                    property real distance:0
                    onActiveTranslationChanged:if(active)distance=activeTranslation.x
                    onCanceled:distance=0
                    onActiveChanged:{
                        if(active)distance=0
                        else if(Math.abs(distance)>55)pack.changePage(distance<0)
                    }
                }
                Basic.ScrollBar.vertical:Basic.ScrollBar {}
                function follow(){
                    const target=root.activeFocusItem
                    if(!pack.visible||!target||!target.cursorRectangle)return
                    for(let ancestor=target;ancestor;ancestor=ancestor.parent){
                        if(ancestor!==body)continue
                        const pos=target.mapToItem(body,0,target.cursorRectangle.y).y+body.y
                        if(pos<contentY+10)contentY=Math.max(0,pos-14)
                        else if(pos+42>contentY+height)contentY=Math.min(Math.max(0,contentHeight-height),pos+52-height)
                        return
                    }
                }
                onHeightChanged:Qt.callLater(follow)
                Connections {target:root;enabled:pack.visible
                    function onActiveFocusItemChanged(){Qt.callLater(scroll.follow)}
                }
                Column {
                    id:body;x:pack.margin;y:pack.wide?6:pack.compact?12:18
                    width:scroll.width-x*2;spacing:pack.gap;enabled:!pack.working
                    transform:Translate {id:direction}
                    NumberAnimation {id:pageIn;target:direction;property:"x";to:0;duration:180;easing.type:Easing.BezierSpline;easing.bezierCurve:[.2,.75,.25,1,1,1]}
                    Rectangle {
                        visible:!pack.finished&&(!pack.manager||pack.managing)&&(!pack.managing||!!packFiles.name)
                        width:parent.width;height:pack.compact?62:74;color:pack.elevated
                        Glyph {x:12;anchors.verticalCenter:parent.verticalCenter;width:24;symbol:pack.managing?"packFile":"packBox";ink:pack.accent}
                        Column {
                            x:46;width:parent.width-x-(pack.managing?87:10);spacing:4;anchors.verticalCenter:parent.verticalCenter
                            Label {width:parent.width;font.bold:true;font.pixelSize:16;text:pack.managing?packFiles.name:"当前游戏库";elide:Text.ElideMiddle}
                            Hint {text:pack.managing?(packFiles.locked?"已加密":"免密包"):pack.manager?"":catalog.librarySize+" 部游戏 · 含图片"}
                        }
                        Command {anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;visible:pack.managing
                            symbol:"packSwap";title:"更换";height:48;flat:true;onClicked:pack.selectFile()}
                        Label {visible:!pack.managing&&parent.width>285;anchors.right:parent.right;anchors.rightMargin:14;height:parent.height;text:".mmcards";font.pixelSize:13;color:root.dim}
                    }
                    Column {
                        visible:pack.manager&&!pack.managing
                        width:parent.width;spacing:pack.gap
                        Segment {first:"按日期导出";second:"另存为新包";alternate:pack.saveCopy
                            onPick:right=>{pack.saveCopy=right;if(!right)pack.plainExport=false}}
                        Column {
                            width:parent.width;spacing:6
                            Label {text:"文件名";font.bold:true}
                            Input {id:fileName;visible:pack.saveCopy;Accessible.name:"文件名";maximumLength:120;rightPadding:90
                                Label {anchors.right:parent.right;anchors.rightMargin:10;height:parent.height;color:root.dim;text:".mmcards"}}
                            Label {visible:!pack.saveCopy;text:"猫猫游戏库-游戏卡片-"+Qt.formatDate(new Date(),"yyyy-MM-dd")+".mmcards";width:parent.width;height:32;elide:Text.ElideMiddle;color:root.dim}
                        }
                        Column {
                            width:parent.width;spacing:6
                            Label {text:"保存位置";font.bold:true}
                            Input {
                                id:folder;Accessible.name:"卡片包保存位置";rightPadding:50
                                color:activeFocus?root.ink:"transparent";placeholderText:"选择文件夹或输入完整路径"
                                Label {visible:!folder.activeFocus;x:12;height:parent.height;width:parent.width-62;text:folder.text;elide:Text.ElideMiddle}
                                Tap {width:48;height:parent.height;anchors.right:parent.right;Accessible.name:"选择文件夹"
                                    Glyph {anchors.centerIn:parent;symbol:"source";width:20}
                                    onClicked:{folder.text=catalog.chooseExportFolder(folder.text.trim());folder.cursorPosition=0;surface.forceActiveFocus()}}
                                onAccepted:pack.apply()
                            }
                        }
                        Tap {
                            id:quality;width:parent.width;height:42;Accessible.name:"封面画质";onClicked:pack.compactExport=!pack.compactExport
                            contentItem:Item {
                                Glyph {symbol:"cover";width:18;anchors.verticalCenter:parent.verticalCenter;ink:root.dim}
                                Label {x:28;height:parent.height;text:"封面画质";font.bold:true}
                                Label {anchors.right:parent.right;anchors.rightMargin:26;height:parent.height;text:pack.compactExport?"精简 · 仅缩略图":"沿用设置画质";color:root.dim}
                                Glyph {symbol:"packSwap";width:17;anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;ink:root.dim}
                            }
                        }
                        Rectangle {width:parent.width;height:1;color:root.line}
                        Column {visible:!pack.plainExport;width:parent.width;spacing:4
                            Tap {width:parent.width;height:44;text:pack.deltaBase?"取消增量包":"另生成增量包"
                                onClicked:{pack.deltaBase=pack.deltaBase?"":catalog.chooseBasePack();surface.forceActiveFocus()}
                                contentItem:Row {spacing:8
                                    Glyph {symbol:pack.deltaBase?"close":"plus";width:18;anchors.verticalCenter:parent.verticalCenter;ink:root.ink}
                                    Label {height:parent.height;text:pack.deltaBase?"取消增量包":"另生成增量包";font.bold:true}
                                    Label {height:parent.height;width:Math.max(52,parent.width-133);elide:Text.ElideMiddle;horizontalAlignment:Text.AlignRight
                                        text:pack.deltaBase?pack.deltaBase.split("/").pop():"选择上一版";color:root.dim}
                                }
                            }
                        }
                        Toggle {title:"密码保护";value:!pack.plainExport;onClicked:{pack.plainExport=!pack.plainExport;if(pack.plainExport)pack.saveCopy=true}}
                    }
                    Column {
                        visible:!pack.managing&&!pack.finished;width:parent.width;spacing:pack.gap
                        Segment {visible:!pack.manager;first:"设置密码";second:"免密另存";alternate:pack.plainExport;onPick:right=>pack.plainExport=right}
                        Secret {id:exportKey;visible:!pack.plainExport;caption:pack.manager?"":"卡片包密码";allowClear:pack.manager;help:"4–128 个字符"}
                        Secret {id:confirmExport;visible:!pack.manager&&!pack.plainExport;caption:"确认密码"}
                        Hint {visible:confirmExport.visible&&!!confirmExport.text&&confirmExport.text!==exportKey.text;text:"两次输入的密码不一致"}
                        Item {width:parent.width;height:32;visible:pack.manager&&!pack.plainExport
                            Tap {width:124;height:32;text:"记住密码";Accessible.checked:pack.remember;onClicked:pack.remember=!pack.remember
                                contentItem:Row {spacing:8
                                    Rectangle {anchors.verticalCenter:parent.verticalCenter;width:16;height:16;color:pack.remember?root.yellow:pack.input;border.color:pack.remember?"#242922":root.line
                                        Glyph {anchors.centerIn:parent;visible:pack.remember;symbol:"check";weight:2.8;width:13;ink:"#212421"}}
                                    Label {height:parent.height;text:"记住密码";font.pixelSize:13}
                                }
                            }
                            Tap {anchors.right:parent.right;width:135;height:32;enabled:!pack.forgot;text:"忘记已存密码"
                                contentItem:Label {text:pack.forgot?"已忘记本机密码":"忘记已存密码";horizontalAlignment:Text.AlignRight;color:root.dim;font.pixelSize:13}
                                onClicked:{catalog.forgetExportPassword();exportKey.clear();pack.forgot=true;pack.remember=false}}
                        }
                        PackExtras {
                            id:extras;visible:pack.mobile;rowHeight:pack.compact?48:54;width:parent.width
                            onRevealed:item=>Qt.callLater(function(){scroll.contentY=Math.max(0,Math.min(scroll.contentHeight-scroll.height,item.mapToItem(body,0,0).y))})
                        }
                    }
                    Column {
                        visible:pack.managing&&!pack.finished;width:parent.width;spacing:pack.gap
                        Column {
                            visible:!packFiles.name;width:parent.width;spacing:16;topPadding:Math.max(4,(scroll.height-250)/2)
                            Glyph {symbol:"packKey";width:40;anchors.horizontalCenter:parent.horizontalCenter;ink:pack.accent}
                            Label {text:"选择已有卡片包";font.bold:true;font.pixelSize:19;anchors.horizontalCenter:parent.horizontalCenter}
                            Hint {horizontalAlignment:Text.AlignHCenter;text:"为 .mmcards 设置、修改或删除密码。\n本机游戏库保持不变。"}
                        }
                        Segment {visible:pack.needsOld;first:"修改密码";second:"删除密码";alternate:pack.removePass;onPick:right=>pack.removePass=right}
                        Secret {id:oldKey;visible:pack.needsOld;caption:"原密码"}
                        Secret {id:newKey;visible:!!packFiles.name&&!pack.removePass;caption:"新密码";help:"4–128 个字符"}
                        Secret {id:repeatKey;visible:newKey.visible;caption:"确认新密码"}
                        Hint {visible:repeatKey.visible&&!!repeatKey.text&&repeatKey.text!==newKey.text;text:"两次输入的密码不一致"}
                        Rectangle {visible:!!packFiles.name;width:parent.width;height:1;color:root.line}
                        Toggle {visible:!!packFiles.name&&!pack.mobile;title:"直接更新原文件";value:pack.replace;onClicked:pack.replace=!pack.replace}
                        Row {visible:!!packFiles.name&&pack.mobile;spacing:10
                            Glyph {symbol:"copy";ink:root.dim}
                            Label {text:"另存为副本";font.bold:true}
                        }
                        Hint {visible:!!packFiles.name;text:pack.replace?"将直接替换原件，请确认已备份。":"原文件及其密码保持不变。"}
                    }
                    Label {visible:pack.finished;width:parent.width;height:120;horizontalAlignment:Text.AlignHCenter;font.bold:true;font.pixelSize:18
                        text:pack.managing&&pack.replace?"已更新原文件":"已保存新卡片包"}
                }
            }
            Column {
                id:bottom;anchors.bottom:parent.bottom;x:pack.margin;width:parent.width-2*x;spacing:0
                bottomPadding:pack.keyboard?6:pack.compact?12:20
                Rectangle {height:1;width:parent.width;color:root.line}
                Item {visible:!feedback.visible;width:1;height:pack.compact?12:16}
                Hint {
                    id:feedback
                    visible:!!text
                    horizontalAlignment:pack.wide?Text.AlignLeft:Text.AlignHCenter
                    topPadding:8;bottomPadding:10
                    color:pack.failure&&!pack.working?(pack.dark?"#ffaea1":"#a12e29"):root.dim
                    maximumLineCount:3;elide:Text.ElideRight
                    text:pack.working?"正在处理卡片包…":pack.finished?"":pack.failure?pack.failure:
                         pack.publicOutput?"免密包可被任何持有者读取，需新版软件打开。":
                         pack.manager&&!pack.managing&&pack.deltaBase?"同库同密码 · 另存完整包和增量包，保留上一版。":
                         pack.manager&&!pack.managing?(pack.saveCopy?"重名时自动添加时间，保留原文件。":"同一天再次导出会替换同名文件。"):
                         pack.keyboard||pack.wide||pack.managing&&!packFiles.name?"":"下一步选择文件名和保存位置"
                }
                Item {
                    width:parent.width;height:pack.compact?44:48
                    Tap {visible:pack.wide&&!pack.finished;enabled:!pack.working;anchors.right:submit.left;anchors.rightMargin:14;width:74;height:parent.height
                        text:"取消";contentItem:Label {text:"取消";font.bold:true;horizontalAlignment:Text.AlignHCenter}
                        onClicked:pack.dismiss()}
                    ShareAction {
                        id:submit;anchors.right:parent.right;anchors.rightMargin:2;width:pack.wide?194:parent.width-4;height:parent.height
                        endSymbol:pack.finished?"check":pack.managing?(!packFiles.name?"source":"check"):"export"
                        text:pack.finished?"完成":pack.managing?(!packFiles.name?"选择卡片包":pack.replace?"确认更新原件":"另存副本"):
                             pack.manager&&pack.saveCopy||!pack.manager&&!pack.mobile?"另存为":"导出卡片包"
                        enabled:!pack.working&&(pack.finished||pack.canApply||pack.managing&&!packFiles.name)
                        opacity:enabled?1:.5
                        onClicked:pack.apply()
                    }
                }
            }
        }
    }
}
