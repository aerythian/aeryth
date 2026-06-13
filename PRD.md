# PRD — Enterprise AI Governance & Analytics Platform

**Status:** Target | **Owner:** Hackathon team | **Date:** 2026-06-13 | **Version:** 3.5

---

## 0) TL;DR

Plateforme de **gouvernance et analytics de l'usage IA** des employés d'une entreprise. Trois piliers:

1. **Analytics de consommation** — suivi tokens / coût / modèle / provider, sans instrumenter les apps. Un **forward proxy réseau (Docker)** intercepte le trafic egress LLM, extrait les métadonnées, persiste en BDD. Dashboard Next.js connecté au backend par API.
2. **Shadow AI detection** — découvrir quelles IA les employés utilisent réellement (outils non approuvés, SaaS IA, extensions), même hors du périmètre officiel.
3. **Classification perso/pro (RAG)** — un pipeline RAG analyse les usages pour distinguer usage **professionnel** vs **personnel**, et **re-router** si besoin (ex: bloquer/rediriger un usage perso hors du compte entreprise).

**Tension centrale (traitée en §6 RGPD):** les piliers 1-2 sont metadata-only et défendables. Le pilier 3 (classification perso/pro) **nécessite d'analyser le contenu des prompts** → bascule juridique majeure. Ce PRD documente quand c'est licite et sous quelles conditions strictes.

**Modèle GTM (cf. §3bis):** deux produits selon le déploiement du proxy — **Self-serve** (freemium PLG, install manuelle par machine, ICP-1/2) et **Entreprise** (un seul proxy posé derrière le VPN couvre tout le parc ; le GPO ne pousse que le certificat CA, ICP-3). Le free montre la conso, le payant débloque l'optimisation et la gouvernance. Unité de ressources : **compte → workspace → clé d'ingestion** (modèle GCP).

---

## 0bis) État d'implémentation (au 2026-06-13)

Repo: **monorepo `aery`** (`backend` + `proxy` en git submodules). Lancement: `./start.sh --build`.

| Composant | État | Détail |
|-----------|------|--------|
| Proxy MITM (TS) | ✅ fonctionnel | interception egress, parsing usage JSON+SSE, fail-open, cert-per-host |
| Multi-provider | ✅ | Anthropic, OpenAI, Google, Azure, **OpenRouter** (test gratuit) |
| Shadow AI detection | ✅ | claude.ai/chatgpt/… → event `shadow`, inventaire |
| Ingestion → Postgres | ✅ | `usage_events` (tokens, coût, CO2 calculés backend) |
| Modes rgpd/full | ✅ testé | défaut rgpd; full = contenu capturé |
| Kill switch (FR13) | ✅ testé | toggle backend, proxy re-poll < 3s, capture coupée |
| Gate compliance (FR12) | ✅ testé | full exige legalBasis+dpiaRef+cseInformed |
| Embedding → pgvector | ✅ | `prompt_vectors`, `vector(768)`, ivfflat |
| Prompt brut chiffré | ✅ testé | `raw_prompts`, AES-256-GCM, leak clear-text = 0 |
| Classification perso/pro | 🟡 MVP | heuristique mots-clés; RAG complet (LLM-judge) en évolution |
| Re-routing (FR11) | 🟡 partiel | verdict produit; actions warn/block à câbler |
| Dashboard Next.js | ⬜ à faire | consommera `/api/analytics/summary` |
| pgAdmin | ✅ | inspection DB (`:5050`) |

Vérifié bout-en-bout avec du vrai trafic (OpenRouter via le proxy → tokens en base + Shadow AI détecté).

---

## 1) Problem

Les entreprises adoptant l'IA font face à 3 angles morts:
- **Coût:** aucune visibilité unifiée sur la consommation LLM (chaque provider a son dashboard isolé).
- **Shadow AI:** les employés utilisent des dizaines d'outils IA non approuvés (ChatGPT perso, extensions navigateur, SaaS tiers) → risque de fuite de données, non-conformité, dépenses cachées.
- **Mélange perso/pro:** sur des outils entreprise, les employés mêlent usage pro et perso → questions de coût, de conformité, et de finalité du compte entreprise.

- **Who:** DSI / CISO, Finance, Security/Network, DPO (Data Protection Officer), team leads
- **Why now:** explosion IA entreprise 2025-2026; gouvernance devient obligatoire (AI Act, audits sécurité); Shadow AI = surface d'attaque #1
- **Pourquoi proxy réseau vs SDK:** déploiement instantané, capture exhaustive incluant le Shadow AI (que le SDK rate par définition)

---

## 2) Goals / Non-Goals

**Goals**
- Capturer 100% du trafic LLM egress sans instrumentation (proxy réseau)
- Analytics unifiés: tokens, coût, modèle, provider, app source, utilisateur, équipe
- **Shadow AI:** inventorier les outils IA utilisés (approuvés + non approuvés), scorer le risque
- **RAG perso/pro:** classifier les usages, re-router les usages perso (sous cadre légal strict)
- Dashboard temps réel + alertes budget + export chargeback
- Déploiement containerisé Docker

**Non-goals**
- Pas de surveillance RH / évaluation de performance individuelle (interdit par finalité — voir §6)
- Pas de modération/censure du contenu en v1 (re-routing technique oui, jugement de valeur non)
- Pas de stockage du contenu brut des prompts par défaut (voir modes de traitement §5)
- Pas de modèles on-premise en v1

---

## 3) Users, JTBD

| User/Role | Job to be done | Success |
|-----------|----------------|---------|
| DSI / CISO | Gouverner l'usage IA, réduire la surface de risque | Inventaire complet, Shadow AI sous contrôle |
| Finance | Imputer coûts par département (chargeback) | Export automatisé par centre de coûts |
| Security / Network | Voir le trafic IA egress, détecter exfiltration | Vue par provider/destination + alertes DLP |
| DPO | Garantir conformité RGPD du dispositif lui-même | DPIA, registre, finalités tracées, droits respectés |
| Team Lead | Optimiser conso/modèle de ses apps | Vue par app/modèle, coût/latence |
| Employé | Connaître sa conso, comprendre les règles | Vue self-service + transparence sur ce qui est analysé |

---

## 3bis) Go-to-market, ICP & modèle workspace

> Détails complets : [ICP.md](ICP.md), [BUSINESS_MODEL.md](BUSINESS_MODEL.md), [WORKSPACE_CONCEPT.md](WORKSPACE_CONCEPT.md).

### Deux produits, une frontière technique

Aery se décline en **deux produits** qui répondent au même besoin à deux échelles. Ce qui les sépare n'est pas marketing mais **technique** : le proxy s'installe après la sortie réseau (egress), donc son mode de déploiement dépend de l'infra de l'organisation.

| | Produit 1 — Self-serve | Produit 2 — Entreprise |
|---|------------------------|------------------------|
| **Déploiement** | Proxy installé **manuellement, par machine** | **Un seul proxy** posé derrière le VPN ; le trafic du parc y passe automatiquement (le GPO ne pousse que le certificat CA) |
| **Scale** | Casse vite (N machines = N setups) | Des centaines de postes en une policy |
| **Périmètre vu** | Ses propres usages | L'org entière, par user/équipe |
| **Valeur** | Visibilité conso | Visibilité **+ optimisation + Shadow AI + compliance** |
| **Charnière** | ≤ 25 users (install manuelle tient) | **> 25 users** : les installs manuelles ne scalent plus → Business (1 proxy derrière le VPN couvre tout) |

> **Moat de déploiement :** une organisation qui veut couvrir tout son parc ne peut pas refaire l'install poste par poste → elle pose **un seul proxy derrière son VPN** = produit Entreprise payant. Le free ne scale pas *par construction* (une install par machine).

> **Règle de transition (pas de trou 25-100) :** on bascule self-serve → Business **dès > 25 users**, car c'est là que le setup manuel craque — indépendamment du nombre total d'employés. Business démarre bas (390 €, 50 sièges inclus) et grandit au siège.

### Les 3 ICP

| ICP | Produit | Profil | JTBD | Acheteur = user ? |
|-----|---------|--------|------|-------------------|
| **ICP-1 · Dev curieux** | Self-serve (Free) | Dev solo / freelance IA | "Combien je dépense, sur quels modèles ?" | Oui |
| **ICP-2 · Petite équipe tech** | Self-serve (Starter) | Lead dev / CTO ≤ ~25 pers | "Voir + optimiser la conso de l'équipe" | Oui (le lead) |
| **ICP-3 · L'entreprise** | Entreprise | DSI / CISO / Finance / DPO, >25 users (sweet spot ≥ ~100) | "Gouverner + optimiser + sécuriser + se conformer sur tout le parc" | Non (acheteur ≠ users) |

### Modèle freemium — la règle : le free montre, le payant optimise

| Palier | Prix | Users | Tokens/mois | Historisation | Débloque |
|--------|------|-------|-------------|---------------|----------|
| **Free** | 0 € | 1 | ≤ 10 M | 7 j | Visibilité seule (conso/coût/CO2) |
| **Starter** | 49 €/mois | ≤ 25 | 100 M | 30 j | + **optimisation** · alertes · export |
| **Business** | 390 €/mois + 5 €/siège | >25 | 1 Md+ | 13 mois | + 1 proxy couvre tout le parc · Shadow AI actif · attribution équipe · chargeback |
| **Enterprise** | sur devis | illimité | négocié | 13 mois+ | + Console DPO/compliance (RAG perso/pro, re-routing, DPIA, kill-switch, cloison DPO) |

4 leviers de limite free→payant : **utilisateurs · tokens · historisation · fonctionnalités (l'optimisation est payante).**

### Modèle workspace (hiérarchie type GCP)

```
COMPTE (org)         ← facturation + quota (le palier s'applique ICI)   ≈ GCP Organization
  └─ WORKSPACE       ← projet isolé (app / env / client / équipe)        ≈ GCP Project
       └─ CLÉ        ← URL d'ingestion dédiée + clé par membre/machine   ≈ Service account
```

- **Quota porté par le compte (org)**, pas par le workspace → pas de contournement en multipliant les workspaces.
- **Clé d'ingestion par membre/machine** + URL dédiée → attribution fine de qui consomme quoi ; clés révocables/rotables.
- **Self-serve :** clé copiée à la main dans la config proxy de chaque machine. **Entreprise :** un seul proxy derrière le VPN ; le CA est poussé aux postes par GPO.
- Cohérence FR3 : la résolution `clé → membre` fournit le `user_id` (remplace/complète le header `X-User-Id`).

---

## 3ter) Spec d'implémentation — Org / Workspace / Clé (pour le dev)

> Spec concrète à implémenter. Hiérarchie : **Account (org)** → **Workspace** → **Ingestion key**. Tables : §8. Concept détaillé : [WORKSPACE_CONCEPT.md](WORKSPACE_CONCEPT.md).

### 3ter.1 Entités & invariants

| Entité | Porte | Invariants (à enforcer en code) |
|--------|-------|---------------------------------|
| **`accounts`** (org) | `plan`, quotas (`quota_tokens_month`, `quota_users`, `retention_days`), billing | Unité de facturation. **Le quota s'applique ICI**, jamais au workspace. Le `plan` détermine les valeurs de quota (table de mapping §3ter.5). |
| **`workspaces`** | nom, `account_id` (FK) | Isolation logique. **Tout `event` appartient à exactement 1 workspace.** Les données ne fuient jamais entre workspaces (toute requête analytics filtre par `workspace_id` ∈ workspaces du compte). |
| **`members`** | email, `role` (RBAC), `account_id` (FK) | Un membre appartient à 1 compte. Rôles : `owner|admin|member|dpo`. |
| **`ingestion_keys`** | `secret_hash`, `workspace_id` (FK), `member_id` (FK nullable), `label`, `revoked_at` | **1 clé = 1 URL d'ingestion dédiée.** Distribuée par membre/machine. Révocable seule (n'affecte rien d'autre). Le secret n'est **jamais** stocké en clair (hash only). |

**Règle de quota anti-contournement (dure) :** un compte Free qui crée 3 workspaces partage **le même** quota compte (10 M tokens, 1 user). Multiplier les workspaces ne contourne rien. Le comptage `quota_users` = `COUNT(DISTINCT member_id)` ayant émis sur **tout** le compte, pas par workspace.

### 3ter.2 Résolution clé → attribution (le chemin chaud)

À chaque event ingéré, le backend résout l'identité depuis la clé. Algorithme :

```
POST https://ingest.<host>/w/<workspace_id>/<key_id>   (Authorization: Bearer <secret>)
  1. lookup ingestion_keys WHERE id=<key_id> AND workspace_id=<workspace_id>
  2. si introuvable OU revoked_at IS NOT NULL          → 401, drop (fail-open côté proxy)
  3. verify hash(secret) == secret_hash               → sinon 401
  4. résoudre: account_id = workspace.account_id
               user_id    = ingestion_keys.member_id   (peut être NULL → event non attribué nominativement)
  5. enforcement quota (§3ter.4) sur account_id
  6. insert events { org_id=account_id, workspace_id, user_id, ... }
```

> Ceci **remplace/complète le header `X-User-Id` du FR3** : l'attribution vient de la clé, pas d'un header que le client peut falsifier. En entreprise, le proxy unique derrière le VPN résout en plus l'identité du poste (AD) → renseigne `user_id` même sans clé par-personne.

### 3ter.3 API REST (console self-serve)

| Méthode | Endpoint | Effet |
|---------|----------|-------|
| `POST` | `/api/accounts` | crée le compte (à l'inscription), `plan=free` par défaut |
| `POST` | `/api/workspaces` | crée un workspace dans le compte courant |
| `GET` | `/api/workspaces` | liste les workspaces du compte (filtré par `account_id` du JWT) |
| `POST` | `/api/workspaces/:id/keys` | génère une clé → **réponse contient le secret EN CLAIR une seule fois** + l'URL d'ingestion dédiée + un snippet de config proxy prêt à coller |
| `DELETE` | `/api/keys/:id` | révoque (`revoked_at = now()`) — la clé cesse d'être acceptée < délai de cache |
| `GET` | `/api/workspaces/:id/analytics/summary` | KPIs du workspace (cf. §7bis), scoping strict `workspace_id` |

**Génération de clé :** `secret = random(32 bytes)`, stocker `secret_hash = hash(secret)`, renvoyer `secret` au client **une seule fois**. Le client ne pourra plus le récupérer (re-génération = nouvelle clé).

### 3ter.4 Enforcement du quota (porté par `accounts`)

Vérifié à l'ingestion, sur `account_id` :

| Quota | Check | Dépassement |
|-------|-------|-------------|
| `quota_users` | `COUNT(DISTINCT member_id)` émetteurs sur le compte | refuser d'attribuer un nouveau user (event ingéré en `user_id=NULL` ou rejeté selon policy) ; bannière "limite users → upgrade" |
| `quota_tokens_month` | `SUM(tokens_in+tokens_out)` mois courant sur le compte | continuer d'ingérer mais marquer `over_quota` ; throttle/upsell — **ne jamais bloquer le trafic LLM** (fail-open) |
| `retention_days` | purge des `events` plus vieux que `retention_days` du plan | job de purge périodique par compte |

> Principe : un dépassement de quota **n'interrompt jamais le forward LLM** (FR proxy fail-open). Il dégrade l'ingestion/rétention et déclenche l'upsell.

### 3ter.5 Mapping plan → quota (à seeder)

| `plan` | `quota_users` | `quota_tokens_month` | `retention_days` | features débloquées |
|--------|---------------|----------------------|------------------|---------------------|
| `free` | 1 | 10 000 000 | 7 | visibilité seule |
| `starter` | 25 | 100 000 000 | 30 | + optimisation, alertes, export |
| `business` | NULL (siège) | 1 000 000 000 | 390 | + Shadow AI actif, attribution équipe, chargeback |
| `enterprise` | NULL | NULL (négocié) | 395+ | + console DPO/compliance (RAG perso/pro, re-routing, kill-switch) |

> Les features par palier sont un **gate applicatif** : ex. les endpoints d'optimisation/Shadow AI renvoient `403 plan_required` si `account.plan` est en-dessous. Garde-fou produit, pas juste de l'UI.

### 3ter.6 Onboarding self-serve (séquence d'API)

```
1. signup           → POST /api/accounts                    (account créé, plan=free)
2. créer projet     → POST /api/workspaces                  (workspace_id)
3. générer clé      → POST /api/workspaces/:id/keys          (secret EN CLAIR + URL + snippet proxy)
4. installer proxy  → l'utilisateur colle le snippet sur sa machine
5. trafic LLM       → proxy POST events vers l'URL dédiée    (attribués au member via la clé)
6. board            → GET /api/workspaces/:id/analytics/summary  (remontée < 5s)
7. collègue         → nouvelle clé, même workspace → refaire l'install sur sa machine
```

> Atteindre `quota_users`/`quota_tokens_month` du compte = upsell Starter, puis — pour couvrir tout un parc sans réinstaller poste par poste — Business/Enterprise (un seul proxy derrière le VPN).

---

## 4) System Architecture

```
┌────────────────────────────────────────────────────────────────────┐
│                  ENTREPRISE — RÉSEAU INTERNE                       │
│  ┌────────┐  ┌────────┐  ┌──────────────┐  ┌─────────────────┐     │
│  │ App A  │  │ App B  │  │ Navigateur   │  │ Outil SaaS IA   │     │
│  │        │  │        │  │ (ChatGPT web)│  │ non approuvé    │     │
│  └───┬────┘  └───┬────┘  └──────┬───────┘  └────────┬────────┘     │
│      │           │              │ (Shadow AI)       │ (Shadow AI)  │
│      └───────────┴──────────────┴───────────────────┘             │
│                          │ egress route / HTTP_PROXY               │
│                          ▼                                         │
│       ┌──────────────────────────────────────────┐                │
│       │   FORWARD PROXY (TypeScript, Docker)      │                │
│       │   1. Match domaine vs catalogue IA        │                │
│       │      (approuvés + Shadow AI signatures)   │                │
│       │   2. TLS terminate (MITM)                 │                │
│       │   3. Extract metadata (tokens/model/cost) │                │
│       │   4. [MODE CONTENT] copie body → back RAG │                │
│       │   5. POST /events (fire-and-forget)       │                │
│       │   6. Forward au provider (fail-open)      │                │
│       │   7. [RE-ROUTING] si verdict perso →      │                │
│       │      warn / redirect / block              │                │
│       └────┬──────────────┬──────────────┬────────┘                │
│            │ metadata      │ content      │ forward                │
└────────────┼──────────────┼──────────────┼─────────────────────────┘
             │ POST /events  │ POST /classify│
             └───────┬───────┘               ▼
                     ▼                 ┌──────────────┐
   ┌─────────────────────────────┐     │ PROVIDERS LLM│
   │   BACKEND (NestJS)          │     │ + Shadow SaaS│
   │   - Ingestion controller    │     └──────────────┘
   │   - cost compute · aggreg.  │
   │   - alert · shadow scoring  │
   │   - RAG service (classify)  │
   │   - Auth + RBAC (existant)  │
   │   - REST API                │
   └───┬──────────────────┬──────┘
       │                  │ embeddings + query
       ▼                  ▼
   ┌────────────────────────────────┐
   │ POSTGRES (+ pgvector)          │
   │ users, usage_events, shadow,   │
   │ raw_prompts (chiffré),         │
   │ prompt_vectors (embeddings),   │
   │ processing_policies (mode)     │
   └────┬───────────────────────────┘
        │ REST
        ▼
   ┌──────────────────┐
   │ DASHBOARD Next.js│
   │ Analytics·Shadow │
   │ AI·Policy·DPO    │
   └──────────────────┘
```

> **Note MVP:** pas de queue ni worker séparé. Le proxy POST direct vers NestJS en fire-and-forget; si le back est down, l'event est droppé (fail-open préservé). La queue (Redis) et un worker dédié sont une **évolution** si le volume l'exige (> quelques k events/s). Postgres vanilla (pas de TimescaleDB) — agrégations time-series via SQL + vues, suffisant à l'échelle MVP.

### 4.1 Forward Proxy (TypeScript, Docker) — cœur

**Implémentation TS:** lib `http-mitm-proxy` (gère CONNECT + génération de certs à la volée) ou proxy custom sur `node:http`/`node:tls`. Point d'attention unique: le **streaming SSE** — tee du flux (`stream.PassThrough`/`Transform`) pour capter le bloc usage final sans retarder le client. Faisable en TS, c'est la partie la plus délicate du proxy.

**Interception:**
- **Catalogue IA élargi:** au-delà des APIs (Anthropic/OpenAI/Google/Azure), signatures des **outils Shadow AI** (chat.openai.com, claude.ai, gemini.google.com, perplexity.ai, copilot, extensions, SaaS IA tiers). Le proxy classe chaque flux: `approved | shadow | unknown`.
- **Deux modes de traitement** (configurable par policy, voir §5):
  - **Mode Metadata-only (défaut):** strip body, seules les métadonnées sortent.
  - **Mode Content-analysis (opt-in, encadré RGPD):** copie du body vers le RAG pour classification perso/pro. Activé seulement si la base légale + DPIA + info employés sont en place.
- **Re-routing (pilier 3):** sur verdict du RAG (ou règle), le proxy peut: `allow` (défaut), `warn` (bannière/log), `redirect` (vers compte entreprise / outil approuvé), `block` (refus + message). Le re-routing synchrone ajoute de la latence → en v1, gate optionnel et asynchrone par défaut (verdict post-hoc), synchrone seulement pour règles déterministes rapides.

### 4.2 RAG Pipeline — classification perso/pro

**But:** déterminer si un prompt relève d'un usage **professionnel** ou **personnel**, pour piloter le re-routing et l'analytics de conformité.

**Pipeline (stages):** ingest body → chunk → embed → retrieve (politique entreprise + exemples labellisés) → classify (LLM avec grounding) → verdict + score de confiance + citations.

- **Corpus de référence (retrieval):**
  - Charte IA / politique d'usage de l'entreprise (ce qui est "pro" vs "perso")
  - Exemples labellisés (golden set) perso/pro
  - Taxonomie des tâches métier de l'entreprise
- **Classification:** retrieval dense via **pgvector** (corpus charte + golden set vectorisés, extension Postgres), puis LLM-judge avec **output contract**: `{ classification: pro|perso|ambigu, confidence: 0-1, rationale, citations[] }`. (BM25/hybride = évolution; pour le MVP, dense seul via pgvector suffit. MVP actuel: heuristique mots-clés, RAG complet en évolution.)
- **Grounding gate:** si confiance < seuil → `ambigu` → pas de re-routing automatique, log pour revue humaine. Refus par défaut sur contexte manquant (pas de re-routing à l'aveugle).
- **Trust boundary:** le contenu du prompt est **untrusted input** (risque prompt injection visant le classifieur) → sanitisation, le RAG ne suit jamais d'instructions contenues dans le prompt analysé.
- **Privacy by design:** le RAG travaille de préférence sur des **dérivés** (embeddings, features, classification) plutôt que sur le texte brut persisté; le texte brut est traité en mémoire éphémère et **non stocké** sauf opt-in audit explicite (voir §5).

**Eval RAG (requis):** golden set perso/pro labellisé; métriques: précision/rappel de la classification, taux d'`ambigu`, taux de faux "perso" (critique — un faux positif bloque un usage pro légitime). Cible démo: précision classification ≥ 85%, faux-perso < 5%.

### 4.3 Shadow AI Detection

- **Découverte:** le proxy logge tout flux vers un domaine du catalogue IA marqué `shadow` ou `unknown`. Enrichissement par signatures (User-Agent, SNI, patterns d'API).
- **Inventaire:** dashboard liste les outils IA détectés, par utilisateur/équipe, avec: première vue, fréquence, volume, statut (approuvé/non approuvé/inconnu).
- **Risk scoring:** chaque outil scoré (data residency, certif sécurité du SaaS, sensibilité des données potentiellement exposées). Score → priorisation pour le CISO.
- **Actions:** marquer un outil approuvé/interdit; alerter sur nouvel outil détecté; option block via le proxy.

---

## 5) Modes de traitement & Data Plan

**Principe:** le niveau d'intrusion est un **choix de policy explicite**, pas un défaut caché.

| Mode | Ce qui est traité | Ce qui est stocké | Base légale requise | Pilier servi |
|------|-------------------|-------------------|---------------------|--------------|
| **Metadata-only** (défaut) | tokens, model, provider, latence, user, domaine | metadata seule | Intérêt légitime (gestion SI/coûts) — léger | Analytics + Shadow AI |
| **Content-analysis** (opt-in) | + contenu du prompt (en mémoire éphémère) | classification + score + citations (PAS le texte brut) | Intérêt légitime renforcé + DPIA + info + CSE | RAG perso/pro |
| **Content-audit** (exception) | + contenu brut | texte brut chiffré, rétention courte | Finalité sécurité documentée + DPIA + accès restreint DPO | Investigation incident |

### Data inventory

| Data | Source | PII? | Rétention | Accès |
|------|--------|------|-----------|-------|
| Usage events (metadata) | Proxy | pseudonyme | 13 mois | RBAC |
| Shadow AI inventory | Proxy | pseudonyme | 13 mois | CISO/admin |
| Classification perso/pro | RAG | dérivé (pas le texte) | 6 mois | DPO/admin |
| Contenu brut (mode audit) | Proxy | OUI sensible | 30 jours max, chiffré | DPO uniquement |
| Users/Orgs | Admin | email | durée contrat | Admin |

- **Minimisation:** mode le plus bas suffisant par défaut; content-analysis activé par périmètre, pas global.
- **Droits RGPD:** accès, rectification, opposition, effacement par user_id; opposition possible au content-analysis.

### Où va chaque donnée (décision figée)

Pattern: **vecteur = index (embedding + id + metadata légère)**, **Postgres = source de vérité**. Le RAG n'a besoin que du vecteur pour retrouver/comparer; le texte se relit via l'`eventRef`. Tout vit dans **un seul Postgres** (avec l'extension **pgvector**) — pas de SaaS vectoriel externe.

| Donnée | Stockage (table) | Pourquoi |
|--------|------------------|----------|
| **Metadata** (tokens, model, cost, user, co2, latence…) | Postgres `usage_events` | Requêtes analytics + agrégats |
| **Embedding du prompt** (vecteur) | Postgres `prompt_vectors` (**pgvector**, colonne `vector(768)`, index ivfflat) | Similarité/RAG (reformulations, classification). Metadata = `{eventRef, userId, label}` seulement |
| **Prompt brut** (mode full uniquement) | Postgres `raw_prompts` (**table séparée, chiffrée AES-256-GCM, rétention courte**) | Chiffré at-rest, purgeable par user, kill-switch = DELETE. Reste en UE |
| **Mode de traitement** | Postgres `processing_policies` | 1 ligne par périmètre, poll par le proxy |

**Pourquoi pgvector et pas Pinecone:** une seule DB (zéro service externe, zéro clé SaaS), le texte/embedding ne quittent jamais l'infra (vs Pinecone = SaaS US, souci RGPD), kill-switch = simple DELETE local. `PineconeService` reste dans le code comme option cloud future (non branchée).

**Conséquence kill switch (FR13):** en `rgpd`, ni embedding ni texte brut ne sont produits (le proxy strip le body, le backend refuse `/classify`). En `full→rgpd`, purge de `raw_prompts` + `prompt_vectors` par `eventRef`/`userId`.

---

## 6) RGPD — Analyse de licéité de l'analyse de contenu (RÉPONSE À LA QUESTION)

**Question posée:** est-il OK d'analyser tout le contenu des prompts, vu que le compte est à usage entreprise et non perso ?

**Réponse courte:** **Non, pas "tout" librement, et pas automatiquement parce que c'est un compte entreprise.** L'analyse de contenu est *possible* mais sous conditions strictes. Le fait que l'outil soit professionnel ne supprime PAS les droits du salarié — la jurisprudence et la CNIL reconnaissent une attente de vie privée résiduelle même sur les outils de travail.

### Ce que dit le cadre (CNIL / RGPD, recommandations IA fév. 2025)

1. **Base légale (art. 6 RGPD).** Le **consentement n'est pas valable** dans la relation employeur-salarié (déséquilibre de pouvoir). Il faut s'appuyer sur l'**intérêt légitime**, qui exige un **test de mise en balance** (legitimate interest assessment) documenté.

2. **Nécessité + proportionnalité.** Question défendable: *pas* "le salarié a-t-il cliqué OK ?" mais "l'employeur peut-il prouver la nécessité, la proportionnalité, la transparence et l'usage restreint ?". Inspecter les prompts pour **prévenir l'exfiltration de données** (DLP) est proportionné à une finalité sécurité. Analyser tout le contenu pour **juger l'usage personnel d'un salarié** est beaucoup plus intrusif → proportionnalité fragile.

3. **Finalité déterminée et restreinte.** Le dispositif doit servir une finalité précise (sécurité/DLP, gestion des coûts). **Réutiliser** les données pour de la surveillance de performance, du contrôle syndical, ou de la sanction disciplinaire = détournement de finalité → contentieux.

4. **Transparence (art. 12-14).** Les salariés doivent être **informés** clairement: quoi, pourquoi, comment, durée, droits. Surveillance cachée = illicite.

5. **DPIA obligatoire (art. 35).** Surveillance systématique du contenu = traitement à haut risque → **analyse d'impact (DPIA) requise** avant déploiement.

6. **Représentants du personnel (CSE).** En France/UE, consultation/information du **CSE** (works council) requise avant de déployer un outil de surveillance du comportement. En Allemagne, co-détermination forte.

7. **Données sensibles (art. 9).** Un prompt perso peut révéler santé, opinions, orientation → données sensibles dont le traitement est en principe **interdit** sauf exception. L'analyse de contenu en aspire forcément → risque majeur.

### Verdict pour ce produit

| Pilier | Verdict RGPD |
|--------|--------------|
| Analytics tokens/coût (metadata) | ✅ Défendable (intérêt légitime, faible intrusion) |
| Shadow AI (metadata domaines) | ✅ Défendable (finalité sécurité claire) |
| RAG perso/pro (analyse contenu) | ⚠️ Conditionnel: licite **uniquement si** finalité = sécurité/conformité (pas RH), intérêt légitime balancé + DPIA + info salariés + CSE consulté + minimisation (stocker la classification, pas le texte) + finalité restreinte |
| Content-audit (texte brut) | 🔴 Exception: seulement sur incident, accès DPO, rétention courte, jamais en routine de masse |

### Recommandations produit (compliance-by-design)

- **Ne jamais activer le content-analysis par défaut** — opt-in par périmètre avec garde-fous techniques.
- **Stocker des dérivés, pas le texte** (classification + score, pas le prompt brut).
- **Bloquer la réutilisation RH:** RBAC qui empêche d'exporter les données de contenu vers des finalités performance/disciplinaire. Cloison technique DPO.
- **Mode transparence salarié:** chaque employé voit ce qui est analysé le concernant.
- **DPIA + registre intégrés au produit:** templates pré-remplis pour le DPO.
- **Détection de données sensibles → exclusion:** si le classifieur détecte du contenu sensible (art. 9), il s'arrête et ne persiste rien.

> ⚠️ Ce PRD n'est pas un avis juridique. Faire valider le dispositif content-analysis par un conseil RGPD avant tout déploiement réel.

---

## 7) Requirements

### Functional Requirements

**FR1 — Interception proxy** (cœur, voir v2): metadata extraite sans casser le flux, latence < 20ms p95, fail-open.

**FR2 — Multi-provider parsing:** Anthropic, OpenAI, Google, Azure; pricing table éditable.

**FR3 — Identification utilisateur:** header `X-User-Id` / clé API / IP fallback; ≥ 95% attribués.

**FR4 — Dashboard Analytics:** total/breakdown tokens+coût par user/équipe/modèle/provider/app; top 10; graphes; < 2s sur 1M events. **Le front doit aussi couvrir la storyline de démo self-serve (création workspace → génération clé/commande → board live → Shadow AI → pricing) — voir §9bis.8, livrable pitch non négociable.**

**FR5 — Alertes budget:** seuils par user/équipe; 80%/100%; < 5 min.

**FR6 — Chargeback export:** CSV/PDF par département; < 10s pour 3 mois.

**FR7 — Vue user self-service:** conso vs quota + **transparence** (ce qui est analysé le concernant).

**FR8 — Déploiement Docker:** `docker-compose up` (via `start.sh`) lance proxy (TS) + apps mock + NestJS + Postgres(pgvector) + pgAdmin; < 2 min. Aucun service vectoriel externe (pgvector intégré à Postgres).

**FR9 — Shadow AI detection (NOUVEAU):**
- Inventaire des outils IA détectés (approuvé/shadow/inconnu) par user/équipe
- Risk scoring par outil; alerte sur nouvel outil
- Acceptation: un accès à claude.ai/chatgpt.com via le proxy apparaît dans l'inventaire Shadow AI < 5s avec statut correct

**FR10 — RAG classification perso/pro (NOUVEAU):**
- Pipeline RAG classifie un prompt: `pro | perso | ambigu` + confiance + citations vers la charte
- Mode content-analysis activable par policy/périmètre seulement
- Stocke la classification, pas le texte brut
- Acceptation: sur golden set, précision ≥ 85%, faux-perso < 5%; verdict `ambigu` ne déclenche jamais de block auto

**FR11 — Re-routing (NOUVEAU):**
- Sur verdict `perso` (haute confiance) ou règle déterministe, le proxy applique une action: `allow|warn|redirect|block` selon policy
- Acceptation: un usage classé `perso` déclenche l'action configurée (ex: warn) et est loggé; un usage `pro` passe sans friction

**FR12 — Console DPO / Compliance (NOUVEAU):**
- DPIA template, registre des traitements, finalités, base légale par mode
- Toggle des modes de traitement par périmètre avec traçabilité (qui a activé quoi, quand)
- Détection contenu sensible (art. 9) → arrêt + non-persistance
- Acceptation: activer content-analysis exige de cocher base légale + DPIA + info CSE (gate produit)

**FR13 — Toggle Full-Content ON/OFF (EXIGENCE DURE — NON NÉGOCIABLE):**
Il faut **à tout prix** pouvoir activer / désactiver l'analyse du contenu (full content), à tout moment.
- **Switch explicite** (global + par périmètre org/équipe/user) qui bascule entre `metadata-only` et `content-analysis`. Défaut: **OFF (metadata-only)**.
- **Kill switch immédiat:** un seul toggle coupe TOUTE analyse de contenu en < 5s, sur tout le parc, sans redéploiement. Le proxy revient instantanément en strip-body.
- **Effet quand OFF:** le proxy ne copie jamais le body, le RAG content ne reçoit rien, les KPIs [C] se grisent, aucune donnée de contenu n'est produite ni persistée.
- **État visible:** l'état du switch (ON/OFF, périmètre, depuis quand, par qui) est affiché en clair sur le dashboard et dans la fiche user (transparence salarié).
- **Gate à l'activation:** passer un périmètre en ON exige base légale + DPIA + CSE cochés (réutilise FR12). Le passage en OFF, lui, est **toujours autorisé sans condition** (on peut toujours réduire l'intrusion instantanément).
- **Traçabilité:** chaque bascule loggée (`policy.changed`: mode, scope, actor, timestamp).
- Acceptation:
  - [ ] Toggle OFF → en < 5s, un nouvel appel LLM ne génère plus AUCUNE donnée de contenu (vérif: proxy ne copie pas le body, table `classifications`/`is_sensitive` non alimentées)
  - [ ] Toggle ON (gate validé) → l'analyse reprend
  - [ ] État du switch visible sur dashboard + fiche user
  - [ ] Bascule OFF possible sans aucune condition; bascule ON bloquée si gate incomplet

### Non-Functional Requirements

- **Performance:** proxy +<20ms p95; RAG classification asynchrone < 2s (ne bloque pas le forward sauf gate synchrone explicite); dashboard p95 < 2s
- **Reliability:** proxy fail-open absolu (jamais bloquer le trafic LLM si NestJS/RAG down); POST events en fire-and-forget, event droppé si back indispo (pas de queue au MVP)
- **Sécurité:** TLS MITM CA dédiée; clés providers jamais loggées; RBAC strict avec **cloison DPO**; prompt injection defense sur le RAG
- **Privacy:** modes de traitement explicites; dérivés > texte brut; détection art. 9; droits RGPD opérationnels
- **Scalabilité:** 10k req/s proxy; vector store dimensionné pour le golden set + corpus charte

### Analytics — events

- `event.ingested`, `proxy.passthrough` (matched_llm, classification: approved/shadow/unknown)
- `shadow.detected` (tool, user, risk_score)
- `rag.classified` (verdict, confidence) — **sans le contenu**
- `reroute.applied` (action, verdict)
- `policy.changed` (mode, scope, actor) — audit compliance
- `alert.triggered`, `report.exported`

Métriques clés:
- `proxy_capture_rate`, `p95_added_latency_ms` (guardrails)
- `shadow_tool_count = COUNT(DISTINCT tool WHERE status != approved)`
- `classification_precision`, `false_perso_rate` (guardrail RAG)
- `content_analysis_scope_coverage` (% du parc en mode content — surveiller la dérive d'intrusion)

---

## 7bis) KPIs Dashboard

Deux niveaux: **fiche utilisateur** (drill-down par employé) et **vue org/équipe** (pour admin/finance/CISO/DPO).

> ⚠️ **Dépendance mode de traitement.** Les KPIs marqués **[M]** = dérivables en **metadata-only** (toujours dispo, licites). Ceux marqués **[C]** exigent le **mode content-analysis** (analyse du body → encadré RGPD §6: base légale + DPIA + CSE). En mode metadata seul, les KPIs [C] sont masqués/grisés. C'est un garde-fou produit, pas un manque.

### 7bis.1 Fiche utilisateur (ex: Alice / RH)

| Bloc | KPI | Tag | Formule / source |
|------|-----|-----|------------------|
| **Activité** | Dernière utilisation | [M] | `MAX(ts) WHERE user_id` → "il y a Xh" |
| | Jours actifs (30j) | [M] | `COUNT(DISTINCT date(ts)) WHERE ts > now()-30d` |
| **Usage** | Prompts | [M] | `COUNT(events) WHERE user_id` (1 requête LLM = 1 prompt) |
| | Conversations | [C]* | regroupement par session/conversation_id; *approx [M] possible via heuristique temporelle (gap > 30min = nouvelle session)* |
| **Coût** | Argent ($) | [M] | `SUM(cost_usd)` = `Σ tokens × pricing[model]` |
| | CO2 (g eq.) | [M] | `Σ tokens_out × facteur_co2[model]` (table facteurs par modèle, estim. énergie/token) |
| **Modèles** | Répartition % | [M] | `COUNT(events) GROUP BY model / total` (part GPT/Claude/Gemini…) |
| **Efficacité** | Prompts / session | [M] | `COUNT(prompts) / COUNT(sessions)` |
| | Reformulations % | [C] | % prompts détectés comme reformulation du précédent (similarité sémantique via embeddings — nécessite contenu) |
| **Risque** | Prompts sensibles | [C] | `COUNT WHERE classification.sensitive` (détection art. 9 / données confidentielles — nécessite contenu) |
| | Score risque /100 | [M+C] | composite: Shadow AI usage [M] + prompts sensibles [C] + outils non approuvés [M]. Pondéré, normalisé 0-100 |

**Notes:**
- **CO2:** ajouter une table `model_co2_factors (model, g_co2_per_1k_tokens)` seedée avec des estimations publiques (l'empreinte exacte n'est pas publiée par les providers → afficher "estimation"). KPI différenciant pour le pitch RSE/Green IT.
- **Conversations / sessions:** sans `conversation_id` fourni par le client, fallback heuristique sur les gaps temporels (metadata pure, pas besoin de contenu).
- **Reformulations & prompts sensibles:** vrais KPIs de qualité/risque mais **content-only** → ne s'affichent que si le mode content est actif sur le périmètre d'Alice. Sinon: badge "activer l'analyse de contenu (DPO)".

### 7bis.2 Vue org / équipe (agrégats)

| Bloc | KPI | Tag | Formule |
|------|-----|-----|---------|
| **Coût** | Coût total (période) | [M] | `SUM(cost_usd) GROUP BY [org/team, période]` |
| | Coût par département (chargeback) | [M] | `SUM(cost_usd) GROUP BY team` |
| | Top 10 consommateurs | [M] | `SUM(cost_usd) GROUP BY user ORDER BY DESC LIMIT 10` |
| | Évolution coût (tendance) | [M] | série temporelle `SUM(cost_usd)` par jour |
| **Usage** | Tokens totaux in/out | [M] | `SUM(tokens_in + tokens_out)` |
| | Utilisateurs actifs (DAU/MAU) | [M] | `COUNT(DISTINCT user_id)` par jour/mois |
| | Adoption (% employés utilisant l'IA) | [M] | `actifs / total_employés` |
| **Modèles** | Mix modèles org | [M] | répartition % par modèle/provider |
| | Coût moyen / prompt par modèle | [M] | `SUM(cost) / COUNT(prompts) GROUP BY model` (aide à l'arbitrage modèle) |
| **Shadow AI** | Nb outils non approuvés | [M] | `shadow_tool_count` |
| | Top outils Shadow AI | [M] | par fréquence/volume |
| | Risk score org moyen | [M+C] | moyenne pondérée des scores |
| **Empreinte** | CO2 total org | [M] | `Σ CO2 par event` |
| **Conformité (DPO)** | % parc en mode content | [M] | `content_analysis_scope_coverage` (surveiller la dérive) |
| | Prompts sensibles détectés | [C] | volume agrégé (jamais le contenu) |

### 7bis.3 Acceptance (KPIs)

- [ ] Fiche utilisateur affiche tous les KPIs [M] avec données réelles
- [ ] KPIs [C] grisés avec CTA "activer analyse contenu" quand le périmètre est en metadata-only
- [ ] Vue org: coût par département + top 10 + mix modèles corrects sur le golden dataset de démo
- [ ] CO2 calculé et affiché avec mention "estimation"
- [ ] Score risque composite cohérent (un user avec Shadow AI + prompts sensibles score plus haut)

---

## 8) Database / Vector Schema (esquisse)

**PostgreSQL** (vanilla, via TypeORM/Prisma côté NestJS):

```sql
-- Hiérarchie de ressources (cf. WORKSPACE_CONCEPT.md, ≈ GCP Org → Project → Service account)
CREATE TABLE accounts (              -- "compte (org)" : porte facturation + quota
  id          UUID PRIMARY KEY,
  name        TEXT NOT NULL,
  plan        TEXT NOT NULL DEFAULT 'free',  -- free|starter|business|enterprise
  quota_tokens_month  BIGINT,        -- limite tokens/mois (NULL = illimité)
  quota_users         INT,           -- limite users distincts attribués
  retention_days      INT NOT NULL DEFAULT 7,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE workspaces (            -- "projet" isolé
  id          UUID PRIMARY KEY,
  account_id  UUID NOT NULL REFERENCES accounts(id),
  name        TEXT NOT NULL,         -- ex: acme-prod, side-project
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX ON workspaces (account_id);

CREATE TABLE members (               -- utilisateurs d'un compte
  id          UUID PRIMARY KEY,
  account_id  UUID NOT NULL REFERENCES accounts(id),
  email       TEXT,
  role        TEXT NOT NULL DEFAULT 'member'  -- RBAC: owner|admin|member|dpo
);

CREATE TABLE ingestion_keys (        -- une clé par membre/machine → URL dédiée + attribution
  id           UUID PRIMARY KEY,
  workspace_id UUID NOT NULL REFERENCES workspaces(id),
  member_id    UUID REFERENCES members(id),
  label        TEXT,                 -- ex: poste-alice, ci-runner
  secret_hash  TEXT NOT NULL,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  revoked_at   TIMESTAMPTZ           -- révocable/rotable indépendamment
);
CREATE INDEX ON ingestion_keys (workspace_id);

CREATE TABLE events (
  id              BIGSERIAL PRIMARY KEY,
  org_id          UUID NOT NULL,     -- = account_id
  workspace_id    UUID,              -- isolation projet (résolu via la clé d'ingestion)
  user_id         UUID,              -- résolu via ingestion_keys.member_id (cf. FR3)
  app_source      TEXT,
  provider        TEXT NOT NULL,    -- anthropic|openai|google|azure
  model           TEXT NOT NULL,
  tokens_in       INT NOT NULL,
  tokens_out      INT NOT NULL,
  cost_usd        NUMERIC(12,6) NOT NULL,
  co2_g           NUMERIC(10,4),    -- estimation empreinte carbone
  latency_ms      INT,
  conversation_id TEXT,             -- si fourni; sinon heuristique session
  is_sensitive    BOOLEAN,          -- [mode content] détection art. 9
  is_reformulation BOOLEAN,         -- [mode content] reformulation du prompt précédent
  tool_status     TEXT,             -- approved|shadow|unknown
  classification  TEXT,             -- pro|perso|ambigu|null
  reroute_action  TEXT,             -- allow|warn|redirect|block|null
  ts              TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX ON events (org_id, ts DESC);
CREATE INDEX ON events (workspace_id, ts DESC);
CREATE INDEX ON events (user_id, ts DESC);

CREATE TABLE model_co2_factors (
  model TEXT PRIMARY KEY, g_co2_per_1k_tokens NUMERIC  -- estimations publiques
);

CREATE TABLE shadow_tools (
  id UUID PRIMARY KEY, org_id UUID, tool_domain TEXT, display_name TEXT,
  status TEXT, risk_score INT, first_seen TIMESTAMPTZ, last_seen TIMESTAMPTZ
);

CREATE TABLE classifications (
  id UUID PRIMARY KEY, event_id BIGINT, verdict TEXT, confidence NUMERIC,
  rationale TEXT, ts TIMESTAMPTZ  -- PAS le prompt brut
);

CREATE TABLE processing_policies (
  id UUID PRIMARY KEY, org_id UUID, scope TEXT, mode TEXT, -- metadata|content|audit
  legal_basis TEXT, dpia_ref TEXT, cse_informed BOOL,
  activated_by UUID, activated_at TIMESTAMPTZ
);

-- Vues d'agrégation (remplacent les continuous aggregates Timescale)
CREATE VIEW usage_daily AS
SELECT date_trunc('day', ts) AS day, org_id, user_id, model,
       SUM(tokens_in) tin, SUM(tokens_out) tout, SUM(cost_usd) cost
FROM events GROUP BY 1, org_id, user_id, model;
```

**pgvector** (extension Postgres, même DB): table `prompt_vectors` — `eventRef`, `userId`, `label`, colonne `embedding vector(768)`, index `ivfflat (vector_cosine_ops)`. Recherche par similarité cosinus (`<=>`). Requêté par le `VectorService` NestJS.

---

## 9) Stack (figée — TypeScript partout)

| Couche | Choix MVP | Notes |
|--------|-----------|-------|
| Proxy | **TypeScript** (`node:http`/`node:tls`, custom MITM) | implémenté; cert-per-host (node-forge); SSE tee OK |
| Backend | **NestJS** (TypeScript) | ingestion + cost + shadow + RAG (VectorService) + REST + Swagger |
| Auth | **NestJS JWT** (existant) + RBAC | déjà dans le back |
| Frontend | **Next.js** + Tailwind | à brancher sur `/api/analytics/summary` |
| DB | **PostgreSQL + pgvector** (`pgvector/pgvector:pg16`) | metadata, raw chiffré, vecteurs — une seule DB |
| Vectoriel | **pgvector** (extension Postgres) | self-hosted, zéro service externe |
| Embeddings | `@google/genai` (fallback local démo) | appelé depuis EmbeddingService |
| RAG | NestJS `VectorService` (pgvector) + classifier | MVP: heuristique; LLM-judge en évolution |
| Admin DB | **pgAdmin** (`:5050`) | inspection des données |
| Orchestration | docker-compose + `start.sh` | proxy + mocks + back + Postgres + pgAdmin |

**Retiré du MVP** (évolutions): ~~Redis/queue~~ (POST direct fire-and-forget), ~~worker séparé~~ (logique dans NestJS), ~~TimescaleDB~~ (Postgres vanilla), ~~Pinecone~~ (**pgvector**, self-hosted), ~~Clerk/Auth.js~~ (auth NestJS existante).

**Provider de test:** OpenRouter (`openrouter.ai`, clés gratuites, modèles `:free`) ajouté au catalogue proxy — permet de tester le pipeline avec du vrai trafic LLM sans payer un provider direct.

---

## 9bis) Packaging & distribution du proxy + démo self-serve

> 🔭 **POST-HACKATHON — NE PAS implémenter pour le pitch.** Le packaging réel (agent natif, installeurs OS, auto-config) est une **évolution future**, pas un livrable du hackathon. Pour le pitch, le flow self-serve est **mis en scène** : la mécanique technique est simulée par Docker (§9bis.4) et surtout **portée par l'UX front** (§9bis.8) — c'est le front qui vend le flow, pas un vrai installeur. Cette section documente la cible pour le dev *après* le pitch.

> Objectif (cible future) : le proxy (TS, déjà fonctionnel) doit pouvoir se distribuer comme un **agent qu'on installe une fois et qu'on oublie** (auto-démarré au boot, daemon en fond), façon agent système. Cette section spécifie les **3 modes de distribution**, et comment **simuler le flow self-serve en démo avec Docker** sans coder l'installeur natif. Le code du proxy ne change pas entre les modes — c'est l'emballage qui diffère.

### 9bis.1 Les 3 modes de distribution

| Mode | Cible | Forme | Quand |
|------|-------|-------|-------|
| **Docker** | démo hackathon, entreprise | image `aery/proxy` (Dockerfile existant) | maintenant (déjà prêt) |
| **Agent natif** | self-serve réel (ICP-1/2) | binaire autonome (`bun build --compile`) + installeur par OS | post-hackathon |
| **Proxy entreprise** | ICP-3 | 1 conteneur/VM derrière le VPN ; CA poussé par GPO | déploiement client |

**Pourquoi pas Docker pour le self-serve réel :** Docker Desktop sur le PC d'un user lambda = friction (install lourde, réseau conteneur). Docker reste pour la **démo** (rapide, déjà fait) et l'**entreprise** (équipe infra). Le self-serve grand public exige le natif.

### 9bis.2 Agent natif (cible self-serve post-hackathon)

Le proxy n'a **aucune dépendance native** (`node-forge` JS pur, `pino`, `zod`) → compile direct en binaire autonome :

```
bun build --compile --target=bun-<os>-<arch> ./src/index.ts --outfile aery
  → aery.exe (Windows) / aery (mac, Linux). Un seul fichier, Node non requis chez le user.
```

L'installeur fait, **automatiquement**, les 3 gestes que Docker/le user fait manuellement aujourd'hui :

| Geste | macOS | Windows | Linux |
|-------|-------|---------|-------|
| **Service auto-démarré (boot + relance si crash)** | `launchd` LaunchDaemon, `KeepAlive=true` | Service Windows `sc create ... start=auto` + recovery | `systemd --user`, `Restart=always`, `WantedBy=default.target` |
| **Truster le CA (MITM TLS)** | `security add-trusted-cert -d -r trustRoot -k System.keychain` | `certutil -addstore -f Root ca.crt` | copie dans `/usr/local/share/ca-certificates/` + `update-ca-certificates` (+ NSS pour Firefox) |
| **Router le trafic système vers le proxy** | `networksetup -setsecurewebproxy` | clé registre Internet Settings / `netsh winhttp` | `HTTPS_PROXY` + `gsettings` (GNOME — pas universel sous Linux) |

> **Linux :** pas de réglage proxy système universel (dépend du DE / des apps lisant `HTTPS_PROXY`). On assume une cible technique (vars d'env) → moins "magique" que mac/win, acceptable pour ICP-1 dev.

**Sous-commandes CLI à ajouter** (le proxy ne fait aujourd'hui que `run`) :

```
aery install    → pose la config (clé) + truste CA + set proxy système + enregistre service + démarre
aery uninstall  → reverse tout proprement (retire service + CA + config proxy) — clé pour la confiance
aery run        → le daemon (= l'actuel src/index.ts, appelé par le service)
config (URL + secret de la clé d'ingestion) lue depuis un fichier local posé par l'installeur
```

**Distribution depuis le site :** le bouton "Télécharger pour Mac/Windows/Linux" sert un binaire/installeur qui **embarque déjà la clé d'ingestion** (URL + secret) du workspace courant → le user ne tape rien, il double-clique. Fallback : `aery install --key sk_live_xxx`.

> **Note Rust (option polish future) :** pour le profil "agent invisible ~10 Mo / ~5 ms démarrage" (vs ~60 Mo Node), on pourra réécrire **uniquement le data-plane** (intercept + forward + tee usage) en Rust (`hudsucker`). Le control-plane (board, RAG, ingestion) reste TS côté serveur. N'apporte aucune feature — uniquement le ressenti "je l'oublie, il ne bouffe rien". Non prioritaire.

### 9bis.3 Écart à combler : clé d'ingestion locale (modèle self-serve)

Aujourd'hui le proxy résout l'identité par **IP/clé API côté backend** (`resolveUserId(ip)`, `resolveKeyUserId(hash)`) — c'est le modèle **entreprise** (proxy voit tout le parc). Le self-serve (§3ter) exige que le proxy lise une **clé d'ingestion locale** et POST vers l'**URL dédiée** `ingest.<host>/w/<workspace_id>/<key_id>`, l'attribution étant portée par la clé.

À implémenter dans le proxy :
- config : `AERY_INGEST_URL` + `AERY_INGEST_SECRET` (la clé du site)
- `IngestClient.post()` cible cette URL dédiée au lieu de `backendEventsUrl`
- court-circuiter la résolution IP quand une clé self-serve est présente (le backend résout `clé → membre`, cf. §3ter.2)

> C'est le pivot du modèle self-serve, **indépendant du packaging** et réutilisable dans les 3 modes → à faire en premier.

### 9bis.4 Démo hackathon : simuler le self-serve AVEC Docker (sans installeur natif)

Principe : séparer le **cloud** (notre SaaS, lancé une fois côté équipe) du **proxy user** (un seul conteneur, lancé par UNE commande que "le site" donne, avec la clé). Le `docker run` joue le rôle du binaire natif.

```
CLOUD (tourne 1 fois, = notre SaaS)              PROXY USER (= ce que le user lance)
┌────────────────────────────────┐              ┌──────────────────────────┐
│ backend + Postgres + board      │ ◄─── events ─│ docker run ... aery/proxy │
│ (docker-compose.cloud.yml)      │              │ (UNE commande, clé dedans)│
└────────────────────────────────┘              └──────────────────────────┘
      board sur localhost:3001                       trafic LLM RÉEL du user
                                                      (vrai OpenRouter/OpenAI)
```

**(a) Split du compose** — `docker-compose.cloud.yml` = `backend` + `frontend` + `postgres` + `pgadmin` (retirer `proxy`, `mock-llm`, `mock-client`). Le backend expose `:3000` pour qu'un proxy externe POST ses events.

**(b) Commande "donnée par le site"** — ce que le user copie-colle (clé/URL pré-remplies) :

```bash
docker run -d --name aery-proxy -p 8080:8080 -p 8081:8081 \
  -e PROXY_MODE=rgpd \
  -e BACKEND_EVENTS_URL=http://host.docker.internal:3000/api/analytics/events \
  -e BACKEND_MODE_URL=http://host.docker.internal:3000/api/analytics/mode \
  -e INGEST_TOKEN=dev-ingest-token \
  -e AERY_INGEST_KEY=k_2b91_demo \
  -v aery-certs:/certs \
  aery/proxy
```

> `host.docker.internal` = joindre le backend de l'hôte depuis le conteneur proxy. En prod cloud : `https://ingest.aery.com`. **C'est le seul vrai changement démo → prod : l'URL.**

**(c) Auto-trust "presque magique"** — wrapper les 3 gestes dans un script que le site sert (avec la clé injectée), pour reproduire le ressenti agent natif :

```bash
# aery-install.sh — ce que le "bouton télécharger" produit (clé dedans). macOS.
#!/usr/bin/env bash
set -e
KEY="k_2b91_demo"                                    # injectée par le site
docker run -d --name aery-proxy -p 8080:8080 -p 8081:8081 \
  -e AERY_INGEST_KEY="$KEY" \
  -e BACKEND_EVENTS_URL=http://host.docker.internal:3000/api/analytics/events \
  -e INGEST_TOKEN=dev-ingest-token -v aery-certs:/certs aery/proxy
sleep 2
curl -s http://localhost:8081/ca-cert.pem -o /tmp/aery-ca.pem          # 1. récup CA (servie par le proxy)
sudo security add-trusted-cert -d -r trustRoot \
  -k /Library/Keychains/System.keychain /tmp/aery-ca.pem              # 2. truste CA
sudo networksetup -setsecurewebproxy "Wi-Fi" 127.0.0.1 8080           # 3. route trafic
echo "Aery installé. Board: http://localhost:3001"
```

→ En démo : `curl -s https://get.aery.com/install.sh | bash` (ou fichier local). Un geste, mdp admin, fini. Ressenti = agent natif ; moteur dessous = Docker.

**(d) Router du VRAI trafic** (pour que ça log comme en vrai) :
```bash
export HTTPS_PROXY=http://localhost:8080
export NODE_EXTRA_CA_CERTS=/tmp/aery-ca.pem
# n'importe quel appel LLM réel → capté → POST backend → board
curl https://openrouter.ai/api/v1/chat/completions -H "Authorization: Bearer $OPENROUTER_API_KEY" ...
# navigateur (chatgpt.com / claude.ai) via proxy système → Shadow AI détecté en live
```

### 9bis.5 Écart honnête démo Docker vs vrai self-serve natif

| | Démo Docker | Self-serve natif |
|---|---|---|
| Ce que le user lance | `install.sh` (lance un conteneur) | binaire signé, double-clic |
| Pré-requis user | **Docker installé** | rien |
| Auto-trust CA / auto-start | script / `--restart unless-stopped` | installeur OS / service launchd-systemd |
| "Le site donne la commande" | oui (génère `docker run`/script avec la clé) | oui (génère le binaire) |
| Ressenti pitch | identique | identique |

Seul vrai écart : **Docker requis**. Acceptable pour pitcher devant ICP-1 (dev, a Docker) ; le natif est requis pour le grand public (post-hackathon). Suffit à 100 % pour **démontrer le flow** maintenant.

### 9bis.6 Chiffrage

| Cible | Périmètre | Estimé |
|-------|-----------|--------|
| **Démo self-serve Docker** | split compose + `host.docker.internal` + `aery-install.sh` (mac) + endpoint clé + test trafic réel | **≈ 0,5 jour** (rien à recoder dans le proxy, juste orchestration) |
| **POC natif 1 OS (mac)** | écart A (clé) + CLI install/uninstall + launchd + auto-trust CA + auto-proxy + `bun --compile` | **≈ 2 à 2,5 jours** |
| **Natif 3 OS, installeurs testés** | + Windows (UAC, registre) + Linux (systemd) + `.pkg`/`.msi`/`curl\|sh` + tests | **≈ 6 à 7 jours** |
| **+ signature/notarisation OS** | sinon Gatekeeper (mac) / SmartScreen (Windows) bloquent | **+1 à 2 j** + comptes (Apple Dev 99 $/an, cert Windows ~200-400 $/an) |

> Piège temps : pas le code proxy (compile trivial) mais **Windows + la signature OS**. Sur mac/linux le POC natif tient en ~2 jours.

### 9bis.7 Storyline de démo (flow self-serve, pitch)

```
1. "Voici notre cloud"            → board vide sur localhost:3001 (lancé avant la démo)
2. "Nouveau dev, je crée un projet" → clic, clé générée
3. "Le site me donne ma commande" → copie  curl ...install.sh | bash
4. colle dans le terminal → mdp   → "installé" (~15s)
5. "Je code normalement"          → vrai appel OpenRouter via le proxy
6. refresh board                  → conso < 5s (tokens, coût, modèle, CO2)
7. "J'ouvre ChatGPT navigateur"   → Shadow AI détecté en live
8. "C'est gratuit. Optimiser / couvrir une équipe → payant" (transition business model)
```

### 9bis.8 EXIGENCE PITCH — la storyline doit être COUVERTE PAR L'UX FRONT (livrable hackathon)

> ⚠️ **NON NÉGOCIABLE pour le pitch.** Le packaging réel est futur (§9bis intro). Ce qui doit exister **pour le pitch**, c'est le **parcours front** qui raconte la storyline §9bis.7. C'est le front qui vend le flow self-serve, pas un installeur. Chaque étape de la démo = un écran ou une transition que le front doit livrer. Le dev front doit traiter cette liste comme un livrable.

| # | Étape démo | Ce que le FRONT doit livrer | Réel ou mis en scène |
|---|------------|-----------------------------|----------------------|
| 1 | "Voici notre cloud" | **Board** (dashboard analytics), état vide propre quand aucune donnée — pas un écran cassé. Vue conso : coût $, tokens, modèles, CO2 (cf. §7bis) | Réel (front branché sur `/api/analytics/summary`) |
| 2 | "Je crée mon projet" | **Écran création de workspace** : bouton "Nouveau projet", saisie nom → workspace créé. Liste des projets | Réel (POST /api/workspaces, §3ter.3) |
| 3 | "Le site me donne ma commande" | **Écran "Connecter une machine / générer une clé"** : bouton génère la clé → affiche **la commande d'install prête à copier** (URL + secret dedans) + bouton "Copier". Montre le secret **une seule fois** + avertissement | Réel pour la génération de clé (POST /keys) ; la commande affichée = le `docker run`/script de §9bis.4 (mis en scène) |
| 4 | "Installé" | Pas un écran front (terminal). Optionnel : **indicateur "en attente du premier event"** sur le workspace, qui passe à "connecté ✅" dès qu'un event arrive | Réel (polling/état du workspace) |
| 5 | "Je code normalement" | — (trafic réel hors front) | Réel |
| 6 | "La conso apparaît < 5s" | **Le board se remplit en live** : la conso du dev (tokens/coût/modèle/CO2) apparaît après refresh/poll. **C'est le money shot du pitch** — doit être fluide et lisible | Réel (le cœur de la valeur) |
| 7 | "J'ouvre ChatGPT" | **Inventaire Shadow AI** : l'outil détecté apparaît dans une liste (nom, statut shadow, risk score, première vue). Idéalement mise à jour live | Réel (front branché sur l'inventaire Shadow AI, §4.3/FR9) |
| 8 | "C'est gratuit → payant" | **Écran pricing / paliers** ou bannière d'upsell : Free actif, CTA "passer Starter/Business". Montre la limite (users/tokens/historisation) et ce que débloque le payant (optimisation) | Mis en scène (UI pricing ; pas de vrai paiement au hackathon) |

**Garde-fous front pour le pitch :**
- **État vide soigné** (étape 1) : le board ne doit jamais paraître cassé sans données.
- **Le "money shot" (étape 6)** doit être fiable et rapide (< 5s, polling ou refresh manuel assumé) — c'est ce qui prouve la valeur en live.
- **La commande d'install (étape 3)** est affichée par le front mais **pas exécutée par lui** : copier-coller dans un terminal. Le front fournit juste l'écran + le bouton copier.
- **Pricing (étape 8)** = écran statique/maquette, **aucun paiement réel** requis au hackathon.

**Ce qui n'est PAS demandé au front pour le pitch :** installeur natif, auto-trust CA, gestion de service OS, vrai checkout/paiement. Tout ça est futur (§9bis.1-9bis.6).

---

## 10) Milestones (Hackathon 48h)

| Heure | Milestone | Owner |
|-------|-----------|-------|
| H+2  | Décisions ouvertes + schema Postgres + golden set perso/pro labellisé | All |
| H+6  | Proxy TS intercepte Anthropic, parse usage, classe approved/shadow | Proxy |
| H+10 | NestJS: ingestion controller + cost compute → Postgres | Backend |
| H+14 | docker-compose stack up (proxy + mock + NestJS + Postgres + Next) | Backend |
| H+18 | Dashboard Analytics V1 + inventaire Shadow AI | Frontend |
| H+24 | RAG service NestJS: pgvector + classifier, classify pro/perso + eval | Backend |
| H+30 | Re-routing (warn/block) câblé au verdict; 2e provider (OpenAI) + SSE | Proxy |
| H+36 | Console DPO (modes, DPIA gate) + vue user transparence | Frontend |
| H+42 | Alertes + export CSV + polish | All |
| H+46 | Démo end-to-end répétée | All |
| H+48 | Demo ready | All |

**MVP démo (storyline):**
1. `docker-compose up` → stack complète
2. App fait un appel LLM pro via proxy → event + classification `pro` → dashboard < 5s
3. Accès à claude.ai (Shadow AI) → apparaît dans l'inventaire Shadow, risk score
4. Un prompt clairement perso → RAG classe `perso` → re-routing `warn` déclenché + loggé
5. Console DPO: montrer le gate "activer content-analysis exige base légale + DPIA + CSE"
6. Pitch: "gouvernance IA complète, Shadow AI inclus, compliance-by-design"

---

## 11) Acceptance Criteria (Go/No-Go démo)

- [ ] `docker-compose up` < 2 min, stack complète
- [ ] Appel LLM via proxy: réponse intacte + event correct (tokens/model/cost) < 5s
- [ ] Streaming SSE géré sans casse ni perte d'usage
- [ ] ≥ 2 providers (Anthropic + OpenAI), pricing correct
- [ ] Proxy fail-open: ingestion/RAG down → trafic LLM passe quand même
- [ ] **Shadow AI:** accès claude.ai/chatgpt apparaît dans l'inventaire avec statut + risk score < 5s
- [ ] **RAG:** golden set → précision ≥ 85%, faux-perso < 5%; `ambigu` ne block jamais
- [ ] **Re-routing:** verdict `perso` → action configurée appliquée + loggée; `pro` passe sans friction
- [ ] **Compliance gate:** activer content-analysis impose base légale + DPIA + CSE cochés
- [ ] **Toggle full-content (FR13):** kill switch coupe TOUTE analyse de contenu < 5s; OFF par défaut; OFF toujours autorisé; ON gaté; état visible sur dashboard
- [ ] **Privacy:** mode content stocke la classification, PAS le prompt brut (vérif `SELECT`)
- [ ] Détection art. 9: contenu sensible → arrêt + non-persistance
- [ ] RBAC: user voit ses données + transparence; cloison DPO empêche export contenu vers RH

---

## 12) Failure Modes & Mitigations

| Failure mode | Impact | Mitigation |
|--------------|--------|------------|
| Proxy down | Trafic LLM bloqué (P0) | Fail-open obligatoire; bypass de secours |
| RAG faux "perso" | Usage pro légitime bloqué | Seuil confiance haut; `ambigu`→pas de block; revue humaine; faux-perso guardrail < 5% |
| Prompt injection sur le classifieur | Verdict manipulé / exfiltration | Contenu = untrusted; sanitisation; le RAG n'exécute pas d'instructions du prompt |
| Content-analysis activé sans base légale | Violation RGPD majeure | Gate produit bloquant (DPIA+CSE+base légale requis) |
| Texte sensible (art. 9) aspiré | Traitement illicite | Détection + arrêt + non-persistance |
| Dérive d'intrusion (content partout) | Surveillance de masse | Métrique scope_coverage + alerte DPO; défaut metadata |
| Shadow AI signatures incomplètes | Outils ratés | Catalogue maintenu + `unknown` loggé pour enrichissement |
| Streaming usage manqué | Sous-comptage | Tee du stream + parse chunk final |
| Pricing obsolète | Coûts faux | Table éditable admin |

---

## 13) Monitoring & Incident Response

- **Signaux:** capture_rate, added_latency p95, ingestion_error_rate, false_perso_rate, scope_coverage, shadow_tool_count, classification_precision
- **Alerting:** capture_rate < 98%; latency p95 > 50ms; false_perso_rate > 5%; nouveau Shadow tool à risque haut
- **Logging policy:** technique uniquement; JAMAIS le prompt brut (sauf mode audit chiffré); clés masquées
- **Incident playbook:** proxy down → fail-open/bypass (P0); RAG dérape → désactiver re-routing, garder observabilité (P1); fuite contenu → invoquer DPO, geler mode content (P0)

---

## 14) Rollout Plan

- **Stages:** démo docker-compose → pilote 1 équipe (metadata only) → ajout Shadow AI → content-analysis seulement après DPIA+CSE
- **Kill switches:** (1) proxy → passthrough total; (2) **content-analysis → OFF global en < 5s (FR13, toujours autorisé sans condition)**; (3) re-routing → observe-only
- **Rollback triggers:** latency p95 > 100ms, capture_rate < 90%, false_perso > 10%, incident RGPD
- **Comms:** transparence salariés obligatoire avant content-analysis ("voici ce qu'on analyse, pourquoi, vos droits")

---

## 15) Open Questions

| Question | Owner | Deadline |
|----------|-------|----------|
| Re-routing perso: warn / redirect / block en démo ? | Product | H+2 |
| content-analysis: démo en synchrone (gate live) ou async (verdict post-hoc) ? | RAG/Proxy | H+2 |
| Multi-tenant vs single-org démo | Tech lead | H+2 |
| Proxy TS: `http-mitm-proxy` vs custom `node:http`/`tls` | Proxy | H+2 |
| Embeddings: modèle réel (`@google/genai`) vs fallback local; dim 768 figée | Backend | H+4 |
| Validation juridique réelle du mode content avant tout déploiement | DPO/Legal | post-hackathon |

---

## Decision Rules

- **Ne pas shipper sans:** proxy fail-open + metadata-only par défaut + Shadow AI fonctionnel + RAG évalué sur golden set + gate compliance sur content-analysis.
- **Ne JAMAIS activer content-analysis sans:** base légale documentée + DPIA + info salariés + CSE consulté (gate technique bloquant).
- **Stop/pivot si:** proxy casse le trafic, latency > 100ms p95, false_perso > 10%, ou content-analysis ne peut être rendu conforme → réduire au périmètre metadata + Shadow AI (toujours une démo solide et licite).

---

*PRD v3.5 — 2026-06-13, hackathon 48h. (v3.5 : §9bis marqué POST-HACKATHON (packaging réel = futur, pas pour le pitch) ; ajout §9bis.8 — la storyline de démo self-serve doit être COUVERTE PAR L'UX FRONT (livrable pitch non négociable) : table étape→écran front + garde-fous + ce qui n'est PAS demandé ; FR4 pointe vers §9bis.8.) (v3.4 : ajout §9bis — packaging & distribution du proxy : 3 modes (Docker/agent natif/entreprise), `bun --compile`, sous-commandes install/uninstall, matrice auto-config CA+proxy+service par OS, écart clé d'ingestion locale, **démo self-serve simulée avec Docker** (split cloud/proxy, commande "donnée par le site", auto-trust, storyline), chiffrage.) (v3.3 : ajout §3ter — spec d'implémentation Org/Workspace/Clé pour le dev : entités+invariants, résolution clé→attribution, API REST, enforcement quota, mapping plan→quota, séquence onboarding.) Stack TypeScript de bout en bout: proxy TS (Docker) → NestJS (ingestion + RAG service + auth) → **PostgreSQL + pgvector** (une seule DB) → dashboard Next.js. Repo: monorepo `aery` (backend + proxy en submodules). Pas de queue/worker ni SaaS vectoriel au MVP. 3 piliers: Analytics (metadata) · Shadow AI · RAG perso/pro + re-routing. Kill switch RGPD (FR13) + gate compliance (FR12) implémentés et testés. Cadre RGPD: §6 — analyse de contenu licite seulement sous conditions strictes (intérêt légitime + DPIA + transparence + CSE + finalité sécurité restreinte). Ce document n'est pas un avis juridique.*

---

## Sources (cadre RGPD)

- [CNIL — IA et RGPD, recommandations (fév. 2025)](https://www.cnil.fr/fr/ia-et-rgpd-la-cnil-publie-ses-nouvelles-recommandations-pour-accompagner-une-innovation-responsable)
- [CNIL — finalisation des recommandations sur le développement des systèmes d'IA](https://www.cnil.fr/fr/ia-finalisation-recommandations-developpement-des-systemes-ia)
- [Recommandations CNIL sur l'IA en milieu de travail (analyse)](https://www.journaldunet.com/intelligence-artificielle/1539063-les-dernieres-recommandations-de-la-cnil-sur-l-ia-en-milieu-de-travail-un-enjeu-cle-pour-2025/)
- [AI Employee Monitoring — GDPR & AI Act guide (legal basis, DPIA, works council)](https://compound.law/en-DE/compliance/ai-employee-monitoring/)
- [GDPR Employee Monitoring — compliance considerations](https://gdprlocal.com/gdpr-employee-monitoring/)
- [Employee ChatGPT Monitoring — practical architecture & policy](https://www.deepinspect.ai/blog/shadow-ai-employee-policy)
