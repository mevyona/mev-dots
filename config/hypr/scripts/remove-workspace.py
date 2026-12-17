#!/usr/bin/env python3
# mev-dots: removes the current workspace (SUPER + -): closes its windows, then closes the gap
# (3 → 2, 4 → 3…). Focus stays on the same number, which now shows the next workspace.
# If a window refuses to close (unsaved document…), nothing is renumbered: workspaces never get mixed.
# Special workspaces (scratchpad) do not move.
import json
import subprocess
import time


def hypr(*args):
    return subprocess.run(["hyprctl", *args], capture_output=True, text=True).stdout


def dispatch(lua):
    hypr("dispatch", lua)


def clients():
    return json.loads(hypr("clients", "-j"))


current = json.loads(hypr("activeworkspace", "-j"))["id"]
if current < 1:
    raise SystemExit  # special workspace

for c in clients():
    if c["workspace"]["id"] == current:
        dispatch(f'hl.dsp.window.close({{ window = "address:{c["address"]}" }})')

# Wait for the windows to close (up to 3 s)
for _ in range(30):
    if not any(c["workspace"]["id"] == current for c in clients()):
        break
    time.sleep(0.1)
else:
    subprocess.run(["notify-send", "-a", "mev-dots", "Espace non supprimé",
                    "Une fenêtre ne s'est pas fermée : les autres espaces n'ont pas bougé."])
    raise SystemExit

# Following workspaces are renumbered rather than having their windows moved, so their
# layout (split sizes, floating windows) stays exactly as it was. The emptied workspace is
# first moved out of the way; Hyprland drops it once it is no longer focused.
ids = [w["id"] for w in json.loads(hypr("workspaces", "-j"))]
dispatch(f"hl.dsp.workspace.change_id({{ workspace = {current}, id = {max(ids) + 1} }})")
# Lowest first, so each target number is already free
for ws in sorted(i for i in ids if i > current):
    dispatch(f"hl.dsp.workspace.change_id({{ workspace = {ws}, id = {ws - 1} }})")
dispatch(f"hl.dsp.focus({{ workspace = {current} }})")
