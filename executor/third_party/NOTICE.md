# Bibliotecas de terceiros e referências visuais

## Código de terceiros embutido no bundle

**Nenhum.** A interface do DiploPianoGUI foi construída com `Instance.new` (módulos em `executor/src/modules/`). Nenhuma biblioteca de UI foi incorporada, baixada em runtime ou executada por `loadstring`.

## Pesquisa realizada (referência de arquitetura, sem cópia de código)

Verificada em GitHub API (metadados e estrutura do repositório) durante o desenvolvimento. **Limite honesto:** a auditoria foi de metadados, licença, estrutura e README; o código-fonte dessas bibliotecas **não foi auditado linha a linha**, e por isso nenhuma foi incorporada.

| Biblioteca | Licença (GitHub) | Último push observado | Observações | Decisão |
|---|---|---|---|---|
| [WindUI](https://github.com/Footagesus/WindUI) | MIT | 2026-10 (ativo) | Beta, 19 issues abertas; referência de navegação/temas/componentes | Só referência |
| [AxiomUI](https://github.com/Ryanabcraft/AxiomUI) | **NOASSERTION** (licença não identificada) | 2026-09 | 1 estrela, projeto jovem; bundle em `dist/` | **Não usar** (licença incerta) — referência de estrutura de janela compacta/sidebar |
| [Sypse-UI](https://github.com/Sypse/Sypse-UI) | **Sem licença** | 2026-09 | Arquivo único; sem licença não há direito de reutilização | **Não usar** — referência de detecção `gethui`/`CoreGui`/`PlayerGui` (implementada de forma independente) |
| [LinoriaLib](https://github.com/violin-suzutsuki/LinoriaLib) | MIT | 2024-08 (parada) | 19 issues, sem manutenção recente | Só referência (tabs/sections) |

### Decisão

Construção própria com Instances nativas. Vantagens: zero risco de supply chain, bundle único auditável, identidade visual própria (grafite + vermelho), sem dependência de licença incerta. As ideias aproveitadas (sidebar + área de conteúdo, janela compacta, fallback de raiz da UI, páginas lazy com estado preservado) são padrões gerais e foram reimplementadas do zero.

Se no futuro uma dessas bibliotecas for incorporada: fixar commit/release, incluir a licença neste diretório, auditar webhooks/URLs/telemetria/`getgenv`/arquivos/payload remoto e registrar as alterações aqui.

## Dependências do portal (npm)

Versões fixas em `package.json`: `next`, `react`, `zod`, `drizzle-orm`, `pg`, `tailwindcss`. Dev/test: `tsx`, `luaparse` (parser Lua para validar sintaxe no build), `fengari` (VM Lua para testes). Nenhuma é enviada ao executor.
