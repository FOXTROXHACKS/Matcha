if _G.MeowAutoReel then _G.MeowAutoReel.running = false end
local state = { running = true }
_G.MeowAutoReel = state
local player = game:GetService("Players").LocalPlayer

local ZONE_A, ZONE_B = 256, 160
local AUTO_CAST     = true
local CAST_DELAY    = 1.0   -- pause in idle before throwing
local CAST_CHARGE   = 0.62   -- cast charge time
local BITE_DELAY    = 0.15  -- wait after fish bite
local CLOSE_DELAY   = 0.8   -- wait before close click
local CLOSE_EVERY   = 0.6   -- retry close popup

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

local base = findBase()
local wasReeling, pressed = false, false
local lastAction, since, lastClick = nil, os.clock(), 0

task.spawn(function()
    while state.running and _G.MeowAutoReel == state do
        local c = player.Character
        local action = c and c:GetAttribute("Action") or ""
        local reeling = action == "reel"
        local down = false
        local now = os.clock()

        if action ~= lastAction then
            lastAction, since = action, now
        end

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
        wasReeling = reeling

        if down ~= pressed then
            if down then mouse1press() else mouse1release() end
            pressed = down
        end

        if not reeling and AUTO_CAST and isrbxactive() then
            if action == "bite" and now - since > BITE_DELAY and now - lastClick > 0.4 then
                click(); lastClick = os.clock()
            elseif action == "hold_up" and now - since > CLOSE_DELAY and now - lastClick > CLOSE_EVERY then
                click(); lastClick = os.clock()
            elseif action == "" and now - since > CAST_DELAY then
                mouse1press(); task.wait(CAST_CHARGE); mouse1release()
                since = os.clock()
            end
        end
        task.wait(0.015)
    end
    mouse1release()
end)
