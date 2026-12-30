import QtQuick
import Yasb.Widgets

// The Recycle Bin as one icon: faint when empty, filled and accented when it holds something
Bin {
    id: trash

    implicitWidth: 24

    scale: hover.hovered ? 1.12 : 1
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    onEmptyChanged: if (!empty) pop.restart()

    SequentialAnimation {
        id: pop
        NumberAnimation { target: trash; property: "rotation"; to: 14; duration: 90 }
        NumberAnimation { target: trash; property: "rotation"; to: -10; duration: 120 }
        NumberAnimation { target: trash; property: "rotation"; to: 0; duration: 150; easing.type: Easing.OutBack }
    }

    HoverHandler {
        id: hover
    }

    settings {
        label: ""
        icon: "\udb80\uddb4"
        emptyIcon: "\udb82\udde7"
        textColor: trash.theme.colors.accent
        iconFont.family: "JetBrainsMono NFP"
        // This glyph is narrower than the rest, so it is drawn larger to match them
        iconSize: 20
    }

    // YASB empties the bin on a right-click; this takes the right button so a slip can't delete anything
    MouseArea {
        anchors.fill: parent
        z: 10
        acceptedButtons: Qt.RightButton
    }
}
