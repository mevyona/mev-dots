#!/usr/bin/env python3
# ArchRice : fréquence de l'écran interne selon le mode d'énergie (power-profiles-daemon).
#   économiseur        → ~60 Hz (le mode le plus proche à la même résolution)
#   équilibré / perf.  → la fréquence la plus haute (144 Hz ici), sur secteur comme sur batterie
#   power-refresh.py           (tâche de fond, lancée par execs.lua) suit les changements
#   power-refresh.py apply     applique une fois (après display-mode.sh, par exemple)
# Sans écran interne (PC de bureau) ou sans power-profiles-daemon : ne fait rien.
import json
import os
import socket
import subprocess
import sys
import threading

INTERNAL = ("eDP", "LVDS", "DSI")
lock = threading.Lock()


def hypr(*args):
    return subprocess.run(["hyprctl", *args], capture_output=True, text=True).stdout


def profile():
    try:
        return subprocess.run(["powerprofilesctl", "get"], capture_output=True, text=True,
                              timeout=5).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


def apply():
    with lock:
        try:
            monitors = json.loads(hypr("monitors", "-j"))  # écrans allumés seulement
        except ValueError:
            return
        m = next((m for m in monitors if m["name"].startswith(INTERNAL)), None)
        if not m:
            return
        if profile() == "power-saver":
            size = f'{m["width"]}x{m["height"]}@'
            rates = [float(x.split("@")[1].rstrip("Hz")) for x in m.get("availableModes", []) if x.startswith(size)]
            if not rates:
                return
            rate = min(rates, key=lambda r: abs(r - 60))
            mode = f'{m["width"]}x{m["height"]}@{rate:.2f}'
        else:
            mode = "highrr"
        current = f'{m["width"]}x{m["height"]}@{m["refreshRate"]:.2f}'
        if mode == current or (mode == "highrr" and m["refreshRate"] >= max(
                float(x.split("@")[1].rstrip("Hz")) for x in m["availableModes"]) - 0.5):
            return
        hypr("dispatch", 'function() hl.monitor({ output = "%s", mode = "%s", position = "%dx%d", '
             'scale = %s, disabled = false, mirror = "" }) end' % (m["name"], mode, m["x"], m["y"], m["scale"]))


def watch_profiles():
    """Signal D-Bus de power-profiles-daemon à chaque changement de mode."""
    try:
        proc = subprocess.Popen(["gdbus", "monitor", "--system", "--dest", "net.hadess.PowerProfiles"],
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    except OSError:
        return
    for line in proc.stdout:
        if "ActiveProfile" in line:
            apply()


def watch_hyprland():
    """Rechargement de la config ou écran rebranché : la règle de general.lua remet highrr."""
    path = os.path.join(os.environ.get("XDG_RUNTIME_DIR", ""), "hypr",
                        os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", ""), ".socket2.sock")
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.connect(path)
    buf = b""
    while chunk := s.recv(4096):
        buf += chunk
        *lines, buf = buf.split(b"\n")
        if any(l.startswith((b"configreloaded>>", b"monitoradded>>")) for l in lines):
            apply()


if __name__ == "__main__":
    if sys.argv[1:] == ["apply"]:
        apply()
        sys.exit()
    if not profile():
        sys.exit()  # pas de power-profiles-daemon
    apply()
    threading.Thread(target=watch_profiles, daemon=True).start()
    watch_hyprland()
