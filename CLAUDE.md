# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Addon **Messenger Chat** para **World of Warcraft Forever** (cliente da família retail, interface 16001, build 16000–16999) e **Retail** (12.1.x), com um só `.toc` (`## Interface: 16001, 120105, 120107`) e um só zip: substitui visualmente o chat por balões estilo mensageiro. O usuário fala português; mensagens de commit, `docs/` e textos de teste (`describe`/`it`) são em português (pt-BR), mas **comentários no código e o README são em inglês** (Lua, Python, shell, XML, `.toc`). O README fica na raiz do repositório.

## Comandos

Tudo roda a partir da raiz do repositório (o addon fica em `MessengerChat/`).

```bash
tools/check.sh          # sintaxe Lua 5.1 (luajit -b), grep de construções proibidas em 5.1 e todos os testes busted
tools/install.sh        # empacota (tools/package.sh -> dist/MessengerChat-<versão>.zip) e instala na pasta AddOns do jogo
python3 tools/make_media.py   # regera as texturas PNG de MessengerChat/Media (sem PIL; escreve PNG à mão)
```

Um teste só (busted instalado via `luarocks --local`):

```bash
cd MessengerChat && eval "$(luarocks path --local)" && ~/.luarocks/bin/busted tests/tabs_spec.lua
~/.luarocks/bin/busted --filter "sussurro" tests/filters_spec.lua
```

- **Depois de cada mudança, rode `tools/install.sh`.** No jogo basta `/reload`, **exceto** se o `.toc` mudou ou se há arquivo novo (Lua, PNG, fonte): aí o cliente precisa ser fechado e aberto (o `.toc` e a lista de arquivos só são lidos ao abrir). Diga isso ao usuário.
- As pastas AddOns vêm de `CB_ADDONS_DIR` (várias separadas por `:`) ou de `tools/.addons-dir` (uma por linha, fora do git): hoje `_forever_` e `_retail_`; pasta ausente é pulada.
- Nada no código distingue os clientes: diferenças entre Forever e Retail se resolvem checando a API (`Compat`), nunca pelo número da build. Patch novo do Retail: acrescentar o número em `## Interface:`.
- Não há como rodar o jogo daqui: validação no cliente é feita pelo usuário (prints). Dê roteiros de teste e comandos `/run`/`/dump` (máx. 255 caracteres por linha de chat). Crashes nativos ficam em `<_forever_>/Errors/*Crash*.txt`.
- Comandos no jogo: `/mc` (`native`, `reset`, `test` injeta mensagens de exemplo, `debug`, `stats`, `version`, `config`).

## Restrições da plataforma

- **Lua 5.1** (sem `goto`, `//`, operadores bit a bit); namespace `local addonName, ns = ...`; nada global além de `MessengerChatDB`, `SLASH_MESSENGERCHAT*` e frames com `ns.GlobalName(...)` (prefixo em `ns.PREFIX`, fácil de renomear).
- **Taint:** nunca substituir funções/scripts da Blizzard; só `hooksecurefunc`/`HookScript`, `SetParent`/`SetPoint`. Mudanças em frames protegidos vão por `Compat.RunOutOfCombat`.
- **Valores secretos** (combate/instância): sempre `Compat.IsSecret`/`issecretvalue` antes de `type`, comparação, concatenação ou `string.*`. Mensagem secreta vira balão tracejado ("em combate") e é recuperada depois (`Ingest/Recovery.lua`, via `C_ChatInfo` por `lineID`).
- **Achados validados no cliente Forever** (não regredir; o addon também funciona no Retail desde a 1.5.0):
  - Caminhos de textura precisam da extensão `.png` explícita.
  - Links clicáveis usam frames do `InlineHyperlinkFrameTemplate` (handler seguro da Blizzard); um `OnHyperlinkClick` próprio impede o menu de jogador (botão direito no nome).
  - A fonte Lato **nunca** pode entrar num `CreateFontFamily` (derrubou o cliente). Fontes são sempre aplicadas por objeto (`SetFontObject`): Lato num `CreateFont` simples; texto com coreano/chinês/cirílico (ou secreto) usa família montada só com fontes do jogo (`Rows.SetFont(fs, delta, text)`). Não usar `fs:SetFont` direto (tem prioridade sobre objetos e impede a troca). A caixa de digitação da Blizzard mantém a fonte dela.
  - Fontes chinesas não existem neste cliente (o chat nativo também mostra quadrados).
- Não presumir APIs: checar com `type(...) == "function"`/`Compat.Resolve("A.B")`/`Compat.HasTemplate` e cair num caminho alternativo.

## Arquitetura (visão geral)

Ordem de carga e de eventos importa: veja `MessengerChat.toc`. Ciclo de vida em `Core/Init.lua`: `ADDON_LOADED` → `Config.ApplyDefaults` → `Config.Migrate` → `Config.Sanitize` → `ns.Fire("DB_READY", db)`; `PLAYER_LOGIN` → `ns.Fire("ENABLE")`. Módulos se comunicam por `ns.On/ns.Fire` (`MESSAGE_ADDED`, `MESSAGES_TRIMMED`, `MESSAGES_UPDATED`, `MESSAGE_RECOVERED`, `THEME_CHANGED`, `NATIVE_TOGGLED`, `FRAME_RESIZED`), cada listener em `pcall`.

**Híbrido:** o chat nativo continua vivo (fonte dos dados), mas invisível — `UI/NativeChat.lua` reparenta os frames para um "hider". Nosso frame (`UI/MainFrame.lua`) ocupa o lugar; outros módulos **emprestam frames originais da Blizzard** e os devolvem ao estado original no `/mc native` (`NATIVE_TOGGLED`):
- `UI/EditBox.lua`: `ChatFrame1EditBox` no rodapé (comandos protegidos continuam funcionando).
- `UI/SideBar.lua`: botões Social/Canais/voz/menu do chat numa barra à esquerda (resiste a outros addons que zeram alpha/mouse, ex. EllesmereUI).
- `UI/CombatLog.lua`: aba "Registro de combate" mostra o `ChatFrame2` + barra de filtros.
- `NativeChat.Unstash`/`Owns` coordenam quem é dono de cada frame emprestado.

**Ingestão** (`Ingest/`): hook em `AddMessage` de cada chat frame (`AddMessageHook.lua`) + um **filtro observador** registrado por último em `ChatFrameUtil.AddMessageEventFilter` (`Events.lua`) que guarda os args pós-filtro por `lineID` em `LineCache`. Eventos estruturados viram `Model/Message.FromEvent`; o resto (sistema, prints de addons) vira linha simples. Dedup entre janelas por `lineID` ou por texto.

**Modelo** (Lua pura, testável):
- `Model/MessageStore.lua`: lista única com índice por aba (`msg.tab`, mapeado em `Config.EVENT_TAB`), não lidas, limite com folga, e **visões** (`AddView(key, predicate)`) para filtros criados pelo usuário (uma mensagem pode estar numa aba e em várias visões).
- `Model/Timeline.lua`: transforma a aba em itens exibidos (separador de data, agrupamento `continued`, `prevKind` para espaçamento).
- `Model/TabState.lua`: abas ligadas (`TabState.List`), filtros por canal/conversa (`FilterFor`/`Predicate`; sussurro = conversa com uma pessoa, Battle.net pela BattleTag), largura das abas (`Fit`), memória de rolagem.
- `Model/History.lua`: histórico entre sessões (Battle.net salvo com BattleTag e religado ao amigo via `History.Relink`).

**Renderização:** `UI/MessageList.lua` usa `WowScrollBoxList` virtualizado (fallback `UI/FallbackList.lua`); cada tipo de linha em `UI/Rows/*` registra `Measure`/`Init` (`Rows.Register`), com medição em cache por largura. `UI/Rows/Common.lua` concentra fontes, medição, cores e texturas por papel.

**Temas** (`Core/Themes.lua`): cada tema define cores (copiadas para a mesma tabela `Config.COLORS`, que outros módulos guardam por referência) e o arquivo/margem 9-slice de cada **papel** de textura (`bubble`, `window`, `tab`, `pill`...). Crie texturas temáveis com `Rows.Themed(parent, role)`; trocar tema dispara `THEME_CHANGED` e tudo repinta sem `/reload`. Tema padrão `MESSENGERCHAT` ("Moderno"); `MINIMAL` ("Minimal", inspirado no EllesmereUI).

**Opções:** `Config.OPTIONS` (path no DB, tipo `slider`/`check`/`choice`, `apply`) é a fonte única; `UI/Options.lua` monta o painel nativo (Opções > AddOns) a partir dela e aplica com debounce via `APPLIERS[opt.apply]`. Mudou um padrão que já está salvo nas SavedVariables do usuário? Adicione um passo em `Config.Migrate` (sobe `styleVersion`, só altera valores ainda no padrão antigo) e o teste correspondente.

**Localização:** `Core/Locale.lua` (enUS, ptBR, resolução preguiçosa) + `Locales/*.lua` (deDE, esES, esMX, frFR, itIT, koKR, ruRU, zhCN, zhTW). Todo texto novo entra em **todos** os idiomas; `tests/locale_spec.lua` exige as mesmas chaves e os mesmos `%s`/`%d`. Toda opção precisa de `OPT_<key>`.

## Testes

`MessengerChat/tests/*_spec.lua` com helper `tests/helpers/env.lua` (`WowEnv.load_pure()` carrega os módulos puros na ordem do `.toc` — inclua módulos puros novos em `M.PURE`; `WowEnv.secret()` cria valores secretos falsos que dão erro em qualquer operação). Código que só roda no jogo fica atrás de `if ns.On then ... end` para os módulos puros carregarem nos testes.

## Outros

- `Media/` é gerado por `tools/make_media.py` (inclui `Logo.png`); prévias de tema em `Media/Themes/` são prints do usuário. Lato (OFL) em `Media/Fonts/` com aviso em `THIRD_PARTY_NOTICES`.
- Licença MIT: `LICENSE` na raiz e uma cópia idêntica em `MessengerChat/LICENSE` (vai no .zip); mantenha as duas iguais.
- Repositório git em https://github.com/victorvazdev/messenger-chat (branch `main`). Ideias de WhisperMessenger e EllesmereUI foram usadas sem copiar código (sem créditos no README nem na página do CurseForge, por escolha do usuário); se um dia copiar código MIT, registre em `THIRD_PARTY_NOTICES`.
