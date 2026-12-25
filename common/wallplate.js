.pragma library
.import "depth.js" as Depth

// The lock screen's picture where the desktop has it with workspace depth
// (Style.workspaceDepth), from the shell's $XDG_RUNTIME_DIR/
// mine-wallpaper-pan.json entry for this screen (services/WallpaperPan.qml
// writes it; lock.qml reads it once), so locking and unlocking don't move
// it sideways. Only for the same picture on a screen of the same size:
// anything else, or anything odd, gives null (centred, as before).
//   plate(entry, picture, w, h, picW, picH) -> { x, width } | null
function plate(entry, picture, w, h, picW, picH) {
    if (!entry || typeof entry !== "object" || typeof picture !== "string" || picture === "" || entry.picture !== picture)
        return null;
    if (!(Math.abs(Number(entry.width) - w) < 0.5 && Math.abs(Number(entry.height) - h) < 0.5))
        return null;
    const pan = Number(entry.pan), travel = Number(entry.travel);
    if (!(pan >= -1 && pan <= 1) || !(travel > 0 && travel < 1) || !(picW > 0 && picH > 0) || !(w > 0 && h > 0))
        return null;
    const room = Depth.room(w, h, picW, picH, travel);
    if (!(room > 0))
        return null;
    return Depth.plate(w, room, pan);
}
