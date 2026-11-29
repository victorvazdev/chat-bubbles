-- Core/Locale.lua
-- Simple L table. en-US and pt-BR live here; the other WoW languages
-- (deDE, esES, esMX, frFR, itIT, koKR, ruRU, zhCN, zhTW) live in Locales/,
-- loaded right after by the .toc. enGB uses en-US.
-- Lookup order: game language -> en-US -> the key itself (a forgotten
-- text shows on screen instead of raising an error).

local _, ns = ...

local strings = {
    enUS = {
        TITLE = "Chat Bubbles",
        TYPE_HINT = "Press Enter to type",
        SECRET_PLACEHOLDER = "[protected message: shown after combat]",
        NATIVE_SHOWN = "Native chat restored. Type /cb native to go back.",
        NATIVE_HIDDEN = "Native chat hidden.",
        NATIVE_QUEUED = "In combat: the change will apply when combat ends.",
        RESET_DONE = "Position and size reset.",
        NOT_YET = "This command arrives in a later phase.",
        HELP_HEADER = "Commands:",
        HELP_NATIVE = "/cb native - toggle the native chat",
        HELP_RESET = "/cb reset - reset position and size",
        HELP_TEST = "/cb test - inject sample messages",
        HELP_DEBUG = "/cb debug - log received events",
        HELP_VERSION = "/cb version - client and addon info",
        HELP_STATS = "/cb stats - messages and unread per tab",
        LABEL_SAY = "Say", LABEL_YELL = "Yell",
        LABEL_GUILD = "Guild", LABEL_OFFICER = "Officer",
        LABEL_PARTY = "Party", LABEL_PARTY_LEADER = "Party leader",
        LABEL_RAID = "Raid", LABEL_RAID_LEADER = "Raid leader",
        LABEL_RAID_WARNING = "Raid warning",
        LABEL_INSTANCE_CHAT = "Instance", LABEL_INSTANCE_CHAT_LEADER = "Instance leader",
        LABEL_WHISPER = "Whisper", LABEL_WHISPER_INFORM = "Whisper",
        LABEL_BN_WHISPER = "Battle.net", LABEL_BN_WHISPER_INFORM = "Battle.net",
        LABEL_NPC = "NPC",
        TO_PREFIX = "to",
        IN_COMBAT = "in combat",
        TODAY = "Today", YESTERDAY = "Yesterday", DATE_FMT = "%m/%d/%Y",
        SCROLLBOX_MISSING = "ScrollBox not available in this client: using the simple list.",
        TAB_GERAL = "All",
        SECTION_TABS = "Tabs",
        OPT_tab_COMBATE = "Combat Log tab", OPT_tab_LOCAL = "Local filter (say, yell, emotes, NPCs)",
        OPT_tab_GUILDA = "Guild filter", OPT_tab_GRUPO = "Party/Raid filter",
        OPT_tab_SUSSURROS = "Whispers filter", OPT_autoWhisperTabs = "New whisper opens a tab for that conversation", OPT_tab_CANAIS = "Channels filter (General, Trade...)",
        OPT_tab_LOG = "Log filter (system, loot, addons)",
        MENU_ADD_FILTER = "Create filter: %s", MENU_REMOVE_FILTER = "Remove filter",
        MENU_OPEN_FILTER = "Open filter: %s",
        FILTER_ADDED = "Filter \"%s\" created.", FILTER_REMOVED = "Filter \"%s\" removed.",
        NOTICE_ELLESMERE = "EllesmereUI Chat is also active: both chats will show. To keep only Chat Bubbles, disable the \"EllesmereUI Chat\" addon in the AddOns list (the rest of EllesmereUI keeps working) or hide its chat in EllesmereUI options. To keep only EllesmereUI, type /cb native.", TAB_COMBATE = "Combat Log", TAB_LOCAL = "Local", TAB_GUILDA = "Guild",
        TAB_GRUPO = "Party/Raid", TAB_SUSSURROS = "Whispers", TAB_CANAIS = "Channels",
        TAB_LOG = "Log",
        DEBUG_ON = "Debug on: ingestion details go to the Log tab. /cb debug again to turn off.",
        DEBUG_OFF = "Debug off.",
        TEST_DONE = "Sample messages injected (%d). They are not real chat lines.",
        HELP_CONFIG = "/cb config - options window",
        OPTIONS_TITLE = "Chat Bubbles - Options",
        OPTIONS_OPEN = "Open options",
        OPTIONS_DESC = "Messenger-style chat. Also opens with /cb config.",
        SECTION_LOOK = "Appearance", SECTION_FADE = "Inactivity", SECTION_HISTORY = "History",
        SECTION_CHAT = "Chat", SECTION_TAB_BAR = "Tabs in the bar", PAGE_BEHAVIOR = "Behavior", SECTION_FILTERS = "Created filters", OPT_exclusiveFilters = "Messages of a created filter show only in its tab (hidden from General)",
        OPT_fontSize = "Font size", OPT_theme = "Theme",
        THEME_CHATBUBBLES = "Modern", THEME_MINIMAL = "Minimal", OPT_sideBar = "Side bar (Social, channels, chat menu)", OPT_bgAlpha = "Background opacity",
        OPT_bubbleWidth = "Max bubble width", OPT_fadeWhenIdle = "Fade when idle",
        OPT_fadeAlpha = "Opacity when faded", OPT_fadeDelay = "Fade after",
        OPT_historyLimit = "Messages kept in memory",
        OPT_persistHistory = "Keep history between sessions (saved to disk in plain text)",
        OPT_persistCount = "Messages kept between sessions",
        BTN_NATIVE = "Toggle native chat", BTN_RESET = "Reset position", BTN_DEFAULTS = "Restore defaults",
    },
    ptBR = {
        TITLE = "Chat Bubbles",
        TYPE_HINT = "Pressione Enter para digitar",
        SECRET_PLACEHOLDER = "[mensagem protegida: exibida após o combate]",
        NATIVE_SHOWN = "Chat nativo restaurado. Digite /cb native para voltar.",
        NATIVE_HIDDEN = "Chat nativo escondido.",
        NATIVE_QUEUED = "Em combate: a mudança será aplicada ao sair do combate.",
        RESET_DONE = "Posição e tamanho redefinidos.",
        NOT_YET = "Este comando chega numa fase seguinte.",
        HELP_HEADER = "Comandos:",
        HELP_NATIVE = "/cb native - alterna o chat nativo",
        HELP_RESET = "/cb reset - redefine posição e tamanho",
        HELP_TEST = "/cb test - injeta mensagens de exemplo",
        HELP_DEBUG = "/cb debug - registra os eventos recebidos",
        HELP_VERSION = "/cb version - informações do cliente e do addon",
        HELP_STATS = "/cb stats - mensagens e não lidas por aba",
        LABEL_SAY = "Dizer", LABEL_YELL = "Grito",
        LABEL_GUILD = "Guilda", LABEL_OFFICER = "Oficial",
        LABEL_PARTY = "Grupo", LABEL_PARTY_LEADER = "Líder do grupo",
        LABEL_RAID = "Raide", LABEL_RAID_LEADER = "Líder da raide",
        LABEL_RAID_WARNING = "Aviso de raide",
        LABEL_INSTANCE_CHAT = "Instância", LABEL_INSTANCE_CHAT_LEADER = "Líder da instância",
        LABEL_WHISPER = "Sussurro", LABEL_WHISPER_INFORM = "Sussurro",
        LABEL_BN_WHISPER = "Battle.net", LABEL_BN_WHISPER_INFORM = "Battle.net",
        LABEL_NPC = "NPC",
        TO_PREFIX = "para",
        IN_COMBAT = "em combate",
        TODAY = "Hoje", YESTERDAY = "Ontem", DATE_FMT = "%d/%m/%Y",
        SCROLLBOX_MISSING = "ScrollBox indisponível neste cliente: usando a lista simples.",
        TAB_GERAL = "Geral",
        SECTION_TABS = "Abas",
        OPT_tab_COMBATE = "Aba Registro de combate", OPT_tab_LOCAL = "Filtro Local (dizer, gritar, emotes, NPCs)",
        OPT_tab_GUILDA = "Filtro Guilda", OPT_tab_GRUPO = "Filtro Grupo/Raide",
        OPT_tab_SUSSURROS = "Filtro Sussurros", OPT_autoWhisperTabs = "Sussurro novo cria uma aba para a conversa", OPT_tab_CANAIS = "Filtro Canais (Geral, Comércio...)",
        OPT_tab_LOG = "Filtro Log (sistema, saque, addons)",
        MENU_ADD_FILTER = "Criar filtro: %s", MENU_REMOVE_FILTER = "Remover filtro",
        MENU_OPEN_FILTER = "Abrir filtro: %s",
        FILTER_ADDED = "Filtro \"%s\" criado.", FILTER_REMOVED = "Filtro \"%s\" removido.",
        NOTICE_ELLESMERE = "O EllesmereUI Chat também está ativo: os dois chats vão aparecer. Para ficar só com o Chat Bubbles, desative o addon \"EllesmereUI Chat\" na lista de AddOns (o resto do EllesmereUI continua funcionando) ou oculte o chat nas opções do EllesmereUI. Para ficar só com o EllesmereUI, digite /cb native.", TAB_COMBATE = "Registro de combate", TAB_LOCAL = "Local", TAB_GUILDA = "Guilda",
        TAB_GRUPO = "Grupo/Raide", TAB_SUSSURROS = "Sussurros", TAB_CANAIS = "Canais",
        TAB_LOG = "Log",
        DEBUG_ON = "Debug ligado: os detalhes da ingestão vão para a aba Log. /cb debug de novo para desligar.",
        DEBUG_OFF = "Debug desligado.",
        TEST_DONE = "Mensagens de exemplo injetadas (%d). Não são mensagens reais do chat.",
        HELP_CONFIG = "/cb config - janela de opções",
        OPTIONS_TITLE = "Chat Bubbles - Opções",
        OPTIONS_OPEN = "Abrir opções",
        OPTIONS_DESC = "Chat estilo mensageiro. Também abre com /cb config.",
        SECTION_LOOK = "Aparência", SECTION_FADE = "Inatividade", SECTION_HISTORY = "Histórico",
        SECTION_CHAT = "Chat", SECTION_TAB_BAR = "Abas na barra", PAGE_BEHAVIOR = "Comportamento", SECTION_FILTERS = "Filtros criados", OPT_exclusiveFilters = "Mensagens de um filtro criado aparecem só na aba dele (somem da Geral)",
        OPT_fontSize = "Tamanho da fonte", OPT_theme = "Tema",
        THEME_CHATBUBBLES = "Moderno", THEME_MINIMAL = "Minimal", OPT_sideBar = "Barra lateral (Social, canais, menu do chat)", OPT_bgAlpha = "Opacidade do fundo",
        OPT_bubbleWidth = "Largura máxima do balão", OPT_fadeWhenIdle = "Esmaecer quando inativo",
        OPT_fadeAlpha = "Opacidade esmaecido", OPT_fadeDelay = "Esmaecer depois de",
        OPT_historyLimit = "Mensagens mantidas na memória",
        OPT_persistHistory = "Guardar histórico entre sessões (salvo no disco em texto)",
        OPT_persistCount = "Mensagens guardadas entre sessões",
        BTN_NATIVE = "Alternar chat nativo", BTN_RESET = "Redefinir posição", BTN_DEFAULTS = "Restaurar padrões",
    },
}

local function build(locale)
    local base = strings.enUS
    return setmetatable({}, {
        __index = function(_, key)
            -- looked up on demand: the Locales/ files load after this one
            local chosen = strings[locale] or base
            local v = chosen[key]
            if v == nil then v = base[key] end
            if v == nil then v = key end
            return v
        end,
    })
end

ns.LocaleStrings = strings   -- exposed for the tests
ns.BuildLocale = build
ns.L = build(type(GetLocale) == "function" and GetLocale() or "enUS")
