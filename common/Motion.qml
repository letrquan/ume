pragma Singleton
import QtQuick
import Quickshell

// Material 3 Expressive motion tokens (https://m3.material.io/styles/motion/overview/specs).
// Same curves as the lock screen, so the bar moves the same way.
Singleton {
    // Spatial curves overshoot a little, so things settle like a spring.
    readonly property var fastSpatial: [0.42, 1.67, 0.21, 0.90, 1, 1]
    readonly property var defaultSpatial: [0.38, 1.21, 0.22, 1.00, 1, 1]
    readonly property var slowSpatial: [0.39, 1.29, 0.35, 0.98, 1, 1]
    // Effect curves (opacity, color, blur) never overshoot.
    readonly property var fastEffects: [0.31, 0.94, 0.34, 1.00, 1, 1]
    readonly property var defaultEffects: [0.34, 0.80, 0.34, 1.00, 1, 1]
    readonly property var emphasizedDecel: [0.05, 0.70, 0.10, 1.00, 1, 1]
    // For big shapes (islands growing into cards, panels resizing): smooth,
    // no bounce. Same values as end-4 (modules/common/Appearance.qml).
    readonly property var emphasized: [0.05, 0, 2 / 15, 0.06, 1 / 6, 0.4, 5 / 24, 0.82, 0.25, 1, 1, 1]
    readonly property var emphasizedAccel: [0.30, 0, 0.80, 0.15, 1, 1]
    // Small things sliding out of the bar on hover (Reveal, the window
    // title): eases in and out evenly. `emphasized` there did most of the
    // way in the first frames, then crept for a quarter of a second.
    readonly property var gentle: [0.30, 0, 0.20, 1, 1, 1]

    readonly property int fast: 350
    readonly property int normal: 500
    readonly property int slow: 650

    readonly property int morphIn: 500     // island → card
    readonly property int morphOut: 420    // card → back into the island
    readonly property int resize: 380      // a card changing height while open
    readonly property int reveal: 340      // something sliding out of the bar (Reveal)
    readonly property int contentIn: 320   // content arriving
    readonly property int contentOut: 110  // content leaving

    // ---- Springs (Style.motionSprings, Style.motionFromSource) ------------------------------
    // Stiffness k and damping c on a mass of 1, the motion demo's numbers;
    // common/SpringValue.qml runs them. A spring keeps its speed when it's sent
    // somewhere else on the way, so an interrupted card turns around at once.
    // How much it swings past: the damping ratio c / (2·√k), under 1 a
    // little past, 1 none. Only shapes move on springs; opacity and color
    // keep the timed effect curves above (they must never overshoot).
    readonly property real springMorphK: 170       // island → card: ratio 0.73, about 3 % past, settled in ~0.55 s
    readonly property real springMorphC: 19
    readonly property real springBackK: 220       // card → back into the island: ratio 0.88, lands in it softly, never past
    readonly property real springBackC: 26
    readonly property real springResizeK: 300      // a card changing size while open: critically damped, no swing
    readonly property real springResizeC: 34.6
    readonly property real springSmallK: 260       // a live activity: a short way to go, so stiffer (ratio 0.81)
    readonly property real springSmallC: 26
    readonly property real springPageK: 200        // a control-center tile ↔ its page (ratio 0.81)
    readonly property real springPageC: 23
    readonly property real springSwapK: 190        // one panel's card turning into the next one's (ratio 0.80)
    readonly property real springSwapC: 22

    // ---- Springs for touch: press physics, the switch, the notification fling ----
    // (Style.pressPhysics, Style.notifFling; common/SpringValue.qml runs them.)
    // k = stiffness, c = damping, mass 1, the motion demo page's numbers.
    // Pressed: in on a quick spring that doesn't bounce; let go: out on a
    // bouncy one that goes a little past full size.
    readonly property real pressInK: 700
    readonly property real pressInC: 34
    readonly property real pressOutK: 420
    readonly property real pressOutC: 11
    // How far in a press goes, by size: never deeper than Style.pressScale,
    // never more than 8 px off the longer side, and a big row (past 200 px)
    // not at all (it only lights up).
    function pressDepth(w: real, h: real): real {
        const side = Math.max(w, h);
        if (side <= 0 || side > 200)
            return 1;
        return Math.min(1, Math.max(Style.pressScale, 1 - 8 / side));
    }
    // The switch's knob (control/Toggle.qml): its spring, and how much it
    // stretches with speed (px per px/s, at most knobStretchMax px).
    readonly property real knobK: 420
    readonly property real knobC: 26
    readonly property real knobStretch: 0.035
    readonly property real knobStretchMax: 12
    // A notification card thrown sideways (notifications/Fling.qml): gone
    // past flingDistance px or faster than flingSpeed px/s; it flies off on
    // a loose spring with the hand's speed, or springs back; the cards
    // below move up flingStagger ms one after the other, starting
    // flingLeaveDelay ms after the throw.
    readonly property real flingDistance: 110
    readonly property real flingSpeed: 800
    readonly property real flingOutK: 60
    readonly property real flingOutC: 4
    readonly property real flingBackK: 300
    readonly property real flingBackC: 22
    readonly property real flingTilt: 0.02    // degrees per px, while dragging
    readonly property real flingFade: 420     // px to fade out over
    readonly property real settleK: 230
    readonly property real settleC: 25
    readonly property int flingStagger: 45
    readonly property int flingLeaveDelay: 90
    // The press springs are made on the first press, the switch's on its
    // first flip: most buttons are never pressed in a session, and hundreds
    // of idle springs would cost memory and time whenever a panel opens.
    readonly property Component springComponent: Component {
        SpringValue {}
    }
    // In while pressed() (as deep as depth()), back out once let go.
    function pressSpring(item: Item, pressed: var, depth: var): SpringValue {
        return springComponent.createObject(item, {
            startAtTarget: false, value: 1, epsilon: 0.0005,
            target: Qt.binding(() => Style.pressPhysics && pressed() ? depth() : 1),
            k: Qt.binding(() => pressed() ? Motion.pressInK : Motion.pressOutK),
            c: Qt.binding(() => pressed() ? Motion.pressInC : Motion.pressOutC)
        });
    }
    // The switch's knob, from where it was to target().
    function knobSpring(item: Item, from: real, target: var): SpringValue {
        return springComponent.createObject(item, {
            startAtTarget: false, value: from, epsilon: 0.05, k: Motion.knobK, c: Motion.knobC,
            live: Qt.binding(() => Style.pressPhysics), target: Qt.binding(target)
        });
    }

    // ---- Springs: workspaces (wallpaper depth, the elastic pill) ---------------------
    // Stiffness k and damping c for common/SpringValue.qml (mass 1), the
    // same as the motion demo. The wallpaper's spring settles in about the
    // time mango slides the windows (animation_duration_tag 360 ms).
    readonly property real wsDepthK: 140    // the wallpaper following the workspace
    readonly property real wsDepthC: 21
    readonly property real wsLeadK: 520     // the workspace pill's front end: quick
    readonly property real wsLeadC: 40
    readonly property real wsTrailK: 150    // and its back end: catches up, so it stretches
    readonly property real wsTrailC: 22

    // ---- Springs: the island as a drop of water (bar/IslandDrop.qml, bar/IslandGestures.qml) ----
    // k = stiffness, c = damping, mass 1: the motion demo's own numbers
    // (common/SpringValue.qml solves them exactly, so the shell moves like
    // the demo). Each keeps its speed when its target changes on the way.
    //   split  a live activity's drop pulling out of the island or merging back (~600 ms, a little overshoot)
    //   width  the island's width settling on the next activity's (a little overshoot)
    //   slide  the activities sliding past inside the island (no overshoot to speak of)
    //   pull   the island pulled down to peek, springing back or on to the card
    readonly property var gooSplit: ({ k: 120, c: 13 })
    readonly property var gooWidth: ({ k: 260, c: 20 })
    readonly property var gooSlide: ({ k: 260, c: 26 })
    readonly property var gooPull: ({ k: 220, c: 22 })

    // ---- Unlock morph (Style.unlockMorph) ------------------------------------------------
    // The lock's clock flying up to the bar's (the motion demo's M3, its
    // numbers), then the bar and the dock coming in around it. Stiffness k,
    // damping c, mass 1 (common/SpringValue.qml).
    readonly property real springUnlockK: 120     // the flight: ratio 0.78, ~2 % past, lands in ~0.6 s
    readonly property real springUnlockC: 17
    readonly property real springArriveK: 170     // the bar and the dock: ratio 0.81, a little quicker
    readonly property real springArriveC: 21
    readonly property real springLeaveK: 500      // the bar folding into its clock as a lock comes: critical, done in ~0.2 s
    readonly property real springLeaveC: 45
}
