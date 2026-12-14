# Aery

Plateforme de gouvernance et analytics de l'usage IA en entreprise.
Suivi de la consommation LLM (tokens, coût, modèle, CO2), détection Shadow AI,
classification perso/pro — **sans instrumenter les applications** (interception réseau).

Voir [PRD.md](PRD.md) pour le détail produit.

## Architecture

```
client → proxy (MITM, TS) → provider LLM
              └→ backend (NestJS) → Postgres + pgvector
                      ↑ dashboard (frontend Next.js)
```

- **proxy/** (submodule) — forward proxy MITM, intercepte le trafic LLM, modes rgpd/full
- **backend/** (submodule) — API NestJS: ingestion, RAG (pgvector), auth, kill switch RGPD
- **frontend/** (submodule) — dashboard Next.js (ai-observatory)
- Postgres unique (+ extension pgvector pour les embeddings)

## Démarrage rapide (démo)

```bash
git clone --recurse-submodules git@github.com:hackathon-euratech26/aery.git
cd aery
./start.sh --build
```

Lance la stack complète **avec des mocks** (mock-client → proxy → mock-llm) pour voir
le pipeline tourner sans config. Pour capter du **vrai trafic**, voir la section sur la capture réseau.

| Service | URL | Accès |
|---------|-----|-------|
| Proxy | http://localhost:8080 | CA: http://localhost:8081/ca-cert.pem |
| Backend / Swagger | http://localhost:3000/docs | — |
| Frontend (dashboard) | http://localhost:3001 | Next.js |
| pgAdmin | http://localhost:5050 | admin@admin.com / admin (DB pwd: postgres) |
| Postgres | localhost:5432 | postgres / postgres |

---

## Passerelle d’inférence et bacs à sable

La passerelle accepte les clients compatibles OpenAI sur `GET /v1/models` et `POST /v1/chat/completions`. Dans **API Gateway**, créez une route en associant un alias de modèle à un connecteur et à un identifiant de modèle, puis générez une clé d’accès. Chaque route peut imposer une résidence UE et une cible privée, avec une destination de repli. Les modèles compatibles peuvent recevoir des images ou de l’audio encodés en base64. Les réponses SSE sont relayées en direct.

Configurez `TOGETHER_API_KEY`, `COHERE_API_KEY`, `OPENAI_API_KEY` ou `MISTRAL_API_KEY` dans l’environnement privé du backend pour activer les connecteurs hébergés. Pour une instance Ollama ou vLLM, ajoutez un connecteur dans `aeryth-back/.env` en utilisant une adresse accessible depuis le backend.

```dotenv
AERYTH_GATEWAY_CONNECTORS='[{"id":"local-ollama","label":"Local Ollama","baseUrl":"http://ollama:11434/v1","region":"eu","private":true,"streamUsage":true}]'
```

Utilisez la région réelle de votre déploiement. Un connecteur privé peut utiliser HTTP sur un réseau privé. Les connecteurs qui nécessitent une authentification peuvent définir `keyEnv` sur le nom d’une variable privée contenant leur clé. Les jetons, latences et décisions de routage alimentent le journal et les graphiques de la passerelle.

Les bacs à sable utilisent les images Docker `python:3.12-slim` et `node:22-alpine`. Téléchargez-les avant les premiers runs. Générez deux valeurs distinctes avec `openssl rand -hex 32` et placez-les dans le `.env` ignoré à la racine sous `AERYTH_SANDBOX_RUNNER_TOKEN` et `AERYTH_SANDBOX_SECRET_KEY`.

```bash
docker pull python:3.12-slim
docker pull node:22-alpine
docker compose -f docker-compose.yml -f docker-compose.sandboxes.yml up -d --build \
  postgres backend frontend sandbox-gateway sandbox-runner
```

Le moteur Docker doit prendre en charge les réseaux bridge internes en mode `isolated`. Seul le runner de confiance monte le socket Docker. Chaque workload s’exécute dans un conteneur non privilégié avec un système de fichiers racine en lecture seule, des limites de ressources et un délai d’arrêt. Le mode passerelle lui donne un accès limité à l’alias choisi via `AERYTH_GATEWAY_URL`, `AERYTH_GATEWAY_MODEL` et `AERYTH_GATEWAY_TOKEN`. Le mode hors ligne désactive le réseau. Les secrets sont chiffrés en base et injectés au lancement. Les valeurs exactes sont masquées dans les logs.

---

## Capturer le trafic réel du PC (Claude Code, CLI, scripts)

Objectif: router le trafic LLM de ta machine via le proxy → métadonnées (et contenu en
mode full) en base. Fonctionne avec **Claude Code**, curl, SDK, et tout outil qui respecte
`HTTPS_PROXY` (Claude Code supporte les proxys de TLS-inspection nativement).

### 1. Lancer en mode capture réelle (sans mocks)

```bash
./start-real.sh
```

Différence avec `./start.sh`: **ne lance pas les mocks** (sinon `mock-llm` détourne
`api.anthropic.com` vers un faux serveur auto-signé → casse Claude Code), et le proxy
**valide les certs upstream** (pas de faille MITM).

### 2. Installer la CA du proxy (une seule fois)

Le proxy déchiffre le TLS → ton PC doit faire confiance à sa CA, sinon tout casse.

```bash
./scripts/install-ca-macos.sh         # demande ton mot de passe macOS
# pour retirer plus tard:
./scripts/install-ca-macos.sh --remove
```

### 3. Activer le proxy dans ton shell

```bash
source scripts/proxy-env.sh           # exporte HTTPS_PROXY + NODE_EXTRA_CA_CERTS
# pour désactiver:
source scripts/proxy-env.sh --off
```

### 4. Lancer ton outil → trafic capté

```bash
claude                                # Claude Code: ses appels api.anthropic.com sont captés
# ou
curl https://openrouter.ai/api/v1/chat/completions \
  -H "Authorization: Bearer $OPENROUTER_API_KEY" \
  -H "content-type: application/json" \
  -d '{"model":"openrouter/free","messages":[{"role":"user","content":"hello"}]}'
```

Les events arrivent dans la table `usage_events` (tokens, modèle, coût, CO2).

> Note: `claude` lancé dans un terminal configuré est capté. La session Claude Code qui
> a généré ce repo (dans son propre harness) ne l'est pas — il faut un `claude` que **tu**
> lances dans le shell où `proxy-env.sh` est sourcé.

---

## Modes de traitement (RGPD)

| Mode | Ce qui est capté | Stockage |
|------|------------------|----------|
| **rgpd** (défaut) | metadata seulement | `usage_events` |
| **full** | + contenu du prompt | + `raw_prompts` (chiffré AES-256-GCM) + `prompt_vectors` (embedding) |

### Login (DPO/admin) pour piloter les modes

```bash
B=http://localhost:3000/api
curl -s -X POST $B/auth/register -H 'content-type: application/json' \
  -d '{"email":"dpo@corp.com","password":"Password123!"}'
curl -s -X POST $B/auth/login -H 'content-type: application/json' \
  -d '{"email":"dpo@corp.com","password":"Password123!"}' -c /tmp/ck.txt
```

### Passer en full (gate compliance obligatoire — FR12)

```bash
curl -s -X POST $B/analytics/mode -b /tmp/ck.txt -H 'content-type: application/json' \
  -d '{"mode":"full","legalBasis":"securite","dpiaRef":"DPIA-001","cseInformed":true}'
```

### Revenir en rgpd (kill switch — FR13, toujours autorisé)

```bash
curl -s -X POST $B/analytics/mode -b /tmp/ck.txt -H 'content-type: application/json' \
  -d '{"mode":"rgpd"}'
```

Le proxy re-poll le mode toutes les 3s. En rgpd, plus aucun contenu n'est capté ni stocké.

---

## Lire les données

### Métadonnées (dashboard / analytics)

```bash
curl -s http://localhost:3000/api/analytics/summary -b /tmp/ck.txt
```

Ou dans **pgAdmin** (http://localhost:5050), table `usage_events`.

### Prompts en clair (mode full, accès DPO/audit)

En base, les prompts sont **chiffrés** (`raw_prompts.ciphertext`). Pour les lire en clair,
passer par l'API qui déchiffre:

```bash
curl -s "http://localhost:3000/api/content/raw?limit=10" -b /tmp/ck.txt   # liste
curl -s "http://localhost:3000/api/content/raw/<eventRef>" -b /tmp/ck.txt # un prompt
```

---

## Arrêt

```bash
./start-real.sh --down    # mode réel
./start.sh --down         # mode démo (purge aussi les volumes)
```

---

## Cibles supportées

| Cible | Captable ? | Tokens ? |
|-------|------------|----------|
| Claude Code (CLI) | oui | oui (API) |
| curl / SDK / scripts | oui | oui |
| OpenRouter (clés gratuites) | oui | oui |
| ChatGPT / Claude **web** (navigateur) | partiel (Shadow AI) | non (trafic web, pas l'API) |
| Apps desktop natives (ChatGPT/Claude desktop) | souvent bloqué (cert pinning) | — |

---

## Submodules

```bash
git submodule update --remote --merge   # met à jour backend + proxy au dernier commit
```

Après un push dans un submodule, faire pointer aery vers le nouveau commit:

```bash
git add backend proxy && git commit -m "chore: bump submodules" && git push
```
