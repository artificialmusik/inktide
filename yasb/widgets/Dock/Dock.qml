import QtQuick
import Yasb.Widgets

// The dock's app icons: the windows on this screen's current workspace
Taskbar {
    id: dock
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

    // YASB makes an island bar's window as wide as the screen, and its see-through parts still take clicks. So the
    // window is narrowed to the icons here; YASB then lays the island out inside whatever width the window has.
    function fit() {
        const win = dock.Window.window
        let bar = dock.parent
        while (bar && bar.edgeRadius === undefined)
            bar = bar.parent
        if (!win || !bar || dock.Screen.width <= 0)
            return
        // Room for the island's padding and the curve on each side of it
        const wide = dock.implicitWidth > 0
            ? Math.min(dock.Screen.width, Math.ceil(dock.implicitWidth + 2 * bar.padding + 4 * bar.radius + 4))
            : 1
        const left = dock.Screen.virtualX + Math.round((dock.Screen.width - wide) / 2)
        if (win.width !== wide)
            win.width = wide
        if (win.x !== left)
            win.x = left
    }

    onImplicitWidthChanged: Qt.callLater(fit)
    Component.onCompleted: Qt.callLater(fit)

    // YASB puts the full width back when the screen or the settings change
    Connections {
        target: dock.Window.window
        function onWidthChanged() { Qt.callLater(dock.fit) }
        function onXChanged() { Qt.callLater(dock.fit) }
        function onVisibleChanged() { Qt.callLater(dock.fit) }
    }
}
