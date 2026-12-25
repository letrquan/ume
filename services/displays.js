.pragma library

// Displays (services/Displays.qml): what scripts/displays-info.sh prints,
// read into outputs; mango's monitor_rule lines, read and written.
//
// mango 0.18 facts this follows (checked in its source and a headless mango):
//  - `mmsg get all-monitors`: name, x, y, width and height in the layout
//    (after scale and rotation), scale. No make, model, modes or rotation.
//  - A rule's missing fields are not "as now": scale is 1, rr 0 (rotation),
//    position automatic. So every rule written carries all of them.
//  - Re-applying the rules (setoption, a reload) uses the LAST rule that
//    matches a screen; a screen plugged in (and every screen at login) gets
//    the FIRST. `name:` is a regular expression (`^eDP-1$` for just it).

// ---- What the script printed ----------------------------------------------------------
// "@mmsg", "@config", "@randr", "@drm <name>", "@modes", "@edid" start parts.
function sections(text) {
    const out = { mmsg: "", config: "", randr: "", drm: {} };
    let part = "";
    let drm = "";
    let sub = "";
    for (const line of String(text ?? "").split("\n")) {
        const m = /^@(mmsg|config|randr|drm|modes|edid)(?: (.*))?$/.exec(line);
        if (m) {
            if (m[1] === "drm") {
                drm = m[2] ?? "";
                out.drm[drm] = { modes: [], edid: "" };
                part = "drm";
                sub = "";
            } else if (m[1] === "modes" || m[1] === "edid") {
                sub = m[1];
            } else {
                part = m[1];
                sub = "";
            }
            continue;
        }
        if (part === "drm") {
            if (sub === "modes" && line.trim() !== "")
                out.drm[drm].modes.push(line.trim());
            else if (sub === "edid")
                out.drm[drm].edid += line.replace(/\s+/g, "");
        } else if (part !== "") {
            out[part] += line + "\n";
        }
    }
    return out;
}

// ---- monitor_rule ---------------------------------------------------------------------
// "name:eDP-1,scale:1.25" -> [["name", "eDP-1"], ["scale", "1.25"]]
function fields(value) {
    return String(value ?? "").split(",").map(f => f.trim()).filter(f => f !== "").map(f => {
        const at = f.indexOf(":");
        return at < 0 ? [f, ""] : [f.slice(0, at).trim(), f.slice(at + 1).trim()];
    });
}

function field(list, key) {
    const f = list.find(f => f[0] === key);
    return f ? f[1] : undefined;
}

// Does this rule's name (a regular expression), make, model and serial fit
// the screen? Each one the rule has must fit; one we can't know doesn't.
function matches(list, out) {
    let any = false;
    for (const [k, v] of list) {
        if (k === "name") {
            any = true;
            try {
                if (!new RegExp(v).test(out.name))
                    return false;
            } catch (e) {
                return false;
            }
        } else if (k === "make" || k === "model" || k === "serial") {
            any = true;
            if ((out["rule_" + k] ?? null) === null || out["rule_" + k] !== v)
                return false;
        }
    }
    return any;
}

// mango's monitor_rule lines, in the order it reads them, from the expanded
// config (scripts/mango-binds.sh): [{ file, line, value, fields }].
function rules(lines) {
    const out = [];
    for (const l of lines) {
        if (l.marker)
            continue;
        const m = /^\s*monitor_rule\s*=\s*(.*)$/.exec(l.text);
        if (m)
            out.push({ file: l.file, line: l.line, value: m[1].trim(), fields: fields(m[1]) });
    }
    return out;
}

function firstRule(list, out) {
    return list.find(r => matches(r.fields, out)) ?? null;
}
function lastRule(list, out) {
    for (let i = list.length - 1; i >= 0; i--)
        if (matches(list[i].fields, out))
            return list[i];
    return null;
}

// "2" / "1.25" / "1.5": short, as mango reads them back.
function num(v) {
    return String(Math.round(Number(v) * 1000) / 1000);
}

// A screen's rule as it is now, with `change` ({ scale, rr, width, height,
// refresh }) on top: mango's own rule for it (`base`, the last that fits)
// keeps what this page doesn't touch (vrr, hdr, a position...), the rest
// comes from the screen. Always name:^NAME$ (only this one), scale and rr.
function rule(base, out, change) {
    const keep = (base?.fields ?? []).filter(f => !["name", "make", "model", "serial", "scale", "rr", "width", "height", "refresh"].includes(f[0]));
    const width = change.width ?? (base && field(base.fields, "width") !== undefined ? out.pixelWidth : undefined);
    const height = change.height ?? (base && field(base.fields, "height") !== undefined ? out.pixelHeight : undefined);
    const refresh = change.refresh ?? (base && field(base.fields, "refresh") !== undefined ? (out.refresh || Number(field(base.fields, "refresh"))) : undefined);
    const list = [["name", "^" + out.name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "$"]];
    if (width !== undefined && height !== undefined && refresh !== undefined && width > 0 && height > 0 && refresh > 0)
        list.push(["width", String(width)], ["height", String(height)], ["refresh", num(refresh)]);
    list.push(["scale", num(change.scale ?? out.scale)], ["rr", String(change.rr ?? out.rr)]);
    return list.concat(keep).map(f => f[0] + ":" + f[1]).join(",");
}

// ---- EDID (the screen's own description, /sys/class/drm/*/edid) -----------------------
// Plug and Play IDs of the usual panel and monitor makers.
const MAKERS = {
    AUO: "AU Optronics", BOE: "BOE", CMN: "Chimei Innolux", CSO: "CSOT", IVO: "InfoVision",
    LGD: "LG Display", SDC: "Samsung Display", SHP: "Sharp", SEC: "Samsung", SAM: "Samsung",
    GSM: "LG", DEL: "Dell", HWP: "HP", HPN: "HP", LEN: "Lenovo", ACR: "Acer", AUS: "ASUS",
    BNQ: "BenQ", AOC: "AOC", PHL: "Philips", VSC: "ViewSonic", MSI: "MSI", GBT: "Gigabyte",
    APP: "Apple", HKC: "HKC", NCP: "Nanjing CEC Panda", TMX: "Tianma", MEI: "Panasonic",
    SNY: "Sony", HSD: "HannStar", XMI: "Xiaomi", KOS: "KOORUI"
};

function bytes(hex) {
    const out = [];
    for (let i = 0; i + 1 < hex.length; i += 2)
        out.push(parseInt(hex.substr(i, 2), 16));
    return out;
}

// A detailed timing (18 bytes) -> { width, height, refresh } (or null).
function timing(b, at) {
    const clock = (b[at] | (b[at + 1] << 8)) * 10000;
    if (clock === 0)
        return null;
    const ha = b[at + 2] | ((b[at + 4] & 0xf0) << 4), hb = b[at + 3] | ((b[at + 4] & 0x0f) << 8);
    const va = b[at + 5] | ((b[at + 7] & 0xf0) << 4), vb = b[at + 6] | ((b[at + 7] & 0x0f) << 8);
    if (ha === 0 || va === 0)
        return null;
    return { width: ha, height: va, refresh: Math.round(clock / ((ha + hb) * (va + vb)) * 100) / 100 };
}

// { maker, model, inches, timings: [{ width, height, refresh }] } (the first
// timing is the screen's own), or null.
function edid(hex) {
    const b = bytes(String(hex ?? ""));
    if (b.length < 128 || b[0] !== 0 || b[1] !== 0xff)
        return null;
    const id = (b[8] << 8) | b[9];
    const pnp = String.fromCharCode(((id >> 10) & 31) + 64, ((id >> 5) & 31) + 64, (id & 31) + 64);
    let name = "";          // 0xFC: the screen's name
    let text = "";          // 0xFE: text (laptops often put the panel's part number here)
    let product = "";       // DisplayID's product name (newer laptop panels)
    const timings = [];
    for (let i = 0; i < 4; i++) {
        const at = 54 + 18 * i;
        if (b[at] === 0 && b[at + 1] === 0) {
            const s = String.fromCharCode(...b.slice(at + 5, at + 18)).split("\n")[0].trim();
            if (/^[\x20-\x7e]+$/.test(s)) {
                if (b[at + 3] === 0xfc)
                    name = s;
                else if (b[at + 3] === 0xfe && text === "")
                    text = s;
            }
        } else {
            const t = timing(b, at);
            if (t)
                timings.push(t);
        }
    }
    // CTA-861 extensions list more detailed timings after their data blocks.
    for (let e = 128; e + 128 <= b.length; e += 128) {
        if (b[e] !== 0x02)
            continue;
        for (let at = e + b[e + 2]; b[e + 2] >= 4 && at + 18 <= e + 127; at += 18) {
            const t = timing(b, at);
            if (!t)
                break;
            timings.push(t);
        }
    }
    // DisplayID extensions: the product block (2.0's 0x20, 1.3's 0x00) has a name.
    for (let e = 128; e + 128 <= b.length; e += 128) {
        if (b[e] !== 0x70)
            continue;
        const end = Math.min(e + 5 + b[e + 2], e + 127);
        for (let at = e + 5; at + 3 <= end;) {
            const tag = b[at], len = b[at + 2];
            if (tag === 0 && len === 0)
                break;
            if ((tag === 0x20 || tag === 0x00) && len >= 12 && at + 3 + len <= end) {
                const p = at + 3, n = b[p + 11];
                const s = String.fromCharCode(...b.slice(p + 12, Math.min(p + 12 + n, at + 3 + len))).trim();
                if (/^[\x20-\x7e]+$/.test(s))
                    product = s;
            }
            at += 3 + len;
        }
    }
    const w = b[21], h = b[22];
    const inches = w > 0 && h > 0 ? Math.round(Math.sqrt(w * w + h * h) / 2.54 * 10) / 10 : 0;
    const model = name || product || text || "0x" + ((b[11] << 8) | b[10]).toString(16).toUpperCase().padStart(4, "0");
    return { pnp: pnp, maker: MAKERS[pnp] ?? pnp, model: model, inches: inches, timings: timings };
}

// ---- Rotation ---------------------------------------------------------------------------
// wl_output / mango rr: 0 normal, 1 90° (the top of the picture along the
// screen's left edge), 2 180°, 3 270°; 4-7 the same mirrored.
const TRANSFORMS = { "normal": 0, "90": 1, "180": 2, "270": 3, "flipped": 4, "flipped-90": 5, "flipped-180": 6, "flipped-270": 7 };

function transformOf(name) {
    return TRANSFORMS[String(name ?? "")] ?? -1;
}

// "1920x1200" -> { width, height }
function size(s) {
    const m = /^(\d+)x(\d+)/.exec(String(s ?? ""));
    return m ? { width: Number(m[1]), height: Number(m[2]) } : null;
}

// Every distinct size, in the order given.
function sizes(modes) {
    const out = [];
    for (const m of modes)
        if (!out.some(o => o.width === m.width && o.height === m.height))
            out.push({ width: m.width, height: m.height, preferred: m.preferred === true });
        else if (m.preferred)
            out.find(o => o.width === m.width && o.height === m.height).preferred = true;
    return out;
}

// "60 Hz", "59.95 Hz"
function hz(r) {
    const v = Math.round(Number(r) * 100) / 100;
    return (Math.abs(v - Math.round(v)) < 0.02 ? String(Math.round(v)) : v.toFixed(2)) + " Hz";
}
