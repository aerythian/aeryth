#!/usr/bin/env bash
# Vide les données CAPTURÉES pour repartir de zéro (démo/test), sans toucher aux
# comptes ni à la config.
#
#   Vidé : usage_events, raw_prompts, prompt_vectors, devices, key_identities
#   Gardé: users (auth), processing_policies (mode), ai_models/ai_providers, api_keys
#
# Usage:
#   ./reset-db.sh          # vide les données capturées (garde comptes + config)
#   ./reset-db.sh --all    # vide AUSSI policies + catalogue (garde juste les users)
#   ./reset-db.sh --nuke    # reset TOTAL, y compris les comptes users
set -euo pipefail
cd "$(dirname "$0")"

PSQL=(docker exec aeryth-postgres-1 psql -U postgres -d hackathon_db)

if ! "${PSQL[@]}" -tAc "SELECT 1" >/dev/null 2>&1; then
  echo "Postgres injoignable (conteneur aeryth-postgres-1 lancé ?). Lance ./start-real.sh d'abord."
  exit 1
fi

CAPTURED="usage_events, raw_prompts, prompt_vectors, devices, key_identities"

case "${1:-}" in
  --nuke)
    echo "RESET TOTAL (comptes users inclus)."
    TABLES="$CAPTURED, processing_policies, api_keys, ai_models, ai_providers, users"
    ;;
  --all)
    echo "Reset données + config (comptes users gardés)."
    TABLES="$CAPTURED, processing_policies, api_keys, ai_models, ai_providers"
    ;;
  "")
    echo "Reset des données capturées (comptes + config gardés)."
    TABLES="$CAPTURED"
    ;;
  *)
    echo "Option inconnue: $1  (utilise: <aucune> | --all | --nuke)"; exit 1
    ;;
esac

"${PSQL[@]}" -c "TRUNCATE $TABLES RESTART IDENTITY CASCADE;" 2>&1 | grep -v "ivfflat\|recall\|HINT\|DETAIL\|NOTICE" || true

echo
echo "État après reset:"
"${PSQL[@]}" -tAc "
  SELECT 'usage_events   '||COUNT(*) FROM usage_events
  UNION ALL SELECT 'raw_prompts    '||COUNT(*) FROM raw_prompts
  UNION ALL SELECT 'prompt_vectors '||COUNT(*) FROM prompt_vectors
  UNION ALL SELECT 'devices        '||COUNT(*) FROM devices
  UNION ALL SELECT 'key_identities '||COUNT(*) FROM key_identities
  UNION ALL SELECT 'users          '||COUNT(*) FROM users
  UNION ALL SELECT 'policies       '||COUNT(*) FROM processing_policies;" | sed 's/^/  /'
echo
echo "OK — repart de zéro."
