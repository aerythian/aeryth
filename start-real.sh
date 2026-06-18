#!/usr/bin/env bash
# Lance Aery en mode CAPTURE RÉELLE (pas de mocks) pour intercepter le vrai trafic LLM du PC.
#
# Différence avec start.sh: ne lance PAS mock-llm/mock-client (qui détourneraient
# api.anthropic.com vers un faux serveur), et le proxy valide les certs upstream.
#
# Prérequis: CA installée (./scripts/install-ca-macos.sh), puis dans ton shell:
#   source scripts/proxy-env.sh
set -euo pipefail
cd "$(dirname "$0")"

if [ "${1:-}" = "--down" ]; then
  docker compose down
  exit 0
fi

# Surtout PAS de `git submodule update` global: il reset chaque submodule sur le commit
# figé par aery et DÉTRUIT le travail local non commité (leçon apprise). On n'initialise
# QUE les submodules réellement absents, puis on synchronise main proprement (ff-only),
# sans jamais écraser un submodule sale ou en avance.
for sub in aeryth-back aeryth-web aeryth-proxy; do
  if [ ! -e "$sub/.git" ]; then
    echo "  → init submodule manquant: $sub"
    git submodule update --init "$sub"
  fi
done

for sub in aeryth-back aeryth-web aeryth-proxy; do
  if [ -n "$(git -C "$sub" status --porcelain 2>/dev/null)" ]; then
    echo "  ⚠️  $sub a des changements non commités → on n'y touche pas (pas de pull)."
    continue
  fi
  # Sur main si possible, fast-forward seulement (jamais de reset destructif).
  git -C "$sub" checkout main 2>/dev/null || true
  git -C "$sub" pull --ff-only origin main 2>/dev/null \
    && echo "  ✓ $sub à jour (main)" \
    || echo "  ⚠️  $sub: pull non fast-forward → laissé tel quel."
done
[ -f aeryth-back/.env ] || { echo "aeryth-back/.env manquant — lance ./start.sh une fois d'abord."; exit 1; }

# Services réels uniquement (proxy, backend, postgres, pgadmin) — PAS les mocks.
docker compose -f docker-compose.yml -f docker-compose.real.yml up -d --build proxy backend postgres pgadmin frontend

# Health check par HTTP (fiable, indépendant des logs/projet docker).
# --noproxy '*' : si HTTPS_PROXY est exporté dans le shell (proxy-env.sh), les checks
# localhost NE doivent PAS traverser le proxy Aery (sinon ils échouent → boucle infinie).
echo "==> attente backend..."
until curl -sf --noproxy '*' -o /dev/null http://localhost:3000/docs; do printf '.'; sleep 2; done
echo " OK"

# Le frontend fait un npm install au boot (~1min) avant que Next.js soit prêt.
echo "==> attente frontend (npm install + next dev)..."
until curl -sf --noproxy '*' -o /dev/null http://localhost:3001/; do printf '.'; sleep 2; done
echo " OK"

cat <<'EOF'

==================== AERY (CAPTURE RÉELLE) ====================
  Proxy ........ http://localhost:8080   (api.anthropic.com → VRAI serveur)
  Backend ...... http://localhost:3000/docs
  Frontend ..... http://localhost:3001
  pgAdmin ...... http://localhost:5050

  1. Installe la CA (une fois):   ./scripts/install-ca-macos.sh
  2. Active le proxy (ton shell): source scripts/proxy-env.sh
  3. Lance ton outil:             claude   (ou curl, scripts...)
     → ses appels LLM atterrissent dans usage_events
===============================================================
EOF
