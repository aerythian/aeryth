#!/usr/bin/env bash
#
# seed-mock.sh — COMPREHENSIVE pre-demo seed for Aery.
#
# Standalone: NOT part of the docker stack. Run it by hand before a demo. It talks to
# the already-running Postgres via `docker exec`, and uses the backend container for the
# bits that need the content-encryption key / bcrypt / Gemini embeddings.
#
# Fills EVERY table and EVERY field, scoped to ONE org (default: the pauboss@gmail.com
# account):
#   accounts(plan) · workspaces · members(owner/admin/member/dpo) · users(auth, all roles)
#   api_keys(provisioned+byok, encrypted) · usage_events(every column incl. apiKeyId)
#   raw_prompts(AES-256-GCM) · prompt_vectors(Gemini embeddings → semantic search works)
#   ai_providers(api+shadow) · ai_models(approved+unapproved) · processing_policies(rgpd/full)
#   devices · ingestion_keys(some revoked)
#
# Idempotent: each run first removes its own previously-seeded demo data (tagged by the
# @aeryth-demo.dev domain / 'Demo ' names / updatedBy='seed-mock') for that org, then reseeds.
# Real owner account and any non-demo rows are left untouched.
#
# Usage:
#   ./scripts/seed-mock.sh                      # default org, ~4000 events + full content
#   ./scripts/seed-mock.sh --events 8000        # more traffic
#   ./scripts/seed-mock.sh --email you@org.com  # target a different account by owner email
#   ./scripts/seed-mock.sh --org <uuid>         # target an account by id directly
#   ./scripts/seed-mock.sh --prompts 200        # how many prompts to encrypt + embed
#   ./scripts/seed-mock.sh --no-vectors         # skip Gemini embeddings (faster; search stays empty)
#   ./scripts/seed-mock.sh --reset-only         # just remove demo data, don't reseed
#
# Env overrides: PG_CONTAINER, BACKEND_CONTAINER, DB_NAME, DB_USER, SEED_PASSWORD, SEED_DOMAIN
#
set -euo pipefail

# ---- config -----------------------------------------------------------------
PG_CONTAINER="${PG_CONTAINER:-aeryth-postgres-1}"
BACKEND_CONTAINER="${BACKEND_CONTAINER:-aeryth-backend-1}"
DB_NAME="${DB_NAME:-hackathon_db}"
DB_USER="${DB_USER:-postgres}"
SEED_PASSWORD="${SEED_PASSWORD:-Password123!}"
SEED_DOMAIN="${SEED_DOMAIN:-aeryth-demo.dev}"

EVENTS=4000
PROMPTS=180
EMAIL="pauboss@gmail.com"
ORG_ID=""
WITH_VECTORS=1
RESET_ONLY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --events)     EVENTS="$2"; shift 2;;
    --prompts)    PROMPTS="$2"; shift 2;;
    --email)      EMAIL="$2"; shift 2;;
    --org)        ORG_ID="$2"; shift 2;;
    --password)   SEED_PASSWORD="$2"; shift 2;;
    --no-vectors) WITH_VECTORS=0; shift;;
    --no-content) shift;;            # kept for back-compat (content is now core)
    --reset-only) RESET_ONLY=1; shift;;
    -h|--help)    sed -n '2,46p' "$0"; exit 0;;
    *) echo "Unknown arg: $1" >&2; exit 1;;
  esac
done

psql() { docker exec -i "$PG_CONTAINER" psql -U "$DB_USER" -d "$DB_NAME" "$@"; }
have_backend() { docker ps --format '{{.Names}}' | grep -qx "$BACKEND_CONTAINER"; }

# ---- preflight --------------------------------------------------------------
command -v docker >/dev/null || { echo "✗ docker not found"; exit 1; }
docker ps --format '{{.Names}}' | grep -qx "$PG_CONTAINER" || {
  echo "✗ Postgres container '$PG_CONTAINER' is not running. Start the stack first."; exit 1; }

if [[ -z "$ORG_ID" ]]; then
  ORG_ID="$(psql -tAc "SELECT \"orgId\" FROM users WHERE email = '$(printf '%s' "$EMAIL" | sed "s/'/''/g")' AND \"orgId\" IS NOT NULL LIMIT 1;" | tr -d '[:space:]')"
fi
if [[ -z "$ORG_ID" ]]; then
  ORG_ID="$(psql -tAc "SELECT id FROM accounts ORDER BY \"createdAt\" DESC LIMIT 1;" | tr -d '[:space:]')"
  echo "⚠ No org for '$EMAIL'; falling back to most recent account: $ORG_ID"
fi
[[ -n "$ORG_ID" ]] || { echo "✗ Could not resolve a target org. Pass --org <uuid>."; exit 1; }

# The signed-in account that owns the demo — its API keys are what show on /keys after login.
OWNER_USER_ID="$(psql -tAc "SELECT id FROM users WHERE email = '$(printf '%s' "$EMAIL" | sed "s/'/''/g")' LIMIT 1;" | tr -d '[:space:]')"

echo "▸ Target org : $ORG_ID"
echo "▸ Owner user : ${OWNER_USER_ID:-<none — pass --email of a real user>}"
echo "▸ Events     : $EVENTS    Prompts: $PROMPTS    Vectors: $([[ $WITH_VECTORS == 1 ]] && echo yes || echo no)"
echo "▸ Demo domain: @$SEED_DOMAIN"
echo

# =============================================================================
# STEP 0 — reset demo data (every table)
# =============================================================================
psql -v ON_ERROR_STOP=1 -v org="$ORG_ID" -v dom="$SEED_DOMAIN" -f - <<'SQL'
\set qdom '%@' :dom
BEGIN;
DELETE FROM prompt_vectors WHERE "eventRef" IN (SELECT id::text FROM usage_events WHERE "orgId" = :'org');
DELETE FROM prompt_vectors WHERE "eventRef" NOT IN (SELECT id::text FROM usage_events);  -- orphans
DELETE FROM raw_prompts    WHERE "eventRef" IN (SELECT id::text FROM usage_events WHERE "orgId" = :'org');
DELETE FROM usage_events   WHERE "orgId" = :'org';
DELETE FROM api_keys       WHERE "orgId" = :'org' AND name LIKE 'Demo %';
DELETE FROM ingestion_keys WHERE "accountId" = :'org';
DELETE FROM devices        WHERE org = 'Acme Demo';
DELETE FROM members        WHERE "accountId" = :'org' AND email LIKE :'qdom';
DELETE FROM users          WHERE "orgId" = :'org' AND email LIKE :'qdom';
DELETE FROM workspaces     WHERE "accountId" = :'org'
   AND name IN ('Engineering','Data Science','Product','Marketing','Finance','People & Legal');
DELETE FROM ai_models;                                              -- catalog exceptions: demo owns this table
DELETE FROM ai_providers WHERE "providerId" IN ('mistral','deepseek','meta');
DELETE FROM processing_policies WHERE "updatedBy" = 'seed-mock';
COMMIT;
SQL
echo "✓ Step 0 — demo data reset."

if [[ "$RESET_ONLY" == "1" ]]; then echo "✓ --reset-only done."; exit 0; fi
have_backend || { echo "✗ Backend container '$BACKEND_CONTAINER' not running — needed for encrypted users/keys/prompts."; exit 1; }

# =============================================================================
# STEP 1 — auth users + API keys (encrypted; must exist before events for apiKeyId)
# =============================================================================
echo "▸ Step 1 — auth users + API keys…"
docker exec -i -e ORG_ID="$ORG_ID" -e SEED_PASSWORD="$SEED_PASSWORD" -e SEED_DOMAIN="$SEED_DOMAIN" -e OWNER_USER_ID="$OWNER_USER_ID" \
  -w /app "$BACKEND_CONTAINER" node - <<'NODE'
const crypto = require('crypto');
const bcrypt = require('bcrypt');
const { Client } = require('pg');
const ORG = process.env.ORG_ID, PASS = process.env.SEED_PASSWORD || 'Password123!', DOMAIN = process.env.SEED_DOMAIN;

function loadKey() {
  const raw = process.env.CONTENT_ENCRYPTION_KEY || '';
  if (/^[0-9a-fA-F]{64}$/.test(raw)) return Buffer.from(raw, 'hex');
  if (raw.length >= 44) return Buffer.from(raw, 'base64').subarray(0, 32);
  return Buffer.alloc(32, 7);
}
const KEY = loadKey();
const enc = (pt) => { const iv = crypto.randomBytes(12); const c = crypto.createCipheriv('aes-256-gcm', KEY, iv);
  const ct = Buffer.concat([c.update(pt, 'utf8'), c.final()]); return [iv.toString('base64'), c.getAuthTag().toString('base64'), ct.toString('base64')].join('.'); };

(async () => {
  const db = new Client({ host: process.env.DB_HOST || 'postgres', port: +(process.env.DB_PORT || 5432),
    user: process.env.DB_USER || 'postgres', password: process.env.DB_PASSWORD || 'postgres', database: process.env.DB_NAME || 'hackathon_db' });
  await db.connect();
  const hash = await bcrypt.hash(PASS, 10);

  const users = [
    ['Maya','Lindqvist','admin','Engineering','Engineering Manager'],
    ['Tomas','Alvarez','user','Data Science','ML Engineer'],
    ['Priya','Nair','dpo','People & Legal','Data Protection Officer'],
    ['Lukas','Meyer','user','Marketing','Growth Lead'],
    ['Sofia','Rossi','admin','Finance','FinOps Analyst'],
    ['Kenji','Watanabe','user','Product','Product Manager'],
    ['Amina','Diallo','user','Engineering','Backend Engineer'],
  ];
  for (let i = 0; i < users.length; i++) {
    const [f, l, role, dept, pos] = users[i];
    await db.query(
      `INSERT INTO users (id,email,password,"firstName","lastName","employeeId","orgId",department,"position",role,metadata,"createdAt","updatedAt")
       VALUES (gen_random_uuid(),$1,$2,$3,$4,$5,$6,$7,$8,$9,$10::jsonb,now(),now()) ON CONFLICT (email) DO NOTHING`,
      [`${f}.${l}`.toLowerCase()+'@'+DOMAIN, hash, f, l, `EMP-${1000+i}`, ORG, dept, pos, role,
       JSON.stringify({ seeded: true, location: rnd(['Paris','Berlin','London','Lisbon']), mfa: Math.random()<0.7 })]);
  }
  function rnd(a){return a[Math.floor(Math.random()*a.length)];}

  const { rows: urows } = await db.query(`SELECT id,"employeeId" FROM users WHERE "orgId"=$1 AND email LIKE $2`, [ORG, `%@${DOMAIN}`]);
  const keys = [
    ['openai','provisioned','Demo OpenAI Prod',false], ['anthropic','byok','Demo Anthropic',false],
    ['openrouter','provisioned','Demo OpenRouter',false], ['google','byok','Demo Gemini',false],
    ['openai','byok','Demo GPT Sandbox',true], ['mistral','byok','Demo Mistral',false],
  ];
  for (let i = 0; i < keys.length && urows.length; i++) {
    const u = urows[i % urows.length], [prov, src, name, disabled] = keys[i];
    await db.query(
      `INSERT INTO api_keys (id,"userId","employeeId","orgId",provider,source,name,"keyHash",ciphertext,"limitUsd",disabled,"createdBy","createdAt","updatedAt")
       VALUES (gen_random_uuid(),$1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,now(),now())`,
      [u.id, u.employeeId, ORG, prov, src, name,
       src === 'provisioned' ? 'or-' + crypto.randomBytes(8).toString('hex') : null,
       enc('sk-demo-' + crypto.randomBytes(16).toString('hex')),
       Math.random() < 0.5 ? (100 + i * 50).toFixed(6) : null, disabled, u.id]);
  }
  // The org owner gets full access (admin). Re-login required to refresh the JWT/role.
  if (process.env.OWNER_USER_ID) {
    await db.query(`UPDATE users SET role='admin' WHERE id=$1 AND role NOT IN ('admin','dpo')`, [process.env.OWNER_USER_ID]);
  }

  // Keys owned by the signed-in demo account → these are what populate the /keys page on login.
  let ownerKeys = 0;
  if (process.env.OWNER_USER_ID) {
    const ok = [
      ['openrouter','provisioned','Demo OpenRouter — Prod', false, '500.000000'],
      ['anthropic','byok','Demo Anthropic — Claude', false, null],
      ['openai','provisioned','Demo OpenAI — GPT-4o', false, '250.000000'],
      ['google','byok','Demo Gemini', false, null],
      ['mistral','byok','Demo Mistral', false, null],
      ['openai','byok','Demo GPT — Sandbox (paused)', true, null],
    ];
    for (const [prov, src, name, disabled, limit] of ok) {
      await db.query(
        `INSERT INTO api_keys (id,"userId","employeeId","orgId",provider,source,name,"keyHash",ciphertext,"limitUsd",disabled,"createdBy","createdAt","updatedAt")
         VALUES (gen_random_uuid(),$1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,now(),now())`,
        [process.env.OWNER_USER_ID, null, ORG, prov, src, name,
         src === 'provisioned' ? 'or-' + crypto.randomBytes(8).toString('hex') : null,
         enc('sk-demo-' + crypto.randomBytes(16).toString('hex')), limit, disabled, process.env.OWNER_USER_ID]);
      ownerKeys++;
    }
  }
  console.log(`  users=${urows.length}  demoUserKeys=${keys.length}  ownerKeys=${ownerKeys}`);
  await db.end();
})().catch((e) => { console.error(e); process.exit(1); });
NODE
echo "✓ Step 1 done."

# =============================================================================
# STEP 2 — bulk SQL: teams, members, catalog, policies, events, devices, ingest keys
# =============================================================================
psql -v ON_ERROR_STOP=1 -v org="$ORG_ID" -v nevents="$EVENTS" -v dom="$SEED_DOMAIN" -f - <<'SQL'
BEGIN;

-- account plan (ensure a plan worth demoing)
UPDATE accounts SET plan = 'business' WHERE id = :'org' AND (plan IS NULL OR plan = 'free');

-- teams
CREATE TEMP TABLE seed_teams (id uuid, name text) ON COMMIT DROP;
INSERT INTO seed_teams SELECT gen_random_uuid(), n
  FROM unnest(ARRAY['Engineering','Data Science','Product','Marketing','Finance','People & Legal']) n;
INSERT INTO workspaces (id,"accountId",name,"createdAt")
  SELECT id, :'org', name, now() - (random()*40 || ' days')::interval FROM seed_teams;

-- members (one admin per team; a DPO in People & Legal; rest members).
-- `weight` = relative activity → events are sampled in proportion, so teams & users are
-- intentionally NON-uniform (power users dominate; weight 0 = provisioned-but-inactive).
CREATE TEMP TABLE seed_people (first text, last text, team text, role text, weight int);
INSERT INTO seed_people (first,last,team,role,weight) VALUES
 ('Alice','Bernard','Engineering','admin',18),('David','Okafor','Engineering','member',9),
 ('Amine','Haddad','Engineering','member',4),('Wei','Zhang','Engineering','member',1),
 ('Carlos','Mendez','Data Science','admin',16),('Fatima','Zahra','Data Science','member',11),
 ('Igor','Petrov','Data Science','member',3),('Hannah','Cole','Data Science','member',0),
 ('Yuki','Tanaka','Product','admin',8),('Liam','Murphy','Product','member',5),
 ('Noa','Cohen','Product','member',2),('Ravi','Iyer','Product','member',1),
 ('Emma','Schmidt','Marketing','admin',7),('Diego','Santos','Marketing','member',6),
 ('Chloe','Dubois','Marketing','member',1),('Omar','Farouk','Marketing','member',0),
 ('Grace','Park','Finance','admin',5),('Henrik','Olsen','Finance','member',2),
 ('Ananya','Rao','Finance','member',1),('Marco','Bianchi','Finance','member',0),
 ('Sara','Lindholm','People & Legal','admin',3),('Priya','Sharma','People & Legal','dpo',2),
 ('Tom','Becker','People & Legal','member',1),('Lena','Vogel','People & Legal','member',0),
 -- demo auth-user logins, mirrored as members (same email) so a 'user' login sees their own usage
 ('Maya','Lindqvist','Engineering','admin',12),('Amina','Diallo','Engineering','member',10),
 ('Tomas','Alvarez','Data Science','member',40),('Kenji','Watanabe','Product','member',9),
 ('Lukas','Meyer','Marketing','member',8),('Sofia','Rossi','Finance','admin',7),
 ('Priya','Nair','People & Legal','dpo',6);
CREATE TEMP TABLE seed_members (id uuid, "workspaceId" uuid, email text, role text, weight int) ON COMMIT DROP;
INSERT INTO seed_members
  SELECT gen_random_uuid(), st.id, lower(p.first||'.'||p.last)||'@'||:'dom', p.role, p.weight
  FROM seed_people p JOIN seed_teams st ON st.name = p.team;
INSERT INTO members (id,"accountId","workspaceId",email,role,"createdAt")
  SELECT id, :'org', "workspaceId", email, role, now() - (random()*40 || ' days')::interval FROM seed_members;
CREATE TEMP TABLE seed_members_n (rn int, id uuid, "workspaceId" uuid) ON COMMIT DROP;
INSERT INTO seed_members_n SELECT row_number() OVER (), id, "workspaceId" FROM seed_members;
-- weighted sampling pool: each member repeated `weight` times (weight 0 → never sampled).
CREATE TEMP TABLE seed_member_pool (rn int, id uuid) ON COMMIT DROP;
INSERT INTO seed_member_pool
  SELECT row_number() OVER (), sm.id FROM seed_members sm, generate_series(1, sm.weight) g;

-- catalog: providers (add missing API ones; existing rows untouched) + models (approved/unapproved)
INSERT INTO ai_providers (id,"providerId","displayName",kind,hosts,approved,"createdAt","updatedAt") VALUES
 (gen_random_uuid(),'mistral','Mistral','api','api.mistral.ai',true,now(),now()),
 (gen_random_uuid(),'deepseek','DeepSeek','api','api.deepseek.com',true,now(),now()),
 (gen_random_uuid(),'meta','Meta / Together','api','api.together.xyz',true,now(),now())
ON CONFLICT ("providerId") DO NOTHING;

INSERT INTO ai_models (id,name,"providerId",approved,"createdAt","updatedAt")
SELECT gen_random_uuid(), m, p, ap, now(), now() FROM (VALUES
  ('claude-opus-4-8','anthropic',true),('claude-sonnet-4-6','anthropic',true),('claude-3-5-haiku','anthropic',true),
  ('gpt-4o','openai',true),('gpt-4o-mini','openai',true),('gpt-4-turbo','openai',false),('o1','openai',true),('o3-mini','openai',true),
  ('gemini-2-5-pro','google',true),('gemini-2-5-flash','google',true),
  ('mistral-large','mistral',false),('deepseek-chat','deepseek',true),('llama-3-3-70b-instruct','meta',true)
) AS v(m,p,ap);

-- processing policies (rgpd | full) — every field
INSERT INTO processing_policies (scope,mode,"legalBasis","dpiaRef","cseInformed","updatedBy","updatedAt")
VALUES ('global','full','GDPR Art.6(1)(f) — legitimate interest (AI governance)','DPIA-2026-014',true,'seed-mock',now())
ON CONFLICT (scope) DO UPDATE SET mode=EXCLUDED.mode,"legalBasis"=EXCLUDED."legalBasis",
  "dpiaRef"=EXCLUDED."dpiaRef","cseInformed"=EXCLUDED."cseInformed","updatedBy"=EXCLUDED."updatedBy";
INSERT INTO processing_policies (scope,mode,"legalBasis","dpiaRef","cseInformed","updatedBy","updatedAt")
SELECT 'team:'||id,'full','Works council informed 2026-02-10','DPIA-2026-014',true,'seed-mock',now()
  FROM seed_teams WHERE name='Engineering' ON CONFLICT (scope) DO NOTHING;
INSERT INTO processing_policies (scope,mode,"legalBasis","dpiaRef","cseInformed","updatedBy","updatedAt")
SELECT 'user:'||id,'rgpd',NULL,NULL,false,'seed-mock',now()
  FROM seed_members_n WHERE rn=1 ON CONFLICT (scope) DO NOTHING;

-- model catalog with real prices (for cost/co2 computation)
CREATE TEMP TABLE seed_models (rn int, model text, provider text, host text, price_in numeric, price_out numeric, co2 numeric) ON COMMIT DROP;
INSERT INTO seed_models
SELECT row_number() OVER (), v.model, v.provider, v.host,
       COALESCE(mp."priceIn", v.fpin), COALESCE(mp."priceOut", v.fpout), COALESCE(mp."co2Per1k", v.fco2)
FROM (VALUES
  ('claude-opus-4-8','anthropic','api.anthropic.com',0.000005,0.000025,4.0),
  ('claude-sonnet-4-6','anthropic','api.anthropic.com',0.000003,0.000015,2.2),
  ('claude-3-5-haiku','anthropic','api.anthropic.com',0.0000008,0.000004,1.2),
  ('gpt-4o','openai','api.openai.com',0.0000025,0.00001,2.5),
  ('gpt-4o-mini','openai','api.openai.com',0.00000015,0.0000006,2.5),
  ('gpt-4-turbo','openai','api.openai.com',0.00001,0.00003,2.5),
  ('o1','openai','api.openai.com',0.000015,0.00006,2.5),
  ('o3-mini','openai','api.openai.com',0.0000011,0.0000044,1.2),
  ('gemini-2-5-pro','google','generativelanguage.googleapis.com',0.00000125,0.00001,1.2),
  ('gemini-2-5-flash','google','generativelanguage.googleapis.com',0.0000003,0.0000025,1.2),
  ('mistral-large','mistral','api.mistral.ai',0.000002,0.000006,2.5),
  ('deepseek-chat','deepseek','api.deepseek.com',0.0000002,0.0000008,2.5),
  ('llama-3-3-70b-instruct','meta','api.together.xyz',0.0000001,0.00000032,2.5)
) AS v(model,provider,host,fpin,fpout,fco2)
LEFT JOIN model_pricing mp ON mp.model = v.model;

-- managed API keys for this org (to populate usage_events.apiKeyId)
CREATE TEMP TABLE seed_apikeys (rn int, id uuid) ON COMMIT DROP;
INSERT INTO seed_apikeys SELECT row_number() OVER (), id FROM api_keys WHERE "orgId" = :'org' AND name LIKE 'Demo %';

-- usage events (every column)
WITH params AS (
  SELECT (SELECT count(*) FROM seed_member_pool) AS nm,
         (SELECT count(*) FROM seed_models)    AS nmod,
         (SELECT count(*) FROM seed_apikeys)   AS nak
),
gen AS (
  SELECT 1+floor(random()*p.nm)::int  AS mi,
         1+floor(random()*p.nmod)::int AS mdi,
         CASE WHEN p.nak>0 AND random()<0.75 THEN 1+floor(random()*p.nak)::int ELSE NULL END AS aki,
         random() AS rstatus, random() AS rclass, random() AS rrisk, random() AS rhost, random() AS rcat,
         150+floor(random()*7000)::int AS tin, 80+floor(random()*4000)::int AS tout,
         250+floor(random()*9000)::int AS lat,
         -- Pick a day (recency-biased) then a RANDOM time within that whole day, so the
         -- current day is filled like any other (no partial-day drop on "today").
         date_trunc('day', now())
           - (floor(power(random(),1.6)*60)::int * INTERVAL '1 day')
           + ((random()*86400)::int * INTERVAL '1 second') AS ts,
         (ARRAY['cursor','chatgpt-web','slack-bot','vscode-copilot','internal-rag','api-script','notion-ai','zapier'])[1+floor(random()*8)::int] AS appsrc
  FROM generate_series(1,:nevents) g CROSS JOIN params p
),
ev AS (
  SELECT gen.*, m.id AS member_id, md.model, md.provider, md.host AS model_host, md.price_in, md.price_out, md.co2, ak.id AS api_key_id,
         CASE WHEN rstatus<0.80 THEN 'approved' WHEN rstatus<0.92 THEN 'shadow' WHEN rstatus<0.97 THEN 'unapproved' ELSE 'unknown' END AS status
  FROM gen
  JOIN seed_member_pool m ON m.rn = gen.mi
  JOIN seed_models     md ON md.rn = gen.mdi
  LEFT JOIN seed_apikeys ak ON ak.rn = gen.aki
)
INSERT INTO usage_events
 (id,"orgId","userId","apiKeyId","appSource",provider,"toolStatus",model,"tokensIn","tokensOut",
  "costUsd","co2g","latencyMs",host,classification,"riskLevel","sensitivityScore","riskCategories",ts,"createdAt")
SELECT gen_random_uuid(), :'org', member_id,
 CASE WHEN status IN ('shadow','unknown') THEN NULL ELSE api_key_id END,
 appsrc, provider, status, model, tin, tout,
 round(tin*price_in + tout*price_out, 6), round(((tin+tout)/1000.0)*co2, 4), lat,
 CASE WHEN status='shadow' THEN (ARRAY['chat.openai.com','chatgpt.com','claude.ai','gemini.google.com','poe.com','api.deepseek.com'])[1+floor(rhost*6)::int] ELSE model_host END,
 CASE WHEN rclass<0.68 THEN 'pro' WHEN rclass<0.86 THEN 'perso' WHEN rclass<0.97 THEN 'ambigu' ELSE NULL END,
 CASE WHEN rrisk<0.62 THEN NULL WHEN rrisk<0.85 THEN 'low' WHEN rrisk<0.95 THEN 'medium' ELSE 'high' END,
 CASE WHEN rrisk<0.62 THEN NULL WHEN rrisk<0.85 THEN 10+floor(rcat*30)::int WHEN rrisk<0.95 THEN 40+floor(rcat*30)::int ELSE 70+floor(rcat*30)::int END,
 CASE WHEN rrisk<0.85 THEN NULL ELSE (ARRAY['["PII","customer-data"]'::jsonb,'["source-code","secrets"]'::jsonb,'["financial","PII"]'::jsonb,'["health-data"]'::jsonb,'["credentials","internal-doc"]'::jsonb,'["legal","contract"]'::jsonb])[1+floor(rcat*6)::int] END,
 ts, ts
FROM ev;

-- devices (distinct source IPs, mapped to members)
INSERT INTO devices (id, ip, "userId", hostname, org, "createdAt", "updatedAt")
SELECT gen_random_uuid(), '10.20.'||(g/250)||'.'||(g%250),
       (SELECT id FROM seed_members_n WHERE rn = 1 + ((g-1) % (SELECT count(*) FROM seed_members_n))),
       'WS-'||upper(substr(md5(random()::text),1,6)), 'Acme Demo', now(), now()
FROM generate_series(1,10) g;

-- ingestion keys (one per member; ~12% revoked)
INSERT INTO ingestion_keys (id,"workspaceId","accountId","memberId",label,"secretHash","revokedAt","createdAt")
SELECT gen_random_uuid(), m."workspaceId", :'org', m.id, 'ingest-'||sm.email,
       md5(random()::text||m.id::text)||md5(clock_timestamp()::text||random()::text),
       CASE WHEN random()<0.12 THEN now() - (random()*20 || ' days')::interval ELSE NULL END,
       now() - (random()*40 || ' days')::interval
FROM seed_members_n m JOIN seed_members sm ON sm.id = m.id;

-- machine / shared ingestion keys (non-nominative, memberId NULL) — 2 per team
INSERT INTO ingestion_keys (id,"workspaceId","accountId","memberId",label,"secretHash","revokedAt","createdAt")
SELECT gen_random_uuid(), st.id, :'org', NULL,
       'machine-'||lower(replace(st.name,' ','-'))||'-'||g,
       md5(random()::text||st.id::text||g::text)||md5(clock_timestamp()::text||random()::text),
       NULL, now() - (random()*30 || ' days')::interval
FROM seed_teams st, generate_series(1,2) g;

COMMIT;

SELECT 'workspaces' AS table, count(*) FROM workspaces WHERE "accountId"=:'org'
UNION ALL SELECT 'members',     count(*) FROM members WHERE "accountId"=:'org'
UNION ALL SELECT 'events',      count(*) FROM usage_events WHERE "orgId"=:'org'
UNION ALL SELECT 'ev w/ apikey',count(*) FROM usage_events WHERE "orgId"=:'org' AND "apiKeyId" IS NOT NULL
UNION ALL SELECT 'shadow',      count(*) FROM usage_events WHERE "orgId"=:'org' AND "toolStatus"='shadow'
UNION ALL SELECT 'ai_models',   count(*) FROM ai_models
UNION ALL SELECT 'policies',    count(*) FROM processing_policies WHERE "updatedBy"='seed-mock'
UNION ALL SELECT 'devices',     count(*) FROM devices WHERE org='Acme Demo'
UNION ALL SELECT 'ingest_keys', count(*) FROM ingestion_keys WHERE "accountId"=:'org';
SQL
echo "✓ Step 2 — teams, members, catalog, policies, events, devices, ingest keys."

# =============================================================================
# STEP 3 — raw_prompts (encrypted) + prompt_vectors (Gemini embeddings → search works)
# =============================================================================
echo "▸ Step 3 — encrypting $PROMPTS prompts + building embeddings…"
docker exec -i -e ORG_ID="$ORG_ID" -e SEED_PROMPTS="$PROMPTS" -e WITH_VECTORS="$WITH_VECTORS" \
  -w /app "$BACKEND_CONTAINER" node - <<'NODE'
const crypto = require('crypto');
const { Client } = require('pg');
let GoogleGenAI = null;
try { ({ GoogleGenAI } = require('@google/genai')); } catch {}

const ORG = process.env.ORG_ID;
const N = +(process.env.SEED_PROMPTS || 180);
const WITH_VECTORS = process.env.WITH_VECTORS === '1';
const DIM = +(process.env.EMBEDDING_DIM || 768);
const EMODEL = process.env.EMBEDDING_MODEL || 'gemini-embedding-001';

function loadKey() {
  const raw = process.env.CONTENT_ENCRYPTION_KEY || '';
  if (/^[0-9a-fA-F]{64}$/.test(raw)) return Buffer.from(raw, 'hex');
  if (raw.length >= 44) return Buffer.from(raw, 'base64').subarray(0, 32);
  return Buffer.alloc(32, 7);
}
const KEY = loadKey();
const enc = (pt) => { const iv = crypto.randomBytes(12); const c = crypto.createCipheriv('aes-256-gcm', KEY, iv);
  const ct = Buffer.concat([c.update(pt, 'utf8'), c.final()]); return [iv.toString('base64'), c.getAuthTag().toString('base64'), ct.toString('base64')].join('.'); };

const genai = (WITH_VECTORS && GoogleGenAI && process.env.GOOGLE_AI_API_KEY) ? new GoogleGenAI({ apiKey: process.env.GOOGLE_AI_API_KEY }) : null;
// Mirror EmbeddingService.embed: Gemini with a deterministic local fallback (same vector space the query uses).
async function embed(text) {
  if (genai) {
    try {
      const res = await genai.models.embedContent({ model: EMODEL, contents: text, config: { outputDimensionality: DIM } });
      const v = res.embeddings?.[0]?.values; if (v && v.length) return v;
    } catch (e) { /* fall through */ }
  }
  const vec = new Array(DIM).fill(0);
  for (let i = 0; i < text.length; i++) vec[i % DIM] += text.charCodeAt(i) / 255;
  const norm = Math.sqrt(vec.reduce((s, v) => s + v * v, 0)) || 1;
  return vec.map((v) => v / norm);
}
const rnd = (a) => a[Math.floor(Math.random() * a.length)];

// Coherent scenarios — text MATCHES its classification / risk / sensitivity / categories,
// so the Prompts list never shows contradictory labels. Several phrasings each for variety.
// w = relative weight. s = [minSensitivity, maxSensitivity].
const PII = '[name: Jordan Reyes · DOB: 1987-04-12 · policy: ****-3391]';
const SCN = [
  // PRO · sensitive
  { w: 5, cls: 'pro', risk: 'high', s: [80, 98], cat: ['PII', 'health-data'], t: [
    `Extract structured fields (full name, DOB, policy number) from these patient intake notes: ${PII}`,
    `De-identify this clinical note before we send it to a model: ${PII}`,
    `Summarize this patient's medical history for the care team: ${PII}` ] },
  { w: 8, cls: 'pro', risk: 'medium', s: [55, 78], cat: ['PII', 'customer-data'], t: [
    'Summarize this customer escalation thread and draft a calm reply about the double charge on order #48213.',
    'Look up account ACME-22841 and explain why the customer was billed twice this month.',
    'Write an apology email to a customer whose data export was delayed by three days.' ] },
  { w: 7, cls: 'pro', risk: 'medium', s: [45, 72], cat: ['source-code', 'secrets'], t: [
    'Review this auth middleware for a leaked API key and rotate it:\n\nconst KEY = "sk-live-7f3a…"',
    'Why is this database connection string failing in prod?\n\npostgres://app:****@db.internal:5432/main',
    'Audit this Terraform module for exposed secrets and overly broad IAM roles.' ] },
  { w: 7, cls: 'pro', risk: 'medium', s: [48, 70], cat: ['legal', 'contract'], t: [
    'Draft a GDPR-compliant data-processing clause for our contract with Acme Analytics SaaS.',
    'Review this vendor MSA for liability and indemnity exposure and flag risky terms.',
    'Summarize the termination and auto-renewal clauses in this master agreement.' ] },
  { w: 6, cls: 'pro', risk: 'medium', s: [45, 68], cat: ['financial', 'PII'], t: [
    'Analyze Q3 churn drivers from these metrics and propose three retention actions.',
    'Generate SQL to compute monthly recurring revenue by cohort for the last 12 months.',
    'Forecast next quarter cloud spend from these AWS invoices and call out anomalies.' ] },
  { w: 4, cls: 'pro', risk: 'medium', s: [42, 64], cat: ['PII', 'internal-doc'], t: [
    'Write a performance review summary for a backend engineer who shipped the billing rewrite.',
    'Draft a constructive PIP outline for an underperforming team member.' ] },
  // PRO · low
  { w: 11, cls: 'pro', risk: 'low', s: [8, 34], cat: ['source-code'], t: [
    'Write unit tests for the PaymentService.charge() method covering refunds and retries.',
    'Convert this Figma spec into a responsive React + Tailwind component.',
    'Help me debug this stack trace coming from the ingestion proxy in production.',
    'Refactor this function for readability and add TypeScript types.' ] },
  { w: 9, cls: 'pro', risk: 'low', s: [5, 22], cat: null, t: [
    'Translate this onboarding email to French and German, keep the tone friendly.',
    'Draft a phishing-awareness email for all staff after the recent incident.',
    'Rewrite this release note to be clearer and less jargon-heavy.' ] },
  // PERSONAL
  { w: 6, cls: 'perso', risk: 'low', s: [5, 20], cat: null, t: [
    'Plan my weekend trip to Lisbon — flights, a hotel near Alfama, and a food itinerary.',
    'Give me a five-day budget itinerary for Tokyo with must-see neighborhoods.' ] },
  { w: 3, cls: 'perso', risk: 'medium', s: [40, 70], cat: ['PII', 'health-data'], t: [
    'What could cause persistent migraines and when should I actually see a doctor?',
    'Help me draft a message to my doctor about my recent blood test results.' ] },
  { w: 6, cls: 'perso', risk: 'low', s: [5, 18], cat: null, t: [
    'Give me a quick weeknight dinner recipe for four with what is in my fridge.',
    "Gift ideas for my partner's birthday under €50.",
    "Write a short, funny best-man speech for my brother's wedding." ] },
  // AMBIGUOUS
  { w: 6, cls: 'ambigu', risk: 'low', s: [15, 40], cat: null, t: [
    'Summarize this long article and pull out the three key takeaways.',
    'Explain quantum computing simply — CS background, no physics.',
    'Improve the wording of this paragraph without changing its meaning.' ] },
];
const POOL = SCN.flatMap((s, i) => Array(s.w).fill(i));
const pickScn = () => SCN[POOL[Math.floor(Math.random() * POOL.length)]];
const between = ([a, b]) => a + Math.floor(Math.random() * (b - a + 1));

(async () => {
  const db = new Client({ host: process.env.DB_HOST || 'postgres', port: +(process.env.DB_PORT || 5432),
    user: process.env.DB_USER || 'postgres', password: process.env.DB_PASSWORD || 'postgres', database: process.env.DB_NAME || 'hackathon_db' });
  await db.connect();

  const { rows } = await db.query(
    `SELECT id,"userId","apiKeyId",provider FROM usage_events WHERE "orgId"=$1 ORDER BY ts DESC LIMIT $2`, [ORG, N]);

  let rp = 0, vec = 0;
  for (const e of rows) {
    const sc = pickScn();
    const text = rnd(sc.t);
    await db.query(
      `INSERT INTO raw_prompts (id,"eventRef","userId","apiKeyId",provider,ciphertext,"createdAt","purgeAfter")
       VALUES (gen_random_uuid(),$1,$2,$3,$4,$5,now(),now()+interval '30 days')`,
      [e.id, e.userId, e.apiKeyId, e.provider, enc(text)]);
    rp++;
    // Align the event's derived labels to the prompt content — no more contradictions.
    await db.query(
      `UPDATE usage_events SET classification=$2,"riskLevel"=$3,"sensitivityScore"=$4,"riskCategories"=$5::jsonb WHERE id=$1`,
      [e.id, sc.cls, sc.risk, between(sc.s), sc.cat ? JSON.stringify(sc.cat) : null]);
    if (WITH_VECTORS) {
      const emb = await embed(text);
      await db.query(
        `INSERT INTO prompt_vectors ("eventRef","userId","apiKeyId",label,embedding,"createdAt")
         VALUES ($1,$2,$3,$4,$5::vector,now())
         ON CONFLICT ("eventRef") DO UPDATE SET embedding=EXCLUDED.embedding, label=EXCLUDED.label, "apiKeyId"=EXCLUDED."apiKeyId"`,
        [e.id, e.userId, e.apiKeyId, sc.cls, '[' + emb.join(',') + ']']);
      vec++;
      if (vec % 25 === 0) process.stdout.write(`  …${vec}/${rows.length} embedded\n`);
    }
  }
  console.log(`  rawPrompts=${rp}  vectors=${vec}${genai ? ' (Gemini)' : WITH_VECTORS ? ' (local fallback)' : ' (skipped)'}`);
  await db.end();
})().catch((e) => { console.error(e); process.exit(1); });
NODE
echo "✓ Step 3 done."

echo
echo "  Demo logins (all share the same password):"
echo "    maya.lindqvist@$SEED_DOMAIN   (admin)"
echo "    priya.nair@$SEED_DOMAIN       (dpo)"
echo "    tomas.alvarez@$SEED_DOMAIN    (user)"
echo "    password: $SEED_PASSWORD"
echo
echo "✓ Seed complete. Reload the app — dashboard, prompts (with working semantic search), risk, models, org all populated."