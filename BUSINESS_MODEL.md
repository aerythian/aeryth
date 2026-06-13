# Business Model chiffré — Aery

> **Avertissement :** modèle bottom-up à hypothèses. Tous les chiffres sont des estimations à valider (benchmarks SaaS B2B sécurité/observabilité 2026). À ajuster avec des données réelles avant tout usage investisseur.
> Modèle : **freemium PLG (self-serve) → produit entreprise (1 proxy derrière le VPN)**. Triggers payants : **utilisateurs · tokens · historisation · optimisation**. Voir [ICP.md](ICP.md) et [WORKSPACE_CONCEPT.md](WORKSPACE_CONCEPT.md).

---

## 0. Deux produits, deux modes de déploiement (la vraie segmentation)

Ce n'est pas un produit à paliers, c'est **deux produits** qui répondent au même besoin à deux échelles. Ce qui les sépare = **comment le proxy est déployé.**

### Produit 1 — Self-serve / public (PLG, "cas d'usage n°1")

- L'utilisateur va sur le site, **crée un workspace** (un projet, cf. [WORKSPACE_CONCEPT.md](WORKSPACE_CONCEPT.md)).
- Il reçoit son **setup** : une **URL d'ingestion dédiée + une clé par membre/machine** + la config proxy.
- Il installe le proxy **par machine** ; les analytics remontent dans **son board**, attribués à lui.
- **Free = visibilité seule. Pas d'optimisation, pas de Shadow AI actif, pas de re-routing, pas de compliance.**
- Équipe de 3 personnes → on refait le setup **3 fois, une par machine**. Ça marche, mais c'est **manuel et ne scale pas**.

### Produit 2 — Entreprise (déployé derrière le VPN)

- Le proxy se place **derrière le VPN de l'entreprise**, sur la sortie réseau (egress).
- **Un seul proxy** posé sur la sortie réseau : le trafic de tout le parc passe par lui automatiquement — **rien à installer sur chaque poste**. La politique Windows / GPO sert uniquement à pousser le **certificat CA** (nécessaire au MITM TLS).
- Même besoin, à grande échelle, **+ les features payantes** : optimisation, Shadow AI actif, RAG perso/pro, console DPO / compliance.

### La ligne de fracture = le coût du déploiement, pas la taille en soi

| | Self-serve (Free/Starter) | Entreprise |
|---|---------------------------|------------|
| **Déploiement** | Proxy **sur chaque machine** (manuel, ×N) | **1 seul proxy** derrière le VPN (CA poussé par GPO) |
| **Scale** | Casse vite (N machines = N setups) | Des centaines de postes en une policy |
| **Ce que tu vois** | Tes propres usages | Org entière, par user/équipe |
| **Valeur** | Visibilité conso | Visibilité **+ optimisation + gouvernance + compliance** |

> **Le moat naturel :** une boîte de 200 personnes **ne peut pas** faire 200 installs manuelles. L'entreprise pose **un seul proxy derrière son VPN** → tout le parc remonte d'un coup. Le free, lui, ne scale pas *par construction* (une install par machine) — c'est voulu, pas une bridure artificielle.

> Phrase de pitch : **« Le free, c'est l'individu qui installe le proxy sur sa machine et voit sa conso. L'entreprise, c'est le même produit posé une fois derrière le VPN — un seul proxy couvre tout le parc — avec l'optimisation et la gouvernance en plus. »**

### Les 3 ICP (détail complet dans [ICP.md](ICP.md))

| ICP | Produit | Profil | Job-to-be-done | Acheteur = user ? |
|-----|---------|--------|----------------|-------------------|
| **ICP-1 · Le dev curieux** | Self-serve Free | Dev solo / indie / freelance IA | "Combien je dépense en LLM, sur quels modèles ?" | Oui (lui-même) |
| **ICP-2 · La petite équipe tech** | Self-serve Starter | Lead dev / CTO startup ≤ ~25 pers | "Visibilité conso de l'équipe + optimisation, sans usine à gaz" | Oui (le lead, paie carte) |
| **ICP-3 · L'entreprise** | Entreprise | DSI / CISO / Finance, >25 users (sweet spot ≥ ~100), parc Windows + VPN | "Gouverner l'IA sur tout le parc, optimiser le coût, maîtriser le Shadow AI, être conforme" | Non (acheteur ≠ users) |

---

## 1. Paliers & limites freemium

Quatre limites distinctes incitent au passage payant : **utilisateurs · tokens · historisation · fonctionnalités (optimisation)**. La règle simple : **le free montre, le payant optimise.**

| Palier | Produit | Cible | Prix | Users | Tokens/mois | Historisation | Fonctionnalités |
|--------|---------|-------|------|-------|-------------|---------------|------------------|
| **Free** | Self-serve | Dev solo (ICP-1) | **0 €** | 1 (ses usages) | ≤ 10 M | 7 jours | **Visibilité seule** : conso models / tokens / coût / CO2. Pas d'optimisation, pas de Shadow AI, pas d'alertes. |
| **Starter** | Self-serve | Petite équipe ≤25 (ICP-2) | **49 €/mois** | jusqu'à 25 | 100 M | 30 jours | + **optimisation** (reco modèle/coût) · alertes budget · export CSV · multi-workspace |
| **Business** | Entreprise (derrière VPN) | **>25 users** (ICP-3) | **390 €/mois** + 5 €/siège au-delà de 50 + usage | 50 inclus, puis 5 €/siège | 1 Md, puis 0,30 €/M | 13 mois | + **1 proxy couvre tout le parc** · Shadow AI actif (block/redirect) · attribution par équipe · chargeback · multi-providers |

> **Pas de trou 25-100 :** dès >25 users, l'install machine par machine ne scale plus → on passe **Business** (que la boîte ait 30 ou 100 employés). Le déclencheur est « les installs manuelles ne scalent plus », pas un nombre d'employés. Business démarre bas (390 €, 50 sièges inclus) et grandit au siège — une boîte de 30 paie ~390 €, une de 400 paie ~2 900 € (cf. §2b). Le passage au proxy unique derrière le VPN est immédiat dès qu'un VPN existe (quasi toujours).
| **Enterprise** | Entreprise (derrière VPN) | Grand compte | **sur devis** (≈ 4 000 €+/mois) | illimité, dégressif | négocié | 13 mois+ | + **Console DPO / Compliance** (RAG perso/pro, DPIA gate, kill-switch, audit chiffré, cloison DPO) · volume négocié |

**Les 4 leviers de limitation (où on marque la frontière) :**

1. **Utilisateurs** — Free = 1 (toi). Plusieurs personnes = installs manuelles répétées *et* dépassement → Starter, puis Entreprise (1 proxy derrière le VPN).
2. **Tokens** — Free ≤ 10 M/mois (quelques apps de dev). Un usage sérieux explose le quota → upgrade.
3. **Historisation** — Free = 7 jours ("voir ma conso récente"). Chargeback / audit / tendance = 13 mois → payant.
4. **Fonctionnalités (le levier clé)** — **l'optimisation est payante.** Le free dit *combien* tu dépenses ; le payant dit *comment dépenser moins* (reco de modèle moins cher, détection de gaspillage, re-routing). C'est la valeur pour laquelle on paie.

**Pourquoi ça marche :**
- Le free coûte quasi rien à servir (metadata-only, rétention 7j, pas de LLM-judge) → acquisition virale à coût marginal nul.
- Il crée la douleur visible ("tu brûles X €/mois en GPT-4 alors que Haiku suffirait") **sans donner la solution** → l'optimisation, c'est le palier payant.
- Le moat de déploiement (N installs manuelles vs 1 proxy derrière le VPN) fait que toute organisation qui veut couvrir son parc **doit** passer Entreprise — pas par bridage, par construction.

---

## 2. Unit economics

### 2a. Compte self-serve "Starter" (ICP-2)

Hypothèses : petite équipe ~10 actifs, ~80 M tokens/mois, paiement carte.

| Poste | Montant/mois |
|-------|--------------|
| Abonnement Starter | 49 € |
| **ARPA** | **49 € ≈ 588 €/an** |
| COGS (infra metadata, rétention 30j) | ~8 € |
| **Marge brute** | **~84%** |
| CAC (self-serve, acquisition organique/produit) | ~50 € |
| **Payback** | **~1,2 mois** |

> Le Starter n'est pas la marge — c'est le **rail de conversion** vers l'entreprise et la preuve de willingness-to-pay sur l'optimisation. Volume × marge élevée × CAC quasi nul.

### 2b. Compte entreprise "Business" (ICP-3)

Hypothèses : ETI, 50 sièges inclus, ~400 employés réels (350 sièges suppl.), conso ~1,2 Md tokens/mois, module Shadow AI + Console DPO activés.

| Poste | Calcul | Montant/mois |
|-------|--------|--------------|
| Forfait plateforme | base | 390 € |
| Sièges supplémentaires | 350 × 5 € | 1 750 € |
| Usage tokens | (1 200 − 1 000) M × 0,30 €/M | 60 € |
| Add-on Shadow AI/DLP | forfait | 500 € |
| Add-on Console DPO | forfait | 625 € |
| **ARPA (revenu/compte)** | | **≈ 3 325 €/mois ≈ 40 k€/an** |

> Une boîte plus petite paie beaucoup moins : 30 users = 390 € base seuls (sièges inclus) + usage + modules optionnels. Le revenu **grandit au siège**, sans marche brutale au passage Starter→Business.

**Coûts variables (COGS) par compte Business / mois :**

| Poste | Hypothèse | Montant |
|-------|-----------|---------|
| Infra proxy + Postgres | egress + stockage events | 180 € |
| Vectoriel (pgvector / Pinecone) | corpus + golden set | 70 € |
| Embeddings + LLM-judge (mode content) | ~30% des prompts analysés | 320 € |
| Support / success (alloué) | | 150 € |
| **COGS total** | | **720 €/mois** |

- **Marge brute :** (3 325 − 720) / 3 325 = **~78%** (sain ; monte avec l'échelle et la baisse du coût LLM-judge).
- **CAC estimé :** 6 000 € (vente directe DSI/CISO, cycle moyen). Enterprise réel : 20-40 k€.
- **LTV (Business) :** ~40 k€ × 0,78 × 5 ans = **~156 k€** → **LTV/CAC ≈ 26x** (optimiste ; viser ≥ 3x reste le plancher).
- **Payback CAC :** 6 000 € / (3 325 € × 0,78) ≈ **2,3 mois**.

---

## 3. Marché (mondial) — TAM / SAM / SOM

Approche top-down croisée bottom-up. Hypothèses à sourcer (Gartner/IDC dépense gouvernance IA & sécurité IA 2026).

| Niveau | Définition | Estimation | Méthode |
|--------|------------|------------|---------|
| **TAM** | Dépense mondiale gouvernance + sécurité de l'usage IA en entreprise | **~12 Md€/an** (2026, forte croissance) | Segment "AI governance/security" émergent ; recoupé avec DLP + CASB + LLM observability |
| **SAM** | Entreprises ≥ ~100 employés avec usage LLM significatif + egress maîtrisable | **~3 Md€/an** | ~25% du TAM (ETI/grands comptes déployables par GPO/VPN) |
| **SOM (3 ans)** | Part atteignable avec motion PLG self-serve + vente directe entreprise | **~30 M€ ARR** | ~1% du SAM ; voir trajectoire ci-dessous |

> Bottom-up de contrôle : ~600 comptes Business à 35 k€ + ~40 Enterprise à ~250 k€ ≈ 21 M€ + 10 M€, + base self-serve. Ordre de grandeur cohérent avec le SOM.

---

## 4. Trajectoire ARR (36 mois) — double moteur PLG + entreprise

Le revenu vient de l'entreprise ; le **volume self-serve** est l'entonnoir qui l'alimente.

| Période | Self-serve (free / payant) | Comptes entreprise | ARR | Hypothèse |
|---------|----------------------------|--------------------|-----|-----------|
| **Fin An 1** | ~3 000 free / ~120 Starter | ~15 Business, 2 Enterprise | **~1,1 M€** | Lancement self-serve viral → premiers comptes entreprise via design partners |
| **Fin An 2** | ~12 000 free / ~500 Starter | ~90 Business, 10 Enterprise | **~6,5 M€** | Funnel PLG mature + sales entreprise structurée |
| **Fin An 3** | ~30 000 free / ~1 200 Starter | ~280 Business, 45 Enterprise | **~22 M€** | Expansion modules (NRR > 115%) + conversion self-serve → entreprise |

**Le moteur de conversion :**

```
Free (viral, ICP-1)  →  Starter (paie l'optimisation, ICP-2)  →  Entreprise (1 proxy/VPN + gouvernance, ICP-3)
   ~coût nul              marge ~84%, rail de preuve              le revenu (ARPA 40k–250k €)
```

**Leviers clés :**
- **PLG bottom-up** : le free s'installe seul, coûte ~0, génère du volume et des leads entreprise (un dev qui aime → recommande en interne).
- **Conversion par friction de déploiement** : l'équipe qui grossit ne peut plus faire une install par machine → bascule entreprise (1 proxy derrière le VPN couvre tout).
- **NRR > 115%** : expansion sièges + activation modules (Shadow AI, classification perso/pro) sur la base entreprise installée.
- **Gouvernance comme accélérateur de deal** : le besoin de maîtriser le Shadow AI et de cadrer l'usage débloque le budget côté DSI/CISO.

---

## 5. Coûts fixes / structure (indicatif An 1-2)

| Poste | An 1 | An 2 |
|-------|------|------|
| R&D (proxy, RAG, catalogue Shadow AI, déploiement GPO) | 60% des charges | 50% |
| Sales & Marketing (PLG + sales entreprise) | 20% | 30% |
| G&A + conseil RGPD | 20% | 20% |

- Points d'attention coût : maintien du **catalogue de signatures Shadow AI** (R&D continue) et coût **LLM-judge** du mode content (variabilise avec scope_coverage — à surveiller).

---

## 6. Sensibilités à tester

| Variable | Impact | Risque |
|----------|--------|--------|
| **Seuil VPN/GPO (~100 employés)** | Définit la frontière self-serve/entreprise | Si le seuil réel est plus haut, le SAM entreprise se réduit |
| Taux de conversion Free → Starter → Entreprise | Tout le moteur PLG | Conversion faible = volume sans revenu |
| % parc en mode content (RAG) | ↑ revenu module mais ↑ COGS LLM | Marge si scope_coverage explose sans pricing aligné |
| Churn / NRR | LTV très sensible | Un churn 15% divise la LTV par ~2 |
| CAC grand compte | Cycle long DSI/CISO | 6 k€ optimiste ; Enterprise réel 20-40 k€ |
| Prix usage tokens | Compétition observability (Helicone, Langfuse) | Pression baissière sur le €/M tokens |

---

## Hypothèses à valider (avant usage investisseur)

1. **Le seuil ~100 employés** (apparition d'un VPN / parc Windows GPO exploitable) — la charnière de tout le modèle.
2. Taux de conversion Free → Starter → Entreprise.
3. Willingness-to-pay d'ICP-2 sur l'**optimisation**.
4. Taille réelle du marché "AI governance" 2026 (source analyste).
5. CAC réel par segment (self-serve vs vente directe vs Enterprise).
6. Coût LLM-judge réel selon le % de prompts en mode content.
7. Concurrence pricing (CASB, LLM observability, DLP).
