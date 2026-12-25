.pragma library
// One-colour pictures of apps for the dots look (common/AppIcon.qml `appId`):
// a logo from assets/mono (simple-icons.org, CC0; Orca and Nuvio traced from
// their own icons), a Material symbol for the plain tools, the icon theme's
// own "-symbolic" one, or nothing (the app's icon in greys then).

// Part of the app id (lower case) -> logo file, how big it's drawn (1 = as
// tall as the others look).
const LOGOS = [
    ["brave", "brave.svg", 1.02], ["discord", "discord.svg", 1.02], ["spotify", "spotify.svg", 0.96],
    ["orca-ide", "orca-ide.png", 1.2], ["orca_ide", "orca-ide.png", 1.2], ["nuvio", "nuvio.png", 0.98],
    ["google.chrome", "googlechrome.svg", 0.96], ["google-chrome", "googlechrome.svg", 0.96], ["chromium", "googlechrome.svg", 0.96],
    ["firefox", "firefox.svg", 1], ["zen.browser", "zenbrowser.svg", 0.96], ["zen-browser", "zenbrowser.svg", 0.96],
    ["vivaldi", "vivaldi.svg", 0.96], ["opera", "opera.svg", 0.96], ["telegram", "telegram.svg", 0.96], ["zalo", "zalo.svg", 1.25],
    ["signal", "signal.svg", 0.96], ["whatsapp", "whatsapp.svg", 0.98], ["thunderbird", "thunderbird.svg", 1],
    ["cursor", "cursor.svg", 0.98], ["rider", "rider.svg", 0.9], ["webstorm", "webstorm.svg", 0.9], ["pycharm", "pycharm.svg", 0.9],
    ["idea-", "intellijidea.svg", 0.9], ["dev.zed", "zedindustries.svg", 0.92], ["sublime", "sublimetext.svg", 0.98],
    ["android-studio", "androidstudio.svg", 1], ["docker", "docker.svg", 1.08], ["postman", "postman.svg", 0.96],
    ["ghostty", "ghostty.svg", 0.98], ["alacritty", "alacritty.svg", 0.96], ["steam", "steam.svg", 0.96], ["lutris", "lutris.svg", 1],
    ["obsproject", "obsstudio.svg", 0.96], ["vlc", "vlcmediaplayer.svg", 0.98], ["mpv", "mpv.svg", 0.96], ["jellyfin", "jellyfin.svg", 1],
    ["tidal", "tidal.svg", 1.04], ["youtube-music", "youtubemusic.svg", 0.96], ["deezer", "deezer.svg", 1],
    ["gimp", "gimp.svg", 1.02], ["inkscape", "inkscape.svg", 1], ["krita", "krita.svg", 0.98], ["blender", "blender.svg", 1.04],
    ["kdenlive", "kdenlive.svg", 1], ["figma", "figma.svg", 0.98], ["obsidian", "obsidian.svg", 1], ["notion", "notion.svg", 0.96],
    ["onlyoffice", "onlyoffice.svg", 1], ["libreoffice", "libreoffice.svg", 0.96], ["protonvpn", "protonvpn.svg", 1],
    ["proton.vpn", "protonvpn.svg", 1], ["bitwarden", "bitwarden.svg", 0.96], ["qbittorrent", "qbittorrent.svg", 0.96],
    ["virtualbox", "virtualbox.svg", 1], ["cachyos.hello", "cachyos.svg", 1], ["cachyos.kernelmanager", "cachyos.svg", 1], ["xfce4-about", "xfce.svg", 1.05], ["org.xfce.about", "xfce.svg", 1.05], ["us.zoom", "zoom.svg", 1.04]
];
// Plain tools: part of the app id -> its Material symbol. (The more exact
// name first: "htop" before "top".)
const TOOLS = [
    ["terminal", "terminal"], ["ptyxis", "terminal"], ["foot", "terminal"], ["konsole", "terminal"], ["kitty", "terminal"],
    ["bulk-rename", "edit_document"], ["nautilus", "folder"], ["dolphin", "folder"], ["thunar", "folder"], ["system-file-manager", "folder"],
    ["btop", "monitoring"], ["htop", "monitoring"], ["resources", "speed"], ["conky", "monitor_heart"], ["lstopo", "memory"], ["hwloc", "memory"],
    ["powerstats", "bolt"], ["baobab", "data_usage"], ["diskutility", "hard_drive"], ["btrfs", "storage"], ["scx", "swap_vert"],
    ["cachy-update", "deployed_code_update"], ["arch-update", "deployed_code_update"], ["shelly", "inventory_2"], ["cachyos-pi", "inventory_2"], ["octopi", "inventory_2"],
    ["calculator", "calculate"], ["fileroller", "folder_zip"], ["evince", "article"], ["papers", "picture_as_pdf"], ["loupe", "image"],
    ["decibels", "graphic_eq"], ["showtime", "movie"], ["snapshot", "photo_camera"], ["simplescan", "document_scanner"], ["songrec", "music_note"],
    ["texteditor", "edit_note"], ["micro", "edit_note"], ["vim", "code"], ["meld", "difference"], ["color", "palette"], ["appearance", "palette"],
    ["extensionmanager", "extension"], ["tweaks", "tune"], ["mine-settings", "tune"], ["systemsettings", "settings"], ["preferences-system", "settings"], ["gnome.settings", "settings"],
    ["malcontent", "supervisor_account"], ["pavucontrol", "volume_up"], ["pwvucontrol", "volume_up"], ["volume-control", "volume_up"], ["easyeffects", "equalizer"],
    ["kdeconnect", "devices"], ["scrcpy", "smartphone"], ["moonlight", "cast_connected"], ["nwg-displays", "desktop_windows"],
    ["ibus", "keyboard"], ["unikey", "keyboard"], ["fcitx", "keyboard"], ["fsearch", "search"], ["ghost-downloader", "download"],
    ["folio", "auto_stories"], ["noctalia", "nightlight"], ["hopper", "bug_report"], ["qdbusviewer", "lan"], ["qv4l2", "videocam"], ["qvidcap", "videocam"],
    ["assistant", "help_center"], ["designer", "design_services"], ["linguist", "translate"], ["virt-manager", "dns"], ["anomaly.hex", "token"], ["grok", "auto_awesome"]
];
// The first of these an app is filed under (its desktop entry's Categories).
const SYMBOLS = [
    ["TerminalEmulator", "terminal"], ["FileManager", "folder"], ["Calculator", "calculate"], ["Archiving", "folder_zip"],
    ["Mixer", "volume_up"], ["Settings", "settings"], ["Monitor", "monitoring"], ["Recorder", "photo_camera"],
    ["Scanning", "document_scanner"], ["WebBrowser", "language"], ["TextEditor", "edit_note"], ["Filesystem", "hard_drive"],
    ["InstantMessaging", "chat"], ["Email", "mail"], ["Game", "sports_esports"], ["IDE", "code"], ["Development", "code"],
    ["Viewer", "article"], ["Office", "description"], ["Music", "music_note"], ["Video", "movie"], ["Audio", "music_note"], ["AudioVideo", "play_circle"],
    ["Graphics", "image"], ["Education", "school"], ["RemoteAccess", "cast_connected"], ["Network", "public"], ["System", "settings_applications"]
];

// `names`: the app's id and its icon's name (either can be ""). Gives
// { logo, scale } / { symbol } / { theme } / { grey: true }.
// `inTheme(name)`: does the icon theme have that icon.
function of(names, categories, inTheme) {
    const keys = names.map(n => String(n ?? "").toLowerCase()).filter(n => n !== "");
    for (const [part, file, scale] of LOGOS) {
        if (keys.some(k => k.includes(part)))
            return { logo: file, scale: scale };
    }
    for (const [part, symbol] of TOOLS) {
        if (keys.some(k => k.includes(part)))
            return { symbol: symbol };
    }
    for (const n of names) {
        if (n && !String(n).includes("/") && inTheme(n + "-symbolic"))
            return { theme: n + "-symbolic" };
    }
    const own = Array.from(categories ?? []);
    for (const [category, symbol] of SYMBOLS) {
        if (own.includes(category))
            return { symbol: symbol };
    }
    return { grey: true };
}
