#!/usr/bin/env python3
# ALT + Tab façon Windows, sur les espaces de travail :
#   - ALT + Tab (SHIFT : sens inverse) ouvre la vue d'ensemble Quickshell et déplace la
#     sélection d'un espace occupé à l'autre, sans changer d'espace ;
#   - relâcher ALT va sur l'espace sélectionné ; Échap annule.
# Le premier appel reste en vie et surveille ALT dans /dev/input (groupe "input") ; les
# appels suivants (Tab suivants) ne font que déplacer la sélection.
# Utilise l'IPC « search altTabSelect » ajouté dans la config Quickshell du dépôt.
# Usage : alttab.py next|prev
import fcntl
import glob
import json
import os
import subprocess
import sys
import time

RUN = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
LOCK = os.path.join(RUN, "archrice-alttab.lock")
STATE = os.path.join(RUN, "archrice-alttab.sel")
DIRECTION = -1 if sys.argv[1:2] == ["prev"] else 1

KEY_ESC, KEY_LEFTALT, KEY_RIGHTALT = 1, 56, 100
KEY_BYTES = 96  # KEY_MAX = 0x2ff -> 768 bits
EVIOCGKEY = (2 << 30) | (KEY_BYTES << 16) | (ord("E") << 8) | 0x18
TIMEOUT = 30  # sécurité : au-delà, on annule


def hypr_json(*args):
    out = subprocess.run(["hyprctl", *args, "-j"], capture_output=True, text=True).stdout
    return json.loads(out)


def qs(*args):
    subprocess.run(["qs", "-c", "ii", "ipc", "call", "search", *args],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def focus(ws):
    subprocess.run(["hyprctl", "dispatch", f"hl.dsp.focus({{ workspace = {ws} }})"],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def active():
    return hypr_json("activeworkspace")["id"]


def step(current):
    ids = sorted(w["id"] for w in hypr_json("workspaces") if w["id"] > 0 and w["windows"] > 0)
    if current not in ids:
        ids = sorted(set(ids) | {current})
    return ids[(ids.index(current) + DIRECTION) % len(ids)]


def save(ws):
    tmp = STATE + ".tmp"
    with open(tmp, "w") as f:
        f.write(str(ws))
    os.replace(tmp, STATE)


def select(ws):
    save(ws)
    qs("altTabSelect", str(ws))


lock = open(LOCK, "w")
try:
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
except OSError:
    # Un ALT + Tab est déjà en cours : on avance seulement la sélection
    try:
        with open(STATE) as f:
            current = int(f.read())
    except (OSError, ValueError):
        current = active()
    select(step(current))
    sys.exit(0)

# Premier Tab : on devient le surveillant
start = active()
selected = step(start)

devices = []
for path in glob.glob("/dev/input/event*"):
    try:
        devices.append(os.open(path, os.O_RDONLY | os.O_NONBLOCK))
    except OSError:
        pass

if not devices:
    # Pas d'accès au clavier : impossible de suivre ALT, on change d'espace tout de suite
    focus(selected)
    sys.exit(0)


def held(*keys):
    buf = bytearray(KEY_BYTES)
    for fd in devices:
        try:
            fcntl.ioctl(fd, EVIOCGKEY, buf)
        except OSError:
            continue
        if any(buf[k // 8] & (1 << (k % 8)) for k in keys):
            return True
    return False


select(selected)
cancelled = False
deadline = time.monotonic() + TIMEOUT
try:
    while held(KEY_LEFTALT, KEY_RIGHTALT):
        if held(KEY_ESC) or time.monotonic() > deadline:
            cancelled = True
            break
        time.sleep(0.015)
    if not cancelled:
        with open(STATE) as f:
            selected = int(f.read())
finally:
    try:
        os.remove(STATE)
    except OSError:
        pass
    qs("close")

if not cancelled and selected != active():
    focus(selected)
