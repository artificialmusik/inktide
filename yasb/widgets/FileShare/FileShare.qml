import QtQuick
import QtQuick.Controls
import Yasb
import Yasb.Bar

// The file share: red when it stops answering, click to open it, right-click to check now
Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme
    readonly property string server: "{{SHARE_SERVER}}"
    readonly property bool down: check.data?.down ?? false

    implicitWidth: 24
    implicitHeight: 28

    Process {
        id: check
        command: ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "{{HOME_FWD}}/.config/yasb/share_check.ps1", "-Server", root.server]
        format: "json"
        interval: 30000
    }

    Process {
        id: open
        command: ["explorer.exe", "\\\\" + root.server]
    }

    Text {
        id: glyph

        anchors.centerIn: parent
        text: "\udb81\udc8b"
        color: root.down ? root.theme.colors.critical : root.theme.colors.text
        Behavior on color { ColorAnimation { duration: 600 } }
        font.family: "JetBrainsMono NFP"
        font.pixelSize: 16
        scale: area.containsMouse ? 1.12 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => mouse.button === Qt.LeftButton ? open.start() : check.run()
    }

    ToolTip {
        popupType: Popup.Window
        y: parent.height + 12
        visible: area.containsMouse
        delay: 300
        text: !check.data ? "Checking the file share" : `File share ${root.server}: ${check.data.online ? "online" : "not answering"}`
    }
}
