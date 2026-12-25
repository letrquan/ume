pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Pairing and connecting Bluetooth devices through BlueZ's own D-Bus calls
// (gdbus), so a failure comes back with its reason: Quickshell's pair() and
// connect() only write that to the log, and the row just went back to "New".
// A new device is trusted, paired, then connected. A failure shows on the
// device's row for a while (problem()) and as a notification that says what
// to try, with BlueZ's own words at the end.
// MINE_BT_GDBUS / MINE_BT_NOTIFY: test commands in place of gdbus / notify-send.
Singleton {
    id: root

    readonly property string gdbus: Quickshell.env("MINE_BT_GDBUS") || "gdbus"
    readonly property string notifySend: Quickshell.env("MINE_BT_NOTIFY") || "notify-send"
    // How long a failure stays on the device's row.
    readonly property int problemMs: 20000

    // address → "pair" | "connect" while a call is out.
    property var working: ({})
    // address → { text, at }: the latest failure, for the rows.
    property var problems: ({})

    function busy(device) {
        return working[device.address] !== undefined;
    }
    function step(device) {
        return working[device.address] ?? "";
    }
    function problem(device) {
        return problems[device.address]?.text ?? "";
    }

    function pair(device) {
        if (busy(device))
            return;
        device.trusted = true;      // so it can come back by itself later
        call(device, "pair");
    }
    function connect(device) {
        if (busy(device))
            return;
        call(device, "connect");
    }

    function call(device, op) {
        const path = device.dbusPath ?? "";
        setProblem(device.address, "");
        if (path === "") {
            fail(device.address, device.name, op, "NoPath", "the device has no D-Bus path");
            return;
        }
        setWorking(device.address, op);
        const method = op === "pair" ? "org.bluez.Device1.Pair" : "org.bluez.Device1.Connect";
        console.log("bluetooth:", op, device.name, device.address);
        caller.createObject(root, {
            device: device, address: device.address, name: device.name, op: op,
            command: [gdbus, "call", "--system", "--dest", "org.bluez", "--object-path", path,
                      "--method", method, "--timeout", op === "pair" ? "60" : "40"]
        }).running = true;
    }

    function finished(job, code, errText) {
        const name = job.name, address = job.address, op = job.op;
        setWorking(address, undefined);
        // "Error: GDBus.Error:org.bluez.Error.AuthenticationFailed: Authentication Failed"
        // or "Error: Timeout was reached".
        const raw = errText.trim().split("\n").filter(l => l.trim() !== "").pop() ?? "";
        const m = raw.match(/GDBus\.Error:([\w.]+):?\s*(.*)$/);
        const error = code === 0 ? "" : m ? m[1] : (/timeout/i.test(raw) ? "Timeout" : "Failed");
        const message = m ? m[2] : raw.replace(/^Error:\s*/, "");
        if (op === "pair" && (error === "" || error === "org.bluez.Error.AlreadyExists")) {
            console.log("bluetooth: paired", name);
            if (job.device)
                connect(job.device);
            return;
        }
        // Already connected, or connecting by itself (earbuds often call
        // back right after pairing): nothing went wrong.
        if (error === "" || error === "org.bluez.Error.AlreadyConnected" || error === "org.bluez.Error.InProgress") {
            console.log("bluetooth: connected", name, error);
            return;
        }
        fail(address, name, op, error, message);
    }

    function fail(address, name, op, error, message) {
        const why = explain(op, error, message);
        console.warn("bluetooth:", op, name, "failed:", error, message);
        setProblem(address, why.short);
        const body = why.hint + "\n\n" + error.replace(/^org\.bluez\.Error\./, "") + (message !== "" ? ": " + message : "");
        // "--": the name is the device's own (it can start with "-").
        Quickshell.execDetached([notifySend, "-a", "Bluetooth", "-i", "bluetooth-active", "-h", "string:category:device",
                                 "--", (op === "pair" ? "Couldn't pair with " : "Couldn't connect to ") + name,
                                 markupSafe(body)]);
    }

    // What went wrong, in a few words for the row, and what to try.
    function explain(op, error, message) {
        const e = error.replace(/^org\.bluez\.Error\./, "");
        const msg = message.toLowerCase();
        // What to do next: a new one wants pairing mode, a saved one just has to be there.
        const retry = op === "pair" ? "Put it in pairing mode, keep it close, and try again."
                                    : "Make sure it's on, out of its case and close by, then try again.";
        const phone = "If it's connected to your phone, turn Bluetooth off there first.";
        if (e === "AuthenticationFailed" || msg.includes("key-missing"))
            return { short: "The device said no",
                     hint: "It may still remember an old pairing with this laptop (from Windows, say). Make it forget its pairings (reset it), then pair again. " + retry };
        if (e === "AuthenticationRejected")
            return { short: "Pairing was rejected", hint: retry };
        if (e === "AuthenticationCanceled")
            return { short: "Pairing was cancelled", hint: retry };
        if (e === "AuthenticationTimeout" || e === "Timeout")
            return { short: "No answer in time", hint: retry + " " + phone };
        if (e === "ConnectionAttemptFailed" || msg.includes("page-timeout") || msg.includes("host is down"))
            return { short: "Couldn't reach it", hint: retry + " " + phone };
        if (msg.includes("profile-unavailable"))
            return { short: "No sound profile",
                     hint: "Nothing on this laptop can play to it right now. Restart the sound service (systemctl --user restart wireplumber) and try again." };
        if (msg.includes("refused"))
            return { short: "It refused", hint: phone + " " + retry };
        if (e === "InProgress" || msg.includes("busy"))
            return { short: "Already busy", hint: "Wait a few seconds and try again." };
        if (e === "NotReady" || msg.includes("not-powered"))
            return { short: "Bluetooth isn't ready", hint: "Turn Bluetooth off and on again, then try again." };
        if (e === "DoesNotExist" || e.endsWith("UnknownObject") || e === "NoPath")
            return { short: "It's gone from the list", hint: "Scan again with it in pairing mode." };
        return { short: op === "pair" ? "Couldn't pair" : "Couldn't connect", hint: retry + " " + phone };
    }

    function markupSafe(text) {
        return String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    function setWorking(address, op) {
        const next = Object.assign({}, working);
        if (op === undefined)
            delete next[address];
        else
            next[address] = op;
        working = next;
    }
    function setProblem(address, text) {
        const next = Object.assign({}, problems);
        if (text === "")
            delete next[address];
        else
            next[address] = { text: text, at: Date.now() };
        problems = next;
    }

    // Old failures leave the rows; only runs while there are some.
    Timer {
        interval: 1000
        repeat: true
        running: Object.keys(root.problems).length > 0
        onTriggered: {
            const now = Date.now();
            const next = {};
            for (const [a, p] of Object.entries(root.problems))
                if (now - p.at < root.problemMs)
                    next[a] = p;
            if (Object.keys(next).length !== Object.keys(root.problems).length)
                root.problems = next;
        }
    }

    Component {
        id: caller

        Process {
            id: proc
            property var device
            property string address
            property string name
            property string op
            property int code: -1
            property int waiting: 3
            function step() {
                if (--waiting > 0)
                    return;
                root.finished(proc, code, err.text);
                destroy();
            }
            stdout: StdioCollector { onStreamFinished: proc.step() }
            stderr: StdioCollector { id: err; onStreamFinished: proc.step() }
            onExited: c => { code = c; step(); }
        }
    }
}
