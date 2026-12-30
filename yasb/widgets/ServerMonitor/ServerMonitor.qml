import QtQuick
import Yasb.Widgets

// Whether servers are up; add them from its pop-up
ServerMonitor {
    scale: hover.hovered ? 1.12 : 1
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }

    HoverHandler {
        id: hover
    }

    settings {
        notifyOffline: true
    }
}
