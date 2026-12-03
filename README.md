# Messenger Chat

**Messenger Chat** redraws the chat of **World of Warcraft Forever** and **Retail** as a messenger-style conversation: each message is a bubble with the sender's name in class color, a channel tag and the time, and your own messages sit on the right. Blizzard's chat keeps running hidden underneath, so every message, command and link still works, and `/mc native` brings the original chat back at any time.

> The interface follows the game language: English, Brazilian Portuguese, German, Spanish (Spain and Mexico), French, Italian, Korean, Russian and Chinese (Simplified and Traditional).

## Features

### Messages
- **Bubbles** with the sender's name in class color, a tag with the channel or chat type ("Guild", "2. Trade", "Whisper"...) and the time in the corner.
- **Your messages on the right**, the others on the left. Consecutive messages from the same person in the same channel are grouped, with the name only on the first one.
- **Day separators** ("Today", "Yesterday" or the date).
- **Links work as in Blizzard's chat:** items, spells, quests, achievements and legacies show their tooltip on mouseover and open on click. Links get a subtle dark background, dark link colors are lightened so they stay readable, and a link is never split in the middle of a line.
- **Web links** (http://, https://, www.) become clickable: a click opens a box with the address selected, ready to copy with Ctrl+C (the game can't open a browser).
- **Right-click a player's name** to open Blizzard's player menu (Invite, Whisper, Ignore, Report...). Left-click to whisper.
- **Right-click a bubble** for one menu with everything: invite the player to your group (or ask to join theirs, as Blizzard's player menu would), create or open the tab for that channel or conversation, copy the message, or delete it for you (it leaves the chat and the saved history; nobody else is affected).
- **System messages, loot and addon messages** show as plain lines in their original colors, without a bubble.
- **Emotes** are centered, **NPC speech** uses parchment-colored bubbles (NPC yells count as yells) and **boss emotes** show as a full-width banner.
- **Protected messages in combat:** in instances and boss fights the game hides some message contents from addons. Those messages show in a dashed bubble marked "in combat" and turn into regular bubbles when combat ends.
- **Smooth new messages:** each new message fades in softly and the list glides down to it instead of jumping. It can be turned off in the options.
- Korean and Cyrillic text use the game's own fonts automatically, letter by letter (Chinese depends on the fonts installed with the client).

### Tabs
- **General** shows everything. The **Combat Log** tab shows Blizzard's own combat log, with its filter bar, inside the chat window.
- **One tab per whisper conversation:** the first whisper with someone, received or sent, opens a tab with only that conversation (Battle.net friends included), highlighted while it has unread messages. Sending a whisper takes you to its tab. It can be turned off in the options.
- **Whisper sound from other conversations:** the game stays silent for 5 minutes after a whisper; Messenger Chat still plays the whisper sound when someone else whispers you during a conversation. It can be turned off.
- **Local**, **Guild**, **Party/Raid**, **Whispers** (all whispers together), **Channels** and **Log** tabs can be turned on in the options. By default, their messages show only in their tab and leave General (one option, shared with created and personalized tabs, shows them in both). Tabs with no messages stay hidden until the first one arrives.
- **Unread counters** on each tab. New whispers also highlight their tab. A counter clears only when its tab is opened.
- **Tabs that don't fit** go to a menu at the end of the bar, which opens upward with each tab's name and unread count; the button shows the total unread of the tabs inside.
- **Create your own tabs:** right-click the tag of a bubble to create a tab with only that channel (for example only Trade). On a whisper, the tab is the **conversation with that person**, received and sent (Battle.net friends by BattleTag). By default, messages of a created tab show only in it and come back to General when the tab is removed (the same option as for the fixed tabs). Right-click a created tab to remove it.
- **Personalized tabs:** the **Personalized tabs** page (Options > AddOns > Messenger Chat) builds a tab that joins several sources: give it a name and tick chat types (Say, Guild, Party, Whisper, NPC...) and channels (Trade, General, LookingForGroup...). Right-click the tab and choose Edit tab to change it later.
- **Type where you are reading:** left-click a tag to start typing on that channel (`/p`, `/g`, `/1`...), and opening the input box on a created tab already targets that channel or conversation. A target you pick yourself (Whisper in the friends list, a reply) is always kept.

### Window
- Movable and resizable, with the chat input box at the bottom. It is Blizzard's own box, so every command, macro and `/cast` keeps working.
- **Side bar** with Blizzard's chat buttons: Social (friends and Quick Join, with the online count), channels and voice, and the chat menu (emotes, languages). It can be turned off.
- **Themes**, chosen with a preview: **Modern** (bubbles lightly tinted with the channel color, rounded corners, transparent background like Blizzard's chat) and **Minimal** (dark glass bubbles, square corners, teal accent). In both, a stripe on the side of each bubble shows the channel color.
- **Minimap button:** click to open the options, drag to move it around the minimap, right-click to hide it.
- Optional **fade when idle**, and an optional **return to General** after some minutes without using the chat (5 by default).

### History
- The latest messages are kept between sessions, so the chat is not empty after a reload or a new login. Battle.net whispers are kept too and reconnect to the friend when the Battle.net list loads.
- Protected messages are never saved. History can be turned off in the options.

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

## Options

Settings > AddOns > Messenger Chat (or `/mc config`). Every change applies immediately.

| Option | Default | Range |
|---|---|---|
| Theme | Modern | Modern, Minimal |
| Font size | 15 | 11–20 |
| Background opacity | 25% (like Blizzard's chat) | 0–100% |
| Maximum bubble width | 78% of the list | 60–90% |
| Side bar | on | |
| Minimap button | on | |
| Smooth new messages | on | |
| Tabs (Options > Tabs) | Combat Log on; Local, Guild, Party/Raid, Whispers, Channels and Log off | |
| Messages of an enabled, created or personalized tab show only in that tab | on | |
| A new whisper opens a tab for the conversation | on | |
| Whisper sound from other conversations | on | |
| Fade when idle | off | |
| Faded opacity | 35% | 10–80% |
| Fade after | 15 s | 5–60 s |
| Go back to General when idle | off | |
| Go back after | 5 min | 1–30 min |
| Messages kept in memory | 2000 | 500–5000 |
| Keep history between sessions | on | |
| Messages kept between sessions | 200 | 50–500 |

## Privacy and network

- The addon never accesses the internet and sends nothing to other players.
- History between sessions is saved locally, as plain text, in the addon's SavedVariables. Turn it off in the options if you don't want chat saved to disk.

## Known limitations

- Battle.net friend alerts keep Blizzard's look.
- The client has no italic font, so emotes are highlighted only by color and centering.
- Chinese fonts do not ship with the Forever client (nor with Western Retail clients), so Chinese text shows as squares (the native chat does the same).

## Development

The addon lives in `MessengerChat/`. Requirements: LuaJIT and [busted](https://lunarmodules.github.io/busted/) (`luarocks --local`).

```bash
tools/check.sh      # Lua 5.1 syntax check and every busted test
tools/install.sh    # builds dist/MessengerChat-<version>.zip and installs it in the game
```

`tools/install.sh` reads the AddOns folder from `CB_ADDONS_DIR` or `tools/.addons-dir` (one line, outside git). After installing, `/reload` in game is enough, unless the `.toc` changed or a file was added: then close and reopen the client.

### How it works

- **Hidden native chat:** Blizzard's chat frames are reparented to a hidden frame instead of being hidden or replaced, so their events and `AddMessage` keep running and no Blizzard function is touched. `/mc native` gives them back without `/reload`. The input box, side bar buttons and combat log are Blizzard's own frames, borrowed and returned.
- **Ingestion:** a `hooksecurefunc` on each chat window's `AddMessage` is the single source of messages, so only what Blizzard would show becomes a bubble. An observer filter, kept last in `ChatFrameUtil.AddMessageEventFilter`, stores the event arguments after other addons' filters, without running them twice. Lines that reach several windows are deduplicated by `lineID` or text.
- **Secret values:** in combat and instances, every field goes through `issecretvalue` before being read. Secret messages are drawn as they came, in a dashed bubble, and are recovered after combat with `C_ChatInfo` by `lineID`.
- **Rendering:** a virtualized `WowScrollBoxList` with one frame pool per row type (bubble, plain line, emote, boss banner, date) and heights measured once per width. Themes define colors and 9-slice texture shapes in `Core/Themes.lua`; switching themes repaints without `/reload`.

### Structure

```
tools/                     check.sh, install.sh, package.sh, make_media.py
docs/                      CurseForge page texts and mockups
MessengerChat/
  MessengerChat.toc
  Core/                    Init (namespace, events, lifecycle), Compat, Config (defaults, options,
                           migrations), Themes, Locale, Slash
  Locales/                 deDE, esES, esMX, frFR, itIT, koKR, ruRU, zhCN, zhTW
  Model/                   Message, MessageStore, Timeline, TabState, History (pure Lua, tested)
  Ingest/                  LineCache, Events (observer filter), AddMessageHook, Recovery, Debug, TestMessages
  UI/                      NativeChat, MainFrame, EditBox, Hyperlinks, Tabs, SideBar, CombatLog,
                           MessageList, FallbackList, Fade, Options, MinimapButton, Templates.xml
  UI/Rows/                 Common (fonts, measuring, colors, themed textures) and one file per row type
  Media/                   textures (generated by tools/make_media.py), logo, Lato font, theme previews
  tests/                   busted specs (not packaged)
```

## License

Messenger Chat is released under the [MIT License](LICENSE): you may use, modify and redistribute it, keeping the copyright notice. A copy of the license ships inside the addon folder (`MessengerChat/LICENSE`).

## Credits

The **Lato** font (`Media/Fonts/Lato-Regular.ttf`), © 2010 Łukasz Dziedzic, is distributed with the addon under the SIL Open Font License 1.1; the license text is in `Media/Fonts/OFL.txt` and the notice in `THIRD_PARTY_NOTICES`.

## Feedback

Found a bug or have a suggestion? Tell us on [Discord](https://discord.gg/swbUGj2XZs). For chat issues, `/mc debug` output and a screenshot help a lot.
