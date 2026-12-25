pragma Singleton
import QtQuick
import Quickshell

// Shared between the bar and what grows out of its islands (the
// notification island, the launcher, the clipboard, the calendar, the Now
// Playing card, the news place and the wallpaper picker from the middle one, the control center from the right one, the System popup
// from any of the three): how wide those
// islands are right now, and whether something stands in for them. Each
// owner has its own flag, so one closing never gives an island back under
// another.
Singleton {
    property real centerWidth: 200
    property bool notifCovering: false
    property bool launcherCovering: false
    property bool clipboardCovering: false
    property bool calendarCovering: false
    property bool pickerCovering: false
    // A live activity (services/Activities.qml) grown out of the island.
    property bool activityCovering: false
    // The Now Playing card (click the song).
    property bool nowPlayingCovering: false
    // The news place (the Copilot key).
    property bool newsCovering: false
    // The drop card (files dragged over the bar, bar/DropWindow.qml).
    property bool dropCovering: false
    readonly property bool takenOver: notifCovering || launcherCovering || clipboardCovering || calendarCovering || pickerCovering || activityCovering || nowPlayingCovering
        || newsCovering || dropCovering

    // takenOver, on one screen's bar: a panel stands in for the island only on
    // the screen it opened on (Monitors.panelScreen); notifications, live
    // activities and the rest show on every screen.
    function takenOverOn(screenName) {
        return notifCovering || activityCovering || newsCovering || dropCovering
            || (launcherCovering && LauncherState.screen === screenName)
            || (clipboardCovering && ClipboardState.screen === screenName)
            || (calendarCovering && CalendarState.screen === screenName)
            || (pickerCovering && Wallpaper.pickerScreen === screenName)
            || (nowPlayingCovering && NowPlayingState.screen === screenName);
    }

    property real rightWidth: 300
    property bool controlCovering: false

    // The System popup (click a stat on the bar) grows out of whichever
    // island holds the stat: this one is hidden while it covers it.
    property real leftWidth: 200
    property bool sysmonCovering: false
    property string sysmonIsland: "right"   // left | center | right

    // ---- Bar buttons under a panel (Style.motionFromSource) ----------------------------
    // The control center and the notification center cover the bar while
    // open (a click outside closes them). Their buttons say where they are,
    // so a click on the other one's button turns one panel into the other
    // (MorphSwap) instead of only closing it. kind: "notifications" (the
    // bell) or "status" (the control center's button).
    // where(): { screen, rect } of the button on its screen, or null.
    property var spots: []
    function addSpot(kind, item, where) {
        spots = spots.filter(s => s.item !== item).concat([{ kind: kind, item: item, where: where }]);
    }
    function dropSpot(item) {
        spots = spots.filter(s => s.item !== item);
    }
    // The kind of button at (x, y) on that screen, or "".
    function spotAt(screenName, x, y) {
        for (const s of spots) {
            const w = s.item.visible ? s.where() : null;
            if (!w || w.screen !== screenName)
                continue;
            const r = w.rect;
            if (x >= r.x && x <= r.x + r.width && y >= r.y && y <= r.y + r.height)
                return s.kind;
        }
        return "";
    }

    // ---- The middle island pulled down (bar/IslandGestures.qml) ----
    // From letting go past the point where its card opens until that card
    // covers the island (or 500 ms): the stretched island's size now
    // (centered on the middle island, its top where the island's is) and
    // how fast it's growing down (px/s), so the card grows on from there
    // (MorphCard's openFrom*, bound in NowPlayingView and CalendarView)
    // instead of from the island's own size.
    property bool peeking: false
    property real peekWidth: 0
    property real peekHeight: 0
    property real peekRadius: 0
    property real peekVelocity: 0
    // A card here can do that (its MorphCard has openFrom*): the stretch
    // then carries on until the card is over it, else it springs back.
    property bool peekHook: false
}
