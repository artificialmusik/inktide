import QtQuick
import Yasb
import Yasb.Bar

// Curved islands with a neutral edge along their open side.
// Hold Ctrl and drag a widget to move it; the new order is saved to config.yaml.
IslandBar {
    id: bar

    spacing: 4

    color: theme.bar.background
    // No outline, so drop-downs join the bar without a seam
    border.width: 0
    railHeight: 2

    Item {
        id: arrange

        anchors.fill: parent
        z: 1000

        // The widget being dragged, and where it would land
        property var held: null
        property var target: null

        // Every shown widget with its place, section by section
        function placed() {
            const out = {}
            for (const slot of bar.slots) {
                out[slot.name] = []
                for (const child of slot.content.children) {
                    if (child.modelData === undefined || !child.visible || child.width <= 0)
                        continue
                    const at = child.mapToItem(arrange, 0, 0)
                    out[slot.name].push({ name: child.modelData.name, x: at.x, width: child.width })
                }
            }
            return out
        }

        function widgetAt(x) {
            for (const section of Object.values(placed()))
                for (const widget of section)
                    if (x >= widget.x && x <= widget.x + widget.width)
                        return widget
            return null
        }

        // The nearest section, then the first widget in it whose middle is past the pointer
        function dropAt(x) {
            const sections = placed()
            let best = null
            for (const slot of bar.slots) {
                const items = sections[slot.name]
                const origin = slot.mapToItem(arrange, 0, 0).x
                const start = items.length ? items[0].x : origin + slot.width / 2
                const end = items.length ? items[items.length - 1].x + items[items.length - 1].width : start
                const distance = x < start ? start - x : x > end ? x - end : 0
                if (!best || distance < best.distance)
                    best = { section: slot.name, items: items, distance: distance, end: end }
            }
            const next = best.items.find(widget => x < widget.x + widget.width / 2)
            return { section: best.section, before: next ? next.name : "", line: next ? next.x - 6 : best.end + 5 }
        }

        Process { id: save }

        MouseArea {
            anchors.fill: parent
            preventStealing: true
            // Without Ctrl the press goes through to the widget as usual
            onPressed: mouse => {
                const widget = mouse.modifiers & Qt.ControlModifier ? arrange.widgetAt(mouse.x) : null
                if (!widget) {
                    mouse.accepted = false
                    return
                }
                arrange.held = widget
                arrange.target = arrange.dropAt(mouse.x)
                ghost.x = widget.x - 4
            }
            onPositionChanged: mouse => {
                if (!arrange.held)
                    return
                arrange.target = arrange.dropAt(mouse.x)
                ghost.x = mouse.x - ghost.width / 2
            }
            onReleased: {
                const held = arrange.held
                const target = arrange.target
                arrange.held = null
                if (!held || !target || target.before === held.name)
                    return
                save.command = ["pwsh", "-NoProfile", "-File", "{{HOME_FWD}}/.config/yasb/reorder.ps1",
                    "-Bar", bar.name, "-Name", held.name, "-Section", target.section, "-Before", target.before]
                save.run()
            }
            onCanceled: arrange.held = null
        }

        Rectangle {
            id: ghost

            visible: arrange.held !== null
            y: (parent.height - height) / 2
            width: arrange.held ? arrange.held.width + 8 : 0
            height: parent.height - 8
            radius: 8
            color: Qt.alpha(bar.theme.colors.accent, 0.25)
            border.width: 1
            border.color: bar.theme.colors.accent
        }

        Rectangle {
            visible: arrange.held !== null
            x: arrange.target ? arrange.target.line : 0
            y: (parent.height - height) / 2
            width: 2
            height: parent.height - 10
            radius: 1
            color: bar.theme.colors.warning
            Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
    }
}
