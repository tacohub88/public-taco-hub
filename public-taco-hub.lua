local player = game.Players.LocalPlayer
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Lighting = game:GetService("Lighting")
local Camera = workspace.CurrentCamera
local VIM = game:GetService("VirtualInputManager")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")

-- ========== Удаляем старые фантомные GUI ==========
pcall(function()
    for _, guiName in ipairs({"DropGui", "FloatGui", "CarpetSpeedGui", "InstantClonerGui", "BrainrotHub", "TacoHub"}) do
        local oldGui = player:WaitForChild("PlayerGui"):FindFirstChild(guiName)
        if oldGui then oldGui:Destroy() end
    end
end)

-- ========== КОНФИГ ==========
local CONFIG_FILE = "TacoHub_Config.json"
local Config = {
    Desync = false, AutoGrab = false, AntiRagdoll = false,
    WalkSpeedEnabled = false, WalkSpeedValue = 55,
    StealSpeedEnabled = false, StealSpeedValue = 25,
    InfJump = false, CarpetSpeedEnabled = false, CarpetSpeedValue = 170,
    InstantCloner = false, PlayerESP = false, HighestValue = false,
    BaseTimerESP = false, FPSBoost = false, AutoKickSteal = false,
    StealRadius = 20, StealDuration = 1.3, DropEnabled = false, FloatEnabled = false,
    ResetDir = "Up", ResetStuds = 1000000, XRay = false, Graphics = false,
    LineToBase = false, LineToHighest = false,
}

local function SaveConfig()
    if writefile then pcall(function() writefile(CONFIG_FILE, HttpService:JSONEncode(Config)) end) end
end
local function LoadConfig()
    if readfile then
        local s, d = pcall(readfile, CONFIG_FILE)
        if s and d then local dec = HttpService:JSONDecode(d) if dec then for k,v in pairs(dec) do Config[k]=v end end end
    end
end
LoadConfig()

-- ========== SERVER HOP & REJOIN ==========
local function serverHop()
    local s, r = pcall(function()
        return HttpService:JSONDecode(game:HttpGet("https://games.roblox.com/v1/games/"..game.PlaceId.."/servers/Public?limit=100"))
    end)
    if s and r and r.data and #r.data > 0 then
        local srvs = {}
        for _, v in ipairs(r.data) do
            if v.playing < v.maxPlayers and v.id ~= game.JobId then table.insert(srvs, v.id) end
        end
        if #srvs > 0 then
            TeleportService:TeleportToPlaceInstance(game.PlaceId, srvs[math.random(#srvs)], player)
            return
        end
    end
    TeleportService:Teleport(game.PlaceId, player)
end
local function rejoin() TeleportService:Teleport(game.PlaceId, player) end

-- ========== DESYNC ==========
local desyncActive = false
local serverVisualSphere = nil
local positionTrackerConnection = nil

local function updateServerPositionMarker(position)
    if not serverVisualSphere then
        serverVisualSphere = Instance.new("Part")
        serverVisualSphere.Name = "ServerPositionMarker"
        serverVisualSphere.Shape = Enum.PartType.Ball
        serverVisualSphere.Size = Vector3.new(1.5, 1.5, 1.5)
        serverVisualSphere.Color = Color3.fromRGB(255, 30, 30)
        serverVisualSphere.Material = Enum.Material.Neon
        serverVisualSphere.Anchored = true; serverVisualSphere.CanCollide = false
        serverVisualSphere.Parent = Workspace
        local billboard = Instance.new("BillboardGui")
        billboard.Size = UDim2.new(0, 150, 0, 30); billboard.AlwaysOnTop = true
        billboard.StudsOffset = Vector3.new(0, 2, 0); billboard.Parent = serverVisualSphere
        local textLabel = Instance.new("TextLabel")
        textLabel.Size = UDim2.new(1, 0, 1, 0); textLabel.BackgroundTransparency = 1
        textLabel.Text = "Server Position"; textLabel.Font = Enum.Font.GothamBold
        textLabel.TextColor3 = Color3.fromRGB(255, 50, 50); textLabel.TextSize = 12
        textLabel.TextStrokeTransparency = 0.2; textLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
        textLabel.Parent = billboard
    end
    serverVisualSphere.Position = position
end

local function startTrackingPosition(hrp)
    if positionTrackerConnection then positionTrackerConnection:Disconnect() end
    positionTrackerConnection = hrp:GetPropertyChangedSignal("Position"):Connect(function()
        if desyncActive and hrp then updateServerPositionMarker(hrp.Position) end
    end)
end

local function respawnCharacterInvisible()
    local char = player.Character
    if char then
        local hrp = char:FindFirstChild("HumanoidRootPart")
        if hrp then updateServerPositionMarker(hrp.Position); startTrackingPosition(hrp) end
        for _, obj in pairs(char:GetDescendants()) do
            if obj:IsA("BasePart") then obj.Transparency = 1; obj.CanCollide = false
            elseif obj:IsA("Decal") or obj:IsA("Texture") then obj.Transparency = 1
            elseif obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Beam") then obj.Enabled = false
            elseif obj:IsA("Accoutrement") or obj:IsA("Accessory") then obj:Destroy() end
        end
        if char:FindFirstChild("Humanoid") then char.Humanoid.Health = 0 end
        task.wait(0.5)
    end
end

local function startDesync()
    if desyncActive then return end
    local raknetModule = nil
    if raknet and type(raknet.desync) == "function" then raknetModule = raknet
    elseif _G.raknet and type(_G.raknet.desync) == "function" then raknetModule = _G.raknet end
    if not raknetModule then warn("TacoHub: raknet не найден, десинк недоступен") return end
    desyncActive = true
    pcall(function() raknetModule.desync(true) end)
    respawnCharacterInvisible()
end

local function stopDesync()
    if not desyncActive then return end
    desyncActive = false
    pcall(function()
        if raknet and type(raknet.desync) == "function" then raknet.desync(false)
        elseif _G.raknet and type(_G.raknet.desync) == "function" then _G.raknet.desync(false) end
    end)
    if positionTrackerConnection then positionTrackerConnection:Disconnect(); positionTrackerConnection = nil end
    if serverVisualSphere then serverVisualSphere:Destroy(); serverVisualSphere = nil end
end

-- ========== AUTO KICK STEAL ==========
local autoKickEnabled = false
local autoKickSetupDone = false

local function startAutoKick()
    if autoKickEnabled then return end
    autoKickEnabled = true
    if autoKickSetupDone then return end
    autoKickSetupDone = true
    local pg = player:WaitForChild("PlayerGui")
    local function containsYouStole(text) return typeof(text) == "string" and text:lower():find("you stole") end
    local function kickPlayer() if not autoKickEnabled then return end pcall(function() player:Kick("You stole!") end) end
    local function watch(gui)
        if not gui then return end
        gui.DescendantAdded:Connect(function(d)
            if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
                if containsYouStole(d.Text) then kickPlayer() end
                d:GetPropertyChangedSignal("Text"):Connect(function()
                    if containsYouStole(d.Text) then kickPlayer() end
                end)
            end
        end)
    end
    for _, g in ipairs(pg:GetChildren()) do watch(g) end
    pg.ChildAdded:Connect(function(g) watch(g) end)
end
local function stopAutoKick() autoKickEnabled = false end

-- ========== ГЛАВНЫЙ GUI (TACO HUB) ==========
pcall(function() player:WaitForChild("PlayerGui"):FindFirstChild("TacoHub"):Destroy() end)

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "TacoHub"
screenGui.Parent = player:WaitForChild("PlayerGui")
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.IgnoreGuiInset = true

local BG = Color3.fromRGB(40, 30, 20)
local ACCENT = Color3.fromRGB(255, 140, 0)
local TEXT = Color3.fromRGB(255, 230, 180)
local TEXT_DIM = Color3.fromRGB(200, 170, 130)

local openBtn = Instance.new("TextButton")
openBtn.Size = UDim2.new(0, 42, 0, 42)
openBtn.Position = UDim2.new(0, 10, 0.5, -85)
openBtn.BackgroundColor3 = BG
openBtn.Text = "🌮"
openBtn.TextColor3 = TEXT
openBtn.Font = Enum.Font.GothamBold
openBtn.TextSize = 22
openBtn.ZIndex = 20
openBtn.Parent = screenGui
Instance.new("UICorner", openBtn).CornerRadius = UDim.new(0, 10)
Instance.new("UIStroke", openBtn).Thickness = 2
openBtn.UIStroke.Color = ACCENT

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0, 340, 0, 250)
mainFrame.Position = UDim2.new(0.5, -170, 0.5, -125)
mainFrame.BackgroundColor3 = BG
mainFrame.BorderSizePixel = 0
mainFrame.Visible = false
mainFrame.ZIndex = 10
mainFrame.Parent = screenGui
Instance.new("UICorner", mainFrame).CornerRadius = UDim.new(0, 12)
Instance.new("UIStroke", mainFrame).Thickness = 2
mainFrame.UIStroke.Color = ACCENT

-- Заголовок
local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, 28)
titleBar.BackgroundColor3 = Color3.fromRGB(55, 40, 20)
titleBar.BorderSizePixel = 0
titleBar.ZIndex = 11
Instance.new("UICorner", titleBar).CornerRadius = UDim.new(0, 12)
local titleCover = Instance.new("Frame", titleBar)
titleCover.Size = UDim2.new(1, 0, 0.5, 0)
titleCover.Position = UDim2.new(0, 0, 0.5, 0)
titleCover.BackgroundColor3 = Color3.fromRGB(55, 40, 20)
titleCover.BorderSizePixel = 0
titleCover.ZIndex = 12
local titleText = Instance.new("TextLabel", titleBar)
titleText.Size = UDim2.new(1, -36, 1, 0)
titleText.Position = UDim2.new(0, 12, 0, 0)
titleText.BackgroundTransparency = 1
titleText.Text = "TACO HUB 🌮"
titleText.TextColor3 = ACCENT
titleText.Font = Enum.Font.GothamBlack
titleText.TextSize = 13
titleText.TextXAlignment = Enum.TextXAlignment.Left
titleText.ZIndex = 13
local closeBtn = Instance.new("TextButton", titleBar)
closeBtn.Size = UDim2.new(0, 22, 0, 22)
closeBtn.Position = UDim2.new(1, -26, 0.5, -11)
closeBtn.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
closeBtn.BorderSizePixel = 0
closeBtn.Text = "✕"
closeBtn.TextColor3 = TEXT
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.ZIndex = 13
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

-- Панель вкладок (уменьшенная ширина)
local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, 0, 0, 28)
tabBar.Position = UDim2.new(0, 0, 0, 28)
tabBar.BackgroundColor3 = Color3.fromRGB(60, 45, 25)
tabBar.BorderSizePixel = 0
tabBar.ZIndex = 11
tabBar.Parent = mainFrame

local tabButtons = {}
local tabContents = {}

local function createTab(name, parentBar, parentContentFrame)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 65, 0, 28)  -- уменьшено с 78 до 65
    btn.BackgroundColor3 = Color3.fromRGB(50, 38, 25)
    btn.BorderSizePixel = 0
    btn.Text = name
    btn.TextColor3 = TEXT_DIM
    btn.Font = Enum.Font.GothamSemibold
    btn.TextSize = 9
    btn.ZIndex = 12
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    btn.Parent = parentBar

    local content = Instance.new("ScrollingFrame")
    content.Size = UDim2.new(1, -12, 1, -12)
    content.Position = UDim2.new(0, 6, 0, 6)
    content.BackgroundTransparency = 1
    content.ScrollBarThickness = 3
    content.ScrollBarImageColor3 = Color3.fromRGB(120, 80, 50)
    content.CanvasSize = UDim2.new(0, 0, 0, 0)
    content.Visible = false
    content.Parent = parentContentFrame

    local innerList = Instance.new("UIListLayout")
    innerList.Padding = UDim.new(0, 4)
    innerList.HorizontalAlignment = Enum.HorizontalAlignment.Center
    innerList.VerticalAlignment = Enum.VerticalAlignment.Top
    innerList.SortOrder = Enum.SortOrder.LayoutOrder
    innerList.Parent = content

    local tab = { Button = btn, Content = content, InnerList = innerList, Items = {} }
    function tab:AddItem(itemFrame)
        itemFrame.Parent = content
        table.insert(self.Items, itemFrame)
        RunService.RenderStepped:Wait()
        content.CanvasSize = UDim2.new(0, 0, 0, innerList.AbsoluteContentSize.Y + 6)
    end

    btn.MouseButton1Click:Connect(function()
        for _, t in ipairs(tabContents) do
            t.Content.Visible = false
            t.Button.BackgroundColor3 = Color3.fromRGB(50, 38, 25)
            t.Button.TextColor3 = TEXT_DIM
        end
        btn.BackgroundColor3 = ACCENT
        btn.TextColor3 = TEXT
        content.Visible = true
        RunService.RenderStepped:Wait()
        content.CanvasSize = UDim2.new(0, 0, 0, innerList.AbsoluteContentSize.Y + 6)
    end)

    table.insert(tabButtons, btn)
    table.insert(tabContents, tab)
    return tab
end

-- Контент
local contentFrame = Instance.new("Frame")
contentFrame.Size = UDim2.new(1, 0, 1, -56)
contentFrame.Position = UDim2.new(0, 0, 0, 56)
contentFrame.BackgroundTransparency = 1
contentFrame.ZIndex = 12
contentFrame.Parent = mainFrame

-- Переименованные вкладки
local featuresTab = createTab("Func", tabBar, contentFrame)
local espTab = createTab("ESP", tabBar, contentFrame)
local utilitiesTab = createTab("Tools", tabBar, contentFrame)
local customizeTab = createTab("Custom", tabBar, contentFrame)
local discordTab = createTab("Discord", tabBar, contentFrame)

-- Выравнивание вкладок (меньше отступ)
local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Padding = UDim.new(0, 2)  -- уменьшено с 4 до 2
tabLayout.Parent = tabBar

if #tabContents > 0 then
    tabContents[1].Button.BackgroundColor3 = ACCENT
    tabContents[1].Button.TextColor3 = TEXT
    tabContents[1].Content.Visible = true
end

local ToggleCallbacks = {}

local function createToggle(name, default, callback)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -8, 0, 28)
    row.BackgroundColor3 = Color3.fromRGB(50, 38, 25)
    row.BorderSizePixel = 0
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 7)
    local stroke = Instance.new("UIStroke", row)
    stroke.Thickness = 1.5
    stroke.Color = Color3.fromRGB(100, 70, 40)

    local label = Instance.new("TextLabel", row)
    label.Size = UDim2.new(1, -52, 1, 0)
    label.Position = UDim2.new(0, 8, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = name
    label.TextColor3 = TEXT
    label.Font = Enum.Font.GothamSemibold
    label.TextSize = 9
    label.TextXAlignment = Enum.TextXAlignment.Left

    local switchFrame = Instance.new("Frame", row)
    switchFrame.Size = UDim2.new(0, 32, 0, 18)
    switchFrame.Position = UDim2.new(1, -40, 0.5, -9)
    switchFrame.BackgroundColor3 = default and Color3.fromRGB(180, 70, 30) or Color3.fromRGB(60, 45, 30)
    switchFrame.BorderSizePixel = 0
    Instance.new("UICorner", switchFrame).CornerRadius = UDim.new(1, 0)

    local knob = Instance.new("Frame", switchFrame)
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.Position = default and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7)
    knob.BackgroundColor3 = default and Color3.fromRGB(255, 160, 30) or Color3.fromRGB(220, 180, 120)
    knob.BorderSizePixel = 0
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local btn = Instance.new("TextButton", switchFrame)
    btn.Size = UDim2.new(1, 0, 1, 0)
    btn.BackgroundTransparency = 1
    btn.Text = ""

    local state = default
    local function updateVisual()
        if state then
            TweenService:Create(knob, TweenInfo.new(0.2), { Position = UDim2.new(1, -16, 0.5, -7), BackgroundColor3 = Color3.fromRGB(255, 160, 30) }):Play()
            TweenService:Create(switchFrame, TweenInfo.new(0.2), { BackgroundColor3 = Color3.fromRGB(180, 70, 30) }):Play()
        else
            TweenService:Create(knob, TweenInfo.new(0.2), { Position = UDim2.new(0, 2, 0.5, -7), BackgroundColor3 = Color3.fromRGB(220, 180, 120) }):Play()
            TweenService:Create(switchFrame, TweenInfo.new(0.2), { BackgroundColor3 = Color3.fromRGB(60, 45, 30) }):Play()
        end
    end

    btn.MouseButton1Click:Connect(function()
        state = not state
        updateVisual()
        callback(state)
    end)

    ToggleCallbacks[name] = { setState = function(s) state = s; updateVisual() end, callback = callback }
    return row
end

-- ========== СКОРОСТЬ ХОДЬБЫ / КРАЖИ ==========
local walkSpeedEnabled = false
local walkSpeedValue = Config.WalkSpeedValue
local stealSpeedEnabled = false
local stealSpeedValue = Config.StealSpeedValue
local speedHeartbeat = nil

local function startSpeedLoop()
    if speedHeartbeat then speedHeartbeat:Disconnect() end
    speedHeartbeat = RunService.Heartbeat:Connect(function()
        local char = player.Character
        if not char then return end
        local hrp = char:FindFirstChild("HumanoidRootPart")
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not hrp or not hum then return end

        local carpetTool = char:FindFirstChild("Flying Carpet")
        local stealing = player:GetAttribute("Stealing")

        if carpetActive and carpetTool then
            if stealing and stealSpeedEnabled then
                local flatDir = Vector3.new(hum.MoveDirection.X, 0, hum.MoveDirection.Z).Unit
                if hum.MoveDirection.Magnitude > 0 then
                    hrp.Velocity = Vector3.new(flatDir.X * stealSpeedValue, hrp.Velocity.Y, flatDir.Z * stealSpeedValue)
                end
                return
            end
            return
        end

        if not walkSpeedEnabled and not stealSpeedEnabled then return end
        local targetSpeed = 16
        local apply = false
        if stealing and stealSpeedEnabled then targetSpeed = stealSpeedValue; apply = true
        elseif not stealing and walkSpeedEnabled then targetSpeed = walkSpeedValue; apply = true end
        if apply and hum.MoveDirection.Magnitude > 0 then
            local flatDir = Vector3.new(hum.MoveDirection.X, 0, hum.MoveDirection.Z).Unit
            hrp.Velocity = Vector3.new(flatDir.X * targetSpeed, hrp.Velocity.Y, flatDir.Z * targetSpeed)
        end
    end)
end

local function stopSpeedLoop()
    if speedHeartbeat then speedHeartbeat:Disconnect(); speedHeartbeat = nil end
end

local function onWalkToggle(enabled)
    walkSpeedEnabled = enabled; Config.WalkSpeedEnabled = enabled; SaveConfig()
    if walkSpeedEnabled or stealSpeedEnabled then startSpeedLoop() else stopSpeedLoop() end
end
local function onWalkChange(_, val) walkSpeedValue = val; Config.WalkSpeedValue = val; SaveConfig() end
local function onStealToggle(enabled)
    stealSpeedEnabled = enabled; Config.StealSpeedEnabled = enabled; SaveConfig()
    if walkSpeedEnabled or stealSpeedEnabled then startSpeedLoop() else stopSpeedLoop() end
end
local function onStealChange(_, val) stealSpeedValue = val; Config.StealSpeedValue = val; SaveConfig() end

local function createSpeedInput(label, defaultVal, onToggle, onChange)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -8, 0, 38)
    row.BackgroundColor3 = Color3.fromRGB(50, 38, 25)
    row.BorderSizePixel = 0
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 7)
    Instance.new("UIStroke", row).Thickness = 1.5
    row.UIStroke.Color = Color3.fromRGB(100, 70, 40)

    local titleLabel = Instance.new("TextLabel", row)
    titleLabel.Size = UDim2.new(0, 65, 1, 0)
    titleLabel.Position = UDim2.new(0, 8, 0, 0)
    titleLabel.BackgroundTransparency = 1
    titleLabel.Text = label; titleLabel.TextColor3 = TEXT; titleLabel.Font = Enum.Font.GothamSemibold; titleLabel.TextSize = 9; titleLabel.TextXAlignment = Enum.TextXAlignment.Left

    local textBox = Instance.new("TextBox", row)
    textBox.Size = UDim2.new(0, 42, 0, 20); textBox.Position = UDim2.new(0, 76, 0.5, -10)
    textBox.BackgroundColor3 = Color3.fromRGB(30, 22, 15); textBox.BorderSizePixel = 0; textBox.Text = tostring(defaultVal)
    textBox.TextColor3 = Color3.fromRGB(255, 200, 120); textBox.Font = Enum.Font.Code; textBox.TextSize = 9; textBox.PlaceholderText = "..."
    Instance.new("UICorner", textBox).CornerRadius = UDim.new(0, 4); Instance.new("UIStroke", textBox).Thickness = 1; textBox.UIStroke.Color = Color3.fromRGB(100, 70, 40)

    local toggleBtn = Instance.new("TextButton", row)
    toggleBtn.Size = UDim2.new(0, 40, 0, 20); toggleBtn.Position = UDim2.new(1, -48, 0.5, -10)
    toggleBtn.BackgroundColor3 = Color3.fromRGB(60, 45, 30); toggleBtn.BorderSizePixel = 0; toggleBtn.Text = "OFF"
    toggleBtn.TextColor3 = TEXT; toggleBtn.Font = Enum.Font.GothamSemibold; toggleBtn.TextSize = 9
    Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 6)

    local enabled = false; local value = defaultVal
    local function updateUI()
        toggleBtn.Text = enabled and "ON" or "OFF"
        toggleBtn.BackgroundColor3 = enabled and Color3.fromRGB(180, 70, 30) or Color3.fromRGB(60, 45, 30)
    end
    toggleBtn.MouseButton1Click:Connect(function() enabled = not enabled; updateUI(); onToggle(enabled, value) end)
    textBox.FocusLost:Connect(function()
        local num = tonumber(textBox.Text)
        if num then value = num else textBox.Text = tostring(value) end
        onChange(enabled, value)
    end)
    local function applyState(e, v)
        enabled = e; value = v or value; textBox.Text = tostring(value); updateUI(); onToggle(e, value)
    end
    ToggleCallbacks[label] = { setState = applyState, callback = applyState }
    return row
end

-- ========== INF JUMP ==========
local infJumpEnabled = false; local jumpPower = 50
UserInputService.JumpRequest:Connect(function()
    if not infJumpEnabled then return end
    local char = player.Character; if not char then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if root then root.Velocity = Vector3.new(root.Velocity.X, jumpPower, root.Velocity.Z) end
end)

-- ========== ANTI‑RAGDOLL (J Hub v48) ==========
local AntiRagdollConns = {}
local antiRagdollEnabled = false

local function startAntiRagdoll()
    local character = player.Character or player.CharacterAdded:Wait()
    local humanoid = character:WaitForChild("Humanoid")
    local rootPart = character:WaitForChild("HumanoidRootPart")
    local animator = humanoid:WaitForChild("Animator")
    local maxVelocity = 40; local clampVelocity = 25; local maxClamp = 15
    local lastVelocity = Vector3.new(0, 0, 0)

    local function CleanRagdollEffectsLocal()
        for _, obj in pairs(character:GetDescendants()) do
            local n = obj.Name or ""
            if n:sub(1,4) == "JHub" then continue end
            local p = obj.Parent
            if p and (p.Name or ""):sub(1,4) == "JHub" then continue end
            if obj:IsA("BallSocketConstraint") or obj:IsA("NoCollisionConstraint") or obj:IsA("HingeConstraint")
                or (obj:IsA("Attachment") and (obj.Name == "A" or obj.Name == "B")) then pcall(function() obj:Destroy() end)
            elseif obj:IsA("BodyVelocity") or obj:IsA("BodyPosition") or obj:IsA("BodyGyro") then pcall(function() obj:Destroy() end)
            elseif obj:IsA("Motor6D") then obj.Enabled = true end
        end
        for _, track in pairs(animator:GetPlayingAnimationTracks()) do
            local animName = track.Animation and track.Animation.Name:lower() or ""
            if animName:find("rag") or animName:find("fall") or animName:find("hurt") or animName:find("down") then track:Stop(0) end
        end
    end

    local function ForceStandLocal()
        pcall(function()
            humanoid.PlatformStand = false; humanoid.Sit = false; humanoid.AutoRotate = true
            local pos = rootPart.Position
            local _, yaw, _ = rootPart.CFrame:ToEulerAnglesYXZ()
            rootPart.CFrame = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
            rootPart.AssemblyAngularVelocity = Vector3.zero
            local vel = rootPart.AssemblyLinearVelocity
            if vel.Magnitude > maxClamp then
                rootPart.AssemblyLinearVelocity = Vector3.new(vel.X / vel.Magnitude * maxClamp, vel.Y, vel.Z / vel.Magnitude * maxClamp)
            end
            humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
            task.defer(function() pcall(function() humanoid:ChangeState(Enum.HumanoidStateType.Running) end) end)
            workspace.CurrentCamera.CameraSubject = humanoid
        end)
    end

    local function ReEnableControlsLocal()
        pcall(function()
            local playerModule = player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")
            local controls = require(playerModule):GetControls()
            controls:Enable()
        end)
    end

    local function IsRagdollState()
        local state = humanoid:GetState()
        return state == Enum.HumanoidStateType.Physics or state == Enum.HumanoidStateType.Ragdoll
            or state == Enum.HumanoidStateType.FallingDown or state == Enum.HumanoidStateType.GettingUp
    end

    table.insert(AntiRagdollConns, humanoid.StateChanged:Connect(function()
        if not antiRagdollEnabled then return end
        if IsRagdollState() then CleanRagdollEffectsLocal(); ForceStandLocal(); ReEnableControlsLocal() end
    end))
    table.insert(AntiRagdollConns, humanoid:GetPropertyChangedSignal("PlatformStand"):Connect(function()
        if not antiRagdollEnabled then return end
        if humanoid.PlatformStand then humanoid.PlatformStand = false; ForceStandLocal(); ReEnableControlsLocal() end
    end))
    table.insert(AntiRagdollConns, RunService.Heartbeat:Connect(function()
        if not antiRagdollEnabled then return end
        if humanoid.PlatformStand then humanoid.PlatformStand = false end
        if humanoid.Sit then humanoid.Sit = false end
        if not humanoid.AutoRotate then humanoid.AutoRotate = true end
        if IsRagdollState() then
            CleanRagdollEffectsLocal(); ForceStandLocal()
            local vel = rootPart.AssemblyLinearVelocity
            if (vel - lastVelocity).Magnitude > maxVelocity and vel.Magnitude > clampVelocity then
                rootPart.AssemblyLinearVelocity = vel.Unit * math.min(vel.Magnitude, maxClamp)
            end
            lastVelocity = vel
        end
    end))
    table.insert(AntiRagdollConns, character.DescendantAdded:Connect(function(obj)
        if not antiRagdollEnabled then return end
        local n = (obj.Name or ""):sub(1,4)
        if n == "JHub" then return end
        if obj:IsA("BallSocketConstraint") or obj:IsA("NoCollisionConstraint") or obj:IsA("HingeConstraint") then
            pcall(function() obj:Destroy() end)
            if IsRagdollState() then ForceStandLocal() end
        end
    end))
    table.insert(AntiRagdollConns, player.CharacterAdded:Connect(function(newChar)
        character = newChar; humanoid = newChar:WaitForChild("Humanoid")
        rootPart = newChar:WaitForChild("HumanoidRootPart"); animator = humanoid:WaitForChild("Animator")
        lastVelocity = Vector3.new(0, 0, 0)
        ReEnableControlsLocal(); CleanRagdollEffectsLocal()
        if antiRagdollEnabled then stopAntiRagdoll(); startAntiRagdoll() end
    end))
    ReEnableControlsLocal(); CleanRagdollEffectsLocal()
end

local function stopAntiRagdoll()
    for _, conn in pairs(AntiRagdollConns) do pcall(function() conn:Disconnect() end) end
    AntiRagdollConns = {}
end

local function updateAntiRagdoll()
    if antiRagdollEnabled then startAntiRagdoll() else stopAntiRagdoll() end
end

-- ========== X-RAY ==========
local originalDecorTransparency = {}
local xrayActive = false
local xrayCoroutine = nil

local function doXRay()
    local plots = workspace:FindFirstChild("Plots")
    if not plots then return end
    for _, plot in ipairs(plots:GetChildren()) do
        if plot:IsA("Model") then
            local decorations = plot:FindFirstChild("Decorations")
            if decorations then
                for _, part in ipairs(decorations:GetDescendants()) do
                    if part:IsA("BasePart") then
                        if originalDecorTransparency[part] == nil then originalDecorTransparency[part] = part.Transparency end
                        if part.Transparency ~= 0.9 then part.Transparency = 0.9 end
                    end
                end
            end
            local plotSign = plot:FindFirstChild("PlotSign")
            if plotSign then
                if plotSign:IsA("BasePart") then
                    if originalDecorTransparency[plotSign] == nil then originalDecorTransparency[plotSign] = plotSign.Transparency end
                    if plotSign.Transparency ~= 0.9 then plotSign.Transparency = 0.9 end
                end
                local signModel = plotSign:FindFirstChild("Model")
                if signModel then
                    for _, part in ipairs(signModel:GetDescendants()) do
                        if part:IsA("BasePart") then
                            if originalDecorTransparency[part] == nil then originalDecorTransparency[part] = part.Transparency end
                            if part.Transparency ~= 0.9 then part.Transparency = 0.9 end
                        end
                    end
                end
            end
        end
    end
end

local function applyXRay(state)
    xrayActive = state
    if state then
        doXRay()
        xrayCoroutine = task.spawn(function() while xrayActive do task.wait(5); if xrayActive then doXRay() end end end)
    else
        if xrayCoroutine then task.cancel(xrayCoroutine); xrayCoroutine = nil end
        for part, origTrans in pairs(originalDecorTransparency) do
            if part and part.Parent then part.Transparency = origTrans end
        end
        table.clear(originalDecorTransparency)
    end
end

-- ========== GRAPHICS ==========
local originalLighting = {}
local roosySky, roosyAtmosphere, roosyBloom = nil, nil, nil
local clockTimeConnection = nil
local graphicsEnabled = false

local function captureOriginalLighting()
    originalLighting.Ambient = Lighting.Ambient; originalLighting.Brightness = Lighting.Brightness
    originalLighting.ColorShift_Bottom = Lighting.ColorShift_Bottom; originalLighting.ColorShift_Top = Lighting.ColorShift_Top
    originalLighting.EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale
    originalLighting.EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale
    originalLighting.GlobalShadows = Lighting.GlobalShadows; originalLighting.OutdoorAmbient = Lighting.OutdoorAmbient
    originalLighting.ShadowSoftness = Lighting.ShadowSoftness; originalLighting.ClockTime = Lighting.ClockTime
    originalLighting.GeographicLatitude = Lighting.GeographicLatitude; originalLighting.ExposureCompensation = Lighting.ExposureCompensation
    originalLighting.FogColor = Lighting.FogColor; originalLighting.FogEnd = Lighting.FogEnd; originalLighting.FogStart = Lighting.FogStart
    pcall(function()
        if gethiddenproperty then originalLighting.Technology = gethiddenproperty(Lighting, "Technology")
        else originalLighting.Technology = Lighting.Technology end
    end)
end

local function applyGraphics(state)
    if state then
        if not graphicsEnabled then
            if next(originalLighting) == nil then captureOriginalLighting() end
            graphicsEnabled = true
        end
        if not roosySky then
            roosySky = Instance.new("Sky"); roosySky.Name = "RoosySky"
            local skyId = "rbxassetid://921881989"
            roosySky.SkyboxBk = skyId; roosySky.SkyboxDn = skyId; roosySky.SkyboxFt = skyId
            roosySky.SkyboxLf = skyId; roosySky.SkyboxRt = skyId; roosySky.SkyboxUp = skyId
            roosySky.Parent = Lighting
        end
        if not roosyAtmosphere then
            roosyAtmosphere = Instance.new("Atmosphere"); roosyAtmosphere.Name = "AtmosphereDivine"
            roosyAtmosphere.Density = 0.25; roosyAtmosphere.Offset = 0.25
            roosyAtmosphere.Color = Color3.fromRGB(255, 255, 255); roosyAtmosphere.Decay = Color3.fromRGB(255, 255, 47)
            roosyAtmosphere.Glare = 1; roosyAtmosphere.Haze = 2.03; roosyAtmosphere.Parent = Lighting
        end
        if not roosyBloom then
            roosyBloom = Instance.new("BloomEffect"); roosyBloom.Name = "RoosyGlow"
            roosyBloom.Intensity = 0.4; roosyBloom.Size = 24; roosyBloom.Threshold = 1.2; roosyBloom.Parent = Lighting
        end
        Lighting.Ambient = Color3.fromRGB(170, 170, 0); Lighting.Brightness = 2
        Lighting.ColorShift_Bottom = Color3.fromRGB(170, 170, 0); Lighting.ColorShift_Top = Color3.fromRGB(170, 170, 0)
        Lighting.EnvironmentDiffuseScale = 0.7; Lighting.EnvironmentSpecularScale = 0.5
        Lighting.GlobalShadows = true; Lighting.OutdoorAmbient = Color3.fromRGB(212, 212, 212)
        Lighting.ShadowSoftness = 0.2; Lighting.ClockTime = 14; Lighting.GeographicLatitude = 5
        Lighting.ExposureCompensation = -2; Lighting.FogColor = Color3.fromRGB(0, 255, 0)
        Lighting.FogEnd = 750; Lighting.FogStart = 0
        pcall(function()
            if sethiddenproperty then sethiddenproperty(Lighting, "Technology", Enum.Technology.Voxel)
            else Lighting.Technology = Enum.Technology.Voxel end
        end)
        if clockTimeConnection then clockTimeConnection:Disconnect() end
        clockTimeConnection = RunService.Heartbeat:Connect(function() Lighting.ClockTime = 14 end)
    else
        if clockTimeConnection then clockTimeConnection:Disconnect(); clockTimeConnection = nil end
        if originalLighting.Ambient then
            Lighting.Ambient = originalLighting.Ambient; Lighting.Brightness = originalLighting.Brightness
            Lighting.ColorShift_Bottom = originalLighting.ColorShift_Bottom; Lighting.ColorShift_Top = originalLighting.ColorShift_Top
            Lighting.EnvironmentDiffuseScale = originalLighting.EnvironmentDiffuseScale
            Lighting.EnvironmentSpecularScale = originalLighting.EnvironmentSpecularScale
            Lighting.GlobalShadows = originalLighting.GlobalShadows; Lighting.OutdoorAmbient = originalLighting.OutdoorAmbient
            Lighting.ShadowSoftness = originalLighting.ShadowSoftness; Lighting.ClockTime = originalLighting.ClockTime
            Lighting.GeographicLatitude = originalLighting.GeographicLatitude
            Lighting.ExposureCompensation = originalLighting.ExposureCompensation
            Lighting.FogColor = originalLighting.FogColor; Lighting.FogEnd = originalLighting.FogEnd; Lighting.FogStart = originalLighting.FogStart
            if originalLighting.Technology then
                pcall(function()
                    if sethiddenproperty then sethiddenproperty(Lighting, "Technology", originalLighting.Technology)
                    else Lighting.Technology = originalLighting.Technology end
                end)
            end
        end
        if roosySky then roosySky:Destroy(); roosySky = nil end
        if roosyAtmosphere then roosyAtmosphere:Destroy(); roosyAtmosphere = nil end
        if roosyBloom then roosyBloom:Destroy(); roosyBloom = nil end
        graphicsEnabled = false
        if fpsBoostEnabled then applyFPSBoost() end
    end
end

-- ========== ESP & HIGHEST VALUE ==========
local playerESPEnabled = false; local playerESPObjects = {}
local function updatePlayerESP()
    for _, obj in ipairs(playerESPObjects) do pcall(function() obj:Destroy() end) end; playerESPObjects = {}
    if not playerESPEnabled then return end
    local function addESP(plr)
        if plr == player then return end
        if not plr.Character then return end
        local char = plr.Character; local head = char:FindFirstChild("Head"); if not head then return end
        local highlight = Instance.new("Highlight", char); highlight.FillTransparency = 0.7; highlight.OutlineColor = Color3.fromRGB(255,255,0); highlight.OutlineTransparency = 0; highlight.FillColor = Color3.fromRGB(255,255,0); table.insert(playerESPObjects, highlight)
        local billboard = Instance.new("BillboardGui", head); billboard.Size = UDim2.new(0,80,0,18); billboard.StudsOffset = Vector3.new(0,1.8,0); billboard.AlwaysOnTop = true
        local frame = Instance.new("Frame", billboard); frame.Size = UDim2.new(1,0,1,0); frame.BackgroundColor3 = Color3.fromRGB(0,0,0); frame.BackgroundTransparency = 0.5; frame.BorderSizePixel = 0; Instance.new("UICorner", frame).CornerRadius = UDim.new(0,2)
        local stroke = Instance.new("UIStroke", frame); stroke.Thickness = 0.6; stroke.Color = Color3.fromRGB(255,255,0)
        local nameLabel = Instance.new("TextLabel", frame); nameLabel.Size = UDim2.new(1,-2,1,0); nameLabel.Position = UDim2.new(0,1,0,0); nameLabel.BackgroundTransparency = 1; nameLabel.Text = plr.Name; nameLabel.TextColor3 = Color3.fromRGB(255,255,0); nameLabel.Font = Enum.Font.GothamBold; nameLabel.TextSize = 8; table.insert(playerESPObjects, billboard)
    end
    for _, plr in ipairs(Players:GetPlayers()) do addESP(plr) end
    Players.PlayerAdded:Connect(function(plr) plr.CharacterAdded:Connect(function(char) if playerESPEnabled then task.wait(0.5); addESP(plr) end end) end)
end

local highestValueEnabled = false; local highestValueObjects = {}
local function clearHighestValueESP() for _, obj in ipairs(highestValueObjects) do pcall(function() obj:Destroy() end) end; highestValueObjects = {} end
local function findHighestBrainrotSource()
    local bestGui, bestValue = nil, nil
    for _, inst in ipairs(Workspace:GetDescendants()) do
        if inst:IsA("TextLabel") or inst:IsA("TextBox") then
            local text = inst.Text
            if type(text) == "string" and text ~= "" and string.find(text, "M/s", 1, true) then
                local numStr = string.match(text, "%$?%s*([%d%.]+)%s*[Mm]/s")
                if numStr then
                    local value = tonumber(numStr)
                    if value then
                        local guiAncestor = inst:FindFirstAncestorWhichIsA("BillboardGui") or inst:FindFirstAncestorWhichIsA("SurfaceGui")
                        if guiAncestor and (not bestValue or value > bestValue) then bestValue = value; bestGui = guiAncestor end
                    end
                end
            end
        end
    end
    return bestGui, bestValue
end
local function getBrainrotNameFromGui(sourceGui)
    if not sourceGui then return nil end
    for _, inst in ipairs(sourceGui:GetDescendants()) do
        if inst:IsA("TextLabel") or inst:IsA("TextBox") then
            local text = inst.Text
            if type(text) == "string" and text ~= "" then
                if not string.find(text, "M/s", 1, true) and not string.find(text, "%$", 1, true) and string.find(text, "%a") then return text end
            end
        end
    end
    return nil
end
local function showHighestValueESP(sourceGui, value)
    clearHighestValueESP()
    if not sourceGui then return end
    local parentPart = nil
    local adornee = sourceGui.Adornee
    if adornee and adornee:IsA("BasePart") then parentPart = adornee
    else parentPart = sourceGui:FindFirstAncestorWhichIsA("BasePart")
        if not parentPart then local model = sourceGui:FindFirstAncestorWhichIsA("Model") if model then parentPart = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart") end end
    end
    if not parentPart then return end
    local highlight = Instance.new("Highlight"); highlight.FillTransparency = 0.7; highlight.OutlineColor = Color3.fromRGB(255,255,0); highlight.OutlineTransparency = 0; highlight.FillColor = Color3.fromRGB(255,255,0); highlight.Parent = parentPart; table.insert(highestValueObjects, highlight)
    local billboard = Instance.new("BillboardGui"); billboard.Size = UDim2.new(0, 70, 0, 20); billboard.StudsOffset = Vector3.new(0, 1.8, 0); billboard.AlwaysOnTop = true; billboard.Parent = parentPart; table.insert(highestValueObjects, billboard)
    local frame = Instance.new("Frame", billboard); frame.Size = UDim2.new(1,0,1,0); frame.BackgroundColor3 = Color3.fromRGB(0,0,0); frame.BackgroundTransparency = 0.5; frame.BorderSizePixel = 0; Instance.new("UICorner", frame).CornerRadius = UDim.new(0,2); local stroke = Instance.new("UIStroke", frame); stroke.Thickness = 0.6; stroke.Color = Color3.fromRGB(255,255,0)
    local nameLabel = Instance.new("TextLabel", frame); nameLabel.Size = UDim2.new(1, -2, 0.5, -1); nameLabel.Position = UDim2.new(0, 1, 0, 0); nameLabel.BackgroundTransparency = 1; nameLabel.Text = getBrainrotNameFromGui(sourceGui) or "???"; nameLabel.TextColor3 = Color3.fromRGB(255,255,0); nameLabel.Font = Enum.Font.GothamBold; nameLabel.TextSize = 7; nameLabel.TextWrapped = true
    local moneyLabel = Instance.new("TextLabel", frame); moneyLabel.Size = UDim2.new(1, -2, 0.5, -1); moneyLabel.Position = UDim2.new(0, 1, 0.5, 0); moneyLabel.BackgroundTransparency = 1; moneyLabel.Text = string.format("$%sM/s", tostring(value or "?")); moneyLabel.TextColor3 = Color3.fromRGB(255,255,0); moneyLabel.Font = Enum.Font.GothamBold; moneyLabel.TextSize = 7
end
local function scanHighestValue()
    if not highestValueEnabled then return end
    task.spawn(function()
        local char = player.Character
        if not char or not char:FindFirstChild("HumanoidRootPart") then return end
        clearHighestValueESP()
        local sourceGui, value = findHighestBrainrotSource()
        if sourceGui then showHighestValueESP(sourceGui, value) end
    end)
end
local function startHighestValueLoop()
    if not highestValueEnabled then return end
    scanHighestValue()
    while highestValueEnabled do task.wait(5) scanHighestValue() end
end

-- ========== BASE TIMER ESP ==========
local baseTimerEspEnabled = false
local baseEspInstances = {}
local baseEspThread

local function createBaseESP(plot, mainPart)
    if baseEspInstances[plot.Name] then
        local old = baseEspInstances[plot.Name]
        if old.highlight then old.highlight:Destroy() end
        if old.billboard then old.billboard:Destroy() end
    end
    local highlight = Instance.new("Highlight"); highlight.FillTransparency = 0.7; highlight.OutlineColor = Color3.fromRGB(255, 255, 0); highlight.OutlineTransparency = 0; highlight.FillColor = Color3.fromRGB(255, 255, 0); highlight.Parent = mainPart
    local billboard = Instance.new("BillboardGui"); billboard.Name = "TacoHub_BaseTimer_" .. plot.Name; billboard.Size = UDim2.new(0, 60, 0, 12); billboard.StudsOffset = Vector3.new(0, 1.5, 0); billboard.AlwaysOnTop = true; billboard.Adornee = mainPart; billboard.MaxDistance = 1000; billboard.Parent = plot
    local frame = Instance.new("Frame", billboard); frame.Size = UDim2.new(1, 0, 1, 0); frame.BackgroundColor3 = Color3.fromRGB(0, 0, 0); frame.BackgroundTransparency = 0.5; frame.BorderSizePixel = 0; Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 2)
    local label = Instance.new("TextLabel", frame); label.Size = UDim2.new(1, -2, 1, 0); label.Position = UDim2.new(0, 1, 0, 0); label.BackgroundTransparency = 1; label.TextColor3 = Color3.fromRGB(255, 255, 0); label.Font = Enum.Font.GothamBold; label.TextSize = 7; label.TextXAlignment = Enum.TextXAlignment.Center
    baseEspInstances[plot.Name] = {highlight = highlight, billboard = billboard}
    return billboard, highlight
end

local function updateBaseESP()
    local plotsFolder = workspace:FindFirstChild("Plots")
    if not plotsFolder then return end
    for _, plot in ipairs(plotsFolder:GetChildren()) do
        local purchases = plot:FindFirstChild("Purchases"); local plotBlock = purchases and purchases:FindFirstChild("PlotBlock")
        local mainPart = plotBlock and plotBlock:FindFirstChild("Main"); local data = baseEspInstances[plot.Name]
        local timeLabel = mainPart and mainPart:FindFirstChild("BillboardGui") and mainPart.BillboardGui:FindFirstChild("RemainingTime")
        if timeLabel and mainPart then
            if not data then data = {billboard = createBaseESP(plot, mainPart)} end
            local label = data.billboard and data.billboard:FindFirstChild("Frame") and data.billboard.Frame:FindFirstChild("TextLabel")
            if label then label.Text = timeLabel.Text end
        elseif data then
            if data.highlight then data.highlight:Destroy() end
            if data.billboard then data.billboard:Destroy() end
            baseEspInstances[plot.Name] = nil
        end
    end
end

local function startBaseTimerESP()
    if baseEspThread then return end
    baseEspThread = RunService.RenderStepped:Connect(updateBaseESP)
end
local function stopBaseTimerESP()
    if baseEspThread then baseEspThread:Disconnect(); baseEspThread = nil end
    for _, data in pairs(baseEspInstances) do
        if data.highlight then data.highlight:Destroy() end
        if data.billboard then data.billboard:Destroy() end
    end
    baseEspInstances = {}
end

-- ========== AUTO GRAB ==========
local autoGrabEnabled = false
local stealRadius = Config.StealRadius
local stealDuration = Config.StealDuration
local isStealing = false
local StealData = {}
local lastStealTick = 0

local stealBarFrame, stealFill, stealPctLbl
do
    stealBarFrame = Instance.new("Frame", screenGui)
    stealBarFrame.Name = "TacoHubStealBar"
    stealBarFrame.Size = UDim2.new(0, 170, 0, 22)
    stealBarFrame.Position = UDim2.new(0.5, -85, 0.7, 0)
    stealBarFrame.BackgroundColor3 = BG
    stealBarFrame.BackgroundTransparency = 0.1
    stealBarFrame.BorderSizePixel = 0
    stealBarFrame.ZIndex = 35
    stealBarFrame.Visible = false
    Instance.new("UICorner", stealBarFrame).CornerRadius = UDim.new(0, 5)
    Instance.new("UIStroke", stealBarFrame).Color = ACCENT
    Instance.new("UIStroke", stealBarFrame).Thickness = 1

    local titleLbl = Instance.new("TextLabel", stealBarFrame)
    titleLbl.Size = UDim2.new(0, 80, 0, 12)
    titleLbl.Position = UDim2.new(0, 6, 0, 1)
    titleLbl.BackgroundTransparency = 1
    titleLbl.Text = "STEALING..."
    titleLbl.TextColor3 = TEXT
    titleLbl.Font = Enum.Font.GothamBold
    titleLbl.TextSize = 8
    titleLbl.TextXAlignment = Enum.TextXAlignment.Left
    titleLbl.ZIndex = 36

    stealPctLbl = Instance.new("TextLabel", stealBarFrame)
    stealPctLbl.Size = UDim2.new(0, 40, 0, 12)
    stealPctLbl.Position = UDim2.new(1, -46, 0, 1)
    stealPctLbl.BackgroundTransparency = 1
    stealPctLbl.Text = "0%"
    stealPctLbl.TextColor3 = TEXT
    stealPctLbl.Font = Enum.Font.GothamBlack
    stealPctLbl.TextSize = 8
    stealPctLbl.TextXAlignment = Enum.TextXAlignment.Right
    stealPctLbl.ZIndex = 36

    local track = Instance.new("Frame", stealBarFrame)
    track.Size = UDim2.new(1, -12, 0, 4)
    track.Position = UDim2.new(0, 6, 0, 14)
    track.BackgroundColor3 = Color3.fromRGB(30, 22, 15)
    track.BorderSizePixel = 0
    track.ZIndex = 36
    Instance.new("UICorner", track).CornerRadius = UDim.new(0, 2)

    stealFill = Instance.new("Frame", track)
    stealFill.Size = UDim2.new(0, 0, 1, 0)
    stealFill.BackgroundColor3 = ACCENT
    stealFill.BorderSizePixel = 0
    stealFill.ZIndex = 37
    Instance.new("UICorner", stealFill).CornerRadius = UDim.new(0, 2)
end

local function resetStealBar() stealPctLbl.Text = "0%"; stealFill.Size = UDim2.new(0, 0, 1, 0) end

local function isMyPlotByName(pn)
    local plots = workspace:FindFirstChild("Plots")
    if not plots then return false end
    local plot = plots:FindFirstChild(pn)
    if not plot then return false end
    local sign = plot:FindFirstChild("PlotSign")
    if sign then
        local yb = sign:FindFirstChild("YourBase")
        if yb and yb:IsA("BillboardGui") then return yb.Enabled == true end
    end
    return false
end

local function findNearestPrompt()
    local char = player.Character
    if not char then return nil end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end
    local plots = workspace:FindFirstChild("Plots")
    if not plots then return nil end
    local np, nd = nil, math.huge
    for _, plot in ipairs(plots:GetChildren()) do
        if isMyPlotByName(plot.Name) then continue end
        local podiums = plot:FindFirstChild("AnimalPodiums")
        if not podiums then continue end
        for _, pod in ipairs(podiums:GetChildren()) do
            pcall(function()
                local base = pod:FindFirstChild("Base")
                local spawn = base and base:FindFirstChild("Spawn")
                if spawn then
                    local dist = (spawn.Position - hrp.Position).Magnitude
                    if dist < nd and dist <= stealRadius then
                        local att = spawn:FindFirstChild("PromptAttachment")
                        if att then
                            for _, ch in ipairs(att:GetChildren()) do
                                if ch:IsA("ProximityPrompt") then np = ch; nd = dist; break end
                            end
                        end
                    end
                end
            end)
        end
    end
    return np
end

local function executeSteal(prompt)
    if not prompt then return end
    if isStealing then return end
    if tick() - lastStealTick < 0.1 then return end

    if not StealData[prompt] then
        StealData[prompt] = {hold = {}, trigger = {}, ready = true}
        pcall(function()
            if getconnections then
                for _, c in ipairs(getconnections(prompt.PromptButtonHoldBegan)) do
                    if c.Function then table.insert(StealData[prompt].hold, c.Function) end
                end
                for _, c in ipairs(getconnections(prompt.Triggered)) do
                    if c.Function then table.insert(StealData[prompt].trigger, c.Function) end
                end
            end
        end)
    end
    local data = StealData[prompt]
    if not data.ready then return end
    data.ready = false
    isStealing = true
    local startTime = tick()
    lastStealTick = startTime

    stealBarFrame.Visible = true

    local progressHeartbeat
    progressHeartbeat = RunService.Heartbeat:Connect(function()
        local elapsed = tick() - startTime
        local progress = math.clamp(elapsed / stealDuration, 0, 1)
        pcall(function()
            stealFill.Size = UDim2.new(progress, 0, 1, 0)
            stealPctLbl.Text = math.floor(progress * 100) .. "%"
        end)
        if progress >= 1 then progressHeartbeat:Disconnect() end
    end)

    task.spawn(function()
        for _, f in ipairs(data.hold) do task.spawn(f) end
        task.wait(stealDuration)
        for _, f in ipairs(data.trigger) do task.spawn(f) end
        if progressHeartbeat then progressHeartbeat:Disconnect() end
        resetStealBar()
        data.ready = true
        task.wait(0.3)
        isStealing = false
        stealBarFrame.Visible = false
    end)
end

local grabHeartbeat = nil
local function startAutoGrabLoop()
    if grabHeartbeat then grabHeartbeat:Disconnect() end
    grabHeartbeat = RunService.Heartbeat:Connect(function()
        if not autoGrabEnabled then return end
        if isStealing then return end
        local prompt = findNearestPrompt()
        if prompt then executeSteal(prompt) end
    end)
end

local function stopAutoGrabLoop()
    if grabHeartbeat then grabHeartbeat:Disconnect(); grabHeartbeat = nil end
    if isStealing then isStealing = false; resetStealBar() end
    stealBarFrame.Visible = false
end

local function onAutoGrabToggle(state)
    autoGrabEnabled = state
    Config.AutoGrab = state
    SaveConfig()
    if state then startAutoGrabLoop() else stopAutoGrabLoop() end
end

-- ========== FLOAT (тако-стиль) ==========
local floatActive = false
local floatGui = nil
local floatBtn = nil
local floatPlatform = nil
local floatHeartbeat = nil

local function startFloat()
    if floatHeartbeat then floatHeartbeat:Disconnect() end
    local char = player.Character
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    if floatPlatform then floatPlatform:Destroy() end
    floatPlatform = Instance.new("Part")
    floatPlatform.Size = Vector3.new(6, 1, 6)
    floatPlatform.Anchored = true; floatPlatform.CanCollide = true; floatPlatform.Transparency = 1
    floatPlatform.Parent = workspace
    local bat = player.Backpack:FindFirstChild("Bat")
    if bat and char:FindFirstChildOfClass("Humanoid") then char:FindFirstChildOfClass("Humanoid"):EquipTool(bat) end
    floatHeartbeat = RunService.Heartbeat:Connect(function()
        if not floatActive then return end
        local c = player.Character; local h = c and c:FindFirstChild("HumanoidRootPart")
        if h and floatPlatform then floatPlatform.Position = h.Position - Vector3.new(0, 3, 0) end
    end)
end

local function stopFloat()
    if floatHeartbeat then floatHeartbeat:Disconnect(); floatHeartbeat = nil end
    if floatPlatform then floatPlatform:Destroy(); floatPlatform = nil end
end

local function updateFloatButton()
    if not floatBtn then return end
    if floatActive then floatBtn.Text = "ON"; floatBtn.BackgroundColor3 = Color3.fromRGB(0, 180, 0)
    else floatBtn.Text = "OFF"; floatBtn.BackgroundColor3 = Color3.fromRGB(180, 0, 0) end
end

local function toggleFloatActive()
    floatActive = not floatActive; updateFloatButton()
    if floatActive then startFloat() else stopFloat() end
end

local function createFloatGui()
    if floatGui then return end
    floatGui = Instance.new("ScreenGui"); floatGui.Name = "FloatGui"; floatGui.ResetOnSpawn = false
    floatGui.Parent = player:WaitForChild("PlayerGui")
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0, 90, 0, 44); frame.Position = UDim2.new(1, -100, 0, 0)
    frame.BackgroundColor3 = BG; frame.BorderSizePixel = 0
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 6)
    Instance.new("UIStroke", frame).Color = ACCENT
    frame.Parent = floatGui
    local titleLabel = Instance.new("TextLabel"); titleLabel.Size = UDim2.new(1, -4, 0, 12); titleLabel.Position = UDim2.new(0, 2, 0, 1)
    titleLabel.BackgroundTransparency = 1; titleLabel.Text = "Float"; titleLabel.TextColor3 = TEXT
    titleLabel.Font = Enum.Font.GothamBold; titleLabel.TextSize = 7; titleLabel.TextXAlignment = Enum.TextXAlignment.Center
    titleLabel.Parent = frame
    floatBtn = Instance.new("TextButton"); floatBtn.Size = UDim2.new(0, 78, 0, 20); floatBtn.Position = UDim2.new(0.5, -39, 0, 20)
    floatBtn.Font = Enum.Font.GothamBold; floatBtn.TextSize = 7; floatBtn.TextColor3 = TEXT
    floatBtn.BackgroundColor3 = Color3.fromRGB(60, 45, 30); floatBtn.Parent = frame
    Instance.new("UICorner", floatBtn).CornerRadius = UDim.new(0, 3)
    floatBtn.MouseButton1Click:Connect(toggleFloatActive)
    updateFloatButton()
end

-- ========== DROP (тако-стиль) ==========
local dropActive = false; local dropEnabled = false; local dropGui = nil; local dropBtn = nil

local function runDropBrainrot()
    if dropEnabled then return end
    dropEnabled = true
    task.spawn(function()
        local colConn = RunService.Stepped:Connect(function()
            if not dropEnabled then return end
            for _, p in ipairs(Players:GetPlayers()) do
                if p ~= player and p.Character then
                    for _, part in ipairs(p.Character:GetChildren()) do
                        if part:IsA("BasePart") then pcall(function() part.CanCollide = false end) end
                    end
                end
            end
        end)
        task.spawn(function()
            while dropEnabled do
                RunService.Heartbeat:Wait()
                local c = player.Character; local root = c and c:FindFirstChild("HumanoidRootPart")
                if not root then continue end
                local vel = root.Velocity
                pcall(function() root.Velocity = vel*10000 + Vector3.new(0,10000,0) end)
                RunService.RenderStepped:Wait()
                if root and root.Parent then pcall(function() root.Velocity = vel end) end
                RunService.Stepped:Wait()
                if root and root.Parent then pcall(function() root.Velocity = vel + Vector3.new(0,0.1,0) end) end
            end
        end)
        task.wait(0.15)
        dropEnabled = false
        pcall(function() colConn:Disconnect() end)
    end)
end

local function createDropGui()
    if dropGui then return end
    dropGui = Instance.new("ScreenGui"); dropGui.Name = "DropGui"; dropGui.ResetOnSpawn = false
    dropGui.Parent = player:WaitForChild("PlayerGui")
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0, 90, 0, 44); frame.Position = UDim2.new(1, -100, 0, 46)
    frame.BackgroundColor3 = BG; frame.BorderSizePixel = 0
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 6)
    Instance.new("UIStroke", frame).Color = ACCENT
    frame.Parent = dropGui
    local titleLabel = Instance.new("TextLabel"); titleLabel.Size = UDim2.new(1, -4, 0, 12); titleLabel.Position = UDim2.new(0, 2, 0, 1)
    titleLabel.BackgroundTransparency = 1; titleLabel.Text = "Drop"; titleLabel.TextColor3 = TEXT
    titleLabel.Font = Enum.Font.GothamBold; titleLabel.TextSize = 7; titleLabel.TextXAlignment = Enum.TextXAlignment.Center
    titleLabel.Parent = frame
    dropBtn = Instance.new("TextButton"); dropBtn.Size = UDim2.new(0, 78, 0, 20); dropBtn.Position = UDim2.new(0.5, -39, 0, 20)
    dropBtn.Font = Enum.Font.GothamBold; dropBtn.TextSize = 7; dropBtn.TextColor3 = TEXT
    dropBtn.BackgroundColor3 = Color3.fromRGB(180, 70, 30); dropBtn.Parent = frame; dropBtn.Text = "DROP"
    Instance.new("UICorner", dropBtn).CornerRadius = UDim.new(0, 3)
    dropBtn.MouseButton1Click:Connect(function() runDropBrainrot() end)
end

-- ========== INSTANT CLONER (тако-стиль) ==========
local clonerEnabled = false; local clonerGui = nil; local clonerBtn = nil

local function doCloneSwap()
    local char = player.Character
    if not char then return end
    local cloner = char:FindFirstChild("Quantum Cloner") or player.Backpack:FindFirstChild("Quantum Cloner")
    if not cloner then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then hum:EquipTool(cloner) end
    task.wait(0.4)
    local viewport = workspace.CurrentCamera.ViewportSize
    local x, y = viewport.X * 0.5, viewport.Y * 0.5
    pcall(function() VIM:SendMouseButtonEvent(x, y, 0, true, game, 1) task.wait(0.05) VIM:SendMouseButtonEvent(x, y, 0, false, game, 1) task.wait(0.05) end)
    task.spawn(function()
        local found = false
        for i = 1, 40 do
            local pg = player:FindFirstChild("PlayerGui")
            if not pg then break end
            for _, v in pairs(pg:GetDescendants()) do
                if (v:IsA("TextLabel") or v:IsA("TextButton")) and v.Text:find("Change With Clone") then
                    local btn = v:IsA("GuiButton") and v or v:FindFirstAncestorOfClass("TextButton") or v:FindFirstAncestorOfClass("ImageButton")
                    if btn and btn.Visible and btn.Active then
                        found = true
                        local p, s = btn.AbsolutePosition, btn.AbsoluteSize
                        pcall(function()
                            VIM:SendMouseButtonEvent(p.X + s.X/2, p.Y + s.Y/2 + 58, 0, true, game, 0)
                            task.wait(0.05)
                            VIM:SendMouseButtonEvent(p.X + s.X/2, p.Y + s.Y/2 + 58, 0, false, game, 0)
                        end)
                        break
                    end
                end
            end
            if found then break end
            task.wait(0.05)
        end
        if not found then warn("Кнопка 'Change With Clone' не найдена") end
    end)
end

local function createClonerGui()
    if clonerGui then return end
    clonerGui = Instance.new("ScreenGui"); clonerGui.Name = "InstantClonerGui"; clonerGui.ResetOnSpawn = false
    clonerGui.Parent = player:WaitForChild("PlayerGui")
    local frame = Instance.new("Frame", clonerGui)
    frame.Size = UDim2.new(0, 90, 0, 44); frame.Position = UDim2.new(1, -100, 0, 92)
    frame.BackgroundColor3 = BG; frame.BorderSizePixel = 0
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 6); Instance.new("UIStroke", frame).Color = ACCENT
    local titleLabel = Instance.new("TextLabel"); titleLabel.Size = UDim2.new(1, -4, 0, 12); titleLabel.Position = UDim2.new(0, 2, 0, 1)
    titleLabel.BackgroundTransparency = 1; titleLabel.Text = "Cloner"; titleLabel.TextColor3 = TEXT
    titleLabel.Font = Enum.Font.GothamBold; titleLabel.TextSize = 7; titleLabel.TextXAlignment = Enum.TextXAlignment.Center
    titleLabel.Parent = frame
    clonerBtn = Instance.new("TextButton", frame); clonerBtn.Size = UDim2.new(0, 78, 0, 20); clonerBtn.Position = UDim2.new(0.5, -39, 0, 20)
    clonerBtn.Text = "Clone"; clonerBtn.BackgroundColor3 = Color3.fromRGB(60, 45, 30); clonerBtn.TextColor3 = TEXT
    clonerBtn.Font = Enum.Font.GothamBold; clonerBtn.TextSize = 7; Instance.new("UICorner", clonerBtn).CornerRadius = UDim.new(0, 3)
    clonerBtn.MouseButton1Click:Connect(doCloneSwap)
end

local function enableCloner()
    if clonerEnabled then return end
    clonerEnabled = true; Config.InstantCloner = true; SaveConfig()
    if not clonerGui then createClonerGui() end; clonerGui.Enabled = true
end
local function disableCloner()
    clonerEnabled = false; Config.InstantCloner = false; SaveConfig()
    if clonerGui then clonerGui.Enabled = false end
end

-- ========== CARPET SPEED (тако-стиль) ==========
local carpetActive = false; local carpetSpeedValue = Config.CarpetSpeedValue
local carpetHeartbeat = nil; local carpetGui = nil; local carpetBtn = nil

local function startCarpetLoop()
    if carpetHeartbeat then carpetHeartbeat:Disconnect() end
    carpetHeartbeat = RunService.Heartbeat:Connect(function()
        if not carpetActive then return end
        local char = player.Character; if not char then return end
        local hrp = char:FindFirstChild("HumanoidRootPart")
        local tool = char:FindFirstChild("Flying Carpet")
        if not tool then tool = player.Backpack:FindFirstChild("Flying Carpet")
            if tool then local hum = char:FindFirstChildOfClass("Humanoid") if hum then hum:EquipTool(tool) end end
        end
        if hrp and tool then
            local hum = char:FindFirstChildOfClass("Humanoid")
            if hum then
                if hum.MoveDirection.Magnitude > 0 then
                    local flatDir = Vector3.new(hum.MoveDirection.X, 0, hum.MoveDirection.Z).Unit
                    hrp.Velocity = Vector3.new(flatDir.X * carpetSpeedValue, hrp.Velocity.Y, flatDir.Z * carpetSpeedValue)
                else hrp.Velocity = Vector3.new(0, hrp.Velocity.Y, 0) end
            end
        end
    end)
end

local function stopCarpetLoop() if carpetHeartbeat then carpetHeartbeat:Disconnect(); carpetHeartbeat = nil end end

local function updateCarpetButton()
    if not carpetBtn then return end
    if carpetActive then carpetBtn.Text = "ON"; carpetBtn.BackgroundColor3 = Color3.fromRGB(0, 180, 0)
    else carpetBtn.Text = "OFF"; carpetBtn.BackgroundColor3 = Color3.fromRGB(180, 0, 0) end
end

local function setCarpetSpeedEnabled(enabled)
    carpetActive = enabled
    if enabled then
        local tool = player.Backpack:FindFirstChild("Flying Carpet")
        if tool and player.Character then
            local hum = player.Character:FindFirstChildOfClass("Humanoid")
            if hum then hum:EquipTool(tool) end
        end
        startCarpetLoop()
    else
        local char = player.Character
        if char then
            local hrp = char:FindFirstChild("HumanoidRootPart")
            if hrp then hrp.Velocity = Vector3.new(0, hrp.Velocity.Y, 0) end
            local tool = char:FindFirstChild("Flying Carpet")
            if tool then tool.Parent = player.Backpack end
        end
        stopCarpetLoop()
    end
    updateCarpetButton()
end

local function toggleCarpetSpeedFromButton() setCarpetSpeedEnabled(not carpetActive) end

local function createCarpetGui()
    if carpetGui then return end
    carpetGui = Instance.new("ScreenGui"); carpetGui.Name = "CarpetSpeedGui"; carpetGui.ResetOnSpawn = false
    carpetGui.Parent = player:WaitForChild("PlayerGui")
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0, 90, 0, 44); frame.Position = UDim2.new(1, -100, 0, 138)
    frame.BackgroundColor3 = BG; frame.BorderSizePixel = 0
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 6); Instance.new("UIStroke", frame).Color = ACCENT
    frame.Parent = carpetGui
    local titleLabel = Instance.new("TextLabel"); titleLabel.Size = UDim2.new(1, -4, 0, 12); titleLabel.Position = UDim2.new(0, 2, 0, 1)
    titleLabel.BackgroundTransparency = 1; titleLabel.Text = "Carpet"; titleLabel.TextColor3 = TEXT
    titleLabel.Font = Enum.Font.GothamBold; titleLabel.TextSize = 7; titleLabel.TextXAlignment = Enum.TextXAlignment.Center
    titleLabel.Parent = frame
    carpetBtn = Instance.new("TextButton"); carpetBtn.Size = UDim2.new(0, 78, 0, 20); carpetBtn.Position = UDim2.new(0.5, -39, 0, 20)
    carpetBtn.Font = Enum.Font.GothamBold; carpetBtn.TextSize = 7; carpetBtn.TextColor3 = TEXT
    carpetBtn.BackgroundColor3 = Color3.fromRGB(60, 45, 30); carpetBtn.Parent = frame
    Instance.new("UICorner", carpetBtn).CornerRadius = UDim.new(0, 3)
    carpetBtn.MouseButton1Click:Connect(toggleCarpetSpeedFromButton)
    updateCarpetButton()
end

-- ========== INSTA RESET ==========
local resetDir = Config.ResetDir or "Left"; local resetStuds = Config.ResetStuds or 1000000
local dirButtons = {}; local studsBox

local function doAdvancedReset()
    local char = player.Character; local bp = player.Backpack
    local tool = bp:FindFirstChild("Flying Carpet") if not tool and char then tool = char:FindFirstChild("Flying Carpet") end
    if not tool or not char or not char:FindFirstChild("HumanoidRootPart") then warn("Flying Carpet not found!") return end
    local hrp = char:FindFirstChild("HumanoidRootPart"); local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then hum:EquipTool(tool) end
    local s = resetStuds; local d = resetDir; local dv = Vector3.new(0,0,0)
    if d == "Up" then dv = Vector3.new(0, s, 0) elseif d == "Down" then dv = Vector3.new(0, -s, 0)
    elseif d == "Left" then dv = Vector3.new(-s, 0, 0) elseif d == "Right" then dv = Vector3.new(s, 0, 0) end
    local targetCFrame = hrp.CFrame + dv; local lc = nil
    lc = RunService.Heartbeat:Connect(function()
        local cc = player.Character
        if cc then local chrp = cc:FindFirstChild("HumanoidRootPart"); local chum = cc:FindFirstChildOfClass("Humanoid")
            if chrp and chrp ~= hrp then lc:Disconnect() return end
            if chrp and chum and chum.Health > 0 then chrp.CFrame = targetCFrame else lc:Disconnect() end
        else lc:Disconnect() end
    end)
end

local function updateDirButtons()
    for _, data in ipairs(dirButtons) do
        if data.dir == resetDir then data.btn.BackgroundColor3 = Color3.fromRGB(200, 0, 0)
        else data.btn.BackgroundColor3 = Color3.fromRGB(60, 0, 0) end
    end
end

-- ========== FPS BOOSTER ==========
local fpsBoostEnabled = false
function applyFPSBoost()
    Lighting.GlobalShadows = not fpsBoostEnabled
    Lighting.FogEnd = fpsBoostEnabled and 1000 or 100000
    settings().Rendering.QualityLevel = fpsBoostEnabled and 2 or 7
    if Lighting:FindFirstChild("OutdoorAmbient") then Lighting.OutdoorAmbient = fpsBoostEnabled and Color3.new(1,1,1) or nil end
    for _, v in pairs(Workspace:GetDescendants()) do
        if v:IsA("ParticleEmitter") or v:IsA("Trail") then v.Enabled = not fpsBoostEnabled end
    end
end
local function toggleFPSBoost(state)
    fpsBoostEnabled = state; Config.FPSBoost = state; SaveConfig(); applyFPSBoost()
end

-- ========== LINE TO BASE ==========
local lineToBaseEnabled = false; local baseBeam, baseAtt0, baseAtt1 = nil, nil, nil

local function getMyBasePlot()
    local plots = workspace:FindFirstChild("Plots")
    if not plots then return nil end
    for _, plot in ipairs(plots:GetChildren()) do
        if plot:IsA("Model") and isMyPlotByName(plot.Name) then return plot end
    end
    return nil
end

local function setupBaseLine()
    if not lineToBaseEnabled then return end
    local char = player.Character; local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local plot = getMyBasePlot(); local sign = plot and plot:FindFirstChild("PlotSign")
    if not sign or not sign:IsA("BasePart") then return end
    if baseBeam then baseBeam:Destroy(); baseBeam = nil end
    if baseAtt0 then baseAtt0:Destroy(); baseAtt0 = nil end
    if baseAtt1 then baseAtt1:Destroy(); baseAtt1 = nil end
    baseAtt0 = Instance.new("Attachment"); baseAtt0.Parent = hrp
    baseAtt1 = Instance.new("Attachment"); baseAtt1.Parent = sign
    baseBeam = Instance.new("Beam"); baseBeam.Attachment0 = baseAtt0; baseBeam.Attachment1 = baseAtt1
    baseBeam.Color = ColorSequence.new(Color3.fromRGB(255, 255, 0))
    baseBeam.Width0 = 0.3; baseBeam.Width1 = 0.3; baseBeam.Parent = workspace
end

local function applyLineToBase(state)
    lineToBaseEnabled = state
    if state then setupBaseLine()
    else if baseBeam then baseBeam:Destroy(); baseBeam = nil end
         if baseAtt0 then baseAtt0:Destroy(); baseAtt0 = nil end
         if baseAtt1 then baseAtt1:Destroy(); baseAtt1 = nil end
    end
end
player.CharacterAdded:Connect(function() if lineToBaseEnabled then task.wait(1) setupBaseLine() end end)

-- ========== LINE TO HIGHEST ==========
local lineToHighestEnabled = false; local highestBeam, highestAtt0, highestAtt1 = nil, nil, nil

local function getHighestPart()
    local sourceGui = findHighestBrainrotSource()
    if not sourceGui then return nil end
    local parentPart = nil
    local adornee = sourceGui.Adornee
    if adornee and adornee:IsA("BasePart") then parentPart = adornee
    else parentPart = sourceGui:FindFirstAncestorWhichIsA("BasePart")
        if not parentPart then local model = sourceGui:FindFirstAncestorWhichIsA("Model")
            if model then parentPart = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart") end
        end
    end
    return parentPart
end

local function setupHighestLine()
    if not lineToHighestEnabled then return end
    local char = player.Character; local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local part = getHighestPart()
    if not part then if highestBeam then highestBeam.Enabled = false end return end
    if highestBeam then highestBeam:Destroy(); highestBeam = nil end
    if highestAtt0 then highestAtt0:Destroy(); highestAtt0 = nil end
    if highestAtt1 then highestAtt1:Destroy(); highestAtt1 = nil end
    highestAtt0 = Instance.new("Attachment"); highestAtt0.Parent = hrp
    highestAtt1 = Instance.new("Attachment"); highestAtt1.Parent = part
    highestBeam = Instance.new("Beam"); highestBeam.Attachment0 = highestAtt0; highestBeam.Attachment1 = highestAtt1
    highestBeam.Color = ColorSequence.new(Color3.fromRGB(255, 255, 0))
    highestBeam.Width0 = 0.3; highestBeam.Width1 = 0.3; highestBeam.Parent = workspace
end

local function applyLineToHighest(state)
    lineToHighestEnabled = state
    if state then
        setupHighestLine()
        task.spawn(function() while lineToHighestEnabled do task.wait(5) if lineToHighestEnabled then setupHighestLine() end end end)
    else
        if highestBeam then highestBeam:Destroy(); highestBeam = nil end
        if highestAtt0 then highestAtt0:Destroy(); highestAtt0 = nil end
        if highestAtt1 then highestAtt1:Destroy(); highestAtt1 = nil end
    end
end
player.CharacterAdded:Connect(function() if lineToHighestEnabled then task.wait(1) setupHighestLine() end end)

-- ========== НАПОЛНЕНИЕ ВКЛАДОК ==========
-- Func
local serverHopBtn = Instance.new("TextButton")
serverHopBtn.Size = UDim2.new(1, -8, 0, 30)
serverHopBtn.BackgroundColor3 = Color3.fromRGB(70, 180, 70)
serverHopBtn.BorderSizePixel = 0
serverHopBtn.Text = "SERVER HOP"
serverHopBtn.TextColor3 = TEXT
serverHopBtn.Font = Enum.Font.GothamBold
serverHopBtn.TextSize = 11
Instance.new("UICorner", serverHopBtn).CornerRadius = UDim.new(0, 7)
serverHopBtn.MouseButton1Click:Connect(serverHop)
featuresTab:AddItem(serverHopBtn)

local rejoinBtn = Instance.new("TextButton")
rejoinBtn.Size = UDim2.new(1, -8, 0, 30)
rejoinBtn.BackgroundColor3 = Color3.fromRGB(220, 100, 60)
rejoinBtn.BorderSizePixel = 0
rejoinBtn.Text = "REJOIN"
rejoinBtn.TextColor3 = TEXT
rejoinBtn.Font = Enum.Font.GothamBold
rejoinBtn.TextSize = 11
Instance.new("UICorner", rejoinBtn).CornerRadius = UDim.new(0, 7)
rejoinBtn.MouseButton1Click:Connect(rejoin)
featuresTab:AddItem(rejoinBtn)

featuresTab:AddItem(createToggle("Desync", Config.Desync, function(s) Config.Desync = s; SaveConfig(); if s then startDesync() else stopDesync() end end))
featuresTab:AddItem(createToggle("Auto Grab", Config.AutoGrab, onAutoGrabToggle))

-- Steal Radius
local stealRadiusRow = Instance.new("Frame")
stealRadiusRow.Size = UDim2.new(1, -8, 0, 38)
stealRadiusRow.BackgroundColor3 = Color3.fromRGB(50, 38, 25)
stealRadiusRow.BorderSizePixel = 0
Instance.new("UICorner", stealRadiusRow).CornerRadius = UDim.new(0, 7)
Instance.new("UIStroke", stealRadiusRow).Thickness = 1.5
stealRadiusRow.UIStroke.Color = Color3.fromRGB(100, 70, 40)

local stealRadiusLabel = Instance.new("TextLabel", stealRadiusRow)
stealRadiusLabel.Size = UDim2.new(0, 72, 1, 0)
stealRadiusLabel.Position = UDim2.new(0, 8, 0, 0)
stealRadiusLabel.BackgroundTransparency = 1
stealRadiusLabel.Text = "Steal Radius"
stealRadiusLabel.TextColor3 = TEXT
stealRadiusLabel.Font = Enum.Font.GothamSemibold
stealRadiusLabel.TextSize = 9
stealRadiusLabel.TextXAlignment = Enum.TextXAlignment.Left

local stealRadiusBox = Instance.new("TextBox", stealRadiusRow)
stealRadiusBox.Size = UDim2.new(0, 48, 0, 20)
stealRadiusBox.Position = UDim2.new(0, 84, 0.5, -10)
stealRadiusBox.BackgroundColor3 = Color3.fromRGB(30, 22, 15)
stealRadiusBox.BorderSizePixel = 0
stealRadiusBox.Text = tostring(Config.StealRadius)
stealRadiusBox.TextColor3 = Color3.fromRGB(255, 200, 120)
stealRadiusBox.Font = Enum.Font.Code
stealRadiusBox.TextSize = 9
stealRadiusBox.PlaceholderText = "20"
Instance.new("UICorner", stealRadiusBox).CornerRadius = UDim.new(0, 4)
Instance.new("UIStroke", stealRadiusBox).Thickness = 1
stealRadiusBox.UIStroke.Color = Color3.fromRGB(100, 70, 40)
stealRadiusBox.FocusLost:Connect(function()
    local num = tonumber(stealRadiusBox.Text)
    if num and num >= 1 then stealRadius = num; Config.StealRadius = num; SaveConfig()
    else stealRadiusBox.Text = tostring(stealRadius) end
end)
featuresTab:AddItem(stealRadiusRow)

-- Steal Duration
local stealDurationRow = Instance.new("Frame")
stealDurationRow.Size = UDim2.new(1, -8, 0, 38)
stealDurationRow.BackgroundColor3 = Color3.fromRGB(50, 38, 25)
stealDurationRow.BorderSizePixel = 0
Instance.new("UICorner", stealDurationRow).CornerRadius = UDim.new(0, 7)
Instance.new("UIStroke", stealDurationRow).Thickness = 1.5
stealDurationRow.UIStroke.Color = Color3.fromRGB(100, 70, 40)

local stealDurationLabel = Instance.new("TextLabel", stealDurationRow)
stealDurationLabel.Size = UDim2.new(0, 76, 1, 0)
stealDurationLabel.Position = UDim2.new(0, 8, 0, 0)
stealDurationLabel.BackgroundTransparency = 1
stealDurationLabel.Text = "Steal Dur (s)"
stealDurationLabel.TextColor3 = TEXT
stealDurationLabel.Font = Enum.Font.GothamSemibold
stealDurationLabel.TextSize = 9
stealDurationLabel.TextXAlignment = Enum.TextXAlignment.Left

local stealDurationBox = Instance.new("TextBox", stealDurationRow)
stealDurationBox.Size = UDim2.new(0, 48, 0, 20)
stealDurationBox.Position = UDim2.new(0, 88, 0.5, -10)
stealDurationBox.BackgroundColor3 = Color3.fromRGB(30, 22, 15)
stealDurationBox.BorderSizePixel = 0
stealDurationBox.Text = tostring(Config.StealDuration)
stealDurationBox.TextColor3 = Color3.fromRGB(255, 200, 120)
stealDurationBox.Font = Enum.Font.Code
stealDurationBox.TextSize = 9
stealDurationBox.PlaceholderText = "1.3"
Instance.new("UICorner", stealDurationBox).CornerRadius = UDim.new(0, 4)
Instance.new("UIStroke", stealDurationBox).Thickness = 1
stealDurationBox.UIStroke.Color = Color3.fromRGB(100, 70, 40)
stealDurationBox.FocusLost:Connect(function()
    local num = tonumber(stealDurationBox.Text)
    if num and num > 0 then stealDuration = num; Config.StealDuration = num; SaveConfig()
    else stealDurationBox.Text = tostring(stealDuration) end
end)
featuresTab:AddItem(stealDurationRow)

featuresTab:AddItem(createToggle("Float", Config.FloatEnabled, function(v)
    Config.FloatEnabled = v; SaveConfig()
    if v then if not floatGui then createFloatGui() end; floatGui.Enabled = true
    else if floatGui then floatGui.Enabled = false end; if floatActive then toggleFloatActive() end end
end))
featuresTab:AddItem(createToggle("Drop", Config.DropEnabled, function(v)
    Config.DropEnabled = v; SaveConfig()
    if v then if not dropGui then createDropGui() end; dropGui.Enabled = true
    else if dropGui then dropGui.Enabled = false end end
end))
featuresTab:AddItem(createToggle("Anti‑Ragdoll", Config.AntiRagdoll, function(s) antiRagdollEnabled = s; Config.AntiRagdoll = s; SaveConfig(); updateAntiRagdoll() end))
featuresTab:AddItem(createSpeedInput("Walk Speed", Config.WalkSpeedValue, onWalkToggle, onWalkChange))
featuresTab:AddItem(createSpeedInput("Steal Speed", Config.StealSpeedValue, onStealToggle, onStealChange))
featuresTab:AddItem(createToggle("Inf Jump", Config.InfJump, function(s) infJumpEnabled = s; Config.InfJump = s; SaveConfig() end))

-- Carpet Speed toggle + input
local carpetToggleRow = createToggle("Carpet Speed", Config.CarpetSpeedEnabled, function(v)
    Config.CarpetSpeedEnabled = v; SaveConfig()
    if v then if not carpetGui then createCarpetGui() end; carpetGui.Enabled = true
    else if carpetGui then carpetGui.Enabled = false end; if carpetActive then setCarpetSpeedEnabled(false) end end
end)
featuresTab:AddItem(carpetToggleRow)

local carpetInputRow = Instance.new("Frame")
carpetInputRow.Size = UDim2.new(1, -8, 0, 38)
carpetInputRow.BackgroundColor3 = Color3.fromRGB(50, 38, 25)
carpetInputRow.BorderSizePixel = 0
Instance.new("UICorner", carpetInputRow).CornerRadius = UDim.new(0, 7)
Instance.new("UIStroke", carpetInputRow).Thickness = 1.5
carpetInputRow.UIStroke.Color = Color3.fromRGB(100, 70, 40)

local carpetInputLabel = Instance.new("TextLabel", carpetInputRow)
carpetInputLabel.Size = UDim2.new(0, 75, 1, 0)
carpetInputLabel.Position = UDim2.new(0, 8, 0, 0)
carpetInputLabel.BackgroundTransparency = 1
carpetInputLabel.Text = "Carpet Speed"
carpetInputLabel.TextColor3 = TEXT
carpetInputLabel.Font = Enum.Font.GothamSemibold
carpetInputLabel.TextSize = 9
carpetInputLabel.TextXAlignment = Enum.TextXAlignment.Left

local carpetInputBox = Instance.new("TextBox", carpetInputRow)
carpetInputBox.Size = UDim2.new(0, 44, 0, 20)
carpetInputBox.Position = UDim2.new(0, 84, 0.5, -10)
carpetInputBox.BackgroundColor3 = Color3.fromRGB(30, 22, 15)
carpetInputBox.BorderSizePixel = 0
carpetInputBox.Text = tostring(Config.CarpetSpeedValue)
carpetInputBox.TextColor3 = Color3.fromRGB(255, 200, 120)
carpetInputBox.Font = Enum.Font.Code
carpetInputBox.TextSize = 9
carpetInputBox.PlaceholderText = "170"
Instance.new("UICorner", carpetInputBox).CornerRadius = UDim.new(0, 4)
Instance.new("UIStroke", carpetInputBox).Thickness = 1
carpetInputBox.UIStroke.Color = Color3.fromRGB(100, 70, 40)

carpetInputBox.FocusLost:Connect(function()
    local num = tonumber(carpetInputBox.Text)
    if num then carpetSpeedValue = num; Config.CarpetSpeedValue = num; SaveConfig()
    else carpetInputBox.Text = tostring(carpetSpeedValue) end
end)
featuresTab:AddItem(carpetInputRow)

featuresTab:AddItem(createToggle("Instant Cloner", Config.InstantCloner, function(s) if s then enableCloner() else disableCloner() end end))
featuresTab:AddItem(createToggle("Auto Kick Steal", Config.AutoKickSteal, function(s) Config.AutoKickSteal = s; SaveConfig(); if s then startAutoKick() else stopAutoKick() end end))
featuresTab:AddItem(createToggle("X-Ray", Config.XRay, function(s) Config.XRay = s; SaveConfig(); applyXRay(s) end))

local resetBtnFeature = Instance.new("TextButton")
resetBtnFeature.Size = UDim2.new(1, -8, 0, 30)
resetBtnFeature.BackgroundColor3 = Color3.fromRGB(200, 70, 30)
resetBtnFeature.BorderSizePixel = 0
resetBtnFeature.Text = "RESET"
resetBtnFeature.TextColor3 = TEXT
resetBtnFeature.Font = Enum.Font.GothamBold
resetBtnFeature.TextSize = 11
Instance.new("UICorner", resetBtnFeature).CornerRadius = UDim.new(0, 7)
resetBtnFeature.MouseButton1Click:Connect(doAdvancedReset)
featuresTab:AddItem(resetBtnFeature)

-- ESP tab
espTab:AddItem(createToggle("Player ESP", Config.PlayerESP, function(s) playerESPEnabled = s; Config.PlayerESP = s; SaveConfig(); updatePlayerESP() end))
espTab:AddItem(createToggle("Highest Value", Config.HighestValue, function(s) highestValueEnabled = s; Config.HighestValue = s; SaveConfig(); if s then startHighestValueLoop() else clearHighestValueESP() end end))
espTab:AddItem(createToggle("Base Timer ESP", Config.BaseTimerESP, function(s) baseTimerEspEnabled = s; Config.BaseTimerESP = s; SaveConfig(); if s then startBaseTimerESP() else stopBaseTimerESP() end end))

-- Tools tab
utilitiesTab:AddItem(createToggle("FPS Booster", Config.FPSBoost, toggleFPSBoost))
utilitiesTab:AddItem(createToggle("Graphics", Config.Graphics, function(s) Config.Graphics = s; SaveConfig(); applyGraphics(s) end))

-- Custom tab
local irHeader = Instance.new("TextLabel")
irHeader.Size = UDim2.new(1, -8, 0, 16); irHeader.BackgroundTransparency = 1; irHeader.Text = "INSTA RESET"
irHeader.TextColor3 = Color3.fromRGB(255, 80, 80); irHeader.Font = Enum.Font.GothamBold; irHeader.TextSize = 11; irHeader.TextXAlignment = Enum.TextXAlignment.Left
customizeTab:AddItem(irHeader)

local dirRow = Instance.new("Frame")
dirRow.Size = UDim2.new(1, -8, 0, 28); dirRow.BackgroundColor3 = Color3.fromRGB(50, 38, 25); dirRow.BorderSizePixel = 0
Instance.new("UICorner", dirRow).CornerRadius = UDim.new(0, 7)
Instance.new("UIStroke", dirRow).Thickness = 1.5; dirRow.UIStroke.Color = Color3.fromRGB(100, 70, 40)
local dirLabel = Instance.new("TextLabel", dirRow); dirLabel.Size = UDim2.new(0, 42, 1, 0); dirLabel.Position = UDim2.new(0, 8, 0, 0)
dirLabel.BackgroundTransparency = 1; dirLabel.Text = "Dir:"; dirLabel.TextColor3 = TEXT; dirLabel.Font = Enum.Font.GothamSemibold; dirLabel.TextSize = 9
local dirs = {"Up", "Down", "Left", "Right"}
dirButtons = {}
for i, d in ipairs(dirs) do
    local b = Instance.new("TextButton", dirRow); b.Size = UDim2.new(0, 46, 0, 22); b.Position = UDim2.new(0, 54 + (i-1)*50, 0.5, -11)
    b.BackgroundColor3 = Color3.fromRGB(60, 0, 0); b.Text = d; b.TextColor3 = TEXT; b.Font = Enum.Font.GothamBold; b.TextSize = 9; b.BorderSizePixel = 0
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6); table.insert(dirButtons, {btn = b, dir = d})
    b.MouseButton1Click:Connect(function() resetDir = d; Config.ResetDir = d; SaveConfig(); updateDirButtons() end)
end
updateDirButtons()
customizeTab:AddItem(dirRow)

local studsRow = Instance.new("Frame")
studsRow.Size = UDim2.new(1, -8, 0, 34); studsRow.BackgroundColor3 = Color3.fromRGB(50, 38, 25); studsRow.BorderSizePixel = 0
Instance.new("UICorner", studsRow).CornerRadius = UDim.new(0, 7)
Instance.new("UIStroke", studsRow).Thickness = 1.5; studsRow.UIStroke.Color = Color3.fromRGB(100, 70, 40)
local studsLabel = Instance.new("TextLabel", studsRow); studsLabel.Size = UDim2.new(0, 55, 1, 0); studsLabel.Position = UDim2.new(0, 8, 0, 0)
studsLabel.BackgroundTransparency = 1; studsLabel.Text = "Studs:"; studsLabel.TextColor3 = TEXT; studsLabel.Font = Enum.Font.GothamSemibold; studsLabel.TextSize = 9
studsBox = Instance.new("TextBox", studsRow)
studsBox.Size = UDim2.new(1, -70, 0, 24); studsBox.Position = UDim2.new(0, 66, 0.5, -12)
studsBox.BackgroundColor3 = Color3.fromRGB(30, 22, 15); studsBox.BorderSizePixel = 0; studsBox.Text = tostring(resetStuds)
studsBox.TextColor3 = Color3.fromRGB(255, 200, 120); studsBox.Font = Enum.Font.Code; studsBox.TextSize = 9; studsBox.PlaceholderText = "1000000"; studsBox.ClearTextOnFocus = false
Instance.new("UICorner", studsBox).CornerRadius = UDim.new(0, 4); Instance.new("UIStroke", studsBox).Thickness = 1; studsBox.UIStroke.Color = Color3.fromRGB(100, 70, 40)
studsBox.FocusLost:Connect(function()
    local v = tonumber(studsBox.Text); if v and v > 0 then resetStuds = v; Config.ResetStuds = v; SaveConfig(); studsBox.Text = tostring(math.floor(v))
    else studsBox.Text = tostring(resetStuds) end
end)
customizeTab:AddItem(studsRow)

customizeTab:AddItem(createToggle("Line to Base", Config.LineToBase, function(s) Config.LineToBase = s; SaveConfig(); applyLineToBase(s) end))
customizeTab:AddItem(createToggle("Line to Highest", Config.LineToHighest, function(s) Config.LineToHighest = s; SaveConfig(); applyLineToHighest(s) end))

-- Discord tab
local discordLabel = Instance.new("TextLabel")
discordLabel.Size = UDim2.new(1, -8, 0, 20)
discordLabel.BackgroundTransparency = 1
discordLabel.Text = "Copy Discord invite:"
discordLabel.TextColor3 = TEXT
discordLabel.Font = Enum.Font.GothamSemibold
discordLabel.TextSize = 10
discordLabel.TextXAlignment = Enum.TextXAlignment.Center
discordTab:AddItem(discordLabel)

local discordLinkBox = Instance.new("TextBox")
discordLinkBox.Size = UDim2.new(1, -8, 0, 30)
discordLinkBox.BackgroundColor3 = Color3.fromRGB(30, 22, 15)
discordLinkBox.BorderSizePixel = 0
discordLinkBox.Text = "https://discord.gg/SSz4nP6y5"
discordLinkBox.TextColor3 = Color3.fromRGB(255, 200, 120)
discordLinkBox.Font = Enum.Font.Code
discordLinkBox.TextSize = 10
discordLinkBox.ClearTextOnFocus = false
discordLinkBox.TextEditable = false
Instance.new("UICorner", discordLinkBox).CornerRadius = UDim.new(0, 4)
Instance.new("UIStroke", discordLinkBox).Thickness = 1
discordLinkBox.UIStroke.Color = Color3.fromRGB(100, 70, 40)
discordTab:AddItem(discordLinkBox)

local copyDiscordBtn = Instance.new("TextButton")
copyDiscordBtn.Size = UDim2.new(1, -8, 0, 30)
copyDiscordBtn.BackgroundColor3 = ACCENT
copyDiscordBtn.BorderSizePixel = 0
copyDiscordBtn.Text = "COPY INVITE"
copyDiscordBtn.TextColor3 = TEXT
copyDiscordBtn.Font = Enum.Font.GothamBold
copyDiscordBtn.TextSize = 11
Instance.new("UICorner", copyDiscordBtn).CornerRadius = UDim.new(0, 7)
copyDiscordBtn.MouseButton1Click:Connect(function()
    pcall(function()
        setclipboard("https://discord.gg/SSz4nP6y5")
    end)
end)
discordTab:AddItem(copyDiscordBtn)

-- ========== ПРИНУДИТЕЛЬНАЯ СИНХРОНИЗАЦИЯ ==========
task.spawn(function()
    task.wait(1.5)
    if Config.InstantCloner then enableCloner() else disableCloner() end
    if Config.DropEnabled then if not dropGui then createDropGui() end; dropGui.Enabled = true else if dropGui then dropGui.Enabled = false end end
    if Config.FloatEnabled then if not floatGui then createFloatGui() end; floatGui.Enabled = true else if floatGui then floatGui.Enabled = false end end
    if Config.CarpetSpeedEnabled then if not carpetGui then createCarpetGui() end; carpetGui.Enabled = true; if ToggleCallbacks["Carpet Speed"] then ToggleCallbacks["Carpet Speed"].setState(true) end else if carpetGui then carpetGui.Enabled = false end end
    if Config.AutoGrab then onAutoGrabToggle(true); if ToggleCallbacks["Auto Grab"] then ToggleCallbacks["Auto Grab"].setState(true) end end
    if Config.XRay then applyXRay(true); if ToggleCallbacks["X-Ray"] then ToggleCallbacks["X-Ray"].setState(true) end end
    if Config.Graphics then applyGraphics(true); if ToggleCallbacks["Graphics"] then ToggleCallbacks["Graphics"].setState(true) end end
    if Config.LineToBase then applyLineToBase(true); if ToggleCallbacks["Line to Base"] then ToggleCallbacks["Line to Base"].setState(true) end end
    if Config.LineToHighest then applyLineToHighest(true); if ToggleCallbacks["Line to Highest"] then ToggleCallbacks["Line to Highest"].setState(true) end end

    for name, data in pairs(ToggleCallbacks) do
        if name == "Walk Speed" then data.callback(Config.WalkSpeedEnabled, Config.WalkSpeedValue)
        elseif name == "Steal Speed" then data.callback(Config.StealSpeedEnabled, Config.StealSpeedValue)
        elseif name == "Desync" then data.callback(Config.Desync)
        elseif name == "Anti‑Ragdoll" then data.callback(Config.AntiRagdoll)
        elseif name == "Inf Jump" then data.callback(Config.InfJump)
        elseif name == "Instant Cloner" then data.callback(Config.InstantCloner)
        elseif name == "Auto Kick Steal" then data.callback(Config.AutoKickSteal)
        elseif name == "Player ESP" then data.callback(Config.PlayerESP)
        elseif name == "Highest Value" then data.callback(Config.HighestValue)
        elseif name == "Base Timer ESP" then data.callback(Config.BaseTimerESP)
        elseif name == "FPS Booster" then data.callback(Config.FPSBoost)
        end
    end
    updateDirButtons()
    if studsBox then studsBox.Text = tostring(resetStuds) end
end)

player.CharacterAdded:Connect(function(char)
    if playerESPEnabled then updatePlayerESP() end
    if carpetActive then startCarpetLoop(); local tool = player.Backpack:FindFirstChild("Flying Carpet"); if tool then local hum = char:FindFirstChildOfClass("Humanoid"); if hum then hum:EquipTool(tool) end end end
    if floatActive then stopFloat(); task.wait(0.2); startFloat() end
    if antiRagdollEnabled then stopAntiRagdoll(); task.wait(0.3); startAntiRagdoll() end
    if walkSpeedEnabled or stealSpeedEnabled then startSpeedLoop() end
end)

openBtn.MouseButton1Click:Connect(function() mainFrame.Visible = not mainFrame.Visible end)
closeBtn.MouseButton1Click:Connect(function() mainFrame.Visible = false end)
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == Enum.KeyCode.Insert then mainFrame.Visible = not mainFrame.Visible end
end)
mainFrame.Visible = true
