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

git submodule update --init --recursive
[ -f backend/.env ] || { echo "backend/.env manquant — lance ./start.sh une fois d'abord."; exit 1; }

# Services réels uniquement (proxy, backend, postgres, pgadmin) — PAS les mocks.
docker compose -f docker-compose.yml -f docker-compose.real.yml up -d --build proxy backend postgres pgadmin frontend

echo "==> attente backend..."
until docker compose logs backend 2>&1 | grep -q "running on port"; do sleep 3; done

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
