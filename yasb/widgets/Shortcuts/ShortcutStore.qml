import QtQuick
import Yasb

// The editable icon sets. shortcuts.ps1 reads and writes them; this keeps a copy for drawing.
Item {
    id: store

    readonly property string script: "{{HOME_FWD}}/.config/yasb/shortcuts.ps1"
    property var groups: ({})
    property bool busy: false
    property var queue: []
    signal changed()
    readonly property bool matched: groups.matched !== false

    function items(name) { return Array.from(groups[name] ?? []) }

    function args(extra) {
        return ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script].concat(extra)
    }

    // Plain ASCII inside the base64, so symbols and accents arrive as they left
    function pack(value) {
        const s = JSON.stringify(value).replace(/[\u0080-\uffff]/g, c => "\\u" + c.charCodeAt(0).toString(16).padStart(4, "0"))
        const abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
        let out = ""
        for (let i = 0; i < s.length; i += 3) {
            const n = (s.charCodeAt(i) << 16) | ((s.charCodeAt(i + 1) || 0) << 8) | (s.charCodeAt(i + 2) || 0)
            out += abc[n >> 18 & 63] + abc[n >> 12 & 63]
                 + (s.length - i > 1 ? abc[n >> 6 & 63] : "=") + (s.length - i > 2 ? abc[n & 63] : "=")
        }
        return out
    }

    function load() {
        if (!busy)
            reader.run()
    }

    function save(name, list) {
        const next = Object.assign({}, groups)
        next[name] = list
        groups = next
        send(["-Do", "save", "-Group", name, "-Data", pack(list)])
    }

    function setMatched(on) {
        groups = Object.assign({}, groups, { matched: on })
        send(["-Do", "look", "-Data", pack(on ? "matching" : "original")])
    }

    function reset(name) { send(["-Do", "reset", "-Group", name]) }

    // One write at a time, in the order they were asked for
    function send(extra) {
        queue = queue.concat([extra])
        pump()
    }

    function pump() {
        if (busy || !queue.length)
            return
        busy = true
        writer.command = args(queue[0])
        queue = queue.slice(1)
        patience.restart()
        writer.run()
    }

    Process {
        id: reader
        command: store.args(["-Do", "get"])
        format: "json"
        onFinished: if (data?.system && !store.busy) store.groups = data
    }
    Process {
        id: writer
        format: "json"
        onFinished: {
            patience.stop()
            store.busy = false
            if (data?.system && !store.queue.length) {
                store.groups = data
                store.changed()
            }
            store.pump()
        }
    }
    // A write that never answers must not stop the ones behind it
    Timer {
        id: patience
        interval: 15000
        onTriggered: { store.busy = false; store.pump() }
    }

    Component.onCompleted: load()
}
