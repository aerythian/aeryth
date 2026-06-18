#!/usr/bin/env bash
# Installe la CA du proxy Aery comme autorité de confiance sur macOS.
# Requis pour le MITM TLS: sans ça, toutes les apps refusent la connexion via le proxy.
#
# RÉVERSIBLE: ./scripts/install-ca-macos.sh --remove
set -euo pipefail

CA_URL="http://localhost:8081/ca-cert.pem"
CA_FILE="/tmp/aeryth-proxy-ca.pem"
CA_NAME="AI-Gov Proxy Root CA"

if [ "${1:-}" = "--remove" ]; then
  echo "Suppression de la CA '$CA_NAME' du trousseau..."
  sudo security delete-certificate -c "$CA_NAME" /Library/Keychains/System.keychain 2>/dev/null \
    && echo "CA supprimée." || echo "CA non trouvée (déjà supprimée ?)."
  exit 0
fi

echo "==> 1. Récupère la CA depuis le proxy ($CA_URL)"
curl -sf "$CA_URL" -o "$CA_FILE" || { echo "ERREUR: proxy injoignable. Lance la stack: ./start.sh"; exit 1; }

echo "==> 2. Installe la CA dans le trousseau System (sudo requis)"
echo "    macOS va demander ton mot de passe."
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain "$CA_FILE"

echo ""
echo "CA '$CA_NAME' installée et trustée."
echo "Pour la retirer plus tard:  ./scripts/install-ca-macos.sh --remove"
