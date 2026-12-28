import QtQuick
Column {
    id:info
    spacing:10
    property bool softwareOnly:false
    property bool includeSoftware:false
    readonly property bool adultOnly:!softwareOnly && catalog.profile?.adultOnly===true
    readonly property bool hasDetails:!softwareOnly && !!(catalog.profile?.about||catalog.profile?.notice||catalog.profile?.disclaimer||adultOnly)
    component Paragraph: Label {
        width:info.width;visible:!!text;wrapMode:Text.Wrap;elide:Text.ElideNone;lineHeight:1.3
    }
    Row {
        visible:info.hasDetails;spacing:10
        Rectangle {visible:info.adultOnly;color:root.yellow;width:58;height:30;border.color:"#191b19"
            Label {anchors.centerIn:parent;text:"18+";color:"#191b19";font.bold:true;font.pixelSize:18}
        }
        Label {text:"卡片包说明";font.bold:true;font.pixelSize:17;height:30}
    }
    Paragraph {text:info.hasDetails?catalog.profile.about||"":""}
    Paragraph {text:info.hasDetails?catalog.profile.notice||"":"";font.bold:true}
    Paragraph {text:info.hasDetails?catalog.profile.disclaimer||"":"";color:root.dim}
    Column {
        visible:info.softwareOnly||info.includeSoftware
        width:parent.width;spacing:8
        Label {text:"软件使用声明";font.bold:true;font.pixelSize:17;height:30}
        Paragraph {font.bold:true;text:"本软件免费供个人非商业使用，禁止倒卖。"}
        Paragraph {color:root.dim;text:"转发官方原版须保持完整，保留署名和许可。不得收取下载费、提取码费，或要求付费入群。禁止捆绑广告、冒充官方发布。"}
        Paragraph {color:root.dim;text:"卡片内容由制作者提供，请核对文件来源和外部链接。完整条款见 CFT-PL-2.0。"}
    }
}
