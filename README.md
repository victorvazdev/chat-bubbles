# Messenger Chat

Addon for **World of Warcraft Forever** (`## Interface: 16001`) that replaces the look of the native chat with a messenger-style chat: messages in bubbles, names in class color, the time in the corner and tabs that filter a single list.

The native chat keeps running underneath, invisible. The input box is Blizzard's own, so `/cast`, `/target`, macros and every slash command keep working.

## Installation

1. Download the `MessengerChat-<version>.zip` package.
2. Extract it into the WoW Forever addons folder, so that you end up with `Interface/AddOns/MessengerChat/MessengerChat.toc`:
   - Windows: `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\`
   - macOS: `/Applications/World of Warcraft/_forever_/Interface/AddOns/`
3. In game, enable **Messenger Chat** in the addon list.

Other addons that also redraw the chat (for example EllesmereUIChat, Prat, Chatter) may compete for the same frames. If something looks wrong, disable them to compare.

### Development

`tools/install.sh` builds the package (`tools/package.sh`, without `tests/`) and replaces the folder in the game. The AddOns folder comes from `CB_ADDONS_DIR` or from `tools/.addons-dir` (one line, outside git):

```bash
tools/install.sh
```

Then just `/reload` in game. If the `.toc` changed or there is a new file, close and reopen the game: the `.toc` is only read when the client starts.

## Commands

| Command | What it does |
|---|---|
| `/mc` | Help |
| `/mc config` | Opens the options in the native panel (Options > AddOns > Messenger Chat) |
| `/mc native` | Switches between the native chat and Messenger Chat, without `/reload` |
| `/mc reset` | Resets position and size |
| `/mc test` | Injects sample messages of every kind (including NPC, boss emote and a simulated secret value). They only go into the addon's list |
| `/mc debug` | Turns ingestion logging in the Log tab on/off (window, event, lineID, kind, tab, drops) |
| `/mc stats` | Messages and unread counts per tab; whether the observer filter is last |
| `/mc version` | Version, client build, Forever detection and whether `issecretvalue` exists |

`/messengerchat` works the same as `/mc`.

## Options

| Option | Default | Range |
|---|---|---|
| Theme | Moderno | Moderno, Minimal |
| Font size | 15 | 11–20 |
| Background opacity | 25% (like Blizzard's chat) | 0–100% |
| Maximum bubble width | 78% of the list | 60–90% |
| Side bar | on | |
| Minimap button | on | Click opens the options, right-click hides it, drag moves it around the minimap |
| Smooth new messages | on | New messages fade in and the list scrolls to them with an animation |
| Whisper sound from other conversations | on | Plays the whisper sound when someone else whispers during a conversation (the game stays silent for 5 min after a whisper) |
| Tabs (Options > Tabs) | Combat Log on; Local, Guild, Party/Raid, Whispers, Channels and Log off | |
| A new whisper opens a tab for the conversation | on | |
| Messages of a created filter show only in its tab (hidden from General; they come back when the filter is removed) | on | |
| Fade when idle | off | |
| Faded opacity | 35% | 10–80% |
| Fade after | 15 s | 5–60 s |
| Messages kept in memory | 2000 | 500–5000 |
| Keep history between sessions | on | |
| Messages kept between sessions | 200 | 50–500 |

Every change applies immediately and is stored in `MessengerChatDB`. Out-of-range values (hand-edited SavedVariables) are fixed on load.

- **Fade when idle:** with no interaction, the frame goes to the chosen opacity. It returns to 100% with the mouse over it, while the input box is in use or when a new message arrives. It uses its own `OnUpdate`, not `UIFrameFadeIn/Out` (which spread taint).
- **History between sessions:** on by default and saved as text in the SavedVariables file (it can be turned off in the options). Secret messages and `/mc debug` and `/mc test` lines are not stored. Battle.net whispers are stored with the BattleTag and the readable name (the original name is a code that is only valid in its session); in the next session they come back with the readable name and are relinked to the friend once the Battle.net list loads. Restored messages do not count as unread.

## Languages

Every WoW language: English (US and UK), Portuguese (Brazil), German, Spanish (Spain and Mexico), French, Italian, Korean, Russian and Chinese (Simplified and Traditional). The language follows the client. Messages with Latin letters only use Lato. Messages with Korean, Chinese or Cyrillic use a font family built only from the game's own fonts (one file per alphabet, picked letter by letter), so they show correctly even with the client in another language. Lato never goes into a font family: that crashed the Forever client. The input box keeps Blizzard's font. With the client in Russian, Korean or Chinese, even Latin letters use the game font. Chinese fonts do not ship with the Forever client, so Chinese text shows as squares (the native chat does the same).

## Themes

On the main page of Options > AddOns > Messenger Chat, under Theme, with a preview of each theme (images in `Media/Themes/`). The switch applies immediately; picking a theme sets the background opacity to the one it suggests (you can adjust it afterwards).

| Theme | Look |
|---|---|
| **Moderno** (default) | Warm grays with a clay orange accent, well rounded corners, flat bubbles lightly tinted with the channel color and a side stripe in the channel color, tab-shaped tabs floating above the window, black background at 25% like Blizzard's chat |
| **Minimal** | Near-black panel with a hint of petrol blue (45%, like the empty action bar slots), thin black border, square corners, dark glass bubbles (translucent, thin light outline) with a side stripe in the channel color and subtle corners, teal accent (#0CD29F) and tabs inside the panel with an underline on the active one |

Themes live in `Core/Themes.lua` (colors, the shape of each texture and the bubble style); a new theme is one more entry in that table.

## Side bar

To the left of the window sit the buttons from the side of Blizzard's chat: **Social** (online friends and quick join, with the counter), **Channels and voice** (deafen/mute show up in a voice channel), **text-to-speech** (if the client has it) and, at the bottom, the **chat menu** (emotes, languages, commands). They are the original buttons reparented, so everything works as in the native chat. It can be turned off in `/mc config` (Appearance > Side bar); with `/mc native` they go back to their original place.

## Other chat addons

Addons that also replace the chat (such as **EllesmereUI Chat**) do not get along with Messenger Chat: both draw the chat and it shows up twice. With EllesmereUI Chat loaded, Messenger Chat shows a notice once at login. To keep only Messenger Chat, disable the "EllesmereUI Chat" addon in the AddOns list (the rest of EllesmereUI keeps working) or hide its chat in the EllesmereUI options; to keep only EllesmereUI, use `/mc native`.

The side bar keeps Blizzard's buttons visible and clickable even if another chat addon tries to blank them (EllesmereUI Chat makes them transparent and unclickable); when they leave the bar they go back to the state they were in.

## Tabs

- **Combat Log**, next to General: shows Blizzard's own combat log window (with its filter bar) inside the chat. It does not go through the bubble list; the original frames are borrowed while the tab is open and go back when you leave it or with `/mc native`.

| Tab | Shows |
|---|---|
| General | Everything |
| Local | Say, yell, emotes, NPC speech and emotes (including NPC whispers) |
| Guild | Guild and officer |
| Party/Raid | Party, leader, raid, raid warning, instance |
| Whispers | Player and Battle.net whispers, sent and received |
| Channels | Numbered channels (General, Trade, Looking for Group, custom) |
| Log | System, loot, money, XP, reputation, achievements, addon `print` |

- Tabs are filters over the same list. The event → tab mapping lives only in `Config.EVENT_TAB` (`Core/Config.lua`).
- Each fixed tab can be turned on and off in Options > AddOns > Messenger Chat > Tabs. By default only the Combat Log is on.
- **Whisper conversations:** the first whisper exchanged with someone (received or sent) creates a tab with only that conversation, without switching the current tab; a received message already counts as unread and the tab is highlighted. It can be turned off in Options > Tabs.
- **Single channel filter:** right-clicking a bubble's tag (e.g. "2. Trade", "Guild") opens a menu to create a tab with only that channel (or message type). On whispers, the filter is the **conversation** with that person (received and sent); on Battle.net, by BattleTag. Left-clicking the tag opens the chat box on that channel ("Party" → `/p`, "1. General" → `/1`, a whisper → `/w name`); an existing filter is opened from the right-click menu. Right-clicking the filter's tab removes it. Filters are saved.
- **Right-clicking a player's name** opens Blizzard's player menu (Invite, Whisper, Ignore, Report...).
- Each tab shows an unread badge, except the active one and General; your own messages do not count. A new whisper also highlights its tab in purple.
- The counters on every tab are cleared when you scroll the General tab (mouse wheel or bar) or send a message.
- Filter tabs with no messages stay hidden and show up with the first message; General and the selected tab always show.
- New messages fade in, and the list scrolls to them with an animation (can be turned off: Appearance > Smooth new messages).
- Scrolling: if you were at the end, the new tab opens at the end; otherwise it returns to where it was left.
- The active tab is saved. Dragging a tab or the header moves the frame; the grip in the bottom right corner resizes it.

## Rows

| Row | When |
|---|---|
| Bubble | Player or NPC speech. Name in class color and clickable (left: whisper; right: player menu), channel tag in the chat type color, time in the corner, side stripe in the channel color. Consecutive messages from the same sender and channel, less than 2 min apart, stick together and the name shows only on the first bubble |
| My messages | On the right, without a name (only the tag; on whispers, "Whisper to Someone") |
| Received whisper | Bubble in the whisper color |
| NPC | Parchment tone, fixed name color, "NPC" tag |
| Yell and raid warning | Larger text, in the normal bubble text color |
| Secret value | Neutral dashed bubble with a lock and "in combat", with the line as it came (see below) |
| Plain line | System, loot, achievements, addon `print`: smaller text in its original color, no background |
| Emote | `/e`, text and NPC emotes: centered, orange (the client has no italic font by default) |
| Boss banner | `CHAT_MSG_RAID_BOSS_EMOTE`, across the full width |
| Date | "Today", "Yesterday" or the date, when the day changes |

Item, spell, quest, achievement and player links are clickable and show their tooltip on hover. In combat, clicking an item or spell opens the pinned tooltip directly.

## How it works

### Hidden native chat

The frames (`ChatFrameN`, `ChatFrameNTab`, `ChatFrameNButtonFrame`, `GeneralDockManager`, menu/channel/voice buttons, `QuickJoinToastButton`) are **reparented to a hidden frame**:

- `Hide()` was ruled out because Blizzard calls `Show()` on these frames in many places (dock, tabs, temporary windows). It would need a hook on `Show` that hides again, causing a back-and-forth.
- Alpha 0 alone would leave the frames receiving clicks (invisible links) and fighting the tab fade.
- With a hidden parent, `IsShown()` stays `true` for Blizzard's code, nothing is drawn, and events and `AddMessage` keep working. No Blizzard function is replaced.
- Restoring means giving back the original parent (`/mc native`), without `/reload`.
- Windows created later (temporary whisper, "New Window") are hidden through hooks on `FCF_OpenTemporaryWindow`, `FCF_OpenNewWindow` and `FCF_DockFrame`.

### Input box

`ChatFrame1EditBox` is reparented to the frame's footer, and its border textures get alpha 0, with our own background behind it. Hooks on the box's own `SetPoint`/`SetParent` put it back in the footer if Blizzard repositions it. On enable, `ChatFrame1` is selected in the dock so Enter opens this box. In the "IM" chat style Blizzard hides the box when it loses focus; in that case a "Press Enter to type" hint shows instead.

### Ingestion: observer filter + AddMessage hook

Validated on client 16001: the `AddMessage` hook receives `(self, text, r, g, b, chatTypeID, accessID, typeID, event, eventArgs, formatter)`. `eventArgs` carries the event arguments, but from **before** the third-party filters (`ChatFrameUtil.AddMessageEventFilter`); only the formatted text reflects the filters.

- **Observer filter** (`Ingest/Events.lua`): registered on every event that becomes a bubble, emote or banner (`Config.EVENT_KIND`), always **last** in the filter queue. It receives the arguments already modified by the other filters, stores them by `lineID` and changes nothing. If another filter drops the message, it is not even called. A hook on `AddMessageEventFilter` moves it back to the end when another addon adds a filter later.
- **AddMessage hook** (`Ingest/AddMessageHook.lua`), with `hooksecurefunc`, on every chat window except the combat log. It is the single source: only what Blizzard would actually show becomes a message.
- Third-party filters run **only once**, by Blizzard. Running them again would make filters with side effects (antispam that drops repeats, sounds, counters) act twice.
- There is no registration of our own for `CHAT_MSG_*`, so there are no two sources to deduplicate.

**Deduplication across windows** (the same line goes through the `AddMessage` of every window that shows it):

| Case | Rule |
|---|---|
| Readable `lineID` (`eventArgs[11]`) | Only the first window counts |
| No `lineID`, readable text (addon `print`) | Drops the same text coming from **another** window within 0.5 s; repeats in the same window are kept |
| No `lineID`, secret text | Only the main window (`DEFAULT_CHAT_FRAME`) |

Edge cases:

- A type or channel removed from every native window does not show, just like in the native chat.
- If the observer does not have the arguments (e.g. an addon added a filter through a path without the hook), the bubble uses the `eventArgs` from before the filters (shown as "unfiltered args" in `/mc debug`).
- System, loot, XP messages etc. use Blizzard's formatted text (already filtered).

### Secret values

In combat, instances and boss encounters, text, sender and other fields may arrive as secret values, which addons cannot read, compare or concatenate.

- Every field goes through `issecretvalue` (`Compat.IsSecret`) before any `type()`, comparison or `string.*`. The tests use a fake `issecretvalue` with values that raise an error if they are read.
- Secret text or name: neutral dashed bubble, with the formatted line as it came (`FontString:SetText` with the value), without a separate name, grouping or class color. If `SetText` fails, a fallback text shows; if measuring fails, the bubble uses 3 fixed lines.
- **Recovery after combat** (`Ingest/Recovery.lua`): secret messages with a readable `lineID` wait in a queue (up to 200). Out of combat, once per second, `C_ChatInfo.GetChatLineText` / `GetChatLineSenderName` / `GetChatLineSenderGUID` are queried; once the values are readable again, the message becomes a regular bubble. While the API still returns secrets (restriction active), the attempt does not count; empty answers count up to 40. The recovered text is the original, from before third-party filters, and numbered channels lose their number.
- Drawing and measuring each row run in `pcall`: a problematic item becomes an empty row instead of breaking the list.

### Rendering

- Virtualized list with `ScrollBox` (`WowScrollBoxList`) + `DataProvider` + `MinimalScrollBar`. One frame pool per row type (empty templates in `UI/Templates.xml`; the content is built in Lua on first use). Without `ScrollBox` in the client, it falls back to a plain text list (`UI/FallbackList.lua`).
- `Model/Timeline.lua` turns the tab's messages into items: a date separator when the day changes and the grouping mark, computed within the tab.
- Each item's height is measured once per width, with a hidden FontString, and cached. On resize or font change, the list is rebuilt.
- Bubbles, window, tabs and input box use the addon's own 9-slice textures in `Media/` (generated by `tools/make_media.py`), tinted with `SetVertexColor`. Each bubble shape has layers for the fill, the channel stripe and, depending on the theme, outline, sheen and shadow.

### Combat and performance

- No addon frame is protected, nor are the native chat's; still, touching a protected frame in combat goes through the `Compat.RunOutOfCombat` queue, run on `PLAYER_REGEN_ENABLED`.
- Per message: normalization and a few table inserts. Text is only measured when the ScrollBox asks for the height.
- In-memory history is bounded (default 2000), trimmed every 100 extra messages so the list is rebuilt in one go.
- Bounded queues and caches: `LineCache` (512 lineIDs), recovery (200 messages), class colors (2000 GUIDs).

## Known limitations

- Battle.net friend alerts (`ChatAlertFrame`) keep Blizzard's look.
- No italic font in the client: emotes are highlighted only by color and centering.
- Unread counts and history only exist from login onward, unless history between sessions is on.
- The real secret value case (instance/boss encounter) can only be checked in game; `/mc test` simulates the drawing.

## Tests

The pure modules (Config, Themes, Message, MessageStore, Timeline, TabState, History, LineCache, ingestion, recovery, fade) are tested with [busted](https://lunarmodules.github.io/busted/), with minimal WoW API stubs. `tools/check.sh` checks the syntax with LuaJIT, looks for constructs Lua 5.1 does not accept and runs the tests:

```bash
tools/check.sh
```

## Structure

```
README.md
tools/                     check.sh, install.sh, package.sh, make_media.py
docs/                      CurseForge page texts and mockups
MessengerChat/
  MessengerChat.toc
  Core/Init.lua            namespace, events, SavedVariables, lifecycle
  Core/Compat.lua          client, issecretvalue, API Resolve(), combat queue
  Core/Config.lua          defaults, options, event->tab mapping, colors, sizes
  Core/Locale.lua          en-US and pt-BR (base for the translations)
  Locales/                 deDE, esES, esMX, frFR, itIT, koKR, ruRU, zhCN, zhTW (enGB uses en-US)
  Core/Themes.lua          themes (colors, shapes, bubble style)
  Core/Slash.lua           /mc
  Model/Message.lua        normalization, grouping, name link, recovery
  Model/MessageStore.lua   single list, per-tab indexes, limit, unread
  Model/Timeline.lua       list items: dates, grouping
  Model/TabState.lua       per-tab scrolling, badges, tab widths, filters
  Model/History.lua        history between sessions
  Ingest/LineCache.lua     lineID/text rings for deduplication
  Ingest/Debug.lua         /mc debug (lines straight into the store, no recursion)
  Ingest/Events.lua        observer filter
  Ingest/AddMessageHook.lua  AddMessage hook + deduplication rules
  Ingest/Recovery.lua      recovery of secret messages after combat
  Ingest/TestMessages.lua  /mc test
  UI/NativeChat.lua        hide/restore the native chat
  UI/MainFrame.lua         main frame, move/resize
  UI/EditBox.lua           reuse of ChatFrame1EditBox
  UI/Hyperlinks.lua        click (SetItemRef), tooltip and context menus
  UI/Templates.xml         empty templates (one pool per row type)
  UI/Rows/Common.lua       row type registry, fonts, measuring, colors, themed textures
  UI/Rows/*.lua            Bubble, PlainLine, Emote, BossBanner, DateSeparator
  UI/Tabs.lua              tab bar, unread badges, user filters
  UI/CombatLog.lua         Combat Log tab (Blizzard's original window)
  UI/SideBar.lua           side bar with the original buttons (Social, Channels/voice, menu)
  UI/FallbackList.lua      plain list if the client has no ScrollBox
  UI/MessageList.lua       ScrollBox + DataProvider
  UI/Fade.lua              fade when idle
  UI/Options.lua           options pages in Options > AddOns, built with Blizzard's settings list (main page, Tabs, Behavior)
  UI/MinimapButton.lua     minimap button (opens the options, draggable around the edge)
  Media/                   9-slice textures (bubbles, stripes, outlines, window, tabs...), logo,
                           Lato font and theme previews
  tests/                   busted (not packaged)
```

To rename the addon: folder, `.toc` name, `## SavedVariables`, `ns.PREFIX`/`ns.DB_NAME` in `Core/Init.lua` and the slash aliases in `Core/Slash.lua`.

## Suggested screenshots

For the addon page (CurseForge, Wago), with `/mc test` in a city:

1. **Overview** in General: grouped guild bubbles, my message on the right, a whisper, an NPC in parchment, an orange emote and system lines.
2. **Tabs with badges:** in General, with a whisper conversation tab highlighted and counters on other tabs.
3. **Whisper conversation tab** on its own: received and sent messages, messenger style.
4. **Boss banner and raid warning** (Onyxia and "Everyone out of the fire!").
5. **Protected message:** the dashed bubble during a boss fight in a dungeon and, next to it, the same bubble already recovered after combat.
6. **Item tooltip** with the mouse over a link in a bubble.
7. **Options** in Options > AddOns > Messenger Chat (`/mc config`): a main page (theme, appearance, chat buttons) and the Tabs and Behavior (fade, history) subpages, all with Blizzard's own controls.
8. **Input box** in use, with the channel prefix ("Guild:").

## License

Messenger Chat is released under the [MIT License](LICENSE): you may use, modify and redistribute it, keeping the copyright notice. A copy of the license ships inside the addon folder (`MessengerChat/LICENSE`). The Lato font keeps its own license (see below).

## Credits

The **Lato** font (`Media/Fonts/Lato-Regular.ttf`), © 2010 Łukasz Dziedzic, is distributed with the addon under the SIL Open Font License 1.1; the license text is in `Media/Fonts/OFL.txt` and the notice in `THIRD_PARTY_NOTICES`. It covers the Latin alphabet (including accents); text in other alphabets uses the game's own fonts.
