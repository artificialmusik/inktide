import QtQuick
import QtQuick.Controls
import Yasb
import Yasb.Bar

// Notifications: a lit bell while any are waiting, and a swing when a new one lands. A click opens the
// island's Alerts tab on the same bar.
Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme
    readonly property int count: center.count
    property int last: -1

    implicitWidth: 24
    implicitHeight: 28

    onCountChanged: {
        if (last >= 0 && count > last)
            swing.restart()
        last = count
    }

    function island() {
        for (const slot of bar.slots)
            for (const child of slot.content.children)
                if (child.modelData?.name === "Island")
                    return child.item
        return null
    }

    NotificationCenter { id: center }

    // Without an island on this bar there is still Windows' own list
    Process {
        id: windows
        command: ["explorer.exe", "ms-actioncenter:"]
    }

    Item {
        anchors.fill: parent
        scale: area.containsMouse ? 1.12 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        Text {
            id: glyph
            anchors.centerIn: parent
            text: "\uea8f"
            font.family: root.theme.popup.iconFont.family
            font.pixelSize: 16
            color: root.count > 0 ? root.theme.colors.accent : root.theme.colors.text
            Behavior on color { ColorAnimation { duration: 400 } }
            transformOrigin: Item.Top

            SequentialAnimation {
                id: swing
                NumberAnimation { target: glyph; property: "rotation"; to: 18; duration: 110; easing.type: Easing.OutSine }
                NumberAnimation { target: glyph; property: "rotation"; to: -14; duration: 180; easing.type: Easing.InOutSine }
                NumberAnimation { target: glyph; property: "rotation"; to: 8; duration: 160; easing.type: Easing.InOutSine }
                NumberAnimation { target: glyph; property: "rotation"; to: 0; duration: 140; easing.type: Easing.InOutSine }
            }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            const pill = root.island()
            if (pill)
                pill.openTab("notes", root)
            else
                windows.start()
        }
    }

    ToolTip {
        popupType: Popup.Window
        y: parent.height + 12
        visible: area.containsMouse && !root.island()?.showing
        delay: 300
        text: "Notifications"
    }
}
