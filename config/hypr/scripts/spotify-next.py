#!/usr/bin/env python3
# ArchRice : prochain morceau de la file Spotify (l'appli ne le donne pas au PC via MPRIS),
# pour la notification « Up next » de Quickshell (modules/ii/mediaControls/MediaControls.qml).
# Passe par l'API web de Spotify avec ta propre appli (Client ID, sans secret : PKCE).
#   spotify-next.py setup CLIENT_ID   enregistre le Client ID (~/.config/archrice/spotify.json)
#   spotify-next.py login             connexion au compte, une fois (ouvre le navigateur)
#   spotify-next.py next              {"title", "artist", "art"} du prochain morceau (JSON)
# Jeton : ~/.local/state/archrice/spotify-token.json (lisible par toi seul).
# Redirect URI à déclarer dans l'appli Spotify : http://127.0.0.1:8888/callback
import base64
import hashlib
import http.server
import json
import os
import secrets
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

CONFIG = os.path.expanduser("~/.config/archrice/spotify.json")
TOKEN = os.path.expanduser("~/.local/state/archrice/spotify-token.json")
REDIRECT = "http://127.0.0.1:8888/callback"
SCOPES = "user-read-playback-state user-read-currently-playing"


def write_private(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd = os.open(path + ".tmp", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(data, f)
    os.replace(path + ".tmp", path)


def client_id():
    try:
        return json.load(open(CONFIG, encoding="utf-8"))["client_id"]
    except (OSError, ValueError, KeyError):
        sys.exit("Client ID manquant : spotify-next.py setup CLIENT_ID")


def token_request(fields):
    data = urllib.parse.urlencode(fields).encode()
    req = urllib.request.Request("https://accounts.spotify.com/api/token", data=data,
                                 headers={"Content-Type": "application/x-www-form-urlencoded"})
    with urllib.request.urlopen(req, timeout=10) as r:
        tok = json.load(r)
    tok["expires_at"] = time.time() + tok.get("expires_in", 3600) - 60
    return tok


def cmd_login():
    cid = client_id()
    verifier = secrets.token_urlsafe(64)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
    state = secrets.token_urlsafe(16)
    url = "https://accounts.spotify.com/authorize?" + urllib.parse.urlencode({
        "client_id": cid, "response_type": "code", "redirect_uri": REDIRECT, "scope": SCOPES,
        "code_challenge_method": "S256", "code_challenge": challenge, "state": state})
    result = {}

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            q = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
            if q.get("state", [""])[0] == state:
                result.update(code=q.get("code", [""])[0], error=q.get("error", [""])[0])
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.end_headers()
            ok = bool(result.get("code"))
            self.wfile.write(("<h2>" + ("Spotify connecté, tu peux fermer cet onglet." if ok
                              else "Connexion refusée ou échouée.") + "</h2>").encode())

        def log_message(self, *args):
            pass

    server = http.server.HTTPServer(("127.0.0.1", 8888), Handler)
    server.timeout = 300
    subprocess.Popen(["xdg-open", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print("Autorise l'accès dans le navigateur…")
    deadline = time.time() + 300
    while not result and time.time() < deadline:
        server.handle_request()
    server.server_close()
    if not result.get("code"):
        sys.exit("Connexion Spotify échouée : " + (result.get("error") or "délai dépassé"))
    tok = token_request({"grant_type": "authorization_code", "code": result["code"],
                         "redirect_uri": REDIRECT, "client_id": cid, "code_verifier": verifier})
    write_private(TOKEN, tok)
    print("Spotify connecté.")


def access_token():
    try:
        tok = json.load(open(TOKEN, encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if time.time() >= tok.get("expires_at", 0):
        new = token_request({"grant_type": "refresh_token", "refresh_token": tok["refresh_token"],
                             "client_id": client_id()})
        new.setdefault("refresh_token", tok["refresh_token"])
        write_private(TOKEN, new)
        tok = new
    return tok["access_token"]


def cmd_next():
    try:
        token = access_token()
        if not token:
            return print("{}")
        req = urllib.request.Request("https://api.spotify.com/v1/me/player/queue",
                                     headers={"Authorization": "Bearer " + token})
        with urllib.request.urlopen(req, timeout=8) as r:
            queue = json.load(r).get("queue") or []
    except (urllib.error.URLError, ValueError, KeyError, OSError):
        return print("{}")
    if not queue:
        return print("{}")
    item = queue[0]
    artists = item.get("artists") or item.get("show", {}).get("publisher") or []
    artist = ", ".join(a["name"] for a in artists) if isinstance(artists, list) else str(artists)
    images = (item.get("album") or {}).get("images") or item.get("images") or []
    # pochette ~300 px : nette sur la carte sans être lourde
    art = min(images, key=lambda i: abs((i.get("width") or 300) - 300))["url"] if images else ""
    print(json.dumps({"title": item.get("name", ""), "artist": artist, "art": art}))


def main():
    args = sys.argv[1:]
    if args[:1] == ["setup"] and len(args) == 2:
        write_private(CONFIG, {"client_id": args[1].strip()})
        print("Client ID enregistré.")
    elif args[:1] == ["login"]:
        cmd_login()
    elif args[:1] == ["next"]:
        cmd_next()
    else:
        sys.exit(__doc__ if __doc__ else "usage : setup CLIENT_ID | login | next")


if __name__ == "__main__":
    main()
