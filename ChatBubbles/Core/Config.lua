-- Core/Config.lua
-- Padrões das SavedVariables, mapeamento evento -> aba e cores.
-- Lua pura: nada aqui toca em frames, para poder ser testado com busted.

local _, ns = ...
local Config = {}
ns.Config = Config

------------------------------------------------------------------------
-- Padrões de ChatBubblesDB
------------------------------------------------------------------------
Config.DB_VERSION = 1

Config.defaults = {
    version = 1,
    hideNative = true,        -- false = chat nativo visível (/cb native)
    frame = {
        point = "BOTTOMLEFT",
        relativePoint = "BOTTOMLEFT",
        x = 64,   -- deixa espaço para a barra lateral à esquerda
        y = 60,
        width = 520,   -- cabem as abas sem apertar
        height = 320,
        scale = 1,
    },
    activeTab = "GERAL",
    historyLimit = 2000,      -- mensagens mantidas em memória
    persistHistory = true,    -- guardar as últimas N mensagens entre sessões
    persistCount = 200,
    -- Abas fixas ligadas (Geral sempre aparece). Os filtros vêm desligados
    -- (cada conversa de sussurro ganha a própria aba, ver autoWhisperTabs);
    -- o Registro de combate vem ligado.
    tabsEnabled = {
        COMBATE = true, LOCAL = false, GUILDA = false, GRUPO = false,
        SUSSURROS = false, CANAIS = false, LOG = false,
    },
    -- Filtros criados pelo botão direito na etiqueta do canal:
    -- { key, chatType, channel? }
    customTabs = {},
    autoWhisperTabs = true,   -- sussurro novo cria a aba daquela conversa
    sideBar = true,           -- barra lateral com Social, Canais/voz e menu do chat
    fadeWhenIdle = false,
    fadeAlpha = 0.35,
    fadeDelay = 15,           -- segundos sem interação
    appearance = {
        bgAlpha = 0.25,       -- mesma transparência padrão do chat da Blizzard
        fontSize = 15,
        modernFont = true,    -- Lato (Media/Fonts); desligado = fonte do jogo
        bubbleWidth = 0.78,   -- largura máxima do balão (fração da lista)
    },
    theme = "CHATBUBBLES",    -- Core/Themes.lua
    debug = false,
    -- styleVersion fica fora dos padrões: ausente = SavedVariables antigas
}

-- Ajustes de quem já tinha SavedVariables de versões anteriores. Só mexe
-- em valores que ainda estão no padrão antigo (não sobrescreve escolhas).
function Config.Migrate(db)
    local v = db.styleVersion or 1
    if v < 2 then
        -- visual novo: fonte maior e fundo um pouco mais opaco
        if db.appearance.fontSize == 13 then db.appearance.fontSize = 15 end
        if db.appearance.bgAlpha == 0.9 then db.appearance.bgAlpha = 0.92 end
    end
    if v < 3 then
        -- fundo no padrão do chat da Blizzard (preto, 25%)
        local a = db.appearance.bgAlpha
        if a == 0.9 or a == 0.92 then db.appearance.bgAlpha = 0.25 end
    end
    if v < 4 then
        -- janela padrão mais larga (só se ainda estiver na largura antiga)
        if db.frame and db.frame.width == 520 then db.frame.width = 600 end
    end
    if v < 5 then
        -- meio-termo entre 520 e 600
        if db.frame and db.frame.width == 600 then db.frame.width = 560 end
    end
    if v < 6 then
        -- histórico entre sessões passou a vir ligado
        if db.persistHistory == false then db.persistHistory = true end
    end
    if v < 7 then
        -- largura padrão de volta a 520
        if db.frame and (db.frame.width == 560 or db.frame.width == 600) then db.frame.width = 520 end
    end
    if v < 8 then
        -- tema "EllesmereUI" passou a se chamar "Minimal"
        if db.theme == "ELLESMEREUI" then db.theme = "MINIMAL" end
    end
    if v < 9 then
        -- Sussurros passou a vir desligado (as conversas ganham abas próprias)
        if db.tabsEnabled and db.tabsEnabled.SUSSURROS == true then db.tabsEnabled.SUSSURROS = false end
    end
    if v < 10 then
        -- Minimal ficou mais transparente (como os espaços vazios da barra de ações)
        if db.theme == "MINIMAL" and db.appearance and db.appearance.bgAlpha == 0.65 then
            db.appearance.bgAlpha = 0.45
        end
    end
    db.styleVersion = 10
    return db
end

Config.FRAME_MIN_WIDTH = 300
Config.FRAME_MIN_HEIGHT = 180
Config.FRAME_MAX_WIDTH = 1400
Config.FRAME_MAX_HEIGHT = 1000

-- Copia recursivamente os padrões que faltam em db (não sobrescreve o que existe).
-- Tabelas do padrão são copiadas, nunca compartilhadas com o db.
function Config.ApplyDefaults(db, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(db[key]) ~= "table" then db[key] = {} end
            Config.ApplyDefaults(db[key], value)
        elseif db[key] == nil then
            db[key] = value
        end
    end
    return db
end

------------------------------------------------------------------------
-- Opções ajustáveis na janela de opções (/cb config). `path` é o caminho
-- em ChatBubblesDB. Sliders têm min/max/step; caixas de seleção só o tipo.
-- `apply` diz o que precisa ser refeito quando a opção muda.
------------------------------------------------------------------------
Config.OPTIONS = {
    { key = "theme", path = { "theme" }, kind = "choice",
      choices = { "CHATBUBBLES", "MINIMAL" }, apply = "theme" },
    { key = "fontSize", path = { "appearance", "fontSize" }, kind = "slider",
      min = 11, max = 20, step = 1, apply = "fonts" },
    { key = "modernFont", path = { "appearance", "modernFont" }, kind = "check", apply = "fonts" },
    { key = "bgAlpha", path = { "appearance", "bgAlpha" }, kind = "slider",
      min = 0, max = 1, step = 0.01, apply = "background", percent = true },
    { key = "bubbleWidth", path = { "appearance", "bubbleWidth" }, kind = "slider",
      min = 0.6, max = 0.9, step = 0.02, apply = "list", percent = true },
    { key = "sideBar", path = { "sideBar" }, kind = "check", apply = "sidebar" },
    { key = "fadeWhenIdle", path = { "fadeWhenIdle" }, kind = "check", apply = "fade" },
    { key = "fadeAlpha", path = { "fadeAlpha" }, kind = "slider",
      min = 0.1, max = 0.8, step = 0.05, apply = "fade", percent = true },
    { key = "fadeDelay", path = { "fadeDelay" }, kind = "slider",
      min = 5, max = 60, step = 5, apply = "fade", suffix = "s" },
    { key = "tab_COMBATE", path = { "tabsEnabled", "COMBATE" }, kind = "check", apply = "tabs" },
    { key = "tab_LOCAL", path = { "tabsEnabled", "LOCAL" }, kind = "check", apply = "tabs" },
    { key = "tab_GUILDA", path = { "tabsEnabled", "GUILDA" }, kind = "check", apply = "tabs" },
    { key = "tab_GRUPO", path = { "tabsEnabled", "GRUPO" }, kind = "check", apply = "tabs" },
    { key = "tab_SUSSURROS", path = { "tabsEnabled", "SUSSURROS" }, kind = "check", apply = "tabs" },
    { key = "autoWhisperTabs", path = { "autoWhisperTabs" }, kind = "check", apply = "none" },
    { key = "tab_CANAIS", path = { "tabsEnabled", "CANAIS" }, kind = "check", apply = "tabs" },
    { key = "tab_LOG", path = { "tabsEnabled", "LOG" }, kind = "check", apply = "tabs" },
    { key = "historyLimit", path = { "historyLimit" }, kind = "slider",
      min = 500, max = 5000, step = 250, apply = "history" },
    { key = "persistHistory", path = { "persistHistory" }, kind = "check", apply = "none" },
    { key = "persistCount", path = { "persistCount" }, kind = "slider",
      min = 50, max = 500, step = 50, apply = "none" },
}

function Config.Option(key)
    for _, opt in ipairs(Config.OPTIONS) do
        if opt.key == key then return opt end
    end
    return nil
end

-- Valor válido para a opção: tipo certo, dentro dos limites, no passo.
function Config.Clamp(opt, value)
    if opt.kind == "check" then return value == true end
    if opt.kind == "choice" then
        for _, c in ipairs(opt.choices) do
            if c == value then return value end
        end
        return opt.choices[1]
    end
    value = tonumber(value) or opt.min
    if value < opt.min then value = opt.min end
    if value > opt.max then value = opt.max end
    local steps = math.floor((value - opt.min) / opt.step + 0.5)
    value = opt.min + steps * opt.step
    -- evita 0.30000000000000004 nos valores fracionados
    return math.floor(value * 1000 + 0.5) / 1000
end

function Config.GetOption(db, opt)
    local node = db
    for i = 1, #opt.path - 1 do node = node[opt.path[i]] end
    return node[opt.path[#opt.path]]
end

function Config.SetOption(db, opt, value)
    local node = db
    for i = 1, #opt.path - 1 do node = node[opt.path[i]] end
    value = Config.Clamp(opt, value)
    node[opt.path[#opt.path]] = value
    return value
end

-- Corrige valores fora dos limites (SavedVariables editadas à mão, versões antigas).
function Config.Sanitize(db)
    for _, opt in ipairs(Config.OPTIONS) do
        Config.SetOption(db, opt, Config.GetOption(db, opt))
    end
    return db
end

------------------------------------------------------------------------
-- Abas (a ordem desta lista é a ordem na barra)
------------------------------------------------------------------------
-- COMBATE não é filtro: mostra o registro de combate da Blizzard
-- (UI/CombatLog.lua) e nunca recebe mensagens da nossa lista.
Config.TABS = { "GERAL", "COMBATE", "LOCAL", "GUILDA", "GRUPO", "SUSSURROS", "CANAIS", "LOG" }

-- Mapeamento evento -> aba. GERAL mostra tudo e não aparece aqui.
-- Para mudar onde algo aparece, edite só esta tabela.
Config.EVENT_TAB = {
    -- Local
    CHAT_MSG_SAY = "LOCAL",
    CHAT_MSG_YELL = "LOCAL",
    CHAT_MSG_EMOTE = "LOCAL",
    CHAT_MSG_TEXT_EMOTE = "LOCAL",
    CHAT_MSG_MONSTER_SAY = "LOCAL",
    CHAT_MSG_MONSTER_YELL = "LOCAL",
    CHAT_MSG_MONSTER_EMOTE = "LOCAL",
    CHAT_MSG_MONSTER_WHISPER = "LOCAL",   -- sussurro de NPC vai para Local
    CHAT_MSG_RAID_BOSS_EMOTE = "LOCAL",
    CHAT_MSG_RAID_BOSS_WHISPER = "LOCAL",

    -- Guilda
    CHAT_MSG_GUILD = "GUILDA",
    CHAT_MSG_OFFICER = "GUILDA",

    -- Grupo/Raide
    CHAT_MSG_PARTY = "GRUPO",
    CHAT_MSG_PARTY_LEADER = "GRUPO",
    CHAT_MSG_RAID = "GRUPO",
    CHAT_MSG_RAID_LEADER = "GRUPO",
    CHAT_MSG_RAID_WARNING = "GRUPO",
    CHAT_MSG_INSTANCE_CHAT = "GRUPO",
    CHAT_MSG_INSTANCE_CHAT_LEADER = "GRUPO",

    -- Sussurros (jogadores e Battle.net, enviados e recebidos)
    CHAT_MSG_WHISPER = "SUSSURROS",
    CHAT_MSG_WHISPER_INFORM = "SUSSURROS",
    CHAT_MSG_BN_WHISPER = "SUSSURROS",
    CHAT_MSG_BN_WHISPER_INFORM = "SUSSURROS",

    -- Canais numerados
    CHAT_MSG_CHANNEL = "CANAIS",

    -- Log
    CHAT_MSG_SYSTEM = "LOG",
    CHAT_MSG_LOOT = "LOG",
    CHAT_MSG_MONEY = "LOG",
    CHAT_MSG_CURRENCY = "LOG",
    CHAT_MSG_COMBAT_XP_GAIN = "LOG",
    CHAT_MSG_COMBAT_FACTION_CHANGE = "LOG",
    CHAT_MSG_SKILL = "LOG",
    CHAT_MSG_ACHIEVEMENT = "LOG",
    CHAT_MSG_GUILD_ACHIEVEMENT = "LOG",
    CHAT_MSG_TRADESKILLS = "LOG",
    CHAT_MSG_OPENING = "LOG",
}

-- Linhas vindas do hook de AddMessage (print de addons, etc.) vão para cá.
Config.ADDMESSAGE_TAB = "LOG"

-- Aba de um evento; nil = só aparece em GERAL.
function Config.TabForEvent(event)
    return Config.EVENT_TAB[event]
end

-- A mensagem aparece na aba? GERAL aceita tudo.
function Config.EventInTab(event, tab)
    if tab == "GERAL" then return true end
    return Config.EVENT_TAB[event] == tab
end

------------------------------------------------------------------------
-- Tipo de linha por evento. Só os eventos listados aqui são "estruturados":
-- o filtro observador guarda os argumentos deles e a linha vira balão,
-- emote ou faixa de chefe. Qualquer outro evento (sistema, saque...) e
-- AddMessage sem evento (print de addons) viram linha simples.
------------------------------------------------------------------------
Config.KIND = {
    BUBBLE = "BUBBLE",
    EMOTE = "EMOTE",
    BOSS = "BOSS",
    PLAIN = "PLAIN",
    SECRET = "SECRET",
}

local K = Config.KIND
Config.EVENT_KIND = {
    CHAT_MSG_SAY = K.BUBBLE,
    CHAT_MSG_YELL = K.BUBBLE,
    CHAT_MSG_GUILD = K.BUBBLE,
    CHAT_MSG_OFFICER = K.BUBBLE,
    CHAT_MSG_PARTY = K.BUBBLE,
    CHAT_MSG_PARTY_LEADER = K.BUBBLE,
    CHAT_MSG_RAID = K.BUBBLE,
    CHAT_MSG_RAID_LEADER = K.BUBBLE,
    CHAT_MSG_RAID_WARNING = K.BUBBLE,
    CHAT_MSG_INSTANCE_CHAT = K.BUBBLE,
    CHAT_MSG_INSTANCE_CHAT_LEADER = K.BUBBLE,
    CHAT_MSG_WHISPER = K.BUBBLE,
    CHAT_MSG_WHISPER_INFORM = K.BUBBLE,
    CHAT_MSG_BN_WHISPER = K.BUBBLE,
    CHAT_MSG_BN_WHISPER_INFORM = K.BUBBLE,
    CHAT_MSG_CHANNEL = K.BUBBLE,
    CHAT_MSG_MONSTER_SAY = K.BUBBLE,
    CHAT_MSG_MONSTER_YELL = K.BUBBLE,
    CHAT_MSG_MONSTER_WHISPER = K.BUBBLE,
    CHAT_MSG_RAID_BOSS_WHISPER = K.BUBBLE,
    CHAT_MSG_EMOTE = K.EMOTE,
    CHAT_MSG_TEXT_EMOTE = K.EMOTE,
    CHAT_MSG_MONSTER_EMOTE = K.EMOTE,
    CHAT_MSG_RAID_BOSS_EMOTE = K.BOSS,
}

-- Eventos de NPC (cor fixa, etiqueta "NPC", nunca cor de classe).
Config.NPC_EVENTS = {
    CHAT_MSG_MONSTER_SAY = true,
    CHAT_MSG_MONSTER_YELL = true,
    CHAT_MSG_MONSTER_WHISPER = true,
    CHAT_MSG_MONSTER_EMOTE = true,
    CHAT_MSG_RAID_BOSS_EMOTE = true,
    CHAT_MSG_RAID_BOSS_WHISPER = true,
}

-- Eventos em que o remetente é o próprio jogador e arg2 é o destinatário.
Config.OUTGOING_EVENTS = {
    CHAT_MSG_WHISPER_INFORM = true,
    CHAT_MSG_BN_WHISPER_INFORM = true,
}

function Config.KindForEvent(event)
    return Config.EVENT_KIND[event]
end

function Config.IsStructured(event)
    return Config.EVENT_KIND[event] ~= nil
end

Config.GROUP_WINDOW = 120        -- segundos para agrupar balões seguidos
Config.LINE_CACHE_SIZE = 512     -- lineIDs lembrados para deduplicação
Config.TEXT_DEDUP_WINDOW = 0.5   -- segundos (linhas sem lineID em janelas diferentes)

------------------------------------------------------------------------
-- Cores da interface (r, g, b, a de 0 a 1)
------------------------------------------------------------------------
-- Paleta inspirada no modo escuro do app do Claude: cinzas quentes,
-- texto creme e laranja-argila (#D97757) como destaque.
Config.COLORS = {
    -- Fundo da janela como o do chat da Blizzard: preto translúcido (a
    -- opacidade vem de appearance.bgAlpha, padrão 25%), borda quase invisível.
    frameBg = { 0, 0, 0 },
    frameBorder = { 1, 1, 1, 0.08 },
    editBg = { 0, 0, 0, 0.45 },
    editBorder = { 0.290, 0.290, 0.271, 1 },      -- #4A4A45
    editBorderFocus = { 1, 1, 1, 0.85 },          -- branco ao digitar
    accent = { 0.851, 0.467, 0.341, 1 },          -- #D97757
    muted = { 0.604, 0.596, 0.573, 1 },           -- #9A9892

    -- Balões
    bubbleOther = { 0.188, 0.188, 0.180, 0.98 },  -- #30302E
    bubbleSelf = { 0.141, 0.141, 0.133, 0.98 },   -- #242422 (um pouco mais escuro que os outros)
    bubbleWhisper = { 0.26, 0.20, 0.29, 0.98 },   -- sussurro recebido
    bubbleNPC = { 0.26, 0.22, 0.16, 0.98 },       -- pergaminho
    bubbleSecret = { 0.165, 0.165, 0.157, 0.90 },
    bubbleText = { 0.980, 0.976, 0.961, 1 },      -- #FAF9F5
    npcName = { 1.00, 0.82, 0.45, 1 },
    time = { 0.604, 0.596, 0.573, 1 },
    emote = { 0.92, 0.58, 0.40, 1 },
    bossBg = { 0.40, 0.12, 0.10, 0.92 },
    bossText = { 1.00, 0.86, 0.45, 1 },
    dateBg = { 0.188, 0.188, 0.180, 0.95 },
    dateText = { 0.761, 0.753, 0.714, 1 },        -- #C2C0B6

    -- Abas
    tabIdleBg = false,                            -- false: aba inativa sem fundo
    tabActiveBg = { 0.188, 0.188, 0.180, 1 },     -- mesma cor dos balões
    tabHoverBg = { 1, 1, 1, 0.05 },
    tabActiveText = { 0.980, 0.976, 0.961, 1 },
    tabIdleText = { 0.604, 0.596, 0.573, 1 },
    tabHighlightBg = { 0.40, 0.30, 0.48, 0.35 },
    tabHighlightText = { 0.88, 0.78, 0.96, 1 },
    tabUnderline = false,                         -- false: sem sublinhado na aba ativa
    badgeBg = { 0.851, 0.467, 0.341, 1 },         -- argila
}
-- Estas são as cores do tema "Chat Bubbles"; Core/Themes.lua troca os
-- valores desta mesma tabela ao mudar de tema (quem guardou a referência
-- vê as cores novas).

------------------------------------------------------------------------
-- Medidas das linhas (unidades de UI)
------------------------------------------------------------------------
Config.LAYOUT = {
    listPadLeft = 6, listPadRight = 6, listPadTop = 4, listPadBottom = 4,
    bubbleMaxRatio = 0.78,   -- largura máxima do balão em relação à lista
    padX = 12, padY = 7,     -- espaço interno do balão
    nameGap = 2,             -- entre o cabeçalho (nome) e o texto
    gap = 8,                 -- entre balões
    gapGrouped = 2,          -- entre balões agrupados
    timeGap = 8,             -- espaço reservado à esquerda do horário
    pillPadX = 5, pillHeight = 14,
    sliceMargin = 10,        -- raio do Bubble.png
    pillSliceMargin = 7,     -- raio do Pill.png
    -- deslocamento do tamanho de fonte em relação a appearance.fontSize
    fontName = -1, fontLabel = -3, fontTime = -3, fontPlain = -1,
    fontYell = 2, fontBoss = 1, fontDate = -2,
}
