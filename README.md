# Aery

Plateforme de gouvernance et analytics de l'usage IA en entreprise.
Suivi de la consommation LLM (tokens, coût, modèle, CO2), détection Shadow AI,
classification perso/pro — **sans instrumenter les applications** (interception réseau).

Voir [PRD.md](PRD.md) pour le détail produit.

## Architecture

```
client → proxy (MITM, TS) → provider LLM
              └→ backend (NestJS) → Postgres + pgvector
                      ↑ dashboard (front, à venir)
```

- **proxy/** (submodule) — forward proxy MITM, intercepte le trafic LLM, modes rgpd/full
- **backend/** (submodule) — API NestJS: ingestion, RAG (pgvector), auth, kill switch RGPD
- **front/** — dashboard Next.js (à ajouter)
- Postgres unique (+ extension pgvector pour les embeddings)

## Démarrage rapide

```bash
git clone --recurse-submodules git@github.com:hackathon-euratech26/aery.git
cd aery
./start.sh --build
```

Si déjà cloné sans submodules:

```bash
git submodule update --init --recursive
./start.sh --build
```

Services exposés:

| Service | URL | Accès |
|---------|-----|-------|
| Proxy | http://localhost:8080 | CA: :8081/ca-cert.pem |
| Backend / Swagger | http://localhost:3000/docs | — |
| pgAdmin | http://localhost:5050 | admin@admin.com / admin (DB pwd: postgres) |
| Postgres | localhost:5432 | postgres / postgres |

## Tester avec du trafic réel

```bash
export OPENROUTER_API_KEY="sk-or-v1-..."   # clé gratuite sur openrouter.ai/keys
./test-real-traffic.sh
```

Envoie un vrai prompt via le proxy → tokens en base, + détection Shadow AI.

## Arrêt

```bash
./start.sh --down   # stoppe et purge les volumes
```

## Submodules

Mettre à jour les submodules vers leur dernier commit distant:

```bash
git submodule update --remote --merge
```
