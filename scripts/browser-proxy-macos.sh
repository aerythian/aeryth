#!/usr/bin/env bash
# Lance un Chrome DÉDIÉ routé via le proxy Aery, pour capter le trafic navigateur
# (chatgpt.com → Shadow AI, claude.ai → Shadow AI, etc.).
#
# Profil séparé: n'affecte PAS ton Chrome habituel. Ferme la fenêtre pour arrêter.
# Prérequis: CA installée (./scripts/install-ca-macos.sh) + stack en mode real (./start-real.sh).
#
# Usage:
#   ./scripts/browser-proxy-macos.sh <ta-clé-aery>
#
# La clé lie l'IP de ce poste à ton membre → le trafic navigateur apparaît attribué
# sur le dashboard (même mécanisme que proxy-env.sh). Sans clé → trafic anonyme
# (capté mais non rattaché à une org → invisible sur le board).
set -euo pipefail

PROXY="127.0.0.1:8080"
PROFILE="/tmp/aery-chrome-profile"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
API_URL="${AERY_API_URL:-http://localhost:3000}"
AERY_KEY="${1:-}"

[ -x "$CHROME" ] || { echo "Chrome introuvable: $CHROME"; exit 1; }

# Identification: lie l'IP de ce poste à ta clé Aery → attribution dans le dashboard.
if [ -n "$AERY_KEY" ]; then
  # Appel hors proxy (sinon il traverserait le MITM). --noproxy *.
  RESP=$(curl -s --noproxy '*' -X POST "$API_URL/api/keys/bind" \
    -H 'Content-Type: application/json' \
    -d "{\"secret\":\"$AERY_KEY\"}" 2>/dev/null)
  if echo "$RESP" | grep -q '"ok":true'; then
    echo "Identifié — ton trafic navigateur est lié à ta clé Aery."
  else
    echo "⚠ Identification échouée: ${RESP:-pas de réponse}. Vérifie ta clé."
  fi
else
  echo "⚠ Aucune clé fournie → trafic navigateur anonyme (n'apparaîtra pas sur ton board)."
  echo "  Usage: ./scripts/browser-proxy-macos.sh <ta-clé-aery>"
fi

mkdir -p "$PROFILE"
echo "Chrome dédié → proxy $PROXY (profil: $PROFILE)"
echo "Ouvre chatgpt.com / claude.ai dedans → détectés en Shadow AI."
echo "Ferme la fenêtre pour arrêter."

"$CHROME" \
  --user-data-dir="$PROFILE" \
  --proxy-server="http://$PROXY" \
  --no-first-run \
  --no-default-browser-check \
  "https://chatgpt.com" &
