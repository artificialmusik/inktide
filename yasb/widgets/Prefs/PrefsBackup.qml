pragma ComponentBehavior: Bound

import QtQuick

// Zipped copies of this setup's settings, and the way back to one.
Item {
    id: view

    required property var prefs
    readonly property var theme: prefs.theme
    property var state: null
    property string wrong: ""
    property string note: ""
    property string asked: ""        // the backup whose Restore was pressed once

    function take(data) {
        wrong = data?.error ?? (data ? "" : "No answer")
        if (data?.list) {
            state = data
            note = data.note
        }
    }
    Component.onCompleted: prefs.call(prefs.script("backups"), take)

    PrefsText { theme: view.theme; text: "Backup"; font.pixelSize: 18; font.weight: 600 }
    PrefsText {
        theme: view.theme
        y: 26
        width: parent.width
        text: view.wrong || view.note || "Your settings, widgets and themes in one zip, kept in your Documents folder"
            + ((view.state?.folder ?? "").includes("OneDrive") ? " (which OneDrive syncs)." : ".") + " Pictures, logs and programs stay out."
        font.pixelSize: 12
        color: view.wrong || view.note ? view.theme.colors.accent : view.theme.colors.textTertiary
    }

    Row {
        y: 54
        spacing: 8
        PrefsChip {
            theme: view.theme
            label: "Back up now"
            on: true
            enabled: !view.prefs.busy
            onPressed: view.prefs.call(view.prefs.script("backup"), view.take)
        }
        PrefsChip {
            theme: view.theme
            label: "Open the folder"
            onPressed: view.prefs.call(view.prefs.script("open"), () => {})
        }
    }

    Column {
        y: 100
        width: parent.width
        spacing: 6

        PrefsText {
            theme: view.theme
            visible: view.state !== null && view.state.list.length === 0
            text: "No backups yet."
            color: view.theme.colors.textSecondary
        }

        Repeater {
            model: view.state?.list ?? []
            Rectangle {
                id: copy
                required property var modelData
                width: parent.width
                height: 40
                radius: 12
                color: view.theme.colors.control

                PrefsText { theme: view.theme; x: 14; anchors.verticalCenter: parent.verticalCenter; text: copy.modelData.when }
                PrefsText {
                    theme: view.theme
                    x: 220
                    anchors.verticalCenter: parent.verticalCenter
                    text: copy.modelData.size + (copy.modelData.name.endsWith("-before-restore.zip") ? "   taken before a restore" : "")
                    color: view.theme.colors.textTertiary
                    font.pixelSize: 11
                }
                PrefsChip {
                    theme: view.theme
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    height: 28
                    label: view.asked === copy.modelData.name ? "Press again to restore" : "Restore"
                    on: view.asked === copy.modelData.name
                    enabled: !view.prefs.busy
                    onPressed: {
                        if (view.asked !== copy.modelData.name) {
                            view.asked = copy.modelData.name
                            return
                        }
                        view.asked = ""
                        view.prefs.keep("")
                        view.prefs.call(view.prefs.script("restore", copy.modelData.name), view.take)
                    }
                }
            }
        }
    }
}
