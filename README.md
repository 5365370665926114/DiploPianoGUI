# DiploPianoGUI

Ecossistema de piano para Roblox executado por **executor** (sem Roblox Studio): GUI em runtime, portal de licenças, Game Pass Premium verificada no backend, cotas/catálogo/histórico controlados no servidor.

```
executor/   cliente Luau (módulos em src/, bundle único em dist/DiploPianoGUI.lua, build.mjs)
src/        portal + backend (Next.js App Router, TypeScript strict, Tailwind, Zod, Drizzle/PostgreSQL)
database/   migrations SQL, schema.sql, funções de manutenção
docs/       THREAT_MODEL, SECURITY, DEPLOYMENT, EXECUTOR_COMPATIBILITY, TEST_REPORT
tests/      testes de servidor (PostgreSQL real) e do bundle Lua (VM + mock Roblox)
scripts/    create-admin.ts
```

> Adaptação ao repositório: o projeto base era um template Next.js + PostgreSQL/Drizzle **sem** nenhum script de piano. A estrutura `web/` sugerida foi mantida na raiz (`src/app`, `src/server`) e o Supabase é tratado como "PostgreSQL" via `DATABASE_URL` (ver `docs/DEPLOYMENT.md`).

## ⚠️ O que depende de você

1. **Motor de piano original.** Ele **não estava no repositório**; nenhuma lógica musical foi inventada. Conecte-o pelo contrato em [`executor/README.md`](executor/README.md) / `executor/src/engine/OriginalPiano.lua`. Sem isso a GUI abre, valida a licença e navega, mas **recusa tocar** (e não conta nada).
2. **Músicas.** O catálogo começa vazio. Cadastre em `/admin` (payload no formato do seu piano).
3. **Game Pass real**, API Key Open Cloud e variáveis (ver `docs/DEPLOYMENT.md`). Sem elas o Premium aparece como não configurado e **nada é concedido**.
4. **Teste em executores reais** (checklist em `docs/EXECUTOR_COMPATIBILITY.md`). Aqui só foi possível testar o bundle em VM Lua com mock.

## Fluxo

Portal → username Roblox → confirmar perfil → prova de controle (código no "About") → FREE (chave) ou PREMIUM (Game Pass verificada via Open Cloud) → copiar chave (mostrada uma vez) → baixar `.lua` → executar no executor → informar chave → servidor valida → GUI libera os recursos do plano.

## Rotas

Públicas: `POST /api/roblox/lookup`, `/api/roblox/challenge/{create,verify}`, `/api/license/{create-free,verify-premium,validate,acknowledge}`, `GET /api/portal/config`, `GET /api/executor/download`, `GET /api/health`.
Com token (`Authorization: Bearer`): `GET /api/music/catalog`, `POST /api/music/{authorize,start}`, `GET|DELETE /api/music/history`, `GET|POST|DELETE /api/music/favorites`.
Admin (cookie + TOTP): `/api/admin/{login,logout,session,licenses,events,songs,settings}`.

## Comandos

```bash
npx drizzle-kit push                                   # aplica o schema
npm run dev                                            # portal em http://localhost:3000
npx tsx scripts/create-admin.ts <usuario> owner        # cria admin (senha + TOTP)
node executor/build.mjs                                # gera executor/dist/DiploPianoGUI.lua
npx tsx --test tests/server.test.ts                    # 56 testes (backend/DB)
npx tsx --test tests/executor.test.ts                  # bundle Lua: estático + cenário em VM
```

## Executar no executor

1. No portal, gere a chave e baixe `DiploPianoGUI.lua` (ou use `executor/dist/` após o build com `DIPLO_API_BASE`).
2. Abra o arquivo no executor e execute. Cole a chave na janela.
3. `RightShift` minimiza/reabre; `×` fecha e remove tudo.

## Limitações honestas

Resumo (detalhes em `docs/THREAT_MODEL.md`): o executor é um ambiente não confiável; o UserId enviado é *declarado*, não provado; o início de reprodução é confirmado pelo cliente. O servidor garante tudo que pode garantir (plano, catálogo, cota atômica, tickets de uso único, emissão idempotente).

Créditos/licenças de UI de terceiros: `executor/third_party/NOTICE.md` (nenhum código de terceiros foi embutido).


## TALENTLESS credits

The TALENTLESS catalog is integrated with permission. Original music data and song scripts are credited to **hellohellohell012321 / TALENTLESS**. See [docs/TALENTLESS_CREDITS.md](docs/TALENTLESS_CREDITS.md) for source links and integration details.
