-- Lua (Luau) | target: Roblox client, Delta executor, game: Murder Mystery 2
-- АРХАНГЕЛ (ex FOX MM2) v2 | role ESP, sheriff aimbot + bullet track, murderer auto kill
-- UI: неоновое меню с вкладками, переливающийся фиолетовый градиент, смена цвета темы, круглая кнопка «Архангел»
local function note(t)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {Title = "АРХАНГЕЛ", Text = t, Duration = 4})
    end)
end
note("запуск")

local main_ok, main_err = xpcall(function()
if not game:IsLoaded() then game.Loaded:Wait() end
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
repeat task.wait() until Players.LocalPlayer
local lp = Players.LocalPlayer
local env = (type(getgenv) == "function" and getgenv()) or _G
if env.ARCHANGEL_CLEANUP then pcall(env.ARCHANGEL_CLEANUP) end

-- ===== палитра =====
local AC = Color3.fromRGB(180, 0, 255)   -- текущий акцент, меняется в настройках
local BG = Color3.fromRGB(12, 8, 20)
local PN = Color3.fromRGB(22, 14, 36)
local OFF = Color3.fromRGB(50, 40, 70)
local WH = Color3.fromRGB(240, 235, 255)
local GR = Color3.fromRGB(150, 135, 175)
-- role colors: innocent green, murderer red, sheriff blue, hero gold
local COL = {
    innocent = Color3.fromRGB(0, 255, 80),
    murderer = Color3.fromRGB(255, 40, 40),
    sheriff = Color3.fromRGB(40, 120, 255),
    hero = Color3.fromRGB(255, 200, 0),
}
-- темы (RGB-переключатель в настройках); "чёрная" = бело-неоновая, чёрная обводка на тёмном фоне не видна
local THEMES = {
    {name = "Фиолетовый", c = Color3.fromRGB(180, 0, 255)},
    {name = "Зелёный",    c = Color3.fromRGB(0, 255, 120)},
    {name = "Синий",      c = Color3.fromRGB(0, 170, 255)},
    {name = "Красный",    c = Color3.fromRGB(255, 50, 60)},
    {name = "Розовый",    c = Color3.fromRGB(255, 80, 200)},
    {name = "Чёрный",     c = Color3.fromRGB(235, 235, 245)},
}
local cur_theme = 1

-- all features start OFF
-- tmode: 1 = murderer only, 2 = nearest to cursor; kmethod: 1 Touch+Click, 2 Click, 3 Touch
local S = {aim = false, fov = 250, tmode = 1, bt = false, bm = false, br = false, speed = 1000, minlen = 8,
    kill = false, krange = 10, kdelay = 400, kmethod = 1, chase = false,
    esp = false, box = false, name = false, dist = false, tracer = false, log = false,
    gunpick = false, coins = false, cdelay = 200, creturn = true, crange = 5000}
local conns, espo = {}, {}
local logs, lidx = {}, {}
local dead = false
local btarget = nil
local roles = {} -- таблица ролей (заполняется scan_roles), нужна и во вкладке ИГРОКИ

local function on(sig, fn)
    conns[#conns + 1] = sig:Connect(fn)
end
local function mk(cls, props, parent)
    local i = Instance.new(cls)
    for k, v in pairs(props) do i[k] = v end
    if parent then i.Parent = parent end
    return i
end
local function rounded(p, r) mk("UICorner", {CornerRadius = UDim.new(0, r)}, p) end

-- ===== система темы: реестр объектов, перекрашиваемых при смене акцента =====
local themed_stroke, themed_text, themed_grads, refreshers = {}, {}, {}, {}
local restyle_tabs, restyle_swatches -- назначаются ниже, после создания вкладок
local function themed_grad(c)
    return ColorSequence.new({
        ColorSequenceKeypoint.new(0, c),
        ColorSequenceKeypoint.new(1, c:Lerp(Color3.new(1, 1, 1), 0.6)),
    })
end
local function stroke(p, t)
    local s = mk("UIStroke", {Color = AC, Thickness = t, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, p)
    themed_stroke[#themed_stroke + 1] = s
    return s
end
local function setAccent(c)
    AC = c
    for _, s in ipairs(themed_stroke) do pcall(function() s.Color = c end) end
    for _, t in ipairs(themed_text) do pcall(function() t.TextColor3 = c end) end
    for _, g in ipairs(themed_grads) do pcall(function() g.Color = themed_grad(c) end) end
    for _, r in ipairs(refreshers) do pcall(r) end
    if restyle_tabs then pcall(restyle_tabs) end
    if restyle_swatches then pcall(restyle_swatches) end
end

local function is_press(i)
    return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
end
local function is_move(i)
    return i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch
end
-- reacts on touch-down and on Activated; fn must be idempotent
local function press(btn, fn)
    on(btn.Activated, fn)
    on(btn.InputBegan, function(i) if is_press(i) then fn() end end)
end

-- ===== shot log helpers =====
local function logset(key, desc)
    local e = lidx[key]
    if not e then
        if #logs >= 60 then return end
        e = {n = 0}
        lidx[key] = e
        logs[#logs + 1] = e
    end
    e.n = e.n + 1
    e.t = os.clock()
    e.desc = desc
end
local function log_text()
    table.sort(logs, function(a, b) return a.t > b.t end)
    local out = {}
    for i = 1, math.min(#logs, 12) do out[i] = logs[i].desc .. " x" .. logs[i].n end
    return table.concat(out, "\n")
end

-- ===== GUI: PlayerGui -> CoreGui -> gethui =====
local gui = mk("ScreenGui", {Name = "ArchangelMenu", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 999})
for _, getp in ipairs({
    function() return lp:WaitForChild("PlayerGui") end,
    function() return game:GetService("CoreGui") end,
    function() return gethui() end,
}) do
    local ok, par = pcall(getp)
    if ok and par then
        pcall(function() gui.Parent = par end)
        if gui.Parent == par then break end
    end
end
note("родитель: " .. tostring(gui.Parent))

local TweenService = game:GetService("TweenService")
local CARD = Color3.fromRGB(28, 22, 44)
local CARD2 = Color3.fromRGB(38, 30, 58)

-- ===== главное окно =====
local main = mk("Frame", {Size = UDim2.new(0, 560, 0, 380), Position = UDim2.new(0.5, -280, 0.5, -190), BackgroundColor3 = BG, BorderSizePixel = 0, Active = true}, gui)
rounded(main, 10)
local main_stroke = stroke(main, 1.5)
-- переливающийся градиент фона: тёмно-фиолетовый -> фон, плывёт каждый кадр
local main_grad = mk("UIGradient", {Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, BG:Lerp(AC, 0.10)),
    ColorSequenceKeypoint.new(0.5, BG:Lerp(AC, 0.04)),
    ColorSequenceKeypoint.new(1, BG),
})}, main)
refreshers[#refreshers + 1] = function()
    pcall(function()
        main_grad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, BG:Lerp(AC, 0.10)),
            ColorSequenceKeypoint.new(0.5, BG:Lerp(AC, 0.04)),
            ColorSequenceKeypoint.new(1, BG),
        })
    end)
end

-- ручка изменения размера окна (правый нижний угол): тяни — окно меняет размер
local grip = mk("TextButton", {Size = UDim2.new(0, 24, 0, 24), Position = UDim2.new(1, -4, 1, -4), BackgroundColor3 = CARD, BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 6}, main)
rounded(grip, 6)
mk("Frame", {Size = UDim2.new(0, 12, 0, 2), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Rotation = 45, BackgroundColor3 = GR, BorderSizePixel = 0, ZIndex = 6}, grip)
local resizing, rsz0 = false, nil
on(grip.InputBegan, function(i)
    if is_press(i) then
        resizing = true
        rsz0 = Vector2.new(i.Position.X, i.Position.Y)
    end
end)
on(UIS.InputChanged, function(i)
    if resizing and is_move(i) then
        local d = Vector2.new(i.Position.X, i.Position.Y) - rsz0
        main.Size = UDim2.new(0, math.clamp(560 + d.X, 420, 1000), 0, math.clamp(380 + d.Y, 300, 700))
    end
end)
on(UIS.InputEnded, function(i) if is_press(i) then resizing = false end end)

-- верхняя панель: неоновая точка + заголовок с переливающимся градиентом + бейдж + «—» и «✕»
local top = mk("Frame", {Size = UDim2.new(1, 0, 0, 42), BackgroundColor3 = BG, BorderSizePixel = 0}, main)
local dragzone = mk("Frame", {Size = UDim2.new(1, -52, 1, 0), BackgroundTransparency = 1, Active = true}, top)
local dot = mk("Frame", {Size = UDim2.new(0, 10, 0, 10), Position = UDim2.new(0, 16, 0.5, -5), BackgroundColor3 = AC, BorderSizePixel = 0}, dragzone)
rounded(dot, 5)
refreshers[#refreshers + 1] = function() pcall(function() dot.BackgroundColor3 = AC end) end
local title = mk("TextLabel", {Size = UDim2.new(0, 110, 1, 0), Position = UDim2.new(0, 34, 0, 0), BackgroundTransparency = 1, Text = "АРХАНГЕЛ", TextColor3 = WH, Font = Enum.Font.GothamBold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left}, dragzone)
local title_grad = mk("UIGradient", {Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, AC),
    ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
    ColorSequenceKeypoint.new(1, AC),
})}, title)
refreshers[#refreshers + 1] = function()
    pcall(function()
        title_grad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, AC),
            ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
            ColorSequenceKeypoint.new(1, AC),
        })
    end)
end
local badge = mk("TextLabel", {Size = UDim2.new(0, 38, 0, 18), Position = UDim2.new(0, 148, 0.5, -9), BackgroundColor3 = AC, Text = "MM2", TextColor3 = BG, Font = Enum.Font.GothamBold, TextSize = 10, BorderSizePixel = 0}, dragzone)
rounded(badge, 4)
refreshers[#refreshers + 1] = function() pcall(function() badge.BackgroundColor3 = AC end) end
local btn_min = mk("TextButton", {Size = UDim2.new(0, 24, 0, 24), Position = UDim2.new(1, -56, 0.5, -12), BackgroundTransparency = 1, Text = "—", TextColor3 = GR, Font = Enum.Font.GothamBold, TextSize = 16, AutoButtonColor = false}, top)
local btn_x = mk("TextButton", {Size = UDim2.new(0, 24, 0, 24), Position = UDim2.new(1, -28, 0.5, -12), BackgroundTransparency = 1, Text = "✕", TextColor3 = GR, Font = Enum.Font.GothamBold, TextSize = 14, AutoButtonColor = false}, top)
mk("Frame", {Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1), BackgroundColor3 = Color3.fromRGB(40, 32, 60), BorderSizePixel = 0}, top)

-- ===== круглая кнопка «АРХАНГЕЛ» (видна, когда меню скрыто) =====
-- в два раза меньше, с иконкой-картинкой
local hub = mk("TextButton", {Size = UDim2.new(0, 36, 0, 36), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -12), BackgroundColor3 = BG, BorderSizePixel = 0, Text = "", AutoButtonColor = false, Visible = false}, gui)
rounded(hub, 18)
local hub_stroke = stroke(hub, 2)
local hub_lbl = mk("TextLabel", {Size = UDim2.new(1, -4, 1, -4), Position = UDim2.new(0, 2, 0, 2), BackgroundTransparency = 1, Text = "😇", TextColor3 = WH, Font = Enum.Font.GothamBold, TextScaled = true}, hub)
local hub_grad = mk("UIGradient", {Color = themed_grad(AC)}, hub_lbl)
themed_grads[#themed_grads + 1] = hub_grad
local function show(v)
    main.Visible = v
    hub.Visible = not v
end
-- открытие ТОЛЬКО по чистому тапу: свайп/джойстик не открывает меню;
-- кружок можно перетащить в удобное место экрана
-- фикс «подпрыгивания» при захвате: раньше Position задавалась из AbsolutePosition,
-- у которого другая точка отсчёта (верхний GUI inset) — кружок прыгал на два пальца выше;
-- теперь пиксельные оффсеты пересчитываются математически из текущей Position
local function hub_tl()
    local ps, p, asz = gui.AbsoluteSize, hub.Position, hub.AbsoluteSize
    return p.X.Scale * ps.X + p.X.Offset - hub.AnchorPoint.X * asz.X,
        p.Y.Scale * ps.Y + p.Y.Offset - hub.AnchorPoint.Y * asz.Y
end
local hub_down, hub_moved, hub_p0, hub_p = false, false, nil, nil
on(hub.InputBegan, function(i)
    if is_press(i) then
        hub_down, hub_moved = true, false
        hub_p0 = Vector2.new(i.Position.X, i.Position.Y)
    end
end)
on(UIS.InputChanged, function(i)
    if hub_down and is_move(i) then
        if not hub_moved and (Vector2.new(i.Position.X, i.Position.Y) - hub_p0).Magnitude > 12 then
            hub_moved = true
            local ox, oy = hub_tl()
            hub.AnchorPoint = Vector2.new(0, 0)
            hub.Position = UDim2.new(0, ox, 0, oy)
            hub_p = Vector2.new(i.Position.X, i.Position.Y)
        elseif hub_moved then
            local d = Vector2.new(i.Position.X, i.Position.Y) - hub_p
            hub.Position = UDim2.new(0, hub.Position.X.Offset + d.X, 0, hub.Position.Y.Offset + d.Y)
            hub_p = Vector2.new(i.Position.X, i.Position.Y)
        end
    end
end)
on(UIS.InputEnded, function(i)
    if is_press(i) and hub_down then
        local moved = hub_moved
        hub_down, hub_moved = false, false
        if not moved then
            local ap, as = hub.AbsolutePosition, hub.AbsoluteSize
            local p = i.Position
            if p.X >= ap.X - 4 and p.X <= ap.X + as.X + 4 and p.Y >= ap.Y - 4 and p.Y <= ap.Y + as.Y + 4 then
                show(true)
            end
        end
    end
end)
press(btn_min, function() show(false) end)
press(btn_x, function() show(false) end)

-- ===== боковая панель: поиск, вкладки, клавиша меню =====
local side = mk("Frame", {Size = UDim2.new(0, 150, 1, -96), Position = UDim2.new(0, 0, 0, 42), BackgroundColor3 = BG, BorderSizePixel = 0}, main)
mk("Frame", {Size = UDim2.new(0, 1, 1, 0), Position = UDim2.new(1, -1, 0, 0), BackgroundColor3 = Color3.fromRGB(40, 32, 60), BorderSizePixel = 0}, side)

local search = mk("TextBox", {Size = UDim2.new(1, -20, 0, 30), Position = UDim2.new(0, 10, 0, 10), BackgroundColor3 = CARD, Text = "", PlaceholderText = "Поиск...", PlaceholderColor3 = GR, TextColor3 = WH, Font = Enum.Font.Gotham, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, BorderSizePixel = 0, ClearTextOnFocus = false}, side)
rounded(search, 8)
mk("UIPadding", {PaddingLeft = UDim.new(0, 10)}, search)

local TABN = {"🔫 ШЕРИФ", "🔪 МАНЬЯК", "👁 ESP", "🪙 АВТОФАРМ", "👥 ИГРОКИ", "🛠 ОТЛАДКА", "🎨 ТЕМА"}
local tabbtns, tabframes, tabbars = {}, {}, {}
local active_tab = 1
local set_tab -- forward declaration
local content = mk("Frame", {Size = UDim2.new(1, -168, 1, -102), Position = UDim2.new(0, 158, 0, 46), BackgroundTransparency = 1}, main)
local tabdata = {}
for i = 1, #TABN do
    local b = mk("TextButton", {Size = UDim2.new(1, -20, 0, 22), Position = UDim2.new(0, 10, 0, 44 + (i - 1) * 23), BackgroundTransparency = 1, Text = TABN[i], TextColor3 = GR, Font = Enum.Font.GothamBold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, AutoButtonColor = false}, side)
    mk("UIPadding", {PaddingLeft = UDim.new(0, 16)}, b)
    rounded(b, 8)
    local bar = mk("Frame", {Size = UDim2.new(0, 4, 0, 14), Position = UDim2.new(0, 6, 0.5, -7), BackgroundColor3 = AC, BorderSizePixel = 0, Visible = false}, b)
    rounded(bar, 2)
    tabbars[i] = bar
    tabbtns[i] = b
    press(b, function() set_tab(i) end)
    local sf = mk("ScrollingFrame", {Size = UDim2.new(1, -10, 1, 0), Position = UDim2.new(0, 10, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = AC, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, Visible = (i == 1)}, content)
    mk("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, sf)
    mk("UIPadding", {PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 8)}, sf)
    tabframes[i] = sf
    tabdata[sf] = {sections = {}, cur = nil}
end

local function restyle_tabs_fn()
    for i, b in ipairs(tabbtns) do
        local on = (i == active_tab)
        b.BackgroundTransparency = on and 0 or 1
        b.BackgroundColor3 = CARD
        b.TextColor3 = on and WH or GR
        tabbars[i].Visible = on
    end
end
local function set_tab_impl(i)
    active_tab = i
    for j, f in ipairs(tabframes) do f.Visible = (j == i) end
    restyle_tabs_fn()
end
set_tab = set_tab_impl
restyle_tabs = restyle_tabs_fn
refreshers[#refreshers + 1] = function()
    for _, sf in ipairs(tabframes) do sf.ScrollBarImageColor3 = AC end
    for _, bar in ipairs(tabbars) do bar.BackgroundColor3 = AC end
end

-- клавиша меню (кейбинд как на фото) + скрытие, низ сайдбара
local kbrow = mk("Frame", {Size = UDim2.new(1, -20, 0, 48), Position = UDim2.new(0, 10, 1, -78), BackgroundColor3 = CARD, BorderSizePixel = 0}, side)
rounded(kbrow, 8)
mk("TextLabel", {Size = UDim2.new(1, -80, 0, 16), Position = UDim2.new(0, 12, 0, 8), BackgroundTransparency = 1, Text = "Клавиша меню", TextColor3 = WH, Font = Enum.Font.Gotham, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left}, kbrow)
mk("TextLabel", {Size = UDim2.new(1, -80, 0, 12), Position = UDim2.new(0, 12, 0, 26), BackgroundTransparency = 1, Text = "нажми, чтобы сменить", TextColor3 = GR, Font = Enum.Font.Gotham, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left}, kbrow)
local menu_key = Enum.KeyCode.RightShift
local kb = mk("TextButton", {Size = UDim2.new(0, 64, 0, 24), Position = UDim2.new(1, -74, 0, 12), BackgroundColor3 = CARD2, Text = "RShift", TextColor3 = WH, Font = Enum.Font.GothamBold, TextSize = 10, BorderSizePixel = 0, AutoButtonColor = false}, kbrow)
rounded(kb, 6)
local kb_listening = false
press(kb, function()
    if kb_listening then return end
    kb_listening = true
    kb.Text = "..."
end)
on(UIS.InputBegan, function(i)
    if kb_listening and i.KeyCode ~= Enum.KeyCode.Unknown then
        kb_listening = false
        menu_key = i.KeyCode
        local kn = menu_key.Name:gsub("Right", "R"):gsub("Left", "L")
        kb.Text = kn:sub(1, 8)
    end
end)
local hidebtn = mk("TextButton", {Size = UDim2.new(1, -20, 0, 22), Position = UDim2.new(0, 10, 1, -26), BackgroundTransparency = 1, Text = "Скрыть меню", TextColor3 = GR, Font = Enum.Font.Gotham, TextSize = 12, AutoButtonColor = false}, side)
press(hidebtn, function() show(false) end)

-- ===== нижняя строка статуса (роли, килл) =====
local footer = mk("Frame", {Size = UDim2.new(1, -168, 0, 50), Position = UDim2.new(0, 158, 1, -54), BackgroundColor3 = CARD, BorderSizePixel = 0}, main)
rounded(footer, 8)
local rstatus = mk("TextLabel", {Size = UDim2.new(1, -20, 1, -8), Position = UDim2.new(0, 10, 0, 4), BackgroundTransparency = 1, Text = "сканирую...", TextColor3 = GR, Font = Enum.Font.Gotham, TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top}, footer)

-- ===== карточки-строки и контролы =====
local order = 0
local function card_mk(parent, label, h, btn)
    order = order + 1
    local c = mk(btn and "TextButton" or "Frame", {Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = CARD, BorderSizePixel = 0, LayoutOrder = order}, parent)
    rounded(c, 8)
    mk("UIStroke", {Color = CARD2, Thickness = 1, Transparency = 0.35}, c)
    if btn then
        c.Text = ""
        c.TextColor3 = WH
        c.Font = Enum.Font.Gotham
        c.TextSize = 13
        c.AutoButtonColor = false
    end
    local sec = tabdata[parent] and tabdata[parent].cur
    if sec then sec.cards[#sec.cards + 1] = {card = c, label = label} end
    return c
end
local function head(parent, t)
    order = order + 1
    local hdr = mk("Frame", {Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, LayoutOrder = order}, parent)
    local bar = mk("Frame", {Size = UDim2.new(0, 3, 0, 14), Position = UDim2.new(0, 2, 0.5, -7), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0}, hdr)
    rounded(bar, 1)
    local bg = mk("UIGradient", {Color = ColorSequence.new(AC, Color3.new(1, 1, 1))}, bar)
    refreshers[#refreshers + 1] = function() pcall(function() bg.Color = ColorSequence.new(AC, Color3.new(1, 1, 1)) end) end
    mk("TextLabel", {Size = UDim2.new(1, -14, 1, 0), Position = UDim2.new(0, 12, 0, 0), BackgroundTransparency = 1, Text = string.upper(t), TextColor3 = GR, Font = Enum.Font.GothamBold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left}, hdr)
    local sec = {hdr = hdr, cards = {}}
    table.insert(tabdata[parent].sections, sec)
    tabdata[parent].cur = sec
    return hdr
end
local function title_labels(c, t, sub, w)
    mk("TextLabel", {Size = UDim2.new(1, -w, 0, 16), Position = UDim2.new(0, 12, 0, 8), BackgroundTransparency = 1, Text = t, TextColor3 = WH, Font = Enum.Font.Gotham, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd}, c)
    mk("TextLabel", {Size = UDim2.new(1, -w, 0, 14), Position = UDim2.new(0, 12, 0, 26), BackgroundTransparency = 1, Text = sub, TextColor3 = GR, Font = Enum.Font.Gotham, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd}, c)
end
local function toggle(parent, t, k, sub)
    local c = card_mk(parent, t .. " " .. sub, 58)
    title_labels(c, t, sub, 130)
    -- красивый свитч: неоновая рамка + бегунок с точкой-индикатором, пружинистая анимация
    local sw = mk("TextButton", {Size = UDim2.new(0, 46, 0, 22), Position = UDim2.new(1, -58, 0.5, -11), BackgroundColor3 = OFF, BorderSizePixel = 0, Text = "", AutoButtonColor = false}, c)
    rounded(sw, 11)
    local sws = mk("UIStroke", {Color = Color3.fromRGB(70, 56, 100), Thickness = 1.5, Transparency = 0.3}, sw)
    local knob = mk("Frame", {Size = UDim2.new(0, 16, 0, 16), Position = UDim2.new(0, 3, 0.5, -8), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0}, sw)
    rounded(knob, 8)
    local kdot = mk("Frame", {Size = UDim2.new(0, 6, 0, 6), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), BackgroundColor3 = AC, BorderSizePixel = 0, Visible = false}, knob)
    rounded(kdot, 3)
    local function ref()
        local v = S[k]
        sw.BackgroundColor3 = v and AC or OFF
        sws.Color = v and AC or Color3.fromRGB(70, 56, 100)
        sws.Transparency = v and 0 or 0.3
        kdot.BackgroundColor3 = AC
        kdot.Visible = v
        TweenService:Create(knob, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Position = UDim2.new(0, v and 27 or 3, 0.5, -8)}):Play()
    end
    refreshers[#refreshers + 1] = ref
    on(sw.MouseButton1Click, function() S[k] = not S[k] ref() end)
    ref()
end
local function cycle(parent, t, k, opts, sub)
    local c = card_mk(parent, t .. " " .. sub, 58)
    title_labels(c, t, sub, 150)
    local b = mk("TextButton", {Size = UDim2.new(0, 96, 0, 26), Position = UDim2.new(1, -108, 0.5, -13), BackgroundColor3 = CARD2, BorderSizePixel = 0, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = WH, AutoButtonColor = false}, c)
    rounded(b, 6)
    local function ref() b.Text = opts[S[k]] end
    refreshers[#refreshers + 1] = ref
    on(b.MouseButton1Click, function() S[k] = S[k] % #opts + 1 ref() end)
    ref()
end
local function slider(parent, t, k, lo, hi, sub, unit)
    local c = card_mk(parent, t .. " " .. sub, 58)
    title_labels(c, t, sub, 130)
    local val = mk("TextLabel", {Size = UDim2.new(0, 90, 0, 16), Position = UDim2.new(1, -102, 0, 8), BackgroundTransparency = 1, Text = "", TextColor3 = GR, Font = Enum.Font.GothamBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right}, c)
    local hit = mk("TextButton", {Size = UDim2.new(1, -24, 0, 20), Position = UDim2.new(0, 12, 0, 36), BackgroundTransparency = 1, Text = "", AutoButtonColor = false}, c)
    local bar = mk("Frame", {Size = UDim2.new(1, 0, 0, 5), Position = UDim2.new(0, 0, 0.5, -2.5), BackgroundColor3 = OFF, BorderSizePixel = 0}, hit)
    rounded(bar, 3)
    local fill = mk("Frame", {Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = AC, BorderSizePixel = 0}, bar)
    rounded(fill, 3)
    local knob = mk("Frame", {Size = UDim2.new(0, 12, 0, 12), Position = UDim2.new(0, -6, 0.5, -6), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0}, bar)
    rounded(knob, 6)
    local function ref()
        local pct = math.clamp((S[k] - lo) / (hi - lo), 0, 1)
        fill.BackgroundColor3 = AC
        fill.Size = UDim2.new(pct, 0, 1, 0)
        knob.Position = UDim2.new(pct, -6, 0.5, -6)
        val.Text = tostring(S[k]) .. (unit or "")
    end
    local function setx(x)
        local w = hit.AbsoluteSize.X
        if w > 0 then
            S[k] = math.floor(lo + (hi - lo) * math.clamp((x - hit.AbsolutePosition.X) / w, 0, 1) + 0.5)
            ref()
        end
    end
    local drag = false
    on(hit.InputBegan, function(i) if is_press(i) then drag = true setx(i.Position.X) end end)
    on(UIS.InputChanged, function(i) if drag and is_move(i) then setx(i.Position.X) end end)
    on(UIS.InputEnded, function(i) if is_press(i) then drag = false end end)
    refreshers[#refreshers + 1] = ref
    ref()
end
local function button(parent, t)
    local c = card_mk(parent, t, 40, true)
    c.Text = t
    c.TextXAlignment = Enum.TextXAlignment.Left
    mk("UIPadding", {PaddingLeft = UDim.new(0, 12)}, c)
    mk("TextLabel", {Size = UDim2.new(0, 14, 0, 14), Position = UDim2.new(1, -20, 0.5, -7), BackgroundTransparency = 1, Text = "›", TextColor3 = GR, Font = Enum.Font.GothamBold, TextSize = 14}, c)
    return c
end

-- ===== содержимое вкладок =====
local T = tabframes
-- ШЕРИФ
head(T[1], "ШЕРИФ")
toggle(T[1], "Аимбот", "aim", "наводит камеру на цель")
cycle(T[1], "Цель", "tmode", {"Маньяк", "Ближайший"}, "кого считать целью")
slider(T[1], "FOV", "fov", 20, 600, "радиус поиска цели", "")
toggle(T[1], "Трек пули (лучи)", "bt", "лучи выстрелов ведёт в цель")
toggle(T[1], "Трек: Mouse.Hit", "bm", "подменяет прицел мыши")
toggle(T[1], "Трек: Remotes", "br", "переписывает выстрел-ремоут в цель")
slider(T[1], "Скорость пули", "speed", 100, 5000, "для упреждения пули", "")
slider(T[1], "Мин. длина луча", "minlen", 1, 300, "мелкие лучи игнорируются", "")
toggle(T[1], "Авто-подбор пистолета", "gunpick", "сам возьмёт GunDrop погибшего шерифа")
order = order + 1
local sheriff_status = mk("TextLabel", {Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, Text = "оружие: ... | цель: ... | хук: ...", TextColor3 = GR, Font = Enum.Font.Gotham, TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = order}, T[1])

-- МАНЬЯК
head(T[2], "МАНЬЯК")
toggle(T[2], "Авто-убийство", "kill", "автоматически бьёт ножом")
slider(T[2], "Радиус", "krange", 3, 30, "дальность удара", " м")
slider(T[2], "Задержка", "kdelay", 100, 1500, "пауза между ударами", " мс")
cycle(T[2], "Способ", "kmethod", {"Тач+Клик", "Клик", "Тач"}, "как наносить удар")
toggle(T[2], "Гнаться за целью", "chase", "сам бежать к жертве")

-- ESP
head(T[3], "ESP (РОЛИ)")
toggle(T[3], "ESP", "esp", "общий выключатель ESP")
toggle(T[3], "Бокс", "box", "рамка вокруг игроков")
toggle(T[3], "Имя", "name", "имя и роль над головой")
toggle(T[3], "Дистанция", "dist", "расстояние в метрах")
toggle(T[3], "Трассер", "tracer", "линия от экрана к игроку")

-- АВТОФАРМ
head(T[4], "АВТОФАРМ")
toggle(T[4], "Автофарм монет", "coins", "летит к монетам сквозь стены на скорости ходьбы")
slider(T[4], "Пауза между монетами", "cdelay", 50, 1000, "пауза после каждой монеты", " мс")
toggle(T[4], "Возвращаться на место", "creturn", "вернуться, когда монеты кончатся")
slider(T[4], "Радиус монет", "crange", 50, 5000, "макс. дистанция до монеты", "")
order = order + 1
mk("TextLabel", {Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, Text = "Фарм: летит к монетам по одной на скорости ходьбы, сквозь стены.\nКогда монеты кончатся — вернётся и будет ждать новых.", TextColor3 = GR, Font = Enum.Font.Gotham, TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = order}, T[4])

-- ИГРОКИ: телепорт к выбранному игроку
head(T[5], "ТЕЛЕПОРТ К ИГРОКУ")
order = order + 1
mk("TextLabel", {Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, Text = "Нажми на игрока — окажешься рядом с ним.\nСписок обновляется каждые 2 секунды.", TextColor3 = GR, Font = Enum.Font.Gotham, TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = order}, T[5])
local plr_rows = {}
local RU_ROLE = {innocent = "выживший", murderer = "маньяк", sheriff = "шериф", hero = "герой"}
local function rebuild_players()
    for _, r in ipairs(plr_rows) do pcall(function() r:Destroy() end) end
    plr_rows = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp then
            order = order + 1
            local role = roles[p] or "innocent"
            local row = mk("TextButton", {Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = CARD, BorderSizePixel = 0, Text = "", AutoButtonColor = false, LayoutOrder = order}, T[5])
            rounded(row, 8)
            mk("UIStroke", {Color = CARD2, Thickness = 1}, row)
            local d = mk("Frame", {Size = UDim2.new(0, 8, 0, 8), Position = UDim2.new(0, 12, 0.5, -4), BackgroundColor3 = COL[role] or AC, BorderSizePixel = 0}, row)
            rounded(d, 4)
            mk("TextLabel", {Size = UDim2.new(1, -74, 0, 16), Position = UDim2.new(0, 28, 0, 5), BackgroundTransparency = 1, Text = p.Name, TextColor3 = WH, Font = Enum.Font.Gotham, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd}, row)
            mk("TextLabel", {Size = UDim2.new(1, -74, 0, 14), Position = UDim2.new(0, 28, 0, 24), BackgroundTransparency = 1, Text = RU_ROLE[role] or role, TextColor3 = GR, Font = Enum.Font.Gotham, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left}, row)
            mk("TextLabel", {Size = UDim2.new(0, 34, 0, 44), Position = UDim2.new(1, -40, 0, 0), BackgroundTransparency = 1, Text = "→", TextColor3 = GR, Font = Enum.Font.GothamBold, TextSize = 18}, row)
            plr_rows[#plr_rows + 1] = row
            -- телепорт: только по чистому тапу (Activated), скролл не срабатывает
            on(row.Activated, function()
                local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
                local troot = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                if root and troot and root.Parent and troot.Parent then
                    pcall(function() root.CFrame = troot.CFrame * CFrame.new(0, 0, 3) end)
                    note("телепорт: " .. p.Name)
                else
                    note("игрок не найден")
                end
            end)
        end
    end
end
task.spawn(function()
    while not dead do
        if tabframes[5].Visible then pcall(rebuild_players) end
        task.wait(2)
    end
end)

-- ОТЛАДКА
head(T[6], "ОТЛАДКА")
toggle(T[6], "Лог выстрелов", "log", "пишет лучи и ремоуты")
order = order + 1
local logbox = mk("TextLabel", {Size = UDim2.new(1, 0, 0, 150), BackgroundColor3 = CARD, BorderSizePixel = 0, Text = "лог выключен", TextColor3 = WH, Font = Enum.Font.Code, TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = order}, T[6])
rounded(logbox, 8)
local copy_btn = button(T[6], "Копировать лог (и очистить)")
on(copy_btn.MouseButton1Click, function()
    local txt = log_text()
    if setclipboard then pcall(setclipboard, txt) end
    note("лог скопирован")
    logs = {}
    lidx = {}
end)
order = order + 1
local status = mk("TextLabel", {Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, Text = "Хук: ожидание", TextColor3 = GR, Font = Enum.Font.Gotham, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = order}, T[6])

-- ТЕМА (настройки)
head(T[7], "ЦВЕТ ТЕМЫ")
local swatches = {}
for i, th in ipairs(THEMES) do
    local c = card_mk(T[7], "Тема " .. th.name, 40, true)
    mk("TextLabel", {Size = UDim2.new(1, -56, 0, 16), Position = UDim2.new(0, 12, 0.5, -8), BackgroundTransparency = 1, Text = th.name, TextColor3 = WH, Font = Enum.Font.Gotham, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left}, c)
    local sw = mk("Frame", {Size = UDim2.new(0, 20, 0, 20), Position = UDim2.new(1, -32, 0.5, -10), BackgroundColor3 = th.c, BorderSizePixel = 0}, c)
    rounded(sw, 10)
    local st = mk("UIStroke", {Color = Color3.new(1, 1, 1), Thickness = 0}, c)
    swatches[i] = {st = st, c = th.c}
    on(c.MouseButton1Click, function()
        cur_theme = i
        setAccent(th.c)
        note("тема: " .. th.name)
    end)
end
local function restyle_swatches_fn()
    for i, sw in ipairs(swatches) do
        sw.st.Thickness = (i == cur_theme) and 2 or 0
    end
end
restyle_swatches = restyle_swatches_fn
restyle_swatches_fn()
order = order + 1
mk("TextLabel", {Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, Text = "Клавиша меню открывает/скрывает окно.\nЦвет применяется к обводке и акцентам.", TextColor3 = GR, Font = Enum.Font.Gotham, TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = order}, T[7])
local unload = button(T[7], "Выгрузить скрипт")

-- поиск по карточкам
local function apply_search()
    local q = search.Text
    q = (q ~= "") and q:lower() or nil
    for _, data in pairs(tabdata) do
        for _, sec in ipairs(data.sections) do
            local any = false
            for _, cd in ipairs(sec.cards) do
                local vis = (q == nil) or (cd.label:lower():find(q, 1, true) ~= nil)
                cd.card.Visible = vis
                if vis then any = true end
            end
            sec.hdr.Visible = (q == nil) or any
        end
    end
end
on(search:GetPropertyChangedSignal("Text"), apply_search)

on(UIS.InputBegan, function(i) if i.KeyCode == menu_key then show(not main.Visible) end end)
set_tab(1)

-- drag by the top bar (left part only)
local dragging, d0, p0 = false, Vector2.new(0, 0), main.Position
on(dragzone.InputBegan, function(i)
    if is_press(i) then
        dragging = true
        d0 = Vector2.new(i.Position.X, i.Position.Y)
        p0 = main.Position
    end
end)
on(UIS.InputChanged, function(i)
    if dragging and is_move(i) then
        local d = Vector2.new(i.Position.X, i.Position.Y) - d0
        main.Position = UDim2.new(p0.X.Scale, p0.X.Offset + d.X, p0.Y.Scale, p0.Y.Offset + d.Y)
    end
end)
on(UIS.InputEnded, function(i) if is_press(i) then dragging = false end end)
note("UI готов")

-- ===== tools and roles =====
-- role detection by tools: a "knife" tool = murderer, a "gun" tool = sheriff or hero.
-- Hero = gun holder who is not the sheriff recorded at the start of the round.
local KNIFE_W = {"knife", "knif", "machete", "axe", "saw", "cleaver", "dagger", "katana", "scythe", "blade", "shiv", "karambit", "bayonet", "bat", "club", "hammer", "pickaxe", "sickle", "harvest"}
local GUN_W = {"gun", "revolver", "blaster", "pistol", "luger", "colt", "deagle", "desert", "sniper", "shotgun", "rifle", "scar", "minigun", "uzi", "glock", "smg", "cannon", "crossbow", "bow", "torcher", "flamethrower", "laser", "usp", "ak", "ar", "mp", "vulcan", "pyre", "revolter"}
local function kind_of(tool)
    local n = tool.Name:lower()
    for _, w in ipairs(KNIFE_W) do if n:find(w, 1, true) then return "knife" end end
    for _, w in ipairs(GUN_W) do if n:find(w, 1, true) then return "gun" end end
    return nil
end
local function held(kind) -- tool of that kind in my hands
    local c = lp.Character
    if not c then return nil end
    for _, ch in ipairs(c:GetChildren()) do
        if ch:IsA("Tool") and kind_of(ch) == kind then return ch end
    end
    return nil
end
local function owned(kind) -- in my hands or in my backpack
    local t = held(kind)
    if t then return t end
    local bp = lp:FindFirstChildOfClass("Backpack")
    if bp then
        for _, ch in ipairs(bp:GetChildren()) do
            if ch:IsA("Tool") and kind_of(ch) == kind then return ch end
        end
    end
    return nil
end
local function tool_kinds(p)
    local knife, gun = false, false
    local function look(cont)
        if not cont then return end
        for _, ch in ipairs(cont:GetChildren()) do
            if ch:IsA("Tool") then
                local k = kind_of(ch)
                if k == "knife" then knife = true elseif k == "gun" then gun = true end
            end
        end
    end
    look(p.Character)
    look(p:FindFirstChildOfClass("Backpack"))
    return knife, gun
end

local murderer_p, sheriff_p, sheriff_live, hero_p = nil, nil, nil, nil
local my_role = "innocent"
local my_tools = "-"
local no_knife_since = os.clock()
local function scan_roles()
    local now = os.clock()
    local new_roles = {}
    local any_knife = false
    local guns = {}
    murderer_p = nil
    for _, p in ipairs(Players:GetPlayers()) do
        local k, g = tool_kinds(p)
        if k then
            any_knife = true
            murderer_p = p
            new_roles[p] = "murderer"
        elseif g then
            guns[#guns + 1] = p
        end
    end
    -- the round is over when nobody has a knife for 4 s: forget the sheriff
    if any_knife then
        no_knife_since = now
    elseif now - no_knife_since > 4 then
        sheriff_p = nil
    end
    if not sheriff_p and any_knife and #guns > 0 then sheriff_p = guns[1] end
    sheriff_live, hero_p = nil, nil
    for _, p in ipairs(guns) do
        if p == sheriff_p then
            new_roles[p] = "sheriff"
            sheriff_live = p
        else
            new_roles[p] = "hero"
            hero_p = p
        end
    end
    roles = new_roles
    my_role = roles[lp] or "innocent"
    -- my tools, for the status line
    local names = {}
    local function list(cont)
        if not cont then return end
        for _, ch in ipairs(cont:GetChildren()) do
            if ch:IsA("Tool") then names[#names + 1] = ch.Name end
        end
    end
    list(lp.Character)
    list(lp:FindFirstChildOfClass("Backpack"))
    my_tools = #names > 0 and table.concat(names, ",") or "-"
end

-- ===== targeting =====
-- aim part: root, else head, else primary part; dead players are skipped
local function part_of(p)
    local c = p.Character
    if not c then return nil end
    local hum = c:FindFirstChildOfClass("Humanoid")
    if hum and hum.Health <= 0 then return nil end
    return c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("Head") or c.PrimaryPart
end
-- FOV center: screen center on touch devices or locked mouse, else the cursor
local function anchor(cam)
    if UIS.MouseBehavior == Enum.MouseBehavior.LockCenter or (UIS.TouchEnabled and not UIS.MouseEnabled) then
        return cam.ViewportSize / 2
    end
    local ok, l = pcall(function() return UIS:GetMouseLocation() end)
    if ok and typeof(l) == "Vector2" and (l.X ~= 0 or l.Y ~= 0) then return l end
    return cam.ViewportSize / 2
end
-- sheriff target: the murderer (tmode 1) or the nearest player to the cursor (tmode 2), inside the FOV circle
local function target_part(cam)
    local a = anchor(cam)
    if S.tmode == 1 then
        -- трек/аим: маньяк — цель всегда, даже если он вне экрана и вне FOV
        local p = murderer_p
        if not p or p == lp then return nil end
        return part_of(p)
    end
    local best, best_d = nil, S.fov
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp then
            local part = part_of(p)
            if part then
                local sp, vis = cam:WorldToViewportPoint(part.Position)
                if vis then
                    local d = (Vector2.new(sp.X, sp.Y) - a).Magnitude
                    if d < best_d then best_d = d best = part end
                end
            end
        end
    end
    return best
end

-- ===== line of sight =====
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
rp.IgnoreWater = true
local function visible(origin, part)
    rp.FilterDescendantsInstances = lp.Character and {lp.Character} or {}
    local res = workspace:Raycast(origin, part.Position - origin, rp)
    if not res then return true end
    local model = part:FindFirstAncestorOfClass("Model")
    return model ~= nil and res.Instance:IsDescendantOf(model)
end

-- ===== murderer: auto kill in range, no kills through walls =====
local kill_goal, kill_moving, kill_info, last_kill = nil, false, "off", 0
local function kill_step(now)
    kill_goal = nil
    if my_role ~= "murderer" then
        kill_info = "вы не маньяк"
        return
    end
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root or hum.Health <= 0 then
        kill_info = "нет персонажа"
        return
    end
    local rng = S.krange / 0.28 -- meters to studs
    local best, bd = nil, rng
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp then
            local part = part_of(p)
            if part then
                local d = (part.Position - root.Position).Magnitude
                if d < bd and visible(root.Position, part) then bd = d best = part end
            end
        end
    end
    if not best then
        kill_info = "нет цели в радиусе"
        return
    end
    kill_info = (best.Parent and best.Parent.Name or "?") .. " " .. math.floor(bd * 0.28) .. "м"
    local knife = held("knife")
    if not knife then
        local own = owned("knife")
        if own then pcall(function() hum:EquipTool(own) end) end
        return
    end
    -- optional: run to the target until within stab range
    if S.chase and bd > 6 then kill_goal = best.Position end
    if now - last_kill < S.kdelay / 1000 then return end
    last_kill = now
    local tp = best.Position
    pcall(function() root.CFrame = CFrame.lookAt(root.Position, Vector3.new(tp.X, root.Position.Y, tp.Z)) end)
    if S.kmethod ~= 3 then
        pcall(function() knife:Activate() end)
    end
    if S.kmethod ~= 2 and firetouchinterest then
        local handle = knife:FindFirstChild("Handle")
        local model = best.Parent
        if handle and model then
            for _, nm in ipairs({"HumanoidRootPart", "Head"}) do
                local tpart = model:FindFirstChild(nm)
                if tpart then
                    pcall(function()
                        firetouchinterest(handle, tpart, 0)
                        firetouchinterest(handle, tpart, 1)
                    end)
                end
            end
        end
    end
end
-- walks toward kill_goal every frame, releases control when there is none
local function kill_drive()
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root then return end
    if kill_goal then
        local d = Vector3.new(kill_goal.X - root.Position.X, 0, kill_goal.Z - root.Position.Z)
        kill_moving = true
        if d.Magnitude > 0.5 then hum:Move(d.Unit, false) else hum:Move(Vector3.zero, false) end
    elseif kill_moving then
        kill_moving = false
        hum:Move(Vector3.zero, false)
    end
end

-- ===== bullet track (sheriff, active only while the gun is in my hands) =====
-- lead point = position + velocity * (distance / bullet speed)
local function lead(o)
    local t = btarget
    if not t or not t.Parent then return nil end
    local tp = t.Position
    return tp + t.AssemblyLinearVelocity * ((tp - o).Magnitude / math.max(S.speed, 1))
end
-- shot must start near the camera or my character
local function near(o)
    local cam = workspace.CurrentCamera
    local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    return (cam and (o - cam.CFrame.Position).Magnitude <= 60) or (root and (o - root.Position).Magnitude <= 60)
end
local RM = {Raycast = true, FindPartOnRay = true, FindPartOnRayWithIgnoreList = true, FindPartOnRayWithWhitelist = true}
local function ray_parts(m, a)
    if m == "Raycast" then return a[1], a[2] end
    local ray = a[1]
    if typeof(ray) == "Ray" then return ray.Origin, ray.Direction end
    return nil, nil
end
local function redirect(m, a)
    local o, d = ray_parts(m, a)
    if typeof(o) ~= "Vector3" or typeof(d) ~= "Vector3" then return nil end
    if not btarget or not btarget.Parent or d.Magnitude < S.minlen or not near(o) then return nil end
    local p = lead(o)
    if not p then return nil end
    local v = p - o
    if v.Magnitude < 0.001 then return nil end
    local nd = v.Unit * math.max(d.Magnitude, v.Magnitude + 5)
    if m == "Raycast" then a[2] = nd else a[1] = Ray.new(o, nd) end
    return a
end
-- remote args: unit vector = direction, far vector in view = hit point, near CFrame = aim origin
local function fix(v, cam, depth)
    local tv = typeof(v)
    local cp = cam.CFrame.Position
    if tv == "Vector3" then
        if math.abs(v.Magnitude - 1) < 0.02 then
            local p = lead(cp)
            if p then return (p - cp).Unit, true end
        elseif (v - cp).Magnitude > 25 and (v - cp).Unit:Dot(cam.CFrame.LookVector) > 0.6 then
            local p = lead(cp)
            if p then return p, true end
        end
    elseif tv == "CFrame" then
        if (v.Position - cp).Magnitude <= 30 then
            local p = lead(v.Position)
            if p and (p - v.Position).Magnitude > 0.5 then return CFrame.lookAt(v.Position, p), true end
        end
    elseif tv == "table" and depth < 2 then
        local copy, ch = {}, false
        for k, x in pairs(v) do
            local nv, c = fix(x, cam, depth + 1)
            copy[k] = nv
            if c then ch = true end
        end
        if ch then return copy, true end
    end
    return v, false
end
-- стреляющие ремоуты (в MM2 пистолет шерифа бьёт через RemoteEvent вроде ShootGun)
local SHOOT_W = {"shoot", "gun", "bullet", "fire", "weapon", "snipe", "attack"}
local function shooty(name)
    if typeof(name) ~= "string" then return false end
    local n = name:lower()
    for _, w in ipairs(SHOOT_W) do if n:find(w, 1, true) then return true end end
    return false
end
local function fix_remote(a, aggr)
    local cam = workspace.CurrentCamera
    if not cam or not btarget or not btarget.Parent then return nil end
    local cp = cam.CFrame.Position
    local p = lead(cp)
    if not p then return nil end
    local changed = false
    for i = 1, a.n do
        local v = a[i]
        local tv = typeof(v)
        if aggr then
            -- стреляющий ремоут: позицию/направление переписываем в цель без оглядки на прицел
            if tv == "Vector3" then
                if math.abs(v.Magnitude - 1) < 0.02 then
                    a[i] = (p - cp).Unit changed = true
                elseif (v - cp).Magnitude > 10 then
                    a[i] = p changed = true
                end
            elseif tv == "CFrame" and (v.Position - cp).Magnitude <= 60 then
                a[i] = CFrame.lookAt(v.Position, p) changed = true
            end
        else
            local nv, c = fix(v, cam, 0)
            if c then a[i] = nv changed = true end
        end
    end
    if not changed then return nil end
    -- a shot-like call: also point the hit part at the target
    for i = 1, a.n do
        local v = a[i]
        if typeof(v) == "Instance" and v:IsA("BasePart") and not (lp.Character and v:IsDescendantOf(lp.Character)) then
            a[i] = btarget
        end
    end
    return a
end

local function describe(v)
    local t = typeof(v)
    if t == "Vector3" then return string.format("V3(%.1f)", v.Magnitude) end
    if t == "Instance" then return v.ClassName end
    return t
end
local function log_ray(m, a)
    local o, d = ray_parts(m, a)
    if typeof(o) == "Vector3" and typeof(d) == "Vector3" and near(o) then
        logset(m, string.format("%s len=%.0f", m, d.Magnitude))
    end
end
local function log_remote(self, m, a)
    local parts = {}
    for i = 1, math.min(a.n, 6) do parts[i] = describe(a[i]) end
    logset("R:" .. self.Name, self.Name .. "(" .. table.concat(parts, ",") .. ")")
end

local ncc = newcclosure or function(f) return f end
local chk = checkcaller or function() return false end
local mt, old_nc, new_nc, old_rc, old_ix, new_ix
local mouse = lp:GetMouse()

local function unlock() if setreadonly then setreadonly(mt, false) elseif make_writeable then make_writeable(mt) end end
local function lock() if setreadonly then setreadonly(mt, true) end end

local nc_ok = pcall(function()
    assert(getrawmetatable and getnamecallmethod, "missing api")
    mt = getrawmetatable(game)
    old_nc = mt.__namecall
    new_nc = ncc(function(self, ...)
        local m = getnamecallmethod()
        local r = nil
        if not dead and not chk() then
            if RM[m] and self == workspace then
                local a = table.pack(...)
                if S.log then pcall(log_ray, m, a) end
                if S.bt then
                    local ok, res = pcall(redirect, m, a)
                    if ok then r = res end
                end
            elseif m == "FireServer" or m == "InvokeServer" then
                local a = table.pack(...)
                if S.log then pcall(log_remote, self, m, a) end
                if S.br then
                    local aggr = shooty(self.Name)
                    local ok, res = pcall(fix_remote, a, aggr)
                    if ok and res then
                        if S.log then logset("трек:" .. self.Name, self.Name .. ": аргументы → цель") end
                        r = res
                    end
                end
            end
        end
        if setnamecallmethod then setnamecallmethod(m) end
        if r then return old_nc(self, table.unpack(r, 1, r.n)) end
        return old_nc(self, ...)
    end)
    unlock()
    mt.__namecall = new_nc
    lock()
end)

local rc_ok = pcall(function()
    assert(hookfunction, "missing hookfunction")
    local orig
    orig = hookfunction(workspace.Raycast, ncc(function(self, ...)
        if S.bt and not dead and self == workspace and not chk() then
            local ok, res = pcall(redirect, "Raycast", table.pack(...))
            if ok and res then return orig(self, table.unpack(res, 1, res.n)) end
        end
        return orig(self, ...)
    end))
    old_rc = orig
end)

-- Mouse.Hit / Mouse.Target hook, installed lazily the first time the toggle is on
local ix_state = "off"
local function install_index()
    if new_ix then return end
    local ok = pcall(function()
        mt = mt or getrawmetatable(game)
        old_ix = mt.__index
        new_ix = ncc(function(self, k)
            if S.bm and not dead and btarget and self == mouse and (k == "Hit" or k == "Target") and not chk() then
                local cam = workspace.CurrentCamera
                local p = cam and lead(cam.CFrame.Position)
                if p then
                    if k == "Hit" then return CFrame.new(p) end
                    return btarget
                end
            end
            return old_ix(self, k)
        end)
        unlock()
        mt.__index = new_ix
        lock()
    end)
    ix_state = ok and "OK" or "FAIL"
    if not ok then new_ix = nil end
    status.Text = "Хук: ns " .. (nc_ok and "OK" or "FAIL") .. " | rc " .. (rc_ok and "OK" or "FAIL") .. " | ix " .. ix_state
end
status.Text = "Хук: ns " .. (nc_ok and "OK" or "FAIL") .. " | rc " .. (rc_ok and "OK" or "FAIL") .. " | ix off"
note("хуки: ns " .. (nc_ok and "OK" or "FAIL") .. ", rc " .. (rc_ok and "OK" or "FAIL"))

-- ===== ESP (Drawing API), colored by role =====
local has_draw = false
pcall(function() has_draw = Drawing.new ~= nil end)
local function mkd(cls, props)
    local d = Drawing.new(cls)
    d.Color = AC
    d.Visible = false
    for k, v in pairs(props) do d[k] = v end
    return d
end
local function esp_new(p)
    local o = {
        box = mkd("Square", {Thickness = 1, Filled = false}),
        name = mkd("Text", {Size = 14, Center = true, Outline = true}),
        dist = mkd("Text", {Size = 13, Center = true, Outline = true}),
        tracer = mkd("Line", {Thickness = 1}),
    }
    espo[p] = o
    return o
end
local function esp_hide(o)
    o.box.Visible = false
    o.name.Visible = false
    o.dist.Visible = false
    o.tracer.Visible = false
end
local function esp_free(p)
    local o = espo[p]
    if o then
        for _, d in pairs(o) do
            pcall(function() if d.Remove then d:Remove() else d:Destroy() end end)
        end
        espo[p] = nil
    end
end
local function esp_update(cam)
    local vp = cam.ViewportSize
    local cp = cam.CFrame.Position
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp then
            local o = espo[p] or esp_new(p)
            local drawn = false
            local part = S.esp and part_of(p)
            if part then
                local t = cam:WorldToViewportPoint(part.Position + Vector3.new(0, 2.8, 0))
                local b = cam:WorldToViewportPoint(part.Position - Vector3.new(0, 3.2, 0))
                if t.Z > 0 and b.Z > 0 then
                    drawn = true
                    local role = roles[p] or "innocent"
                    local col = COL[role]
                    local ty, by = math.min(t.Y, b.Y), math.max(t.Y, b.Y)
                    local h = by - ty
                    local w = h * 0.55
                    local cx = (t.X + b.X) / 2
                    o.box.Color = col
                    o.box.Size = Vector2.new(w, h)
                    o.box.Position = Vector2.new(cx - w / 2, ty)
                    o.box.Visible = S.box
                    o.name.Color = col
                    o.name.Text = p.Name .. " [" .. role .. "]"
                    o.name.Position = Vector2.new(cx, ty - 16)
                    o.name.Visible = S.name
                    o.dist.Color = col
                    o.dist.Text = tostring(math.floor((cp - part.Position).Magnitude * 0.28 + 0.5)) .. "м"
                    o.dist.Position = Vector2.new(cx, by + 2)
                    o.dist.Visible = S.dist
                    o.tracer.Color = col
                    o.tracer.From = Vector2.new(vp.X / 2, vp.Y)
                    o.tracer.To = Vector2.new(cx, by)
                    o.tracer.Visible = S.tracer
                end
            end
            if not drawn then esp_hide(o) end
        end
    end
end

-- FOV circle (visible while a sheriff feature is on and the gun is in hand)
local fovc = nil
if has_draw then
    pcall(function() fovc = mkd("Circle", {Thickness = 1, NumSides = 48, Filled = false}) end)
end

-- ===== cleanup =====
local function cleanup()
    if dead then return end
    dead = true
    btarget = nil
    pcall(function() RunService:UnbindFromRenderStep("ArchangelLoop") end)
    -- release the walk control
    kill_goal = nil
    pcall(kill_drive)
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    conns = {}
    for p in pairs(espo) do esp_free(p) end
    if fovc then pcall(function() if fovc.Remove then fovc:Remove() else fovc:Destroy() end end) end
    -- hooks also check `dead`, so they pass through even if restoring fails
    pcall(function()
        if mt and new_nc and mt.__namecall == new_nc then
            unlock()
            mt.__namecall = old_nc
            lock()
        end
        if mt and new_ix and mt.__index == new_ix then
            unlock()
            mt.__index = old_ix
            lock()
        end
    end)
    if old_rc and restorefunction then pcall(restorefunction, workspace.Raycast) end
    pcall(function() gui:Destroy() end)
    if env.ARCHANGEL_CLEANUP == cleanup then env.ARCHANGEL_CLEANUP = nil end
end
env.ARCHANGEL_CLEANUP = cleanup
on(unload.MouseButton1Click, cleanup)
on(Players.PlayerRemoving, function(p)
    if p == lp then cleanup() else esp_free(p) end
end)
pcall(function() game:BindToClose(cleanup) end)

-- ===== авто-подбор пистолета и автофарм монет (MM2: GunDrop / CoinContainer) =====
local function my_root()
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if hum and root and hum.Health > 0 then return root end
    return nil
end

-- --- подбор пистолета: в MM2 после смерти шерифа в workspace появляется GunDrop ---
local last_deep = 0
local function gundrop_part(now)
    local d = workspace:FindFirstChild("GunDrop") or workspace:FindFirstChild("DroppedGun")
    if not d then
        -- глубокий поиск не чаще раза в 2 с: GunDrop бывает завёрнут в модель карты
        if now - last_deep < 2 then return nil end
        last_deep = now
        d = workspace:FindFirstChild("GunDrop", true) or workspace:FindFirstChild("DroppedGun", true)
    end
    if not d then return nil end
    if d:IsA("BasePart") then return d end
    if d:IsA("Tool") then return d:FindFirstChild("Handle") or d:FindFirstChildOfClass("BasePart") end
    return d:FindFirstChildOfClass("BasePart") or d.PrimaryPart
end

local function try_pick_gun()
    if not S.gunpick or owned("gun") or my_role == "murderer" then return end
    local root = my_root()
    if not root then return end
    local part = gundrop_part(os.clock())
    if not part then return end
    -- 1) дистанционное касание: работает через стены на любом расстоянии
    if firetouchinterest then
        for _ = 1, 8 do
            if owned("gun") then break end
            pcall(function()
                firetouchinterest(part, root, 0)
                firetouchinterest(part, root, 1)
            end)
            task.wait(0.06)
        end
    end
    -- 2) если не взял: короткий подлёт к пистолету
    if not owned("gun") and root.Parent then
        local saved = root.CFrame
        pcall(function() root.CFrame = CFrame.new(part.Position + Vector3.new(0, 2, 0)) end)
        for _ = 1, 12 do
            task.wait(0.08)
            if owned("gun") or not root.Parent then break end
            if firetouchinterest then
                pcall(function() firetouchinterest(part, root, 0) firetouchinterest(part, root, 1) end)
            end
        end
        if root.Parent then pcall(function() root.CFrame = saved end) end
    end
    if owned("gun") then note("пистолет подобран") end
end

-- мгновенная реакция на появление пистолета в workspace + периодическая проверка
on(workspace.ChildAdded, function(ch)
    task.defer(function()
        local ok = typeof(ch) == "Instance" and (ch.Name == "GunDrop" or ch.Name == "DroppedGun"
            or (ch:IsA("Tool") and kind_of(ch) == "gun"))
        if ok then try_pick_gun() end
    end)
end)
task.spawn(function()
    while not dead do
        task.wait(0.5)
        pcall(try_pick_gun)
    end
end)

-- --- монеты MM2: лежат в контейнере CoinContainer (внутри модели карты) ---
local coin_box, box_seen = nil, 0
local function coin_list(now)
    if coin_box and coin_box.Parent then return coin_box:GetChildren() end
    coin_box = nil
    if now - box_seen < 1.5 then return nil end -- ищем контейнер не чаще раза в 1.5 с
    box_seen = now
    coin_box = workspace:FindFirstChild("CoinContainer", true)
    if coin_box then return coin_box:GetChildren() end
    return nil
end
-- запасный поиск: старые карты кладут монеты прямо в workspace
local function legacy_coins()
    local out = {}
    for _, ch in ipairs(workspace:GetChildren()) do
        local n = ch.Name:lower()
        if n:find("coin", 1, true) and ch:IsA("BasePart") then out[#out + 1] = ch end
    end
    return out
end
local function coin_part(ch)
    if ch:IsA("BasePart") then return ch end
    if ch:IsA("Model") then
        return ch.PrimaryPart or ch:FindFirstChild("Coin") or ch:FindFirstChildOfClass("BasePart")
    end
    return nil
end

-- --- полёт сквозь стены: твин корня на скорости ходьбы игрока ---
local function walk_speed()
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local s = hum and hum.WalkSpeed or 0
    if s and s > 0.5 then return s end
    return 16
end
local function fly(root, cf)
    local d = (cf.Position - root.Position).Magnitude
    if d < 2 then return nil end
    local tw = TweenService:Create(root, TweenInfo.new(d / walk_speed(), Enum.EasingStyle.Linear), {CFrame = cf})
    tw:Play()
    return tw
end

-- --- автофарм: летим к монете, касание собирает, потом следующая ---
local farm_home = nil
local farm_tw = nil
local stuck, stuck_note, farm_noted = 0, false, false
local function farm_reset()
    -- мгновенный стоп: отменяем текущий полёт и забываем точку возврата
    if farm_tw then pcall(function() farm_tw:Cancel() end) end
    farm_tw = nil
    farm_home, stuck, stuck_note, farm_noted = nil, 0, false, false
end
-- новый раунд / респавн: карта сменилась, старая точка и контейнер монет неактуальны
on(lp.CharacterAdded, function()
    farm_reset()
    coin_box = nil
end)
task.spawn(function()
    while not dead do
        task.wait(0.2)
        pcall(function()
            if not S.coins then
                -- выключили фарм: сразу стоп, никакой тяги за полкарты
                if farm_tw then pcall(function() farm_tw:Cancel() end) farm_tw = nil end
                local root = my_root()
                -- вернуться недалеко (та же карта); через полкарты после смены карты — нет
                if root and root.Parent and farm_home and S.creturn
                    and (farm_home.Position - root.Position).Magnitude < 100 then
                    local tw = fly(root, farm_home)
                    if tw then
                        farm_tw = tw
                        local t0 = os.clock()
                        while os.clock() - t0 < 20 do
                            task.wait(0.1)
                            if S.coins or dead or not root.Parent or not tw.Playing then break end
                        end
                        pcall(function() tw:Cancel() end)
                        farm_tw = nil
                    end
                end
                farm_reset()
                return
            end
            local root = my_root()
            if not root then return end
            farm_home = farm_home or root.CFrame
            local now = os.clock()
            local list = coin_list(now) or legacy_coins()
            if not farm_noted then
                farm_noted = true
                if coin_box then
                    note("фарм: контейнер монет найден, монет " .. #list)
                else
                    note("фарм: контейнер монет не найден (старая карта?)")
                end
            end
            local best, bd = nil, S.crange
            for _, ch in ipairs(list) do
                local pp = coin_part(ch)
                if pp then
                    local d = (pp.Position - root.Position).Magnitude
                    if d < bd then bd = d best = pp end
                end
            end
            if not best then
                -- монет нет: всё собрали — вернуться и ждать новых
                if farm_home and S.creturn and (farm_home.Position - root.Position).Magnitude > 3 then
                    local tw = fly(root, farm_home)
                    if tw then
                        farm_tw = tw
                        local t0 = os.clock()
                        while os.clock() - t0 < 30 do
                            task.wait(0.1)
                            if dead or not root.Parent or not tw.Playing then break end
                            local nl = coin_list(os.clock())
                            if nl and #nl > 0 then break end
                        end
                        pcall(function() tw:Cancel() end)
                        farm_tw = nil
                    end
                end
                farm_reset()
                return
            end
            -- полёт к монете сквозь стены на скорости ходьбы
            local tw = fly(root, CFrame.new(best.Position + Vector3.new(0, 1.2, 0)))
            if tw then
                farm_tw = tw
                local t0, timeout = os.clock(), bd / walk_speed() + 4
                while true do
                    task.wait(0.1)
                    if dead or not S.coins or not root.Parent or not best.Parent or not tw.Playing then break end
                    if os.clock() - t0 > timeout then break end
                end
                pcall(function() tw:Cancel() end)
                farm_tw = nil
            end
            -- страховка: прямое касание монеты корнем (только если фарм всё ещё включен)
            if S.coins and best.Parent and root.Parent then
                if firetouchinterest then
                    pcall(function()
                        firetouchinterest(best, root, 0)
                        firetouchinterest(best, root, 1)
                    end)
                else
                    pcall(function() root.CFrame = CFrame.new(best.Position) end)
                end
            end
            task.wait(math.max(S.cdelay / 1000, 0.05))
            -- монета не собирается? вероятно, мешок полон
            if best.Parent and S.coins then
                stuck = stuck + 1
                if stuck >= 4 and not stuck_note then
                    stuck_note = true
                    note("монеты не собираются — мешок полон?")
                end
            else
                stuck, stuck_note = 0, false
            end
        end)
    end
end)

-- ===== main loop: last step of the render frame =====
local last_scan, last_ui, bt_warned = 0, 0, false
pcall(function() RunService:UnbindFromRenderStep("ArchangelLoop") end)
RunService:BindToRenderStep("ArchangelLoop", Enum.RenderPriority.Last.Value, function()
    if dead then return end
    local cam = workspace.CurrentCamera
    if not cam then return end
    pcall(function()
        local now = os.clock()

        -- неоновое «переливание»: градиенты плывут, обводка круга пульсирует
        local ph = math.sin(now * 1.5)
        title_grad.Offset = Vector2.new(ph, 0)
        main_grad.Offset = Vector2.new(ph * 0.4 - 0.3, 0)
        hub_grad.Offset = Vector2.new(math.sin(now * 1.5 + 1.3), 0)
        local pulse = 0.5 + 0.5 * math.sin(now * 2.5)
        hub_stroke.Color = AC:Lerp(Color3.new(1, 1, 1), 0.25 + 0.55 * pulse)
        main_stroke.Color = AC:Lerp(Color3.new(1, 1, 1), 0.2 + 0.45 * pulse)

        if now - last_scan >= 0.25 then
            last_scan = now
            scan_roles()
        end
        local gun_in_hand = held("gun") ~= nil
        if S.bm and not new_ix then install_index() end

        -- sheriff: aimbot and bullet track act only while the gun is in my hands
        local t = nil
        if gun_in_hand and (S.aim or S.bt or S.bm or S.br) then t = target_part(cam) end
        btarget = (S.bt or S.bm or S.br) and t or nil
        -- instant aim, no smoothing
        if S.aim and t then
            cam.CFrame = CFrame.new(cam.CFrame.Position, t.Position)
            -- от третьего лица пуля летит по направлению ствола персонажа, а не камеры:
            -- разворачиваем персонажа к цели, иначе аимбот работает только в первом лице
            local r = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
            if r and r.Parent and (t.Position - r.Position).Magnitude > 2 then
                local tp = t.Position
                pcall(function()
                    r.CFrame = CFrame.new(r.Position, Vector3.new(tp.X, r.Position.Y, tp.Z))
                end)
            end
        end

        -- murderer: auto kill
        if S.kill then
            kill_step(now)
        else
            kill_goal = nil
            kill_info = "off"
        end
        kill_drive()

        if has_draw then esp_update(cam) end
        if fovc then
            fovc.Color = AC
            fovc.Visible = gun_in_hand and (S.aim or S.bt or S.bm or S.br)
            fovc.Position = anchor(cam)
            fovc.Radius = S.fov
        end

        if now - last_ui > 0.3 then
            last_ui = now
            local function nm(p) return p and p.Name or "-" end
            rstatus.Text = "М=" .. nm(murderer_p) .. "  Ш=" .. nm(sheriff_live) .. "  Г=" .. nm(hero_p)
                .. "\nты=" .. my_role .. " | инструменты: " .. my_tools
                .. "\nкилл: " .. kill_info
            -- диагностика трека пули: оружие в руках, живая цель, состояние хуков
            local gt = held("gun")
            sheriff_status.Text = "оружие: " .. (gt and gt.Name or "нет")
                .. " | цель: " .. (btarget and (btarget.Parent and btarget.Parent.Name or btarget.Name) or "нет")
                .. " | хук: ns " .. (nc_ok and "OK" or "FAIL") .. ", rc " .. (rc_ok and "OK" or "FAIL")
                .. ", ix " .. ix_state
            if S.log then
                local lt = log_text()
                logbox.Text = lt ~= "" and lt or "стреляй сейчас..."
            elseif logbox.Text ~= "лог выключен" then
                logbox.Text = "лог выключен"
            end
        end

        -- подсказка: трек включён, но нет пистолета в руках
        if (S.bt or S.bm or S.br or S.aim) and not gun_in_hand then
            if not bt_warned then
                bt_warned = true
                note("аимбот/трек: возьми пистолет в руки")
            end
        else
            bt_warned = false
        end
    end)
end)
note("работает")
end, function(e) return debug.traceback(tostring(e), 2) end)

if not main_ok then
    pcall(function() if setclipboard then setclipboard("АРХАНГЕЛ ошибка:\n" .. tostring(main_err)) end end)
    pcall(function()
        local eg = Instance.new("ScreenGui")
        eg.Name = "ArchangelError"
        eg.ResetOnSpawn = false
        eg.IgnoreGuiInset = true
        eg.DisplayOrder = 1000
        eg.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, -40, 0, 240)
        l.Position = UDim2.new(0, 20, 0, 20)
        l.BackgroundColor3 = Color3.fromRGB(12, 8, 20)
        l.TextColor3 = Color3.new(1, 1, 1)
        l.TextWrapped = true
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.TextYAlignment = Enum.TextYAlignment.Top
        l.TextSize = 14
        l.Text = "АРХАНГЕЛ ошибка:\n" .. tostring(main_err)
        l.Parent = eg
    end)
    warn("АРХАНГЕЛ error: " .. tostring(main_err))
    note("ОШИБКА, смотри экран")
end
