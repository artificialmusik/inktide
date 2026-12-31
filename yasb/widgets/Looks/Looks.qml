import QtQuick
import Yasb
import Yasb.Bar

// Takes no room on the bar. Tells looks.ps1 when this screen changes workspace.
Item {
    id: looks

    required property BarBase bar
    implicitWidth: 0
    implicitHeight: 0

    readonly property string yasb: String(Qt.resolvedUrl("../../")).replace("file:///", "")
    readonly property bool primary: Screen.virtualX === 0 && Screen.virtualY === 0
    readonly property string here: list.workspaces.find(w => w.displayed)?.name ?? ""
    property string told: ""
    readonly property string spot: Screen.virtualX + "," + Screen.virtualY
    onSpotChanged: { told = ""; settle.restart() }

    GlazewmWorkspaceList {
        id: list
        serverUri: "ws://127.0.0.1:6123"
        screenName: looks.bar.screenName
        monitorExclusive: true
        appIcons: ({ enabledPopulated: false, enabledActive: false, enabledFocused: null, maxIcons: 0, hideDuplicates: false, hideFloating: false })
    }

    // Flicking past workspaces shouldn't redraw each one
    onHereChanged: settle.restart()
    Timer { id: settle; interval: 180; onTriggered: looks.tell() }

    property bool busy: false
    function tell() {
        if (busy || here === "" || here === told) return
        busy = true
        told = here
        run.command = ["pwsh", "-NoProfile", "-File", yasb + "looks.ps1", "-Do", "switch",
            "-Screen", primary ? "main" : looks.bar.name, "-Spot", spot, "-Workspace", here]
        run.run()
    }
    Process {
        id: run
        timeout: 30000
        onFinished: { looks.busy = false; looks.tell() }
    }
}
