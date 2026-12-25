.pragma library

// Workspace depth (Style.workspaceDepth): where the wallpaper is drawn so it
// can slide sideways with the workspaces. Shared by the wallpaper itself
// (wallpaper/WallpaperView.qml), the overview's copies of the screen
// (overview/WorkspaceScreen.qml), so a workspace there shows the picture
// exactly where the real one rests on it (the overview zooms in and out of
// it: anything else jumps at the end), and the lock screen, which draws it
// where services/WallpaperPan.qml says it rests (here in common/: the lock
// and the login screen only use common/).

// Where workspace `tag` (1-based) rests: 1 (the picture's left side) for
// the first, -1 (its right side) for the `slots`-th and later ones, evenly
// in between. 0 (the middle) when not known.
function pan(tag, slots) {
    if (!(tag >= 1))
        return 0;
    const n = Math.max(2, slots);
    return Math.max(-1, Math.min(1, 1 - 2 * (tag - 1) / (n - 1)));
}

// How far (px, each side) a picture picW x picH can slide on a view w x h,
// for a travel of `travel` (part of the width, first to last workspace).
// Drawn to cover the view (PreserveAspectCrop), a picture wider than the
// screen already has some cropped off its sides: that comes free. A
// narrower one (4:3, 3:2) is drawn a little bigger, at most 1 + travel / 2
// times, so it has room too (from the same decoded picture).
function room(w, h, picW, picH, travel) {
    if (!(travel > 0) || !(w > 0) || !(h > 0) || !(picW > 0) || !(picH > 0))
        return 0;
    // Its width drawn the usual way (to cover the view).
    const drawn = Math.max(w, h * picW / picH);
    return Math.min(w * travel / 2, (drawn * (1 + travel / 2) - w) / 2);
}

// The picture's box at `pan` (-1..1): { x, width } in the view's
// coordinates (it's as tall as the view); { 0, w } with no room.
function plate(w, room, pan) {
    return { x: -room + room * pan, width: w + 2 * room };
}
