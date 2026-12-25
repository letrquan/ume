import QtQuick
import Quickshell
import qs.common
import qs.services

// This month, today on a white dot; the days gone are grey. A mark under the
// days with events (Settings → Calendar & weather). Look only: the bar's
// clock opens the calendar.
Card {
    id: root

    readonly property date today: clock.date
    readonly property var dateLocale: Style.clockLocale !== "" ? Qt.locale(Style.clockLocale) : Qt.locale()
    readonly property int year: today.getFullYear()
    readonly property int month: today.getMonth()
    readonly property int date: today.getDate()
    // Monday first: how many empty places come before the 1st.
    readonly property int lead: (new Date(year, month, 1).getDay() + 6) % 7
    readonly property int days: new Date(year, month + 1, 0).getDate()

    implicitWidth: 296
    implicitHeight: 262

    SystemClock {
        id: clock
        precision: SystemClock.Hours
    }

    DotText {
        id: big
        x: 22
        y: 12
        px: 50
        text: root.date
    }
    StyledText {
        x: big.x + big.width + 14
        y: 21
        text: root.dateLocale.standaloneMonthName(root.month)
        font.pixelSize: 17
    }
    StyledText {
        x: big.x + big.width + 14
        y: 43
        text: root.dateLocale.dayName(root.today.getDay())
        color: Colors.textOnSurfaceVariant
    }

    Repeater {
        model: 7
        StyledText {
            required property int index
            x: 18 + index * 37
            y: 78
            width: 38
            horizontalAlignment: Text.AlignHCenter
            text: root.dateLocale.dayName((index + 1) % 7, Locale.NarrowFormat)
            role: "caption"
            color: Colors.outline
        }
    }
    Repeater {
        model: root.days

        Item {
            id: day
            required property int index
            readonly property int n: index + 1
            readonly property bool now: n === root.date
            readonly property int place: root.lead + index
            // (Six rows in a long month sit a little closer.)
            readonly property real row: root.lead + root.days > 35 ? 25 : 28.5
            readonly property int events: Events.enabled && Events.revision >= 0 ? Events.count(new Date(root.year, root.month, n)) : 0
            x: 18 + place % 7 * 37
            y: 101 + Math.floor(place / 7) * row
            width: 38
            height: 28

            Rectangle {
                anchors.centerIn: parent
                visible: day.now
                width: 28
                height: 28
                radius: 14
                color: Colors.textOnSurface
            }
            StyledText {
                anchors.centerIn: parent
                text: day.n
                role: "caption"
                color: day.now ? "black" : day.n < root.date ? Colors.outline : Colors.textOnSurface
            }
            Rectangle {
                visible: day.events > 0 && !day.now
                anchors.horizontalCenter: parent.horizontalCenter
                y: 24
                width: 4
                height: 4
                radius: 2
                color: Colors.textOnSurface
            }
        }
    }
}
