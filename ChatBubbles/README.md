# Chat Bubbles

Addon para **World of Warcraft Forever** (`## Interface: 16001`) que troca o visual do chat nativo por um chat estilo mensageiro: mensagens em balões, nome na cor da classe, horário no canto e abas que filtram uma lista única.

O chat nativo continua funcionando por baixo, invisível. A caixa de digitação é a da própria Blizzard, então `/cast`, `/target`, macros e todos os slash commands continuam funcionando.

## Instalação

1. Baixe o pacote `ChatBubbles-<versão>.zip`.
2. Extraia na pasta de addons do WoW Forever, de modo que fique `Interface/AddOns/ChatBubbles/ChatBubbles.toc`:
   - Windows: `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\`
   - macOS: `/Applications/World of Warcraft/_forever_/Interface/AddOns/`
3. No jogo, ative **Chat Bubbles** na lista de addons.

Outros addons que também redesenham o chat (por exemplo EllesmereUIChat, Prat, Chatter) podem disputar os mesmos frames. Se algo estranho aparecer, desative-os para comparar.

### Desenvolvimento

`tools/install.sh` (na raiz do repositório) gera o pacote (`tools/package.sh`, sem `tests/`) e substitui a pasta no jogo. A pasta AddOns vem de `CB_ADDONS_DIR` ou de `tools/.addons-dir` (uma linha, fora do git):

```bash
tools/install.sh
```

Depois basta `/reload` no jogo. Se o `.toc` mudou (arquivo novo), feche e abra o jogo: o `.toc` só é lido quando o cliente abre.

## Comandos

| Comando | O que faz |
|---|---|
| `/cb` | Ajuda |
| `/cb config` | Abre as opções no painel nativo (Opções > AddOns > Chat Bubbles) |
| `/cb native` | Alterna entre o chat nativo e o Chat Bubbles, sem `/reload` |
| `/cb reset` | Volta posição e tamanho ao padrão |
| `/cb test` | Injeta mensagens de exemplo de todos os tipos (inclusive NPC, emote de chefe e uma simulação de valor secreto). Entram só na lista do addon |
| `/cb debug` | Liga/desliga o registro da ingestão na aba Log (janela, evento, lineID, tipo, aba, descartes) |
| `/cb stats` | Mensagens e não lidas por aba; se o filtro observador está em último |
| `/cb version` | Versão, build do cliente, detecção do Forever e se `issecretvalue` existe |

`/chatbubbles` funciona como `/cb`.

## Opções

| Opção | Padrão | Faixa |
|---|---|---|
| Tamanho da fonte | 15 | 11–20 |
| Fonte moderna (Lato) | ligada | desligada usa a fonte do jogo |
| Opacidade do fundo | 25% (como o chat da Blizzard) | 0–100% |
| Largura máxima do balão | 78% da lista | 60–90% |
| Esmaecer quando inativo | desligado | |
| Opacidade esmaecido | 35% | 10–80% |
| Esmaecer depois de | 15 s | 5–60 s |
| Mensagens mantidas na memória | 2000 | 500–5000 |
| Guardar histórico entre sessões | ligado | |
| Abas (Opções > Abas) | Registro de combate ligado; Local, Guilda, Grupo/Raide, Sussurros, Canais e Log desligados | |
| Sussurro novo cria uma aba para a conversa | ligado | |
| Mensagens guardadas entre sessões | 200 | 50–500 |

Tudo vale na hora e fica em `ChatBubblesDB`. Valores fora da faixa (SavedVariables editadas à mão) são corrigidos ao carregar.

- **Esmaecer quando inativo:** sem interação, o frame vai para a opacidade escolhida. Volta a 100% com o mouse em cima, com a caixa de digitação em uso ou com uma mensagem nova. Usa um `OnUpdate` próprio, não `UIFrameFadeIn/Out` (que espalham taint).
- **Histórico entre sessões:** vem ligado e fica salvo em texto no arquivo de SavedVariables (dá para desligar nas opções). Não são guardadas mensagens secretas, linhas de `/cb debug` e `/cb test`, Sussurros de Battle.net são guardados com a BattleTag e o nome legível (o nome original vem num código que só vale na sessão); na sessão seguinte voltam com o nome legível e são religados ao amigo quando a lista do Battle.net carrega. As mensagens restauradas não contam como não lidas.

## Idiomas

Todos os idiomas do WoW: inglês (EUA e Reino Unido), português (Brasil), alemão, espanhol (Espanha e México), francês, italiano, coreano, russo e chinês (simplificado e tradicional). O idioma segue o do cliente. Mensagens só com letras latinas usam a Lato (ou a fonte do jogo). Mensagens com coreano, chinês ou cirílico usam uma família de fontes montada só com as fontes do próprio jogo (um arquivo por alfabeto, escolhido letra por letra), então aparecem certas mesmo com o cliente em português. A Lato nunca entra numa família de fontes: isso derrubava o cliente do Forever. A caixa de digitação fica com a fonte da Blizzard. Com o cliente em russo, coreano ou chinês, até as letras latinas usam a fonte do jogo.

## Temas

Em Opções > AddOns > Chat Bubbles > Aparência > Tema, com uma prévia de cada tema (imagens em `Media/Themes/`). A troca vale na hora; ao escolher um tema, a opacidade do fundo vai para a sugerida por ele (dá para ajustar depois).

| Tema | Visual |
|---|---|
| **Moderno** (padrão) | Cinzas quentes e destaque laranja-argila, cantos bem arredondados, abas em formato de aba soltas acima da janela, fundo preto a 25% como o chat da Blizzard |
| **Minimal** | Inspirado no visual padrão do EllesmereUI (com crédito, sem código copiado): painel quase preto com toque azul-petróleo (45%, como os espaços vazios da barra de ações), borda preta fina, cantos retos, balões com cantos discretos, destaque verde-água (#0CD29F) e abas dentro do painel com sublinhado na ativa |

Os temas ficam em `Core/Themes.lua` (cores e a forma de cada textura); um tema novo é uma entrada a mais nessa tabela.

## Barra lateral

À esquerda da janela ficam os botões da lateral do chat da Blizzard: **Social** (amigos online e convites rápidos, com o contador), **Canais e voz** (surdo/mudo aparecem num canal de voz), **texto-para-fala** (se o cliente tiver) e, embaixo, o **menu do chat** (emotes, idiomas, comandos). São os botões originais reparentados, então tudo funciona como no chat nativo. Dá para desligar em `/cb config` (Aparência > Barra lateral); com `/cb native` eles voltam ao lugar original.

## Outros addons de chat

Addons que também substituem o chat (como o **EllesmereUI Chat**) não convivem com o Chat Bubbles: os dois desenham o chat e ele aparece duplicado. Com o EllesmereUI Chat carregado, o Chat Bubbles avisa uma vez no login. Para ficar só com o Chat Bubbles, desative o addon "EllesmereUI Chat" na lista de AddOns (o resto do EllesmereUI continua) ou oculte o chat dele nas opções do EllesmereUI; para ficar só com o EllesmereUI, use `/cb native`.

A barra lateral mantém os botões da Blizzard visíveis e clicáveis mesmo que outro addon de chat tente apagá-los (o EllesmereUI Chat os deixa transparentes e sem clique); ao sair da barra eles voltam ao estado em que estavam.

## Abas

- **Registro de combate**, ao lado de Geral: mostra a janela de registro de combate da própria Blizzard (com a barra de filtros) dentro do chat. Não passa pela lista de balões; os frames originais são emprestados enquanto a aba está aberta e voltam ao lugar ao sair dela ou com `/cb native`.

| Aba | Mostra |
|---|---|
| Geral | Tudo |
| Local | Dizer, grito, emotes, falas e emotes de NPC (inclusive sussurro de NPC) |
| Guilda | Guilda e oficiais |
| Grupo/Raide | Grupo, líder, raide, aviso de raide, instância |
| Sussurros | Sussurros de jogadores e Battle.net, enviados e recebidos |
| Canais | Canais numerados (Geral, Comércio, Procurar Grupo, personalizados) |
| Log | Sistema, saque, dinheiro, XP, reputação, conquistas, `print` de addons |

- As abas são filtros da mesma lista. O mapeamento evento → aba fica só em `Config.EVENT_TAB` (`Core/Config.lua`).
- Cada aba fixa liga e desliga em Opções > AddOns > Chat Bubbles > Abas. Por padrão só o Registro de combate vem ligado.
- **Conversas de sussurro:** o primeiro sussurro trocado com alguém (recebido ou enviado) cria sozinho uma aba só daquela conversa, sem trocar a aba atual; a mensagem recebida já conta como não lida e a aba fica destacada. Desligável em Opções > Abas.
- **Filtro de um canal:** botão direito na etiqueta de um balão (ex.: "2. Comércio", "Guilda") abre um menu para criar uma aba só com aquele canal (ou tipo de mensagem). Em sussurros, o filtro é **da conversa** com aquela pessoa (recebidos e enviados); no Battle.net, pela BattleTag. Clique esquerdo na etiqueta abre o filtro, se ele existir. Botão direito na aba do filtro o remove. Os filtros ficam salvos.
- **Botão direito no nome** de um jogador abre o menu de jogador da Blizzard (Convidar, Sussurrar, Ignorar, Denunciar...).
- Selo com as não lidas em cada aba, menos na ativa e em Geral; suas mensagens não contam. Sussurro novo também destaca a aba em roxo.
- Os contadores de todas as abas zeram quando você rola a aba Geral (roda do mouse ou barra) ou envia uma mensagem.
- Abas de filtro sem nenhuma mensagem ficam ocultas e aparecem com a primeira mensagem; Geral e a aba selecionada sempre aparecem.
- Mensagens novas entram com fade, e a lista rola de forma animada até elas.
- Rolagem: se você estava no fim, a nova aba abre no fim; senão, ela volta à posição em que foi deixada.
- A aba ativa fica salva. Arrastar uma aba ou o cabeçalho move o frame; a alça no canto inferior direito redimensiona.

## Linhas

| Linha | Quando |
|---|---|
| Balão | Fala de jogador ou NPC. Nome na cor da classe e clicável (esquerdo: sussurrar; direito: menu de jogador), etiqueta do canal na cor do tipo de chat, horário no canto. Mensagens seguidas do mesmo remetente e canal, com menos de 2 min, ficam coladas e o nome aparece só no primeiro balão |
| Minhas mensagens | À direita, verde-escuro, sem nome (só a etiqueta; em sussurro, "Sussurro para Fulano") |
| Sussurro recebido | Balão roxo |
| NPC | Tom pergaminho, nome em cor fixa, etiqueta "NPC" |
| Grito e aviso de raide | Texto maior, na cor do canal |
| Valor secreto | Balão neutro tracejado com cadeado e "em combate", com a linha como chegou (ver abaixo) |
| Linha simples | Sistema, saque, conquistas, `print` de addons: texto menor na cor original, sem fundo |
| Emote | `/e`, emotes de texto e de NPC: centralizado, laranja (o cliente não tem fonte itálica por padrão) |
| Faixa de chefe | `CHAT_MSG_RAID_BOSS_EMOTE`, na largura toda |
| Data | "Hoje", "Ontem" ou a data, quando o dia muda |

Links de item, feitiço, missão, conquista e jogador são clicáveis e mostram a tooltip no hover. Em combate, clicar num item ou feitiço abre a tooltip fixa direto.

## Como funciona

### Chat nativo escondido

Os frames (`ChatFrameN`, `ChatFrameNTab`, `ChatFrameNButtonFrame`, `GeneralDockManager`, botões de menu/canal/voz, `QuickJoinToastButton`) são **reparentados para um frame oculto**:

- `Hide()` foi descartado porque a Blizzard chama `Show()` nesses frames em vários pontos (dock, abas, janelas temporárias). Seria preciso um hook em `Show` que esconde de novo, gerando um vaivém.
- Só alpha 0 deixaria os frames recebendo clique (links invisíveis) e brigando com o fade das abas.
- Com o pai oculto, `IsShown()` continua `true` para o código da Blizzard, nada é desenhado e eventos e `AddMessage` continuam funcionando. Nenhuma função da Blizzard é substituída.
- Restaurar é devolver o pai original (`/cb native`), sem `/reload`.
- Janelas criadas depois (sussurro temporário, "Nova janela") são escondidas por hooks em `FCF_OpenTemporaryWindow`, `FCF_OpenNewWindow` e `FCF_DockFrame`.

### Caixa de digitação

A `ChatFrame1EditBox` é reparentada para o rodapé do frame, e as texturas de borda dela recebem alpha 0, com um fundo próprio atrás. Hooks em `SetPoint`/`SetParent` da própria caixa a devolvem ao rodapé se a Blizzard reposicioná-la. Ao ativar, o `ChatFrame1` é selecionado no dock para que Enter abra essa caixa. No estilo de chat "IM" a Blizzard esconde a caixa quando ela perde o foco; nesse caso aparece a dica "Pressione Enter para digitar".

### Ingestão: filtro observador + hook de AddMessage

Validado no cliente 16001: o hook de `AddMessage` recebe `(self, text, r, g, b, chatTypeID, accessID, typeID, event, eventArgs, formatter)`. O `eventArgs` traz os argumentos do evento, mas **de antes** dos filtros de terceiros (`ChatFrameUtil.AddMessageEventFilter`); só o texto formatado reflete os filtros.

- **Filtro observador** (`Ingest/Events.lua`): registrado em todos os eventos que viram balão, emote ou faixa (`Config.EVENT_KIND`), sempre em **último** na fila de filtros. Recebe os argumentos já modificados pelos outros filtros, guarda por `lineID` e não altera nada. Se outro filtro descartar a mensagem, ele nem é chamado. Um hook em `AddMessageEventFilter` o move de volta para o fim quando outro addon adiciona um filtro depois.
- **Hook de AddMessage** (`Ingest/AddMessageHook.lua`), com `hooksecurefunc`, em todas as janelas de chat menos o combat log. É a fonte única: só o que a Blizzard realmente exibiria vira mensagem.
- Os filtros de terceiros rodam **uma vez só**, pela Blizzard. Rodar de novo faria filtros com efeito colateral (antispam que descarta repetição, sons, contadores) agirem duas vezes.
- Não há registro próprio de `CHAT_MSG_*`, então não há duas fontes para deduplicar.

**Deduplicação entre janelas** (a mesma linha passa pelo `AddMessage` de cada janela que a exibe):

| Caso | Regra |
|---|---|
| Com `lineID` legível (`eventArgs[11]`) | Só a primeira janela conta |
| Sem `lineID`, texto legível (`print` de addon) | Descarta o mesmo texto vindo de **outra** janela em até 0,5 s; repetição na mesma janela é mantida |
| Sem `lineID`, texto secreto | Só a janela principal (`DEFAULT_CHAT_FRAME`) |

Casos-limite:

- Um tipo ou canal removido de todas as janelas nativas não aparece, igual ao chat nativo.
- Se o observador não tiver os argumentos (ex.: um addon adicionou filtro por um caminho sem hook), o balão usa o `eventArgs` de antes dos filtros (aparece como "args sem filtro" no `/cb debug`).
- Mensagens de sistema, saque, XP etc. usam o texto formatado da Blizzard (já filtrado).

### Valores secretos

Em combate, instâncias e encontros de chefe, texto, remetente e outros campos podem chegar como valores secretos, que addons não podem ler, comparar nem concatenar.

- Todo campo passa por `issecretvalue` (`Compat.IsSecret`) antes de qualquer `type()`, comparação ou `string.*`. Os testes usam um `issecretvalue` falso com valores que dão erro se forem lidos.
- Texto ou nome secretos: balão neutro tracejado, com a linha formatada como chegou (`FontString:SetText` com o valor), sem nome separado, sem agrupar, sem cor de classe. Se o `SetText` falhar, aparece um texto de reserva; se a medida falhar, o balão usa 3 linhas fixas.
- **Recuperação depois do combate** (`Ingest/Recovery.lua`, ideia do WhisperMessenger): mensagens secretas com `lineID` legível ficam numa fila (até 200). Fora de combate, uma vez por segundo, `C_ChatInfo.GetChatLineText` / `GetChatLineSenderName` / `GetChatLineSenderGUID` são consultados; quando os valores voltam legíveis, a mensagem vira um balão normal. Enquanto a API ainda devolve secretos (restrição ativa), a tentativa não conta; respostas vazias contam até 40. O texto recuperado é o original, de antes dos filtros de terceiros, e canais numerados perdem o número.
- Desenhar e medir cada linha rodam em `pcall`: um item problemático vira uma linha vazia em vez de derrubar a lista.

### Renderização

- Lista virtualizada com `ScrollBox` (`WowScrollBoxList`) + `DataProvider` + `MinimalScrollBar`. Um pool de frames por tipo de linha (templates vazios em `UI/Templates.xml`; o conteúdo é montado em Lua no primeiro uso). Sem `ScrollBox` no cliente, cai para uma lista em texto simples (`UI/FallbackList.lua`).
- `Model/Timeline.lua` transforma as mensagens da aba em itens: separador de data quando o dia muda e a marca de agrupamento, calculada dentro da aba.
- A altura de cada item é medida uma vez por largura, com uma FontString escondida, e fica em cache. Ao redimensionar ou mudar a fonte, a lista é refeita.
- Balões, janela, abas e caixa de digitação usam texturas próprias em `Media/` (geradas por `tools/make_media.py`) em 9-slice, pintadas com `SetVertexColor`.

### Combate e desempenho

- Nenhum frame do addon é protegido, e os do chat nativo também não; ainda assim, mexer num frame protegido em combate passa pela fila `Compat.RunOutOfCombat`, executada em `PLAYER_REGEN_ENABLED`.
- Por mensagem: normalização e algumas inserções em tabela. Medir texto só acontece quando o ScrollBox pede a altura.
- Histórico em memória limitado (padrão 2000), cortado a cada 100 mensagens excedentes para refazer a lista de uma vez.
- Filas e caches limitados: `LineCache` (512 lineIDs), recuperação (200 mensagens), cores de classe (2000 GUIDs).

## Limitações conhecidas

- O combat log (`ChatFrame2`) também fica escondido; use `/cb native` para vê-lo.
- Avisos de amigos do Battle.net (`ChatAlertFrame`) continuam com o visual da Blizzard.
- Sem fonte itálica no cliente: emotes são destacados só pela cor e pela centralização.
- Não lidas e histórico só existem a partir do login, a menos que o histórico entre sessões esteja ligado.
- O caso real de valor secreto (instância/encontro de chefe) só pode ser conferido no jogo; o `/cb test` simula o desenho.

## Testes

Os módulos puros (Config, Message, MessageStore, Timeline, TabState, History, LineCache, ingestão, recuperação, fade) são testados com [busted](https://lunarmodules.github.io/busted/), com stubs mínimos da API do WoW. `tools/check.sh` (na raiz do repositório) verifica a sintaxe com LuaJIT, procura construções que o Lua 5.1 não aceita e roda os testes:

```bash
tools/check.sh
```

## Estrutura

```
ChatBubbles/
  ChatBubbles.toc
  Core/Init.lua            namespace, eventos, SavedVariables, ciclo de vida
  Core/Compat.lua          cliente, issecretvalue, Resolve() de APIs, fila de combate
  Core/Config.lua          padrões, opções, mapeamento evento->aba, cores, medidas
  Core/Locale.lua          en-US e pt-BR (base das traduções)
  Locales/                 deDE, esES, esMX, frFR, itIT, koKR, ruRU, zhCN, zhTW (enGB usa en-US)
  Core/Slash.lua           /cb
  Model/Message.lua        normalização, agrupamento, link do nome, recuperação
  Model/MessageStore.lua   lista única, índices por aba, limite, não lidas
  Model/Timeline.lua       itens da lista: datas, agrupamento
  Model/TabState.lua       rolagem por aba, selos, largura das abas
  Model/History.lua        histórico entre sessões (opcional)
  Ingest/LineCache.lua     anéis de lineID/texto para deduplicação
  Ingest/Debug.lua         /cb debug (linhas direto no store, sem recursão)
  Ingest/Events.lua        filtro observador
  Ingest/AddMessageHook.lua  hook de AddMessage + regras de deduplicação
  Ingest/Recovery.lua      recuperação de mensagens secretas depois do combate
  Ingest/TestMessages.lua  /cb test
  UI/NativeChat.lua        esconder/restaurar chat nativo
  UI/MainFrame.lua         frame principal, mover/redimensionar
  UI/EditBox.lua           reaproveitamento da ChatFrame1EditBox
  UI/Hyperlinks.lua        clique (SetItemRef) e tooltip
  UI/Templates.xml         templates vazios (um pool por tipo de linha)
  UI/Rows/Common.lua       registro de tipos de linha, fontes, medição, cores
  UI/Rows/*.lua            Bubble, PlainLine, Emote, BossBanner, DateSeparator
  UI/Tabs.lua              barra de abas, selos de não lidas
  UI/CombatLog.lua         aba Registro de combate (janela original da Blizzard)
  UI/SideBar.lua           barra lateral com os botões originais (Social, Canais/voz, menu)
  UI/FallbackList.lua      lista simples se o cliente não tiver ScrollBox
  UI/MessageList.lua       ScrollBox + DataProvider
  UI/Fade.lua              esmaecer quando inativo
  Core/Themes.lua          temas (cores e formas)
  UI/Options.lua           opções dentro de Opções > AddOns (janela própria só sem a API de Settings)
  Media/                   texturas 9-slice: balões (Bubble, BubbleTailLeft/Right, BubbleDashed),
                           Pill, Tab, Window/WindowOutline (janela) e Outline (caixa de digitação)
  tests/                   busted (fora do pacote)
```

Arquivos além da estrutura inicial: `Core/Slash.lua` (mantém o Init curto), `Model/Timeline.lua`, `Model/TabState.lua`, `Model/History.lua` (regras puras, testáveis), `Ingest/LineCache.lua`, `Ingest/Recovery.lua`, `Ingest/Debug.lua`, `Ingest/TestMessages.lua`, `UI/Rows/Common.lua`, `UI/Templates.xml`, `UI/FallbackList.lua`, `UI/Fade.lua` e `UI/Options.lua`.

Para renomear o addon: pasta, nome do `.toc`, `## SavedVariables`, `ns.PREFIX`/`ns.DB_NAME` em `Core/Init.lua` e os aliases de slash em `Core/Slash.lua`.

## Capturas sugeridas

Para a página do addon (CurseForge, Wago), com `/cb test` numa cidade:

1. **Visão geral** em Geral: balões de guilda agrupados, minha mensagem à direita, sussurro roxo, NPC em pergaminho, emote laranja e linhas de sistema.
2. **Abas com selos:** em Geral, com Sussurros destacada em roxo e contadores em Guilda e Canais.
3. **Aba Sussurros** sozinha: conversa recebida e enviada, estilo mensageiro.
4. **Faixa de chefe e aviso de raide** (Onyxia e "Todos fora do fogo!").
5. **Mensagem protegida:** o balão tracejado durante uma luta de chefe numa masmorra e, ao lado, o mesmo balão já recuperado depois do combate.
6. **Tooltip de item** com o mouse sobre um link num balão.
7. **Opções** em Opções > AddOns > Chat Bubbles (`/cb config`).
8. **Caixa de digitação** em uso, com o prefixo do canal ("Guilda:").

## Créditos

Ideias do WhisperMessenger (licença MIT), sem código copiado: recuperação de mensagens protegidas por `lineID` com `C_ChatInfo` depois do combate, abrir a tooltip de item direto em combate e referenciar as texturas com a extensão `.png`.

Ideia do EllesmereUI (sem código copiado): usar o `InlineHyperlinkFrameTemplate` da Blizzard nas áreas de link, para que o clique (inclusive o botão direito no nome, que abre o menu de jogador) seja tratado pelo código seguro da Blizzard no WoW Forever.

A fonte **Lato** (`Media/Fonts/Lato-Regular.ttf`), © 2010 Łukasz Dziedzic, é distribuída junto sob a SIL Open Font License 1.1; o texto da licença está em `Media/Fonts/OFL.txt` e o aviso em `THIRD_PARTY_NOTICES`. Ela cobre o alfabeto latino (incluindo os acentos do português); nomes em outros alfabetos podem não aparecer, e nesse caso basta desligar "Fonte moderna" nas opções.
