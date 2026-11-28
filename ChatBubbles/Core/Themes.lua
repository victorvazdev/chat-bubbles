-- Core/Themes.lua
-- Temas: cores (Config.COLORS), formas (texturas 9-slice de cada papel) e
-- detalhes de estilo. Lua pura; a parte do jogo só avisa os módulos
-- (THEME_CHANGED) para repintarem.
--
--   CHATBUBBLES  "Moderno", o visual padrão do addon: cinzas quentes, cantos bem
--                arredondados, abas em formato de aba, fundo como o do chat
--                da Blizzard (preto 25%).
--   MINIMAL      inspirado no padrão do EllesmereUI (só as características
--                visuais, nada do código dele): painel quase preto com toque
--                azul-petróleo, bordas pretas finas, cantos
--                retos, destaque verde-água (#0CD29F), abas dentro do painel
--                com sublinhado na ativa.

local _, ns = ...
local Config = ns.Config

local Themes = {}
ns.Themes = Themes

local function copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copy(v) end
    return out
end

-- Papéis das texturas: { arquivo em Media/, margem do 9-slice, tiled? }
local ROUND = {
    window = { "Window", 16 }, windowBorder = { "WindowOutline", 16, true },
    box = { "Bubble", 10 }, boxBorder = { "Outline", 10, true },
    bubble = { "Bubble", 10 }, tailLeft = { "BubbleTailLeft", 10 }, tailRight = { "BubbleTailRight", 10 },
    dashed = { "BubbleDashed", 10, true },
    banner = { "Bubble", 10 },
    tab = { "Tab", 7 },
    pill = { "Pill", 7 },
}

local SQUARE = {
    window = { "Square", 2 }, windowBorder = { "SquareOutline", 2, true },
    box = { "Square", 2 }, boxBorder = { "SquareOutline", 2, true },
    bubble = { "BubbleSm", 5 }, tailLeft = { "BubbleSmTailLeft", 5 }, tailRight = { "BubbleSmTailRight", 5 },
    dashed = { "BubbleSmDashed", 5, true },
    banner = { "Square", 2 },
    tab = { "Square", 2 },
    pill = { "PillSm", 4 },
}

local ACCENT_EUI = { 0.05, 0.82, 0.61, 1 }   -- #0CD29F

Themes.ORDER = { "CHATBUBBLES", "MINIMAL" }

Themes.LIST = {
    CHATBUBBLES = {
        label = "Moderno",
        preview = "Moderno",      -- Media/Themes/Moderno.png
        textures = ROUND,
        bgAlpha = 0.25,           -- opacidade sugerida ao escolher o tema
        panelBehindTabs = false,  -- fundo da janela começa abaixo das abas
        colors = copy(Config.COLORS),
    },
    MINIMAL = {
        label = "Minimal",
        preview = "Minimal",      -- Media/Themes/Minimal.png
        textures = SQUARE,
        bgAlpha = 0.45,           -- como os espaços vazios da barra de ações
        panelBehindTabs = true,   -- abas dentro do painel, como no EllesmereUI no Forever
        colors = {
            frameBg = { 0.03, 0.045, 0.05 },
            frameBorder = { 0, 0, 0, 1 },          -- borda preta fina (1 px)
            editBg = { 0.05, 0.065, 0.08, 0.65 },   -- um pouco transparente
            editBorder = { 0, 0, 0, 1 },
            editBorderFocus = ACCENT_EUI,
            accent = ACCENT_EUI,
            muted = { 0.56, 0.61, 0.63, 1 },

            bubbleOther = { 0.075, 0.098, 0.112, 0.95 },
            bubbleSelf = { 0.035, 0.215, 0.170, 0.95 },   -- verde-água bem escuro
            bubbleWhisper = { 0.20, 0.13, 0.27, 0.95 },
            bubbleNPC = { 0.22, 0.18, 0.11, 0.95 },
            bubbleSecret = { 0.05, 0.065, 0.08, 0.90 },
            bubbleText = { 1, 1, 1, 1 },
            npcName = { 1.00, 0.82, 0.45, 1 },
            time = { 0.60, 0.66, 0.68, 1 },
            emote = { 0.95, 0.60, 0.35, 1 },
            bossBg = { 0.40, 0.10, 0.10, 0.92 },
            bossText = { 1.00, 0.86, 0.45, 1 },
            dateBg = { 0.05, 0.065, 0.08, 0.92 },
            dateText = { 0.75, 0.80, 0.82, 1 },

            tabIdleBg = { 0.03, 0.045, 0.05, 0.44 },
            tabActiveBg = { 0.03, 0.045, 0.05, 0.65 },
            tabHoverBg = { 1, 1, 1, 0.06 },
            tabActiveText = { 1, 1, 1, 1 },
            tabIdleText = { 1, 1, 1, 0.65 },
            tabHighlightBg = { 0.40, 0.25, 0.55, 0.40 },
            tabHighlightText = { 0.88, 0.76, 1, 1 },
            tabUnderline = ACCENT_EUI,
            badgeBg = ACCENT_EUI,
        },
    },
}

function Themes.Get(key)
    return Themes.LIST[key] or Themes.LIST.CHATBUBBLES
end

-- Nome do tema no idioma do jogo (THEME_<chave> no Locale), senão o label.
function Themes.Label(key)
    local L = ns.L
    local k = "THEME_" .. tostring(key)
    if L and L[k] and L[k] ~= k then return L[k] end
    return Themes.Get(key).label
end

-- Troca o tema: copia as cores para Config.COLORS (mesma tabela, para quem
-- guardou a referência) e devolve o tema. Chaves que o tema não define
-- ficam com o valor do tema padrão.
function Themes.Use(key)
    local theme = Themes.Get(key)
    local base = Themes.LIST.CHATBUBBLES.colors
    local C = Config.COLORS
    for k in pairs(C) do C[k] = nil end
    for k, v in pairs(base) do C[k] = copy(v) end
    for k, v in pairs(theme.colors) do C[k] = copy(v) end
    ns.theme = theme
    return theme
end

-- Textura de um papel no tema atual: arquivo, margem, tiled.
function Themes.Texture(role)
    local theme = ns.theme or Themes.LIST.CHATBUBBLES
    local t = theme.textures[role] or ROUND[role]
    return t[1], t[2], t[3] == true
end

------------------------------------------------------------------------
-- No jogo
------------------------------------------------------------------------
if ns.On then
    -- Antes de qualquer frame ser criado (MainFrame também ouve DB_READY,
    -- mas é carregado depois no .toc).
    ns.On("DB_READY", function(db)
        Themes.Use(db.theme)
    end)

    -- Opção mudou: aplica o tema, sugere a opacidade dele e repinta tudo.
    function Themes.Apply()
        local theme = Themes.Use(ns.db.theme)
        ns.db.appearance.bgAlpha = theme.bgAlpha
        ns.Fire("THEME_CHANGED", theme)
    end
end
