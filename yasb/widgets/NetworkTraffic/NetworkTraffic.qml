import QtQuick
import Yasb
import Yasb.Widgets

// YASB's NetworkTraffic with its settings; change any value here
NetworkTraffic {
    scale: hover.hovered ? 1.12 : 1
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }

    HoverHandler {
        id: hover
    }

    NetworkTrafficMonitor {
        id: traffic
    }

    settings {
        // Label placeholders: {download_speed} {upload_speed}, 0 below minimumDownloadRate and minimumUploadRate;
        // {session_downloaded} {session_uploaded} {session_time} while YASB runs; {today_downloaded} {today_uploaded},
        // {week_downloaded} {week_uploaded} and {month_downloaded} {month_uploaded} for the last 7 and 30 days, from
        // Windows' usage estimates; {network} {adapter} {ip}. Such as "↓ {download_speed}  ↑ {upload_speed}".
        // Right-click shows the alternate label.
        // The speed appears while more than 2 MB/s is moving either way
        label: traffic.data.downloadRate > 2000000 ? "\u2193 {download_speed}" : traffic.data.uploadRate > 2000000 ? "\u2191 {upload_speed}" : ""
        alternateLabel: "↓ {session_downloaded}  ↑ {session_uploaded}"
        // "auto" follows the adapter Windows uses for internet; an adapter name, such as "Ethernet" or "Wi-Fi", watches that
        // adapter alone, even when another one carries the internet
        interfaceName: "auto"
        updateInterval: 1000
        speedUnit: "bits"
        decimals: 1
        // Bar-label thresholds in bytes per second; the popup always shows the measured rates
        minimumUploadRate: 1000
        minimumDownloadRate: 1000
        hideWhenOffline: false
        showInterfaceName: true
        showInternetInfo: true
        tooltip: true
        icon: "\ueda3"
        iconSize: theme.bar.iconFont.pixelSize
        hotkey: ""
        alternateHotkey: ""
        resetHotkey: ""
        labelWidth: 0
        labelAlignment: Qt.AlignLeft
        popupWidth: 404
        // Where the popup lines up with the widget: left, center or right; top, center or bottom on a vertical bar
        popupAlignment: "center"
        // Text on the bar takes the theme's colour, and labels the bar's font; parts set in font replace the bar's
        textColor: theme.colors.text
        iconFont.family: theme.bar.iconFont.family
        iconFont.weight: theme.bar.iconFont.weight
        iconFont.variableAxes: theme.bar.iconFont.variableAxes
        // The download and upload graphs, and the internet status while there is internet
        downColor: "#FF5C05"
        upColor: "#FFBD0D"
        internetColor: theme.dark ? "#8fd5a4" : "#237b45"
        // The chosen period's tab, and the card with the numbers of the pointed sample
        // The tab takes the selected fill over a card: a card alone is fainter in dark mode than a tab under the pointer
        tabColor: Qt.tint(theme.colors.card, theme.colors.selected)
        tabBorderColor: theme.colors.cardBorder
        // The numbers card floats over the graph, so it takes the menu's colours, which hide what is behind it
        detailColor: theme.menu.background
        detailBorderColor: theme.menu.border
        // The popup: the theme's, unless set here
        popupColor: theme.popup.background
        popupBorderColor: theme.popup.border
        popupTextColor: theme.colors.text
        popupSecondaryTextColor: theme.colors.textSecondary
        popupRadius: theme.popup.radius
        popupGap: theme.popup.gap
        // Text in the popup: the theme's font family, in this widget's sizes
        popupFont.family: theme.popup.font.family
        popupFont.pixelSize: 13
        popupOpenDuration: theme.popup.openDuration
        popupCloseDuration: theme.popup.closeDuration
        popupSecondaryBackgroundColor: theme.colors.backgroundSecondary
        popupDividerColor: theme.colors.divider
        popupTertiaryTextColor: theme.colors.textTertiary
        popupHoverColor: theme.colors.hover
        popupTitleFont.family: theme.popup.font.family
        popupTitleFont.pixelSize: 16
        popupTitleFont.weight: 600
        popupSmallFont.family: theme.popup.font.family
        popupSmallFont.pixelSize: 12
        // The connection's name and the history's heading, the date of the pointed day, each live rate, and the
        // total over the period
        popupStrongFont.family: theme.popup.font.family
        popupStrongFont.pixelSize: 14
        popupStrongFont.weight: 600
        detailTitleFont.family: theme.popup.font.family
        detailTitleFont.pixelSize: 13
        detailTitleFont.weight: 600
        rateFont.family: theme.popup.font.family
        rateFont.pixelSize: 20
        rateFont.weight: 600
        totalFont.family: theme.popup.font.family
        totalFont.pixelSize: 25
        totalFont.weight: 600
        popupIcons {
            refresh: "\ue72c"
            pin: "\ue840"
            unpin: "\ue77a"
            wifi: "\ue701"
            ethernet: "\ue839"
        }
        popupIconFont.family: theme.popup.iconFont.family
        popupIconFont.weight: theme.popup.iconFont.weight
        popupIconFont.variableAxes: theme.popup.iconFont.variableAxes
        // The glyphs of the history's buttons, and of the connection
        popupIconSize: 14
        connectionIconSize: 19
    }
}
