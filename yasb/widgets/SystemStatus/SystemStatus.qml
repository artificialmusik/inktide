import QtQuick
import QtQuick.Controls
import Yasb
import Yasb.Bar

Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme

    Process {
        id: stats
        command: ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "{{HOME_FWD}}/.config/yasb/sys_stats.ps1"]
        format: "json"
        interval: 10000
    }

    implicitWidth: label.implicitWidth + 8
    implicitHeight: label.implicitHeight

    Text {
        id: label

        anchors.centerIn: parent
        scale: area.containsMouse ? 1.25 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
        text: stats.data ? stats.data.icon : "\udb80\udf79"
        textFormat: Text.StyledText
        color: root.theme.colors.text
        font.family: "JetBrainsMono NFP"
        font.pixelSize: 14
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => mouse.button === Qt.LeftButton ? left.start() : right.start()
    }

    Process {
        id: left
        command: ["{{HOME_FWD}}/.config/yasb/yasb-panel.exe", "system"]
    }

    Process {
        id: right
        command: ["taskmgr.exe"]
    }

    // Below the bar, so it never sits under the pointer and swallows the click
    ToolTip {
        popupType: Popup.Window
        y: parent.height + 12
        visible: area.containsMouse
        delay: 300
        text: stats.data ? `CPU: ${stats.data.cpu}\nGPU: ${stats.data.gpu}\nVRAM: ${stats.data.vram}\nRAM: ${stats.data.ram}\nNetwork: ${stats.data.net}\nDisk C: ${stats.data.disk}${stats.data.alerts}` : "Reading"
    }
}
