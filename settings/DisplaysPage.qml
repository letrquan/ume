pragma Singleton
import QtQuick
import Quickshell
import qs.common
import qs.services
import "../services/displays.js" as Dp

// Settings › Displays (Style.settingsDisplays): each screen mango has, drawn
// to scale as they sit (DisplayLayout.qml, the built-in one marked), then a
// group per screen: what it is, how it shows now, and its scale, rotation and
// (with wlr-randr) resolution and refresh (DisplayModeRow.qml). A change
// applies at once; a bar at the bottom of the window asks to keep it
// (DisplayKeepBar.qml) and puts it back after 15 s otherwise. Kept changes
// go into mine-displays.conf (services/Displays.qml says how mango reads it).
//
// Sections.qml shows `section`. It's built again only when a screen comes or
// goes (Displays.shape); the rows read the live values themselves.
Singleton {
    id: root

    readonly property var rotations: [
        { value: 0, label: "Normal" }, { value: 1, label: "Left edge up" },
        { value: 2, label: "Upside down" }, { value: 3, label: "Right edge up" }
    ]

    function out(name) {
        return Displays.byName(name);
    }

    // "1920 × 1200"
    function px(w, h) {
        return w + " × " + h;
    }

    function screenText(name) {
        const o = out(name);
        if (!o)
            return "Not there now";
        const what = [o.maker, o.model].filter(s => s !== "" && s.toLowerCase() !== "headless").join(" ");
        return [what || (o.internal ? "The laptop's own screen" : "No name given"),
                o.inches > 0 ? o.inches + "″" : ""].filter(s => s !== "").join(" · ");
    }

    function nowText(name) {
        const o = out(name);
        if (!o)
            return "";
        const parts = [px(o.pixelWidth, o.pixelHeight) + (o.refresh > 0 ? " at " + Dp.hz(o.refresh) : "")];
        parts.push("scale " + Dp.num(o.scale) + (o.scale !== 1 ? " (" + px(o.width, o.height) + " for apps)" : ""));
        parts.push("at " + o.x + ", " + o.y);
        return parts.join(" · ");
    }

    // Kept, and whether mango will use it.
    function keptText(name) {
        const rule = Displays.savedRule(name);
        if (rule === "")
            return "As mango's config sets it" + (Displays.pending && Displays.after[name] !== undefined ? " (a change is waiting: Keep or Revert below)" : "");
        const file = ShortcutsPage.fileName(Displays.savedPath);
        if (!Displays.sourced)
            return "In " + file + ", which mango doesn't read yet: shell-mine.conf needs the line source_optional=./mine-displays.conf. Until then it lasts until mango reloads";
        return "In " + file + ", which mango reads";
    }

    // At login mango takes the first rule that fits: one before ours.
    function loginRule(name) {
        const o = out(name);
        if (!o || !Displays.sourced || Displays.savedRule(name) === "")
            return null;
        const first = o.loginRule;
        return first && first.file !== Displays.savedPath ? first : null;
    }
    function loginText(name) {
        const r = loginRule(name);
        return r ? "mango uses " + ShortcutsPage.fileName(r.file) + ", line " + r.line + " (" + r.value + ") first after a restart; delete that line so the kept settings stay" : "";
    }

    readonly property bool anyModes: Displays.outputs.some(o => o.modes.length > 0)

    readonly property var section: {
        // Rebuilt when a screen comes or goes (Displays.shapeList), not on every change.
        const groups = [{ title: "", rows: [
            { kind: "custom", source: "DisplayLayout.qml", label: "", search: false, launcher: false },
            { kind: "info", label: "Resolution and refresh rate", text: () => "Install wlr-randr to change them here (sudo pacman -S wlr-randr): mango tells it every mode a screen has",
              shown: () => Displays.loaded && !root.anyModes }
        ] }];
        for (const o of Displays.shapeList) {
            const name = o.name;
            const rows = [
                { kind: "info", label: "Screen", text: () => root.screenText(name) },
                { kind: "info", label: "Now", text: () => root.nowText(name) },
                { kind: "choice", label: "Scale", desc: "Bigger makes everything larger, with less room",
                  choices: Displays.scales.map(s => ({ value: s, label: Dp.num(s) + "×" })),
                  get: () => root.out(name)?.scale, set: v => Displays.apply(name, { scale: v }) },
                { kind: "choice", label: "Rotation", choices: root.rotations,
                  desc: o.internal && Style.rotateScreen !== "off" ? "Auto-rotate is on (Power & locking): it turns the screen in tablet mode too" : "Which edge of the screen is at the top",
                  get: () => root.out(name)?.rr, set: v => Displays.apply(name, { rr: v }) }
            ];
            if (o.sizes > 1 && o.modes > 0)
                rows.push({ kind: "custom", source: "DisplayModeRow.qml", label: "Resolution", output: name, what: "size", launcher: false });
            if (o.modes > 0)
                rows.push({ kind: "custom", source: "DisplayModeRow.qml", label: "Refresh rate", output: name, what: "refresh", launcher: false,
                            shown: () => (root.out(name)?.modes ?? []).filter(m => m.width === root.out(name).pixelWidth && m.height === root.out(name).pixelHeight).length > 1 });
            rows.push({ kind: "info", label: "Kept", text: () => root.keptText(name) });
            rows.push({ kind: "action", label: "After a restart", button: "Edit", desc: "",
                        status: () => root.loginText(name), shown: () => root.loginRule(name) !== null,
                        run: () => { const r = root.loginRule(name); if (r) ConfigEdit.open(r.file, r.line); } });
            groups.push({ title: (o.internal ? "Built-in screen · " : "") + name, rows: rows });
        }
        return {
            id: "displays", title: "Displays", icon: "monitor",
            blurb: "Each screen mango shows, as they sit. A change applies at once; keep it within 15 s or it goes back.",
            groups: groups
        };
    }

    // Watching mango while the page is on screen.
    Binding {
        target: Displays
        property: "watching"
        value: SettingsState.open && SettingsState.section === "displays" && Style.settingsDisplays
    }

    // The page reads mango when the window opens, or it's chosen.
    Component.onCompleted: if (SettingsState.open && Style.settingsDisplays) Displays.refresh()
    Connections {
        target: SettingsState
        function onOpenChanged() {
            if (SettingsState.open && Style.settingsDisplays)
                Displays.refresh();
        }
        function onSectionChanged() {
            if (SettingsState.section === "displays")
                Displays.refresh();
        }
    }
}
