-- UI/MainFrame.lua
-- Frame principal: ocupa o lugar do chat, movível pelo cabeçalho e
-- redimensionável pela alça no canto inferior direito. Posição e tamanho
-- ficam em ChatBubblesDB.frame (não usamos o layout-cache da Blizzard).
--
-- Áreas internas (outros módulos se ancoram nelas):
--   frame.header  - barra do topo (abas a partir da Fase 4)
--   frame.body    - área da lista de mensagens
--   frame.footer  - área da caixa de digitação

local _, ns = ...
local Config = ns.Config
local L = ns.L

local MainFrame = {}
ns.MainFrame = MainFrame

local HEADER_HEIGHT = 30
MainFrame.HEADER_HEIGHT = HEADER_HEIGHT
local FOOTER_HEIGHT = 40
local PADDING = 6

local frame

local function savePosition()
    local db = ns.db.frame
    -- Normaliza para BOTTOMLEFT em relação ao UIParent, independente de
    -- onde o frame foi solto (GetPoint depois de StartMoving é instável).
    local left, bottom = frame:GetLeft(), frame:GetBottom()
    if not left or not bottom then return end
    -- Coordenadas ficam nas unidades do próprio frame (já consideram a
    -- escala dele), que são as mesmas usadas pelo SetPoint em applyLayout.
    db.point, db.relativePoint = "BOTTOMLEFT", "BOTTOMLEFT"
    db.x, db.y = left, bottom
    db.width, db.height = frame:GetWidth(), frame:GetHeight()
end

local leftClamp = 0   -- espaço reservado à esquerda (barra lateral)

local function applyLayout()
    local db = ns.db.frame
    frame:SetScale(db.scale or 1)
    frame:ClearAllPoints()
    local x = db.x
    -- O clamp da tela só age ao mover; ao posicionar pelo valor salvo, a
    -- barra lateral (fora da janela, à esquerda) poderia ficar fora da tela.
    if db.point == "BOTTOMLEFT" and db.relativePoint == "BOTTOMLEFT" then
        x = math.max(x, leftClamp)
    end
    frame:SetPoint(db.point, UIParent, db.relativePoint, x, db.y)
    frame:SetSize(db.width, db.height)
end

local function setResizeBounds(f)
    if type(f.SetResizeBounds) == "function" then
        f:SetResizeBounds(Config.FRAME_MIN_WIDTH, Config.FRAME_MIN_HEIGHT,
            Config.FRAME_MAX_WIDTH, Config.FRAME_MAX_HEIGHT)
    else
        -- APIs antigas, por garantia.
        if f.SetMinResize then f:SetMinResize(Config.FRAME_MIN_WIDTH, Config.FRAME_MIN_HEIGHT) end
        if f.SetMaxResize then f:SetMaxResize(Config.FRAME_MAX_WIDTH, Config.FRAME_MAX_HEIGHT) end
    end
end

local function solidBackdrop(f, bg, border)
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    f:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
end
MainFrame.SolidBackdrop = solidBackdrop

-- Fundo com contorno: preenchimento + borda, ambos 9-slice com a forma do
-- tema (Core/Themes.lua). shape "window" é a janela; "small" a caixa de
-- digitação e a barra lateral. Sem 9-slice no cliente, o contorno some e o
-- fundo vira um retângulo.
local SHAPES = {
    window = { fill = "window", border = "windowBorder" },
    small = { fill = "box", border = "boxBorder" },
}

function MainFrame.RoundedBox(f, fill, border, shape)
    local Rows = ns.Rows
    local sh = SHAPES[shape or "small"]
    f.cbFill = Rows.Themed(f, sh.fill, "BACKGROUND")
    f.cbFill:SetAllPoints()
    Rows.Paint(f.cbFill, fill)
    f.cbBorder = Rows.Themed(f, sh.border, "BORDER")
    f.cbBorder:SetAllPoints()
    Rows.Paint(f.cbBorder, border)
end

-- Onde o fundo da janela começa: abaixo das abas, ou atrás delas (tema).
local function anchorPanel()
    local top = (ns.theme and ns.theme.panelBehindTabs) and 0 or -(HEADER_HEIGHT + 1)
    for _, tex in ipairs({ frame.cbFill, frame.cbBorder }) do
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, top)
        tex:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    end
end
MainFrame.PanelTop = function()
    return (ns.theme and ns.theme.panelBehindTabs) and 0 or -(HEADER_HEIGHT + 1)
end

-- Arrastar pelo cabeçalho (e pelas abas, que repassam o arraste).
function MainFrame.StartMove()
    frame:StartMoving()
end

function MainFrame.StopMove()
    frame:StopMovingOrSizing()
    savePosition()
    applyLayout()   -- reancora no ponto normalizado
end

local function create()
    local C = Config.COLORS
    frame = CreateFrame("Frame", ns.GlobalName("Frame"), UIParent)
    frame:SetFrameStrata("LOW")       -- mesmo estrato do chat nativo
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    setResizeBounds(frame)
    if frame.SetDontSavePosition then frame:SetDontSavePosition(true) end
    MainFrame.RoundedBox(frame,
        { C.frameBg[1], C.frameBg[2], C.frameBg[3], ns.db.appearance.bgAlpha },
        C.frameBorder, "window")

    -- Cabeçalho (alça de arrastar)
    -- Sem fundo próprio. No tema Chat Bubbles o fundo da janela começa logo
    -- abaixo dele (abas "soltas" em cima); no EllesmereUI vai por trás.
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(HEADER_HEIGHT)
    anchorPanel()
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", MainFrame.StartMove)
    header:SetScript("OnDragStop", MainFrame.StopMove)

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", 10, 0)
    title:SetText(L.TITLE)
    header.title = title

    -- Rodapé (EditBox)
    local footer = CreateFrame("Frame", nil, frame)
    footer:SetPoint("BOTTOMLEFT", PADDING, PADDING)
    footer:SetPoint("BOTTOMRIGHT", -PADDING - 14, PADDING) -- espaço para a alça
    footer:SetHeight(FOOTER_HEIGHT - PADDING)

    -- Corpo (lista)
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", PADDING, -PADDING)
    body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PADDING, FOOTER_HEIGHT + PADDING)

    -- Alça de redimensionar
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -5, 5)
    -- Dois traços discretos (Media/Grip.png) no lugar da alça da Blizzard.
    grip.tex = grip:CreateTexture(nil, "ARTWORK")
    grip.tex:SetAllPoints()
    grip.tex:SetTexture(ns.Rows.MEDIA .. "Grip.png")
    local function paintGrip(hover)
        local c = hover and C.accent or C.muted
        grip.tex:SetVertexColor(c[1], c[2], c[3], hover and 1 or 0.6)
    end
    paintGrip(false)
    grip.Paint = paintGrip
    grip:SetScript("OnEnter", function() paintGrip(true) end)
    grip:SetScript("OnLeave", function() paintGrip(false) end)
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        savePosition()
        applyLayout()
    end)
    -- Durante o redimensionamento a lista precisa saber da nova largura.
    frame:SetScript("OnSizeChanged", function(_, w, h)
        ns.Fire("FRAME_RESIZED", w, h)
    end)

    frame.header, frame.body, frame.footer, frame.grip = header, body, footer, grip
    MainFrame.frame = frame
    applyLayout()
    frame:Hide()
    ns.Fire("FRAME_CREATED", frame)
end

function MainFrame.Get()
    if not frame then create() end
    return frame
end

function MainFrame.Show() MainFrame.Get():Show() end
function MainFrame.Hide() if frame then frame:Hide() end end

-- Reaplica as opções de aparência do frame (opacidade do fundo).
function MainFrame.ApplyAppearance()
    if not frame then return end
    local C = Config.COLORS
    ns.Rows.Paint(frame.cbFill, { C.frameBg[1], C.frameBg[2], C.frameBg[3], ns.db.appearance.bgAlpha })
    ns.Rows.Paint(frame.cbBorder, C.frameBorder)
    anchorPanel()
    if frame.grip and frame.grip.Paint then frame.grip.Paint(false) end
end

ns.On("THEME_CHANGED", function() MainFrame.ApplyAppearance() end)

-- A barra lateral fica fora da janela, à esquerda: o limite da tela passa
-- a contar com ela para não sair pela borda.
function MainFrame.SetLeftClamp(width)
    leftClamp = width or 0
    if not frame then return end
    if frame.SetClampRectInsets then frame:SetClampRectInsets(-leftClamp, 0, 0, 0) end
    applyLayout()
end

function MainFrame.ResetLayout()
    local d = Config.defaults.frame
    local db = ns.db.frame
    for k, v in pairs(d) do db[k] = v end
    if frame then applyLayout() end
end

-- Cria o frame antes do NativeChat.SetEnabled (que roda também no ENABLE),
-- pois a EditBox precisa de onde se ancorar.
ns.On("DB_READY", function() MainFrame.Get() end)
