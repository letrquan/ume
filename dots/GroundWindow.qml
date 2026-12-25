import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.desktop
import qs.services

// The desktop of the dots look on one screen, in place of the wallpaper:
// black, a faint grid, the blossom (or the picture itself in dots:
// Style.dotsDesktop), the time, the date, the weather, and the desktop cards
// (month, CPU/memory rings, machines, song, notes) hosted in this same
// PanelWindow so the dots desktop uses one EGL context instead of two.
// Same layer name as the wallpaper: mango has no blur for it.
PanelWindow {
    id: root

    required property ShellScreen modelData
    function hasWidget(name) {
        return Style.desktopWidgets.includes(name);
    }

    screen: modelData
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "black"

    WlrLayershell.namespace: "mine-wallpaper"
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {
        item: cardsLoader.item?.songHit ?? null
        Region {
            item: cardsLoader.item?.machinesHit ?? null
        }
        Region {
            item: cardsLoader.item?.notesHit ?? null
        }
    }

    // Drawn for 1536 x 960 (a 1920 x 1200 screen at 1.25); others scale it.
    readonly property real k: Math.min(width / 1536, height / 960)

    readonly property string kind: Style.dotsDesktop
    readonly property bool big: kind === "big"
    readonly property bool minimal: kind === "minimal"
    readonly property bool picture: kind === "wallpaper"

    ShaderEffect {
        visible: !root.picture
        anchors.fill: parent
        readonly property real pitch: 24
        readonly property vector2d itemSize: Qt.vector2d(width, height)
        readonly property color color: "#1d1d1d"
        fragmentShader: Qt.resolvedUrl("../common/shaders/dotgrid.frag.qsb")
    }

    Blossom {
        // In the middle, over the dock (the cards leave it 440 of room); the
        // big one comes up from under the screen's edge, dimmer.
        visible: !root.picture
        width: Math.round((root.big ? 1240 : root.minimal ? 400 : 440) * root.k)
        height: width
        pitch: root.big ? 12 * root.k : width / 66
        level: root.big ? 0.3 : 0.42
        x: Math.round((root.width - width) / 2)
        y: root.big ? root.height - Math.round(560 * root.k) : root.height - Math.round(104 * root.k) - height
    }
    Loader {
        anchors.fill: parent
        active: root.picture
        sourceComponent: DotWall {}
    }

    readonly property var dateLocale: Style.clockLocale !== "" ? Qt.locale(Style.clockLocale) : Qt.locale()

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    DotText {
        visible: Style.desktopClock
        centred: root.minimal
        x: root.minimal ? (root.width - width) / 2 : 66 * root.k
        y: (root.minimal ? 74 : 62) * root.k
        px: Math.round((root.minimal ? 220 : 262) * root.k)
        text: Qt.formatTime(clock.date, "HH:mm")
    }
    StyledText {
        id: day
        visible: Style.desktopClock
        x: root.minimal ? (root.width - width) / 2 : 90 * root.k
        y: (root.minimal ? 318 : 356) * root.k
        text: root.dateLocale.toString(clock.date, "dddd d MMMM")
        font.pixelSize: Math.round((root.minimal ? 26 : 34) * root.k)
    }
    Row {
        x: root.minimal ? (root.width - width) / 2 : 90 * root.k
        anchors.top: day.bottom
        anchors.topMargin: 12 * root.k
        visible: Style.desktopClock && Style.desktopClockShowWeather && Weather.enabled && Weather.ready
        spacing: 14 * root.k

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            name: Weather.icon(Weather.code, Weather.isDay)
            size: Math.round(34 * root.k)
            fill: 1
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(Weather.temperature) + "°  " + Weather.words(Weather.code)
            font.pixelSize: Math.round(20 * root.k)
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(Weather.low) + "° / " + Math.round(Weather.high) + "°"
            font.pixelSize: Math.round(20 * root.k)
            color: Colors.textOnSurfaceVariant
        }
    }

    // ---- Desktop cards (consolidated from CardsWindow) ---------------------------------
    // Nobody can see the cards when the screen is off, fullscreen, or tiled
    // windows cover them: the rings, machines card and song clock stop then.
    readonly property bool hasCards: !root.minimal && Style.desktopWidgets.length > 0
    readonly property bool covered: Idle.screenOff || (Fullscreen.active && Fullscreen.monitor === modelData.name) || under
    readonly property bool under: {
        if (!hasCards || !cardsLoader.item)
            return false;
        const name = modelData.name;
        const tag = Monitors.byScreen[name]?.activeTag ?? 0;
        if (tag < 1 || OverviewState.mapped)
            return false;
        const right = modelData.x + root.width - cardsLoader.anchors.rightMargin;
        const left = right - cardsLoader.item.implicitWidth;
        const top = modelData.y + cardsLoader.anchors.topMargin;
        const bottom = top + cardsLoader.item.implicitHeight;
        let hidden = 0;
        for (const t of MangoClients.tiles) {
            if (t.monitor !== name || !t.tags.includes(tag))
                continue;
            hidden += Math.max(0, Math.min(right, t.x + t.width) - Math.max(left, t.x))
                    * Math.max(0, Math.min(bottom, t.y + t.height) - Math.max(top, t.y));
        }
        const area = (right - left) * (bottom - top);
        return area > 0 && hidden > 0.9 * area;
    }

    Loader {
        id: cardsLoader
        active: root.hasCards
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Style.barBottom + 40
        anchors.rightMargin: Math.round(root.width * 90 / 1536)

        sourceComponent: Column {
            id: cards
            spacing: 14
            readonly property Item songHit: song.visible ? song : null
            readonly property Item machinesHit: machines.visible ? machines : null
            readonly property Item notesHit: notes.item

            Row {
                spacing: 14
                visible: month.active || stats.active

                Loader {
                    id: month
                    active: root.hasWidget("calendar")
                    visible: active
                    sourceComponent: MonthCard {}
                }
                Loader {
                    id: stats
                    active: root.hasWidget("system")
                    visible: active
                    sourceComponent: Column {
                        spacing: 14
                        StatRing { kind: "cpu"; seen: !root.covered }
                        StatRing { kind: "memory"; seen: !root.covered }
                    }
                }
            }
            Loader {
                id: machines
                active: root.hasWidget("machines")
                visible: item?.shownNow ?? false
                sourceComponent: HostsCard {
                    seen: !root.covered
                    screenName: root.modelData.name
                }
            }
            Loader {
                id: song
                active: root.hasWidget("music")
                visible: item?.shownNow ?? false
                sourceComponent: SongCard { seen: !root.covered }
            }
            Loader {
                id: notes
                active: root.hasWidget("notes")
                visible: active
                sourceComponent: NotesCard { screenName: root.modelData.name }
            }
        }
    }

    // A press on a card closes an open tray or dock menu.
    MenuCloser {}

    // Nothing to wait for: the bar and the dock may come in.
    Component.onCompleted: Intro.wallpaperShown()
}
