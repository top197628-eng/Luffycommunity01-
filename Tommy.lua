-- Lua | Roblox Executor (mobile/PC) | UI lateral com abas + ESP + Aimbot 100% + Wall-check + FOV | by: Tommy | Luffy Community

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")
local Camera = Workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

local DISCORD_URL = "https://discord.gg/luffycommunity"

local RED_BG      = Color3.fromRGB(22, 9, 11)
local RED_PANEL   = Color3.fromRGB(32, 12, 15)
local RED_ROW     = Color3.fromRGB(44, 16, 20)
local RED_ACCENT  = Color3.fromRGB(255, 60, 70)
local RED_DARK    = Color3.fromRGB(130, 25, 35)
local RED_OFF     = Color3.fromRGB(70, 40, 45)
local TEXT_MAIN   = Color3.fromRGB(255, 235, 235)

local CONFIG = {
    ESP = true,
    ESP_SHOW_DISTANCE = true,
    ESP_SHOW_HEALTH = true,
    ESP_SHOW_NAME = true,
    ESP_TEAM_COLOR = true,
    ESP_COLOR = Color3.fromRGB(0, 255, 0),
    ESP_FILL_TRANSPARENCY = 0.82,
    ESP_TEXT_COLOR = Color3.fromRGB(255, 255, 255),

    AIM = true,
    AIM_FOV = 140,
    AIM_MAX_DISTANCE = 2000,
    AIM_BREAK_DISTANCE = 3500,
    AIM_PREDICT = true,
    AIM_PREDICT_TIME = 0.04,
    AIM_TEAM_CHECK = true,
    AIM_VISIBLE_ONLY = true,

    SHOW_FOV = true,
    FOV_COLOR = Color3.fromRGB(255, 60, 70),
    FOV_LOCKED = false,
    FOV_MOVE_MODE = false,
    FOV_POS = Vector2.new(0, 0),
}

local currentTarget, fovCircle = nil, nil
local espCache = {}
local screenCenter = Vector2.new(Camera.ViewportSize.X * 0.5, Camera.ViewportSize.Y * 0.5)

local function updateCenter()
    local vp = Camera.ViewportSize
    screenCenter = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    if CONFIG.FOV_POS.X == 0 and CONFIG.FOV_POS.Y == 0 then
        CONFIG.FOV_POS = screenCenter
    end
end
pcall(function() Camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateCenter) end)
updateCenter()

local function getFovCenter() return CONFIG.FOV_POS end

pcall(function()
    if Drawing then
        fovCircle = Drawing.new("Circle")
        fovCircle.Visible = CONFIG.SHOW_FOV
        fovCircle.Thickness = 2
        fovCircle.Color = CONFIG.FOV_COLOR
        fovCircle.Filled = false
        fovCircle.Transparency = 1
        fovCircle.NumSides = 128
    end
end)

local function updateFOV()
    if not fovCircle then return end
    updateCenter()
    fovCircle.Position = getFovCenter()
    fovCircle.Radius = CONFIG.AIM_FOV
    fovCircle.Visible = CONFIG.SHOW_FOV and CONFIG.AIM
    fovCircle.Color = CONFIG.FOV_COLOR
end

local BONE_CANDIDATES = {
    "Head", "Head_Geo", "UpperTorso", "Torso", "Torso_Geo",
    "HumanoidRootPart", "RootPart", "LowerTorso",
    "RightUpperArm", "LeftUpperArm",
}

local function getCharacter(player)
    local char = player.Character
    if not char or not char:IsA("Model") then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("RootPart")
    if not root then
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("BasePart") then root = d; break end
        end
    end
    if not root then return nil end
    if hum and hum.Health <= 0 then return nil end
    return char, hum, root
end

local function getAimBone(char, root)
    for _, n in ipairs(BONE_CANDIDATES) do
        local b = char:FindFirstChild(n)
        if b and b:IsA("BasePart") then return b end
    end
    return root
end

local function getCharacterBounds(char, root)
    local head = char:FindFirstChild("Head") or char:FindFirstChild("Head_Geo")
    local topY, bottomY
    if head and head:IsA("BasePart") then topY = head.Position.Y + 0.5 end
    local ok, size = pcall(function() return char:GetExtentsSize() end)
    if ok and size then
        local pivot = char:GetPivot().Position
        if not topY then topY = pivot.Y + size.Y * 0.5 end
        bottomY = pivot.Y - size.Y * 0.5
    end
    if not topY then topY = root.Position.Y + 1.5 end
    if not bottomY then bottomY = root.Position.Y - 3 end
    return Vector3.new(root.Position.X, topY, root.Position.Z),
           Vector3.new(root.Position.X, bottomY, root.Position.Z)
end

local function worldToScreen(pos)
    local vec, onScreen = Camera:WorldToViewportPoint(pos)
    return Vector2.new(vec.X, vec.Y), onScreen, vec.Z
end

local function isSameTeam(player)
    if not CONFIG.AIM_TEAM_CHECK then return false end
    if player.Team and LocalPlayer.Team then return player.Team == LocalPlayer.Team end
    local a = player:GetAttribute("Team") or player:GetAttribute("team")
    local b = LocalPlayer:GetAttribute("Team") or LocalPlayer:GetAttribute("team")
    return a ~= nil and b ~= nil and a == b
end

local function teamColor(player)
    if CONFIG.ESP_TEAM_COLOR and player.Team and player.Team.TeamColor then
        return player.Team.TeamColor.Color
    end
    return CONFIG.ESP_COLOR
end

local function hasLineOfSight(char, bone)
    if not CONFIG.AIM_VISIBLE_ONLY then return true end
    local origin = Camera.CFrame.Position
    local dir = bone.Position - origin
    if dir.Magnitude < 0.01 then return true end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local exclude = {Camera}
    if LocalPlayer.Character then table.insert(exclude, LocalPlayer.Character) end
    if char then table.insert(exclude, char) end
    params.FilterDescendantsInstances = exclude
    local hit = Workspace:Raycast(origin, dir, params)
    if not hit then return true end
    if hit.Instance and char and hit.Instance:IsDescendantOf(char) then return true end
    return false
end

local function createESP(player)
    if not Drawing then return end
    local box = Drawing.new("Square"); box.Visible=false; box.Thickness=1; box.Filled=true; box.Transparency=CONFIG.ESP_FILL_TRANSPARENCY
    local outline = Drawing.new("Square"); outline.Visible=false; outline.Thickness=1; outline.Filled=false; outline.Color=Color3.fromRGB(0,0,0)
    local name = Drawing.new("Text"); name.Visible=false; name.Size=14; name.Center=true; name.Outline=true; name.Color=CONFIG.ESP_TEXT_COLOR; name.Font=2
    local dist = Drawing.new("Text"); dist.Visible=false; dist.Size=12; dist.Center=true; dist.Outline=true; dist.Color=CONFIG.ESP_TEXT_COLOR; dist.Font=2
    local healthBg = Drawing.new("Square"); healthBg.Visible=false; healthBg.Thickness=1; healthBg.Filled=true; healthBg.Color=Color3.fromRGB(0,0,0)
    local healthBar = Drawing.new("Square"); healthBar.Visible=false; healthBar.Thickness=1; healthBar.Filled=true
    espCache[player] = {box=box, outline=outline, name=name, dist=dist, healthBg=healthBg, healthBar=healthBar}
end

local function removeESP(player)
    local e = espCache[player]; if not e then return end
    for _, d in pairs(e) do if d.Remove then d:Remove() end end
    espCache[player] = nil
end

local function updateESP()
    updateCenter()
    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer then continue end
        if not espCache[player] then createESP(player) end
        local e = espCache[player]; if not e then continue end
        local char, hum, root = getCharacter(player)
        if not char or not CONFIG.ESP then
            e.box.Visible=false; e.outline.Visible=false; e.name.Visible=false; e.dist.Visible=false; e.healthBg.Visible=false; e.healthBar.Visible=false
            continue
        end
        local topPos, bottomPos = getCharacterBounds(char, root)
        local topScreen, onTop = worldToScreen(topPos)
        local bottomScreen, onBottom = worldToScreen(bottomPos)
        if not onTop or not onBottom then
            e.box.Visible=false; e.outline.Visible=false; e.name.Visible=false; e.dist.Visible=false; e.healthBg.Visible=false; e.healthBar.Visible=false
            continue
        end
        local height = math.abs(bottomScreen.Y - topScreen.Y)
        local width = height * 0.6
        local x = topScreen.X - width/2
        local y = topScreen.Y
        local col = teamColor(player)
        e.box.Size=Vector2.new(width,height); e.box.Position=Vector2.new(x,y); e.box.Color=col; e.box.Visible=true
        e.outline.Size=Vector2.new(width,height); e.outline.Position=Vector2.new(x,y); e.outline.Visible=true
        if CONFIG.ESP_SHOW_NAME then e.name.Text=player.Name; e.name.Position=Vector2.new(topScreen.X, y-18); e.name.Visible=true else e.name.Visible=false end
        if CONFIG.ESP_SHOW_DISTANCE then
            local d = (root.Position - Camera.CFrame.Position).Magnitude
            e.dist.Text=string.format("%dm", math.floor(d)); e.dist.Position=Vector2.new(topScreen.X, y+height+2); e.dist.Visible=true
        else e.dist.Visible=false end
        if CONFIG.ESP_SHOW_HEALTH and hum then
            local hp = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
            local barW = 4; local barX = x - barW - 3; local barH = height
            e.healthBg.Size=Vector2.new(barW+2, barH+2); e.healthBg.Position=Vector2.new(barX-1, y-1); e.healthBg.Visible=true
            e.healthBar.Size=Vector2.new(barW, barH*hp); e.healthBar.Position=Vector2.new(barX, y+barH*(1-hp))
            e.healthBar.Color=Color3.fromRGB(255*(1-hp),255*hp,0); e.healthBar.Visible=true
        else e.healthBg.Visible=false; e.healthBar.Visible=false end
    end
end

local function isValidTarget(player)
    if not player or not player.Parent then return false end
    local char, hum, root = getCharacter(player); if not char then return false end
    local bone = getAimBone(char, root)
    if (bone.Position - Camera.CFrame.Position).Magnitude > CONFIG.AIM_BREAK_DISTANCE then return false end
    if not hasLineOfSight(char, bone) then return false end
    return true, char, hum, root, bone
end

local function findTargetInFOV()
    local best, best2D, best3D = nil, math.huge, math.huge
    local center = getFovCenter()
    local camPos = Camera.CFrame.Position
    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer or isSameTeam(player) then continue end
        local char, hum, root = getCharacter(player); if not char then continue end
        local bone = getAimBone(char, root)
        local dist3D = (bone.Position - camPos).Magnitude
        if dist3D > CONFIG.AIM_MAX_DISTANCE then continue end
        if not hasLineOfSight(char, bone) then continue end
        local screen, onScreen = worldToScreen(bone.Position); if not onScreen then continue end
        local dist2D = (screen - center).Magnitude
        if dist2D > CONFIG.AIM_FOV then continue end
        if dist2D < best2D or (dist2D == best2D and dist3D < best3D) then
            best2D, best3D = dist2D, dist3D
            best = {player=player, bone=bone, screen=screen}
        end
    end
    return best
end

local function predictedBonePos(bone)
    local pos = bone.Position
    if CONFIG.AIM_PREDICT then
        local vel = bone.AssemblyLinearVelocity or bone.Velocity or Vector3.zero
        pos = pos + vel * CONFIG.AIM_PREDICT_TIME
    end
    return pos
end

local function lockCamera(bone)
    local camPos = Camera.CFrame.Position
    local targetPos = predictedBonePos(bone)
    if (targetPos - camPos).Magnitude < 0.01 then return end
    Camera.CFrame = CFrame.lookAt(camPos, targetPos)
end

local function updateAim()
    if not CONFIG.AIM then currentTarget = nil; return end
    if currentTarget then
        local ok, char, hum, root, bone = isValidTarget(currentTarget.player)
        if ok then
            local screen, onScreen = worldToScreen(bone.Position)
            if onScreen and (screen - getFovCenter()).Magnitude <= CONFIG.AIM_FOV then
                currentTarget.bone = bone
                lockCamera(bone)
                return
            end
        end
        currentTarget = nil
    end
    local t = findTargetInFOV()
    if not t then currentTarget = nil; return end
    currentTarget = t
    lockCamera(t.bone)
end

-- ===== UI LATERAL COM ABAS =====
local function getParent()
    local ok, h = pcall(function() return gethui and gethui() end)
    if ok and h then return h end
    local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok2 and cg then return cg end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local mainPanel = nil

local function buildUI()
    local gui = Instance.new("ScreenGui")
    gui.Name = "LuffyUI"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 999999
    gui.IgnoreGuiInset = true
    gui.Parent = getParent()

    local root = Instance.new("Frame")
    root.Size = UDim2.new(0, 250, 0, 440)
    root.Position = UDim2.new(0, 10, 0, 80)
    root.BackgroundTransparency = 1
    root.Parent = gui

    local side = Instance.new("Frame")
    side.Size = UDim2.new(0, 46, 0, 360)
    side.Position = UDim2.new(0, 0, 0, 40)
    side.BackgroundColor3 = RED_PANEL
    side.BorderSizePixel = 0
    side.Parent = root
    mainPanel = root

    local sideList = Instance.new("UIListLayout")
    sideList.Padding = UDim.new(0, 6)
    sideList.SortOrder = Enum.SortOrder.LayoutOrder
    sideList.Parent = side

    local panel = Instance.new("Frame")
    panel.Size = UDim2.new(0, 200, 0, 360)
    panel.Position = UDim2.new(0, 50, 0, 40)
    panel.BackgroundColor3 = RED_BG
    panel.BorderSizePixel = 0
    panel.Parent = root

    local pStroke = Instance.new("UIStroke")
    pStroke.Color = RED_ACCENT
    pStroke.Thickness = 1
    pStroke.Transparency = 0.3
    pStroke.Parent = panel

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -12, 0, 28)
    title.Position = UDim2.new(0, 6, 0, 4)
    title.BackgroundTransparency = 1
    title.Text = "Aimbot"
    title.TextColor3 = RED_ACCENT
    title.Font = Enum.Font.GothamBold
    title.TextSize = 13
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = panel

    local close = Instance.new("TextButton")
    close.Size = UDim2.new(0, 24, 0, 24)
    close.Position = UDim2.new(1, -28, 0, 6)
    close.BackgroundColor3 = RED_DARK
    close.Text = "✕"
    close.TextColor3 = TEXT_MAIN
    close.Font = Enum.Font.GothamBold
    close.TextSize = 12
    close.Parent = panel

    local body = Instance.new("Frame")
    body.Size = UDim2.new(1, -12, 1, -42)
    body.Position = UDim2.new(0, 6, 0, 34)
    body.BackgroundTransparency = 1
    body.Parent = panel

    local list = Instance.new("UIListLayout")
    list.Padding = UDim.new(0, 5)
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Parent = body

    local pages = {}

    local function makePage(name)
        local p = Instance.new("Frame")
        p.Size = UDim2.new(1, 0, 1, 0)
        p.BackgroundTransparency = 1
        p.Visible = false
        p.Parent = body

        local pl = Instance.new("UIListLayout")
        pl.Padding = UDim.new(0, 5)
        pl.SortOrder = Enum.SortOrder.LayoutOrder
        pl.Parent = p

        pages[name] = p
        return p
    end

    local pageAim = makePage("Aimbot")
    local pageESP = makePage("ESP")
    local pageFOV = makePage("FOV")

    local sideBtns = {}
    local function addSideBtn(text, page, name)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, 38, 0, 38)
        b.BackgroundColor3 = RED_ROW
        b.Text = text
        b.TextColor3 = TEXT_MAIN
        b.Font = Enum.Font.GothamBold
        b.TextSize = 16
        b.Parent = side
        b.MouseButton1Click:Connect(function()
            for n, p in pairs(pages) do p.Visible = false end
            page.Visible = true
            title.Text = name
            for _, o in ipairs(sideBtns) do
                o.BackgroundColor3 = RED_ROW
            end
            b.BackgroundColor3 = RED_ACCENT
        end)
        table.insert(sideBtns, b)
        return b
    end

    addSideBtn("🎯", pageAim, "Aimbot")
    addSideBtn("👁", pageESP, "ESP")
    addSideBtn("⭕", pageFOV, "FOV")

    local function row(parentPage, text, getter, setter, order)
        local r = Instance.new("Frame")
        r.Size = UDim2.new(1, 0, 0, 28)
        r.BackgroundColor3 = RED_ROW
        r.LayoutOrder = order
        r.Parent = parentPage

        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(0.68, 0, 1, 0)
        l.Position = UDim2.new(0, 6, 0, 0)
        l.BackgroundTransparency = 1
        l.Text = text
        l.TextColor3 = TEXT_MAIN
        l.Font = Enum.Font.Gotham
        l.TextSize = 11
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Parent = r

        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, 52, 0, 20)
        b.Position = UDim2.new(1, -58, 0.5, -10)
        b.BackgroundColor3 = getter() and RED_ACCENT or RED_OFF
        b.Text = getter() and "ON" or "OFF"
        b.TextColor3 = TEXT_MAIN
        b.Font = Enum.Font.GothamBold
        b.TextSize = 10
        b.Parent = r

        b.MouseButton1Click:Connect(function()
            local v = not getter()
            setter(v)
            b.BackgroundColor3 = v and RED_ACCENT or RED_OFF
            b.Text = v and "ON" or "OFF"
        end)
    end

    local function btn(parentPage, text, cb, order)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(1, 0, 0, 28)
        b.LayoutOrder = order
        b.BackgroundColor3 = RED_DARK
        b.Text = text
        b.TextColor3 = TEXT_MAIN
        b.Font = Enum.Font.GothamBold
        b.TextSize = 11
        b.Parent = parentPage
        b.MouseButton1Click:Connect(cb)
        return b
    end

    -- AIMBOT
    row(pageAim, "Aimbot LOCK", function() return CONFIG.AIM end, function(v) CONFIG.AIM = v end, 1)
    row(pageAim, "Wall-check", function() return CONFIG.AIM_VISIBLE_ONLY end, function(v) CONFIG.AIM_VISIBLE_ONLY = v end, 2)
    row(pageAim, "Ignorar time", function() return CONFIG.AIM_TEAM_CHECK end, function(v) CONFIG.AIM_TEAM_CHECK = v end, 3)
    row(pageAim, "Predição", function() return CONFIG.AIM_PREDICT end, function(v) CONFIG.AIM_PREDICT = v end, 4)

    local fovRow = Instance.new("Frame")
    fovRow.Size = UDim2.new(1, 0, 0, 28)
    fovRow.LayoutOrder = 5
    fovRow.BackgroundColor3 = RED_ROW
    fovRow.Parent = pageAim

    local fovLbl = Instance.new("TextLabel")
    fovLbl.Size = UDim2.new(0.5, 0, 1, 0)
    fovLbl.Position = UDim2.new(0, 6, 0, 0)
    fovLbl.BackgroundTransparency = 1
    fovLbl.Text = "FOV: " .. CONFIG.AIM_FOV
    fovLbl.TextColor3 = TEXT_MAIN
    fovLbl.Font = Enum.Font.Gotham
    fovLbl.TextSize = 11
    fovLbl.TextXAlignment = Enum.TextXAlignment.Left
    fovLbl.Parent = fovRow

    local minus = Instance.new("TextButton")
    minus.Size = UDim2.new(0, 26, 0, 20)
    minus.Position = UDim2.new(1, -62, 0.5, -10)
    minus.BackgroundColor3 = RED_DARK
    minus.Text = "−"
    minus.TextColor3 = TEXT_MAIN
    minus.Font = Enum.Font.GothamBold
    minus.TextSize = 14
    minus.Parent = fovRow

    local plus = Instance.new("TextButton")
    plus.Size = UDim2.new(0, 26, 0, 20)
    plus.Position = UDim2.new(1, -32, 0.5, -10)
    plus.BackgroundColor3 = RED_ACCENT
    plus.Text = "+"
    plus.TextColor3 = TEXT_MAIN
    plus.Font = Enum.Font.GothamBold
    plus.TextSize = 14
    plus.Parent = fovRow

    minus.MouseButton1Click:Connect(function()
        CONFIG.AIM_FOV = math.max(40, CONFIG.AIM_FOV - 10)
        fovLbl.Text = "FOV: " .. CONFIG.AIM_FOV
    end)
    plus.MouseButton1Click:Connect(function()
        CONFIG.AIM_FOV = math.min(500, CONFIG.AIM_FOV + 10)
        fovLbl.Text = "FOV: " .. CONFIG.AIM_FOV
    end)

    -- ESP
    row(pageESP, "ESP geral", function() return CONFIG.ESP end, function(v) CONFIG.ESP = v end, 1)
    row(pageESP, "Nick", function() return CONFIG.ESP_SHOW_NAME end, function(v) CONFIG.ESP_SHOW_NAME = v end, 2)
    row(pageESP, "Vida", function() return CONFIG.ESP_SHOW_HEALTH end, function(v) CONFIG.ESP_SHOW_HEALTH = v end, 3)
    row(pageESP, "Distância", function() return CONFIG.ESP_SHOW_DISTANCE end, function(v) CONFIG.ESP_SHOW_DISTANCE = v end, 4)
    row(pageESP, "Cor do time", function() return CONFIG.ESP_TEAM_COLOR end, function(v) CONFIG.ESP_TEAM_COLOR = v end, 5)

    -- FOV
    row(pageFOV, "Mostrar FOV", function() return CONFIG.SHOW_FOV end, function(v) CONFIG.SHOW_FOV = v end, 1)

    local moveBtn = btn(pageFOV, "MOVER FOV", function(self)
        CONFIG.FOV_MOVE_MODE = not CONFIG.FOV_MOVE_MODE
        CONFIG.FOV_LOCKED = not CONFIG.FOV_MOVE_MODE
        moveBtn.Text = CONFIG.FOV_MOVE_MODE and "MOVER: ATIVO" or "MOVER FOV"
        moveBtn.BackgroundColor3 = CONFIG.FOV_MOVE_MODE and RED_ACCENT or RED_DARK
    end, 2)

    btn(pageFOV, "TRAVAR FOV AQUI", function()
        CONFIG.FOV_LOCKED = true
        CONFIG.FOV_MOVE_MODE = false
        moveBtn.Text = "MOVER FOV"
        moveBtn.BackgroundColor3 = RED_DARK
    end, 3)

    btn(pageFOV, "CENTRALIZAR", function()
        CONFIG.FOV_POS = screenCenter
        CONFIG.FOV_LOCKED = true
        CONFIG.FOV_MOVE_MODE = false
        moveBtn.Text = "MOVER FOV"
        moveBtn.BackgroundColor3 = RED_DARK
    end, 4)

    -- DISCORD
    local discord = Instance.new("TextButton")
    discord.Size = UDim2.new(0, 200, 0, 30)
    discord.Position = UDim2.new(0, 50, 0, 405)
    discord.BackgroundColor3 = RED_PANEL
    discord.Text = "💬 discord.gg/luffycommunity"
    discord.TextColor3 = RED_ACCENT
    discord.Font = Enum.Font.GothamBold
    discord.TextSize = 11
    discord.Parent = root
    discord.MouseButton1Click:Connect(function()
        pcall(function() openurl(DISCORD_URL) end)
        pcall(function() setclipboard(DISCORD_URL) end)
    end)

    -- inicia na aba Aimbot
    pageAim.Visible = true
    sideBtns[1].BackgroundColor3 = RED_ACCENT

    close.MouseButton1Click:Connect(function()
        root.Visible = false
    end)

    -- botão flutuante para reabrir
    local reopen = Instance.new("TextButton")
    reopen.Size = UDim2.new(0, 44, 0, 44)
    reopen.Position = UDim2.new(0, 10, 0, 80)
    reopen.BackgroundColor3 = RED_ACCENT
    reopen.Text = "⚡"
    reopen.TextColor3 = TEXT_MAIN
    reopen.Font = Enum.Font.GothamBlack
    reopen.TextSize = 18
    reopen.Visible = false
    reopen.Parent = gui
    reopen.MouseButton1Click:Connect(function()
        root.Visible = true
        reopen.Visible = false
    end)
    close.MouseButton1Click:Connect(function()
        root.Visible = false
        reopen.Visible = true
    end)
end

local ok, err = pcall(buildUI)
if not ok then warn("[LuffyUI] erro UI:", err) end

-- Arrastar FOV
local function pointInPanel(pos)
    if not mainPanel then return false end
    local ap = mainPanel.AbsolutePosition
    local as = mainPanel.AbsoluteSize
    return pos.X >= ap.X and pos.X <= ap.X + as.X and pos.Y >= ap.Y and pos.Y <= ap.Y + as.Y
end

local draggingFov = false
UIS.InputBegan:Connect(function(input, processed)
    if processed then return end
    if CONFIG.FOV_MOVE_MODE and not CONFIG.FOV_LOCKED then
        if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
            local pos = Vector2.new(input.Position.X, input.Position.Y)
            if pointInPanel(pos) then return end
            draggingFov = true
            CONFIG.FOV_POS = pos
        end
    end
end)
UIS.InputChanged:Connect(function(input)
    if draggingFov and CONFIG.FOV_MOVE_MODE and not CONFIG.FOV_LOCKED then
        if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseMovement then
            CONFIG.FOV_POS = Vector2.new(input.Position.X, input.Position.Y)
        end
    end
end)
UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        draggingFov = false
    end
end)

local function onRender()
    updateCenter()
    updateFOV()
    updateESP()
    updateAim()
end
pcall(function()
    RunService:BindToRenderStep("LuffyAim", Enum.RenderPriority.Camera.Value + 1, onRender)
end)

Players.PlayerRemoving:Connect(removeESP)
print("[LuffyUI] carregado · UI lateral com abas · by Tommy")
