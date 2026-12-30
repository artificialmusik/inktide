import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import Yasb
import Yasb.Bar

// Battery charge as a ring around the percentage. Takes no room on a PC without a battery.
Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme

    // Set to a percentage to see the ring on a PC without a battery
    property int demo: -1
    readonly property bool shown: demo >= 0 || monitor.available
    readonly property int percent: demo >= 0 ? demo : monitor.data.percent
    readonly property bool charging: demo < 0 && monitor.data.charging
    readonly property bool low: !charging && percent <= 15
    property color tint: charging ? theme.colors.success : low ? theme.colors.critical : percent <= 35 ? root.theme.colors.accent : root.theme.colors.warning
    Behavior on tint { ColorAnimation { duration: 500 } }

    implicitWidth: shown ? 30 : 0
    implicitHeight: shown ? 28 : 0
    visible: shown

    BatteryMonitor {
        id: monitor
        updateInterval: 5000
    }

    Item {
        id: dial

        property real fill: Math.max(0, Math.min(1, root.percent / 100))
        Behavior on fill { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }

        anchors.centerIn: parent
        width: 28
        height: 28
        scale: area.containsMouse ? 1.12 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        // Breathes while charging, and faster when nearly empty
        Rectangle {
            id: glow

            anchors.fill: parent
            radius: width / 2
            color: root.tint
            opacity: 0

            SequentialAnimation on opacity {
                running: (root.charging && root.percent < 100) || root.low
                loops: Animation.Infinite
                onRunningChanged: if (!running) glow.opacity = 0
                NumberAnimation { to: 0.3; duration: root.low ? 400 : 1200; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0.04; duration: root.low ? 400 : 1200; easing.type: Easing.InOutSine }
            }
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: Qt.alpha(root.tint, 0.22)
                strokeWidth: 2.5
                fillColor: "transparent"
                PathAngleArc { centerX: 14; centerY: 14; radiusX: 12.5; radiusY: 12.5; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: root.tint
                strokeWidth: 2.5
                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                PathAngleArc { centerX: 14; centerY: 14; radiusX: 12.5; radiusY: 12.5; startAngle: -90; sweepAngle: 360 * dial.fill }
            }
        }

        Text {
            anchors.centerIn: parent
            text: root.percent
            color: root.low ? root.theme.colors.critical : root.theme.colors.text
            font.family: root.theme.popup.font.family
            font.pixelSize: root.percent >= 100 ? 9 : 11
            font.weight: 600
        }
    }

    Process { id: settings; command: ["cmd.exe", "/c", "start", "", "ms-settings:batterysaver"] }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: settings.start()
    }

    ToolTip {
        popupType: Popup.Window
        y: parent.height + 12
        visible: area.containsMouse
        delay: 300
        text: {
            const left = monitor.data.timeNatural
            const state = root.charging ? ", charging" : left ? `, ${left} left` : ""
            return `Battery ${root.percent}%${state}`
        }
    }
}
