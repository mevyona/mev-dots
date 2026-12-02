#!/usr/bin/env bash
# Lance le bot Mevyona s'il est présent
BOT="$HOME/Bot/Mevyona/src/bot.pyw"
[[ -f "$BOT" ]] && exec python "$BOT"
