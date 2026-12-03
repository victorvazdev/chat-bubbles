# Página do CurseForge

Textos para o projeto no CurseForge, seguindo as [regras de moderação](https://support.curseforge.com/support/solutions/articles/9000197279-moderation-policies):

- nome em inglês e funcional, sem o nome do jogo nem número de versão;
- resumo de uma frase, sem copiar a descrição;
- descrição em inglês que diz o que o addon faz;
- link do Discord no fim da descrição, sem links de download;
- avatar de 400x400 em PNG: [`assets/curseforge-avatar.png`](../assets/curseforge-avatar.png) (gerado por `tools/make_media.py`). Se o envio do PNG falhar (aconteceu no projeto Vanguarda da Luz), converta para JPG: `sips -s format jpeg assets/curseforge-avatar.png --out assets/curseforge-avatar.jpg`;
- changelog em cada arquivo enviado;
- nada de marcas de terceiros no nome do addon ou dos temas (o tema inspirado no EllesmereUI se chama "Minimal" e a descrição não cita o EllesmereUI).

Ao criar o projeto, escolha o editor em **Markdown** e cole a descrição abaixo.

## Nome

```
Messenger Chat
```

## Resumo

```
Replaces the chat window with messenger-style bubbles, class-colored names, custom tabs, themes and history between sessions.
```

## Descrição

```markdown
**Messenger Chat** redraws the chat of WoW Forever and Retail as a messenger-style conversation: each message is a bubble with the sender's name in class color, a channel tag and the time, and your own messages sit on the right. Blizzard's chat keeps running hidden underneath, so every message, command and link still works, and `/mc native` brings the original chat back at any time.

> The interface follows the game language: English, Brazilian Portuguese, German, Spanish (Spain and Mexico), French, Italian, Korean, Russian and Chinese (Simplified and Traditional).

![Messages arriving in Messenger Chat](https://media.forgecdn.net/attachments/2313/606/video-gif.gif)

## Features

### Messages
- **Bubbles** with the sender's name in class color, a tag with the channel or chat type ("Guild", "2. Trade", "Whisper"...) and the time in the corner.
- **Your messages on the right**, the others on the left. Consecutive messages from the same person in the same channel are grouped, with the name only on the first one.
- **Day separators** ("Today", "Yesterday" or the date).
- **Links work as in Blizzard's chat:** items, spells, quests and achievements show their tooltip on mouseover and open on click.
- **Web links** (http://, https://, www.) become clickable: a click opens a box with the address selected, ready to copy with Ctrl+C (the game can't open a browser).
- **Right-click a player's name** to open Blizzard's player menu (Invite, Whisper, Ignore, Report...). Left-click to whisper.
- **Right-click a bubble** for one menu with everything: invite the player to your group (or ask to join theirs, as Blizzard's player menu would), create or open the tab for that channel or conversation, copy the message, or delete it for you (it leaves the chat and the saved history; nobody else is affected).
- **System messages, loot and addon messages** show as plain lines in their original colors, without a bubble.
- **Emotes** are centered, **NPC speech** uses parchment-colored bubbles and **boss emotes** show as a full-width banner.
- **Protected messages in combat:** in instances and boss fights the game hides some message contents from addons. Those messages show in a dashed bubble marked "in combat" and turn into regular bubbles when combat ends.
- **Smooth new messages**: each new message fades in softly and the list glides down to it instead of jumping. It can be turned off in the options.
- Korean and Cyrillic text use the game's own fonts automatically, letter by letter.

### Tabs
- **General** shows everything. The **Combat Log** tab shows Blizzard's own combat log, with its filter bar, inside the chat window.
- **One tab per whisper conversation:** the first whisper with someone, received or sent, opens a tab with only that conversation (Battle.net friends included), highlighted while it has unread messages. It can be turned off in the options.
- **Local**, **Guild**, **Party/Raid**, **Whispers** (all whispers together), **Channels** and **Log** tabs can be turned on in the options. By default, their messages show only in their tab and leave General (one option, shared with created and personalized tabs, shows them in both). Tabs with no messages stay hidden until the first one arrives.
- **Unread counters** on each tab. New whispers also highlight their tab. A counter clears only when its tab is opened.
- **Tabs that don't fit** go to a menu at the end of the bar, which opens upward with each tab's name and unread count; the button shows the total unread of the tabs inside.
- **Create your own tabs:** right-click the tag of a bubble to create a tab with only that channel (for example only Trade). On a whisper, the tab is the **conversation with that person**, received and sent (Battle.net friends by BattleTag). Right-click a created tab to remove it. Left-click a tag to start typing on that channel (`/p`, `/g`, `/1`...).
- **Personalized tabs:** the **Personalized tabs** page (Options > AddOns > Messenger Chat) builds a tab that joins several sources: give it a name and tick chat types (Say, Guild, Party, Whisper, NPC...) and channels (Trade, General, LookingForGroup...). Right-click the tab and choose Edit tab to change it later.

![Battle.net conversation tab, with a long message wrapped in the bubble and an unread counter on another conversation](https://media.forgecdn.net/attachments/2313/522/captura-de-tela-2026-12-01-ais-15-46-42-png.png)

![Unread whisper opened in its own conversation tab](https://media.forgecdn.net/attachments/2313/524/captura-de-tela-2026-12-01-ais-15-47-30-png.png)

### Window
- Movable and resizable, with the chat input box at the bottom. It is Blizzard's own box, so every command, macro and `/cast` keeps working.
- **Side bar** with Blizzard's chat buttons: Social (friends and Quick Join, with the online count), channels and voice, and the chat menu (emotes, languages). It can be turned off.
- **Themes**, chosen with a preview: **Modern** (bubbles lightly tinted with the channel color, rounded corners, transparent background like Blizzard's chat) and **Minimal** (dark glass bubbles, square corners, teal accent). In both, a stripe on the side of each bubble shows the channel color.
- Optional **fade when idle**, and an optional **return to General** after some minutes without using the chat (5 by default).

### History
- The latest messages are kept between sessions, so the chat is not empty after a reload or a new login. Battle.net whispers are kept too and reconnect to the friend when the Battle.net list loads.
- Protected messages are never saved. History can be turned off in the options.

### Options
Settings > AddOns > Messenger Chat (or `/mc config`): theme, font size, background opacity, maximum bubble width, side bar, minimap button, smooth new messages, which tabs to show and whether their messages leave General, fade when idle, return to General when idle, messages kept in memory and history between sessions.

## Commands
| Command | What it does |
| --- | --- |
| `/mc config` | Opens the options |
| `/mc native` | Switches between Messenger Chat and Blizzard's original chat |
| `/mc reset` | Resets the window position and size |
| `/mc test` | Adds sample messages one by one to preview the look (`/mc test fast`: all at once; they are not sent to anyone) |
| `/mc version` | Shows the addon and client version |
| `/mc stats` | Shows messages and unread counts per tab |
| `/mc debug` | Logs how messages are received, for bug reports |

`/messengerchat` works too.

## Privacy and network
- The addon never accesses the internet and sends nothing to other players.
- History between sessions is saved locally, as plain text, in the addon's SavedVariables. Turn it off in the options if you don't want chat saved to disk.

## License
Open source under the **MIT License**: free to use, modify and share, keeping the copyright notice. The license file ships with the addon.

## Credits
- Font **Lato** by Łukasz Dziedzic, under the SIL Open Font License 1.1 (license included with the addon).

## Feedback
Found a bug or have a suggestion? Tell us on Discord. For chat issues, `/mc debug` output and a screenshot help a lot.

---

**Discord:** https://discord.gg/swbUGj2XZs

```

## Changelog da versão 1.5.0

```markdown
- Now also works on World of Warcraft Retail (12.1.x). The same file serves WoW Forever and Retail.
```

## Changelog da versão 1.4.0

```markdown
- Personalized tabs: a new **Personalized tabs** page in the options builds tabs that join several chat types (Say, Guild, Party, Whisper, NPC...) and channels (Trade, General...). Each tab can be edited or deleted from the list, or edited from its right-click menu.
- Right-click a bubble for one menu with everything: invite the player to your group or ask to join theirs (Battle.net friends playing included), create or open the tab for that channel or conversation, copy the message, or delete it for you (it also leaves the saved history).
- The options "messages of an enabled tab show only in it" and "messages of a created filter show only in its tab" are now a single option, which also covers personalized tabs. If you had turned either one off, it starts off.
- "Filter" is now called "tab" everywhere in the addon.
- Fixed: the right-click menu of an NPC bubble showed "MONSTER_SAY" as its title.
```

## Changelog da versão 1.3.0

```markdown
- Web links (http://, https://, www.) in chat are now clickable: hovering shows a hint, and a click opens a box with the address selected, ready to copy with Ctrl+C (Cmd+C on Mac). Item and player links are unchanged.
- `/mc test` now includes a message with a web link.
```

## Changelog da versão 1.2.0

```markdown
- Tabs that don't fit in the bar with their full name now go to a menu at the end of the bar. The button shows the total unread of the tabs inside (highlighted for new whispers), and the menu opens upward with each tab's name and unread count. The open tab always stays in the bar.
```

## Changelog da versão 1.1.1

```markdown
- `/mc test` now adds the sample messages one by one, with the real time, so you can watch (or record) them arriving; `/mc test fast` adds them all at once.
- The sample now includes two Battle.net conversations: a long one with a wrapped message, and one with an unread whisper.
- Sample messages are in English, and the legacy announcement line was removed (Forever does not announce legacies in chat).
```

## Changelog da versão 1.1.0

```markdown
- New option (off by default): go back to the General tab after some minutes without using the chat (5 by default, 1 to 30).
- New option (on by default): messages of an enabled tab (Local, Guild, Party/Raid, Whispers, Channels, Log) show only in that tab and leave General. Turn it off to see them in both.
- Fixed: whispers sent or received during combat in instances now show in the conversation's filter tab once combat ends (Battle.net whispers included).
- Unread counters (fixed tabs, created filters and whisper conversations) are kept when you send a message or scroll the General tab; each one clears when its tab is opened.
```

## Changelog da versão 1.0.0

```markdown
First public release.

- Messenger-style chat: bubbles with class-colored names, channel tags and time; your messages on the right; grouped consecutive messages; day separators.
- Links, tooltips and Blizzard's player menu on right-click.
- Plain lines for system, loot and addon messages; centered emotes; NPC bubbles; boss emote banner.
- Protected combat messages shown in a dashed bubble and restored after combat.
- Tabs: General, Combat Log (Blizzard's combat log inside the window), one tab per whisper conversation, and optional Local, Guild, Party/Raid, Whispers, Channels and Log, with unread counters.
- Custom filter tabs for a single channel or a single whisper conversation (right-click a bubble's tag).
- Side bar with Blizzard's Social, channels/voice and chat menu buttons.
- Minimap button that opens the options (drag it around the minimap; can be hidden).
- Themes Modern and Minimal, chosen with a preview.
- History between sessions, including Battle.net whispers.
- Options in Settings > AddOns.
- Interface in 11 languages; Korean and Cyrillic text use the game's fonts.
```

## Envio do arquivo

- **Arquivo:** `dist/MessengerChat-<versão>.zip` (`tools/package.sh`; o `tools/install.sh` também gera). O zip tem só a pasta `MessengerChat/` na raiz e não leva os testes.
- **Versão do jogo:** Forever (1.60.1) e Retail (12.1.x), o mesmo zip serve os dois (o `.toc` lista os dois números de interface). Marque os dois. Não marque Classic.
- **Retail novo:** quando sair um patch, confira o número com `/dump select(4, GetBuildInfo())` no Retail e acrescente na linha `## Interface:` do `.toc`.
- **Tipo:** Beta enquanto o teste real de mensagem protegida (masmorra ou chefe) não estiver confirmado no jogo; depois, Release.
- **Rejeição:** não apague o projeto nem o arquivo para enviar de novo; corrija e responda à moderação.
- **Versão nova:** suba a versão em `MessengerChat.toc` (`## Version`) e em `ns.VERSION` (`Core/Init.lua`), e escreva o changelog dela aqui antes de enviar.

## Imagens

Título e descrição de cada print da galeria, na ordem sugerida. Envie em JPG ou PNG (não WebP). Para as imagens de exemplo, `/mc test` preenche o chat.

1. **Messenger-style chat**: Bubbles with class-colored names, channel tags and time. Your messages sit on the right, and system and loot messages stay as plain lines.
2. **Minimal theme**: The same chat with the Minimal theme: dark panel, square corners and a teal accent.
3. **Tabs and unread counters**: General and Combat Log tabs plus one tab per whisper conversation, with unread counters and the highlighted conversation tab.
4. **Custom tabs**: Right-click a bubble's tag to create a tab with only that channel or that whisper conversation.
5. **Protected messages in combat**: In boss fights, protected messages show in a dashed bubble and turn into regular bubbles after combat.
6. **Combat Log tab**: Blizzard's combat log, with its filter bar, inside the chat window.
7. **Side bar**: Blizzard's Social, channels and voice, and chat menu buttons, next to the window.
8. **Options**: Settings > AddOns > Messenger Chat: theme with preview, font, opacity, smooth new messages, tabs, fade when idle and history.
