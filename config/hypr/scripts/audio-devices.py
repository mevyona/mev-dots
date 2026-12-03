#!/usr/bin/env python3
# ArchRice : volume mémorisé par sortie audio (haut-parleurs, écouteurs Bluetooth, enceinte…).
# Le volume « Média » (canal archrice.media, voir config/wireplumber/…/archrice-audio-roles.conf)
# est enregistré pour la sortie active ; quand la sortie change (écouteurs connectés ou
# déconnectés), le volume enregistré pour la nouvelle sortie est remis.
# La vraie sortie reste à 100 % : seul le canal Média règle le niveau.
# Lancé au démarrage de Hyprland (custom/execs.lua). État : ~/.local/state/archrice/volumes.json
import json
import os
import re
import subprocess
import time

MEDIA = "archrice.media"
STATE = os.path.expanduser("~/.local/state/archrice/volumes.json")
# Type de la sortie active, lu par Quickshell pour l'icône du volume
OUTPUT = os.path.expanduser("~/.local/state/archrice/audio-output.json")


def pactl(*args):
    try:
        return subprocess.run(["pactl", *args], capture_output=True, text=True, timeout=5).stdout.strip()
    except (subprocess.TimeoutExpired, FileNotFoundError):
        return ""


def load():
    try:
        return json.load(open(STATE, encoding="utf-8"))
    except (OSError, ValueError):
        return {}


def save(volumes):
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    tmp = STATE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(volumes, f, indent=1)
    os.replace(tmp, STATE)


def media_state():
    vol = re.search(r"(\d+)%", pactl("get-sink-volume", MEDIA))
    mute = pactl("get-sink-mute", MEDIA).endswith("yes")
    return (int(vol.group(1)), mute) if vol else None


def output():
    """Vraie sortie active (la sortie par défaut n'est jamais un canal virtuel)."""
    name = pactl("get-default-sink")
    return None if not name or name.startswith("archrice.") else name


def write_output(name):
    """speakers (PC), headphones (écouteurs/casque Bluetooth) ou bluetooth (enceinte…)."""
    kind, description = "speakers", ""
    if name:
        block = pactl("list", "sinks").split("Name: " + name + "\n", 1)
        props = block[1].split("\nSink #", 1)[0] if len(block) > 1 else ""
        bus = re.search(r'device\.bus = "([^"]*)"', props)
        form = re.search(r'device\.form_factor = "([^"]*)"', props)
        desc = re.search(r"Description: (.*)", block[0].rsplit("Sink #", 1)[-1]) if len(block) > 1 else None
        description = desc.group(1) if desc else ""
        if name.startswith("bluez_output") or (bus and bus.group(1) == "bluetooth"):
            kind = "headphones" if form and form.group(1) in ("headset", "headphone", "hands-free", "earbuds") else "bluetooth"
        elif form and form.group(1) in ("headset", "headphone"):
            kind = "headphones"  # casque branché en jack ou USB
    os.makedirs(os.path.dirname(OUTPUT), exist_ok=True)
    with open(OUTPUT + ".tmp", "w", encoding="utf-8") as f:
        json.dump({"kind": kind, "name": name or "", "description": description}, f)
    os.replace(OUTPUT + ".tmp", OUTPUT)


def main():
    volumes = load()
    current = output()
    write_output(current)
    last_seen = media_state()
    subscribe = subprocess.Popen(["pactl", "subscribe"], stdout=subprocess.PIPE, text=True)
    for line in subscribe.stdout:
        if "'change' on server" not in line and "on sink #" not in line:
            continue
        time.sleep(0.05)
        new = output()
        state = media_state()
        if state is None:
            continue
        if new != current:
            # Changement de sortie : on remet le volume connu de la nouvelle sortie
            if current and last_seen:
                volumes[current] = {"volume": last_seen[0], "muted": last_seen[1]}
            current = new
            write_output(new)
            saved = volumes.get(new) if new else None
            if saved:
                pactl("set-sink-volume", MEDIA, f"{saved['volume']}%")
                pactl("set-sink-mute", MEDIA, "1" if saved["muted"] else "0")
                state = (saved["volume"], saved["muted"])
            if new:
                pactl("set-sink-volume", new, "100%")  # le niveau se règle sur le canal Média
            save(volumes)
        elif current and state != last_seen:
            volumes[current] = {"volume": state[0], "muted": state[1]}
            save(volumes)
        last_seen = state


if __name__ == "__main__":
    while True:
        main()
        time.sleep(3)  # PipeWire redémarré : on se réabonne
