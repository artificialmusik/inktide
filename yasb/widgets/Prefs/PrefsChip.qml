import QtQuick

// A pill to press; filled when it is the chosen one
Rectangle {
    id: chip
    required property var theme
    property string label: ""
    property bool on: false
    signal pressed

    height: 30
    width: words.implicitWidth + 26
    radius: 15
    color: on ? theme.colors.accent : area.containsMouse ? theme.colors.hover : theme.colors.control
    opacity: enabled ? 1 : 0.4

    PrefsText {
        id: words
        theme: chip.theme
        anchors.centerIn: parent
        text: chip.label
        elide: Text.ElideNone
        color: chip.on ? chip.theme.colors.textOnAccent : chip.theme.colors.text
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.pressed()
    }
}
