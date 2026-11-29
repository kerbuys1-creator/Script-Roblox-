-- Lua (Luau) | target: Roblox client, Delta executor, game: Murder Mystery 2 | runtime: Luau + executor API (Drawing, getrawmetatable, firetouchinterest) | FOX MM2 v1: role ESP, sheriff aimbot + bullet track on murderer, murderer auto kill
local function note(t)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {Title = "FOX MM2", Text = t, Duration = 4})
    end)
end
note("start")

local main_ok, main_err = xpcall(function()
if not game:IsLoaded() then game.Loaded:Wait() end
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
repeat task.wait() until Players.LocalPlayer
local lp = Players.LocalPlayer
local env = (type(getgenv) == "function" and getgenv()) or _G
if env.FOX_CLEANUP then pcall(env.FOX_CLEANUP) end

local AC = Color3.fromRGB(180, 0, 255)
local BG = Color3.fromRGB(14, 10, 22)
local PN = Color3.fromRGB(26, 18, 40)
local OFF = Color3.fromRGB(52, 42, 70)
local WH = Color3.fromRGB(235, 225, 250)
-- role colors: innocent green, murderer red, sheriff blue, hero gold
local COL = {
    innocent = Color3.fromRGB(0, 255, 80),
    murderer = Color3.fromRGB(255, 40, 40),
    sheriff = Color3.fromRGB(40, 120, 255),
    hero = Color3.fromRGB(255, 200, 0),
}
-- all features start OFF
-- tmode: 1 = murderer only, 2 = nearest to cursor; kmethod: 1 Touch+Click, 2 Click, 3 Touch
local S = {aim = false, fov = 250, tmode = 1, bt = false, bm = false, br = false, speed = 1000, minlen = 8,
    kill = false, krange = 10, kdelay = 400, kmethod = 1, chase = false,
    esp = false, box = false, name = false, dist = false, tracer = false, log = false}
local conns, espo = {}, {}
local logs, lidx = {}, {}
local dead = false
local btarget = nil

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
local function stroke(p, t) mk("UIStroke", {Color = AC, Thickness = t, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, p) end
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
local gui = mk("ScreenGui", {Name = "FoxMenu", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 999})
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
note("parent: " .. tostring(gui.Parent))

local main = mk("Frame", {Size = UDim2.new(0, 300, 0, 420), Position = UDim2.new(0.5, -150, 0.5, -210), BackgroundColor3 = BG, BorderSizePixel = 0, Active = true}, gui)
rounded(main, 8)
stroke(main, 1.5)

-- FOX reopen button, bottom-left (shown only while the menu is hidden)
local fox = mk("TextButton", {Size = UDim2.new(0, 54, 0, 30), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -12), BackgroundColor3 = BG, BorderSizePixel = 0, Text = "FOX", TextColor3 = AC, Font = Enum.Font.GothamBold, TextSize = 14, Visible = false}, gui)
rounded(fox, 6)
stroke(fox, 1.5)
local function show(v)
    main.Visible = v
    fox.Visible = not v
end
press(fox, function() show(true) end)

local top = mk("Frame", {Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = PN, BorderSizePixel = 0}, main)
rounded(top, 8)
-- drag zone does NOT cover the close button
local dragzone = mk("Frame", {Size = UDim2.new(1, -50, 1, 0), BackgroundTransparency = 1, Active = true}, top)
mk("TextLabel", {Size = UDim2.new(1, -12, 1, 0), Position = UDim2.new(0, 12, 0, 0), BackgroundTransparency = 1, Text = "FOX | MM2", TextColor3 = AC, Font = Enum.Font.GothamBold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left}, dragzone)
local close = mk("TextButton", {Size = UDim2.new(0, 50, 0, 34), Position = UDim2.new(1, -50, 0, 0), BackgroundTransparency = 1, Text = "X", TextColor3 = AC, Font = Enum.Font.GothamBold, TextSize = 18, ZIndex = 5}, top)
press(close, function() show(false) end)

local sc = mk("ScrollingFrame", {Size = UDim2.new(1, 0, 1, -34), Position = UDim2.new(0, 0, 0, 34), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = AC, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y}, main)
mk("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, sc)
mk("UIPadding", {PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)}, sc)

local order = 0
local function row(h)
    order = order + 1
    local r = mk("Frame", {Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = PN, BorderSizePixel = 0, LayoutOrder = order}, sc)
    rounded(r, 6)
    return r
end
local function head(t)
    order = order + 1
    mk("TextLabel", {Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, Text = t, TextColor3 = AC, Font = Enum.Font.GothamBold, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = order}, sc)
end
local function button(t)
    order = order + 1
    local b = mk("TextButton", {Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = PN, BorderSizePixel = 0, Text = t, TextColor3 = AC, Font = Enum.Font.GothamBold, TextSize = 13, LayoutOrder = order}, sc)
    rounded(b, 6)
    stroke(b, 1)
    return b
end
local function toggle(t, k)
    local r = row(30)
    mk("TextLabel", {Size = UDim2.new(1, -72, 1, 0), Position = UDim2.new(0, 10, 0, 0), BackgroundTransparency = 1, Text = t, TextColor3 = WH, Font = Enum.Font.Gotham, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left}, r)
    local b = mk("TextButton", {Size = UDim2.new(0, 56, 0, 22), Position = UDim2.new(1, -64, 0.5, -11), BorderSizePixel = 0, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Color3.new(1, 1, 1), AutoButtonColor = false}, r)
    rounded(b, 5)
    local function ref()
        b.Text = S[k] and "ON" or "OFF"
        b.BackgroundColor3 = S[k] and AC or OFF
    end
    on(b.MouseButton1Click, function() S[k] = not S[k] ref() end)
    ref()
end
-- cycles through a list of options, S[k] is the option index
local function cycle(t, k, opts)
    local r = row(30)
    mk("TextLabel", {Size = UDim2.new(1, -112, 1, 0), Position = UDim2.new(0, 10, 0, 0), BackgroundTransparency = 1, Text = t, TextColor3 = WH, Font = Enum.Font.Gotham, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left}, r)
    local b = mk("TextButton", {Size = UDim2.new(0, 92, 0, 22), Position = UDim2.new(1, -100, 0.5, -11), BackgroundColor3 = AC, BorderSizePixel = 0, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Color3.new(1, 1, 1), AutoButtonColor = false}, r)
    rounded(b, 5)
    local function ref() b.Text = opts[S[k]] end
    on(b.MouseButton1Click, function() S[k] = S[k] % #opts + 1 ref() end)
    ref()
end
local function slider(t, k, lo, hi)
    local r = row(48)
    local tl = mk("TextLabel", {Size = UDim2.new(1, -20, 0, 20), Position = UDim2.new(0, 10, 0, 3), BackgroundTransparency = 1, TextColor3 = WH, Font = Enum.Font.Gotham, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left}, r)
    local hit = mk("TextButton", {Size = UDim2.new(1, -20, 0, 20), Position = UDim2.new(0, 10, 0, 24), BackgroundTransparency = 1, Text = "", AutoButtonColor = false}, r)
    local bar = mk("Frame", {Size = UDim2.new(1, 0, 0, 6), Position = UDim2.new(0, 0, 0.5, -3), BackgroundColor3 = OFF, BorderSizePixel = 0}, hit)
    rounded(bar, 3)
    local fill = mk("Frame", {Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = AC, BorderSizePixel = 0}, bar)
    rounded(fill, 3)
    local function ref()
        fill.Size = UDim2.new(math.clamp((S[k] - lo) / (hi - lo), 0, 1), 0, 1, 0)
        tl.Text = t .. ": " .. tostring(S[k])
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
    ref()
end

-- second way to hide the menu, first item in the list
local hide_btn = button("Hide menu")
press(hide_btn, function() show(false) end)

head("ROLES (live)")
order = order + 1
local rstatus = mk("TextLabel", {Size = UDim2.new(1, 0, 0, 58), BackgroundTransparency = 1, Text = "scanning...", TextColor3 = Color3.fromRGB(160, 140, 190), Font = Enum.Font.Gotham, TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = order}, sc)

head("SHERIFF")
toggle("Aimbot", "aim")
cycle("Target", "tmode", {"Murderer", "Nearest"})
slider("FOV", "fov", 20, 600)
toggle("Bullet Track (rays)", "bt")
toggle("BT: Mouse.Hit", "bm")
toggle("BT: Remotes (guess)", "br")
slider("Bullet Speed", "speed", 100, 5000)
slider("Min ray length", "minlen", 1, 300)
order = order + 1
local status = mk("TextLabel", {Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, Text = "Hook: pending", TextColor3 = Color3.fromRGB(160, 140, 190), Font = Enum.Font.Gotham, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = order}, sc)

head("MURDERER")
toggle("Auto Kill", "kill")
slider("Kill range (m)", "krange", 3, 30)
slider("Kill delay ms", "kdelay", 100, 1500)
cycle("Kill method", "kmethod", {"Touch+Click", "Click", "Touch"})
toggle("Chase target", "chase")

head("ESP (roles)")
toggle("ESP", "esp")
toggle("Box", "box")
toggle("Name", "name")
toggle("Distance", "dist")
toggle("Tracer", "tracer")

head("DEBUG")
toggle("Shot log", "log")
order = order + 1
local logbox = mk("TextLabel", {Size = UDim2.new(1, 0, 0, 150), BackgroundColor3 = PN, BorderSizePixel = 0, Text = "log off", TextColor3 = WH, Font = Enum.Font.Code, TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = order}, sc)
rounded(logbox, 6)
local copy_btn = button("Copy log (and clear)")
on(copy_btn.MouseButton1Click, function()
    local txt = log_text()
    if setclipboard then pcall(setclipboard, txt) end
    note("log copied")
    logs = {}
    lidx = {}
end)
local unload = button("Unload script")

on(UIS.InputBegan, function(i) if i.KeyCode == Enum.KeyCode.RightShift then show(not main.Visible) end end)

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
note("UI ok")

-- ===== tools and roles =====
-- role detection by tools: a "knife" tool = murderer, a "gun" tool = sheriff or hero.
-- Hero = gun holder who is not the sheriff recorded at the start of the round.
local function kind_of(tool)
    local n = tool.Name:lower()
    if n:find("knife", 1, true) then return "knife" end
    if n:find("gun", 1, true) or n:find("revolver", 1, true) then return "gun" end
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

local roles = {}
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
        local p = murderer_p
        if not p or p == lp then return nil end
        local part = part_of(p)
        if not part then return nil end
        local sp, vis = cam:WorldToViewportPoint(part.Position)
        if vis and (Vector2.new(sp.X, sp.Y) - a).Magnitude <= S.fov then return part end
        return nil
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
        kill_info = "you are not murderer"
        return
    end
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root or hum.Health <= 0 then
        kill_info = "no character"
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
        kill_info = "no target in range"
        return
    end
    kill_info = (best.Parent and best.Parent.Name or "?") .. " " .. math.floor(bd * 0.28) .. "m"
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
    return (cam and (o - cam.CFrame.Position).Magnitude <= 30) or (root and (o - root.Position).Magnitude <= 30)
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
local function fix_remote(a)
    local cam = workspace.CurrentCamera
    if not cam or not btarget or not btarget.Parent then return nil end
    local changed = false
    for i = 1, a.n do
        local nv, c = fix(a[i], cam, 0)
        if c then a[i] = nv changed = true end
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
                    local ok, res = pcall(fix_remote, a)
                    if ok then r = res end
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
    status.Text = "Hook: ns " .. (nc_ok and "OK" or "FAIL") .. " | rc " .. (rc_ok and "OK" or "FAIL") .. " | ix " .. ix_state
end
status.Text = "Hook: ns " .. (nc_ok and "OK" or "FAIL") .. " | rc " .. (rc_ok and "OK" or "FAIL") .. " | ix off"
note("hooks: ns " .. (nc_ok and "OK" or "FAIL") .. ", rc " .. (rc_ok and "OK" or "FAIL"))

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
                    o.dist.Text = tostring(math.floor((cp - part.Position).Magnitude * 0.28 + 0.5)) .. "m"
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
    pcall(function() RunService:UnbindFromRenderStep("FoxLoop") end)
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
    if env.FOX_CLEANUP == cleanup then env.FOX_CLEANUP = nil end
end
env.FOX_CLEANUP = cleanup
on(unload.MouseButton1Click, cleanup)
on(Players.PlayerRemoving, function(p)
    if p == lp then cleanup() else esp_free(p) end
end)
pcall(function() game:BindToClose(cleanup) end)

-- ===== main loop: last step of the render frame, after the game's camera and control scripts =====
local last_scan, last_ui = 0, 0
pcall(function() RunService:UnbindFromRenderStep("FoxLoop") end)
RunService:BindToRenderStep("FoxLoop", Enum.RenderPriority.Last.Value, function()
    if dead then return end
    local cam = workspace.CurrentCamera
    if not cam then return end
    pcall(function()
        local now = os.clock()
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
        if S.aim and t then cam.CFrame = CFrame.new(cam.CFrame.Position, t.Position) end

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
            fovc.Visible = gun_in_hand and (S.aim or S.bt or S.bm or S.br)
            fovc.Position = anchor(cam)
            fovc.Radius = S.fov
        end

        if now - last_ui > 0.3 then
            last_ui = now
            local function nm(p) return p and p.Name or "-" end
            rstatus.Text = "M=" .. nm(murderer_p) .. " S=" .. nm(sheriff_live) .. " H=" .. nm(hero_p)
                .. "\nyou=" .. my_role .. " | tools: " .. my_tools
                .. "\nkill: " .. kill_info
            if S.log then
                local lt = log_text()
                logbox.Text = lt ~= "" and lt or "shoot now..."
            elseif logbox.Text ~= "log off" then
                logbox.Text = "log off"
            end
        end
    end)
end)
note("running")
end, function(e) return debug.traceback(tostring(e), 2) end)

if not main_ok then
    pcall(function() if setclipboard then setclipboard("FOX error:\n" .. tostring(main_err)) end end)
    pcall(function()
        local eg = Instance.new("ScreenGui")
        eg.Name = "FoxError"
        eg.ResetOnSpawn = false
        eg.IgnoreGuiInset = true
        eg.DisplayOrder = 1000
        eg.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, -40, 0, 240)
        l.Position = UDim2.new(0, 20, 0, 20)
        l.BackgroundColor3 = Color3.fromRGB(14, 10, 22)
        l.TextColor3 = Color3.new(1, 1, 1)
        l.TextWrapped = true
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.TextYAlignment = Enum.TextYAlignment.Top
        l.TextSize = 14
        l.Text = "FOX error:\n" .. tostring(main_err)
        l.Parent = eg
    end)
    warn("FOX error: " .. tostring(main_err))
    note("ERROR, see the screen")
end
