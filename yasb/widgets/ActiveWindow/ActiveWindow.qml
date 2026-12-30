import QtQuick
import Yasb.Widgets

// The focused app's name, on the bar of the screen it is on
ActiveWindow {
    settings {
        label: "{win[app_name]}"
        alternateLabel: "{win[title]}"
        monitorExclusive: true
        showIcon: false
        maxLength: 40
    }
}
