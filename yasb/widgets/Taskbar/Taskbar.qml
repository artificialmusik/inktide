import QtQuick
import Yasb.Widgets

// The app icons, each bar listing only the windows on its own screen
Taskbar {
    settings {
        onlyThisScreen: true
        // 16px icons in 24px buttons, 4px apart, like every other icon on the bar
        buttonPadding: 4
        spacing: 4
    }
}
