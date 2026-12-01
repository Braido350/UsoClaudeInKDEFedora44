#!/usr/bin/env python3
"""Consulta o uso da Claude (sessão de 5 h e semana) e imprime uma linha JSON.

Usa o login que o Claude Code guarda em ~/.claude/.credentials.json.
Só lê o token: nunca o renova nem grava, para não deslogar o Claude Code.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime

URL = "https://api.anthropic.com/api/oauth/usage"
CREDS = os.path.join(os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude"), ".credentials.json")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "uso-claude.json")
CACHE_SECONDS = 45  # widgets em vários painéis dividem a mesma consulta
EXPIRED = "Login expirado: abra o Claude Code para renová-lo"

# Estado salvo entre execuções: último resultado bom e espera após um 429.
try:
    with open(CACHE) as f:
        state = json.load(f)
except (OSError, ValueError):
    state = {}
now = time.time()


def save(**changes):
    state.update(changes)
    try:
        with open(CACHE + ".tmp", "w") as f:
            json.dump(state, f)
        os.replace(CACHE + ".tmp", CACHE)
    except OSError:
        pass


def done(error=None):
    result = dict(state.get("last") or {})
    if error:
        result["error"] = error
    print(json.dumps(result))
    sys.exit(0)


def window(data, key):
    w = data.get(key) or {}
    try:
        reset = int(datetime.fromisoformat(w["resets_at"]).timestamp() * 1000)
    except (KeyError, TypeError, ValueError):
        reset = 0
    return {"pct": w.get("utilization"), "reset": reset}


# Depois de um 429, espera mesmo com clique; o limite é dividido com o Claude Code.
if now < state.get("wait_until", 0):
    done()
# Consulta recente? Reaproveita (o clique no widget passa --agora e pula isso).
if "--agora" not in sys.argv and now - state.get("fetched", 0) < CACHE_SECONDS:
    done()

try:
    with open(CREDS) as f:
        oauth = json.load(f)["claudeAiOauth"]
except (OSError, ValueError, KeyError):
    done("Faça login no Claude Code (credenciais não encontradas)")

if not oauth.get("accessToken") or oauth.get("expiresAt", 0) / 1000 < now:
    done(EXPIRED)

request = urllib.request.Request(URL, headers={
    "Authorization": "Bearer " + oauth["accessToken"],
    "anthropic-beta": "oauth-2025-04-20",
    "User-Agent": "uso-claude-plasma/1.0",
})
try:
    with urllib.request.urlopen(request, timeout=15) as response:
        data = json.load(response)
except urllib.error.HTTPError as e:
    if e.code == 429:
        # Espera 2, 4, 8... até 15 min e segue mostrando o último valor bom.
        fails = state.get("fails", 0) + 1
        save(fails=fails, wait_until=now + min(120 * 2 ** (fails - 1), 900))
        done(None if state.get("last") else "Limite de consultas atingido; aguardando")
    done(EXPIRED if e.code == 401 else f"Erro HTTP {e.code}")
except (OSError, ValueError):
    done("Sem conexão com a Anthropic")

save(last={"session": window(data, "five_hour"), "weekly": window(data, "seven_day")},
     fetched=now, fails=0, wait_until=0)
done()
