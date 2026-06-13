# Concept Workspace — modèle de ressources (inspiré GCP)

> Comment l'utilisateur organise ses données sur notre plateforme. Hiérarchie à 3 niveaux, calquée sur Google Cloud (Organization → Project → Service account).

---

## 1. La hiérarchie

```
COMPTE (org)            ← unité de facturation + quota
  └─ WORKSPACE          ← unité d'isolation (le "projet")
       └─ CLÉS D'INGESTION par membre/machine   ← unité d'attribution
```

| Niveau | Équivalent GCP | Rôle | Porte quoi |
|--------|----------------|------|-----------|
| **Compte (org)** | Organization / Billing account | Facturation, plan, quota global | Le palier (Free/Starter/Business/Enterprise), les limites users/tokens/rétention s'appliquent **ici** |
| **Workspace** | Project | Isolation logique d'un périmètre (une app, une équipe, un client, un env) | Ses propres dashboards, membres, clés ; les données ne se mélangent pas entre workspaces |
| **Clé d'ingestion** | Service account / API key | Identifie **qui/quelle machine** émet | Une URL d'ingestion dédiée + une clé **par membre ou par machine** |

**Décision figée :** le **quota est porté par le compte (org)**, pas par le workspace. Un compte Free qui crée 3 workspaces partage les mêmes limites (10 M tokens, etc.) → pas de contournement en multipliant les workspaces.

---

## 2. Le Workspace en détail

Un **workspace** = un projet isolé. Comme un projet GCP, il a :

- **Un identifiant** + un nom (ex. `acme-prod`, `mon-side-project`).
- **Ses propres analytics / dashboards** — les données d'un workspace ne fuient jamais vers un autre.
- **Ses membres** (en self-serve : l'owner + invités ; en entreprise : mappé sur les équipes/AD).
- **Ses clés d'ingestion** — une URL dédiée par clé, pour router et attribuer le trafic.
- **Sa configuration** — providers suivis, pricing table, règles (selon le palier).

**Pourquoi plusieurs workspaces ?**
- Séparer **dev / staging / prod**.
- Séparer **plusieurs apps** ou **plusieurs clients** (agence, freelance multi-missions).
- En entreprise : séparer **les équipes / business units** (chacune son board, son chargeback).

---

## 3. Clé d'ingestion — l'unité d'attribution

C'est le point clé pour savoir **qui consomme quoi**.

- À la création d'un workspace, l'utilisateur génère une ou plusieurs **clés d'ingestion**.
- Chaque clé = **une URL d'ingestion dédiée** (ex. `https://ingest.<nous>.com/w/<workspace_id>/<key_id>`) + un secret.
- On distribue **une clé par membre ou par machine** → chaque event remonte avec l'identité de l'émetteur → attribution fine par utilisateur dans le board.
- Le proxy installé sur la machine est configuré avec **cette clé** : il POST les events vers l'URL → ils atterrissent dans le bon workspace, attribués au bon membre.
- Clés **révocables / rotables** indépendamment (un poste quitte l'équipe → on révoque sa clé, rien d'autre ne casse).

**Self-serve (Produit 1) :** l'utilisateur copie-colle sa clé dans la config proxy de chaque machine. Équipe de 3 = 3 clés = 3 setups, mais attribution propre par personne.

**Entreprise (Produit 2) :** **un seul proxy posé derrière le VPN** voit le trafic de tout le parc — rien à installer poste par poste. L'identité de chaque poste/utilisateur (AD) est résolue côté proxy → attribution automatique à l'échelle. Le GPO ne sert qu'à pousser le certificat CA aux postes (MITM TLS).

---

## 4. Onboarding self-serve (le parcours "créer un projet")

1. L'utilisateur s'inscrit → un **compte (org)** est créé (palier Free par défaut).
2. Il **crée un workspace** (son "projet").
3. Il génère une **clé d'ingestion** → reçoit **l'URL dédiée + la config proxy** à copier.
4. Il installe le proxy sur sa machine avec cette config.
5. Ses appels LLM passent par le proxy → events POST vers l'URL → **remontent dans le board de son workspace**, attribués à lui.
6. Pour un collègue : nouvelle clé, même workspace → refaire le setup sur sa machine.

> Le quota du **compte** (users distincts, tokens, rétention 7j en Free) borne l'ensemble. Atteindre la limite = invitation à passer Starter, puis — pour couvrir tout un parc sans refaire l'install poste par poste — à l'Entreprise (un seul proxy derrière le VPN).

---

## 5. Mapping sur le modèle de données

| Entité | Clé | Lien |
|--------|-----|------|
| `account` (org) | `account_id` | porte `plan`, quotas, billing |
| `workspace` | `workspace_id` | `account_id` (FK) |
| `ingestion_key` | `key_id` | `workspace_id` (FK), `member_id`, `secret_hash`, `revoked_at` |
| `member` | `member_id` | `account_id`, rôle (RBAC) |
| `event` (cf. PRD §8) | — | `workspace_id`, `user_id` (résolu via la clé), `org_id = account_id` |

> Cohérent avec le schéma PRD : `events.org_id` = `account_id`. On ajoute `workspace_id` sur `events` pour l'isolation projet, et la résolution `clé → member` donne le `user_id` (remplace/complète le header `X-User-Id` du FR3).

---

## 6. Récap analogie GCP

| Nous | GCP |
|------|-----|
| Compte (org) — facturation, quota | Organization + Billing account |
| Workspace — projet isolé | Project |
| Clé d'ingestion par membre/machine | Service account / API key |
| URL d'ingestion dédiée | Endpoint + credentials du service account |
| Palier (Free → Enterprise) | Plan de facturation |
