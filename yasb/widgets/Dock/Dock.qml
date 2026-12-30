import QtQuick
import Yasb.Widgets

// The dock's app icons: the windows on this screen's current workspace
Taskbar {
    settings {
        onlyThisScreen: true
        // Windows on other workspaces are cloaked, so they are left out
        onlyVisible: true
        iconSize: 30
        buttonPadding: 9
        buttonMargin: 4
        buttonRadius: 12
        spacing: 4
    }
}
