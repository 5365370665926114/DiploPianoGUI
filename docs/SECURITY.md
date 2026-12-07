# Segurança — DiploPianoGUI

Leia primeiro o [THREAT_MODEL.md](./THREAT_MODEL.md). Este documento descreve os controles implementados.

## Segredos e criptografia

| Segredo | Uso | Geração |
|---|---|---|
| `LICENSE_HASH_SECRET` | HMAC-SHA256 de chaves, idempotência, sessões, desafios e IPs (com separação de domínio por finalidade) | `openssl rand -hex 32` |
| `LICENSE_TOKEN_SECRET` | Assinatura dos tokens de acesso (10 min) | `openssl rand -hex 32` |
| `LICENSE_ENCRYPTION_KEY` | Chave mestre (base64, ≥32 bytes); derivada via HKDF em subchaves distintas (`key-delivery`, `admin-totp`) para AES-256-GCM | `openssl rand -base64 32` |
| `ADMIN_AUTH_SECRET` | Assinatura do cookie de sessão administrativo | `openssl rand -hex 32` |
| `ROBLOX_OPEN_CLOUD_API_KEY` | Open Cloud (somente servidor) | Creator Hub |

Nunca use o mesmo valor em duas variáveis. **Rotação:** trocar `LICENSE_TOKEN_SECRET`/`ADMIN_AUTH_SECRET` invalida sessões (usuários revalidam sozinhos). Trocar `LICENSE_HASH_SECRET` **invalida todas as chaves existentes** (hash muda) — só faça com reemissão em massa. Trocar `LICENSE_ENCRYPTION_KEY` apenas inutiliza ciphertexts temporários (TTL 15 min) e os segredos TOTP dos admins (recrie-os).

## Licenças

- Geradas no servidor com `crypto.randomBytes(32)` (256 bits) → `DPL-FREE|PREMIUM-XXXX-…` (13 grupos Crockford base32).
- No banco: apenas `HMAC(key)`; `key_prefix` (primeiro grupo) é não secreto.
- Exibida uma vez. Para tolerar falha de rede, o ciphertext AES-GCM fica em `diplo_key_delivery` por 15 min, sendo apagado no `acknowledge` ou no TTL.
- Emissão: `pg_advisory_xact_lock` por `(usuário, plano, data)` + `UNIQUE (roblox_user_id, plan, generation_date)` + `idempotency_key` (HMAC) → sem duplicatas sob concorrência/retry.
- Uma nova chave do mesmo plano **substitui** (revoga) as anteriores; FREE expira em 30 dias; PREMIUM não tem validade fixa, mas é revalidado contra a Game Pass.
- Sessões: token `v1.payload.assinatura`, 10 min, vinculado a `session id`/licença/`permissions_version`; ≤3 sessões ativas por licença; revogação imediata via DB.

## Identidade

Três modos em `ROBLOX_IDENTITY_PROOF_MODE`:

- `required` (padrão): FREE e PREMIUM exigem desafio de perfil concluído (válido por 30 min).
- `profile_challenge`: obrigatório para PREMIUM; FREE emitido como `unverified`.
- `disabled`: nenhuma prova (**associação não verificada**; qualquer pessoa pode emitir chave para qualquer UserId). Não recomendado.

O desafio usa só dados públicos (`users.roblox.com`). Descrição privada/ausente ⇒ **não** verifica.

## Game Pass

`GET https://apis.roblox.com/cloud/v2/users/{id}/inventory-items?filter=gamePassIds={ID}` com `x-api-key`. Estados: `owned | not_owned | unavailable | invalid_user | rate_limited | misconfigured`. 401/403/400 ⇒ `misconfigured`; 404 ⇒ `invalid_user`; 429 ⇒ `rate_limited`; 5xx/timeout/resposta malformada/itens sem id reconhecível ⇒ `unavailable`. Timeout 8 s, 2 retries com backoff exponencial, circuit breaker (5 falhas ⇒ 30 s), paginação (até 10 páginas), cache em DB (positivo 5 min, negativo 60 s; nunca de estados incertos). **Só `owned` emite Premium.** A chave de API nunca é logada nem enviada ao cliente.

## Cotas e tickets

`authorize` valida plano/catálogo/cota e cria ticket (2 min). `start` bloqueia o ticket (`FOR UPDATE`), incrementa o uso com `ON CONFLICT … WHERE plays_count < limite` (atômico) e grava histórico (índice único por ticket). Data de cota calculada no servidor em `America/Sao_Paulo`.

## API

- Zod `strict` em body/query, limite de payload (16 KB; 2 MB só no upsert de músicas admin), erros padronizados `{ok:false,error:{code,message,request_id}}` sem stack.
- Rate limit distribuído em PostgreSQL por IP (hash HMAC), UserId, hash da chave, licença e escopo de endpoint.
- Checagem de `Origin` em métodos mutáveis; sem CORS aberto. Headers de segurança globais (`next.config.ts`).
- Logs: somente request id e mensagem de erro; nunca corpo, chave, token ou headers.

## Banco

RLS **habilitado em todas as 16 tabelas, sem políticas** (negar por padrão para `anon`/`authenticated` no Supabase). O servidor usa a conexão privilegiada (`DATABASE_URL`); o executor nunca acessa o banco.

## Admin

`/admin` + `/api/admin/*`: senha (scrypt) **e** TOTP obrigatórios, cookie `HttpOnly; Secure; SameSite=Strict` de 2 h, papéis `viewer < admin < owner` relidos do banco a cada requisição, ações destrutivas com confirmação, auditoria. Crie admins com `npx tsx scripts/create-admin.ts <usuario> [owner|admin|viewer]` (senha e segredo TOTP aleatórios exibidos uma vez).

## Cliente executor

Sem `loadstring`/`HttpGet`, sem URLs de terceiros, sem Studio. Chave só em memória; configurações locais (`readfile`/`writefile`) nunca contêm chave, token, plano ou cotas. O build (`executor/build.mjs`) falha se aparecerem padrões proibidos.

## Checklist antes de publicar

- [ ] Todas as variáveis do `.env.example` configuradas no Vercel (valores distintos e aleatórios).
- [ ] `ROBLOX_IDENTITY_PROOF_MODE=required`.
- [ ] `npm audit` revisado; Dependabot/Renovate ativo.
- [ ] Admin criado e TOTP registrado; credenciais guardadas em gerenciador de senhas.
- [ ] `database/functions/maintenance.sql` agendada (pg_cron).
- [ ] Varredura de segredos no repositório (ex.: `gitleaks detect`).
