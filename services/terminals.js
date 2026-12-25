// Terminal apps, by their window's app id: they paste with Ctrl+Shift+V
// (services/Clipboard.qml, services/Snippets.qml), and screen time splits
// their time by the project you work in (services/ScreenTime.qml).
.pragma library

var list = ["foot", "footclient", "com.mitchellh.ghostty", "kitty", "Alacritty", "alacritty",
            "org.wezfurlong.wezterm", "org.kde.konsole", "org.gnome.Terminal", "org.gnome.Console", "xterm"];

function has(appId) {
    return list.indexOf(appId) >= 0;
}

// wtype's keys for a paste into `appId`.
function pasteKeys(appId) {
    return has(appId) ? "-M ctrl -M shift v -m shift -m ctrl" : "-M ctrl v -m ctrl";
}
