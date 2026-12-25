import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.common
import qs.services

// The control center's first page in the dots look (Style.skin "dots"): no
// boxes, thin lines between the parts. Connections and display two to a row
// as round buttons with their names; brightness, sound and mic as rows of
// dots; the song; the other switches; what waits (updates) and what's used
// (Claude, Codex); the battery and the footer's buttons. The tiles are the
// same ones as ever (control/ControlTiles.qml, Style.controlTiles), only
// drawn for this place (Tile.form); Edit shows them as the grid.
Column {
    id: root

    spacing: 15

    function shownOf(kind) {
        return ControlTiles.chosenOf(kind).filter(id => ControlTiles.availableNow(id));
    }
    function has(id) {
        return ControlTiles.chosen.includes(id) && ControlTiles.availableNow(id);
    }

    component Placed: Loader {
        id: placed
        required property var modelData
        property string form: "tile"
        readonly property bool ready: ControlTiles.availableNow(modelData)
        sourceComponent: ControlTiles.spec(modelData)?.tile ?? null
        visible: ready && item !== null
        onLoaded: item.form = placed.form
    }
    component Line: Rectangle {
        width: root.width
        height: 1
        color: Style.dotLine
    }

    // ---- Connections, then night light and dark mode ------------------------------------
    Grid {
        id: pairs
        readonly property var ids: ControlTiles.chosenOf("connection").concat(ControlTiles.chosenOf("display"))
        visible: ids.length > 0
        columns: 2
        columnSpacing: 10
        rowSpacing: 13

        Repeater {
            model: pairs.ids
            Placed {
                form: "pair"
                width: (root.width - pairs.columnSpacing) / 2
            }
        }
    }
    Line { visible: pairs.visible }

    // ---- Levels ------------------------------------------------------------------------------
    Column {
        width: parent.width
        spacing: 8

        DotLevel {
            width: parent.width
            visible: Brightness.ready
            value: Brightness.value
            canMute: false
            icon: Brightness.value < 0.34 ? "brightness_low" : Brightness.value < 0.67 ? "brightness_medium" : "brightness_high"
            onMoved: value => ControlState.setBrightness(Math.max(0.01, value))
            action: "brightness_auto"
            actionOn: AutoBrightness.enabled
            onActionClicked: ControlState.act("auto brightness " + !AutoBrightness.enabled, () => AutoBrightness.toggle())
        }
        DotLevel {
            width: parent.width
            value: ControlState.sink?.audio?.volume ?? 0
            muted: ControlState.sink?.audio?.muted ?? false
            icon: muted || value === 0 ? "volume_off" : value < 0.34 ? "volume_mute" : value < 0.67 ? "volume_down" : "volume_up"
            onMoved: value => ControlState.setVolume(ControlState.sink, value)
            onIconClicked: ControlState.toggleMute(ControlState.sink)
            action: "tune"
            onActionClicked: ControlState.page = "audio"
        }
        // Apps playing sound: a level for each (when any play).
        AppVolumes {
            width: parent.width
        }
        DotLevel {
            width: parent.width
            visible: ControlState.source !== null
            value: ControlState.source?.audio?.volume ?? 0
            muted: ControlState.source?.audio?.muted ?? false
            icon: muted ? "mic_off" : "mic"
            onMoved: value => ControlState.setVolume(ControlState.source, value)
            onIconClicked: ControlState.toggleMute(ControlState.source)
        }
    }
    Line {}

    // ---- The song ---------------------------------------------------------------------------
    DotSong {
        id: song
        width: parent.width
    }
    Line { visible: song.visible }

    // ---- The other switches ------------------------------------------------------------------
    Grid {
        id: rounds
        readonly property int shown: root.shownOf("round").length
        readonly property int perRow: Math.max(1, Style.ccRoundsPerRow)
        visible: shown > 0
        columns: perRow
        rowSpacing: 8

        Repeater {
            model: ControlTiles.chosenOf("round")
            Placed {
                form: "round"
                width: root.width / rounds.perRow
            }
        }
    }
    Line { visible: rounds.visible }

    // ---- Updates, and what of Claude's and Codex's limits is used ----------------------------
    Column {
        id: rows
        width: parent.width
        // (Not the rows' own `visible`: that's no as long as this one is.)
        readonly property bool updatesNow: updates.active && Updates.count > 0
        readonly property bool usageNow: usage.active && AiUsage.any
        visible: updatesNow || usageNow
        spacing: 4

        // The service checks while its tile is chosen, as with the tile.
        Loader {
            id: updates
            width: parent.width
            active: root.has("updates")
            visible: rows.updatesNow
            sourceComponent: DotInfo {
                icon: "deployed_code_update"
                label: "Updates"
                number: Updates.count
                onClicked: {
                    const screen = QsWindow.window?.screen?.name ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "");
                    ControlState.close();
                    UpdatesState.show(screen, Qt.rect(0, 0, 0, 0));
                }
                Component.onCompleted: Updates.use(true)
                Component.onDestruction: Updates.use(false)
            }
        }
        Loader {
            id: usage
            width: parent.width
            active: root.has("aiusage")
            visible: rows.usageNow
            sourceComponent: Column {
                id: both
                spacing: 4
                Component.onCompleted: AiUsage.use(true)
                Component.onDestruction: AiUsage.use(false)
                function open() {
                    ControlState.close();
                    BarPopupState.show("aiusage", "", Qt.rect(0, 0, 0, 0));
                }
                // As the tile says it: Claude's session, the fuller of Codex's windows.
                readonly property real claude: AiUsage.claude.data?.session?.percent ?? -1
                readonly property real codex: {
                    const w = AiUsage.codex.present ? AiUsage.windowsOf(AiUsage.codex) : [];
                    return w.length > 0 ? Math.max(...w.map(x => x.percent)) : -1;
                }

                DotInfo {
                    width: both.width
                    visible: AiUsage.claude.present
                    icon: "data_usage"
                    label: "Claude"
                    percent: both.claude
                    note: AiUsage.claude.phase === "expired" ? "Sign in" : ""
                    onClicked: both.open()
                }
                DotInfo {
                    width: both.width
                    visible: AiUsage.codex.present
                    icon: AiUsage.claude.present ? "" : "data_usage"
                    label: "Codex"
                    percent: both.codex
                    note: AiUsage.codex.phase === "expired" ? "Sign in" : ""
                    onClicked: both.open()
                }
            }
        }
    }
    Line { visible: rows.visible }

    // ---- Battery, then the one-shot buttons, lock, settings, power ----------------------------
    Item {
        id: footer
        width: parent.width
        height: 30

        StyledText {
            readonly property var battery: UPower.displayDevice
            readonly property bool charging: battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.PendingCharge
            readonly property real seconds: charging ? battery.timeToFull : battery.timeToEmpty
            readonly property int h: Math.floor(seconds / 3600)
            readonly property int m: Math.round((seconds % 3600) / 60)
            x: 2
            anchors.verticalCenter: parent.verticalCenter
            visible: battery.isLaptopBattery
            width: Math.min(implicitWidth, footer.width - icons.width - 12)
            elide: Text.ElideRight
            text: Math.round(battery.percentage * 100) + "%" + (seconds > 0 ? "  ·  " + (h > 0 ? h + "h " : "") + m + "m" : "")
            color: Colors.textOnSurfaceVariant
        }

        Row {
            id: icons
            anchors.right: parent.right
            anchors.rightMargin: -6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Repeater {
                model: ControlTiles.chosenOf("action")
                Placed { form: "icon" }
            }
            component Foot: Clickable {
                property alias icon: symbol.name
                implicitHeight: 32
                Icon { id: symbol; size: 20 }
            }
            Foot { icon: "edit"; onClicked: ControlState.editing = true }
            // The list out of this panel (MorphSwap, as in MainPage.qml).
            Foot {
                icon: Notifs.unread > 0 && !Notifs.dnd ? "notifications_unread" : "notifications"
                onClicked: {
                    MorphSwap.begin();
                    ControlState.close();
                    Notifs.setCenter(true);
                    MorphSwap.end();
                }
            }
            Foot {
                icon: "lock"
                onClicked: {
                    ControlState.close();
                    ControlState.act("lock", () => Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/qs-lock"]));
                }
            }
            Foot {
                icon: "settings"
                onClicked: {
                    ControlState.close();
                    ControlState.act("settings", () => Panels.settings());
                }
            }
            Foot {
                icon: "power_settings_new"
                onClicked: {
                    ControlState.close();
                    SessionState.show();
                }
            }
        }
    }
}
