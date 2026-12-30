import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import Yasb
import Yasb.Bar

Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme

    // The island on the same bar holds the full AI page
    function island() {
        for (const slot of bar.slots)
            for (const child of slot.content.children)
                if (child.modelData?.name === "Island")
                    return child.item
        return null
    }

    Process {
        id: usage
        command: ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "{{HOME_FWD}}/.config/yasb/ai_usage.ps1"]
        format: "json"
        interval: 120000
    }

    implicitWidth: 30
    implicitHeight: 28

    component Ring: Shape {
        id: ring

        property real value: 0
        property real size: 26
        property color tint

        anchors.centerIn: parent
        width: size
        height: size
        preferredRendererType: Shape.CurveRenderer
        Behavior on value { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }

        ShapePath {
            strokeColor: Qt.alpha(ring.tint, 0.22)
            strokeWidth: 2
            fillColor: "transparent"
            PathAngleArc { centerX: ring.size / 2; centerY: ring.size / 2; radiusX: ring.size / 2 - 1; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            strokeColor: ring.value > 0 ? ring.tint : "transparent"
            strokeWidth: 2
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            PathAngleArc { centerX: ring.size / 2; centerY: ring.size / 2; radiusX: ring.size / 2 - 1; radiusY: radiusX; startAngle: -90; sweepAngle: 3.6 * Math.max(0, Math.min(ring.value, 100)) }
        }
    }

    Ring {
        size: 28
        tint: root.theme.colors.accent
        value: usage.data?.claude_five ?? 0
    }

    Ring {
        size: 21
        tint: root.theme.colors.warning
        value: usage.data?.chatgpt_five ?? 0
    }

    Text {
        id: label

        anchors.centerIn: parent
        text: "\udb81\udea9"
        textFormat: Text.StyledText
        color: root.theme.colors.text
        font.family: "JetBrainsMono NFP"
        font.pixelSize: 11
        scale: area.containsMouse ? 1.12 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: root.island()?.openTab("ai", root)
    }

    // Below the bar, so it never sits under the pointer and swallows the click
    ToolTip {
        popupType: Popup.Window
        y: parent.height + 12
        visible: area.containsMouse && !root.island()?.showing
        delay: 300
        text: usage.data ? `Claude: ${usage.data.claude}\nChatGPT: ${usage.data.chatgpt}` : "Reading usage"
    }
}
