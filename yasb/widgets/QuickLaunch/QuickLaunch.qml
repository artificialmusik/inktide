import QtQuick
import Yasb.Widgets

// Search for apps and files
QuickLaunch {
    implicitWidth: 24
    scale: hover.hovered ? 1.12 : 1
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    HoverHandler {
        id: hover
    }

    // --- set on the Settings page ---
    settings.hotkey: ""
    // --- end of Settings page ---
}
