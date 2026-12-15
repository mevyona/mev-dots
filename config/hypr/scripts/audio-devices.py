#!/usr/bin/env python3
# mev-dots : volumes mémorisés par sortie audio (haut-parleurs, écouteurs Bluetooth, enceinte…).
# Les volumes « Média » et « Notifications » (canaux archrice.media et archrice.notifications,
# voir config/wireplumber/…/archrice-audio-roles.conf) sont enregistrés pour la sortie active ;
# quand la sortie change (écouteurs connectés ou déconnectés), les volumes enregistrés pour la
# nouvelle sortie sont remis.
# La vraie sortie reste à 100 % : seul le canal Média règle le niveau.
# Lancé au démarrage de Hyprland (custom/execs.lua). État : ~/.local/state/archrice/volumes.json
import json
import os
import re
import subprocess
import time

MEDIA = "archrice.media"
NOTIF = "archrice.notifications"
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


def channel_state(sink):
    vol = re.search(r"(\d+)%", pactl("get-sink-volume", sink))
    mute = pactl("get-sink-mute", sink).endswith("yes")
    return (int(vol.group(1)), mute) if vol else None


def media_state():
    """(média, notifications) ; notifications vaut None si le canal n'existe pas."""
    media = channel_state(MEDIA)
    return (media, channel_state(NOTIF)) if media else None


def entry(state):
    media, notif = state
    e = {"volume": media[0], "muted": media[1]}
    if notif:
        e["notif_volume"], e["notif_muted"] = notif
    return e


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


def apply_saved(volumes, name):
    """Remet les volumes « Média » et « Notifications » enregistrés pour cette sortie."""
    saved = volumes.get(name) if name else None
    if saved:
        pactl("set-sink-volume", MEDIA, f"{saved['volume']}%")
        pactl("set-sink-mute", MEDIA, "1" if saved["muted"] else "0")
        if "notif_volume" in saved:
            pactl("set-sink-volume", NOTIF, f"{saved['notif_volume']}%")
            pactl("set-sink-mute", NOTIF, "1" if saved["notif_muted"] else "0")
    if name:
        pactl("set-sink-volume", name, "100%")  # le niveau se règle sur le canal Média


def main():
    volumes = load()
    current = output()
    write_output(current)
    # Au démarrage, WirePlumber remet le dernier volume du canal Média, quelle que soit la sortie
    # (ex. celui des écouteurs alors que le son sort des haut-parleurs) : on remet le bon
    # (si le canal Média n'existe pas encore, on le fera dès qu'il apparaît)
    applied = media_state() is not None
    if applied:
        apply_saved(volumes, current)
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
        if not applied:
            applied = True
            current = new
            write_output(new)
            apply_saved(volumes, new)
            last_seen = media_state()
            continue
        if new != current:
            # Changement de sortie : on remet le volume connu de la nouvelle sortie
            if current and last_seen:
                volumes[current] = entry(last_seen)
            current = new
            write_output(new)
            apply_saved(volumes, new)
            state = media_state()
            save(volumes)
        elif current and state != last_seen:
            volumes[current] = entry(state)
            save(volumes)
        last_seen = state


if __name__ == "__main__":
    while True:
        main()
        time.sleep(3)  # PipeWire redémarré : on se réabonne
