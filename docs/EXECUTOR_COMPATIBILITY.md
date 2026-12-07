# Compatibilidade com executores

**Não declaramos compatibilidade universal.** O cliente detecta capacidades em runtime (cada uma testada com `pcall`) e degrada com mensagens claras.

## Capacidades detectadas

| Capacidade | Detecção | Se ausente |
|---|---|---|
| Raiz da UI | `gethui()` → `CoreGui` (probe com Folder) → `PlayerGui` | usa o próximo; se nenhum funcionar, aborta com aviso |
| `syn.protect_gui` | só usada ao anexar em `CoreGui` | ignorada |
| HTTP | `request`, `http_request`, `syn.request`, `http.request`, `fluxus.request` | tela de licença bloqueada: "executor não oferece função HTTP" |
| Área de transferência | `setclipboard`, `toclipboard`, `set_clipboard`, `Clipboard.set` | botão "Copiar" some; link exibido em caixa selecionável + aviso |
| Arquivos | `readfile`/`writefile`/`isfile` | preferências só na sessão |
| Nome do executor | `identifyexecutor()` | "desconhecido" (apenas exibido) |

Opções de teste/diagnóstico: antes de executar, `getgenv().DiploPianoOptions = { disable = { "gethui", "CoreGui", "http", "clipboard", "fileio", "protect_gui" } }` simula ausência de capacidades.

## Integração com o piano original

Veja `executor/src/engine/OriginalPiano.lua` (contrato `LoadSong/Play/Stop` + opcionais). O repositório recebido **não continha** o script original; portanto a integração é uma interface documentada e **nenhuma lógica musical foi reescrita**.

## O que foi testado

- Fluxo completo do bundle em VM Lua (fengari) com mock Roblox: gate, validação, 8 abas, reprodução via engine simulado, minimizar/reabrir, reescala por resolução, re-execução, cleanup, fallbacks (sem gethui/CoreGui, sem HTTP, sem clipboard). Ver `docs/TEST_REPORT.md`.
- **NÃO testado** em executores reais neste ambiente (sem Roblox/executor disponível). Itens 54 (respawn real) e 57 (dois executores reais) do plano de testes permanecem **manuais**.

## Checklist manual (execute em ≥2 executores antes de publicar)

1. Executar o `.lua` baixado do portal → aparece a tela de chave.
2. Chave inválida/revogada/de outro UserId → mensagens distintas.
3. Chave válida → janela abre; arrastar pela barra; minimizar (–) e reabrir pelo botão "D" ou `RightShift`.
4. Biblioteca carrega (após cadastrar músicas); buscar, filtrar, favoritar (★).
5. Com o motor conectado: tocar, pausar, parar, trocar de música (sem sobreposição), trocar de aba (sem reinício).
6. Morrer/respawnar: a janela permanece (ResetOnSpawn=false) e o player mantém o estado.
7. Executar o script de novo → uma única janela, uma única reprodução.
8. Fechar (×) → nenhuma GUI/conexão restante (`gethui():GetChildren()`).
9. Redimensionar a janela do jogo / testar mobile → escala automática, sem controles cortados.
10. FREE: aba Comunidade mostra bloqueio e não gera requisição; 101ª sessão do dia é negada.

## Limitações conhecidas do cliente

- Ícones são glifos de texto (sem assets externos); capas externas `https://` não podem ser renderizadas pelo Roblox (só `rbxassetid://`), então usa-se placeholder gerado.
- Redimensionar a janela manualmente não foi implementado (escala automática + rolagem interna).
- `DELETE` com corpo (limpar histórico) depende de o `request` do executor aceitar corpo em DELETE.
