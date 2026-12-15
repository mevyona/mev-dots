#!/usr/bin/env python3
# mev-dots : contrôle des écouteurs QCY (testé : MeloBuds Pro, firmware 2.0.6) depuis le PC,
# comme l'appli Android : réduction de bruit, transparence, mode jeu, batterie par côté.
# Protocole BLE documenté par MelobudsNext (github.com/Leandro-74/MelobudsNext, MIT) et
# QCYKit (github.com/LucasStop/QCYKit, MIT : trames mesurées sur l'appli officielle) :
#   service 0000a001, commandes → 00001001, réponses ← 00001002 (notifications)
#   trame : FF [longueur = 2 + n] [commande] [n] [paramètres…]
#   0x17 [mode, scène, niveau] : bruit (02 00 00 normal, 01 scène niveau ANC, 03 01 1-6
#        transparence, 03 02 00 transparence voix ; refusé si les écouteurs ne sont pas portés) ; 0x09 01/02 : mode jeu ; FE [commande] : demande l'état
#   batterie : lecture directe de 00000008 → [gauche, droite, boîtier], bit 7 = en charge
# Passe par BlueZ (D-Bus), rien à installer.
#   earbuds.py status                 état en JSON
#   earbuds.py anc off|on|adaptive|wind|transparency|voice [niveau]
#   earbuds.py game on|off
#   earbuds.py audio-fix              repasse le son en qualité musique (A2DP AAC) sur les écouteurs
#   earbuds.py autofix                (lancé avec Hyprland) répare tout seul après chaque connexion
#   earbuds.py watch                  (tâche de fond) une ligne JSON à chaque changement
# Le lien BLE n'est ouvert que si les écouteurs sont connectés pour le son.
import json
import subprocess
import sys
import time

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

SERVICE = "0000a001-0000-1000-8000-00805f9b34fb"
WRITE = "00001001-0000-1000-8000-00805f9b34fb"
NOTIFY = "00001002-0000-1000-8000-00805f9b34fb"
BATTERY = "00000008-0000-1000-8000-00805f9b34fb"

CMD_GAME, CMD_ANC, CMD_LDAC, CMD_REQUEST = 0x09, 0x17, 0x23, 0xFE
# Scènes de réduction de bruit (mode 01) ; 01-03 ont 3 niveaux
SCENES = {"indoor": 0x01, "commute": 0x02, "noisy": 0x03, "wind": 0x04, "adaptive": 0x05}

bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)


def call(path, iface, method, args=None, reply=None, timeout=10000):
    return bus.call_sync("org.bluez", path, iface, method, args,
                         GLib.VariantType(reply) if reply else None,
                         Gio.DBusCallFlags.NONE, timeout, None)


def objects():
    return call("/", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects",
                reply="(a{oa{sa{sv}}})").unpack()[0]


AUDIO_SINK = "0000110b-0000-1000-8000-00805f9b34fb"


def is_control_link(dev):
    """Le lien BLE de contrôle : service a001, ou nom QCY sans profil audio (avant découverte)."""
    uuids = dev.get("UUIDs", [])
    return SERVICE in uuids or (dev.get("Name", "").startswith("QCY") and AUDIO_SINK not in uuids)


def find_device():
    best = None
    for path, ifaces in objects().items():
        dev = ifaces.get("org.bluez.Device1")
        if dev and is_control_link(dev):
            if dev.get("Connected"):
                return path, dev
            best = best or (path, dev)
    return best or (None, None)


def audio_connected():
    """Écouteurs connectés en Bluetooth classique (son) : sinon inutile de chercher."""
    return any(d.get("Connected") and d.get("Name", "").startswith("QCY") and AUDIO_SINK in d.get("UUIDs", [])
               for d in (i.get("org.bluez.Device1") for i in objects().values()) if d)


def discover(seconds=8):
    """Brève recherche BLE quand BlueZ a oublié le lien de contrôle."""
    adapter = next(p for p, i in objects().items() if "org.bluez.Adapter1" in i)
    call(adapter, "org.bluez.Adapter1", "SetDiscoveryFilter",
         GLib.Variant("(a{sv})", ({"Transport": GLib.Variant("s", "le")},)))
    try:
        call(adapter, "org.bluez.Adapter1", "StartDiscovery")
    except GLib.Error:
        pass
    try:
        for _ in range(seconds * 4):
            path, dev = find_device()
            if path:
                return path, dev
            time.sleep(0.25)
    finally:
        try:
            call(adapter, "org.bluez.Adapter1", "StopDiscovery")
        except GLib.Error:
            pass
    return None, None


def chars(dev_path):
    out = {}
    for path, ifaces in objects().items():
        ch = ifaces.get("org.bluez.GattCharacteristic1")
        if ch and path.startswith(dev_path + "/"):
            service = objects_cache.get(ch["Service"], {}).get("org.bluez.GattService1", {})
            if service.get("UUID") == SERVICE:
                out[ch["UUID"]] = path
    return out


objects_cache = {}


def connect():
    """Connecte le lien BLE si besoin et renvoie (appareil, caractéristiques)."""
    global objects_cache
    path, dev = find_device()
    if not dev or not dev.get("Connected"):
        if not audio_connected():
            raise SystemExit(json.dumps({"connected": False}))
        if not path:
            path, dev = discover()
        if not path:
            raise SystemExit(json.dumps({"connected": False, "error": "Lien de contrôle introuvable"}))
        call(path, "org.bluez.Device1", "Connect", timeout=20000)
    if not dev or not dev.get("Trusted"):
        # « de confiance » : BlueZ garde l'appareil au lieu de l'oublier après la déconnexion
        call(path, "org.freedesktop.DBus.Properties", "Set",
             GLib.Variant("(ssv)", ("org.bluez.Device1", "Trusted", GLib.Variant("b", True))))
    for _ in range(50):  # attend la découverte des services GATT
        objects_cache = objects()
        dev = objects_cache[path]["org.bluez.Device1"]
        if dev.get("ServicesResolved"):
            c = chars(path)
            if WRITE in c and NOTIFY in c:
                return path, dev, c
        time.sleep(0.1)
    raise SystemExit(json.dumps({"error": "Service de contrôle introuvable"}))


def read(char_path):
    return bytes(call(char_path, "org.bluez.GattCharacteristic1", "ReadValue",
                      GLib.Variant("(a{sv})", ({},)), "(ay)").unpack()[0])


def write(char_path, opcode, params):
    frame = bytes([0xFF, 2 + len(params), opcode, len(params), *params])
    call(char_path, "org.bluez.GattCharacteristic1", "WriteValue",
         GLib.Variant("(aya{sv})", (frame, {"type": GLib.Variant("s", "command")})))


def parse(data):
    """Une notification peut contenir plusieurs commandes à la suite."""
    out, i = [], 2
    if len(data) < 4 or data[0] != 0xFF:
        return out
    while i + 2 <= len(data):
        op, n = data[i], data[i + 1]
        if i + 2 + n > len(data):
            break
        out.append((op, list(data[i + 2:i + 2 + n])))
        i += 2 + n
    return out


def battery(c):
    raw = read(c[BATTERY]) if BATTERY in c else b""
    names = ["left", "right", "case"]
    return {names[i]: {"level": b & 0x7F, "charging": bool(b & 0x80)} for i, b in enumerate(raw[:3])}


def anc_state(params):
    mode, sub, noise = (params + [0, 0, 0])[:3]
    if mode == 0x03:
        return {"mode": "transparency", "voice": sub == 0x02, "level": noise}
    if mode == 0x01:
        name = {v: k for k, v in SCENES.items()}.get(sub, "indoor")
        return {"mode": "anc", "scene": name, "level": noise + 1 if sub in (1, 2, 3) else 0}
    return {"mode": "off"}


class State:
    def __init__(self, dev, c):
        self.c = c
        self.data = {"name": dev.get("Alias", "Écouteurs"), "connected": True,
                     "battery": battery(c), "anc": {"mode": "off"}, "game": False,
                     "ldac": False, "profile": audio_profile()}
        GLib.timeout_add_seconds(4, self._check_profile)
        self.loop = GLib.MainLoop()
        self.on_change = None
        bus.signal_subscribe("org.bluez", "org.freedesktop.DBus.Properties", "PropertiesChanged",
                             None, None, Gio.DBusSignalFlags.NONE, self._signal)
        call(c[NOTIFY], "org.bluez.GattCharacteristic1", "StartNotify")
        if BATTERY in c:
            try:
                call(c[BATTERY], "org.bluez.GattCharacteristic1", "StartNotify")
            except GLib.Error:
                pass

    def _signal(self, _conn, _sender, path, _iface, _signal, params):
        iface, changed, _ = params.unpack()
        if iface == "org.bluez.GattCharacteristic1" and "Value" in changed:
            value = bytes(changed["Value"])
            if path == self.c.get(NOTIFY):
                for op, p in parse(value):
                    if op == CMD_ANC:
                        self.data["anc"] = anc_state(p)
                    elif op == CMD_GAME and p:
                        self.data["game"] = p[0] == 0x01
                    elif op == CMD_LDAC and p:
                        self.data["ldac"] = p[0] == 0x01
                self._changed()
            elif path == self.c.get(BATTERY):
                self.data["battery"] = {k: {"level": b & 0x7F, "charging": bool(b & 0x80)}
                                        for k, b in zip(["left", "right", "case"], value[:3])}
                self._changed()
        elif iface == "org.bluez.Device1" and "Connected" in changed and not changed["Connected"]:
            self.data["connected"] = False
            self._changed()
            self.loop.quit()

    def _check_profile(self):
        prof = audio_profile()
        if prof != self.data["profile"]:
            self.data["profile"] = prof
            self._changed()
        return True

    def _changed(self):
        if self.on_change:
            self.on_change(self.data)

    def request(self):
        for op in (CMD_ANC, CMD_GAME, CMD_LDAC):
            write(self.c[WRITE], CMD_REQUEST, [op])

    def run_for(self, seconds):
        GLib.timeout_add(int(seconds * 1000), self.loop.quit)
        self.loop.run()


def pactl(*args):
    return subprocess.run(["pactl", *args], capture_output=True, text=True).stdout


def bt_card():
    """Carte audio PipeWire des écouteurs QCY et son profil actif."""
    try:
        cards = json.loads(pactl("--format=json", "list", "cards") or "[]")
    except ValueError:
        return None
    for c in cards:
        if c.get("name", "").startswith("bluez_card.") and \
                c.get("properties", {}).get("device.description", "").startswith("QCY"):
            return c
    return None


def audio_profile():
    c = bt_card()
    if not c:
        return "none"
    active = c.get("active_profile", "")
    return "music" if active.startswith("a2dp") else "call" if active.startswith("headset") else "off"


def audio_fix():
    """Profil musique (AAC de préférence) et sortie par défaut sur les écouteurs.
    Les haut-parleurs sont coupés pendant la bascule pour qu'aucun son ne s'en échappe."""
    c = bt_card()
    if not c:
        return
    dev = "/org/bluez/hci0/dev_" + c["name"].split(".", 1)[1]
    for uuid in ("0000110d-0000-1000-8000-00805f9b34fb", "0000110b-0000-1000-8000-00805f9b34fb"):
        try:
            call(dev, "org.bluez.Device1", "ConnectProfile", GLib.Variant("(s)", (uuid,)), timeout=15000)
        except GLib.Error:
            pass
    speakers = pactl("get-default-sink").strip()
    was_muted = "yes" in pactl("get-sink-mute", speakers) if not speakers.startswith("bluez") else True
    if not was_muted:
        pactl("set-sink-mute", speakers, "1")
    try:
        for _ in range(20):
            profiles = (bt_card() or {}).get("profiles", {})
            pick = next((p for p in ("a2dp-sink-aac", "a2dp-sink-sbc_xq", "a2dp-sink-sbc", "a2dp-sink")
                         if profiles.get(p, {}).get("available", True) and p in profiles), None)
            if pick:
                pactl("set-card-profile", c["name"], pick)
                break
            time.sleep(0.3)
        for _ in range(20):
            sink = next((line.split("\t")[1] for line in pactl("list", "sinks", "short").splitlines()
                         if "\tbluez_output." in line), None)
            if sink:
                pactl("set-default-sink", sink)
                break
            time.sleep(0.3)
        time.sleep(1.5)
    finally:
        if not was_muted:
            pactl("set-sink-mute", speakers, "0")


def autofix():
    """À la connexion des écouteurs, BlueZ tente l'A2DP une seule fois ; s'ils répondent « occupé »,
    il ne reste que le profil appel. On vérifie pendant 30 s après chaque connexion et on répare.
    Jamais plus tard : un vrai appel (micro utilisé) passe volontairement en profil appel."""
    loop = GLib.MainLoop()
    state = {"since": 0.0}

    def check():
        if time.time() - state["since"] > 30:
            return False
        prof = audio_profile()
        if prof == "music":
            return False
        if prof in ("call", "off") and time.time() - state["since"] > 6:
            audio_fix()
            return audio_profile() != "music"
        return True

    def on_signal(_c, _s, path, _i, _sig, params):
        iface, changed, _ = params.unpack()
        if iface != "org.bluez.Device1" or not changed.get("Connected"):
            return
        dev = objects().get(path, {}).get("org.bluez.Device1", {})
        if dev.get("Name", "").startswith("QCY") and AUDIO_SINK in dev.get("UUIDs", []):
            state["since"] = time.time()
            GLib.timeout_add_seconds(2, check)

    bus.signal_subscribe("org.bluez", "org.freedesktop.DBus.Properties", "PropertiesChanged",
                         None, None, Gio.DBusSignalFlags.NONE, on_signal)
    loop.run()


def emit(data):
    print(json.dumps(data, ensure_ascii=False), flush=True)


def anc_command(args):
    what = args[0] if args else "off"
    level = int(args[1]) if len(args) > 1 else None
    if what == "off":
        return [0x02, 0x00, 0x00]
    if what == "transparency":
        return [0x03, 0x01, max(1, min(6, level or 3))]
    if what == "voice":
        return [0x03, 0x02, 0x00]
    scene = SCENES.get(what if what != "on" else "noisy", 0x03)
    return [0x01, scene, (max(1, min(3, level or 3)) - 1) if scene in (1, 2, 3) else 0x00]


def main():
    cmd, args = (sys.argv[1] if len(sys.argv) > 1 else "status"), sys.argv[2:]
    if cmd == "audio-fix":
        audio_fix()
        return
    if cmd == "autofix":
        autofix()
        return
    if cmd == "watch":
        while True:  # se reconnecte quand les écouteurs reviennent
            try:
                path, dev, c = connect()
                st = State(dev, c)
                st.on_change = emit
                st.request()
                emit(st.data)
                st.loop.run()
            except (GLib.Error, SystemExit):
                emit({"connected": False})
            time.sleep(4)
    try:
        path, dev, c = connect()
    except SystemExit as e:
        print(e.code)
        return
    st = State(dev, c)
    if cmd == "anc":
        write(c[WRITE], CMD_ANC, anc_command(args))
    elif cmd == "game":
        write(c[WRITE], CMD_GAME, [0x01 if args[:1] == ["on"] else 0x02])
    elif cmd != "status":
        raise SystemExit(__doc__)
    st.request()
    st.run_for(1.0)
    emit(st.data)


if __name__ == "__main__":
    main()
