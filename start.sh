#!/usr/bin/env bash
# Lance toute la stack Aery (proxy + backend + Postgres/pgvector + pgAdmin).
# Usage: ./start.sh [--build] [--down]
set -euo pipefail

cd "$(dirname "$0")"

# --down: arrête tout et nettoie les volumes.
if [ "${1:-}" = "--down" ]; then
  docker compose down -v
  echo "Stack arrêtée, volumes supprimés."
  exit 0
fi

echo "==> 1. Submodules (backend, proxy)"
git submodule update --init --recursive

echo "==> 2. .env backend (créé si absent)"
if [ ! -f aeryth-back/.env ]; then
  cat > aeryth-back/.env <<'EOF'
NODE_ENV=development
DB_HOST=postgres
DB_PORT=5432
DB_USER=postgres
DB_PASSWORD=postgres
DB_NAME=hackathon_db
JWT_SECRET=dev-jwt-secret
GOOGLE_AI_API_KEY=dummy-key-for-boot
INGEST_TOKEN=dev-ingest-token
CONTENT_ENCRYPTION_KEY=0000000000000000000000000000000000000000000000000000000000000000
RAW_RETENTION_DAYS=30
EMBEDDING_DIM=768
EOF
  echo "    aeryth-back/.env créé (valeurs de dev — à durcir en prod)."
fi

echo "==> 3. docker compose up"
BUILD_FLAG=""
[ "${1:-}" = "--build" ] && BUILD_FLAG="--build"
docker compose up -d $BUILD_FLAG

echo "==> 4. Attente du backend..."
until docker compose logs backend 2>&1 | grep -q "running on port"; do
  sleep 3
done

cat <<'EOF'

==================== AERY PRÊT ====================
  Proxy (LLM egress) ... http://localhost:8080  (CA: http://localhost:8081/ca-cert.pem)
  Backend API/Swagger .. http://localhost:3000/docs
  Frontend ............. http://localhost:3001
  pgAdmin .............. http://localhost:5050  (admin@admin.com / admin, DB pwd: postgres)
  Postgres ............. localhost:5432  (postgres/postgres, db hackathon_db)

  Test trafic réel:  OPENROUTER_API_KEY=sk-or-... ./test-real-traffic.sh
  Arrêt:             ./start.sh --down
===================================================
EOF
