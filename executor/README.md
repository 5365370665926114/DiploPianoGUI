# DiploPianoGUI — cliente de executor

Script **único** (`dist/DiploPianoGUI.lua`) para executores Roblox. Não é LocalScript, não usa Studio, não depende de `StarterGui`/`ReplicatedStorage`/Remotes, e não carrega código remoto.

## Estrutura

```
src/DiploPianoGUI.lua      entrada
src/config.lua             constantes (ApiBase = placeholder substituído no build/download)
src/modules/               Bootstrap, RuntimeCapabilities, Interface, Components, Navigation, Pages, Theme,
                           MusicPlayer, MusicCatalog, Favorites, History, LicenseManager, ApiClient,
                           Notifications, Settings, Cleanup, Signal
src/engine/OriginalPiano.lua   ← PONTO DE INTEGRAÇÃO com o piano original
build.mjs                  gera dist/ (valida sintaxe com luaparse; falha se houver padrões proibidos)
```

Os módulos usam sintaxe compatível com Lua 5.1/Luau (sem `continue`, `+=` ou anotações de tipo) para poderem ser validados pelo `luaparse`.

## Build

```bash
node executor/build.mjs
DIPLO_API_BASE=https://seu-dominio.vercel.app node executor/build.mjs   # fixa o endereço no arquivo
```

Sem `DIPLO_API_BASE`, o arquivo mantém `__DIPLO_API_BASE__` e **recusa funcionar** ("não configurado") — o portal substitui pelo próprio endereço no download (`/api/executor/download`).

## Contrato do motor de piano (obrigatório para tocar)

O original **não estava no repositório**; a GUI só conversa com ele por esta interface, sem reimplementar notas/teclas:

```lua
-- Obrigatório (chamados como engine:Fn(...))
engine:LoadSong(song) -> true | false, "erro"   -- song = {id,title,artist,category,payload,payload_format}
engine:Play()
engine:Stop()
-- Opcional (a GUI só habilita o controle correspondente se existir)
engine:Pause() / Resume() / Next() / Previous()
engine:GetPlaybackState() -> {state="playing|paused|stopped|finished", position=seg?, duration=seg?}
engine:SetVolume(v)        -- 0..1
engine:OnNote(cb)          -- cb("C4"); alimenta a visualização de teclado (somente notas reais)
engine:Cleanup()
```

`song.payload` é o texto armazenado no catálogo, **no formato original do seu piano** (o servidor não o interpreta).

Duas formas de conectar:

1. **Sem rebuild:** execute seu piano antes, de modo que ele faça `getgenv().DiploPianoEngine = { LoadSong = ..., Play = ..., Stop = ... }`.
2. **Embutido:** implemente `OriginalPiano.Create()` em `src/engine/OriginalPiano.lua` retornando o engine e rode `node executor/build.mjs`.

Fluxo de reprodução: `authorize` (servidor valida plano/catálogo/cota e devolve ticket + payload) → `engine:LoadSong` → `engine:Play` → `start` (ticket de uso único; é aqui que a cota é contada). Se o carregamento falhar, **nada é contado**.

## Teclas e janela

`RightShift` minimiza/reabre. Arraste pela barra superior. `–` minimiza (botão flutuante "D" reabre). `×` pede confirmação e faz cleanup completo (GUI, conexões, loops, engine).

## Diagnóstico

`getgenv().DiploPianoOptions = { disable = { "gethui", "CoreGui", "http", "clipboard", "fileio" } }` antes de executar simula executores com menos recursos.
