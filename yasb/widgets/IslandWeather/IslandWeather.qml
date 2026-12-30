pragma ComponentBehavior: Bound

import QtQuick
import Yasb

// The island's weather page: now, the next hours, the days ahead and the details.
Item {
    id: page

    required property var theme
    required property var forecast
    required property var glyph     // condition -> symbol
    signal closeRequested

    readonly property var now: forecast.values ?? ({})
    readonly property var hours: (forecast.upcoming ?? []).slice(0, 12)
    readonly property var days: (forecast.days ?? []).slice(0, 7)
    readonly property var today: days[0] ?? ({})
    readonly property real coldest: Math.min(...days.map(d => d.low))
    readonly property real warmest: Math.max(...days.map(d => d.high))

    Process { id: browser; command: ["explorer.exe", "https://forecast.weather.gov/MapClick.php?lat=40.7128&lon=-74.006"] }

    component Words: Text {
        color: page.theme.colors.text
        font.family: page.theme.popup.font.family
        font.pixelSize: 13
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    component Card: Rectangle {
        radius: 18
        color: page.theme.colors.card
    }

    component Pill: Rectangle {
        id: pill
        property string text
        property bool lit: false
        signal pressed
        width: word.implicitWidth + 24
        height: 30
        radius: 15
        color: lit ? page.theme.colors.accent : hit.containsMouse ? page.theme.colors.hover : page.theme.colors.control
        Words { id: word; anchors.centerIn: parent; text: pill.text; font.pixelSize: 12; elide: Text.ElideNone; color: pill.lit ? page.theme.colors.textOnAccent : page.theme.colors.text }
        MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pill.pressed() }
    }

    // ---- Now ----
    Card {
        id: current
        width: 330
        height: parent.height

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 22
            spacing: 4
            Words { anchors.horizontalCenter: parent.horizontalCenter; text: page.now.location ?? ""; font.pixelSize: 16; font.weight: 700; elide: Text.ElideNone }
            Words { anchors.horizontalCenter: parent.horizontalCenter; text: page.glyph(page.forecast.condition); font.pixelSize: 84 }
            Words { anchors.horizontalCenter: parent.horizontalCenter; text: page.now.temp ?? "\u2026"; font.pixelSize: 64; font.weight: 700; color: page.theme.colors.accent; elide: Text.ElideNone }
            Words { anchors.horizontalCenter: parent.horizontalCenter; text: page.now.condition_text ?? ""; font.pixelSize: 15; elide: Text.ElideNone }
            Words { anchors.horizontalCenter: parent.horizontalCenter; text: "Feels " + (page.now.feelslike ?? ""); color: page.theme.colors.textSecondary; elide: Text.ElideNone }
        }

        Grid {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: more.top
            anchors.bottomMargin: 14
            columns: 2
            spacing: 8
            Repeater {
                model: [
                    ["High / Low", (page.now.max_temp ?? "") + " / " + (page.now.min_temp ?? "")],
                    ["Wind", page.now.wind ?? ""],
                    ["Humidity", page.now.humidity ?? ""],
                    ["Rain chance", page.now.precipitation_probability ?? ""],
                    ["Sunrise", page.today.sunriseText ?? ""],
                    ["Sunset", page.today.sunsetText ?? ""],
                    ["Pressure", page.now.pressure ?? ""],
                    ["Cloud", page.now.cloud ?? ""]
                ]
                Rectangle {
                    id: fact
                    required property var modelData
                    width: 147
                    height: 52
                    radius: 12
                    color: page.theme.colors.control
                    Words { x: 12; y: 7; text: fact.modelData[0]; font.pixelSize: 11; color: page.theme.colors.textTertiary }
                    Words { x: 12; y: 25; width: parent.width - 20; text: String(fact.modelData[1]); font.pixelSize: 14; font.weight: 600 }
                }
            }
        }
        Pill {
            id: more
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            text: "Full forecast"
            onPressed: { browser.start(); page.closeRequested() }
        }
    }

    // ---- Next hours ----
    Card {
        id: hourly
        x: current.width + 12
        width: parent.width - x
        height: 200

        Words { x: 18; y: 14; text: "Next 12 hours"; font.pixelSize: 15; font.weight: 700 }
        Row {
            x: 12
            y: 46
            Repeater {
                model: page.hours
                Item {
                    id: hour
                    required property var modelData
                    width: (hourly.width - 24) / 12
                    height: 144
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.now ? "Now" : hour.modelData.timeText.replace(":00", ""); font.pixelSize: 11; color: page.theme.colors.textSecondary; elide: Text.ElideNone }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; y: 28; text: page.glyph(hour.modelData.condition); font.pixelSize: 24 }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; y: 68; text: hour.modelData.temperatureText; font.pixelSize: 15; font.weight: 600; elide: Text.ElideNone }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 98
                        width: 8
                        height: 26
                        radius: 4
                        color: page.theme.colors.control
                        Rectangle { anchors.bottom: parent.bottom; width: 8; radius: 4; height: 26 * (hour.modelData.precipitationChance ?? 0) / 100; color: "#4FA8FF" }
                    }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; y: 126; text: (hour.modelData.precipitationChance ?? 0) + "%"; font.pixelSize: 10; color: page.theme.colors.textTertiary; elide: Text.ElideNone }
                }
            }
        }
    }

    // ---- Days ahead ----
    Card {
        x: hourly.x
        width: hourly.width
        anchors.top: hourly.bottom
        anchors.topMargin: 12
        anchors.bottom: parent.bottom

        Words { x: 18; y: 14; text: "Days ahead"; font.pixelSize: 15; font.weight: 700 }
        Column {
            x: 18
            y: 46
            width: parent.width - 36
            Repeater {
                model: page.days
                Item {
                    id: day
                    required property var modelData
                    required property int index
                    readonly property real span: Math.max(1, page.warmest - page.coldest)
                    width: parent.width
                    height: (page.height - 270) / 7
                    Words { anchors.verticalCenter: parent.verticalCenter; text: day.index === 0 ? "Today" : Qt.locale().dayName(day.modelData.weekday, Locale.LongFormat); font.pixelSize: 14; elide: Text.ElideNone }
                    Words { x: 130; anchors.verticalCenter: parent.verticalCenter; text: page.glyph(day.modelData.condition); font.pixelSize: 22 }
                    Words { x: 178; anchors.verticalCenter: parent.verticalCenter; text: (day.modelData.precipitationChance ?? 0) + "%"; font.pixelSize: 11; color: "#4FA8FF"; elide: Text.ElideNone }
                    Words { x: 236; anchors.verticalCenter: parent.verticalCenter; text: day.modelData.lowText; color: page.theme.colors.textSecondary; elide: Text.ElideNone }
                    Rectangle {
                        id: track
                        x: 282
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - 56
                        height: 8
                        radius: 4
                        color: page.theme.colors.control
                        Rectangle {
                            x: track.width * (day.modelData.low - page.coldest) / day.span
                            width: Math.max(8, track.width * (day.modelData.high - day.modelData.low) / day.span)
                            height: 8
                            radius: 4
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: page.theme.colors.warning }
                                GradientStop { position: 1; color: page.theme.colors.accent }
                            }
                        }
                    }
                    Words { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: day.modelData.highText; font.weight: 600; elide: Text.ElideNone }
                }
            }
        }
    }
}
