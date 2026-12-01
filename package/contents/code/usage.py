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


def done(**result):
    try:
        with open(CACHE + ".tmp", "w") as f:
            json.dump(result, f)
        os.replace(CACHE + ".tmp", CACHE)
    except OSError:
        pass
    print(json.dumps(result))
    sys.exit(0)


def window(data, key):
    w = data.get(key) or {}
    try:
        reset = int(datetime.fromisoformat(w["resets_at"]).timestamp() * 1000)
    except (KeyError, TypeError, ValueError):
        reset = 0
    return {"pct": w.get("utilization"), "reset": reset}


# Cache recente? Usa ele (o clique no widget passa --agora e ignora o cache).
if "--agora" not in sys.argv:
    try:
        if time.time() - os.path.getmtime(CACHE) < CACHE_SECONDS:
            with open(CACHE) as f:
                print(f.read())
            sys.exit(0)
    except OSError:
        pass

try:
    with open(CREDS) as f:
        oauth = json.load(f)["claudeAiOauth"]
except (OSError, ValueError, KeyError):
    done(error="Faça login no Claude Code (credenciais não encontradas)")

if not oauth.get("accessToken") or oauth.get("expiresAt", 0) / 1000 < time.time():
    done(error=EXPIRED)

request = urllib.request.Request(URL, headers={
    "Authorization": "Bearer " + oauth["accessToken"],
    "anthropic-beta": "oauth-2025-04-20",
    "User-Agent": "uso-claude-plasma/1.0",
})
try:
    with urllib.request.urlopen(request, timeout=15) as response:
        data = json.load(response)
except urllib.error.HTTPError as e:
    done(error={401: EXPIRED, 429: "Muitas consultas seguidas; tento de novo em 1 min"}.get(e.code, f"Erro HTTP {e.code}"))
except (OSError, ValueError):
    done(error="Sem conexão com a Anthropic")

done(session=window(data, "five_hour"), weekly=window(data, "seven_day"))
