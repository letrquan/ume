import QtQuick
import qs.common
import qs.services

// A live activity as a drop of its own beside the middle island
// (Style.islandGoo), like the iPhone's Dynamic Island: when something goes
// on (screen recording, the focus timer, Claude Code at work; see
// services/Activities.qml), a drop pulls out of the island's front edge,
// a bridge of water between them until it snaps, and settles on a spring;
// when it's over, it slides back in and melts into the island.
//
//      (◐ 2  ⏱ 24:13)  ( 09:55 Sun 18 Oct  ♪ song )
//
// One progress value (`split`, a SpringValue: Motion.gooSplit) carries it: 0 is
// inside the island's front end, a circle as tall as the island, 1 is out
// beside it at full width. While it moves, the two are drawn as one shape
// by bar/IslandGoo.qml (`melting`); at rest each is its own plain island,
// the same look as the middle one, so nothing runs then. What's inside
// (bar/ActivitySegment.qml, its clicks as before) fades in near the end of
// the way out and leaves first on the way back.
Island {
    id: root

    // The middle island it pulls out of.
    required property Item island

    readonly property bool shown: Style.islandGoo && Activities.bubbleShown && Intro.started
    // Between the drop and the island, at rest.
    readonly property real gap: 8
    // As wide as what's inside, at rest; kept while it merges back (what's
    // inside is folding away meanwhile).
    readonly property real full: Math.max(Style.islandHeight, implicitWidth)
    property real held: Style.islandHeight
    onShownChanged: {
        if (!shown)
            held = full;
        split.to(shown ? 1 : 0);
    }
    readonly property real restWidth: shown ? full : held
    // Room it takes beside the island at rest (the song and the window
    // title give way to it).
    readonly property real room: shown ? full + gap : 0

    // ---- The motion ----------------------------------------------------------------------------
    SpringValue {
        id: split
        k: Motion.gooSplit.k
        c: Motion.gooSplit.c
        // A 200th of the way (under 0.2 px): it stops ~0.4 s sooner than
        // at a 1000th, with nothing left to see.
        epsilon: 0.005
    }
    readonly property real s: split.value
    readonly property real sc: Math.max(0, Math.min(1, s))
    // On the way (the goo draws both), or at rest out / in.
    readonly property bool melting: split.moving
    readonly property bool out: !melting && s >= 1

    // Where it is now: its right end goes from inside the island's front
    // end (a circle there, exactly the island's own end) to `gap` before
    // the island, overshooting a little; it widens from a circle to its
    // full width on the way.
    readonly property real d: Style.islandHeight
    readonly property real rightEdge: island.x + d - (d + gap) * s
    // How far the two melt into each other (px, the goo's smooth minimum),
    // from the gap between them (< 0: still overlapping): a little while
    // the drop is mostly inside (no crease where it meets the island's
    // end), most as it comes out, so a neck of water runs between them,
    // thinning to none at the gap it rests at; the neck snaps about 6 px
    // apart. None at all near the start, so at rest (in or out) the two are
    // exactly their plain shapes.
    readonly property real apart: island.x - (x + width)
    readonly property real blend: {
        const k = apart <= 0 ? 6 + 18 * Math.max(0, Math.min(1, 1 + apart / (d / 2)))
            : 24 * Math.max(0, 1 - (apart / gap) * (apart / gap));
        const t = Math.max(0, Math.min(1, s / 0.15));
        return k * t * t * (3 - 2 * t);
    }

    keepGlass: Style.barCenterIsland
    delay: Style.dropInDelay
    visible: shown || melting || s > 0
    y: Style.islandTop
    width: d + (restWidth - d) * sc
    x: rightEdge - width
    // The goo draws it while it moves; what's inside comes in near the end
    // (and leaves first), cut to the drop on the way.
    shapeHidden: melting && !island.hidden
    clipContent: melting
    contentFade: Math.max(0, Math.min(1, (s - 0.75) / 0.25))

    ActivitySegment {
        detached: true
        folded: root.island.hidden
        // On the way out the drop carries the motion: its parts are there
        // at once. Out at rest (another part comes or goes) and merging
        // back, they slide as in the island.
        instant: root.shown && !root.out
    }
}
