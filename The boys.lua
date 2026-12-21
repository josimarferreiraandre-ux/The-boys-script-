-- ⚡ THE BOYS | TREM BALA (A-TRAIN) + HOMELANDER | Delta (v6)
local Players = game:GetService("Players")
local RS = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TS = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local lp = Players.LocalPlayer
local C3, V3 = Color3.fromRGB, Vector3.new

-- limpa versão anterior
pcall(function()
    local root = (gethui and gethui()) or game:GetService("CoreGui")
    local old = root:FindFirstChild("ATrainGui")
    if old then old:Destroy() end
end)
for _, n in ipairs({"ATrainBlood", "ATrainCutscene", "ATrainGrab"}) do
    local f = workspace:FindFirstChild(n)
    if f then f:Destroy() end
end

-- ====== CONFIG ======
local SPEEDS = {100, 200, 350, 500}   -- velocidades do Trem Bala
local idx = 2
local RAMP = 3
local HIT_DIST = 6
local DURATION = 25                    -- tempo de órgãos / corpos / vítima invisível
local SOUND_ID = "rbxassetid://18399452382"
local SLOW_TIME = 2.2
local SLOW_SCALE = 0.2
local FLY_SPEEDS = {80, 150, 300, 500} -- velocidades do voo do Homelander
local flyIdx = 2
local SPLAT_SPEED = 140                -- velocidade mínima pra "estourar" na parede
local GRAB_RANGE = 35

-- ====== ESTADO ======
local mode = nil
local char, hrp, hum
local skinOn, running, bloodOn, organsOn, slowOn, cutOn, soundOn, wallOn = false, false, true, true, true, true, true, true
local cur = 16
local lastHit, hidden, conns = {}, {}, {}
local skinPieces, origColors, origMats, origCloth = {}, {}, {}, {}
local trail, sparks
local timeScale = 1
local slowActive, cutActive, splatActive = false, false, false
local cutFolder = nil
local cutBaseFov = 70
local flying, flyUp, flyDown = false, false, false
local bv, bg
local laserHeld = false
local grabbed = nil
local btnRef = {}

local function bind(c)
    char = c
    hrp = c:WaitForChild("HumanoidRootPart")
    hum = c:WaitForChild("Humanoid")
end
bind(lp.Character or lp.CharacterAdded:Wait())

-- ====== GUI BASE (+ flash branco e tremor de câmera) ======
local gui = Instance.new("ScreenGui")
gui.Name = "ATrainGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")

local flashFrame = Instance.new("Frame", gui)
flashFrame.Size = UDim2.new(1, 0, 1, 0)
flashFrame.BackgroundColor3 = Color3.new(1, 1, 1)
flashFrame.BackgroundTransparency = 1
flashFrame.BorderSizePixel = 0
flashFrame.ZIndex = 100
flashFrame.Active = false

local function flash(target, dur, wait)
    local tw = TS:Create(flashFrame, TweenInfo.new(dur), {BackgroundTransparency = target})
    tw:Play()
    if wait then tw.Completed:Wait() end
end

local function shakeCam(mag, dur)
    task.spawn(function()
        local t0 = tick()
        while tick() - t0 < dur do
            local k = 1 - (tick() - t0) / dur
            if hum and hum.Parent then
                hum.CameraOffset = V3((math.random() - 0.5) * mag * k, (math.random() - 0.5) * mag * k, 0)
            end
            RS.Heartbeat:Wait()
        end
        if hum and hum.Parent then hum.CameraOffset = Vector3.zero end
    end)
end

-- ====== EFEITOS DE VELOCIDADE ======
local function setupFX()
    local a0 = Instance.new("Attachment", hrp)
    a0.Position = V3(0, 1.2, 0)
    local a1 = Instance.new("Attachment", hrp)
    a1.Position = V3(0, -1.2, 0)
    trail = Instance.new("Trail", hrp)
    trail.Attachment0 = a0
    trail.Attachment1 = a1
    trail.Lifetime = 0.35
    trail.LightEmission = 1
    trail.Color = ColorSequence.new(C3(80, 170, 255), Color3.new(1, 1, 1))
    trail.Transparency = NumberSequence.new(0.1, 1)
    trail.Enabled = false

    sparks = Instance.new("ParticleEmitter", hrp)
    sparks.Color = ColorSequence.new(C3(90, 180, 255))
    sparks.Size = NumberSequence.new(0.4, 0)
    sparks.Lifetime = NumberRange.new(0.2, 0.4)
    sparks.Speed = NumberRange.new(5, 12)
    sparks.SpreadAngle = Vector2.new(180, 180)
    sparks.LightEmission = 1
    sparks.Rate = 0
end
setupFX()

-- ====== SKINS (só visual, só tu vês) ======
local NAVY = C3(12, 20, 70)
local RED = C3(205, 25, 35)
local WHITE = C3(245, 245, 250)
local BLUE = C3(70, 170, 255)
local GOLD = C3(235, 190, 60)

local function addPiece(parent, size, color, offset, mat)
    local p = Instance.new("Part")
    p.Name = "ATrainPiece"
    p.Size = size
    p.Color = color
    p.Material = mat or Enum.Material.SmoothPlastic
    p.CanCollide = false
    p.Massless = true
    p.TopSurface = Enum.SurfaceType.Smooth
    p.BottomSurface = Enum.SurfaceType.Smooth
    p.CFrame = parent.CFrame * offset
    p.Parent = char
    local w = Instance.new("WeldConstraint")
    w.Part0 = parent
    w.Part1 = p
    w.Parent = p
    table.insert(skinPieces, p)
    return p
end

local function colorBody(bodyCol, endCol)
    for _, p in ipairs(char:GetChildren()) do
        if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" and p.Name ~= "Head" then
            origColors[p] = p.Color
            origMats[p] = p.Material
            p.Color = (p.Name:find("Hand") or p.Name:find("Foot")) and endCol or bodyCol
            p.Material = Enum.Material.SmoothPlastic
        end
    end
    for _, c in ipairs(char:GetChildren()) do
        pcall(function()
            if c:IsA("Shirt") then origCloth[c] = c.ShirtTemplate c.ShirtTemplate = "" end
            if c:IsA("Pants") then origCloth[c] = c.PantsTemplate c.PantsTemplate = "" end
            if c:IsA("ShirtGraphic") then origCloth[c] = c.Graphic c.Graphic = "" end
        end)
    end
end

local function skinATrain()
    colorBody(NAVY, RED)
    local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
    local head = char:FindFirstChild("Head")
    if torso then
        local ts = torso.Size
        local plate = addPiece(torso, V3(ts.X * 0.62, ts.Y * 0.6, 0.06), RED, CFrame.new(0, 0.15, -ts.Z / 2 - 0.04))
        local sg = Instance.new("SurfaceGui", plate)
        sg.Face = Enum.NormalId.Front
        sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
        sg.PixelsPerStud = 60
        local tl = Instance.new("TextLabel", sg)
        tl.Size = UDim2.new(1, 0, 1, 0)
        tl.BackgroundTransparency = 1
        tl.Text = "A"
        tl.TextScaled = true
        tl.Font = Enum.Font.GothamBlack
        tl.TextColor3 = WHITE
        local st = Instance.new("UIStroke", tl)
        st.Color = BLUE
        st.Thickness = 3
        addPiece(torso, V3(0.1, ts.Y * 0.9, 0.05), BLUE, CFrame.new(ts.X * 0.38, 0, -ts.Z / 2 - 0.03), Enum.Material.Neon)
        addPiece(torso, V3(0.1, ts.Y * 0.9, 0.05), BLUE, CFrame.new(-ts.X * 0.38, 0, -ts.Z / 2 - 0.03), Enum.Material.Neon)
        addPiece(torso, V3(0.15, ts.Y, ts.Z + 0.05), RED, CFrame.new(ts.X / 2 - 0.08, 0, 0))
        addPiece(torso, V3(0.15, ts.Y, ts.Z + 0.05), RED, CFrame.new(-ts.X / 2 + 0.08, 0, 0))
        addPiece(torso, V3(0.9, 0.45, ts.Z + 0.25), RED, CFrame.new(ts.X / 2 + 0.3, ts.Y / 2 - 0.15, 0), Enum.Material.Metal)
        addPiece(torso, V3(0.9, 0.45, ts.Z + 0.25), RED, CFrame.new(-ts.X / 2 - 0.3, ts.Y / 2 - 0.15, 0), Enum.Material.Metal)
        addPiece(torso, V3(ts.X * 0.55, 0.25, ts.Z + 0.1), WHITE, CFrame.new(0, ts.Y / 2 - 0.1, 0))
        addPiece(torso, V3(ts.X + 0.05, 0.3, ts.Z + 0.05), RED, CFrame.new(0, -ts.Y / 2 + 0.2, 0))
        addPiece(torso, V3(0.55, 0.4, 0.08), GOLD, CFrame.new(0, -ts.Y / 2 + 0.2, -ts.Z / 2 - 0.06), Enum.Material.Metal)
    end
    local limbs = {
        "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm",
        "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg",
        "Left Arm", "Right Arm", "Left Leg", "Right Leg",
    }
    for _, n in ipairs(limbs) do
        local p = char:FindFirstChild(n)
        if p then
            local s = p.Size
            addPiece(p, V3(0.1, s.Y * 0.8, 0.05), BLUE, CFrame.new(0, 0, -s.Z / 2 - 0.03), Enum.Material.Neon)
            if n == "Left Arm" or n == "Right Arm" then
                addPiece(p, V3(s.X + 0.06, 0.9, s.Z + 0.06), RED, CFrame.new(0, -s.Y / 2 + 0.45, 0))
                addPiece(p, V3(s.X + 0.08, 0.15, s.Z + 0.08), WHITE, CFrame.new(0, -s.Y / 2 + 0.95, 0))
            elseif n == "Left Leg" or n == "Right Leg" then
                addPiece(p, V3(s.X + 0.06, 1, s.Z + 0.06), RED, CFrame.new(0, -s.Y / 2 + 0.5, 0))
                addPiece(p, V3(s.X + 0.08, 0.15, s.Z + 0.08), WHITE, CFrame.new(0, -s.Y / 2 + 1.05, 0))
            end
        end
    end
    for _, n in ipairs({"LeftHand", "RightHand", "LeftFoot", "RightFoot"}) do
        local p = char:FindFirstChild(n)
        if p then addPiece(p, V3(p.Size.X + 0.08, 0.15, p.Size.Z + 0.08), WHITE, CFrame.new(0, p.Size.Y / 2, 0)) end
    end
    if head then
        local hs = head.Size
        addPiece(head, V3(hs.X + 0.1, 0.3, hs.Z + 0.1), RED, CFrame.new(0, 0.25, 0))
        addPiece(head, V3(hs.X + 0.12, 0.08, hs.Z + 0.12), WHITE, CFrame.new(0, 0.05, 0))
        addPiece(head, V3(0.06, 0.4, 0.4), BLUE, CFrame.new(hs.X / 2 + 0.03, 0.2, 0.1), Enum.Material.Neon)
        addPiece(head, V3(0.06, 0.4, 0.4), BLUE, CFrame.new(-hs.X / 2 - 0.03, 0.2, 0.1), Enum.Material.Neon)
    end
end

local function skinHomelander()
    local HBLUE = C3(18, 36, 105)
    local HRED = C3(190, 20, 32)
    colorBody(HBLUE, C3(150, 20, 30))
    local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
    local head = char:FindFirstChild("Head")
    if torso then
        local ts = torso.Size
        -- águia dourada no peito (asas em V)
        for _, s in ipairs({-1, 1}) do
            addPiece(torso, V3(ts.X * 0.42, 0.16, 0.06), GOLD,
                CFrame.new(s * ts.X * 0.2, 0.45, -ts.Z / 2 - 0.04) * CFrame.Angles(0, 0, s * math.rad(22)), Enum.Material.Metal)
            addPiece(torso, V3(ts.X * 0.32, 0.14, 0.06), GOLD,
                CFrame.new(s * ts.X * 0.17, 0.2, -ts.Z / 2 - 0.04) * CFrame.Angles(0, 0, s * math.rad(22)), Enum.Material.Metal)
        end
        addPiece(torso, V3(0.22, 0.5, 0.06), GOLD, CFrame.new(0, 0.25, -ts.Z / 2 - 0.04), Enum.Material.Metal)
        addPiece(torso, V3(0.26, 0.26, 0.07), GOLD, CFrame.new(0, 0.62, -ts.Z / 2 - 0.04), Enum.Material.Metal)
        -- ombreiras douradas
        addPiece(torso, V3(0.9, 0.4, ts.Z + 0.25), GOLD, CFrame.new(ts.X / 2 + 0.3, ts.Y / 2 - 0.15, 0), Enum.Material.Metal)
        addPiece(torso, V3(0.9, 0.4, ts.Z + 0.25), GOLD, CFrame.new(-ts.X / 2 - 0.3, ts.Y / 2 - 0.15, 0), Enum.Material.Metal)
        -- listras vermelhas e cinto
        addPiece(torso, V3(0.12, ts.Y, ts.Z + 0.05), HRED, CFrame.new(ts.X / 2 - 0.06, 0, 0))
        addPiece(torso, V3(0.12, ts.Y, ts.Z + 0.05), HRED, CFrame.new(-ts.X / 2 + 0.06, 0, 0))
        addPiece(torso, V3(ts.X + 0.05, 0.3, ts.Z + 0.05), HRED, CFrame.new(0, -ts.Y / 2 + 0.2, 0))
        addPiece(torso, V3(0.5, 0.35, 0.08), GOLD, CFrame.new(0, -ts.Y / 2 + 0.2, -ts.Z / 2 - 0.06), Enum.Material.Metal)
        -- capa vermelha com listras brancas
        local cape = addPiece(torso, V3(ts.X + 0.5, ts.Y * 2.2, 0.1), HRED,
            CFrame.new(0, -ts.Y * 0.55, ts.Z / 2 + 0.35) * CFrame.Angles(-math.rad(10), 0, 0))
        for i = -2, 2 do
            addPiece(cape, V3(0.18, ts.Y * 2.2, 0.04), WHITE, CFrame.new(i * 0.5, 0, 0.07))
        end
        addPiece(torso, V3(0.3, 0.3, 0.3), GOLD, CFrame.new(ts.X / 2 - 0.2, ts.Y / 2 - 0.1, ts.Z / 2 + 0.1), Enum.Material.Metal)
        addPiece(torso, V3(0.3, 0.3, 0.3), GOLD, CFrame.new(-ts.X / 2 + 0.2, ts.Y / 2 - 0.1, ts.Z / 2 + 0.1), Enum.Material.Metal)
    end
    for _, n in ipairs({"LeftHand", "RightHand", "LeftFoot", "RightFoot"}) do
        local p = char:FindFirstChild(n)
        if p then addPiece(p, V3(p.Size.X + 0.08, 0.15, p.Size.Z + 0.08), GOLD, CFrame.new(0, p.Size.Y / 2, 0), Enum.Material.Metal) end
    end
    for _, n in ipairs({"Left Arm", "Right Arm"}) do
        local p = char:FindFirstChild(n)
        if p then
            addPiece(p, V3(p.Size.X + 0.06, 0.9, p.Size.Z + 0.06), C3(150, 20, 30), CFrame.new(0, -p.Size.Y / 2 + 0.45, 0))
            addPiece(p, V3(p.Size.X + 0.08, 0.12, p.Size.Z + 0.08), GOLD, CFrame.new(0, -p.Size.Y / 2 + 0.95, 0), Enum.Material.Metal)
        end
    end
    for _, n in ipairs({"Left Leg", "Right Leg"}) do
        local p = char:FindFirstChild(n)
        if p then addPiece(p, V3(p.Size.X + 0.06, 1, p.Size.Z + 0.06), C3(150, 20, 30), CFrame.new(0, -p.Size.Y / 2 + 0.5, 0)) end
    end
    if head then
        local hs = head.Size
        addPiece(head, V3(hs.X + 0.12, 0.5, hs.Z + 0.12), C3(235, 200, 110), CFrame.new(0, hs.Y / 2 - 0.12, 0))
        addPiece(head, V3(0.12, 0.45, hs.Z * 0.7), C3(235, 200, 110), CFrame.new(hs.X / 2 + 0.03, 0.1, 0.1))
        addPiece(head, V3(0.12, 0.45, hs.Z * 0.7), C3(235, 200, 110), CFrame.new(-hs.X / 2 - 0.03, 0.1, 0.1))
    end
end

local function applySkin()
    if mode == "homelander" then skinHomelander() else skinATrain() end
end

local function removeSkin()
    for _, p in ipairs(skinPieces) do pcall(function() p:Destroy() end) end
    skinPieces = {}
    for p, col in pairs(origColors) do
        if p and p.Parent then
            p.Color = col
            if origMats[p] then p.Material = origMats[p] end
        end
    end
    origColors, origMats = {}, {}
    for c, v in pairs(origCloth) do
        pcall(function()
            if c:IsA("Shirt") then c.ShirtTemplate = v end
            if c:IsA("Pants") then c.PantsTemplate = v end
            if c:IsA("ShirtGraphic") then c.Graphic = v end
        end)
    end
    origCloth = {}
end

-- ====== TORNAR O TEU PERSONAGEM INVISÍVEL / VISÍVEL (regeneração) ======
local selfStore = {}
local function setSelfVisible(vis, fadeTime)
    if vis then
        for d, orig in pairs(selfStore) do
            if d and d.Parent then
                if d:IsA("SurfaceGui") then
                    d.Enabled = orig
                elseif fadeTime then
                    TS:Create(d, TweenInfo.new(fadeTime), {Transparency = orig}):Play()
                else
                    d.Transparency = orig
                end
            end
        end
        selfStore = {}
    else
        for _, d in ipairs(char:GetDescendants()) do
            if (d:IsA("BasePart") and d.Name ~= "HumanoidRootPart") or d:IsA("Decal") then
                if selfStore[d] == nil then selfStore[d] = d.Transparency end
                d.Transparency = 1
            elseif d:IsA("SurfaceGui") then
                if selfStore[d] == nil then selfStore[d] = d.Enabled end
                d.Enabled = false
            end
        end
    end
end

-- ====== CÂMERA LENTA ======
local function slowmo()
    if slowActive or not slowOn then return end
    slowActive = true
    local cam = workspace.CurrentCamera
    local baseFov = cam.FieldOfView
    local cc = Instance.new("ColorCorrectionEffect")
    cc.Parent = Lighting
    TS:Create(cam, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        {FieldOfView = math.max(baseFov - 22, 25)}):Play()
    TS:Create(cc, TweenInfo.new(0.12), {Saturation = -0.5, Contrast = 0.25, Brightness = -0.05}):Play()
    timeScale = SLOW_SCALE
    local saved = {}
    local animator = hum and hum:FindFirstChildOfClass("Animator")
    if animator then
        for _, tr in ipairs(animator:GetPlayingAnimationTracks()) do
            saved[tr] = tr.Speed
            pcall(function() tr:AdjustSpeed(SLOW_SCALE) end)
        end
    end
    task.delay(SLOW_TIME, function()
        TS:Create(cam, TweenInfo.new(0.6), {FieldOfView = baseFov}):Play()
        TS:Create(cc, TweenInfo.new(0.6), {Saturation = 0, Contrast = 0, Brightness = 0}):Play()
        for tr, s in pairs(saved) do pcall(function() tr:AdjustSpeed(s) end) end
        local t0 = tick()
        local c
        c = RS.Heartbeat:Connect(function()
            local a = math.min((tick() - t0) / 0.6, 1)
            timeScale = SLOW_SCALE + (1 - SLOW_SCALE) * a
            if a >= 1 then c:Disconnect() end
        end)
        task.wait(0.7)
        cc:Destroy()
        slowActive = false
    end)
end

-- ====== SOM DO IMPACTO ======
local function playImpactSound()
    if not soundOn then return end
    local s = Instance.new("Sound")
    s.SoundId = SOUND_ID
    s.Volume = 3
    s.Parent = SoundService
    s:Play()
    s.Ended:Connect(function() s:Destroy() end)
    Debris:AddItem(s, 30)
end

-- ====== SANGUE ======
local bloodFolder = Instance.new("Folder")
bloodFolder.Name = "ATrainBlood"
bloodFolder.Parent = workspace
local grabFolder = Instance.new("Folder")
grabFolder.Name = "ATrainGrab"
grabFolder.Parent = workspace

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude

local function ground(pos)
    local ex = {bloodFolder, grabFolder}
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl.Character then table.insert(ex, pl.Character) end
    end
    rp.FilterDescendantsInstances = ex
    local r = workspace:Raycast(pos + V3(0, 4, 0), V3(0, -40, 0), rp)
    if r then return r.Position, r.Normal end
end

local function fadeDestroy(p, life)
    task.delay(life, function()
        if p and p.Parent then
            TS:Create(p, TweenInfo.new(3), {Transparency = 1}):Play()
            task.wait(3.2)
            if p then p:Destroy() end
        end
    end)
end

-- mancha no chão
local function stain(pos, len, diam, rot)
    local p = Instance.new("Part")
    p.Shape = Enum.PartType.Cylinder
    p.Anchored = true
    p.CanCollide = false
    p.CanQuery = false
    p.CanTouch = false
    p.Material = Enum.Material.SmoothPlastic
    p.Color = C3(math.random(95, 145), 0, math.random(0, 12))
    p.Reflectance = 0.12
    p.Transparency = 0.05
    p.Size = V3(0.03, 0.2, 0.2)
    p.CFrame = CFrame.new(pos + V3(0, 0.02 + math.random() * 0.04, 0)) * CFrame.Angles(0, rot, 0) * CFrame.Angles(0, 0, math.pi / 2)
    p.Parent = bloodFolder
    local dur = (0.5 + math.random() * 0.6) / math.max(timeScale, 0.05)
    TS:Create(p, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Size = V3(0.03, len, diam)}):Play()
    fadeDestroy(p, 30)
    return p
end

-- mancha em qualquer superfície (parede, teto...) usando a normal
local function stainN(pos, normal, len, diam, col, instant)
    local vY = Vector3.yAxis - normal * Vector3.yAxis:Dot(normal)
    if vY.Magnitude < 0.1 then vY = Vector3.xAxis end
    vY = vY.Unit
    local p = Instance.new("Part")
    p.Shape = Enum.PartType.Cylinder
    p.Anchored = true
    p.CanCollide = false
    p.CanQuery = false
    p.CanTouch = false
    p.Material = Enum.Material.SmoothPlastic
    p.Color = col or C3(math.random(95, 145), 0, math.random(0, 12))
    p.Reflectance = 0.1
    p.CFrame = CFrame.fromMatrix(pos + normal * (0.02 + math.random() * 0.03), normal, vY)
    p.Size = instant and V3(0.03, len, diam) or V3(0.03, 0.2, 0.2)
    p.Parent = bloodFolder
    if not instant then
        TS:Create(p, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Size = V3(0.03, len, diam)}):Play()
    end
    fadeDestroy(p, 30)
    return p
end

local function burstBlood(pos, amount)
    local e = Instance.new("Part")
    e.Anchored = true
    e.CanCollide = false
    e.CanQuery = false
    e.Transparency = 1
    e.Size = V3(1, 1, 1)
    e.CFrame = CFrame.new(pos)
    e.Parent = bloodFolder
    local pe = Instance.new("ParticleEmitter", e)
    pe.Color = ColorSequence.new(C3(140, 0, 5))
    pe.Size = NumberSequence.new(0.5, 0.15)
    pe.Lifetime = NumberRange.new(0.5, 1)
    pe.Speed = NumberRange.new(20, 45)
    pe.SpreadAngle = Vector2.new(180, 180)
    pe.Acceleration = V3(0, -70, 0)
    pe.Rate = 0
    pcall(function() pe.TimeScale = timeScale end)
    pe:Emit(amount or 90)
    task.delay(SLOW_TIME, function()
        pcall(function() TS:Create(pe, TweenInfo.new(0.6), {TimeScale = 1}):Play() end)
    end)
    Debris:AddItem(e, 8)
end

local function bloodAt(targetHrp)
    local pos = ground(targetHrp.Position)
    if not pos then return end
    burstBlood(targetHrp.Position, 90)
    local d = 6 + math.random() * 3
    stain(pos, d, d * (0.8 + math.random() * 0.3), math.random() * math.pi)
    for i = 1, 20 do
        local a = math.random() * math.pi * 2
        local dist = 1.5 + math.random() * 8
        local gp = ground(pos + V3(math.cos(a) * dist, 2, math.sin(a) * dist))
        if gp then
            local s = 0.3 + math.random() * 1.2
            stain(gp, s, s, math.random() * math.pi)
        end
    end
    local fwd = hrp.CFrame.LookVector * V3(1, 0, 1)
    if fwd.Magnitude > 0 then
        fwd = fwd.Unit
        local rot = math.atan2(fwd.Z, -fwd.X)
        for i = 1, 4 do
            local side = V3(-fwd.Z, 0, fwd.X) * (math.random() - 0.5) * 3
            local gp = ground(pos + fwd * (2 + i * 2) + side)
            if gp then stain(gp, 2.5 + math.random() * 2.5, 0.4 + math.random() * 0.5, rot) end
        end
    end
end

-- sangue escorrendo na parede
local function wallBlood(pos, n)
    local vY = Vector3.yAxis - n * Vector3.yAxis:Dot(n)
    if vY.Magnitude < 0.1 then vY = Vector3.xAxis end
    vY = vY.Unit
    local t2 = n:Cross(vY).Unit
    stainN(pos, n, 6 + math.random() * 3, 6 + math.random() * 3)
    local ex = {bloodFolder, grabFolder}
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl.Character then table.insert(ex, pl.Character) end
    end
    rp.FilterDescendantsInstances = ex
    for i = 1, 14 do
        local pt = pos + vY * (math.random() * 8 - 4) + t2 * (math.random() * 8 - 4)
        local r = workspace:Raycast(pt + n * 1.5, -n * 3, rp)
        if r then
            local s = 0.3 + math.random() * 1.2
            stainN(r.Position, r.Normal, s, s)
        end
    end
    for i = 1, 6 do
        local pt = pos + t2 * (math.random() * 6 - 3) + vY * (math.random() * 2)
        local r = workspace:Raycast(pt + n * 1.5, -n * 3, rp)
        if r then
            local drip = stainN(r.Position, r.Normal, 0.3, 0.35, nil, true)
            local grow = 1.5 + math.random() * 4
            TS:Create(drip, TweenInfo.new(3 + math.random() * 2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
                {Size = V3(0.03, 0.3 + grow, 0.35), CFrame = drip.CFrame - V3(0, grow / 2, 0)}):Play()
        end
    end
end

-- ====== ÓRGÃOS REALISTAS ======
local function E(size, color, off, refl)
    return {size = size, color = color, off = off or CFrame.new(), refl = refl or 0.22}
end

local function makeOrganModel(defs)
    local m = Instance.new("Model")
    local root = Instance.new("Part")
    root.Anchored = true
    root.CanCollide = false
    root.CanQuery = false
    root.CanTouch = false
    root.Transparency = 1
    root.Size = V3(0.2, 0.2, 0.2)
    root.CFrame = CFrame.new(0, 0, 0)
    root.Parent = m
    m.PrimaryPart = root
    for _, d in ipairs(defs) do
        local p = Instance.new("Part")
        p.Anchored = true
        p.CanCollide = false
        p.CanQuery = false
        p.CanTouch = false
        p.Material = Enum.Material.SmoothPlastic
        p.Color = d.color
        p.Reflectance = d.refl
        p.Size = d.size
        p.CFrame = d.off
        local me = Instance.new("SpecialMesh", p)
        me.MeshType = Enum.MeshType.Sphere
        p.Parent = m
    end
    return m
end

local function buildBrain(physical)
    local m = Instance.new("Model")
    m.Name = "Brain"
    local root = Instance.new("Part")
    root.Shape = Enum.PartType.Ball
    root.Size = V3(1.2, 1.2, 1.2)
    root.Transparency = 1
    root.Anchored = true
    root.CanCollide = false
    root.CanQuery = false
    root.CanTouch = false
    root.CFrame = CFrame.new(0, 0, 0)
    root.Parent = m
    m.PrimaryPart = root
    m.Parent = bloodFolder
    local function bit(size, off, col)
        local p = Instance.new("Part")
        p.Anchored = true
        p.CanCollide = false
        p.CanQuery = false
        p.CanTouch = false
        p.Material = Enum.Material.SmoothPlastic
        p.Color = col
        p.Reflectance = 0.22
        p.Size = size
        p.CFrame = root.CFrame * off
        local me = Instance.new("SpecialMesh", p)
        me.MeshType = Enum.MeshType.Sphere
        p.Parent = m
        if physical then
            p.Massless = true
            local w = Instance.new("WeldConstraint")
            w.Part0 = root
            w.Part1 = p
            w.Parent = p
        end
        return p
    end
    bit(V3(0.68, 0.88, 1.4), CFrame.new(-0.33, 0, 0), C3(236, 165, 175))
    bit(V3(0.68, 0.88, 1.4), CFrame.new(0.33, 0, 0), C3(236, 165, 175))
    for i = 1, 16 do   -- dobras do cérebro
        local d = V3(math.random() * 2 - 1, math.random() * 2 - 1, math.random() * 2 - 1)
        if d.Magnitude < 0.1 then d = V3(0, 1, 0) end
        d = d.Unit
        local s = 0.28 + math.random() * 0.2
        bit(V3(s, s, s * 1.3), CFrame.new(d.X * 0.58, d.Y * 0.42, d.Z * 0.66),
            C3(math.random(205, 238), math.random(120, 165), math.random(130, 172)))
    end
    bit(V3(0.75, 0.45, 0.55), CFrame.new(0, -0.38, 0.55), C3(200, 115, 125))   -- cerebelo
    bit(V3(0.22, 0.55, 0.22), CFrame.new(0, -0.6, 0.3), C3(240, 205, 205))      -- tronco
    bit(V3(0.08, 0.7, 1.3), CFrame.new(0, 0.2, 0), C3(150, 50, 60))             -- sulco central
    return m
end

local function flyModel(m, endPos, dur, h, onLand)
    local pv = m:GetPivot()
    local startPos = pv.Position
    local rot = pv - pv.Position
    local prog = 0
    local c
    c = RS.Heartbeat:Connect(function(dt)
        if not m.Parent then c:Disconnect() return end
        prog = prog + dt * timeScale / dur
        local t = math.min(prog, 1)
        local p = startPos:Lerp(endPos, t) + V3(0, math.sin(math.pi * t) * h, 0)
        m:PivotTo(CFrame.new(p) * rot)
        if t >= 1 then
            c:Disconnect()
            if onLand then onLand() end
        end
    end)
end

local function spawnModel(m, startPos, endPos, groundPos, smear)
    m:PivotTo(CFrame.new(startPos) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6))
    m.Parent = bloodFolder
    flyModel(m, endPos, 0.55 + math.random() * 0.35, 5 + math.random() * 7, function()
        if smear then stain(groundPos, smear, smear * 0.8, math.random() * math.pi) end
    end)
    task.delay(DURATION, function()
        if m and m.Parent then
            for _, p in ipairs(m:GetDescendants()) do
                if p:IsA("BasePart") then TS:Create(p, TweenInfo.new(2), {Transparency = 1}):Play() end
            end
            Debris:AddItem(m, 2.2)
        end
    end)
    return m
end

local function organsAt(targetHrp)
    local center = ground(targetHrp.Position)
    if not center then return end
    local startPos = targetHrp.Position

    local function place(model, hSize, radius, smear)
        local a = math.random() * math.pi * 2
        local r = 0.5 + math.random() * radius
        local gp = ground(center + V3(math.cos(a) * r, 2, math.sin(a) * r)) or center
        return spawnModel(model, startPos, gp + V3(0, hSize / 2, 0), gp, smear)
    end

    -- coração (bate)
    local heart = place(makeOrganModel({
        E(V3(1, 1.25, 0.95), C3(150, 15, 28)),
        E(V3(0.7, 0.9, 0.7), C3(175, 25, 40), CFrame.new(-0.22, -0.25, 0.12)),
        E(V3(0.32, 0.8, 0.32), C3(190, 70, 80), CFrame.new(0.1, 0.7, 0) * CFrame.Angles(0, 0, 0.4)),
        E(V3(0.28, 0.6, 0.28), C3(110, 70, 130), CFrame.new(-0.3, 0.65, 0.05) * CFrame.Angles(0, 0, -0.5)),
        E(V3(0.55, 0.3, 0.5), C3(235, 205, 130), CFrame.new(0.2, 0.45, 0.3)),
    }), 1.2, 3, 2)
    task.delay(2, function()
        local t0 = tick()
        while heart and heart.Parent and tick() - t0 < DURATION - 3 do
            local s = 1 + 0.14 * math.abs(math.sin((tick() - t0) * 7))
            pcall(function() heart:ScaleTo(s) end)
            RS.Heartbeat:Wait()
        end
    end)

    -- pulmões (2 lóbulos cada, com brônquio)
    for _, sx in ipairs({-1, 1}) do
        place(makeOrganModel({
            E(V3(1.2, 2, 0.9), C3(225, 125, 140)),
            E(V3(0.9, 1.5, 0.8), C3(215, 110, 128), CFrame.new(sx * 0.35, -0.2, 0.1)),
            E(V3(0.2, 1.2, 0.2), C3(235, 205, 200), CFrame.new(-sx * 0.4, 0.9, 0) * CFrame.Angles(0, 0, sx * 0.5)),
        }), 2, 4, 2.5)
    end
    -- fígado + vesícula
    place(makeOrganModel({
        E(V3(2.2, 0.9, 1.3), C3(95, 25, 22)),
        E(V3(1.1, 0.7, 1), C3(85, 20, 20), CFrame.new(0.9, -0.05, 0.2)),
        E(V3(0.35, 0.35, 0.5), C3(60, 100, 40), CFrame.new(-0.6, -0.4, -0.3)),
    }), 0.9, 4, 3)
    -- estômago
    place(makeOrganModel({
        E(V3(1.4, 1, 0.9), C3(205, 105, 105)),
        E(V3(0.7, 0.6, 0.6), C3(195, 95, 100), CFrame.new(0.8, -0.2, 0)),
        E(V3(0.3, 0.5, 0.3), C3(230, 200, 190), CFrame.new(-0.6, 0.55, 0)),
    }), 1, 4, 2)
    -- rins
    for _ = 1, 2 do
        place(makeOrganModel({
            E(V3(0.6, 1, 0.5), C3(110, 20, 28)),
            E(V3(0.3, 0.45, 0.3), C3(130, 35, 40), CFrame.new(0.3, 0, 0)),
            E(V3(0.12, 0.6, 0.12), C3(230, 200, 190), CFrame.new(0.4, -0.7, 0)),
        }), 1, 5, 1.5)
    end
    -- cérebro
    place(buildBrain(false), 1, 5, 2.5)

    -- intestinos (cadeia de alças)
    local ang = math.random() * math.pi * 2
    local dir = V3(math.cos(ang), 0, math.sin(ang))
    local side = V3(-dir.Z, 0, dir.X)
    local off = V3(math.random(-2, 2), 0, math.random(-2, 2))
    for i = 1, 32 do
        local t = i / 32
        local flat = center + off + dir * ((t - 0.5) * 7) + side * (math.sin(t * math.pi * 5) * 1.2)
        local gp = ground(flat + V3(0, 2, 0))
        if gp then
            local s = 0.75 + math.random() * 0.25
            local col = C3(215 + math.random(-15, 15), 115 + math.random(-15, 15), 120 + math.random(-15, 15))
            local m = makeOrganModel({E(V3(s, s, s * 1.1), col), E(V3(0.2, 0.2, 0.2), C3(170, 40, 50), CFrame.new(0.2, 0.2, 0.2))})
            spawnModel(m, startPos, gp + V3(0, 0.4, 0), gp, nil)
        end
    end
end

-- cérebro com física (cai e quica no chão)
local function dropBrain(pos)
    local m = buildBrain(true)
    m:PivotTo(CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6))
    local root = m.PrimaryPart
    root.CanCollide = true
    root.CustomPhysicalProperties = PhysicalProperties.new(0.6, 0.7, 0.35, 1, 1)
    for _, p in ipairs(m:GetDescendants()) do
        if p:IsA("BasePart") then p.Anchored = false end
    end
    root.AssemblyLinearVelocity = V3(math.random(-12, 12), 26 + math.random() * 8, math.random(-12, 12))
    root.AssemblyAngularVelocity = V3(math.random(-10, 10), math.random(-10, 10), math.random(-10, 10))
    local pe = Instance.new("ParticleEmitter", root)
    pe.Color = ColorSequence.new(C3(150, 0, 5))
    pe.Size = NumberSequence.new(0.35, 0.05)
    pe.Lifetime = NumberRange.new(0.4, 0.8)
    pe.Speed = NumberRange.new(2, 8)
    pe.SpreadAngle = Vector2.new(180, 180)
    pe.Acceleration = V3(0, -50, 0)
    pe.Rate = 70
    task.delay(3, function() pe.Rate = 0 end)
    for _, t in ipairs({1.0, 1.8, 3.0}) do
        task.delay(t, function()
            if root and root.Parent then
                local gp = ground(root.Position)
                if gp then stain(gp, 2 + math.random() * 2, 2 + math.random() * 2, math.random() * math.pi) end
            end
        end)
    end
    task.delay(7, function() if root and root.Parent then root.Anchored = true end end)
    task.delay(DURATION, function()
        if m and m.Parent then
            for _, p in ipairs(m:GetDescendants()) do
                if p:IsA("BasePart") then TS:Create(p, TweenInfo.new(2), {Transparency = 1}):Play() end
            end
            Debris:AddItem(m, 2.2)
        end
    end)
end

-- ====== INVISIBILIDADE DA VÍTIMA (só no teu ecrã) ======
local function applyHide(h, character)
    for _, d in ipairs(character:GetDescendants()) do
        if d:IsA("BasePart") then
            d.LocalTransparencyModifier = 1
        elseif d:IsA("Decal") or d:IsA("Texture") then
            if h.store[d] == nil then h.store[d] = d.Transparency end
            d.Transparency = 1
        elseif d:IsA("BillboardGui") then
            if h.store[d] == nil then h.store[d] = d.Enabled end
            d.Enabled = false
        end
    end
end

local function restoreHide(h, character)
    if not character or not character.Parent then return end
    for _, d in ipairs(character:GetDescendants()) do
        pcall(function()
            if d:IsA("BasePart") then
                d.LocalTransparencyModifier = 0
            elseif (d:IsA("Decal") or d:IsA("Texture")) and h.store[d] ~= nil then
                d.Transparency = h.store[d]
            elseif d:IsA("BillboardGui") and h.store[d] ~= nil then
                d.Enabled = h.store[d]
            end
        end)
    end
    local vh = character:FindFirstChildOfClass("Humanoid")
    if vh and h.dist then vh.DisplayDistanceType = h.dist end
end

local function hideVictim(pl, secs)
    local character = pl.Character
    if not character or hidden[pl] then return end
    local vh = character:FindFirstChildOfClass("Humanoid")
    local h = {store = {}, alive = true, expire = tick() + (secs or DURATION)}
    if vh then
        h.dist = vh.DisplayDistanceType
        vh.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    end
    hidden[pl] = h
    task.spawn(function()
        while h.alive and tick() < h.expire and character.Parent do
            applyHide(h, character)
            task.wait(0.25)
        end
        restoreHide(h, character)
        hidden[pl] = nil
    end)
end

-- sangue + órgãos + vítima invisível (mundo real)
local function aftermath(pl)
    local c = pl.Character
    local th = c and c:FindFirstChild("HumanoidRootPart")
    if not th then return end
    slowmo()
    if bloodOn then bloodAt(th) end
    if organsOn then
        organsAt(th)
        hideVictim(pl)
    end
end

-- ====== CLONE DE JOGADOR (usado na cutscene e no agarrar) ======
local function clonePlayer(pl)
    local src = pl.Character
    local clone
    if src then
        local prev = src.Archivable
        src.Archivable = true
        pcall(function() clone = src:Clone() end)
        src.Archivable = prev
    end
    if not clone then
        pcall(function() clone = Players:CreateHumanoidModelFromUserId(pl.UserId) end)
    end
    if not clone then return nil end
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("LuaSourceContainer") or d:IsA("BillboardGui") or d:IsA("ForceField") then d:Destroy() end
    end
    return clone
end

local function poseRun(t, phase)
    local isR15 = t:FindFirstChild("UpperTorso") ~= nil
    local sw = math.sin(phase)
    local function setM(name, ang)
        local m = t:FindFirstChild(name, true)
        if m and m:IsA("Motor6D") then
            m.Transform = isR15 and CFrame.Angles(ang, 0, 0) or CFrame.Angles(0, 0, ang)
        end
    end
    if isR15 then
        setM("LeftShoulder", sw) setM("RightShoulder", -sw) setM("LeftHip", -sw) setM("RightHip", sw)
    else
        setM("Left Shoulder", sw) setM("Right Shoulder", -sw) setM("Left Hip", -sw) setM("Right Hip", sw)
    end
end

-- ====== BATER NA PAREDE: ESTOURA E REGENERA ======
local function wallSplat(hit)
    if splatActive or cutActive then return end
    splatActive = true
    local pos, n = hit.Position, hit.Normal
    pcall(function()
        if bv then bv.Velocity = Vector3.zero end
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.CFrame = CFrame.lookAt(pos + n * 2.2, pos + n * 3.2)
        hrp.Anchored = true
        playImpactSound()
        flashFrame.BackgroundTransparency = 0.4
        flash(1, 0.45, false)
        shakeCam(1.6, 0.8)
        setSelfVisible(false)
        wallBlood(pos, n)
        bloodAt(hrp)
        organsAt(hrp)
        slowmo()
        task.wait(3.4)
        -- regeneração
        local e = Instance.new("ParticleEmitter", hrp)
        e.Color = ColorSequence.new(C3(255, 60, 60), Color3.new(1, 1, 1))
        e.LightEmission = 1
        e.Size = NumberSequence.new(0.5, 0)
        e.Lifetime = NumberRange.new(0.6, 1)
        e.Speed = NumberRange.new(6, 14)
        e.SpreadAngle = Vector2.new(180, 180)
        e.Rate = 0
        e:Emit(80)
        Debris:AddItem(e, 2)
        setSelfVisible(true, 1.4)
        task.wait(1.5)
    end)
    pcall(function()
        setSelfVisible(true)
        hrp.Anchored = false
        hrp.AssemblyLinearVelocity = Vector3.zero
    end)
    cur = 16
    splatActive = false
end

local rpW = RaycastParams.new()
rpW.FilterType = Enum.RaycastFilterType.Exclude
local lastSplat = 0
local function checkWall()
    if tick() - lastSplat < 6 then return end
    local vel = hrp.AssemblyLinearVelocity
    local sp = vel.Magnitude
    local dir
    if mode == "atrain" then
        if not running then return end
        local hv = vel * V3(1, 0, 1)
        if cur < SPEEDS[idx] * 0.85 or hv.Magnitude < SPEEDS[idx] * 0.6 then return end
        dir = hv.Unit
        sp = hv.Magnitude
    else
        if not flying or sp < SPLAT_SPEED then return end
        dir = vel.Unit
    end
    local ex = {char, bloodFolder, grabFolder}
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl.Character then table.insert(ex, pl.Character) end
    end
    rpW.FilterDescendantsInstances = ex
    local r = workspace:Raycast(hrp.Position, dir * math.max(sp * 0.07, 6), rpW)
    if r and r.Instance.CanCollide and math.abs(r.Normal.Y) < 0.6 then
        lastSplat = tick()
        task.spawn(wallSplat, r)
    end
end

-- ====== CUTSCENE DO TÚNEL (Trem Bala) ======
local O = V3(0, 9000, 0)
local VZ = -150

local function buildScene()
    local f = Instance.new("Folder")
    f.Name = "ATrainCutscene"
    f.Parent = workspace
    local DARK = C3(8, 10, 28)
    local function slab(size, pos, color, mat, collide)
        local p = Instance.new("Part")
        p.Anchored = true
        p.CanCollide = collide or false
        p.CanQuery = false
        p.CanTouch = false
        p.CastShadow = false
        p.Size = size
        p.Position = O + pos
        p.Color = color
        p.Material = mat or Enum.Material.SmoothPlastic
        p.TopSurface = Enum.SurfaceType.Smooth
        p.BottomSurface = Enum.SurfaceType.Smooth
        p.Parent = f
        return p
    end
    local L, cz = 960, -220
    slab(V3(40, 1, L), V3(0, -0.5, cz), DARK, Enum.Material.Metal, true)
    slab(V3(1, 24, L), V3(-20.5, 12, cz), DARK, nil, true)
    slab(V3(1, 24, L), V3(20.5, 12, cz), DARK, nil, true)
    slab(V3(42, 1, L), V3(0, 24.5, cz), DARK, nil, true)
    slab(V3(42, 26, 1), V3(0, 12, 260.5), DARK, nil, true)
    slab(V3(42, 26, 1), V3(0, 12, -700.5), DARK, nil, true)
    for _, x in ipairs({-3, 3}) do slab(V3(0.5, 0.3, L), V3(x, 0.15, cz), BLUE, Enum.Material.Neon) end
    for _, x in ipairs({-9, 9}) do slab(V3(0.3, 0.1, L), V3(x, 0.05, cz), WHITE, Enum.Material.Neon) end
    local n = 0
    for z = 250, -690, -30 do
        slab(V3(0.6, 24, 0.6), V3(-19.6, 12, z), BLUE, Enum.Material.Neon)
        slab(V3(0.6, 24, 0.6), V3(19.6, 12, z), BLUE, Enum.Material.Neon)
        local top = slab(V3(40, 0.6, 0.6), V3(0, 23.6, z), BLUE, Enum.Material.Neon)
        n = n + 1
        if n % 4 == 1 then
            local l = Instance.new("PointLight", top)
            l.Color = BLUE
            l.Range = 55
            l.Brightness = 2
        end
    end
    return f
end

local function makeVictim(pl, folder)
    local clone = clonePlayer(pl)
    if not clone then return nil end
    clone.Name = "ATrainVictim"
    local ch = clone:FindFirstChildOfClass("Humanoid")
    if ch then
        ch.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
        ch.WalkSpeed = 0
        ch.AutoRotate = false
    end
    clone.Parent = folder
    clone:PivotTo(CFrame.new(O + V3(0, 3.6, VZ)) * CFrame.Angles(0, math.pi, 0))
    return clone
end

local function makeTrain(folder)
    local wasSkin = skinOn
    if not wasSkin then applySkin() end
    char.Archivable = true
    local t = char:Clone()
    if not wasSkin then removeSkin() end
    if not t then return nil end
    for _, d in ipairs(t:GetDescendants()) do
        if d:IsA("LuaSourceContainer") or d:IsA("Humanoid") or d:IsA("Animator")
            or d:IsA("BillboardGui") or d:IsA("ForceField") then
            d:Destroy()
        end
    end
    t.Name = "ATrainRunner"
    local th = t:FindFirstChild("HumanoidRootPart")
    for _, d in ipairs(t:GetDescendants()) do
        if d:IsA("BasePart") then
            d.Anchored = true
            d.CanCollide = false
            d.Transparency = (d.Transparency >= 1 and d.Name == "HumanoidRootPart") and 1 or d.Transparency
        end
    end
    if th then
        t.PrimaryPart = th
        local tr = th:FindFirstChildOfClass("Trail")
        if tr then tr.Enabled = true end
        local sp = th:FindFirstChildOfClass("ParticleEmitter")
        if sp then sp.Rate = 300 end
        local pl = Instance.new("PointLight", th)
        pl.Color = BLUE
        pl.Range = 45
        pl.Brightness = 6
    end
    t.Parent = folder
    local streaks = {}
    for i, cfg in ipairs({{0, 3.5, 0.5, BLUE}, {1.2, 2.5, 0.3, WHITE}, {-1.2, 4.5, 0.3, BLUE}}) do
        local s = Instance.new("Part")
        s.Anchored = true
        s.CanCollide = false
        s.CanQuery = false
        s.CastShadow = false
        s.Material = Enum.Material.Neon
        s.Color = cfg[4]
        s.Transparency = 0.3
        s.Size = V3(cfg[3], cfg[3], 150)
        s.Parent = folder
        streaks[i] = {part = s, x = cfg[1], y = cfg[2]}
    end
    return t, streaks
end

local function cutsceneBody(pl)
    local cam = workspace.CurrentCamera
    cutBaseFov = cam.FieldOfView
    hrp.Anchored = true
    flash(0, 0.18, true)

    local folder = buildScene()
    cutFolder = folder
    local victim = makeVictim(pl, folder)
    local train, streaks = makeTrain(folder)
    if not victim or not train then error("falhou ao criar a cutscene") end

    cam.CameraType = Enum.CameraType.Scriptable
    cam.FieldOfView = 70
    cam.CFrame = CFrame.lookAt(O + V3(-17, 5, VZ), O + V3(0, 3.8, VZ))
    task.wait(0.15)
    flash(1, 0.3, false)

    local startT = tick()
    local zt, state, tHit, shake, phase = 250, "wait", 0, 0, 0
    local look = O + V3(0, 3.8, VZ)

    local function doImpact()
        playImpactSound()
        shake = 1.3
        flashFrame.BackgroundTransparency = 0.35
        flash(1, 0.4, false)
        local e = Instance.new("Part")
        e.Anchored = true
        e.CanCollide = false
        e.Transparency = 1
        e.Size = V3(1, 1, 1)
        e.Position = O + V3(0, 3.5, VZ)
        e.Parent = folder
        local pe = Instance.new("ParticleEmitter", e)
        pe.Color = ColorSequence.new(C3(140, 0, 5))
        pe.Size = NumberSequence.new(0.7, 0.2)
        pe.Lifetime = NumberRange.new(0.8, 1.6)
        pe.Speed = NumberRange.new(20, 60)
        pe.SpreadAngle = Vector2.new(180, 180)
        pe.Acceleration = V3(0, -60, 0)
        pe.Rate = 0
        pcall(function()
            pe.TimeScale = 0.3
            TS:Create(pe, TweenInfo.new(1.2), {TimeScale = 1}):Play()
        end)
        pe:Emit(160)
        local vh = victim:FindFirstChildOfClass("Humanoid")
        victim:BreakJoints()
        if vh then vh.Health = 0 end
        for _, p in ipairs(victim:GetDescendants()) do
            if p:IsA("BasePart") then
                p.AssemblyLinearVelocity = V3(math.random(-15, 15), 20 + math.random() * 35, -(80 + math.random() * 60))
                p.AssemblyAngularVelocity = V3(math.random(-12, 12), math.random(-12, 12), math.random(-12, 12))
            end
        end
        local tor = victim:FindFirstChild("UpperTorso") or victim:FindFirstChild("Torso") or victim:FindFirstChild("HumanoidRootPart")
        if tor then
            local te = Instance.new("ParticleEmitter", tor)
            te.Color = ColorSequence.new(C3(150, 0, 5))
            te.Size = NumberSequence.new(0.5, 0.1)
            te.Lifetime = NumberRange.new(0.4, 0.8)
            te.Speed = NumberRange.new(2, 8)
            te.SpreadAngle = Vector2.new(180, 180)
            te.Acceleration = V3(0, -40, 0)
            te.Rate = 90
            task.delay(1.3, function() te.Rate = 0 end)
        end
    end

    while true do
        local dt = RS.Heartbeat:Wait()
        local now = tick() - startT
        local camX = -17 + math.min(now, 2) * 2
        local camPos = O + V3(camX, 5, VZ)
        local off = Vector3.zero
        if shake > 0 then
            shake = math.max(shake - dt * 1.6, 0)
            off = V3(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2 * shake
        end
        cam.CFrame = CFrame.lookAt(camPos + off, look + off * 0.3)

        if state == "wait" then
            if now >= 1.5 then state = "fast" shake = 0.25 end
        elseif state == "fast" then
            zt = zt - 1100 * dt
            if zt <= VZ + 28 then state = "slow" end
        elseif state == "slow" then
            zt = zt - 40 * dt
            if zt <= VZ + 1.5 then
                state = "hit"
                tHit = now
                doImpact()
            end
        elseif state == "hit" then
            local since = now - tHit
            zt = zt - (since < 0.9 and 50 or 50 + (since - 0.9) * 1500) * dt
            if since >= 1.8 then break end
        end

        phase = phase + dt * 40
        poseRun(train, phase)
        train:PivotTo(CFrame.new(O + V3(0, 3.3, zt)) * CFrame.Angles(-math.rad(35), 0, 0))
        for _, s in ipairs(streaks) do
            s.part.Position = O + V3(s.x, s.y, zt + 80)
        end
    end
    flash(0, 0.25, true)
end

local function runCutscene(pl)
    if cutActive then return end
    cutActive = true
    local ok, err = pcall(cutsceneBody, pl)
    if not ok then warn("[A-Train cutscene] " .. tostring(err)) end
    pcall(function()
        local cam = workspace.CurrentCamera
        cam.CameraType = Enum.CameraType.Custom
        cam.FieldOfView = cutBaseFov
    end)
    if cutFolder then cutFolder:Destroy() cutFolder = nil end
    pcall(function()
        if hrp and hrp.Parent then
            hrp.Anchored = false
            hrp.AssemblyLinearVelocity = Vector3.zero
        end
    end)
    cur = 16
    cutActive = false
    flash(1, 0.35, false)
    aftermath(pl)
end

-- ====== HOMELANDER: VOAR ======
local function setFly(v)
    if v == flying then return end
    flying = v
    if v then
        hum.PlatformStand = true
        bv = Instance.new("BodyVelocity")
        bv.MaxForce = V3(1e9, 1e9, 1e9)
        bv.Velocity = Vector3.zero
        bv.Parent = hrp
        bg = Instance.new("BodyGyro")
        bg.MaxTorque = V3(1e9, 1e9, 1e9)
        bg.P = 2e4
        bg.D = 800
        bg.CFrame = hrp.CFrame
        bg.Parent = hrp
    else
        if bv then bv:Destroy() bv = nil end
        if bg then bg:Destroy() bg = nil end
        if hum and hum.Parent then hum.PlatformStand = false end
        if trail then trail.Enabled = false end
        if sparks then sparks.Rate = 0 end
    end
    if btnRef.fly then btnRef.fly.Text = flying and "VOAR: ON" or "VOAR: OFF" end
end

local function flyStep()
    if not (flying and bv and bg) then return end
    local cam = workspace.CurrentCamera
    local look = cam.CFrame.LookVector
    local fl = V3(look.X, 0, look.Z)
    if fl.Magnitude < 0.01 then fl = V3(0, 0, -1) end
    fl = fl.Unit
    local fr = V3(-fl.Z, 0, fl.X)
    local md = hum.MoveDirection
    local dir = Vector3.zero
    if md.Magnitude > 0.05 then
        dir = look * md:Dot(fl) + fr * md:Dot(fr)
    end
    if flyUp then dir = dir + Vector3.yAxis end
    if flyDown then dir = dir - Vector3.yAxis end
    if dir.Magnitude > 1 then dir = dir.Unit end
    local sp = FLY_SPEEDS[flyIdx]
    bv.Velocity = dir * sp
    local pos = hrp.Position
    if dir.Magnitude > 0.1 then
        local u = dir.Unit
        local upRef = math.abs(u.Y) > 0.98 and Vector3.xAxis or Vector3.yAxis
        bg.CFrame = CFrame.lookAt(pos, pos + u, upRef) * CFrame.Angles(-math.pi / 2, 0, 0)
    else
        bg.CFrame = CFrame.lookAt(pos, pos + fl)
    end
    local fast = dir.Magnitude > 0.1 and sp >= 150
    if trail then trail.Enabled = fast end
    if sparks then sparks.Rate = fast and 60 or 0 end
end

-- ====== HOMELANDER: OLHO LASER ======
local laser = {}
local eyeGlow = {}
local laserDwell, scorchT = {}, 0
local rpL = RaycastParams.new()
rpL.FilterType = Enum.RaycastFilterType.Exclude

local function ensureLaser()
    if laser.endPart and laser.endPart.Parent then return true end
    local head = char:FindFirstChild("Head")
    if not head then return false end
    local endPart = Instance.new("Part")
    endPart.Anchored = true
    endPart.CanCollide = false
    endPart.CanQuery = false
    endPart.Transparency = 1
    endPart.Size = V3(0.5, 0.5, 0.5)
    endPart.Parent = grabFolder
    local ea = Instance.new("Attachment", endPart)
    local em = Instance.new("ParticleEmitter", endPart)
    em.Color = ColorSequence.new(C3(255, 150, 40))
    em.Size = NumberSequence.new(0.4, 0)
    em.Lifetime = NumberRange.new(0.2, 0.5)
    em.Speed = NumberRange.new(8, 20)
    em.SpreadAngle = Vector2.new(180, 180)
    em.LightEmission = 1
    em.Rate = 0
    local light = Instance.new("PointLight", endPart)
    light.Color = C3(255, 40, 40)
    light.Range = 22
    light.Brightness = 4
    light.Enabled = false
    laser.beams = {}
    for _, x in ipairs({-0.27, 0.27}) do
        local a = Instance.new("Attachment", head)
        a.Position = V3(x, 0.15, -head.Size.Z / 2)
        for _, cfg in ipairs({{0.35, C3(255, 30, 30)}, {0.12, C3(255, 220, 220)}}) do
            local b = Instance.new("Beam", head)
            b.Attachment0 = a
            b.Attachment1 = ea
            b.Width0 = cfg[1]
            b.Width1 = cfg[1] * 0.8
            b.Color = ColorSequence.new(cfg[2])
            b.LightEmission = 1
            b.LightInfluence = 0
            b.FaceCamera = true
            b.Segments = 1
            b.Enabled = false
            table.insert(laser.beams, b)
        end
    end
    laser.endPart, laser.em, laser.light = endPart, em, light
    return true
end

local function setLaser(v)
    if v == laserHeld then return end
    if v and not ensureLaser() then return end
    laserHeld = v
    if laser.beams then for _, b in ipairs(laser.beams) do b.Enabled = v end end
    if laser.light then laser.light.Enabled = v end
    if laser.em and not v then laser.em.Rate = 0 end
    for _, p in ipairs(eyeGlow) do pcall(function() p:Destroy() end) end
    eyeGlow = {}
    if v then
        local head = char:FindFirstChild("Head")
        if head then
            for _, x in ipairs({-0.27, 0.27}) do
                local g = Instance.new("Part")
                g.Size = V3(0.22, 0.12, 0.05)
                g.Color = C3(255, 30, 30)
                g.Material = Enum.Material.Neon
                g.CanCollide = false
                g.Massless = true
                g.CFrame = head.CFrame * CFrame.new(x, 0.15, -head.Size.Z / 2 - 0.02)
                g.Parent = char
                local w = Instance.new("WeldConstraint")
                w.Part0 = head
                w.Part1 = g
                w.Parent = g
                table.insert(eyeGlow, g)
            end
        end
    end
end

local function laserKill(pl)
    local c = pl.Character
    local th = c and c:FindFirstChild("HumanoidRootPart")
    if not th then return end
    -- fumaça/fogo rápido
    local e = Instance.new("Part")
    e.Anchored = true
    e.CanCollide = false
    e.Transparency = 1
    e.Size = V3(1, 1, 1)
    e.Position = th.Position
    e.Parent = bloodFolder
    local fe = Instance.new("ParticleEmitter", e)
    fe.Color = ColorSequence.new(C3(255, 140, 30), C3(40, 40, 40))
    fe.Size = NumberSequence.new(1.2, 0)
    fe.Lifetime = NumberRange.new(0.6, 1.2)
    fe.Speed = NumberRange.new(4, 12)
    fe.SpreadAngle = Vector2.new(180, 180)
    fe.LightEmission = 0.6
    fe.Rate = 0
    fe:Emit(60)
    Debris:AddItem(e, 4)
    shakeCam(0.6, 0.3)
    if bloodOn then bloodAt(th) end
    if organsOn then organsAt(th) end
    hideVictim(pl)
end

local function updateLaser(dt)
    if not laserHeld or not laser.endPart then return end
    local cam = workspace.CurrentCamera
    rpL.FilterDescendantsInstances = {char, grabFolder, bloodFolder}
    local origin = cam.CFrame.Position
    local r = workspace:Raycast(origin, cam.CFrame.LookVector * 600, rpL)
    local hitPos = r and r.Position or (origin + cam.CFrame.LookVector * 600)
    laser.endPart.CFrame = CFrame.new(hitPos)
    laser.em.Rate = 80
    if r then
        local mdl = r.Instance:FindFirstAncestorOfClass("Model")
        local pl = mdl and Players:GetPlayerFromCharacter(mdl)
        if pl and pl ~= lp and not hidden[pl] then
            laserDwell[pl] = (laserDwell[pl] or 0) + dt
            if laserDwell[pl] >= 0.6 then
                laserDwell[pl] = 0
                laserKill(pl)
            end
        else
            scorchT = scorchT + dt
            if scorchT > 0.12 then
                scorchT = 0
                stainN(r.Position, r.Normal, 0.9, 0.9, C3(20, 20, 20), true)
            end
        end
    end
end

-- ====== HOMELANDER: AGARRAR / ESMAGAR ======
local function nearestVictim()
    local best, bd = nil, GRAB_RANGE
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= lp and pl.Character and not hidden[pl] then
            local th = pl.Character:FindFirstChild("HumanoidRootPart")
            if th then
                local d = (th.Position - hrp.Position).Magnitude
                if d < bd then best, bd = pl, d end
            end
        end
    end
    return best
end

local function holdCF(t)
    return hrp.CFrame * CFrame.new(1.4, -0.2, -3.8) * CFrame.Angles(0, 0, math.sin(t * 20) * 0.06)
end

local function grab()
    local pl = nearestVictim()
    if not pl then return false end
    local pup = clonePlayer(pl)
    if not pup then return false end
    for _, d in ipairs(pup:GetDescendants()) do
        if d:IsA("Humanoid") or d:IsA("Animator") then d:Destroy() end
    end
    for _, d in ipairs(pup:GetDescendants()) do
        if d:IsA("BasePart") then
            d.Anchored = true
            d.CanCollide = false
        end
    end
    pup.Name = "ATrainPuppet"
    local ph = pup:FindFirstChild("HumanoidRootPart")
    if ph then pup.PrimaryPart = ph end
    pup.Parent = grabFolder
    pup:PivotTo(holdCF(0))
    hideVictim(pl, 1e9)
    grabbed = {pl = pl, puppet = pup, t0 = tick()}
    return true
end

local function dropGrab()
    if not grabbed then return end
    local g = grabbed
    grabbed = nil
    if g.puppet then g.puppet:Destroy() end
    local h = hidden[g.pl]
    if h then h.alive = false end
    if btnRef.grab then btnRef.grab.Text = "AGARRAR PESSOAS" end
end

local function updateGrab()
    if not grabbed then return end
    if not (grabbed.puppet and grabbed.puppet.Parent and grabbed.pl.Parent) then
        dropGrab()
        return
    end
    local t = tick() - grabbed.t0
    grabbed.puppet:PivotTo(holdCF(t))
    poseRun(grabbed.puppet, t * 22)
end

local function crush()
    local g = grabbed
    if not g then return end
    grabbed = nil
    if btnRef.grab then btnRef.grab.Text = "AGARRAR PESSOAS" end
    task.spawn(function()
        local pup = g.puppet
        local h = hidden[g.pl]
        if h then h.expire = tick() + DURATION end
        local head = pup:FindFirstChild("Head")
        local origSize = head and head.Size
        -- apertando
        local t0 = tick()
        while tick() - t0 < 0.55 do
            RS.Heartbeat:Wait()
            if not (hrp and hrp.Parent and pup.Parent) then break end
            local k = (tick() - t0) / 0.55
            pup:PivotTo(hrp.CFrame * CFrame.new(1.4, -0.2, -3.8) * CFrame.Angles(0, 0, math.sin(tick() * 70) * 0.1 * k))
            poseRun(pup, tick() * 45)
            if head and head.Parent then
                head.Size = V3(origSize.X * (1 + 0.5 * k), origSize.Y * (1 - 0.75 * k), origSize.Z * (1 + 0.5 * k))
                if k > 0.5 then
                    head.Color = C3(140, 15, 20)
                    for _, d in ipairs(head:GetChildren()) do
                        if d:IsA("Decal") then d.Transparency = 1 end
                    end
                end
            end
        end
        if not pup.Parent then return end
        -- esmagou: sangue, cérebro cai e o corpo desaba
        local hpos = (head and head.Position) or pup:GetPivot().Position
        shakeCam(1.0, 0.5)
        if bloodOn then burstBlood(hpos, 220) end
        if organsOn then dropBrain(hpos + V3(0, 0.5, 0)) end
        for _, p in ipairs(pup:GetDescendants()) do
            if p:IsA("BasePart") then
                p.Anchored = false
                if p.Parent == pup and p.Name ~= "HumanoidRootPart" then p.CanCollide = true end
            end
        end
        pup:BreakJoints()
        for _, p in ipairs(pup:GetDescendants()) do
            if p:IsA("BasePart") then
                p.AssemblyLinearVelocity = V3(math.random(-6, 6), -5, math.random(-6, 6))
            end
        end
        local tor = pup:FindFirstChild("UpperTorso") or pup:FindFirstChild("Torso")
        if tor and bloodOn then
            local te = Instance.new("ParticleEmitter", tor)
            te.Color = ColorSequence.new(C3(150, 0, 5))
            te.Size = NumberSequence.new(0.5, 0.1)
            te.Lifetime = NumberRange.new(0.4, 0.8)
            te.Speed = NumberRange.new(2, 8)
            te.SpreadAngle = Vector2.new(180, 180)
            te.Acceleration = V3(0, -40, 0)
            te.Rate = 70
            task.delay(3, function() te.Rate = 0 end)
            task.delay(1.4, function()
                if tor and tor.Parent then
                    local gp = ground(tor.Position)
                    if gp then
                        stain(gp, 7, 6, math.random() * math.pi)
                        for i = 1, 8 do
                            local a = math.random() * math.pi * 2
                            local gp2 = ground(gp + V3(math.cos(a) * (2 + math.random() * 4), 2, math.sin(a) * (2 + math.random() * 4)))
                            if gp2 then stain(gp2, 0.6 + math.random(), 0.6 + math.random(), math.random() * math.pi) end
                        end
                    end
                end
            end)
        end
        task.delay(DURATION, function()
            if pup and pup.Parent then
                for _, p in ipairs(pup:GetDescendants()) do
                    if p:IsA("BasePart") then TS:Create(p, TweenInfo.new(2), {Transparency = 1}):Play() end
                end
                Debris:AddItem(pup, 2.2)
            end
        end)
    end)
end

local function grabOrCrush()
    if grabbed then
        crush()
    else
        if grab() then
            if btnRef.grab then btnRef.grab.Text = "ESMAGAR!" end
        elseif btnRef.grab then
            local b = btnRef.grab
            b.Text = "NINGUÉM PERTO"
            task.delay(1.2, function() if b and b.Parent and not grabbed then b.Text = "AGARRAR PESSOAS" end end)
        end
    end
end

-- ====== MODO: LIMPEZA ======
local function setRun(v)
    running = v
    if btnRef.run then btnRef.run.Text = running and "CORRER: ON" or "CORRER: OFF" end
    if not running then
        cur = 16
        if hum and hum.Parent then hum.WalkSpeed = 16 end
        if trail then trail.Enabled = false end
        if sparks then sparks.Rate = 0 end
    end
end

local function cleanupMode()
    setRun(false)
    setFly(false)
    setLaser(false)
    dropGrab()
    flyUp, flyDown = false, false
    if skinOn then removeSkin() skinOn = false end
    if hum and hum.Parent then hum.WalkSpeed = 16 hum.PlatformStand = false end
end

-- ====== GUI: AVISO, MENU, PAINEL ======
local function mkBtn(parent, text, x, y, w, h, color)
    local b = Instance.new("TextButton", parent)
    b.Size = UDim2.new(0, w, 0, h)
    b.Position = UDim2.new(0, x, 0, y)
    b.BackgroundColor3 = color or C3(35, 40, 75)
    b.TextColor3 = Color3.new(1, 1, 1)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 13
    b.TextWrapped = true
    b.Text = text
    Instance.new("UICorner", b)
    return b
end

local panel = Instance.new("Frame", gui)
panel.Size = UDim2.new(0, 350, 0, 260)
panel.Position = UDim2.new(0, 10, 0.5, -130)
panel.BackgroundColor3 = C3(15, 18, 40)
panel.Active = true
panel.Draggable = true
panel.Visible = false
Instance.new("UICorner", panel)

local panelTitle = Instance.new("TextLabel", panel)
panelTitle.Size = UDim2.new(1, 0, 0, 28)
panelTitle.BackgroundTransparency = 1
panelTitle.Font = Enum.Font.GothamBlack
panelTitle.TextSize = 17

local speedLbl = Instance.new("TextLabel", panel)
speedLbl.Size = UDim2.new(1, 0, 0, 20)
speedLbl.Position = UDim2.new(0, 0, 0, 28)
speedLbl.BackgroundTransparency = 1
speedLbl.Text = "0 km/h"
speedLbl.TextColor3 = Color3.new(1, 1, 1)
speedLbl.Font = Enum.Font.GothamBold
speedLbl.TextSize = 14

local panelBtns = {}
local menuBtn = mkBtn(panel, "↩ MENU", 10, 0, 160, 30, C3(50, 50, 90))
local closeBtn = mkBtn(panel, "❌ FECHAR", 180, 0, 160, 30, C3(110, 30, 30))

local showMenu -- declarada abaixo

local function buildPanel(titleText, titleColor, specs)
    for _, b in ipairs(panelBtns) do b:Destroy() end
    panelBtns = {}
    btnRef = {}
    panelTitle.Text = titleText
    panelTitle.TextColor3 = titleColor
    for i, spec in ipairs(specs) do
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local b = mkBtn(panel, spec.text, 10 + col * 170, 52 + row * 34, 160, 30, spec.color)
        if spec.id then btnRef[spec.id] = b end
        if spec.hold then
            b.InputBegan:Connect(function(i2)
                if i2.UserInputType == Enum.UserInputType.Touch or i2.UserInputType == Enum.UserInputType.MouseButton1 then
                    spec.down()
                end
            end)
            b.InputEnded:Connect(function(i2)
                if i2.UserInputType == Enum.UserInputType.Touch or i2.UserInputType == Enum.UserInputType.MouseButton1 then
                    spec.up()
                end
            end)
        else
            b.MouseButton1Click:Connect(function() spec.click(b) end)
        end
        table.insert(panelBtns, b)
    end
    local rows = math.ceil(#specs / 2)
    local y = 52 + rows * 34 + 4
    menuBtn.Position = UDim2.new(0, 10, 0, y)
    closeBtn.Position = UDim2.new(0, 180, 0, y)
    panel.Size = UDim2.new(0, 350, 0, y + 40)
    panel.Position = UDim2.new(0, 10, 0.5, -(y + 40) / 2)
end

local function toggleSpec(id, label, get, set)
    return {
        id = id,
        text = label .. (get() and ": ON" or ": OFF"),
        click = function(b)
            set(not get())
            b.Text = label .. (get() and ": ON" or ": OFF")
        end,
    }
end

local function atrainSpecs()
    return {
        {id = "skin", text = "SKIN: OFF", click = function(b)
            skinOn = not skinOn
            if skinOn then applySkin() else removeSkin() end
            b.Text = skinOn and "SKIN: ON" or "SKIN: OFF"
        end},
        {id = "run", text = "CORRER: OFF", click = function() setRun(not running) end},
        {id = "max", text = "VEL MAX: " .. SPEEDS[idx], click = function(b)
            idx = idx % #SPEEDS + 1
            b.Text = "VEL MAX: " .. SPEEDS[idx]
        end},
        toggleSpec("blood", "SANGUE", function() return bloodOn end, function(v) bloodOn = v end),
        toggleSpec("organs", "ÓRGÃOS", function() return organsOn end, function(v) organsOn = v end),
        toggleSpec("slow", "CÂMERA LENTA", function() return slowOn end, function(v) slowOn = v end),
        toggleSpec("cut", "CUTSCENE", function() return cutOn end, function(v) cutOn = v end),
        toggleSpec("sound", "SOM", function() return soundOn end, function(v) soundOn = v end),
        toggleSpec("wall", "PAREDE", function() return wallOn end, function(v) wallOn = v end),
    }
end

local function homeSpecs()
    return {
        {id = "skin", text = "SKIN: OFF", click = function(b)
            skinOn = not skinOn
            if skinOn then applySkin() else removeSkin() end
            b.Text = skinOn and "SKIN: ON" or "SKIN: OFF"
        end},
        {id = "fly", text = "VOAR: OFF", click = function() setFly(not flying) end},
        {id = "fspeed", text = "VEL VOO: " .. FLY_SPEEDS[flyIdx], click = function(b)
            flyIdx = flyIdx % #FLY_SPEEDS + 1
            b.Text = "VEL VOO: " .. FLY_SPEEDS[flyIdx]
        end},
        {id = "grab", text = "AGARRAR PESSOAS", color = C3(120, 40, 40), click = function() grabOrCrush() end},
        {id = "laser", text = "👁 OLHO LASER (segurar)", color = C3(140, 20, 20), hold = true,
            down = function() setLaser(true) end, up = function() setLaser(false) end},
        {id = "up", text = "⬆ SUBIR (segurar)", hold = true,
            down = function() flyUp = true end, up = function() flyUp = false end},
        {id = "down", text = "⬇ DESCER (segurar)", hold = true,
            down = function() flyDown = true end, up = function() flyDown = false end},
        toggleSpec("blood", "SANGUE", function() return bloodOn end, function(v) bloodOn = v end),
        toggleSpec("organs", "ÓRGÃOS", function() return organsOn end, function(v) organsOn = v end),
        toggleSpec("sound", "SOM", function() return soundOn end, function(v) soundOn = v end),
        toggleSpec("wall", "PAREDE", function() return wallOn end, function(v) wallOn = v end),
        toggleSpec("slow", "CÂMERA LENTA", function() return slowOn end, function(v) slowOn = v end),
    }
end

local menu = Instance.new("Frame", gui)
menu.Size = UDim2.new(0, 390, 0, 210)
menu.Position = UDim2.new(0.5, -195, 0.5, -105)
menu.BackgroundColor3 = C3(15, 18, 40)
menu.Visible = false
Instance.new("UICorner", menu)

local function enterMode(m)
    menu.Visible = false
    cleanupMode()
    mode = m
    if m == "atrain" then
        buildPanel("🚄 TREM BALA (A-TRAIN)", C3(90, 180, 255), atrainSpecs())
    else
        buildPanel("🦸 HOMELANDER", C3(235, 190, 60), homeSpecs())
    end
    panel.Visible = true
end

showMenu = function()
    cleanupMode()
    mode = nil
    panel.Visible = false
    menu.Visible = true
end

menuBtn.MouseButton1Click:Connect(function() showMenu() end)

do
    local mt = Instance.new("TextLabel", menu)
    mt.Size = UDim2.new(1, 0, 0, 36)
    mt.BackgroundTransparency = 1
    mt.Text = "ESCOLHE O PERSONAGEM"
    mt.TextColor3 = Color3.new(1, 1, 1)
    mt.Font = Enum.Font.GothamBlack
    mt.TextSize = 18

    local bA = mkBtn(menu, "🚄\nTREM BALA", 15, 60, 170, 120, C3(25, 60, 140))
    bA.TextSize = 18
    local bH = mkBtn(menu, "🦸\nHOMELANDER", 205, 60, 170, 120, C3(140, 100, 20))
    bH.TextSize = 18
    local tag = Instance.new("TextLabel", menu)
    tag.Size = UDim2.new(0, 60, 0, 20)
    tag.Position = UDim2.new(0, 260, 0, 38)
    tag.BackgroundColor3 = C3(40, 200, 80)
    tag.Text = "NOVO"
    tag.TextColor3 = Color3.new(1, 1, 1)
    tag.Font = Enum.Font.GothamBlack
    tag.TextSize = 14
    Instance.new("UICorner", tag)

    bA.MouseButton1Click:Connect(function() enterMode("atrain") end)
    bH.MouseButton1Click:Connect(function() enterMode("homelander") end)
end

-- aviso inicial
local warnFrame = Instance.new("Frame", gui)
warnFrame.Size = UDim2.new(1, 0, 1, 0)
warnFrame.BackgroundColor3 = Color3.new(0, 0, 0)
warnFrame.BackgroundTransparency = 0.25
warnFrame.ZIndex = 50
do
    local box = Instance.new("Frame", warnFrame)
    box.Size = UDim2.new(0, 360, 0, 240)
    box.Position = UDim2.new(0.5, -180, 0.5, -120)
    box.BackgroundColor3 = C3(25, 15, 20)
    box.ZIndex = 51
    Instance.new("UICorner", box)
    local st = Instance.new("UIStroke", box)
    st.Color = C3(200, 30, 40)
    st.Thickness = 2

    local t = Instance.new("TextLabel", box)
    t.Size = UDim2.new(1, 0, 0, 36)
    t.BackgroundTransparency = 1
    t.Text = "⚠️ AVISO"
    t.TextColor3 = C3(255, 70, 70)
    t.Font = Enum.Font.GothamBlack
    t.TextSize = 22
    t.ZIndex = 52

    local d = Instance.new("TextLabel", box)
    d.Size = UDim2.new(1, -30, 0, 120)
    d.Position = UDim2.new(0, 15, 0, 42)
    d.BackgroundTransparency = 1
    d.Text = "Este script tem conteúdo GORE (sangue, órgãos e violência) e efeitos de FLASH (luzes piscando).\n\nNão é recomendado para pessoas sensíveis, nem para quem tem epilepsia ou sensibilidade a luzes."
    d.TextColor3 = Color3.new(1, 1, 1)
    d.Font = Enum.Font.Gotham
    d.TextSize = 14
    d.TextWrapped = true
    d.TextYAlignment = Enum.TextYAlignment.Top
    d.ZIndex = 52

    local ok = mkBtn(box, "OK, ENTENDI", 20, 180, 150, 40, C3(40, 140, 60))
    ok.ZIndex = 52
    local no = mkBtn(box, "SAIR", 190, 180, 150, 40, C3(110, 30, 30))
    no.ZIndex = 52
    ok.MouseButton1Click:Connect(function()
        warnFrame:Destroy()
        menu.Visible = true
    end)
    no.MouseButton1Click:Connect(function() gui:Destroy() end)
end

-- ====== TECLADO (PC) ======
table.insert(conns, UIS.InputBegan:Connect(function(i, gp)
    if gp or not mode then return end
    if i.KeyCode == Enum.KeyCode.E then
        if mode == "atrain" then setRun(not running) else setFly(not flying) end
    elseif mode == "homelander" then
        if i.KeyCode == Enum.KeyCode.F then setLaser(true)
        elseif i.KeyCode == Enum.KeyCode.G then grabOrCrush()
        elseif i.KeyCode == Enum.KeyCode.Space then flyUp = true
        elseif i.KeyCode == Enum.KeyCode.LeftControl then flyDown = true end
    end
end))
table.insert(conns, UIS.InputEnded:Connect(function(i)
    if i.KeyCode == Enum.KeyCode.F then setLaser(false)
    elseif i.KeyCode == Enum.KeyCode.Space then flyUp = false
    elseif i.KeyCode == Enum.KeyCode.LeftControl then flyDown = false end
end))

-- ====== LOOP PRINCIPAL ======
table.insert(conns, RS.Heartbeat:Connect(function(dt)
    if not (hum and hum.Parent and hrp and hrp.Parent) then return end
    local vel = hrp.AssemblyLinearVelocity
    speedLbl.Text = math.floor(vel.Magnitude * 0.9) .. " km/h"
    if cutActive or splatActive or not mode then return end

    if mode == "atrain" then
        if running then
            local maxSpd = SPEEDS[idx]
            local horiz = (vel * V3(1, 0, 1)).Magnitude
            cur = math.min(cur + (maxSpd - 16) / RAMP * dt, maxSpd)
            hum.WalkSpeed = cur
            if trail then trail.Enabled = cur > 60 end
            if sparks then sparks.Rate = cur > 60 and math.floor(cur / 4) or 0 end

            local atMax = cur >= maxSpd * 0.98 and horiz > maxSpd * 0.6
            if atMax then
                local now = tick()
                for _, pl in ipairs(Players:GetPlayers()) do
                    if pl ~= lp and pl.Character and not hidden[pl] then
                        local th = pl.Character:FindFirstChild("HumanoidRootPart")
                        if th and (th.Position - hrp.Position).Magnitude <= HIT_DIST
                            and (not lastHit[pl] or now - lastHit[pl] > 3) then
                            lastHit[pl] = now
                            if cutOn then
                                task.spawn(runCutscene, pl)
                            else
                                playImpactSound()
                                aftermath(pl)
                            end
                            break
                        end
                    end
                end
            end
        end
    else
        flyStep()
        updateGrab()
        updateLaser(dt)
    end

    if wallOn and not splatActive and not cutActive then checkWall() end
end))

-- respawn
table.insert(conns, lp.CharacterAdded:Connect(function(c)
    bind(c)
    cur = 16
    flying, flyUp, flyDown = false, false, false
    bv, bg = nil, nil
    laserHeld = false
    laser = {}
    eyeGlow = {}
    selfStore = {}
    splatActive = false
    if btnRef.fly then btnRef.fly.Text = "VOAR: OFF" end
    if grabbed then dropGrab() end
    skinPieces, origColors, origMats, origCloth = {}, {}, {}, {}
    setupFX()
    if skinOn then task.wait(0.8) applySkin() end
end))

-- ====== FECHAR ======
closeBtn.MouseButton1Click:Connect(function()
    for _, c in ipairs(conns) do c:Disconnect() end
    for _, h in pairs(hidden) do h.alive = false end
    cleanupMode()
    timeScale = 1
    cutActive = false
    splatActive = false
    pcall(function()
        local cam = workspace.CurrentCamera
        cam.CameraType = Enum.CameraType.Custom
        cam.FieldOfView = cutBaseFov
    end)
    pcall(function() setSelfVisible(true) end)
    if cutFolder then cutFolder:Destroy() end
    if hrp and hrp.Parent then hrp.Anchored = false end
    if trail then trail:Destroy() end
    if sparks then sparks:Destroy() end
    bloodFolder:Destroy()
    grabFolder:Destroy()
    gui:Destroy()
end)
