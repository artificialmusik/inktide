import QtQuick

Text {
    required property var theme
    color: theme.colors.text
    font.family: theme.popup.font.family
    font.pixelSize: 13
    textFormat: Text.PlainText
    elide: Text.ElideRight
}
