#!/usr/bin/env python3
# ArchRice : pont entre KDE Connect et l'onglet Téléphone de la barre de gauche (Quickshell).
# Tout reste local : KDE Connect parle au téléphone sur le réseau local, ce script l'interroge
# par D-Bus (busctl), sans dépendance Python.
#
#   phone.py status              état du téléphone (JSON)
#   phone.py threads             dernières conversations (JSON)
#   phone.py thread ID [N]       N derniers messages d'une conversation (JSON)
#   phone.py reply ID TEXTE      répondre dans une conversation
#   phone.py send NUMÉRO TEXTE   nouveau SMS
#   phone.py ring                faire sonner le téléphone
#   phone.py refresh             redemander les conversations au téléphone
#   phone.py watch               une ligne « sms » ou « status » à chaque changement
import glob
import json
import os
import re
import select
import subprocess
import sys
import time

BUS = "org.kde.kdeconnect"
CONV = "org.kde.kdeconnect.device.conversations"


def run(*args, timeout=10):
    try:
        return subprocess.run(args, capture_output=True, text=True, timeout=timeout).stdout
    except (subprocess.TimeoutExpired, FileNotFoundError):
        return ""


def out(data):
    print(json.dumps(data, ensure_ascii=False))


def device():
    """Premier téléphone jumelé joignable, sinon premier jumelé : (id, nom, joignable)."""
    for flag, reachable in (("--list-available", True), ("--list-devices", False)):
        for line in run("kdeconnect-cli", flag, "--id-name-only").splitlines():
            if " " in line:
                dev_id, name = line.split(" ", 1)
                return dev_id, name, reachable
    return None, None, False


def path(dev_id, plugin=""):
    return f"/modules/kdeconnect/devices/{dev_id}" + (f"/{plugin}" if plugin else "")


def prop(dev_id, plugin, iface, name):
    raw = run("busctl", "--user", "--json=short", "get-property", BUS, path(dev_id, plugin), iface, name)
    try:
        return json.loads(raw)["data"]
    except (ValueError, KeyError):
        return None


def call(dev_id, iface, method, signature="", *args, plugin=""):
    return run("busctl", "--user", "--json=short", "call", BUS, path(dev_id, plugin), iface, method,
               *([signature, *map(str, args)] if signature else []))


# --- Contacts : numéros -> noms, depuis les fiches synchronisées par KDE Connect ---------
def normalize(number):
    digits = re.sub(r"\D", "", number or "")
    return digits[-9:] if len(digits) >= 9 else digits


def contacts(dev_id):
    names = {}
    for vcf in glob.glob(os.path.expanduser(f"~/.local/share/kpeoplevcard/kdeconnect-{dev_id}/*.vcf")):
        try:
            text = open(vcf, encoding="utf-8", errors="replace").read()
        except OSError:
            continue
        fn = re.search(r"^FN[^:]*:(.*)$", text, re.M)
        if not fn:
            continue
        for tel in re.findall(r"^TEL[^:]*:(.*)$", text, re.M):
            key = normalize(tel)
            if key:
                names[key] = fn.group(1).strip()
    return names


def message(v, names):
    # (event, body, addresses, date, type, read, threadID, uID, subID, attachments)
    addresses = [a[0] if isinstance(a, list) else a for a in v[2]]
    return {
        "thread": v[6],
        "body": v[1],
        "date": v[3],
        "sent": v[4] == 2,  # 1 = reçu, 2 = envoyé
        "read": bool(v[5]),
        "addresses": addresses,
        "names": [names.get(normalize(a), a) for a in addresses],
        "attachments": len(v[9]),
    }


# --- Commandes ----------------------------------------------------------------------------
def cmd_status():
    dev_id, name, reachable = device()
    if not dev_id:
        return out({"available": False})
    status = {"available": True, "id": dev_id, "name": name, "reachable": reachable}
    if reachable:
        status.update(
            battery=prop(dev_id, "battery", "org.kde.kdeconnect.device.battery", "charge"),
            charging=prop(dev_id, "battery", "org.kde.kdeconnect.device.battery", "isCharging"),
            network=prop(dev_id, "connectivity_report",
                         "org.kde.kdeconnect.device.connectivity_report", "cellularNetworkType"),
            signal=prop(dev_id, "connectivity_report",
                        "org.kde.kdeconnect.device.connectivity_report", "cellularNetworkStrength"),
        )
    out(status)


def cmd_threads():
    dev_id, _, _ = device()
    if not dev_id:
        return out([])
    try:
        convs = json.loads(call(dev_id, CONV, "activeConversations"))["data"][0]
    except (ValueError, KeyError, IndexError):
        return out([])
    names = contacts(dev_id)
    msgs = [message(c["data"], names) for c in convs]
    msgs.sort(key=lambda m: -m["date"])
    for m in msgs:
        m["body"] = " ".join(m["body"].split())[:160]
    out(msgs[:80])


def cmd_thread(thread_id, count=40):
    dev_id, _, _ = device()
    if not dev_id:
        return out([])
    names = contacts(dev_id)
    monitor = subprocess.Popen(
        ["busctl", "--user", "--json=short", "monitor",
         "--match", f"type='signal',interface='{CONV}',path='{path(dev_id)}'"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    time.sleep(0.3)
    call(dev_id, CONV, "requestConversation", "xii", thread_id, 0, count)
    msgs, deadline = {}, time.monotonic() + 6
    fd, buf, last_msg = monitor.stdout.fileno(), b"", 0.0
    while time.monotonic() < deadline:
        ready, _, _ = select.select([fd], [], [], 0.1)
        if not ready:
            # Depuis le cache, KDE Connect envoie tout d'un coup sans « conversationLoaded »
            if msgs and time.monotonic() - last_msg > 1.5:
                break
            continue
        chunk = os.read(fd, 65536)
        if not chunk:
            break
        buf += chunk
        *raw_lines, buf = buf.split(b"\n")
        lines = [l.decode("utf-8", "replace") for l in raw_lines]
        done = False
        for line in lines:
            try:
                sig = json.loads(line)
            except ValueError:
                continue
            data = sig.get("payload", {}).get("data", [])
            if sig.get("member") == "conversationUpdated" and data:
                v = data[0]["data"]
                if v[6] == thread_id:
                    msgs[(v[3], v[7])] = message(v, names)
                    last_msg = time.monotonic()
            elif sig.get("member") == "conversationLoaded" and data and data[0] == thread_id:
                done = True
        if done:
            break
    monitor.terminate()
    out(sorted(msgs.values(), key=lambda m: m["date"])[-count:])


def cmd_reply(thread_id, text):
    dev_id, _, _ = device()
    if dev_id and text.strip():
        call(dev_id, CONV, "replyToConversation", "xsav", thread_id, text, 0)


def cmd_send(number, text):
    dev_id, _, _ = device()
    if dev_id and number.strip() and text.strip():
        run("kdeconnect-cli", "-d", dev_id, "--send-sms", text, "--destination", number)


def cmd_ring():
    dev_id, _, _ = device()
    if dev_id:
        run("kdeconnect-cli", "-d", dev_id, "--ring")


def cmd_refresh():
    dev_id, _, _ = device()
    if dev_id:
        call(dev_id, CONV, "requestAllConversationThreads")


def cmd_watch():
    """Signale les changements : nouveaux SMS, batterie, réseau, connexion du téléphone."""
    monitor = subprocess.Popen(
        ["busctl", "--user", "--json=short", "monitor", BUS],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    last = {}
    for line in monitor.stdout:
        try:
            sig = json.loads(line)
        except ValueError:
            continue
        if sig.get("type") != "signal":
            continue
        member, iface = sig.get("member", ""), sig.get("interface", "")
        if iface == CONV and member in ("conversationCreated", "conversationUpdated", "conversationRemoved"):
            kind = "sms"
        elif member in ("refreshed", "reachableChanged", "deviceAdded", "deviceRemoved",
                        "deviceVisibilityChanged", "pairStateChanged"):
            kind = "status"
        else:
            continue
        now = time.monotonic()
        if now - last.get(kind, 0) > 1.5:  # un chargement d'historique envoie des dizaines de signaux
            last[kind] = now
            print(kind, flush=True)


def main():
    args = sys.argv[1:]
    cmd = args[0] if args else ""
    if cmd == "status":
        cmd_status()
    elif cmd == "threads":
        cmd_threads()
    elif cmd == "thread" and len(args) >= 2:
        cmd_thread(int(args[1]), int(args[2]) if len(args) > 2 else 40)
    elif cmd == "reply" and len(args) >= 3:
        cmd_reply(int(args[1]), args[2])
    elif cmd == "send" and len(args) >= 3:
        cmd_send(args[1], args[2])
    elif cmd == "ring":
        cmd_ring()
    elif cmd == "refresh":
        cmd_refresh()
    elif cmd == "watch":
        cmd_watch()
    else:
        print(__doc__ or "usage : phone.py status|threads|thread|reply|send|ring|refresh|watch", file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main()
