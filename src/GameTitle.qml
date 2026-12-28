import QtQuick

// Only use formatted text when a title needs an explicit fallback family.
// Never interpret markup supplied by a catalog.
Label {
    id: label
    property string original: ""
    readonly property bool mixed: /[\u2070-\u209f\u2160-\u2188]/.test(original)
    text: /[\u2070-\u209f\u2160-\u2188]/.test(original) ? "" : original
    Loader {
        id:symbols
        active: label.mixed
        anchors.fill: parent
        sourceComponent: Text {
            clip: true
            textFormat: Text.RichText
            font: label.font
            color: label.color
            verticalAlignment: Text.AlignVCenter
            renderType: label.renderType
            wrapMode: label.wrapMode
            text: label.original.replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;")
                  .replace(/[\u2070-\u209f]+/g,'<span style="font-family:Segoe UI Symbol">$&</span>')
                  .replace(/[\u2160-\u2188]+/g,'<span style="font-family:Yu Gothic UI">$&</span>')
        }
    }
}
