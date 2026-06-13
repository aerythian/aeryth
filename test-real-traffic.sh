#!/usr/bin/env bash
# Test réel: envoie un prompt via le proxy → OpenRouter (modèle gratuit) → tokens en BDD.
# Prouve aussi la détection Shadow AI (claude.ai).
#
# Prérequis:
#   1. export OPENROUTER_API_KEY="sk-or-v1-..."   (clé gratuite sur openrouter.ai)
#   2. la stack tourne: docker compose up --build -d
set -euo pipefail

PROXY=http://localhost:8080
BACKEND=http://localhost:3000/api
INGEST_TOKEN=dev-ingest-token
# Doit être un modèle de CHAT (génération), pas un reranker/embedding.
# Défaut: routeur auto OpenRouter qui choisit un modèle gratuit valide.
# Alternatives: deepseek/deepseek-r1:free, meta-llama/llama-3.3-70b-instruct:free
MODEL="${OPENROUTER_MODEL:-openrouter/free}"

if [ -z "${OPENROUTER_API_KEY:-}" ]; then
  echo "ERREUR: export OPENROUTER_API_KEY=... d'abord (clé gratuite sur openrouter.ai/keys)"
  exit 1
fi

echo "=== 1. Récupère la CA du proxy (pour TLS MITM) ==="
curl -sS http://localhost:8081/ca-cert.pem -o /tmp/proxy-ca.pem
echo "CA → /tmp/proxy-ca.pem"

echo ""
echo "=== 2. Prompt RÉEL via le proxy → OpenRouter ($MODEL) ==="
curl -sS -x "$PROXY" --cacert /tmp/proxy-ca.pem \
  https://openrouter.ai/api/v1/chat/completions \
  -H "Authorization: Bearer $OPENROUTER_API_KEY" \
  -H "content-type: application/json" \
  -H "x-user-id: $(whoami)" \
  -H "x-app-source: cli-sh" \
  -d "{\"model\":\"$MODEL\",\"messages\":[{\"role\":\"user\",\"content\":\"Traduis-moi bonjour en trois langues autre que le français et l'anglais\"}]}" \
  | head -c 400
echo ""

echo ""
echo "=== 3. Simule un usage Shadow AI (claude.ai) ==="
curl -sS -x "$PROXY" --cacert /tmp/proxy-ca.pem -o /dev/null -w "claude.ai status (tunnel): %{http_code}\n" \
  https://claude.ai/ --max-time 8 || echo "(claude.ai injoignable, mais l'event shadow est quand même loggé)"

echo ""
echo "=== 4. Attente ingestion (2s) puis lecture BDD ==="
sleep 2
echo "--- usage_events (API, tokens réels) ---"
docker compose exec -T postgres psql -U postgres -d hackathon_db -c \
  "SELECT \"userId\", provider, model, \"tokensIn\", \"tokensOut\", \"costUsd\", \"toolStatus\" FROM usage_events ORDER BY ts DESC LIMIT 5;"

echo "--- Shadow AI détecté ---"
docker compose exec -T postgres psql -U postgres -d hackathon_db -c \
  "SELECT host, \"toolStatus\", count(*) FROM usage_events WHERE \"toolStatus\"='shadow' GROUP BY host, \"toolStatus\";"

echo ""
echo "=== 5. Summary dashboard ==="
curl -sS "$BACKEND/analytics/mode" -H "Authorization: Bearer $INGEST_TOKEN"; echo
