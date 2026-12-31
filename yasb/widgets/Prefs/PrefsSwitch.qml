import QtQuick

// An on/off switch
Rectangle {
    id: flick
    required property var theme
    property bool on: false
    signal pressed

    width: 38
    height: 22
    radius: 11
    color: on ? theme.colors.accent : Qt.alpha(theme.colors.text, 0.16)
    opacity: enabled ? 1 : 0.4
    Behavior on color { ColorAnimation { duration: 160 } }

    Rectangle {
        x: flick.on ? parent.width - width - 3 : 3
        anchors.verticalCenter: parent.verticalCenter
        width: 16
        height: 16
        radius: 8
        color: flick.on ? flick.theme.colors.textOnAccent : flick.theme.colors.textSecondary
        Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        cursorShape: Qt.PointingHandCursor
        onClicked: flick.pressed()
    }
}
