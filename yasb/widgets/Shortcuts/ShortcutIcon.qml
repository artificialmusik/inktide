import QtQuick
import QtQuick.Effects

// One shortcut's picture: the app's own icon, else a symbol, else a couple of letters
Item {
    id: icon

    required property var theme
    property string picture: ""
    property string symbol: ""
    property string letters: ""
    property string name: ""
    property bool nerd: false          // the symbol comes from the Nerd Font, not Windows' icon font
    property real size: 36
    property color tint: theme.colors.accent
    property string tone: ""           // grey copy of the logo, for tinting
    property bool matched: true        // logos in the theme colour, like the symbols
    readonly property bool tinted: matched && tone !== ""

    width: size
    height: size

    Image {
        anchors.fill: parent
        visible: icon.picture !== "" && !icon.tinted
        source: icon.tinted ? "" : icon.picture
        sourceSize: Qt.size(96, 96)
        asynchronous: true
    }
    Image {
        id: grey
        anchors.fill: parent
        visible: false
        source: icon.tinted ? icon.tone : ""
        sourceSize: Qt.size(96, 96)
        asynchronous: true
    }
    MultiEffect {
        anchors.fill: parent
        visible: icon.tinted
        source: grey
        colorization: 1.0
        colorizationColor: icon.tint
    }
    Text {
        anchors.centerIn: parent
        visible: icon.picture === ""
        text: icon.symbol || icon.letters || icon.name.slice(0, 2)
        color: icon.tint
        textFormat: Text.PlainText
        font.family: icon.symbol ? (icon.nerd ? "JetBrainsMono NFP" : icon.theme.popup.iconFont.family) : icon.theme.popup.font.family
        font.pixelSize: Math.round(icon.size * (icon.symbol ? 0.62 : 0.46))
        font.weight: icon.symbol ? Font.Normal : Font.Bold
    }
}
