ScriptVersion = "v1.3"

if _G.MeowAutoReel then _G.MeowAutoReel.running = false end
local state = { running = true, enabled = true }
_G.MeowAutoReel = state
local player = game:GetService("Players").LocalPlayer

local ZONE_A, ZONE_B = 256, 160
local TOGGLE_KEY    = 0x58   -- X
local START_ENABLED = true

local AUTO_CAST     = true
local CAST_DELAY    = 0.01
local CAST_CHARGE   = 0.62
local BITE_DELAY    = 0.01
local CLOSE_DELAY   = 0.01
local CLOSE_EVERY   = 0.01

local PRESS_E_ON_CLOSE = true
local E_KEY = 0x45   -- E
state.enabled = START_ENABLED
------------------------------DEBUG
local DEBUG_KEY = 0x5A -- Z
local DEBUG_START_ENABLED = false
local debugEnabled = DEBUG_START_ENABLED
local debugKeyWas = false
local lastDebugState = nil
------------------------------DEBUG
local function debugKeyDown()
    if type(iskeypressed) ~= "function" then
        return false
    end

    for _, key in ipairs({ DEBUG_KEY, "Z" }) do
        local ok, result = pcall(iskeypressed, key)

        if ok and result == true then
            return true
        end
    end

    return false
end--debug

local function say(msg)
    print(msg)
    if type(notify) == "function" then
        pcall(notify, msg, "Meow AutoFish "..ScriptVersion, 3)
    end
end

local keyArg
local function keyDown()
    if type(iskeypressed) ~= "function" then return false end
    if keyArg ~= nil then
        local ok, r = pcall(iskeypressed, keyArg)
        return ok and r == true
    end
    for _, a in ipairs({ TOGGLE_KEY, "X" }) do
        local ok = pcall(iskeypressed, a)
        if ok then keyArg = a break end
    end
    return false
end

local warnedKey = false
local function tapKey(code, name)
    if type(keypress) ~= "function" or type(keyrelease) ~= "function" then
        if not warnedKey then
            warnedKey = true
            print("keypress/keyrelease no existen: no se puede presionar E")
        end
        return false
    end
    local arg = code
    if not pcall(keypress, arg) then
        arg = name
        if not pcall(keypress, arg) then return false end
    end
    task.wait(0.05)
    pcall(keyrelease, arg)
    return true
end

local function rd(addr)
    local ok, v = pcall(memory_read, "double", addr)
    if ok and type(v) == "number" and v == v then return v end
    return nil
end



local function findBase()
    local ok, res = pcall(findgc, "canLose", { tension = "number" })
    if ok and type(res) == "table" then
        for _, e in ipairs(res) do
            if e.key == "tension" then return tonumber(e.addr) end
        end
    end
    return nil
end

local function click()
    mouse1press(); task.wait(0.04); mouse1release()
end

local function closeCatch()
    click()
    if PRESS_E_ON_CLOSE then tapKey(E_KEY, "E") end
end


local function getFishingWord()
    local ok, result = pcall(function()
        local gui = player:FindFirstChild("PlayerGui")
        local hud = gui and gui:FindFirstChild("FishingHud")
        local cast = hud and hud:FindFirstChild("Cast")
        local face = cast and cast:FindFirstChild("ChatFace")
        local word = face and face:FindFirstChild("Word")

        return word and word.Text
    end)

    if not ok or type(result) ~= "string" then
        return ""
    end

    return result:match("^%s*(.-)%s*$"):lower()
end

local base = findBase()
print("tension address:", base)
if type(iskeypressed) ~= "function" then
    print("iskeypressed not found: the X toggle won't work")
end
say("AutoFish loaded (" .. (state.enabled and "ON" or "OFF") .. ") - press X to toggle")

local wasReeling, pressed, keyWas = false, false, false
local lastAction, since, lastClick = nil, os.clock(), 0

task.spawn(function()
    while state.running and _G.MeowAutoReel == state do
        local k = isrbxactive() and keyDown()
        if k and not keyWas then
            state.enabled = not state.enabled
            say("AutoFish " .. (state.enabled and "ON" or "OFF"))
        end
        keyWas = k

        local action = getFishingWord()
        local reeling = action == "reel"

        local down = false
        local now = os.clock()

------------------------------DEBUG
        local z = isrbxactive() and debugKeyDown()
        if z and not debugKeyWas then
            debugEnabled = not debugEnabled
            print("[DEBUG] " .. (debugEnabled and "ENABLED" or "DISABLED"))
            if debugEnabled then
                lastDebugState = action
                print("[DEBUG] Current state: " .. tostring(action))
            else
                lastDebugState = nil
            end
        end
        debugKeyWas = z
        if debugEnabled and action ~= lastDebugState then
            lastDebugState = action
            print("[DEBUG] State changed: " .. tostring(action))
        end
------------------------------DEBUG

        if action ~= lastAction then
            lastAction, since = action, now
        end

        if state.enabled then
            if reeling and not wasReeling then
                local t = base and rd(base)
                if not t or t < -0.01 or t > 1.01 then
                    base = findBase()
                end
            end

            if reeling and base and isrbxactive() then
                local t, a, b = rd(base), rd(base + ZONE_A), rd(base + ZONE_B)
                if t and a and b then down = t < (a + b) / 2 end
            end

            if not reeling and AUTO_CAST and isrbxactive() then  --now canged names, hook! = bite, ok = catch, cast or Bag it = cast again
                if action == "hook!" and now - since > BITE_DELAY and now - lastClick > 0.4 then
                    click(); lastClick = os.clock()
                elseif action == "ok" and now - since > CLOSE_DELAY and now - lastClick > CLOSE_EVERY then
                    closeCatch(); lastClick = os.clock()
                elseif (action == "cast" or action == "bag it") and now - since > CAST_DELAY then
                    mouse1press(); task.wait(CAST_CHARGE); mouse1release()
                    since = os.clock()
                end
            end
        end
        wasReeling = reeling
        if down ~= pressed then
            if down then mouse1press() else mouse1release() end
            pressed = down
        end

        task.wait(0.015)
    end
    mouse1release()
end)
