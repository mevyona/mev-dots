#!/usr/bin/env python3
# mev-dots : pont entre KDE Connect et l'onglet Téléphone de la barre de gauche (Quickshell).
# Tout reste local : KDE Connect parle au téléphone sur le réseau local, ce script l'interroge
# par D-Bus (busctl), sans dépendance Python.
#
#   phone.py status              état du téléphone (JSON)
#   phone.py threads             dernières conversations (JSON)
#   phone.py thread ID [N]       N derniers messages d'une conversation (JSON)
#   phone.py reply ID TEXTE [FICHIER…]     répondre dans une conversation (images en MMS)
#   phone.py send NUMÉRO TEXTE [FICHIER…]  nouveau SMS / MMS
#   phone.py attachment PART UID           image en taille réelle : {"path": …} (cache KDE Connect)
#   phone.py codes               tâche de fond : code de vérification reçu → copié + notification
#   phone.py contacts            contacts synchronisés (JSON)
#   phone.py recent-images       images récentes de ~/Pictures et ~/Downloads (JSON)
#   phone.py ring                faire sonner le téléphone
#   phone.py refresh             redemander les conversations au téléphone
#   phone.py watch               une ligne « sms », « notifs » ou « status » à chaque changement
#   phone.py notifications       notifications affichées sur le téléphone (JSON)
#   phone.py dismiss ID          effacer une notification du téléphone
#   phone.py notif-reply ID TEXTE  répondre à une notification (messageries qui le permettent)
#   phone.py share FICHIER…      envoyer des fichiers au téléphone (dossier Téléchargements)
#   phone.py setup-commands      commandes du PC lançables depuis le téléphone (KDE Connect → Commandes)
#   phone.py codes               (tâche de fond) aussi : alertes batterie du téléphone (≤ 15 %, 100 %)
import base64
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
NOTIFS = "org.kde.kdeconnect.device.notifications"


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


# --- Codes de vérification (SMS, mails, apps) ------------------------------------------
KEYWORDS = re.compile(r"(code|v[ée]rification|verify|verification|otp|pin|passcode|mot de passe|password|"
                      r"confirm|s[ée]curit[ée]|security|connexion|login|sign[- ]?in|authenti|2fa|"
                      r"identifiant|acc[èe]s|validation|one[- ]time|usage unique)", re.I)
# 4 à 8 chiffres, éventuellement coupés par une espace ou un tiret (« 123 456 », « 123-456 »),
# éventuellement préfixés (« G-123456 ») ; pas collés à d'autres chiffres, lettres, € ou %
CANDIDATE = re.compile(r"(?<![\w€$£,.])(?:[A-Z]{1,3}-)?(\d{3,4}[ -]\d{3,4}|\d{4,8})(?![\w€$£%]|[.,]\d)")

def find_code(text):
    if not text or not KEYWORDS.search(text):
        return None
    best = None
    for m in CANDIDATE.finditer(text):
        code = re.sub(r"[ -]", "", m.group(1))
        if not 4 <= len(code) <= 8:
            continue
        # années et numéros courts de désinscription (« STOP au 36111 ») ne sont pas des codes
        if re.fullmatch(r"(19|20)\d\d", code):
            continue
        if re.search(r"stop\W{0,3}(au|to|=)?\W{0,3}$", text[max(0, m.start() - 12):m.start()], re.I):
            continue
        kw = [k.start() for k in KEYWORDS.finditer(text)]
        dist = min(abs(m.start() - k) for k in kw)
        if best is None or dist < best[0]:
            best = (dist, code)
    return best[1] if best else None


PHOTO_DIR = os.path.expanduser("~/.cache/archrice-phone/photos")
PHOTOS = {}  # clé du numéro → photo du contact, rempli par contacts()


def save_photo(text, keys):
    """Extrait la photo (base64) d'une fiche vCard vers le cache ; renvoie son chemin."""
    m = re.search(r"^PHOTO[^:]*:(.*?)(?=^[A-Z])", text, re.M | re.S)
    if not m or not keys:
        return None
    try:
        data = base64.b64decode(re.sub(r"\s", "", m.group(1)))
    except ValueError:
        return None
    os.makedirs(PHOTO_DIR, exist_ok=True)
    dest = os.path.join(PHOTO_DIR, keys[0] + ".jpg")
    try:
        if not os.path.isfile(dest) or os.path.getsize(dest) != len(data):
            with open(dest, "wb") as f:
                f.write(data)
    except OSError:
        return None
    return dest


def contacts(dev_id):
    names = {}
    for vcf in glob.glob(os.path.expanduser(f"~/.local/share/kpeoplevcard/kdeconnect-{dev_id}/*.vcf")):
        try:
            text = open(vcf, encoding="utf-8", errors="replace").read().replace("\r\n", "\n")
        except OSError:
            continue
        text = re.sub(r"\n[ \t]", "", text)  # lignes repliées de la vCard
        fn = re.search(r"^FN[^:]*:(.*)$", text, re.M)
        if not fn:
            continue
        keys = [k for k in (normalize(t) for t in re.findall(r"^TEL[^:]*:(.*)$", text, re.M)) if k]
        photo = save_photo(text, keys)
        for key in keys:
            names[key] = fn.group(1).strip()
            if photo:
                PHOTOS[key] = photo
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
        "code": find_code(v[1]) if v[4] == 1 else None,
        "addresses": addresses,
        "names": [names.get(normalize(a), a) for a in addresses],
        "photo": PHOTOS.get(normalize(addresses[0])) if len(addresses) == 1 else None,
        # (partID, type MIME, miniature en base64, identifiant)
        "attachments": [{"part": a[0], "mime": a[1], "thumb": a[2], "uid": a[3]} for a in v[9]],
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


def active_conversations(dev_id):
    try:
        return json.loads(call(dev_id, CONV, "activeConversations"))["data"][0]
    except (ValueError, KeyError, IndexError):
        return []


def cmd_threads():
    dev_id, _, reachable = device()
    if not dev_id:
        return out([])
    convs = active_conversations(dev_id)
    # Après une reconnexion du téléphone, KDE Connect repart d'une liste vide :
    # on la redemande au téléphone et on attend qu'elle arrive (8 s au plus)
    if not convs and reachable:
        call(dev_id, CONV, "requestAllConversationThreads")
        deadline = time.monotonic() + 8
        while not convs and time.monotonic() < deadline:
            time.sleep(0.5)
            convs = active_conversations(dev_id)
        time.sleep(0.5)  # laisse arriver le reste de la liste
        convs = active_conversations(dev_id) or convs
    names = contacts(dev_id)
    msgs = fill_thread_names([message(c["data"], names) for c in convs])
    msgs.sort(key=lambda m: -m["date"])
    for m in msgs:
        m["body"] = " ".join(m["body"].split())[:160]
        m["attachments"] = len(m["attachments"])  # pas de miniatures dans la liste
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
    out(merge_sent(thread_id, fill_thread_names(sorted(msgs.values(), key=lambda m: m["date"])[-count:])))


def file_urls(files):
    """Images prêtes pour un MMS : KDE Connect veut des chemins simples (pas « file:// »),
    et les opérateurs limitent un MMS à ~1 Mo : photos réduites à 1920 px en JPEG.
    Les GIF partent tels quels (animation conservée)."""
    out_dir = os.path.expanduser("~/.cache/archrice-phone/outgoing")
    os.makedirs(out_dir, exist_ok=True)
    paths = []
    for f in files:
        src = os.path.abspath(os.path.expanduser(f))
        if not os.path.isfile(src):
            continue
        if src.lower().endswith(".gif") or os.path.getsize(src) < 300_000:
            paths.append(src)
            continue
        dest = os.path.join(out_dir, os.path.splitext(os.path.basename(src))[0] + ".jpg")
        result = subprocess.run(["magick", src, "-auto-orient", "-resize", "1920x1920>", "-strip",
                                 "-quality", "85", dest], capture_output=True, timeout=60)
        paths.append(dest if result.returncode == 0 and os.path.isfile(dest) else src)
    return paths


# Android n'enregistre pas toujours les MMS envoyés par KDE Connect : le téléphone ne les
# renvoie jamais. On garde une trace locale des envois avec images, affichée dans la
# conversation tant que le téléphone ne fournit pas le message lui-même.
SENT_LOG = os.path.expanduser("~/.cache/archrice-phone/sent.json")
SENT_DIR = os.path.expanduser("~/.cache/archrice-phone/sent")


def load_sent():
    try:
        entries = json.load(open(SENT_LOG, encoding="utf-8"))
    except (OSError, ValueError):
        return []
    month_ago = time.time() * 1000 - 30 * 86400_000
    return [e for e in entries if e.get("date", 0) > month_ago]


def log_sent(thread_id, number, text, paths):
    if not paths:
        return  # SMS texte : le téléphone l'enregistre bien
    os.makedirs(SENT_DIR, exist_ok=True)
    now = int(time.time() * 1000)
    files = []
    for i, src in enumerate(paths):
        dest = os.path.join(SENT_DIR, f"{now}-{i}{os.path.splitext(src)[1] or '.jpg'}")
        try:
            with open(src, "rb") as fi, open(dest, "wb") as fo:
                fo.write(fi.read())
        except OSError:
            continue
        files.append({"path": dest, "mime": "image/gif" if dest.lower().endswith(".gif") else "image/jpeg"})
    entries = load_sent()
    entries.append({"thread": thread_id, "key": normalize(number) if number else "",
                    "date": now, "body": text, "files": files})
    os.makedirs(os.path.dirname(SENT_LOG), exist_ok=True)
    with open(SENT_LOG, "w", encoding="utf-8") as f:
        json.dump(entries, f)


# Certains MMS arrivent sans adresse : on retient les noms connus de chaque conversation
THREAD_NAMES = os.path.expanduser("~/.cache/archrice-phone/thread-names.json")


def fill_thread_names(msgs):
    try:
        known = json.load(open(THREAD_NAMES, encoding="utf-8"))
    except (OSError, ValueError):
        known = {}
    changed = False
    for m in msgs:
        key = str(m["thread"])
        if m["addresses"]:
            entry = {"addresses": m["addresses"], "names": m["names"], "photo": m.get("photo")}
            if known.get(key) != entry:
                known[key], changed = entry, True
        elif key in known:
            m.update(known[key])
    if changed:
        os.makedirs(os.path.dirname(THREAD_NAMES), exist_ok=True)
        with open(THREAD_NAMES, "w", encoding="utf-8") as f:
            json.dump(known, f)
    return msgs


def merge_sent(thread_id, msgs):
    """Ajoute les envois locaux de cette conversation que le téléphone n'a pas renvoyés."""
    keys = {normalize(a) for m in msgs for a in m["addresses"]} if msgs and len(msgs[-1]["addresses"]) == 1 else set()
    for e in load_sent():
        if e["thread"] != thread_id and not (e["key"] and e["key"] in keys):
            continue
        if any(m["sent"] and m["attachments"] and abs(m["date"] - e["date"]) < 600_000 for m in msgs):
            continue  # le téléphone l'a finalement fourni
        msgs.append({"thread": thread_id, "body": e["body"], "date": e["date"], "sent": True, "read": True,
                     "code": None, "addresses": [], "names": [], "photo": None, "local": True,
                     "attachments": [{"part": -1, "uid": "", "mime": f["mime"], "thumb": "", "local": f["path"]}
                                     for f in e["files"] if os.path.isfile(f["path"])]})
    msgs.sort(key=lambda m: m["date"])
    return msgs


def cmd_reply(thread_id, text, files):
    dev_id, _, _ = device()
    urls = file_urls(files)
    if dev_id and (text.strip() or urls):
        args = [str(len(urls))]
        for u in urls:
            args += ["s", u]
        run("busctl", "--user", "call", BUS, path(dev_id), CONV, "replyToConversation",
            "xsav", str(thread_id), text, *args)
        log_sent(thread_id, "", text, urls)


def cmd_send(number, text, files):
    dev_id, _, _ = device()
    urls = file_urls(files)
    if dev_id and number.strip() and (text.strip() or urls):
        extra = [arg for u in urls for arg in ("--attachment", u)]
        run("kdeconnect-cli", "-d", dev_id, "--send-sms", text, "--destination", number, *extra, timeout=30)
        log_sent(None, number, text, urls)


def cmd_attachment(part, uid):
    """Image en taille réelle : déjà dans le cache de KDE Connect, sinon demandée au téléphone."""
    dev_id, name, _ = device()
    if not dev_id:
        return out({})
    cached = os.path.expanduser(f"~/.cache/kdeconnect.daemon/{name}/{uid}")
    if os.path.isfile(cached) and os.path.getsize(cached) > 0:
        return out({"path": cached})
    monitor = subprocess.Popen(
        ["busctl", "--user", "--json=short", "monitor",
         "--match", f"type='signal',interface='{CONV}',member='attachmentReceived'"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    time.sleep(0.3)
    call(dev_id, CONV, "requestAttachmentFile", "xs", part, uid)
    fd, buf, deadline, found = monitor.stdout.fileno(), b"", time.monotonic() + 30, None
    while time.monotonic() < deadline and not found:
        ready, _, _ = select.select([fd], [], [], 0.2)
        if not ready:
            continue
        chunk = os.read(fd, 65536)
        if not chunk:
            break
        buf += chunk
        *raw_lines, buf = buf.split(b"\n")
        for line in raw_lines:
            try:
                data = json.loads(line).get("payload", {}).get("data", [])
            except ValueError:
                continue
            if len(data) == 2 and data[1] == uid:
                found = data[0]
    monitor.terminate()
    out({"path": found} if found else {})


def cmd_contacts():
    dev_id, _, _ = device()
    if not dev_id:
        return out([])
    contacts(dev_id)  # remplit PHOTOS
    seen, result = set(), []
    for vcf in glob.glob(os.path.expanduser(f"~/.local/share/kpeoplevcard/kdeconnect-{dev_id}/*.vcf")):
        try:
            text = open(vcf, encoding="utf-8", errors="replace").read()
        except OSError:
            continue
        fn = re.search(r"^FN[^:]*:(.*)$", text, re.M)
        for tel in re.findall(r"^TEL[^:]*:(.*)$", text, re.M):
            tel, key = tel.strip(), normalize(tel)
            if fn and key and key not in seen:
                seen.add(key)
                result.append({"name": fn.group(1).strip(), "number": tel, "key": key,
                               "photo": PHOTOS.get(key)})
    result.sort(key=lambda c: c["name"].lower())
    out(result)


def cmd_recent_images(limit=40):
    roots = [os.path.expanduser(d) for d in ("~/Pictures", "~/Downloads", "~/Images", "~/Téléchargements")]
    files = []
    for root in roots:
        for dirpath, dirnames, filenames in os.walk(root):
            dirnames[:] = [d for d in dirnames if not d.startswith(".")]
            if dirpath.count(os.sep) - root.count(os.sep) > 2:
                dirnames[:] = []
            for f in filenames:
                if f.lower().endswith((".jpg", ".jpeg", ".png", ".gif", ".webp")):
                    full = os.path.join(dirpath, f)
                    try:
                        files.append((os.path.getmtime(full), full))
                    except OSError:
                        pass
    files.sort(reverse=True)
    out([f for _, f in files[:limit]])


def cmd_ring():
    dev_id, _, _ = device()
    if dev_id:
        run("kdeconnect-cli", "-d", dev_id, "--ring")


def cmd_refresh():
    dev_id, _, _ = device()
    if dev_id:
        call(dev_id, CONV, "requestAllConversationThreads")


def cmd_notifications():
    """Notifications du téléphone, les plus récentes d'abord (KDE Connect les numérote dans l'ordre)."""
    dev_id, _, reachable = device()
    if not dev_id or not reachable:
        return out([])
    try:
        ids = json.loads(call(dev_id, NOTIFS, "activeNotifications", plugin="notifications"))["data"][0]
    except (ValueError, KeyError, IndexError):
        return out([])
    items = []
    for nid in ids:
        raw = run("busctl", "--user", "--json=short", "call", BUS, path(dev_id, f"notifications/{nid}"),
                  "org.freedesktop.DBus.Properties", "GetAll", "s", NOTIFS + ".notification")
        try:
            props = {k: v["data"] for k, v in json.loads(raw)["data"][0].items()}
        except (ValueError, KeyError, IndexError):
            continue
        if props.get("silent"):
            continue  # notifications « silencieuses » (en cours, lecteur…) : pas dans la liste
        icon = props.get("iconPath", "") if props.get("hasIcon") else ""
        items.append({
            "id": nid,
            "app": props.get("appName", ""),
            "title": props.get("title", ""),
            "text": props.get("text", "") or props.get("ticker", ""),
            "icon": icon if icon and os.path.exists(icon.replace("file://", "")) else "",
            "dismissable": bool(props.get("dismissable", True)),
            "replyable": bool(props.get("replyId", "")),
        })
    items.sort(key=lambda n: int(n["id"]) if str(n["id"]).isdigit() else 0, reverse=True)
    out(items)


def cmd_dismiss(nid):
    dev_id, _, _ = device()
    if dev_id:
        call(dev_id, NOTIFS + ".notification", "dismiss", plugin=f"notifications/{nid}")


def cmd_notif_reply(nid, text):
    dev_id, _, _ = device()
    if dev_id:
        call(dev_id, NOTIFS + ".notification", "sendReply", "s", text, plugin=f"notifications/{nid}")


def cmd_share(files):
    dev_id, _, _ = device()
    urls = ["file://" + os.path.abspath(f) for f in files if os.path.isfile(f)]
    if dev_id and urls:
        call(dev_id, "org.kde.kdeconnect.device.share", "shareUrls", "as", len(urls), *urls, plugin="share")
        names = ", ".join(os.path.basename(u) for u in urls[:3]) + ("…" if len(urls) > 3 else "")
        run("notify-send", "-a", "Phone", "-i", "smartphone", "Envoyé au téléphone", names)


# Commandes du PC que le téléphone peut lancer (appli KDE Connect → « Exécuter une commande »)
PC_COMMANDS = [
    ("archrice-lock", "Verrouiller le PC", "qs -c ii ipc call lock activate"),
    ("archrice-suspend", "Mettre le PC en veille", "systemctl suspend"),
    ("archrice-playpause", "Musique : lecture / pause", "playerctl -p spotify,%any play-pause"),
    ("archrice-next", "Musique : morceau suivant", "playerctl -p spotify,%any next"),
    ("archrice-mute", "Couper / remettre le son", "$HOME/.config/hypr/scripts/volume.sh mute"),
]


def cmd_setup_commands():
    """Écrit la liste dans la config du module « runcommand » de chaque téléphone jumelé."""
    commands = {key: {"name": name, "command": command} for key, name, command in PC_COMMANDS}
    line = "commands=@ByteArray(" + json.dumps(commands, ensure_ascii=False, separators=(",", ":")) + ")\n"
    base = os.path.expanduser("~/.config/kdeconnect")
    for dev_dir in glob.glob(os.path.join(base, "*/")):
        if not os.path.exists(os.path.join(dev_dir, "config")) or "kdeconnect_" in dev_dir:
            continue
        target = os.path.join(dev_dir, "kdeconnect_runcommand", "config")
        os.makedirs(os.path.dirname(target), exist_ok=True)
        keep = []
        if os.path.exists(target):  # garde les autres réglages du module
            keep = [l for l in open(target, encoding="utf-8") if not l.startswith("commands=") and l.strip() != "[General]"]
        with open(target, "w", encoding="utf-8") as f:
            f.write("[General]\n" + line + "".join(keep))
        print(target)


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
        elif iface == NOTIFS and member in ("notificationPosted", "notificationRemoved",
                                           "notificationUpdated", "allNotificationsRemoved"):
            kind = "notifs"
        elif member in ("refreshed", "reachableChanged", "deviceAdded", "deviceRemoved",
                        "deviceVisibilityChanged", "pairStateChanged"):
            kind = "status"
        else:
            continue
        now = time.monotonic()
        if now - last.get(kind, 0) > (0.4 if kind == "notifs" else 1.5):  # un chargement d'historique envoie des dizaines de signaux
            last[kind] = now
            print(kind, flush=True)


def notify_code(code, source):
    """Copie le code tout de suite, puis notification avec un bouton pour le recopier
    (si autre chose a été copié entre-temps) ; détachée pour ne pas bloquer la surveillance."""
    script = ('printf %s "$1" | wl-copy; '
              'a=$(notify-send -a "Phone" -i smartphone -w -t 120000 '
              '--action=copy="Copier à nouveau" "Code $1 copié" "$2"); '
              '[ "$a" = copy ] && printf %s "$1" | wl-copy')
    subprocess.Popen(["bash", "-c", script, "otp", code, source], start_new_session=True,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def battery_alert(charging, charge, state):
    """Alerte une fois sous 15 % (sans charger) et une fois à 100 % en charge."""
    if charge < 0:
        return  # inconnue (juste après la connexion du téléphone)
    if charge <= 15 and not charging:
        if not state.get("low"):
            state["low"] = True
            run("notify-send", "-a", "Phone", "-i", "battery-caution", "-u", "critical",
                "Batterie du téléphone faible", f"{charge} % : pense à le brancher")
    elif charging or charge > 20:
        state["low"] = False
    if charge >= 100 and charging:
        if not state.get("full"):
            state["full"] = True
            run("notify-send", "-a", "Phone", "-i", "battery-full-charged",
                "Téléphone chargé", "100 % : tu peux le débrancher")
    elif not charging or charge < 95:
        state["full"] = False


def cmd_codes():
    """Surveille les notifications du téléphone (SMS, mails, apps) et propose de copier les codes ;
    alerte aussi quand la batterie du téléphone est faible ou pleine."""
    iface = "org.kde.kdeconnect.device.notifications"
    seen = {}
    battery = {}
    while True:
        monitor = subprocess.Popen(
            ["busctl", "--user", "--json=short", "monitor",
             # seulement les nouvelles notifications : une ancienne mise à jour ne recopie rien
             "--match", f"type='signal',interface='{iface}',member='notificationPosted'",
             "--match", "type='signal',interface='org.kde.kdeconnect.device.battery',member='refreshed'"],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        for line in monitor.stdout:
            try:
                sig = json.loads(line)
                if sig.get("member") == "refreshed":
                    charging, charge = sig["payload"]["data"][:2]
                    battery_alert(bool(charging), int(charge), battery)
                    continue
                notif = sig["path"] + "/" + sig["payload"]["data"][0]
            except (ValueError, KeyError, IndexError, TypeError):
                continue
            fields = {}
            for name in ("appName", "title", "text", "ticker"):
                raw = run("busctl", "--user", "--json=short", "get-property", BUS, notif,
                          iface + ".notification", name)
                try:
                    fields[name] = json.loads(raw)["data"]
                except (ValueError, KeyError):
                    fields[name] = ""
            code = find_code(" ".join(filter(None, (fields["title"], fields["text"]))) or fields["ticker"])
            now = time.monotonic()
            if not code or now - seen.get(code, -1e9) < 300:  # une notification mise à jour = même code
                continue
            seen[code] = now
            notify_code(code, " · ".join(filter(None, (fields["appName"], fields["title"]))))
        monitor.wait()
        time.sleep(5)  # KDE Connect redémarré : on se réabonne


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
        cmd_reply(int(args[1]), args[2], args[3:])
    elif cmd == "send" and len(args) >= 3:
        cmd_send(args[1], args[2], args[3:])
    elif cmd == "attachment" and len(args) >= 3:
        cmd_attachment(int(args[1]), args[2])
    elif cmd == "codes":
        cmd_codes()
    elif cmd == "contacts":
        cmd_contacts()
    elif cmd == "recent-images":
        cmd_recent_images()
    elif cmd == "ring":
        cmd_ring()
    elif cmd == "refresh":
        cmd_refresh()
    elif cmd == "watch":
        cmd_watch()
    elif cmd == "notifications":
        cmd_notifications()
    elif cmd == "setup-commands":
        cmd_setup_commands()
    elif cmd == "dismiss" and len(args) >= 2:
        cmd_dismiss(args[1])
    elif cmd == "notif-reply" and len(args) >= 3:
        cmd_notif_reply(args[1], args[2])
    elif cmd == "share" and len(args) >= 2:
        cmd_share(args[1:])
    else:
        print(__doc__ or "usage : phone.py status|threads|thread|reply|send|ring|refresh|watch", file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main()
