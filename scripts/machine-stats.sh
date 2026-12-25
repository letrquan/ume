#!/bin/sh
# machine-stats.sh <host> <linux|windows> [sample|delta]: how another machine
# of yours is doing, over ssh with your key (never asks for a password). Only
# reads. Reuses a multiplexed ssh connection (ControlMaster) so repeated polls
# skip the handshake; dead sockets are evicted right away on failure.
#
# Mode:
#   sample  (default) takes a 0.3 s CPU sample and also prints `cpuraw` so the
#           caller can switch to zero-sleep `delta` on subsequent polls.
#   delta   zero sleep: prints `cpuraw` only, caller computes CPU % from delta.
#
# One "key value..." line each, what the machine doesn't have left out:
#   up <seconds>
#   cpu <% busy>              (sample mode)
#   cpuraw <total> <idle>     raw counters for delta CPU%
#   mem <used bytes> <total bytes>
#   disk <mount or drive> <free bytes> <total bytes>
#   temp <°C>                 the hottest CPU sensor (Linux)
#   gpu <°C> <% busy>         NVIDIA (Windows only: on Linux asking wakes a sleeping one)
#   battery <%> <status> <health %>
#   ac <0|1>
#   ok                        last: the answer is whole
# (services/Machines.qml reads this.)
host=$1
os=${2:-linux}
mode=${3:-sample}
case "$host" in "" | -* | *[!A-Za-z0-9._-]*) echo "bad host name" >&2; exit 2 ;; esac

if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -d "$XDG_RUNTIME_DIR" ]; then
    ctl="$XDG_RUNTIME_DIR/mine-ssh-%C"
else
    ctldir="/tmp/mine-ssh-$(id -u)"
    mkdir -p "$ctldir" && chmod 700 "$ctldir"
    ctl="$ctldir/%C"
fi

ask() {
    timeout -k 2 14 ssh -T \
        -o BatchMode=yes \
        -o ConnectTimeout=5 \
        -o LogLevel=ERROR \
        -o ServerAliveInterval=5 \
        -o ServerAliveCountMax=2 \
        -o ControlMaster=auto \
        -o "ControlPath=$ctl" \
        -o ControlPersist=180 \
        -- "$host" "$1" </dev/null
    rc=$?
    if [ "$rc" -ne 0 ]; then
        ssh -O exit -o LogLevel=ERROR -o "ControlPath=$ctl" -- "$host" >/dev/null 2>&1 || true
    fi
    return "$rc"
}

if [ "$os" = windows ]; then
    if [ "$mode" = delta ]; then
        cpu_ps='$p = Get-CimInstance Win32_PerfRawData_PerfOS_Processor -Filter "Name='\''_Total'\''" -Property PercentProcessorTime,Timestamp_Sys100NS
if ($p) { "cpuraw " + [int64]($p.Timestamp_Sys100NS / 1000) + " " + [int64]($p.PercentProcessorTime / 1000) }'
    else
        cpu_ps='function Idle { Get-CimInstance Win32_PerfRawData_PerfOS_Processor -Filter "Name='\''_Total'\''" -Property PercentProcessorTime,Timestamp_Sys100NS }
$a = Idle; Start-Sleep -Milliseconds 300; $z = Idle
if ($z) {
    $t = $z.Timestamp_Sys100NS - $a.Timestamp_Sys100NS
    if ($t -gt 0) { "cpu " + [int][Math]::Max(0, 100 * (1 - ($z.PercentProcessorTime - $a.PercentProcessorTime) / $t)) }
    "cpuraw " + [int64]($z.Timestamp_Sys100NS / 1000) + " " + [int64]($z.PercentProcessorTime / 1000)
}'
    fi
    script=$(cat <<PS
\$ProgressPreference = 'SilentlyContinue'
\$ErrorActionPreference = 'SilentlyContinue'
\$o = Get-CimInstance Win32_OperatingSystem -Property LastBootUpTime,TotalVisibleMemorySize,FreePhysicalMemory
if (\$o) {
    "up " + [int64]((Get-Date) - \$o.LastBootUpTime).TotalSeconds
    "mem " + ((\$o.TotalVisibleMemorySize - \$o.FreePhysicalMemory) * 1024) + " " + (\$o.TotalVisibleMemorySize * 1024)
}
$cpu_ps
\$d = [System.IO.DriveInfo]::new(\$env:SystemDrive)
if (\$d) { "disk " + \$env:SystemDrive + " " + \$d.AvailableFreeSpace + " " + \$d.TotalSize }
\$b = Get-CimInstance Win32_Battery -Property EstimatedChargeRemaining | Select-Object -First 1
if (\$b) { "battery " + \$b.EstimatedChargeRemaining + " Unknown 0" }
if (Get-Command nvidia-smi) {
    \$g = "\$(nvidia-smi --query-gpu=temperature.gpu,utilization.gpu --format=csv,noheader,nounits | Select-Object -First 1)" -split ', *'
    if (\$g.Count -eq 2) { "gpu " + \$g[0] + " " + \$g[1] }
}
"ok"
PS
)
    ask "powershell -NoProfile -NonInteractive -EncodedCommand $(printf '%s' "$script" | iconv -t UTF-16LE | base64 -w0)" | tr -d '\r'
else
    if [ "$mode" = delta ]; then
        cpu_sh='head -1 /proc/stat | awk "{ t = 0; for (i = 2; i <= 9; i++) t += \$i; printf \"cpuraw %.0f %.0f\\n\", t, \$5 + \$6 }"'
    else
        cpu_sh='{ head -1 /proc/stat; sleep .3; head -1 /proc/stat; } | awk "{ t = 0; for (i = 2; i <= 9; i++) t += \$i; idle = \$5 + \$6 }
    NR == 1 { t0 = t; i0 = idle } NR == 2 { if (t > t0) printf \"cpu %d\\n\", 100 * (1 - (idle - i0) / (t - t0)) + .5; printf \"cpuraw %.0f %.0f\\n\", t, idle }"'
    fi
    ask "export LC_ALL=C
cut -d. -f1 /proc/uptime | sed 's/^/up /'
$cpu_sh
awk '/^MemTotal/ { t = \$2 } /^MemAvailable/ { a = \$2 } END { printf \"mem %.0f %.0f\\n\", (t - a) * 1024, t * 1024 }' /proc/meminfo
df -P -B1 / | awk 'NR == 2 { print \"disk / \" \$4, \$3 + \$4 }'
for h in /sys/class/hwmon/hwmon*; do
    case \"\$(cat \$h/name)\" in coretemp | k10temp | zenpower | cpu_thermal) cat \$h/temp*_input ;; esac
done 2>/dev/null | sort -n | tail -1 | awk '{ printf \"temp %.0f\\n\", \$1 / 1000 }'
for p in /sys/class/power_supply/*; do
    case \"\$(cat \$p/type)\" in
    Mains) echo \"ac \$(cat \$p/online)\" ;;
    Battery)
        [ \"\$(cat \$p/scope 2>/dev/null)\" = Device ] && continue
        full=\$(cat \$p/energy_full 2>/dev/null || cat \$p/charge_full)
        new=\$(cat \$p/energy_full_design 2>/dev/null || cat \$p/charge_full_design)
        echo \"battery \$(cat \$p/capacity) \$(tr ' ' _ < \$p/status) \$(( \${full:-0} * 100 / \${new:-1} ))\" ;;
    esac
done 2>/dev/null
echo ok"
fi
