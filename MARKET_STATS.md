# Stats marché — appui business plan (Aery)

> Données sourcées pour appuyer les ICP et le marché. Chiffres tiers (2025-2026). À recouper / mettre à jour avant usage investisseur. Les fourchettes reflètent des sources qui ne s'accordent pas toujours.

---

## 1. VPN / réseau centralisé par taille d'entreprise (appui frontière ICP)

La question : « à partir de combien d'employés une entreprise a-t-elle une connexion centralisée (VPN) ? » → c'est notre frontière self-serve / entreprise.

| Stat | Valeur | Source |
|------|--------|--------|
| Organisations utilisant un VPN pro | **93%** | sqmagazine / OpenVPN trends 2025 |
| Orgs **> 500 employés** utilisant un VPN | **78%+** | sqmagazine 2025 |
| **SMB 20-500 employés** utilisant un VPN (remote access) | **71%** | OpenVPN × TechTarget ESG |
| Orgs avec ≥ 3 gateways VPN globaux | 41% | windscribe 2025 |
| Bascule firewall basique → managé | **déclenchée entre 5 et 25 users** (un déclencheur franchi) | IT GOAT / NetTech |

**Lecture pour Aery :**
- Le VPN est **quasi-universel dès ~20 employés** (71% des 20-500 pers). Donc l'infra nécessaire à notre proxy existe **très tôt**.
- La vraie frontière n'est **pas** « quand le VPN apparaît » (il est là tôt) mais **« quand les installs manuelles ne scalent plus »** — et les sources situent ce basculement (firewall basique → managé) **entre 5 et 25 users**.
- → Conforte notre règle **>25 users → Business** : à ce stade, la boîte a déjà un VPN ET le setup manuel devient pénible. La bascule est mûre.

---

## 2. Shadow AI (appui pilier sécurité / valeur entreprise)

| Stat | Valeur | Source |
|------|--------|--------|
| Orgs avec des employés utilisant de l'IA non sanctionnée | **98%** | UpGuard / Reco 2025 |
| Employés utilisant des outils IA non approuvés | **~50%** (jusqu'à 80%+ selon sources) | ISC2 / UpGuard 2025 |
| Employés accédant à l'IA via comptes **perso / non gérés** | **47%** | Reco State of Shadow AI 2025 |
| Orgs soupçonnant un usage de GenAI public interdit | 69% | Reco 2025 |
| Coût moyen d'une fuite liée au Shadow AI | **4,2 M$** | programs.com / IBM-type 2025 |
| Orgs ayant une politique de sécurité IA | seulement **18%** | redteampartner 2025 |

**Lecture pour Aery :** le Shadow AI est **massif (98% des orgs)** et **mal couvert (18% ont une politique)**. Le pilier Shadow AI + le re-routing perso/pro adressent un angle mort quasi universel. Le **47% via comptes perso** valide l'angle « mélange perso/pro » que le proxy capte par construction.

---

## 3. Marché IA entreprise (appui TAM)

| Stat | Valeur | Source |
|------|--------|--------|
| Dépense GenAI entreprise 2025 | **23 Md$** (×4 vs 2023) | Menlo Ventures 2025 |
| Marché Enterprise GenAI 2025 → 2032 | 4 Md$ → **42,3 Md$** (CAGR 40%) | ResearchAndMarkets |
| Dépense IA mondiale 2026 (toutes IA) | **~2,5 Bn$** (trillion) | Gartner / CIO Dive |
| Marché Enterprise AI 2026 → 2031 | 115 Md$ → 273 Md$ (CAGR 19%) | Mordor / ResearchNester |
| ROI moyen GenAI | 3,7× par 1$ investi | IDC / Microsoft |
| Initiatives IA livrant le ROI attendu | seulement **25%** | IBM CEO study 2025 |

**Lecture pour Aery :** la dépense IA explose (23 Md$ GenAI entreprise, ×4 en 2 ans) mais **seulement 25% des initiatives atteignent le ROI** → besoin criant de visibilité + optimisation des coûts = notre proposition cœur. Notre TAM ~12 Md€ (gouvernance + sécurité IA) est un sous-segment crédible de ce marché.

---

## 4. Synthèse — les 3 chiffres pour le pitch

1. **98% des entreprises ont du Shadow AI, 18% ont une politique** → angle mort massif, non couvert.
2. **71-78% des entreprises ont un VPN** (dès ~20 employés) → l'infra pour déployer notre proxy existe déjà.
3. **23 Md$ de dépense GenAI entreprise, 25% seulement atteignent le ROI** → la douleur coût/optimisation est réelle et chiffrable.

---

## Sources

- VPN : [SQ Magazine — VPN Statistics 2026](https://sqmagazine.co.uk/vpn-statistics/) · [OpenVPN — VPN Trends](https://blog.openvpn.net/vpn-trends) · [Windscribe — VPN Statistics 2023-2025](https://windscribe.com/blog/vpn-statistics-trends/) · [IT GOAT — Firewall Rules for SMB](https://www.itgoat.com/blog/firewall-rules-best-practices-for-small-business-networks/)
- Shadow AI : [UpGuard — State of Shadow AI](https://www.upguard.com/resources/the-state-of-shadow-ai) · [Reco — 2025 State of Shadow AI Report](https://www.reco.ai/state-of-shadow-ai-report) · [ISC2 — Shadow AI on the Rise](https://community.isc2.org/t5/Industry-News/Shadow-AI-on-the-Rise-50-of-Employees-Using-Unapproved-AI-Tools/td-p/79019) · [RedTeam Partner — Shadow AI Enterprise Risk](https://redteampartner.com/blog/shadow-ai-enterprise-risk/)
- Marché IA : [Menlo Ventures — State of GenAI in the Enterprise 2025](https://menlovc.com/perspective/2025-the-state-of-generative-ai-in-the-enterprise/) · [Gartner — AI Spending 2026](https://www.gartner.com/en/newsroom/press-releases/2026-1-15-gartner-says-worldwide-ai-spending-will-total-2-point-5-trillion-dollars-in-2026) · [CIO Dive — Global AI spend 2026](https://www.ciodive.com/news/global-AI-spend-2026/820656/) · [Mordor — Enterprise AI Market](https://www.mordorintelligence.com/industry-reports/enterprise-ai-market)
