import QtQuick
import Yasb
import Yasb.Bar

// the chosen city now. A click opens the island's Weather tab on the same bar.
Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme

    implicitWidth: weather.ready ? label.implicitWidth : 0
    implicitHeight: 30
    visible: weather.ready

    function weatherGlyph(name) {
        if (name.startsWith("sunny")) return "\u2600\ufe0f"
        if (name.startsWith("clear")) return "\ud83c\udf19"
        if (name.startsWith("cloudy")) return "\u2601\ufe0f"
        if (name.startsWith("foggy")) return "\ud83c\udf2b\ufe0f"
        if (name.startsWith("drizzle") || name.startsWith("rainy")) return "\ud83c\udf27\ufe0f"
        if (name.startsWith("snowy")) return "\u2744\ufe0f"
        if (name.startsWith("thunder")) return "\u26c8\ufe0f"
        return "\ud83c\udf21\ufe0f"
    }

    function island() {
        for (const slot of bar.slots)
            for (const child of slot.content.children)
                if (child.modelData?.name === "Island")
                    return child.item
        return null
    }

    WeatherForecast {
        id: weather
        units: "imperial"
        timeFormat: "12h"
        updateInterval: 900000
        hideDecimal: true
        Component.onCompleted: setLocation({ name: "New York", latitude: 40.7128, longitude: -74.006 })
    }

    Text {
        id: label
        anchors.centerIn: parent
        text: weather.ready ? `${root.weatherGlyph(weather.condition)} ${weather.values.temp}` : ""
        color: root.theme.colors.text
        font: root.theme.bar.font
        scale: area.containsMouse ? 1.12 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.island()?.openTab("weather", root)
    }
}
