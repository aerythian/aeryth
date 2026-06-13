# ICP — Profils clients idéaux (Aery)

> Trois ICP, deux produits. La frontière n'est pas marketing : elle découle d'une contrainte technique de déploiement du proxy. Ce document définit chaque ICP de façon complète (firmographie, persona, déclencheur, douleur, JTBD, critères d'achat, anti-ICP, positionnement).

---

## 0. Pourquoi trois ICP et pas un seul

Le proxy Aery s'installe **après la sortie réseau** (egress). Comment on le déploie change radicalement selon la taille de l'organisation :

- **Petit** (solo, petite équipe) → install **manuelle, par machine**. Marche, mais ne scale pas (N machines = N setups).
- **Grand** (entreprise) → **un seul proxy posé derrière le VPN** ; le trafic de tout le parc passe par lui automatiquement, sans toucher chaque poste (le GPO ne pousse que le certificat CA).

Cette rupture de déploiement crée deux produits (Self-serve / Entreprise) et trois ICP. **ICP-1 et ICP-2 adoptent le produit self-serve (PLG) ; ICP-3 achète le produit entreprise.**

| | ICP-1 · Dev curieux | ICP-2 · Petite équipe tech | ICP-3 · L'entreprise |
|---|---------------------|----------------------------|----------------------|
| **Produit** | Self-serve (Free) | Self-serve (Starter) | Entreprise (Business / Enterprise) |
| **Déploiement** | Proxy local, sa machine | Proxy par machine, ×N manuels | 1 proxy derrière le VPN, tout le parc |
| **Qui paie** | Personne (free) | Le lead (CB) | DSI/CISO/Finance (bon de commande) |
| **Valeur cœur** | Voir ma conso | Voir + optimiser l'équipe | Gouverner + optimiser + se conformer |
| **Rôle dans la GTM** | Acquisition virale, top of funnel | Première monétisation, PLG | Gros contrats, expansion |

---

## 1. ICP-1 — « Le dev curieux » (acquisition / Free)

### Firmographie
- **Taille org :** 1 personne (solo) à très petite structure, pas d'infra réseau centralisée.
- **Type :** développeur indépendant, freelance IA, indie hacker, étudiant avancé, side-projects.
- **Géo / secteur :** indifférent ; là où il y a du code qui appelle des LLM.
- **Stack :** appelle directement les APIs (OpenAI, Anthropic, OpenRouter…) depuis ses scripts/apps.

### Persona
- **Qui :** un dev technique qui consomme des LLM pour ses projets.
- **Sophistication :** élevée techniquement, sait configurer un proxy / une variable `HTTP_PROXY`.
- **Budget :** ~0. N'achète pas, teste.

### Déclencheur (trigger)
- « Ma facture OpenAI/Anthropic a doublé ce mois-ci, je ne sais pas pourquoi. »
- Curiosité : « Quels modèles je consomme vraiment, combien ça coûte par projet ? »
- Découverte via : Product Hunt, GitHub, Reddit/HN, bouche-à-oreille dev.

### Douleur
- Aucune visibilité fine sur **sa propre** conso LLM (les dashboards providers sont frustes, par clé, pas par projet/usage).
- Pas de vue cross-provider unifiée.

### Job-to-be-done
> « Quand je développe avec des LLM, je veux voir clairement ce que je consomme (tokens, coût, modèle, CO₂) par projet, pour comprendre et maîtriser ma dépense — sans installer une usine à gaz. »

### Critères d'adoption (ce n'est pas un achat, c'est une activation)
- Setup en quelques minutes (créer un workspace → copier l'URL+clé → lancer le proxy).
- Gratuit, sans carte bancaire.
- Valeur immédiate dès le premier appel LLM (« je vois mon coût en < 5s »).

### Ce qu'il obtient (Free)
- **Visibilité seule** : conso models / tokens / coût / CO₂, son board.
- **Pas** d'optimisation, pas de Shadow AI, pas d'alertes, rétention 7 jours, 1 workspace, quota tokens.

### Anti-ICP (à NE PAS cibler ici)
- Non-techniques qui ne savent pas configurer un proxy.
- Quelqu'un qui cherche déjà de la gouvernance d'équipe (→ ICP-2/3).

### Rôle stratégique
- **Carburant du funnel.** Coût de service quasi nul (metadata-only, rétention courte). Crée l'habitude et la preuve de valeur. Convertit vers ICP-2 dès qu'il travaille en équipe.

---

## 2. ICP-2 — « La petite équipe tech » (première monétisation / Starter)

### Firmographie
- **Taille org :** ~3 à 25 personnes. Startup, petit studio, agence, scale-up early.
- **Infra réseau :** VPN naissant ou inexistant ; pas encore de parc Windows géré par GPO.
- **Secteur :** boîtes tech / produit qui intègrent l'IA dans leur produit ou leur dev quotidien.
- **Usage LLM :** plusieurs personnes, plusieurs apps, conso qui grimpe vite.

### Persona (l'acheteur = l'utilisateur)
- **Qui :** Lead dev, CTO de startup, head of engineering, fondateur technique.
- **Mandat :** responsable du coût et de la fiabilité de la stack IA de l'équipe.
- **Budget :** discrétionnaire, paie à la carte (quelques dizaines à centaines d'€/mois sans validation lourde).
- **Sensibilité :** veut du concret, allergique aux usines à gaz et aux cycles de vente.

### Déclencheur
- « Notre conso LLM d'équipe explose, qui consomme quoi ? »
- « Je veux poser des alertes budget avant de me faire surprendre. »
- « On commence à avoir plusieurs apps en prod, il me faut une vue par projet. »

### Douleur
- Conso éparpillée entre plusieurs membres / clés / providers → **pas d'attribution** ni de vue d'équipe.
- Aucune **optimisation** : on paie GPT-4 là où un modèle moins cher suffirait, sans le savoir.
- Pas d'alerte → mauvaise surprise en fin de mois.

### Job-to-be-done
> « Quand mon équipe consomme de l'IA, je veux voir qui consomme quoi et où on gaspille, recevoir des alertes budget, et savoir comment dépenser moins — sans déployer un outil d'entreprise lourd. »

### Critères d'achat
- **Optimisation** (reco de modèle moins cher, détection de gaspillage) = la raison de payer.
- Attribution par membre (clé par personne/machine).
- Alertes budget, export, multi-équipe léger.
- Prix transparent, self-serve, annulable.

### Ce qu'il obtient (Starter, ~49 €/mois)
- Tout le Free **+ optimisation**, alertes budget, export CSV, rétention 30j, multi-workspace, jusqu'à 25 users.

### Limite qui pousse vers ICP-3 (la règle : >25 users → Business)
- **Le setup manuel par machine devient ingérable au-delà de ~25 postes.** Refaire la config sur chaque machine ne passe plus → bascule vers le produit Entreprise (Business), que la boîte ait 30 ou 100 employés.
- Le déclencheur n'est **pas un nombre d'employés**, c'est « le setup manuel ne scale plus ». Le déploiement GPO devient possible dès qu'un VPN / parc géré existe (souvent vers ~100 pers), mais on passe Business **dès >25 users** pour ne laisser aucun trou entre les paliers.

### Anti-ICP
- Entreprise qui a besoin de gouvernance/conformité dès le départ (→ ICP-3 directement).
- Équipe non-technique sans capacité de setup.

### Rôle stratégique
- **Première monétisation PLG.** Valide le willingness-to-pay sur l'optimisation. Sert de référence / cas d'usage pour remonter vers l'entreprise.

---

## 3. ICP-3 — « L'entreprise » (gros contrats / Business & Enterprise)

### Firmographie
- **Taille org :** de ~25 users actifs (où le setup manuel craque) à plusieurs milliers d'employés. Sweet spot : ≥ ~100 (le VPN/GPO existe déjà).
- **Infra réseau :** **VPN d'entreprise + parc Windows géré (Active Directory / GPO)** ou SASE/CASB en place. C'est la condition technique qui rend le déploiement de masse possible (et qui se généralise vers ~100 pers).
- **Secteur :** prioritairement régulés / sensibles (banque, assurance, santé, secteur public, industrie, conseil) où AI Act + RGPD mordent fort. Mais tout grand compte adoptant l'IA est concerné.
- **Maturité IA :** adoption en cours, usage non gouverné, Shadow AI présent.

### Personas (acheteur ≠ utilisateurs)
- **Champion / acheteur technique :** DSI, RSSI/CISO, responsable plateforme/sécurité réseau.
- **Acheteur économique :** Finance (chargeback), Direction.
- **Bloqueur / validateur :** DPO (conformité du dispositif lui-même), CSE (consultation).
- **Utilisateurs finaux :** tous les employés (ne décident pas, mais leur expérience compte — transparence, fail-open).

### Déclencheurs
- **Réglementaire :** mise en conformité AI Act / audit sécurité → budget gouvernance débloqué.
- **Sécurité :** soupçon ou incident de **Shadow AI** / fuite de données via une IA non approuvée.
- **Coût :** facture IA en forte hausse, demande de **chargeback** par département (Finance).
- **Gouvernance :** « on ne sait pas quelles IA nos employés utilisent ni ce qu'ils y mettent. »

### Douleurs
- Surface de risque IA non maîtrisée (Shadow AI = exfiltration potentielle).
- Coûts IA opaques, impossibles à imputer par BU.
- Pression de conformité (AI Act, RGPD, CSE) sans outillage dédié.
- Mélange perso/pro sur les comptes entreprise.

### Job-to-be-done
> « En tant qu'entreprise qui adopte l'IA, je veux gouverner et optimiser tout l'usage IA de mon parc — voir, attribuer, maîtriser le Shadow AI et rester conforme — déployé à l'échelle sans toucher chaque poste, et désactivable instantanément si besoin. »

### Critères d'achat
- **Un seul proxy derrière le VPN couvre tout le parc** (le différenciateur décisif vs N installs self-serve). Le GPO ne sert qu'à pousser le certificat CA.
- **Optimisation à l'échelle** + chargeback par département + attribution par équipe.
- **Shadow AI actif** (inventaire, risk scoring, block/redirect).
- **Conformité (cf. PRD §6, FR12-13)** : console DPO, DPIA gate, kill-switch contenu < 5s, cloison DPO, transparence salarié.
- Fail-open absolu (ne jamais casser le trafic LLM).

### Ce qu'il obtient
- **Business (390 €/mois + 5 €/siège)** : 1 proxy couvre tout le parc, Shadow AI actif, attribution par équipe, chargeback, rétention 13 mois, multi-providers.
- **Enterprise (sur devis)** : + console DPO / compliance complète (classification perso/pro RAG, re-routing, DPIA gate, kill-switch, cloison DPO).

### Anti-ICP
- Équipe ≤ 25 users où le setup manuel suffit encore (→ reste self-serve Starter).
- Org qui veut détourner l'outil vers de la **surveillance RH / performance** → usage interdit par finalité (cf. RGPD §6 du PRD), refus produit (cloison DPO).

### Rôle stratégique
- **Le revenu.** ARPA élevé (~35 k€/an Business, 250 k€+ Enterprise), expansion par sièges + modules conformité. Cycle plus long (vente directe), mais débloqué par la pression réglementaire.

---

## 4. Positionnement par produit (format Dunford)

### Produit 1 — Self-serve (ICP-1 / ICP-2)

> **Pour** les développeurs et petites équipes tech qui consomment des LLM
> **qui** n'ont aucune vue claire de leur conso et de leur gaspillage,
> **Aery est un** observatoire de consommation IA en self-service
> **qui les aide à** voir et réduire leur dépense LLM
> **en** capturant tout le trafic via un proxy (zéro instrumentation), attribuant par membre, et recommandant des optimisations
> **contrairement aux** dashboards isolés des providers ou aux SDK d'observabilité à instrumenter
> **Aery** s'installe en minutes, est cross-provider, et capte même les usages hors API.

### Produit 2 — Entreprise (ICP-3)

> **Pour** les DSI / CISO / DPO d'entreprises qui adoptent l'IA
> **qui** doivent gouverner un usage IA non maîtrisé sous pression AI Act / RGPD,
> **Aery est une** plateforme de gouvernance et d'analytics de l'usage IA
> **qui les aide à** voir, optimiser, sécuriser (Shadow AI) et rendre conforme tout l'usage IA du parc
> **en** posant un seul proxy derrière le VPN (tout le parc, sans toucher les postes ; CA poussé par GPO), avec compliance-by-design (kill-switch, cloison DPO, DPIA)
> **contrairement aux** CASB/DLP génériques (aveugles au LLM), aux SDK (ratent le Shadow AI), ou au statu quo (aucune visibilité)
> **Aery** capture 100% du trafic LLM egress y compris le Shadow AI, et fait de la conformité une fonctionnalité, pas un blocage.

---

## 5. Carte de conversion (le moteur de croissance)

```
ICP-1 (Free, viral)  →  ICP-2 (Starter, paie l'optimisation)  →  ICP-3 (Entreprise, 1 proxy/VPN + gouvernance)
  individu              petite équipe                              parc complet
  "je vois"             "je vois + j'optimise"                     "je gouverne + j'optimise + je me conforme"
```

- **Land** sur la visibilité gratuite (douleur immédiate, coût de service nul).
- **Expand** vers l'optimisation payante quand l'équipe grandit.
- **Convert** vers l'entreprise quand les installs manuelles ne scalent plus → un seul proxy derrière le VPN couvre le parc, et c'est là qu'est le budget gouvernance.

---

## 6. Hypothèses à valider (les plus structurantes)

1. **Le point où les installs manuelles ne scalent plus** (~>25 users) et bascule vers le proxy unique derrière le VPN. C'est la charnière du modèle — à valider par 2-3 entretiens CISO/DSI (presque toute entreprise a un VPN, donc la bascule est surtout une question de douleur du setup manuel, pas d'infra).
2. Willingness-to-pay d'ICP-2 sur l'**optimisation** (combien, vs gratuité de la visibilité).
3. Capacité réelle d'ICP-1 à faire le setup proxy seul (friction d'onboarding self-serve).
4. Cycle de vente et critère d'achat n°1 d'ICP-3 (conformité vs coût vs sécurité — lequel débloque le budget).
