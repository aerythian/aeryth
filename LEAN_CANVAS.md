# Lean Canvas — Enterprise AI Governance & Analytics Platform

**Produit :** Plateforme de gouvernance et analytics de l'usage IA en entreprise
**Approche :** Forward proxy réseau (Docker) + détection Shadow AI + RAG classification perso/pro
**Version :** v3.1 · 2026-06-13 · Hackathon 48h

---

## 1. Problème

Les entreprises adoptant l'IA font face à trois angles morts :

- **Coût :** aucune visibilité unifiée sur la consommation LLM. Chaque provider (Anthropic, OpenAI, Google, Azure) a son dashboard isolé.
- **Shadow AI :** les employés utilisent des dizaines d'outils IA non approuvés (ChatGPT perso, extensions navigateur, SaaS tiers) → risque de fuite de données, non-conformité, dépenses cachées. C'est la surface d'attaque numéro 1.
- **Mélange perso/pro :** sur les outils entreprise, les employés mêlent usage professionnel et personnel → questions de coût, de conformité et de finalité du compte entreprise.

**Alternatives existantes :** dashboards provider isolés, SDK d'instrumentation (qui rate le Shadow AI par définition), ou rien du tout.

---

## 2. Segments clients

- **DSI / CISO** — gouverner l'usage IA, réduire la surface de risque. Succès : inventaire complet, Shadow AI sous contrôle.
- **Finance** — imputer les coûts par département (chargeback). Succès : export automatisé par centre de coûts.
- **Security / Network** — voir le trafic IA egress, détecter l'exfiltration. Succès : vue par provider/destination + alertes DLP.
- **DPO (Data Protection Officer)** — garantir la conformité RGPD du dispositif lui-même. Succès : DPIA, registre, finalités tracées, droits respectés.
- **Team Lead** — optimiser conso/modèle de ses apps.
- **Employé** — connaître sa conso, comprendre les règles (vue self-service + transparence).

**Early adopters :** entreprises sous AI Act / audit de sécurité 2025-2026, où la gouvernance IA devient obligatoire.

---

## 3. Proposition de valeur unique

**"Gouvernance IA complète, Shadow AI inclus, compliance-by-design."**

100% du trafic LLM egress capturé sans instrumenter les applications. La conformité RGPD est intégrée dès la conception, pas ajoutée après coup.

**High-concept pitch :** le pare-feu de gouvernance pour l'usage IA en entreprise.

---

## 4. Solution

- **Forward proxy réseau (TypeScript, Docker)** — intercepte le trafic egress LLM, zéro instrumentation des apps. Déploiement instantané.
- **Analytics de consommation** — tokens, coût, CO2, modèle, provider, par utilisateur / équipe / app.
- **Détection Shadow AI** — inventaire des outils IA détectés (approuvé / shadow / inconnu) + risk scoring par outil.
- **RAG classification perso/pro** — pipeline qui classe chaque prompt (pro / perso / ambigu) avec confiance et citations vers la charte ; re-routing (allow / warn / redirect / block).
- **Console DPO** — modes de traitement, gate DPIA, kill-switch full-content < 5s, registre des traitements.

---

## 5. Canaux

- Vente directe DSI / CISO, programme design partners.
- Partenaires conformité / cabinets RGPD.
- Déploiement self-serve via `docker-compose` (stack complète en < 2 min).

---

## 6. Sources de revenus

- **SaaS B2B** par siège ou volume de tokens analysés.
- **Tier conformité** — console DPO, templates DPIA, registre des traitements.
- **Add-on Shadow AI / DLP** pour les besoins enterprise sécurité.

---

## 7. Structure de coûts

- Infra proxy + PostgreSQL (dimensionné pour 10k req/s egress).
- Pinecone managé (store vectoriel pour le corpus charte + golden set).
- API embeddings + LLM-judge (Claude) pour le pipeline RAG.
- R&D : maintien du catalogue de signatures Shadow AI.
- Conseil RGPD / production des DPIA.

---

## 8. Métriques clés

- **Capture rate > 98%** · latence proxy ajoutée **p95 < 20ms** (guardrails).
- **Classification :** précision ≥ 85%, taux de faux "perso" < 5% (un faux positif bloque un usage pro légitime — critique).
- `shadow_tool_count` = nombre d'outils IA non approuvés détectés.
- Coût et CO2 par équipe / département (chargeback).
- `content_analysis_scope_coverage` — % du parc en mode content (surveiller la dérive d'intrusion).

---

## 9. Avantage déloyal

- **Proxy réseau vs SDK :** capte le Shadow AI que le SDK rate par définition. Capture exhaustive sans coopération des apps.
- **Compliance-by-design :** kill-switch full-content en < 5s, cloison technique DPO (empêche la réutilisation RH), gate bloquant DPIA + CSE + base légale à l'activation de l'analyse de contenu.
- **Privacy by design :** le RAG travaille sur des dérivés (embeddings, classification), pas sur le texte brut persisté.

---

## Tension centrale (RGPD)

Les piliers 1-2 (analytics metadata + Shadow AI) sont **défendables** : intérêt légitime, faible intrusion, finalité sécurité claire.

Le pilier 3 (classification perso/pro) **nécessite d'analyser le contenu des prompts** → bascule juridique majeure. Licite **uniquement si** : finalité sécurité/conformité (pas RH) + intérêt légitime balancé + DPIA + information des salariés + CSE consulté + minimisation (stocker la classification, pas le texte) + finalité restreinte.

**Défaut produit : metadata-only, analyse de contenu OFF.** Le passage en OFF est toujours autorisé sans condition ; le passage en ON est gaté.

> Ce document n'est pas un avis juridique.

---

## Storyline de démo (pitch)

1. `docker-compose up` → stack complète (proxy + apps mock + NestJS + Postgres + dashboard Next.js).
2. Une app fait un appel LLM **professionnel** via le proxy → event + classification `pro` → visible sur le dashboard en < 5s.
3. Accès à **claude.ai** (Shadow AI) → apparaît dans l'inventaire Shadow avec statut et risk score.
4. Un prompt clairement **personnel** → le RAG classe `perso` → re-routing `warn` déclenché et loggé.
5. **Console DPO** → montrer le gate : "activer le content-analysis exige base légale + DPIA + CSE".
6. **Punchline :** "gouvernance IA complète, Shadow AI inclus, compliance-by-design."

---

## Stack technique

| Couche | Choix MVP |
|--------|-----------|
| Proxy | TypeScript (`http-mitm-proxy` ou `node:http`/`tls`), Docker |
| Backend | NestJS (ingestion + cost + shadow scoring + RAG service + REST) |
| Frontend | Next.js 14 + Tailwind (Tremor/Recharts) |
| Base de données | PostgreSQL vanilla (agrégations time-series via SQL + vues) |
| Vectoriel | Pinecone managé |
| Embeddings | API (OpenAI / Voyage) |
| RAG | NestJS : Pinecone retrieve + LLM-judge (Claude), dense seul au MVP |
| Orchestration | docker-compose |
