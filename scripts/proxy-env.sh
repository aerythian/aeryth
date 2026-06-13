# Source ce fichier pour router le trafic CLI de ta session via le proxy Aery.
#   source scripts/proxy-env.sh
#
# Effet: les outils qui respectent HTTPS_PROXY (curl, Claude Code, SDK, node, python…)
# passent par le proxy → leurs appels LLM atterrissent en BDD.
#
# Pour arrêter: source scripts/proxy-env.sh --off   (ou ferme le terminal)

if [ "${1:-}" = "--off" ]; then
  unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy NODE_EXTRA_CA_CERTS REQUESTS_CA_BUNDLE
  echo "Proxy OFF pour cette session."
  return 0 2>/dev/null || exit 0
fi

export HTTP_PROXY="http://localhost:8080"
export HTTPS_PROXY="http://localhost:8080"
export http_proxy="http://localhost:8080"
export https_proxy="http://localhost:8080"

# CA du proxy pour les libs qui ne lisent pas le trousseau système (Node, Python requests).
CA_FILE="/tmp/aery-proxy-ca.pem"
curl -sf http://localhost:8081/ca-cert.pem -o "$CA_FILE" 2>/dev/null || true
export NODE_EXTRA_CA_CERTS="$CA_FILE"
export REQUESTS_CA_BUNDLE="$CA_FILE"

# Identifie tes appels dans la BDD (sinon userId null).
# Note: tous les outils ne propagent pas ces headers; le proxy a un fallback.
echo "Proxy ON → http://localhost:8080 (CA: $CA_FILE)"
echo "  Test: curl https://openrouter.ai/api/v1/chat/completions -H \"Authorization: Bearer \$OPENROUTER_API_KEY\" ..."
echo "  Off:  source scripts/proxy-env.sh --off"
