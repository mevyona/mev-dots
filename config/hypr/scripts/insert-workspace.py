#!/usr/bin/env python3
# mev-dots : insère un espace vide juste après l'espace actuel (SUPER + =).
# Les fenêtres des espaces suivants sont décalées d'un cran (2 → 3, 3 → 4…),
# puis on va sur l'espace libéré. Les espaces spéciaux (scratchpad) ne bougent pas.
import json
import subprocess


def hypr(*args):
    return subprocess.run(["hyprctl", *args], capture_output=True, text=True).stdout


def dispatch(lua):
    hypr("dispatch", lua)


current = json.loads(hypr("activeworkspace", "-j"))["id"]
clients = json.loads(hypr("clients", "-j"))
# Du dernier espace vers le premier, pour ne jamais mélanger deux espaces
for c in sorted(clients, key=lambda c: -c["workspace"]["id"]):
    ws = c["workspace"]["id"]
    if ws > current:
        dispatch(f'hl.dsp.window.move({{ workspace = {ws + 1}, window = "address:{c["address"]}", follow = false }})')
dispatch(f"hl.dsp.focus({{ workspace = {current + 1} }})")
