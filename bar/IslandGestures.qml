import QtQuick
import qs.common
import qs.services

// The middle island under your finger (Style.islandGestures): the
// touchscreen, the pen, the touchpad's click-and-drag or the mouse.
//
//   sideways   what the island shows: today's island (the clock and the
//              song, as set in Bar items), then one live activity at a
//              time, those that go on: the song, Claude Code, the timer.
//
//      ( 09:55 Sun 18 Oct  ♪ song )  ⇄  ( ♪ song · artist )  ⇄  ( ◐ book  working )  ⇄  ( ⏳ 4:12  Timer )
//
//              It follows the finger (with more resistance at either
//              end); let go past 50 px and it goes on to the next one,
//              the island's width springing to that one's with a little
//              overshoot, otherwise it springs back. After 8 s on its own
//              (hovering the island holds that off), or when that activity
//              ends, it goes back to today's island. A click on one does
//              what a click on it does in the bar.
//   down       the island stretches down, the harder the further (a
//              rubber band), turning into a peek of its card; let go past
//              60 px and the card a click opens opens (the song: Now
//              Playing, the clock: the calendar, Claude Code: its window,
//              the timer: its page in the control center), else it springs
//              back. Something with no card (the focus timer, a recording)
//              only gives a little.
// A plain click still does what it did: the drag takes over only once the
// finger has moved 6 px. Hovering and scrolling the song too.
//
// Springs (common/SpringValue.qml: Motion.gooWidth, gooSlide, gooPull) run only
// while something moves; at rest on today's island this changes nothing
// (the island's own width, look and contents, as without it).
//
// Pulled down, the island can't stretch inside the bar's window (it's only
// as tall as the bar, and resizing it on the way makes mango stretch its
// last picture for a few frames): a stand-in window (bar/IslandPeek.qml,
// made at the first pull and let go a moment after the last) takes over.
// A picture of what's in the island is taken as the pull starts; once the
// stand-in is on screen with it, the island hides (`peekCovering`), and the
// stretch catches up with the finger. Back at rest, the island shows again
// first and the stand-in goes after.
//
// Lives inside the island (BarContent: `parent: centerIsland`), over what's
// in it.
Item {
    id: root

    // The middle island (common/Island.qml).
    required property Item island

    readonly property bool on: Style.islandGestures
    readonly property real pad: Style.islandPadding

    anchors.fill: parent
    z: 1

    // ---- What it can show ------------------------------------------------------------------------
    readonly property var player: Players.active
    readonly property bool musicOn: (player?.trackTitle ?? "") !== ""
    readonly property bool agentsOn: Activities.showAgents
    readonly property bool timersOn: Timers.timerState !== "idle" || Timers.ringing
    readonly property bool timerOn: timersOn || FocusTimer.active || (Activities.previewing.timer ?? false)
    readonly property var panes: {
        const list = ["home"];
        if (on) {
            if (musicOn)
                list.push("music");
            if (agentsOn)
                list.push("agents");
            if (timerOn)
                list.push("timer");
        }
        return list;
    }
    // The one shown (or being slid to).
    property string current: "home"
    readonly property int index: Math.max(0, panes.indexOf(current))

    function paneItem(key) {
        return key === "music" ? musicPane : key === "agents" ? agentsPane : key === "timer" ? timerPane : null;
    }
    function widthOf(key) {
        const p = paneItem(key);
        return p ? p.implicitWidth + 2 * pad : root.island.implicitWidth;
    }
    // Where each one starts in the row of them, and between two (a slide
    // of 1.5 is halfway from the second to the third; past either end it
    // goes on the same way).
    function offsetOf(i) {
        let x = 0;
        for (let j = 0; j < i; j++)
            x += widthOf(panes[j]);
        return x;
    }
    function offsetAt(v) {
        const last = panes.length - 1;
        if (v <= 0)
            return v * widthOf(panes[0]);
        if (v >= last)
            return offsetOf(last) + (v - last) * widthOf(panes[last]);
        const i = Math.floor(v);
        return offsetOf(i) + (v - i) * widthOf(panes[i]);
    }
    function widthAt(v) {
        const last = panes.length - 1;
        const c = Math.max(0, Math.min(last, v));
        const i = Math.min(last, Math.floor(c));
        const j = Math.min(last, i + 1);
        return widthOf(panes[i]) + (widthOf(panes[j]) - widthOf(panes[i])) * (c - i);
    }

    // ---- The springs --------------------------------------------------------------------------------
    // Which one shows (an index into `panes`).
    SpringValue { id: slide; k: Motion.gooSlide.k; c: Motion.gooSlide.c }
    // How far the finger has moved them (px), springing back to 0.
    SpringValue { id: drift; k: Motion.gooSlide.k; c: Motion.gooSlide.c; epsilon: 0.05 }
    // The island's width while it slides.
    SpringValue { id: wide; k: Motion.gooWidth.k; c: Motion.gooWidth.c; epsilon: 0.05 }
    // How far it's pulled down (px).
    SpringValue { id: pull; k: Motion.gooPull.k; c: Motion.gooPull.c; epsilon: 0.05 }

    // Sideways: anything but today's island at rest. Then the island takes
    // `width` and what's in it is moved by `homeShift` and cut to it.
    readonly property bool sliding: on && (current !== "home" || mode === "x" || slide.moving || drift.moving
        || wide.moving || drift.value !== 0)
    readonly property real islandWidth: wide.value
    readonly property real stripX: -offsetAt(slide.value) + (wide.value - widthAt(slide.value)) / 2 + drift.value
    readonly property real homeShift: sliding ? stripX + (root.island.implicitWidth - wide.value) / 2 : 0
    function paneX(key) {
        const i = panes.indexOf(key);
        return i < 0 ? -10000 : stripX + offsetOf(i) + pad;
    }

    // Down: pulled, or springing back. 0-1: how far it has turned into the
    // card (150 px of pull).
    readonly property real open: Math.max(0, Math.min(1, pull.value / 150))
    readonly property bool stretched: on && (mode === "y" || pull.moving || pull.value > 0.25)
    // Room under the island in the bar's own window ("hug" has the
    // curves' room): the stretch shows there at once, before the stand-in
    // is up (set by BarContent).
    property real barRoom: 0
    // The stretched island, in the island's coordinates.
    readonly property real stretchWidth: root.island.width + (Math.max(root.island.width, 320) - root.island.width) * open
    readonly property rect stretchRect: Qt.rect((root.island.width - stretchWidth) / 2, 0, stretchWidth,
        Style.islandHeight + Math.max(0, Math.min(165, pull.value)))
    readonly property real stretchRadius: Style.islandRadius + (Math.max(Style.islandRadius, Style.radiusPanel) - Style.islandRadius) * open
    // What's in the island fades as it turns into the card.
    readonly property real faceFade: stretched ? Math.max(0, Math.min(1, 1 - open * 2.2)) : 1

    // A different activity's width, or its contents changed size.
    readonly property real targetWidth: widthOf(current)
    onTargetWidthChanged: if (sliding && mode !== "x") wide.to(targetWidth)
    onPanesChanged: {
        if (panes.indexOf(current) < 0) {
            go(0);
        } else if (sliding) {
            slide.to(index);
            wide.to(widthOf(current));
        }
    }
    onOnChanged: if (!on) reset()

    // ---- The stand-in while it's pulled (bar/IslandPeek.qml) -----------------------------------------
    // The window is wanted (made, kept a moment after), it has settled
    // (it says so), the picture of what's in the island (a url for an
    // Image), it draws, and the island is hidden under it.
    property bool peekWanted: false
    property bool peekReady: false
    property url faceShot: ""
    // (The grab itself is kept while its url is in use: its picture lives
    // only as long as it does.)
    property var faceGrab: null
    property bool peekShown: false
    property bool peekCovering: false
    // Where the finger has pulled to (px, the rubber band's): the stretch
    // shown catches up with it once the stand-in is there.
    property real fingerPull: 0
    property bool catching: false
    readonly property bool peekCanShow: peekReady && faceShot.toString() !== "" && mode === "y"
    onPeekCanShowChanged: {
        if (peekCanShow && !peekShown) {
            peekShown = true;
            cover.restart();            // a frame after the stand-in is on screen
            if (mode === "y" && fingerPull > pull.value + 0.5) {
                catching = true;
                pull.to(fingerPull);
            }
        }
    }
    Timer {
        id: cover
        interval: 16
        onTriggered: root.peekCovering = root.peekShown
    }
    function takeShot() {
        faceShot = "";
        root.island.faceItem.grabToImage(result => {
            if (root.mode === "y" || pull.moving) {
                root.faceGrab = result;
                root.faceShot = result.url;
            }
        });
    }
    // Carrying on toward a card that grows on from the stretch; what it
    // reads when it opens is where the stretch is right then.
    property bool holding: false
    Binding { target: IslandState; property: "peekWidth"; when: root.holding; value: root.stretchRect.width }
    Binding { target: IslandState; property: "peekHeight"; when: root.holding; value: root.stretchRect.height }
    Binding { target: IslandState; property: "peekRadius"; when: root.holding; value: root.stretchRadius }
    Binding { target: IslandState; property: "peekVelocity"; when: root.holding; value: pull.velocity }
    // (IslandState.peeking: until the card covers the island. Then the
    // stretch goes at once: the card is over it in the very same shape. Not
    // covered in time: it springs back.)
    Timer {
        id: peekOver
        interval: 500
        onTriggered: {
            IslandState.peeking = false;
            if (root.holding) {
                root.holding = false;
                pull.to(0);
            }
        }
    }
    Connections {
        target: IslandState
        function onTakenOverChanged() {
            if (!IslandState.takenOver)
                return;
            IslandState.peeking = false;
            peekOver.stop();
            if (root.holding) {
                root.holding = false;
                pull.set(0);
            }
        }
    }
    // Back at rest: the island first, the stand-in a couple of frames
    // later, the window a moment after that.
    onStretchedChanged: {
        if (stretched) {
            letGo.stop();
            return;
        }
        peekCovering = false;
        cover.stop();
        hidePeek.restart();
    }
    Timer {
        id: hidePeek
        interval: 34
        onTriggered: {
            root.peekShown = false;
            letGo.restart();
        }
    }
    // (Kept a moment for the next pull; letting go of a window stalls the
    // shell a little, so not in the frame the island comes back.)
    Timer {
        id: letGo
        interval: 1500
        onTriggered: {
            if (!root.stretched) {
                root.peekWanted = false;
                root.faceShot = "";
                root.faceGrab = null;
            }
        }
    }

    function go(i) {
        i = Math.max(0, Math.min(panes.length - 1, i));
        if (!sliding)
            startSliding();
        current = panes[i];
        slide.to(i);
        wide.to(widthOf(current));
    }
    function startSliding() {
        wide.set(widthOf(current));
        slide.set(index);
        drift.set(0);
    }
    function reset() {
        mode = "";
        current = "home";
        slide.set(0);
        drift.set(0);
        wide.set(root.island.implicitWidth);
        pull.set(0);
    }

    // ---- The finger -----------------------------------------------------------------------------------
    property string mode: ""        // "" | "x" (sideways) | "y" (down)
    property string pullTarget: ""  // what letting go far enough opens
    property real driftFrom: 0
    property real wideFrom: 0
    property real pullFrom: 0
    // Where the finger was lately (time, x, y), for the speed it lets go
    // with: over the last 60 ms or more, so one odd event (DragHandler's own
    // velocity spikes on the release right after a move; moves a busy frame
    // let pile up) can't make a flick of it, and none if it had stopped
    // before letting go. At most a quick flick's, 4000 px/s.
    property var moves: []
    function fingerSpeed() {
        if (moves.length < 2)
            return Qt.point(0, 0);
        // From where it was 60 ms ago (or as long ago as we know) to where
        // it is now: a finger that held still before letting go has none.
        const now = Date.now();
        const last = moves[moves.length - 1];
        let first = moves[0];
        for (const m of moves)
            if (now - m[0] >= 60)
                first = m;
        const dt = Math.max(0.016, (now - first[0]) / 1000);
        const cap = v => Math.max(-4000, Math.min(4000, v));
        return Qt.point(cap((last[1] - first[1]) / dt), cap((last[2] - first[2]) / dt));
    }

    // On the island itself (a handler of the island, under what's in it),
    // so what's in it gets the press first: a click stays a click. Moved
    // past 6 px, it takes over from them.
    DragHandler {
        id: drag
        parent: root.island
        target: null
        enabled: root.on && !root.island.hidden && Intro.started
        dragThreshold: 6
        cursorShape: Qt.ClosedHandCursor
        onActiveChanged: active ? root.begin() : root.end()
        onCentroidChanged: if (active) root.follow(root.moved())
    }
    // How far the finger has gone since it pressed, on the screen (the
    // island itself moves while it slides).
    function moved() {
        const c = drag.centroid;
        return Qt.point(c.scenePosition.x - c.scenePressPosition.x, c.scenePosition.y - c.scenePressPosition.y);
    }

    function begin() {
        const t = moved();
        idle.stop();
        moves = [];
        if (Math.abs(t.x) > Math.abs(t.y)) {
            if (!sliding)
                startSliding();
            mode = "x";
            driftFrom = drift.value;
            wideFrom = wide.value;
        } else {
            mode = "y";
            holding = false;
            pullTarget = targetAt(drag.centroid.pressPosition);
            pullFrom = pull.value;
            if (!peekShown) {
                peekWanted = true;
                takeShot();
            }
        }
        follow(t);
    }

    readonly property real pullMax: pullTarget !== "" ? 150 : 36
    readonly property real pullScale: pullTarget !== "" ? 160 : 90
    property point lastMove: Qt.point(0, 0)
    function follow(t) {
        lastMove = t;
        const now = Date.now();
        moves.push([now, t.x, t.y]);
        while (moves.length > 2 && now - moves[0][0] > 150)
            moves.shift();
        if (mode === "x") {
            const can = t.x < 0 ? index < panes.length - 1 : index > 0;
            drift.set(driftFrom + t.x * (can ? 0.5 : 0.2));
            wide.set(wideFrom + Math.abs(t.x) * 0.12);
        } else if (mode === "y") {
            const r = Math.max(0, t.y);
            fingerPull = Math.min(pullMax, pullFrom + pullMax * (1 - Math.exp(-r / pullScale)));
            // Until the stand-in is up, only as far as the bar's own window
            // has room for. Just up: the stretch springs on to the finger,
            // then follows it.
            if (!peekShown)
                pull.set(Math.min(fingerPull, barRoom));
            else if (catching && Math.abs(pull.value - fingerPull) > 0.5)
                pull.to(fingerPull);
            else {
                catching = false;
                pull.set(fingerPull);
            }
        }
    }
    function end() {
        // (The handler's point may be gone already: the last move seen.)
        const t = lastMove;
        const v = fingerSpeed();
        if (mode === "x") {
            const can = t.x < 0 ? index < panes.length - 1 : index > 0;
            if (can && Math.abs(t.x) > 50) {
                // On to the next one: the way the finger has moved them
                // becomes part of the slide there, so one spring carries
                // them on from right here at the finger's speed.
                const next = index + (t.x < 0 ? 1 : -1);
                const w = (widthOf(panes[index]) + widthOf(panes[next])) / 2;
                const at = slide.value - drift.value / w;
                const speed = slide.velocity - v.x * 0.5 / w;
                drift.set(0);
                slide.set(at);
                current = panes[next];
                slide.to(next, speed);
            } else {
                // Back: the rubber band, with the finger's speed.
                drift.to(0, v.x * (can ? 0.5 : 0.2));
            }
            wide.to(widthOf(current));
        } else if (mode === "y") {
            const r = Math.max(0, t.y);
            // The rubber band's own speed at this stretch.
            const vp = pullMax / pullScale * Math.exp(-r / pullScale) * v.y;
            catching = false;
            const opens = pullTarget !== "" && fingerPull > 60;
            if (opens) {
                IslandState.peeking = true;
                peekOver.restart();
                openTarget(pullTarget);
            }
            // A card that grows on from here (MorphCard's openFrom*, the
            // song's and the calendar's): the stretch carries on toward it,
            // as in the demo, until the card is over it. Else it springs back
            // while the card opens from the island.
            if (opens && peekShown && IslandState.peekHook && (pullTarget === "nowplaying" || pullTarget === "calendar")) {
                holding = true;
                pull.to(150, vp);
            } else {
                pull.to(0, peekShown ? vp : 0);
            }
        }
        mode = "";
    }

    // What a pull opens: on today's island, the card of what's under the
    // finger (as a click there would); on an activity, its own.
    function targetAt(p) {
        switch (current) {
        case "music":
            return Style.nowPlayingEnabled ? "nowplaying" : "";
        case "agents":
            return "agents";
        case "timer":
            return timersOn ? "timers" : "";
        }
        const list = root.island.content;
        for (let i = 0; i < list.length; i++) {
            const c = list[i];
            if (!c || !c.visible || c.width <= 0)
                continue;
            const q = root.mapToItem(c, p.x, p.y);
            if (q.x < 0 || q.x >= c.width)
                continue;
            if (c.modelData === "media")
                return Style.nowPlayingEnabled && musicOn ? "nowplaying" : "";
            if (c.modelData === "clock")
                return "calendar";
            if (c.detached !== undefined)
                return Activities.showAgents ? "agents" : "";
            return "";
        }
        return "";
    }
    function openTarget(t) {
        switch (t) {
        case "nowplaying":
            NowPlayingState.show(Monitors.screenOf(root));
            break;
        case "calendar":
            CalendarState.show(Monitors.screenOf(root));
            break;
        case "agents":
            Agents.showNext();
            break;
        case "timers":
            Timers.pageTab = "timer";
            ControlState.show("timers", Monitors.screenOf(root));
            break;
        }
    }

    // Back to today's island after a while on another one.
    Timer {
        id: idle
        interval: 8000
        running: root.current !== "home" && root.mode === "" && !root.island.hovered && !root.island.hidden
        onTriggered: root.go(0)
    }

    // ---- The other activities, side by side after today's island ----------------------------------------
    Item {
        id: strip
        // In the island's face: cut to it while it slides, faded with it,
        // and in its picture.
        parent: root.island.faceItem
        anchors.fill: parent
        visible: root.sliding

        // The song: its cover and name · artist, all the island's room.
        // Click: Now Playing (play/pause without it), middle: play/pause,
        // right: next; scroll: next/previous.
        Clickable {
            id: musicPane

            x: root.paneX("music")
            visible: root.panes.indexOf("music") >= 0
            padding: 4
            spacing: 8
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton)
                    root.player?.next();
                else if (mouse.button === Qt.MiddleButton || !Style.nowPlayingEnabled)
                    root.player?.togglePlaying();
                else
                    NowPlayingState.toggle(Monitors.screenOf(root));
            }
            onWheel: wheel => {
                if (wheel.angleDelta.y > 0)
                    root.player?.previous();
                else if (wheel.angleDelta.y < 0)
                    root.player?.next();
            }

            IslandCover {
                anchors.verticalCenter: parent.verticalCenter
                player: root.player
                size: 20
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                // All the room today's island has (it fits on the screen).
                width: Math.min(implicitWidth, Math.max(Style.mediaMaxWidth, root.island.implicitWidth - 60))
                rightPadding: 4
                text: [root.player?.trackTitle ?? "", root.player?.trackArtist ?? ""].filter(s => s !== "").join("  ·  ")
                elide: Text.ElideRight
                color: root.player?.isPlaying ? Colors.textOnSurface : Colors.textOnSurfaceVariant
            }
        }

        // Claude Code: the session waiting longest (else a working one),
        // and how many more. Click: go to it.
        Clickable {
            id: agentsPane

            readonly property var session: Agents.waitingList[0] ?? Agents.workingList[0] ?? null
            readonly property int more: Math.max(0, Agents.workingCount + Agents.waitingCount - 1)

            x: root.paneX("agents")
            visible: root.panes.indexOf("agents") >= 0
            spacing: 6
            onClicked: Agents.showNext()

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: agentsPane.session?.waiting ? "✳" : "◐"
                weight: 650
                color: agentsPane.session?.waiting ? Colors.primary : Colors.textOnSurfaceVariant
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 200)
                text: agentsPane.session?.name || "Claude Code"
                weight: 650
                elide: Text.ElideRight
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: agentsPane.session?.waiting ? "needs you" : "working"
                role: "label"
                color: Colors.textOnSurfaceVariant
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: agentsPane.more > 0
                text: "+" + agentsPane.more
                role: "label"
                font.features: ({ "tnum": 1 })
                color: Colors.textOnSurfaceVariant
            }
        }

        // The timer (services/Timers.qml), else the focus timer. Click:
        // pause / go on (or stop the ringing), right click: cancel.
        Clickable {
            id: timerPane

            readonly property bool timers: root.timersOn
            readonly property bool rings: Timers.ringing
            readonly property bool paused: timers ? Timers.timerState === "paused" : FocusTimer.paused

            x: root.paneX("timer")
            visible: root.panes.indexOf("timer") >= 0
            spacing: 5
            onClicked: mouse => {
                if (timers) {
                    if (rings)
                        Timers.stopRing();
                    else if (mouse.button === Qt.RightButton)
                        Timers.cancelTimer();
                    else
                        Timers.toggleTimer();
                } else if (FocusTimer.active) {
                    if (mouse.button === Qt.RightButton)
                        FocusTimer.reset();
                    else
                        FocusTimer.toggle();
                }
            }

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: timerPane.rings ? "notifications_active" : timerPane.timers ? "hourglass_top"
                    : FocusTimer.phase === "focus" || !FocusTimer.active ? "timer" : "coffee"
                size: Style.iconSize - 2
                color: timerPane.rings || !timerPane.timers ? Colors.primary : Colors.textOnSurfaceVariant
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: !timerPane.rings
                text: timerPane.timers ? Timers.timerText : FocusTimer.active ? FocusTimer.timeText : "24:13"
                font.features: ({ "tnum": 1 })
                weight: 650
                opacity: timerPane.paused ? 0.55 : 1
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: timerPane.rings ? Timers.ringTitle : timerPane.timers ? "Timer" : (FocusTimer.phaseLabel || "Focus")
                role: "label"
                color: Colors.textOnSurfaceVariant
            }
        }
    }
}
