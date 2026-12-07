# Deploy — DiploPianoGUI

## Nota sobre Supabase

O backend usa **PostgreSQL via Drizzle ORM** (conexão `DATABASE_URL`). Supabase é PostgreSQL, então basta apontar `DATABASE_URL` para o projeto Supabase (string de conexão *pooler/transaction* ou direta). Não usamos o SDK/REST do Supabase nem a `service_role` key: o acesso é server-side direto ao banco, e as tabelas têm RLS ligado sem políticas (nenhuma exposição via PostgREST). Por isso `SUPABASE_URL/ANON_KEY/SERVICE_ROLE_KEY` **não existem** neste projeto (variáveis desnecessárias foram removidas, conforme a regra do enunciado).

## 1. Banco (Supabase ou qualquer PostgreSQL)

1. Crie o projeto e copie a connection string para `DATABASE_URL` (com `?sslmode=require` no Supabase).
2. Aplique o schema — uma das opções:
   - `npx drizzle-kit push` (usa `src/db/schema.ts`; ajuste `drizzle.config.json` para a URL de produção), **ou**
   - execute `database/migrations/0000_*.sql` no SQL Editor (inclui RLS).
3. (Opcional) `database/functions/maintenance.sql` e agende com `pg_cron`.
4. Músicas: o catálogo começa **vazio** (nada é inventado). Cadastre pelo painel `/admin` → *Músicas* (payload no formato do piano original).

## 2. Open Cloud API Key (escopo mínimo)

1. Creator Hub → *Credentials* → **API Keys** → Create.
2. API System: **user.inventory-item** → operação **read** (`user.inventory-item:read`).
3. Restrinja por IP se possível; defina expiração e rotacione periodicamente.
4. Copie para `ROBLOX_OPEN_CLOUD_API_KEY` (somente variável privada no Vercel).

> A API é **Beta**. O inventário do comprador precisa ser público; caso contrário a Open Cloud retorna 403 e o fluxo Premium fica indisponível (nada é concedido).

## 3. Game Pass real

1. Crie a Game Pass numa experiência sua e defina o preço no Creator Hub.
2. `ROBLOX_PREMIUM_GAMEPASS_ID` = ID numérico da pass.
3. `ROBLOX_GAMEPASS_URL` = `https://www.roblox.com/game-pass/<ID>/<nome>` (o servidor só aceita https em `roblox.com` contendo o mesmo ID).
4. Sem esses três valores (ID, URL, API key) o portal mostra Premium como **não configurado** e não libera nada.

## 4. Vercel

1. Importe o repositório (Framework: Next.js). Raiz do projeto = raiz do repo.
2. Em *Settings → Environment Variables* cadastre (Production e Preview, valores diferentes por ambiente):

```bash
NEXT_PUBLIC_SITE_URL=https://seu-dominio.vercel.app
DATABASE_URL=postgresql://...
ROBLOX_OPEN_CLOUD_API_KEY=...
ROBLOX_PREMIUM_GAMEPASS_ID=...
ROBLOX_GAMEPASS_URL=https://www.roblox.com/game-pass/ID/Nome
ROBLOX_IDENTITY_PROOF_MODE=required
LICENSE_HASH_SECRET=$(openssl rand -hex 32)
LICENSE_TOKEN_SECRET=$(openssl rand -hex 32)
LICENSE_ENCRYPTION_KEY=$(openssl rand -base64 32)
ADMIN_AUTH_SECRET=$(openssl rand -hex 32)
USAGE_TIMEZONE=America/Sao_Paulo
FREE_DAILY_PLAY_LIMIT=100
FREE_HISTORY_LIMIT=10
PREMIUM_HISTORY_LIMIT=200
```

3. Faça o deploy. Verifique `https://seu-dominio/api/health` → `{"ok":true}`.
4. Crie o primeiro admin (com `DATABASE_URL` e os segredos no ambiente local/CI):
   `npx tsx scripts/create-admin.ts meunome owner` — guarde senha e TOTP exibidos.
5. Acesse `/admin`, cadastre músicas e confira os limites em *Planos*.

`ALLOWED_WEB_ORIGINS` só é necessário se outro site precisar chamar a API pelo navegador. O executor não envia `Origin`.

## 5. Script do executor

- O portal serve `/api/executor/download`: o arquivo `executor/dist/DiploPianoGUI.lua` com o placeholder `__DIPLO_API_BASE__` substituído por `NEXT_PUBLIC_SITE_URL` (cabeçalho `X-Content-SHA256` informa o hash). É um **download**, não código remoto avaliado pelo cliente.
- Para regenerar o bundle: `node executor/build.mjs` (opcional `DIPLO_API_BASE=https://seu-dominio`). Faça commit do `dist/` (ou rode o build no CI antes do deploy).

## 6. Desenvolvimento local

```bash
cp .env.example .env   # preencha; gere segredos com openssl
npx drizzle-kit push
npm run dev
npx tsx --test tests/server.test.ts            # backend + DB reais, Roblox simulado
node executor/build.mjs && npx tsx --test tests/executor.test.ts   # bundle Lua + mock
```
