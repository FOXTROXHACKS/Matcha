setrobloxinput(true)

local player  = game.Players.LocalPlayer
local map     = workspace:WaitForChild("Map")
local effects = workspace:WaitForChild("Effects")
local tickets = effects:WaitForChild("Tickets")

local collected = 0          -- contadores (se incrementan, nunca se muestran)
local total     = 0
local busy      = false
local DEFAULT_NEXTBOT_DISTANCE = 50

-- UI de Matcha (fn(tab) se ejecuta cada frame, por eso inicializamos el valor una sola vez)
local uiInitialized = false
UI.AddTab("Evade Farm", function(tab)
    local section = tab:Section("Auto Farm", "Left")
    section:Toggle("evade_autofarm", "Auto Farm")
    section:Keybind("evade_autofarm_kb", 0x50, "toggle") -- 0x50 = P
    section:SliderInt("evade_nextbot_dist", "Nextbot Distance", 10, 300, DEFAULT_NEXTBOT_DISTANCE)

    if not uiInitialized then
        UI.SetValue("evade_autofarm", true)
        uiInitialized = true
    end
end)

local function isAutoFarmEnabled()
    local val = UI.GetValue("evade_autofarm")
    if val == nil then
        return true
    end
    return val
end

local function getNextbotDistance()
    local val = UI.GetValue("evade_nextbot_dist")
    if type(val) == "number" then
        return val
    end
    return DEFAULT_NEXTBOT_DISTANCE
end

-- Anti-AFK: pulsa W (keycode 87) 0.1s cada 100s
task.spawn(function()
    while true do
        keypress(87)
        task.wait(0.1)
        keyrelease(87)
        task.wait(100)
    end
end)

-- Devuelve el HumanoidRootPart del jugador (o nil)
local function getRoot()
    local playersFolder = workspace:FindFirstChild("Players")
    if not playersFolder then
        task.wait(0.25)
        return nil
    end
    local char = playersFolder:FindFirstChild(player.Name)
    if not char then
        task.wait(0.25)
        return nil
    end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if hrp ~= nil then
        return hrp
    end
    return nil
end

-- true si algun NPC (atributo "AI") esta a <= maxDist studs de la parte dada
local function nextbotNear(part, maxDist)
    if not part or not part.Parent or not part:IsDescendantOf(game.Workspace) then
        return
    end
    local playersFolder = workspace:FindFirstChild("Players")
    if not playersFolder then
        return nil
    end
    local closest = math.huge
    local found = false
    for _, v in ipairs(playersFolder:GetDescendants()) do
        if v:GetAttribute("AI") == true then
            local hrp = v:FindFirstChild("HumanoidRootPart")
            if hrp then
                found = true
                if part and part.Parent and part:IsDescendantOf(game.Workspace) and hrp then
                    local dist = (part.Position - hrp.Position).Magnitude
                    if dist < closest then
                        closest = dist
                    end
                end
            end
        end
    end
    if found and closest <= maxDist then
        return true
    end
    return false
end

-- Bucle principal del farmeo
task.spawn(function()
    while true do
        task.wait(0.5)
        if not isAutoFarmEnabled() then continue end

        local root = getRoot()
        -- sube al "lugar seguro" (Y = 7999) si no esta ya arriba
        if root and root.CFrame.Y < 7000 then
            root.CFrame = CFrame.new(root.CFrame.X, 7999, root.CFrame.Z)
        end

        -- busca un objeto objetivo en la carpeta Tickets
        local target = nil
        for _, v in ipairs(tickets:GetDescendants()) do
            if v.Name == "HumanoidRootPart" and v:IsA("MeshPart") and v.Parent ~= nil then
                target = v
                break
            end
        end

        if target == nil then continue end
        if not root then continue end

        busy = true
        local startTime = os.clock()
        local timeout = 3
        local nextbotDist = getNextbotDistance()

        while target and target:IsDescendantOf(game.Workspace) and root and root.Parent
              and os.clock() - startTime <= timeout do
            if nextbotNear(target, nextbotDist) == true then
                warn("Nextbox is close so teleporting to safe place")
                break
            end
            if target and target:IsDescendantOf(game.Workspace) and root
               and target.CFrame and root.CFrame and root.AssemblyLinearVelocity then
                root.CFrame = target.CFrame
                root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            end
            task.wait(0.1)
        end

        -- vuelve al lugar seguro
        if root and root.CFrame then
            root.CFrame = CFrame.new(root.CFrame.X, 7999, root.CFrame.Z)
        end

        if not target or not target:IsDescendantOf(game.Workspace) then
            collected = collected + 1
            total = total + 1
        end
        busy = false
    end
end)
