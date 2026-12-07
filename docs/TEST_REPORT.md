# Relatório de testes

Execução final neste ambiente: **61 testes, 61 aprovados** (`npx tsx --test tests/server.test.ts tests/executor.test.ts`), repetida 2× sem flakiness após corrigir um teste instável (adulteração de token — ver "Correções").

- `tests/server.test.ts` — **56 testes**, PostgreSQL **real**, HTTP do Roblox **simulado por injeção de `fetch`** (apenas em testes; o código de produção nunca fabrica respostas).
- `tests/executor.test.ts` — **5 testes**: 4 estáticos (sintaxe Lua, ausência de `loadstring`/`HttpGet`/Studio/segredos/URLs de terceiros, placeholder) + 1 cenário com **33 verificações** do bundle real rodando numa VM Lua (fengari) contra um mock de Roblox/executor (`tests/lua/`).

## Matriz do plano de testes (itens 1–57)

| Itens | Cobertura | Onde | Resultado |
|---|---|---|---|
| 1–5 username válido, inexistente, renomeado, avatar indisponível, resposta inválida (também 5xx/429) | automático | server.test "Roblox account…" | ✅ |
| 6–10 desafio válido, incorreto, expirado, reuso de nonce, descrição privada | automático | idem | ✅ (+ desafio de outro usuário rejeitado) |
| 11–14 emissão FREE, 2ª no dia, concorrência (10 em paralelo ⇒ 1 licença), idempotência (3 paralelas ⇒ mesma chave, 1 licença) | automático | "Licenses" | ✅ |
| 15–18 chave inválida, revogada, expirada, UserId divergente | automático | "Licenses" | ✅ |
| 19 brute force com rate limit | automático (limiter PostgreSQL) | "Licenses" | ✅ |
| 20–21 token expirado/adulterado/forjado, sessão revogada | automático | "Licenses" | ✅ |
| 22 ack apaga ciphertext | automático | "Licenses" | ✅ |
| 23–31 Game Pass: owned, ausente, usuário inválido, indisponível, 401/403, 429, malformada, ID divergente, **nenhum erro concede Premium** (+ paginação, circuit breaker, revalidação/refund) | automático (mock de Open Cloud) | "Game Pass verification" | ✅ |
| 32–34 1ª, 100ª e 101ª reprodução FREE | automático | "Quotas & play tickets" | ✅ |
| 35 reset à meia-noite `America/Sao_Paulo` | automático (`02:59:59Z`→dia anterior, `03:00:00Z`→novo dia + nova cota) | idem | ✅ |
| 36 concorrência não excede cota (25 starts com 90 usados ⇒ exatamente 10 sucessos, total 100) | automático | idem | ✅ |
| 37–38 ticket duplicado conta 1×, ticket expirado | automático | idem | ✅ |
| 39 Premium sem cota | automático | idem | ✅ |
| 40 falha ao carregar não registra início | automático (servidor: authorize sem start não conta) + cenário Lua (`LoadSong` falha ⇒ nenhum `start` enviado) | server + executor | ✅ |
| 41 FREE não acessa comunidade (API: catálogo, authorize, favoritos; GUI: aba bloqueada e **zero requisições** de comunidade) | automático | server + executor | ✅ |
| 42–46 Premium acessa comunidade, histórico FREE ≤10, favoritos persistem, IDOR entre contas, paginação/filtros inválidos rejeitados (+ `%` escapado) | automático | "Library…" | ✅ |
| 47–50 sem `gethui`, fallback PlayerGui (e CoreGui), sem HTTP, sem clipboard | **mock** (VM Lua) | executor smoke | ✅ (mock) |
| 51–53 re-execução sem duplicar, player não duplica ao trocar de aba, minimizar/reabrir | **mock** | executor smoke | ✅ (mock) |
| 54 respawn sem perder estado | `ResetOnSpawn=false` + raiz gethui/CoreGui; **não testado em jogo real** | — | ⚠️ manual |
| 55 cleanup remove conexões e loops | **mock**: após `Shutdown`, 0 listeners globais e 0 threads agendadas | executor smoke | ✅ (mock) |
| 56 resoluções | **mock**: reescala 0,55–1,0 conforme viewport | executor smoke | ⚠️ lógica testada; **visual não verificado** |
| 57 dois executores reais | **não disponível neste ambiente** | — | ❌ pendente (checklist em `EXECUTOR_COMPATIBILITY.md`) |

Também cobertos: RFC 6238 (TOTP), login admin (senha+TOTP, papéis, cookie forjado), AES-GCM com separação de rótulos, plano vindo do servidor (claim `plan` adulterado ignorado), limite de sessões simultâneas, ausência do motor ⇒ nada é contado.

## Verificações de build

`npx next typegen`, `npm exec tsc -- --noEmit`, `npm run build` e `build_and_start` (healthcheck `/api/health`) — ver resumo final. `node executor/build.mjs` valida a sintaxe de todos os módulos e do bundle.

## Correções feitas durante os testes

1. `EXISTS` do catálogo gerava coluna ambígua (`"id"`) com o Drizzle ⇒ corrigido para referenciar `diplo_songs.id`.
2. TOTP usava alfabeto Crockford; apps autenticadores exigem RFC 4648 ⇒ corrigido (teste com vetor RFC 6238).
3. Teste de adulteração de token era instável (último caractere base64url pode ter bits de preenchimento) ⇒ o servidor agora **rejeita codificações não canônicas** e o teste altera payload/assinatura de forma determinística.
4. `zod` 3.25.76 tinha aviso `npm audit` (alto) ⇒ atualizado para 4.6.7; suíte reexecutada.

## O que NÃO foi testado (honestidade)

- Execução em **Roblox/executor reais** (renderização, `gethui` real, `request` real, respawn, mobile).
- **Roblox reais**: lookup/Open Cloud foram testados contra mocks; o formato exato `gamePassDetails` da API Beta foi tratado defensivamente (formato desconhecido ⇒ `unavailable`, nunca `owned`). Valide com uma compra real em staging.
- Motor de piano original (ausente do repositório).
- Carga/penetração. `npm audit` ainda lista avisos em dependências **transitivas de desenvolvimento** (ex.: `tmp`) e moderados; revisar antes de produção.
