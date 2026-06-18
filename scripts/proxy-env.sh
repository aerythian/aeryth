# Source ce fichier pour router le trafic LLM de ta session via le proxy Aery
# ET t'identifier sur le dashboard.
#
#   source scripts/proxy-env.sh <ta-clé-aery>
#
# La clé Aery se génère sur le site (workspace → générer une clé d'ingestion).
# Effet: HTTPS_PROXY pointe sur le proxy, et ton IP est liée à ta clé → tout ton
# trafic LLM (Claude desktop, Claude Code, curl, SDK…) remonte attribué à toi.
#
# Arrêter: source scripts/proxy-env.sh --off

if [ "${1:-}" = "--off" ]; then
  unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy NODE_EXTRA_CA_CERTS REQUESTS_CA_BUNDLE
  echo "Proxy OFF pour cette session."
  return 0 2>/dev/null || exit 0
fi

PROXY_URL="${AERY_PROXY_URL:-http://localhost:8080}"
API_URL="${AERY_API_URL:-http://localhost:3000}"
AERY_KEY="${1:-}"

export HTTP_PROXY="$PROXY_URL"
export HTTPS_PROXY="$PROXY_URL"
export http_proxy="$PROXY_URL"
export https_proxy="$PROXY_URL"

# CA du proxy pour les libs qui ne lisent pas le trousseau système (Node, Python requests).
CA_FILE="/tmp/aeryth-proxy-ca.pem"
curl -sf http://localhost:8081/ca-cert.pem -o "$CA_FILE" 2>/dev/null || true
export NODE_EXTRA_CA_CERTS="$CA_FILE"
export REQUESTS_CA_BUNDLE="$CA_FILE"

echo "Proxy ON → $PROXY_URL (CA: $CA_FILE)"

# Identification: lie l'IP de ce poste à ta clé Aery → attribution dans le dashboard.
if [ -n "$AERY_KEY" ]; then
  # Appel hors proxy (sinon il traverserait le MITM). --noproxy *.
  RESP=$(curl -s --noproxy '*' -X POST "$API_URL/api/keys/bind" \
    -H 'Content-Type: application/json' \
    -d "{\"secret\":\"$AERY_KEY\"}" 2>/dev/null)
  if echo "$RESP" | grep -q '"ok":true'; then
    echo "Identifié — ton trafic est lié à ta clé Aery."
  else
    echo "⚠ Identification échouée: ${RESP:-pas de réponse}. Vérifie ta clé."
  fi
else
  echo "⚠ Aucune clé fournie → trafic anonyme (n'apparaîtra pas sur ton board)."
  echo "  Usage: source scripts/proxy-env.sh <ta-clé-aery>"
fi

echo "  Off: source scripts/proxy-env.sh --off"
