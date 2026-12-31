import QtQuick
import Yasb
import Yasb.Bar

// Folds the quiet icons away. Point at the arrow to open them; they close again once the pointer
// leaves that side of the bar. Click the arrow to keep them open.
Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme
    // Widgets that fold away. The file share stays out while it isn't answering.
    readonly property var quiet: ["Apps", "FileShare", "Bluetooth", "Network"]
    property bool pinned: false
    property bool wanted: false
    property real open: wanted || pinned ? 1 : 0
    property Item slot: null
    property var slotHover: null

    Behavior on open { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

    implicitWidth: 18
    implicitHeight: 28

    // Looked up again as widgets load, move or are dragged
    property var folded: []

    function find() {
        const found = []
        for (const each of bar.slots) {
            for (const child of each.content.children) {
                if (child.item === root && slot !== each) {
                    slot = each
                    slotHover?.destroy()
                    slotHover = watcher.createObject(each)
                }
                if (quiet.includes(child.modelData?.name) && child.item)
                    found.push(child)
            }
        }
        if (found.length !== folded.length || found.some((item, i) => item !== folded[i]))
            folded = found
    }

    Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.find() }
    Component.onDestruction: slotHover?.destroy()

    Component {
        id: watcher
        HoverHandler {}
    }

    Instantiator {
        model: root.folded

        delegate: QtObject {
            id: fold

            required property var modelData
            readonly property real share: modelData.item?.down ? 1 : root.open

            property Binding width: Binding {
                target: fold.modelData
                property: "width"
                value: Math.ceil((fold.modelData.item?.implicitWidth ?? 0) * fold.share)
                when: fold.share < 1
            }
            property Binding opacity: Binding { target: fold.modelData; property: "opacity"; value: fold.share }
            property Binding clip: Binding { target: fold.modelData; property: "clip"; value: fold.share < 1 }
        }
    }

    Timer {
        id: leave
        interval: 900
        onTriggered: root.wanted = false
    }

    readonly property bool near: arrow.hovered || (slotHover?.hovered ?? false)
    onNearChanged: {
        if (near)
            leave.stop()
        else
            leave.restart()
    }

    Text {
        anchors.centerIn: parent
        text: "\udb80\udc3b"
        rotation: root.open * 90
        color: root.pinned ? root.theme.colors.accent : root.theme.colors.text
        opacity: arrow.hovered || root.pinned ? 1 : 0.55
        font.family: "JetBrainsMono NFP"
        font.pixelSize: 16
    }

    HoverHandler {
        id: arrow
        cursorShape: Qt.PointingHandCursor
        // Opens however you reach the arrow, along the bar included
        onHoveredChanged: if (hovered) { root.wanted = true; leave.stop() }
    }

    TapHandler {
        onTapped: root.pinned = !root.pinned
    }
}
