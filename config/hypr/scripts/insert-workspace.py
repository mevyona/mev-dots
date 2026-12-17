#!/usr/bin/env python3
# mev-dots: inserts an empty workspace right after the current one (SUPER + =).
# Following workspaces are renumbered (2 → 3, 3 → 4…) rather than having their windows moved,
# so their layout (split sizes, floating windows) stays exactly as it was.
# Special workspaces (scratchpad) do not move.
import json
import subprocess


def hypr(*args):
    return subprocess.run(["hyprctl", *args], capture_output=True, text=True).stdout


def dispatch(lua):
    hypr("dispatch", lua)


current = json.loads(hypr("activeworkspace", "-j"))["id"]
ids = [w["id"] for w in json.loads(hypr("workspaces", "-j"))]
# Highest first, so each target number is already free
for ws in sorted((i for i in ids if i > current), reverse=True):
    dispatch(f"hl.dsp.workspace.change_id({{ workspace = {ws}, id = {ws + 1} }})")
dispatch(f"hl.dsp.focus({{ workspace = {current + 1} }})")
