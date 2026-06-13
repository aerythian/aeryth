#!/usr/bin/env bash
# Lance un Chrome DÉDIÉ routé via le proxy Aery, pour capter le trafic navigateur
# (chatgpt.com → Shadow AI, claude.ai → Shadow AI, etc.).
#
# Profil séparé: n'affecte PAS ton Chrome habituel. Ferme la fenêtre pour arrêter.
# Prérequis: CA installée (./scripts/install-ca-macos.sh) + stack en mode real (./start-real.sh).
set -euo pipefail

PROXY="127.0.0.1:8080"
PROFILE="/tmp/aery-chrome-profile"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

[ -x "$CHROME" ] || { echo "Chrome introuvable: $CHROME"; exit 1; }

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
