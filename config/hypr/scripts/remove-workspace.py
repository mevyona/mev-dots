#!/usr/bin/env python3
# ArchRice : supprime l'espace actuel (SUPER + -) : ferme ses fenêtres, puis recolle les
# espaces suivants (3 → 2, 4 → 3…). On reste au même numéro, qui montre l'espace d'après.
# Si une fenêtre refuse de se fermer (document non enregistré…), rien n'est décalé :
# les espaces ne sont jamais mélangés.
# Les espaces spéciaux (scratchpad) ne bougent pas.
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
    raise SystemExit  # espace spécial

for c in clients():
    if c["workspace"]["id"] == current:
        dispatch(f'hl.dsp.window.close({{ window = "address:{c["address"]}" }})')

# Attend la fermeture (jusqu'à 3 s)
for _ in range(30):
    if not any(c["workspace"]["id"] == current for c in clients()):
        break
    time.sleep(0.1)
else:
    subprocess.run(["notify-send", "-a", "ArchRice", "Espace non supprimé",
                    "Une fenêtre ne s'est pas fermée : les autres espaces n'ont pas bougé."])
    raise SystemExit

# Du premier espace vers le dernier, pour ne jamais mélanger deux espaces
for c in sorted(clients(), key=lambda c: c["workspace"]["id"]):
    ws = c["workspace"]["id"]
    if ws > current:
        dispatch(f'hl.dsp.window.move({{ workspace = {ws - 1}, window = "address:{c["address"]}", follow = false }})')
dispatch(f"hl.dsp.focus({{ workspace = {current} }})")
