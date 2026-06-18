#!/usr/bin/env bash
# Test end-to-end Aery: prouve que la chaîne complète fonctionne de A à Z.
#
#   Proxy (MITM TLS) → capture usage/contenu → Backend → Postgres (+ déchiffrement DPO).
#
# Couvre:
#   1. Santé de la stack (proxy, backend, postgres)
#   2. Mode full (kill switch FR13) actif
#   3. Capture API LLM réelle (OpenRouter) → tokens + coût en BDD
#   4. Identification (x-user-id propagé)
#   5. Capture du CONTENU (prompt chiffré) + déchiffrement via endpoint DPO
#   6. Détection Shadow AI (event web)
#   7. Vérification des captures web (Gemini/Perplexity/ChatGPT) déjà en BDD
#
# Prérequis:
#   - stack lancée:        ./start-real.sh
#   - clé OpenRouter:      export OPENROUTER_API_KEY="sk-or-v1-..."  (gratuit sur openrouter.ai/keys)
#   - compte de test créé automatiquement si besoin.
set -uo pipefail

PROXY=http://localhost:8080
ADMIN=http://localhost:8081
BACKEND=http://localhost:3000/api
INGEST_TOKEN="${INGEST_TOKEN:-dev-ingest-token}"
MODEL="${OPENROUTER_MODEL:-openrouter/free}"
EMAIL="${TEST_EMAIL:-e2e@aery.io}"
PASSWORD="${TEST_PASSWORD:-Test1234!}"
CA=/tmp/aeryth-e2e-ca.pem

PASS=0; FAIL=0
ok()   { echo "  ✅ $1"; PASS=$((PASS+1)); }
ko()   { echo "  ❌ $1"; FAIL=$((FAIL+1)); }
hr()   { echo; echo "=== $1 ==="; }

psql_q() { docker exec aeryth-postgres-1 psql -U postgres -d hackathon_db -tAc "$1" 2>/dev/null; }

# ----------------------------------------------------------------------------
hr "0. Prérequis"
if [ -z "${OPENROUTER_API_KEY:-}" ]; then
  echo "  ⚠️  OPENROUTER_API_KEY non défini → les tests d'API LLM réelle seront SKIPPÉS."
  echo "      export OPENROUTER_API_KEY=... pour le test complet (gratuit: openrouter.ai/keys)."
  SKIP_API=1
else
  SKIP_API=0
fi

# ----------------------------------------------------------------------------
hr "1. Santé de la stack"
curl -sf "$ADMIN/health/live" >/dev/null && ok "proxy admin (health/live)" || ko "proxy admin injoignable"
curl -sf "$ADMIN/ca-cert.pem" -o "$CA" && ok "CA récupérée ($CA)" || ko "CA proxy indisponible"
curl -sf "$BACKEND/../docs" >/dev/null && ok "backend (Swagger /docs)" || ko "backend injoignable"
[ "$(psql_q 'SELECT 1')" = "1" ] && ok "postgres répond" || ko "postgres injoignable"

# ----------------------------------------------------------------------------
hr "2. Compte de test (auth)"
# Register (ignore si déjà existant), puis login.
curl -sf -X POST "$BACKEND/auth/register" -H "content-type: application/json" \
  -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\",\"firstName\":\"E2E\",\"lastName\":\"Test\"}" >/dev/null 2>&1 || true
TOKEN=$(curl -sf -X POST "$BACKEND/auth/login" -H "content-type: application/json" \
  -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}" \
  | python3 -c "import sys,json;print(json.load(sys.stdin).get('token',''))" 2>/dev/null)
[ -n "$TOKEN" ] && ok "login OK (JWT obtenu)" || { ko "login échoué"; TOKEN=""; }

# ----------------------------------------------------------------------------
hr "3. Mode de traitement (kill switch FR13)"
# GET mode = token d'ingestion (proxy). POST mode = JWT (DPO/admin).
MODE=$(curl -sf "$BACKEND/analytics/mode" -H "authorization: Bearer $INGEST_TOKEN" | python3 -c "import sys,json;print(json.load(sys.stdin).get('mode',''))" 2>/dev/null)
echo "  mode backend = ${MODE:-?}"
if [ "$MODE" = "full" ]; then
  ok "mode full actif (capture contenu autorisée)"
elif [ -n "$TOKEN" ]; then
  echo "  ⚠️  mode = '$MODE' → passage en full (FR12: legalBasis+dpiaRef+cseInformed)..."
  curl -sf -X POST "$BACKEND/analytics/mode" -H "authorization: Bearer $TOKEN" \
    -H "content-type: application/json" \
    -d '{"mode":"full","legalBasis":"securite","dpiaRef":"DPIA-E2E","cseInformed":true}' >/dev/null \
    && ok "basculé en full" || ko "impossible de basculer en full"
else
  ko "mode non-full et pas de JWT pour basculer"
fi
PMODE=$(curl -sf "$ADMIN/health/live" | python3 -c "import sys,json;print(json.load(sys.stdin).get('mode',''))" 2>/dev/null)
echo "  mode effectif proxy = ${PMODE:-?} (poll backend, ~5s de délai)"

# ----------------------------------------------------------------------------
hr "4. Capture API LLM réelle (OpenRouter via proxy)"
if [ "$SKIP_API" = "1" ]; then
  echo "  ⏭️  skippé (pas de OPENROUTER_API_KEY)"
else
  MARKER="e2e-$(psql_q "SELECT floor(random()*100000)::int")"
  echo "  prompt marqueur: \"$MARKER\""
  BEFORE=$(psql_q "SELECT COUNT(*) FROM usage_events WHERE provider='openrouter'")
  RESP=$(curl -sS -x "$PROXY" --cacert "$CA" \
    https://openrouter.ai/api/v1/chat/completions \
    -H "Authorization: Bearer $OPENROUTER_API_KEY" \
    -H "content-type: application/json" \
    -H "x-user-id: e2e-user" \
    -H "x-app-source: e2e-sh" \
    -d "{\"model\":\"$MODEL\",\"messages\":[{\"role\":\"user\",\"content\":\"$MARKER: réponds juste OK\"}]}" 2>&1)
  echo "$RESP" | grep -qiE '"content"|choices' && ok "réponse LLM reçue (forward OK, fail-open)" || ko "pas de réponse LLM (réseau/clé?)"

  echo "  attente ingestion (fire-and-forget)..."
  sleep 3
  AFTER=$(psql_q "SELECT COUNT(*) FROM usage_events WHERE provider='openrouter'")
  [ "${AFTER:-0}" -gt "${BEFORE:-0}" ] && ok "event metadata stocké (count $BEFORE→$AFTER)" || ko "aucun nouvel event openrouter"

  ROW=$(psql_q "SELECT \"userId\"||'|'||COALESCE(model,'?')||'|'||COALESCE(\"tokensIn\"::text,'?')||'|'||COALESCE(\"tokensOut\"::text,'?')||'|'||\"costUsd\" FROM usage_events WHERE provider='openrouter' ORDER BY \"createdAt\" DESC LIMIT 1")
  echo "  dernier event: userId|model|in|out|cost = $ROW"
  echo "$ROW" | grep -q "e2e-user" && ok "identification: userId='e2e-user' (header propagé)" || ko "userId attendu 'e2e-user'"
  echo "$ROW" | grep -qE "\|[0-9]+\|[0-9]+\|" && ok "tokens parsés (in/out non null)" || ko "tokens non parsés (gzip/format?)"
fi

# ----------------------------------------------------------------------------
hr "5. Capture du CONTENU + déchiffrement (DPO)"
if [ "$SKIP_API" = "1" ]; then
  echo "  ⏭️  skippé (dépend du test 4)"
elif [ -z "$TOKEN" ]; then
  echo "  ⏭️  skippé (pas de JWT)"
else
  REF=$(psql_q "SELECT \"eventRef\" FROM raw_prompts WHERE provider='openrouter' ORDER BY \"createdAt\" DESC LIMIT 1")
  if [ -n "$REF" ]; then
    DEC=$(curl -sf "$BACKEND/content/raw/$REF" -H "authorization: Bearer $TOKEN" \
      | python3 -c "import sys,json;print(json.load(sys.stdin).get('prompt','')[:200])" 2>/dev/null)
    echo "  prompt déchiffré: \"$DEC\""
    echo "$DEC" | grep -q "$MARKER" && ok "contenu chiffré stocké + déchiffré = marqueur" || ko "marqueur absent du contenu déchiffré"
  else
    ko "aucun raw_prompt openrouter (mode full actif?)"
  fi
fi

# ----------------------------------------------------------------------------
hr "6. Détection Shadow AI (simulation event web)"
BEFORE_S=$(psql_q "SELECT COUNT(*) FROM usage_events WHERE \"toolStatus\"='shadow'")
curl -sf -X POST "$BACKEND/analytics/events" -H "authorization: Bearer $INGEST_TOKEN" \
  -H "content-type: application/json" \
  -d '{"userId":"e2e-user","provider":"E2E Tool (web)","toolStatus":"shadow","model":null,"tokensIn":null,"tokensOut":null,"latencyMs":0,"host":"e2e-shadow.example.com","ts":"2026-01-01T00:00:00.000Z"}' >/dev/null \
  && ok "event shadow accepté par le backend" || ko "event shadow rejeté"
sleep 1
AFTER_S=$(psql_q "SELECT COUNT(*) FROM usage_events WHERE \"toolStatus\"='shadow'")
[ "${AFTER_S:-0}" -gt "${BEFORE_S:-0}" ] && ok "event shadow stocké (count $BEFORE_S→$AFTER_S)" || ko "shadow non stocké"

# ----------------------------------------------------------------------------
hr "7. Captures web réelles déjà en BDD (Gemini/Perplexity/ChatGPT…)"
echo "  (résultat de tes tests navigateur précédents)"
for prov in "ChatGPT" "Claude" "Mistral" "Gemini" "Perplexity"; do
  N=$(psql_q "SELECT COUNT(*) FROM raw_prompts WHERE provider LIKE '${prov}%'")
  if [ "${N:-0}" -gt 0 ]; then ok "$prov: $N prompt(s) capté(s)"; else echo "  ⏭️  $prov: 0 (pas testé en web)"; fi
done

# ----------------------------------------------------------------------------
hr "8. Récapitulatif dashboard (summary)"
if [ -n "$TOKEN" ]; then
  curl -sf "$BACKEND/analytics/summary" -H "authorization: Bearer $TOKEN" | python3 -c "
import sys,json
d=json.load(sys.stdin)
print(f\"  events={d.get('eventCount')} users={d.get('activeUsers')} cost=\${d.get('totalCostUsd'):.4f} co2={d.get('totalCo2g'):.1f}g shadowTools={d.get('shadowToolCount')}\")
print('  modèles:', ', '.join(f\"{m['model']}({m['count']})\" for m in d.get('byModel',[])[:5]))
" 2>/dev/null && ok "summary cohérent" || ko "summary illisible"
fi

# ----------------------------------------------------------------------------
hr "RÉSULTAT"
echo "  PASS=$PASS  FAIL=$FAIL"
echo
echo "  Tests WEB manuels (non scriptables — navigateur + proxy):"
echo "    1. source scripts/proxy-env.sh   (route le shell via le proxy)"
echo "    2. configure le proxy navigateur: ./scripts/browser-proxy-macos.sh"
echo "    3. va sur gemini.google.com / perplexity.ai / chatgpt.com, pose 1 question"
echo "    4. relance ce script → section 7 montre les nouvelles captures"
[ "$FAIL" -eq 0 ] && echo && echo "  ✅ TOUT VERT" || { echo; echo "  ⚠️  $FAIL test(s) en échec"; exit 1; }
