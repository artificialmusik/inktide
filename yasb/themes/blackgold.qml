import QtQuick
import Yasb.Themes

// Written by theme.ps1 (scheme: fire). Black, neutral edges, accents from the chosen scheme.
Theme {
    colors {
        text: "#ECECEE"
        textSecondary: "#B4B4BA"
        textTertiary: "#7C7C84"
        textOnAccent: "#0E0E10"
        background: "#0A0A0B"
        card: "#161618"
        cardBorder: "#2C2C2E"
        border: "#2C2C2E"
        divider: "#2C2C2E"
        hover: Qt.alpha("#FF5C05", 0.22)
        pressed: Qt.alpha("#FF5C05", 0.14)
        selected: Qt.alpha("#FF5C05", 0.26)
        control: "#1C1C1F"
        controlHover: "#29292D"
        controlBorder: "#2C2C2E"
        accent: "#FF5C05"
        warning: "#FFBD0D"
        critical: "#FF2A1F"
    }

    bar {
        background: "#CC0A0A0B"
        border: "#2C2C2E"
        // One glyph size for every icon on the bar
        iconFont.pixelSize: 16
    }

    popup {
        background: "#CC0A0A0B"
        border: "#2C2C2E"
    }

    menu {
        background: "#E60E0D0C"
        border: "#2C2C2E"
    }
}
