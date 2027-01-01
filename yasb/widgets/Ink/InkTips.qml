pragma ComponentBehavior: Bound

import QtQuick
import Yasb.Bar

// Redresses every hover label on the bar, YASB's own widgets included: a drop of ink
// that falls from the bar, in the theme's colors and font. One of these per bar is enough.
Item {
    id: tips

    required property BarBase bar

    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: tips.walk(tips.Window.contentItem, 0)
    }

    function walk(node, depth) {
        if (!node || depth > 14)
            return
        const inside = node.data
        for (let i = 0; i < (inside?.length ?? 0); i++) {
            const thing = inside[i]
            if (!thing)
                continue
            if (thing.delay !== undefined && thing.timeout !== undefined && thing.popupType !== undefined)
                dress(thing)
            else if (thing.data !== undefined)
                walk(thing, depth + 1)
        }
    }

    function dress(tip) {
        if (tip.background?.objectName === "ink")
            return
        tip.padding = 0
        tip.leftPadding = 24
        tip.rightPadding = 24
        tip.topPadding = 7
        tip.bottomPadding = 13
        tip.topInset = 0
        tip.bottomInset = 0
        tip.leftInset = 0
        tip.rightInset = 0
        tip.background = drop.createObject(tip, { tip: tip })
        tip.contentItem = words.createObject(tip, { tip: tip })
        // Hung from the bar's edge, wherever the widget sits in it
        tip.aboutToShow.connect(() => {
            const at = tip.parent.mapToItem(null, 0, 0).y
            tip.y = tips.bar.edge === "bottom" ? -tip.implicitHeight - at : tips.bar.height - at
        })
    }

    Component {
        id: drop

        Item {
            id: back

            property var tip
            property real poured: 1

            objectName: "ink"

            NumberAnimation { id: pour; target: back; property: "poured"; from: 0.25; to: 1; duration: 300; easing.type: Easing.OutBack }
            Connections {
                target: back.tip
                function onAboutToShow() { pour.restart() }
            }

            Ink {
                width: parent.width
                height: parent.height * back.poured
                y: flipped ? parent.height - height : 0
                fillet: 12
                foot: 16
                flipped: tips.bar.edge === "bottom"
                tint: Qt.alpha(tips.bar.theme.popup.background, 0.96)
            }
        }
    }

    Component {
        id: words

        Text {
            property var tip

            text: tip?.text ?? ""
            color: tips.bar.theme.colors.text
            font.family: tips.bar.theme.popup.font.family
            font.pixelSize: 12
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
