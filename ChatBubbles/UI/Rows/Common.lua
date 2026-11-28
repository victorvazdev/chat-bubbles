-- UI/Rows/Common.lua
-- Peças compartilhadas pelas linhas da lista: registro de tipos de linha,
-- fontes, medição de texto, fundo 9-slice, cores (classe e tipo de chat),
-- rótulos e horário. Arquivo extra em relação à estrutura proposta: evita
-- repetir isso em cada UI/Rows/*.lua.
--
-- Contrato de um tipo de linha (Rows.Register):
--   template            nome do template XML (pool do ScrollBox)
--   Measure(item, w)    altura da linha para a largura w; guarda o layout
--                       calculado em item._layout (cache por largura)
--   Init(frame, item)   desenha o item no frame (frame reaproveitado)
-- Medir é o único trabalho pesado, e só acontece quando o ScrollBox pede a
-- altura do item; o resultado fica em cache até a largura mudar.

local _, ns = ...
local Compat, Config, Message = ns.Compat, ns.Config, ns.Message
local L = ns.L
local LAYOUT, C = Config.LAYOUT, Config.COLORS

local Rows = { kinds = {} }
ns.Rows = Rows

Rows.MEDIA = "Interface\\AddOns\\" .. ns.name .. "\\Media\\"

function Rows.Register(kind, def)
    Rows.kinds[kind] = def
end

function Rows.Get(kind)
    return Rows.kinds[kind] or Rows.kinds[Config.KIND.PLAIN]
end

------------------------------------------------------------------------
-- Fontes
------------------------------------------------------------------------
local gameFont
local MODERN_FONT = "Interface\\AddOns\\" .. ns.name .. "\\Media\\Fonts\\Lato-Regular.ttf"

-- Fonte do jogo (reserva): a do chat, ou a padrão do cliente.
local function gameFontPath()
    if not gameFont then
        local path = ChatFontNormal and ChatFontNormal:GetFont()
        gameFont = path or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    end
    return gameFont
end

-- Lato (OFL, Media/Fonts) cobre o alfabeto latino com acentos; para nomes
-- com outros alfabetos, a opção "Fonte moderna" volta para a do jogo.
-- Idiomas cujo alfabeto a Lato não tem (cirílico, coreano, chinês): aí a
-- interface e as mensagens sempre usam a fonte do jogo.
local NO_LATO = { ruRU = true, koKR = true, zhCN = true, zhTW = true }
local clientLocale = type(GetLocale) == "function" and GetLocale() or "enUS"

function Rows.FontPath()
    if NO_LATO[clientLocale] then return gameFontPath() end
    if ns.db and ns.db.appearance.modernFont == false then return gameFontPath() end
    return MODERN_FONT
end

function Rows.FontSize(delta)
    local base = (ns.db and ns.db.appearance.fontSize) or 15
    return math.max(8, base + (delta or 0))
end

------------------------------------------------------------------------
-- Outros alfabetos (coreano, chinês, cirílico)
--
-- Uma FontString com um arquivo fixo (SetFont) não troca de fonte por
-- alfabeto: letras que o arquivo não tem viram quadrados. O chat da
-- Blizzard usa uma "família" (CreateFontFamily): um arquivo por alfabeto, e
-- o jogo escolhe por letra.
--
-- A Lato NUNCA entra numa família: com ela dentro de uma família o cliente
-- do WoW Forever fechou sozinho (crash nativo no /cb native, com o caminho
-- da Lato nos registradores). Por isso:
--   * texto só com letras latinas -> Lato (ou a fonte do jogo), SetFont;
--   * texto com coreano, chinês ou cirílico (ou secreto, que não dá para
--     inspecionar) -> família montada só com as fontes do próprio jogo.
------------------------------------------------------------------------
local ALPHABETS = {
    -- alfabeto -> arquivo de reserva, se a família da Blizzard não informar
    korean = "Fonts\\2002.TTF",
    simplifiedchinese = "Fonts\\ARKai_T.ttf",
    traditionalchinese = "Fonts\\blei00d.TTF",
    russian = "Fonts\\FRIZQT___CYR.TTF",
}

-- Arquivo que o chat da Blizzard usa para um alfabeto, neste cliente.
local blizzardFiles = {}
local function blizzardFile(alphabet)
    if blizzardFiles[alphabet] == nil then
        local path
        local base = ChatFontNormal
        if base and base.GetFontObjectForAlphabet then
            local ok, obj = pcall(base.GetFontObjectForAlphabet, base, alphabet)
            if ok and obj and obj.GetFont then path = obj:GetFont() end
        end
        blizzardFiles[alphabet] = path or ALPHABETS[alphabet] or false
    end
    return blizzardFiles[alphabet] or nil
end

-- Bytes iniciais UTF-8 de cirílico (D0-D3), jamo/hangul e CJK (E1, E3-ED).
-- E2 (pontuação como “ ” …) fica de fora: a Lato tem.
local OTHER_SCRIPT = "[\208-\211\225\227-\237]"

function Rows.NeedsGameFamily(text)
    if Compat.IsSecret(text) then return true end
    if type(text) ~= "string" then return false end
    return string.find(text, OTHER_SCRIPT) ~= nil
end

local families = {}

-- Família só com as fontes do jogo, para um tamanho; nil sem a API.
local function gameFamily(size)
    if families[size] ~= nil then return families[size] or nil end
    families[size] = false
    if type(CreateFontFamily) ~= "function" then return nil end
    local members = { { alphabet = "roman", file = gameFontPath(), height = size, flags = "" } }
    for alphabet in pairs(ALPHABETS) do
        local file = blizzardFile(alphabet)
        if file then
            members[#members + 1] = { alphabet = alphabet, file = file, height = size, flags = "" }
        end
    end
    local ok, obj = pcall(CreateFontFamily, ns.GlobalName("GameFont" .. size), members)
    if ok and obj then families[size] = obj end
    return families[size] or nil
end

-- A Lato carregou? (addon instalado sem a pasta Fonts -> não)
local latoOK
local function latoLoads()
    if latoOK == nil then
        local probe = UIParent:CreateFontString(nil, "BACKGROUND")
        latoOK = probe:SetFont(MODERN_FONT, 12, "") ~= false
        probe:Hide()
    end
    return latoOK
end

-- Objeto de fonte simples (um arquivo só) por arquivo e tamanho: o jeito
-- comum de um addon usar fonte própria. A Lato só entra assim.
local plainFonts = {}
local function plainFont(size)
    local path = Rows.FontPath()
    if path == MODERN_FONT and not latoLoads() then path = gameFontPath() end
    local key = size .. "|" .. path
    local f = plainFonts[key]
    if f == nil then
        f = false
        if type(CreateFont) == "function" then
            local tag = (path == MODERN_FONT) and "Lato" or "Game"
            local ok, obj = pcall(CreateFont, ns.GlobalName("Plain" .. tag .. size))
            if ok and obj then
                obj:SetFont(path, size, "")
                f = obj
            end
        end
        plainFonts[key] = f
    end
    return f or nil, path
end

-- Aplica a fonte do addon, SEMPRE por objeto de fonte (SetFontObject):
-- uma fonte aplicada direto com SetFont tem prioridade sobre qualquer
-- objeto aplicado depois e impediria a troca para a família do jogo.
-- Com `text`, escolhe pelo conteúdo: outro alfabeto -> família do jogo;
-- senão a Lato (ou a fonte do jogo, se a opção estiver desligada).
function Rows.SetFont(fs, delta, text)
    local size = Rows.FontSize(delta)
    local obj = text ~= nil and Rows.NeedsGameFamily(text) and gameFamily(size) or nil
    local path
    if not obj then obj, path = plainFont(size) end
    if obj and fs.SetFontObject then
        fs:SetFontObject(obj)
    else
        -- cliente sem CreateFont: arquivo direto, como antes
        local ok = fs:SetFont(path or Rows.FontPath(), size, "")
        if ok == false then fs:SetFont(gameFontPath(), size, "") end
    end
    fs:SetShadowOffset(0, -1)
    fs:SetShadowColor(0, 0, 0, 0.5)
end

-- Sombra forte, como a do chat da Blizzard, para texto que fica direto
-- sobre o cenário (linhas simples, emotes, abas): com o fundo translúcido
-- do tema Moderno, a sombra leve some em cenários claros. Chame depois de
-- Rows.SetFont (que volta a sombra leve).
function Rows.StrongShadow(fs)
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 1)
end

-- Versão das fontes: sobe quando o tamanho muda nas opções. Cada container
-- guarda as FontStrings que criou e reaplica as fontes ao ser reusado
-- (Rows.EnsureFonts), sem precisar recriar os frames.
Rows.fontVersion = 1

function Rows.BumpFonts()
    Rows.fontVersion = Rows.fontVersion + 1
end

function Rows.EnsureFonts(container)
    if container._cbFontVersion == Rows.fontVersion then return end
    for _, entry in ipairs(container._cbFonts or {}) do
        Rows.SetFont(entry[1], entry[2])
    end
    container._cbFontVersion = Rows.fontVersion
end

-- Cria uma FontString já configurada (e registrada no container).
function Rows.FontString(parent, delta, justify)
    local fs = parent:CreateFontString(nil, "ARTWORK")
    Rows.SetFont(fs, delta)
    parent._cbFonts = parent._cbFonts or {}
    parent._cbFonts[#parent._cbFonts + 1] = { fs, delta }
    parent._cbFontVersion = Rows.fontVersion
    fs:SetJustifyH(justify or "LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(true) end
    return fs
end

------------------------------------------------------------------------
-- Medição de texto: uma FontString escondida (alpha 0, fora da tela).
------------------------------------------------------------------------
local measureFS, measureKey

-- GetUnboundedStringWidth = largura do texto sem quebra (retail moderno).
local function unbounded(fs)
    if fs.GetUnboundedStringWidth then return fs:GetUnboundedStringWidth() end
    return fs:GetStringWidth()
end

local function measurer(delta, text)
    if not measureFS then
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(1, 1)
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -5000, 5000)
        f:SetAlpha(0)
        measureFS = Rows.FontString(f, 0)
        measureFS:SetPoint("TOPLEFT")
    end
    local other = text ~= nil and Rows.NeedsGameFamily(text)
    local key = delta .. "/" .. Rows.fontVersion .. (other and "/g" or "")
    if measureKey ~= key then
        Rows.SetFont(measureFS, delta, other and text or nil)
        measureKey = key
    end
    return measureFS
end

-- Largura e altura do texto quebrado em maxWidth.
function Rows.Measure(text, delta, maxWidth)
    local fs = measurer(delta, text)
    fs:SetWidth(maxWidth)
    fs:SetText(text)
    local w = math.ceil(unbounded(fs)) + 1
    local h = math.ceil(fs:GetStringHeight())
    return math.min(w, maxWidth), h
end

-- Medição à prova de valor secreto: o texto pode ser secreto (exibido como
-- chegou) e as medidas devolvidas também. Retorna w, h ou nil se não deu
-- para medir; quem chama usa uma altura fixa e limita as linhas.
function Rows.SafeMeasure(text, delta, maxWidth)
    local ok, w, h = pcall(Rows.Measure, text, delta, maxWidth)
    if not ok or Compat.AnySecret(w, h) or type(w) ~= "number" or type(h) ~= "number" then
        -- limpa a FontString de medição para o próximo uso
        pcall(measurer(delta).SetText, measurer(delta), "")
        return nil
    end
    return w, h
end

-- SetText que nunca derruba a linha: se o valor (secreto) não puder ser
-- exibido, mostra o texto de reserva.
function Rows.SafeSetText(fs, text, fallback)
    if not pcall(fs.SetText, fs, text) then fs:SetText(fallback or "") end
end

-- Largura de um texto de uma linha (nome, etiqueta, horário).
function Rows.TextWidth(text, delta)
    local fs = measurer(delta, text)
    fs:SetWidth(2000)
    fs:SetText(text)
    return math.ceil(unbounded(fs)) + 1
end

-- Altura de uma linha de texto no tamanho dado.
function Rows.LineHeight(delta)
    local fs = measurer(delta)
    fs:SetWidth(2000)
    fs:SetText("Ág")
    return math.ceil(fs:GetStringHeight())
end

------------------------------------------------------------------------
-- Fundo arredondado (9-slice). Sem SetTextureSliceMargins no cliente, cai
-- para um retângulo liso.
------------------------------------------------------------------------
-- tiled = true repete as bordas em vez de esticar (borda tracejada).
function Rows.Background(parent, file, margin, layer, tiled)
    local tex = parent:CreateTexture(nil, layer or "BACKGROUND")
    if tex.SetTextureSliceMargins then
        -- A extensão é obrigatória: sem ela o jogo só procura .blp/.tga.
        tex:SetTexture(Rows.MEDIA .. file .. ".png")
        tex:SetTextureSliceMargins(margin, margin, margin, margin)
        if tex.SetTextureSliceMode then
            local modes = Enum and Enum.UITextureSliceMode
            local mode = tiled and (modes and modes.Tiled or 1) or (modes and modes.Stretched or 0)
            tex:SetTextureSliceMode(mode)
        end
    elseif tiled then
        tex:SetColorTexture(0, 0, 0, 0)   -- sem 9-slice, sem borda tracejada
    else
        tex:SetColorTexture(1, 1, 1, 1)
    end
    return tex
end

-- Textura de um PAPEL (bubble, window, tab, pill...): o arquivo e a forma
-- vêm do tema atual (Core/Themes.lua) e são trocados na hora ao mudar de
-- tema (Rows.ApplyTheme). Use no lugar de Rows.Background para tudo que o
-- tema desenha.
local themed = setmetatable({}, { __mode = "k" })

local function applyRole(tex)
    local file, margin, tiled = ns.Themes.Texture(tex.cbRole)
    if tex.SetTextureSliceMargins then
        tex:SetTexture(Rows.MEDIA .. file .. ".png")
        tex:SetTextureSliceMargins(margin, margin, margin, margin)
        if tex.SetTextureSliceMode then
            local modes = Enum and Enum.UITextureSliceMode
            local mode = tiled and (modes and modes.Tiled or 1) or (modes and modes.Stretched or 0)
            tex:SetTextureSliceMode(mode)
        end
    elseif tiled then
        tex:SetColorTexture(0, 0, 0, 0)
    else
        tex:SetColorTexture(1, 1, 1, 1)
    end
end

function Rows.Themed(parent, role, layer)
    local tex = parent:CreateTexture(nil, layer or "BACKGROUND")
    tex.cbRole = role
    themed[tex] = true
    applyRole(tex)
    return tex
end

function Rows.ApplyTheme()
    for tex in pairs(themed) do applyRole(tex) end
end

function Rows.Paint(tex, color, alphaMul)
    if not color then tex:SetVertexColor(1, 1, 1, 0) return end
    tex:SetVertexColor(color[1], color[2], color[3], (color[4] or 1) * (alphaMul or 1))
end

------------------------------------------------------------------------
-- Cores
------------------------------------------------------------------------
local classCache, classCacheSize = {}, 0

-- Cor da classe a partir do GUID, ou nil se ainda não dá para saber.
-- Só guardamos acertos: GetPlayerInfoByGUID pode responder nil antes de o
-- jogo ter os dados do personagem, e uma nova tentativa depois funciona.
function Rows.ClassColor(guid)
    if not guid then return nil end
    local cached = classCache[guid]
    if cached then return cached end
    if type(GetPlayerInfoByGUID) ~= "function" then return nil end
    local ok, _, class = pcall(GetPlayerInfoByGUID, guid)
    if not ok or Compat.IsSecret(class) or type(class) ~= "string" then return nil end
    local color
    if C_ClassColor and C_ClassColor.GetClassColor then
        color = C_ClassColor.GetClassColor(class)
    end
    color = color or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
    if not color then return nil end
    if classCacheSize > 2000 then classCache, classCacheSize = {}, 0 end
    cached = { color.r, color.g, color.b, 1 }
    classCache[guid] = cached
    classCacheSize = classCacheSize + 1
    return cached
end

-- Cor do tipo de chat: a da própria linha (veio do AddMessage) ou ChatTypeInfo.
function Rows.TypeColor(msg)
    if msg.r then return { msg.r, msg.g, msg.b, 1 } end
    local key = msg.chatType
    if key == "CHANNEL" and msg.channelIndex then key = "CHANNEL" .. msg.channelIndex end
    local info = key and ChatTypeInfo and ChatTypeInfo[key]
    if info then return { info.r or 1, info.g or 1, info.b or 1, 1 } end
    return { 1, 1, 1, 1 }
end

function Rows.Hex(color)
    return ("|cff%02x%02x%02x"):format(
        math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5), math.floor(color[3] * 255 + 0.5))
end

------------------------------------------------------------------------
-- Textos
------------------------------------------------------------------------
function Rows.Label(msg)
    if msg.isNPC then return L.LABEL_NPC end
    if msg.chatType == "CHANNEL" then
        -- O jogo manda "Geral - Ventobravo": a etiqueta fica só com "Geral".
        local name = msg.channelName and (string.match(msg.channelName, "^(.-) %- ") or msg.channelName)
        if msg.channelIndex and name then
            return msg.channelIndex .. ". " .. name
        end
        return name
    end
    return msg.chatType and L["LABEL_" .. msg.chatType] or nil
end

function Rows.TimeText(msg)
    return msg.time and date("%H:%M", msg.time) or ""
end

-- Nome sem o reino quando o reino é o nosso (Ambiguate faz isso).
function Rows.ShortName(name)
    if type(Ambiguate) == "function" then
        local ok, short = pcall(Ambiguate, name, "none")
        if ok and type(short) == "string" then return short end
    end
    return name
end

-- Nome de amigo Battle.net em texto comum. O evento traz o nome como um
-- código protegido (|K...|k) que o jogo desenha como o nome real, mas que
-- não dá para medir: o balão calculava a largura errada e nome e etiqueta
-- se sobrepunham. Usamos o personagem em que o amigo está no WoW, senão a
-- BattleTag sem o "#1234", senão "Battle.net".
local function plain(v)
    return type(v) == "string" and not Compat.IsSecret(v) and v ~= "" and v or nil
end

local function battleNetName(bnID)
    if C_BattleNet and C_BattleNet.GetAccountInfoByID then
        local ok, info = pcall(C_BattleNet.GetAccountInfoByID, bnID)
        if ok and type(info) == "table" then
            local game = info.gameAccountInfo
            local char = game and plain(game.characterName)
            if char then return char end
            local tag = plain(info.battleTag)
            if tag then return (string.match(tag, "^(.-)#") or tag) end
        end
    end
    if type(BNGetFriendInfoByID) == "function" then
        local ok, _, _, tag, _, char = pcall(BNGetFriendInfoByID, bnID)
        if ok then
            if plain(char) then return char end
            if plain(tag) then return (string.match(tag, "^(.-)#") or tag) end
        end
    end
    return nil
end

-- BattleTag de um amigo Battle.net (estável entre sessões, ao contrário do
-- nome |K...|k e do id). Usada nos filtros de conversa.
function Rows.BattleNetTag(bnID)
    if not bnID then return nil end
    if C_BattleNet and C_BattleNet.GetAccountInfoByID then
        local ok, info = pcall(C_BattleNet.GetAccountInfoByID, bnID)
        if ok and type(info) == "table" then
            local tag = plain(info.battleTag)
            if tag then return tag end
        end
    end
    if type(BNGetFriendInfoByID) == "function" then
        local ok, _, _, tag = pcall(BNGetFriendInfoByID, bnID)
        if ok and plain(tag) then return tag end
    end
    return nil
end

function Rows.BattleNetName(bnID)
    return bnID and battleNetName(bnID) or nil
end

-- Nome para exibir (sem reino quando é o nosso; Battle.net em texto comum).
function Rows.DisplayName(name, bnID)
    if type(name) == "string" and not Compat.IsSecret(name) and string.find(name, "|K", 1, true) then
        return (bnID and battleNetName(bnID)) or L.LABEL_BN_WHISPER or "Battle.net"
    end
    return Rows.ShortName(name)
end

-- Nome colorido e clicável (menu de jogador / sussurro). O link continua
-- com o nome original (o código |K) para o clique funcionar.
function Rows.SenderMarkup(msg, color)
    local display = Rows.Hex(color) .. Rows.DisplayName(msg.sender, msg.bnSenderID) .. "|r"
    return Message.PlayerLink(msg, display) or display
end

-- Espaço extra em cima de uma linha sem balão (linha simples, emote) que
-- vem logo depois de um balão ou da faixa de chefe; Timeline marca o tipo
-- do item acima em item.prevKind.
local BLOCK_KINDS = { BUBBLE = true, SECRET = true, BOSS = true }
local AFTER_BLOCK = 4

function Rows.ExtraTop(item)
    return BLOCK_KINDS[item.prevKind or ""] and AFTER_BLOCK or 0
end

-- Largura máxima do balão (fração da lista), das opções.
function Rows.BubbleRatio()
    return (ns.db and ns.db.appearance.bubbleWidth) or LAYOUT.bubbleMaxRatio
end

-- Largura da lista disponível para as linhas.
function Rows.ContentWidth(listWidth)
    return listWidth - LAYOUT.listPadLeft - LAYOUT.listPadRight
end

Rows.C = C
Rows.LAYOUT = LAYOUT

if ns.On then
    ns.On("THEME_CHANGED", function() Rows.ApplyTheme() end)
end
