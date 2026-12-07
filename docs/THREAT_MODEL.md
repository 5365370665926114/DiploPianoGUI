# Modelo de ameaças — DiploPianoGUI

## 1. Ativos protegidos

| Ativo | Por quê importa |
|---|---|
| Chaves de licença (em claro, só no momento da emissão) | Dão acesso ao plano |
| Hash HMAC das chaves, segredos `LICENSE_*`, `ADMIN_AUTH_SECRET` | Vazamento permitiria forjar tokens/validar chaves |
| `ROBLOX_OPEN_CLOUD_API_KEY` | Leitura de inventários via Open Cloud |
| Catálogo (principalmente payloads da comunidade) | Valor do plano Premium |
| Cotas, histórico, favoritos | Integridade do produto |
| Contas de administrador | Revogar/emitir/alterar catálogo |

## 2. Atores

- **Usuário legítimo** (FREE/PREMIUM).
- **Usuário malicioso com executor**: controla totalmente o próprio cliente Luau e a rede dele.
- **Terceiro na internet**: sem chave, tenta enumerar chaves, abusar de endpoints, forçar emissão.
- **Revendedor/compartilhador**: distribui uma chave Premium válida.
- **Administrador comprometido** (senha vazada).
- **Dependência/supply chain** comprometida.

## 3. O que o servidor consegue garantir

- Que uma chave só é aceita se o HMAC dela existe, está `active` e não expirou (256 bits de entropia: enumeração inviável; ainda há rate limit).
- Que **plano, catálogo permitido, cota, histórico e favoritos são decididos no servidor** a cada requisição (o plano nunca é lido do cliente; o token só carrega `session id`, e o plano vem do banco).
- Que Premium só é emitido com Game Pass `owned` confirmado pela Open Cloud (estados incertos nunca concedem).
- Que a emissão por usuário/plano/dia é única, mesmo sob concorrência (advisory lock + constraint única) e idempotente (retry devolve a mesma chave durante o TTL).
- Que a 101ª sessão FREE é negada atomicamente (`INSERT … ON CONFLICT … WHERE plays_count < limite`).
- Que um ticket de reprodução é contado no máximo uma vez, expira em 2 min e só pode ser usado pela licença que o criou (anti-IDOR).
- Que a prova de controle de conta (desafio no perfil público) só é concedida quando o código aleatório de uso único aparece na descrição pública do UserId.
- Que FREE não recebe payload/metadata da comunidade (filtro em SQL; o endpoint de catálogo nunca envia payloads).

## 4. O que o executor NÃO consegue garantir

1. **Identidade do `LocalPlayer`.** O cliente envia `UserId` como valor *declarado*. Quem controla o executor pode alterar esse valor. Não existe como o próprio script produzir prova criptográfica da sessão Roblox. A checagem `chave ↔ UserId` reduz compartilhamento casual, mas **não é autenticação forte**. Atestação real exigiria um componente confiável dentro de uma experiência Roblox ou um fluxo oficial (OAuth/OpenID do Roblox) — **não implementado**; não fingimos essa garantia.
2. **Que uma música realmente tocou.** A confirmação de início (`/api/music/start`) vem do cliente e pode ser falsificada (para não consumir cota) ou omitida. O ticket de uso único + atomicidade só garantem que **não há dupla contagem** e que **o servidor controla a emissão de payloads**.
3. **Confidencialidade do token de sessão e do payload entregue.** Ambos vivem na memória do executor, que o usuário controla. Um usuário Premium pode extrair payloads que ele já tem direito de ouvir.
4. **Integridade do cliente.** O script pode ser alterado; toda regra de negócio relevante está no servidor.

## 5. Vetores de abuso e mitigações

| Vetor | Mitigação | Risco residual |
|---|---|---|
| Brute force/enumeração de chaves | 256 bits, resposta única `INVALID_KEY`, rate limit por IP/UserId/hash da chave (PostgreSQL, distribuído) | Botnet gigantesca irrelevante frente à entropia |
| Forjar token | HMAC-SHA256 com segredo próprio, expiração 10 min, sessão revogável em DB | Vazamento do segredo = comprometimento total |
| Plano forjado no cliente | Plano sempre relido do DB; token adulterado é rejeitado (teste) | — |
| Compartilhar chave Premium | Máx. 3 sessões ativas por licença; vínculo ao UserId; revogação admin; reemissão diária supersede a antiga | Compartilhador pode declarar o UserId correto (limitação 4.1) |
| Falsificar UserId | Documentado como checagem de consistência | **Aceito** |
| Comprar Game Pass e pedir reembolso | Revalidação a cada ≤6 h na renovação de sessão; `not_owned` revoga | Janela de até 6 h + janela de graça de 48 h se a API estiver indisponível |
| Burlar cota do FREE (cliente modificado) | Payload só sai via `authorize` (que checa cota); contagem server-side | Cliente pode pedir payloads e não confirmar o início (limitação 4.2); `authorize` bloqueia ao atingir o limite de **confirmações** |
| Roubar chave durante emissão | HTTPS; chave exibida uma vez; ciphertext temporário (AES-256-GCM, TTL 15 min) apagado no ack | XSS no portal exporia a chave: CSP/headers + React escapando |
| Reuso de nonce / desafio vencido | Uso único atômico, TTL 10 min, desafios antigos invalidados, limite de tentativas | — |
| Falso `not_owned` por indisponibilidade | Estados distintos; `unavailable/rate_limited/misconfigured` nunca viram `not_owned` nem são cacheados como tal; circuit breaker | Usuário precisa tentar de novo |
| Inventário privado | Tratado como `misconfigured`/indisponível — Premium **não** é concedido; documentado | Usuário deve tornar o inventário público |
| IDOR (histórico/favoritos/tickets de outra conta) | Todas as queries filtram pelo `userId`/`licenseId` do **token autenticado** | — |
| CSRF/origens no portal e admin | Checagem de `Origin` em métodos mutáveis; cookie admin `HttpOnly; SameSite=Strict` | — |
| Admin comprometido | Senha scrypt + TOTP obrigatório, RBAC (viewer/admin/owner), rate limit, auditoria em `diplo_security_events` | TOTP sem proteção anti-replay dentro da janela de 30 s |
| Supply chain (UI) | Nenhuma biblioteca de terceiros embutida; build falha se detectar `loadstring`/`HttpGet`/Studio-only | Ferramentas de build (npm) seguem exigindo `npm audit` |
| Backend entregando código executável | O cliente nunca usa `loadstring`; o backend só devolve JSON | O *download* do `.lua` é um arquivo estático escolhido pelo usuário |

## 6. Riscos residuais (resumo)

1. Falsificação de UserId e de confirmações de início por clientes modificados.
2. Revendas de chaves Premium dentro do limite de sessões simultâneas.
3. Disponibilidade da Open Cloud e política de privacidade de inventário do Roblox afetam o Premium.
4. A API de inventário Open Cloud está marcada **Beta**; o formato `gamePassDetails` é validado defensivamente e qualquer formato desconhecido resulta em `unavailable` (nunca em `owned`).
5. Rate limit em PostgreSQL adiciona carga ao banco (aceitável nesta escala; trocável por Redis/Upstash).
