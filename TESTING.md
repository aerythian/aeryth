# Guide de test A → Z

Test complet du pipeline Aery: capter le trafic LLM réel du PC (Claude Code, ChatGPT web,
API) → métadonnées + contenu en base, avec les deux modes RGPD.

Prérequis: Docker, macOS, `claude` CLI (optionnel), une clé OpenRouter ou OpenAI (optionnel).

---

## Étape 0 — Lancer la stack en mode capture réelle

```bash
cd aery
./start-real.sh
```

Lance proxy + backend + Postgres(pgvector) + pgAdmin, **sans les mocks** (sinon ils
détournent api.anthropic.com). Attend que le backend soit prêt.

Vérifier:
```bash
curl -s http://localhost:3000/api/analytics/mode -H "Authorization: Bearer dev-ingest-token"
# → {"mode":"rgpd"}
```

---

## Étape 1 — Installer la CA du proxy (UNE seule fois)

Le proxy déchiffre le TLS → le PC doit faire confiance à sa CA.
La CA est **persistante** (`proxy/certs/`), donc à installer une seule fois.

```bash
./scripts/install-ca-macos.sh          # mot de passe macOS demandé
```

Vérifier que la CA installée = celle du proxy (mêmes empreintes):
```bash
curl -sf http://localhost:8081/ca-cert.pem | openssl x509 -noout -fingerprint -sha256
security find-certificate -c "AI-Gov Proxy Root CA" -p /Library/Keychains/System.keychain | openssl x509 -noout -fingerprint -sha256
```

Retirer plus tard: `./scripts/install-ca-macos.sh --remove`

---

## Étape 2 — Créer un compte DPO + se connecter

Sert à piloter les modes et lire les données.

```bash
B=http://localhost:3000/api
curl -s -X POST $B/auth/register -H 'content-type: application/json' \
  -d '{"email":"dpo@corp.com","password":"Password123!"}'
curl -s -X POST $B/auth/login -H 'content-type: application/json' \
  -d '{"email":"dpo@corp.com","password":"Password123!"}' -c /tmp/ck.txt
```

---

## Étape 3 — Test en mode RGPD (métadonnées seulement)

### 3a. Activer le proxy pour ton shell

```bash
source scripts/proxy-env.sh
```

### 3b. Envoyer un prompt réel

CLI (OpenRouter, clé gratuite):
```bash
export OPENROUTER_API_KEY="sk-or-v1-..."
curl https://openrouter.ai/api/v1/chat/completions \
  -H "Authorization: Bearer $OPENROUTER_API_KEY" \
  -H "content-type: application/json" \
  -H "x-user-id: $(whoami)" \
  -d '{"model":"openrouter/free","messages":[{"role":"user","content":"test rgpd"}]}'
```

Ou Claude Code:
```bash
claude    # pose une question; les appels api.anthropic.com sont captés
```

### 3c. Vérifier — métadonnées en base, AUCUN contenu

```bash
curl -s http://localhost:3000/api/analytics/summary -b /tmp/ck.txt
```
→ tokens, coût, modèle. Le contenu n'est PAS stocké (table `raw_prompts` vide).

```bash
docker compose exec postgres psql -U postgres -d hackathon_db -c "SELECT count(*) FROM raw_prompts;"
# → 0
```

---

## Étape 4 — Test en mode FULL (métadonnées + contenu)

### 4a. Basculer en full (gate compliance obligatoire)

```bash
curl -s -X POST $B/analytics/mode -b /tmp/ck.txt -H 'content-type: application/json' \
  -d '{"mode":"full","legalBasis":"securite","dpiaRef":"DPIA-001","cseInformed":true}'
# → {"mode":"full"}
```

Le proxy re-poll le mode toutes les 3s.

### 4b. Renvoyer un prompt (CLI ou Claude Code, comme 3b)

```bash
curl https://openrouter.ai/api/v1/chat/completions \
  -H "Authorization: Bearer $OPENROUTER_API_KEY" -H "content-type: application/json" \
  -H "x-user-id: $(whoami)" \
  -d '{"model":"openrouter/free","messages":[{"role":"user","content":"explique les closures JS"}]}'
```

### 4c. Vérifier — contenu chiffré en base, relisible déchiffré

```bash
# Chiffré au repos (pgAdmin ou SQL):
docker compose exec postgres psql -U postgres -d hackathon_db \
  -c "SELECT \"eventRef\", left(ciphertext,40) FROM raw_prompts ORDER BY \"createdAt\" DESC LIMIT 3;"

# Déchiffré via l'API (accès DPO):
curl -s "http://localhost:3000/api/content/raw?limit=5" -b /tmp/ck.txt
```
→ tu vois le prompt en clair (déchiffré côté backend), jamais en clair en base.

---

## Étape 5 — Test ChatGPT web (Shadow AI + contenu en full)

### 5a. Lancer le Chrome dédié routé via le proxy

```bash
./scripts/browser-proxy-macos.sh
```
Ouvre un Chrome (profil séparé) sur chatgpt.com. Connecte-toi, tape un message.

> Si "Your connection is not private / ERR_CERT_AUTHORITY_INVALID":
> la CA n'est pas/plus trustée. Refaire l'étape 1 (remove + install), fermer le Chrome dédié, relancer.

### 5b. Vérifier

```bash
# Shadow AI détecté (toujours, même en rgpd):
docker compose exec postgres psql -U postgres -d hackathon_db \
  -c "SELECT host, \"toolStatus\", count(*) FROM usage_events WHERE \"toolStatus\"='shadow' GROUP BY 1,2;"

# En mode full: le prompt tapé dans ChatGPT web est capté:
curl -s "http://localhost:3000/api/content/raw?limit=5" -b /tmp/ck.txt
```

---

## Étape 6 — Vérifier le kill switch RGPD (FR13)

```bash
# Repasser en rgpd
curl -s -X POST $B/analytics/mode -b /tmp/ck.txt -H 'content-type: application/json' -d '{"mode":"rgpd"}'

# Renvoyer un prompt (étape 3b)
# → raw_prompts n'augmente plus: la capture de contenu est coupée.
docker compose exec postgres psql -U postgres -d hackathon_db -c "SELECT count(*) FROM raw_prompts;"
```

---

## Inspecter visuellement — pgAdmin

http://localhost:5050 — `admin@admin.com` / `admin` (mot de passe DB: `postgres`).
Tables: `usage_events` (metadata), `raw_prompts` (contenu chiffré), `prompt_vectors` (embeddings).

---

## Arrêt

```bash
./start-real.sh --down
```

La CA reste installée et persistante (`proxy/certs/`) — pas besoin de la réinstaller au prochain lancement.

---

## Récap des cibles

| Cible | Capté ? | Tokens | Contenu (full) |
|-------|---------|--------|----------------|
| Claude Code (CLI) | oui | oui | oui |
| curl / SDK / OpenRouter / API OpenAI | oui | oui | oui |
| ChatGPT / Claude **web** (Chrome dédié) | oui (Shadow AI) | non | oui (best-effort, format interne) |
| Apps desktop natives | souvent bloqué (pinning) | — | — |

---

## Dépannage

| Symptôme | Cause | Fix |
|----------|-------|-----|
| `ERR_CERT_AUTHORITY_INVALID` | CA pas/plus trustée | étape 1 (remove + install), fermer Chrome dédié |
| `self-signed certificate` (logs proxy) | mocks lancés (détournent api.anthropic.com) | utiliser `./start-real.sh` (sans mocks) |
| `ENOTFOUND postgres` | container réseau cassé | `docker compose down && ./start-real.sh` |
| event `userId` null | l'outil n'envoie pas `X-User-Id` | normal pour Claude Code; identification = TODO |
| `raw_prompts` vide en full | mode pas appliqué / pas d'endpoint conversation | vérifier `GET /analytics/mode` = full |
