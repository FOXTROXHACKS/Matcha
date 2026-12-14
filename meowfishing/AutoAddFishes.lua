--AutoAddFishes v1
-- ==========================================
-- CONFIG
-- ==========================================
local LOGS = false
local COLOR_LOGS = false -- true = print RGB + fav/non-fav status for every scanned fish

local CONFIG = {
	CM = {--works
		Enabled = true,
		Rule = "Under", -- "Under" | "UnderOrEqual" | "Over" | "OverOrEqual"
		Value = 200,
	},
	IgnoreFavorites = true, -- skip favorite color [200, 86, 107] (doesnt work propperly)
	NameMode = "Ignore",    -- "Ignore" | "Only" | "None" 
	Names = {--works
		"Papewing Dragon",
		"Tidesaw",
		"Wing Dragon",
		"Bog King",
		"Stragfin Trout",
		"Prism Jaw",
		"AnchorHead",
		"Mammoth Fish",
	},
}

if _G.FishDoubleClick then _G.FishDoubleClick.running = false end
task.wait(0.15)
_G.FishDoubleClick = { running = true }

local player = game:GetService("Players").LocalPlayer

local FAV_RGB = { 200, 86, 107 }
local TOLERANCE = 4
local PASSES = 2
local START_DELAY = 3
local SCROLL_TICKS = -2
local SCROLL_SETTLE_DELAY = 0.22
local SCROLL_UP_TICKS = 10
local SCROLL_UP_STEPS = 24
local MAX_EMPTY_SCROLLS = 12
local MAX_RETRIES = 2
local MAX_ROUNDS = 250
local YOURS_PATH = "HudShop.Holder.Sheet.SellSide.Yours"

local function log(msg)
	if LOGS then print(msg) end
end

local function logColor(msg)
	if LOGS and COLOR_LOGS then print(msg) end
end

local NAME_SET = {}
for _, n in ipairs(CONFIG.Names) do NAME_SET[n] = true end

local function safe(fn, ...)
	local ok, res = pcall(fn, ...)
	if ok then return res end
end

local function prop(inst, name)
	return safe(function() return inst[name] end)
end

local function findYours()
	local cur = player:FindFirstChild("PlayerGui")
	for part in string.gmatch(YOURS_PATH, "[^%.]+") do
		if not cur then return nil end
		cur = cur:FindFirstChild(part)
	end
	return cur
end

local function getClipBox(yours)
	local cur = yours
	for _ = 1, 6 do
		if not cur then break end
		if prop(cur, "ClassName") == "ScrollingFrame" or prop(cur, "ClipsDescendants") == true then
			return cur
		end
		cur = prop(cur, "Parent")
	end
	return yours
end

local function isShown(inst)
	local cur = inst
	for _ = 1, 40 do
		if not cur then return true end
		if prop(cur, "ClassName") == "ScreenGui" then
			return prop(cur, "Enabled") ~= false
		end
		if prop(cur, "Visible") == false then
			return false
		end
		cur = prop(cur, "Parent")
	end
	return true
end

local function isVisibleInBox(gui, box)
	local p, s = prop(gui, "AbsolutePosition"), prop(gui, "AbsoluteSize")
	local bp, bs = prop(box, "AbsolutePosition"), prop(box, "AbsoluteSize")
	if not (p and s and bp and bs) then return true end
	local cx, cy = p.X + s.X * 0.5, p.Y + s.Y * 0.5
	return cx >= bp.X + 4 and cx <= bp.X + bs.X - 4 and cy >= bp.Y + 4 and cy <= bp.Y + bs.Y - 4
end

local function toRGB255(col)
	if not col then return nil end
	local t = typeof and typeof(col) or type(col)
	if t == "Color3" or t == "userdata" then
		local r, g, b = safe(function() return col.R, col.G, col.B end)
		if r and g and b then
			local scale = (r <= 1 and g <= 1 and b <= 1) and 255 or 1
			return math.round(r * scale), math.round(g * scale), math.round(b * scale)
		end
	elseif t == "table" then
		local r = col.R or col.r or col[1]
		local g = col.G or col.g or col[2]
		local b = col.B or col.b or col[3]
		if type(r) == "number" and type(g) == "number" and type(b) == "number" then
			local scale = (r <= 1 and g <= 1 and b <= 1) and 255 or 1
			return math.round(r * scale), math.round(g * scale), math.round(b * scale)
		end
	end
	return nil
end

local function isFavRGB(r, g, b)
	if not r then return false end
	return math.abs(r - FAV_RGB[1]) <= TOLERANCE
		and math.abs(g - FAV_RGB[2]) <= TOLERANCE
		and math.abs(b - FAV_RGB[3]) <= TOLERANCE
end

-- Returns: isFav (bool), labelStatus (string: "FAV" | "NON-FAV" | "NO-COLOR")
local function inspectColor(face, nameLbl)
	local r, g, b = toRGB255(nameLbl and prop(nameLbl, "TextColor3"))
	local src = "FishName"

	if not r and face then
		for _, d in ipairs(safe(function() return face:GetDescendants() end) or {}) do
			r, g, b = toRGB255(prop(d, "TextColor3"))
			if r then
				src = tostring(prop(d, "Name") or "Desc")
				break
			end
		end
	end

	if not r then
		local heart = face and face:FindFirstChild("Heart")
		if heart and prop(heart, "Visible") ~= false then
			r, g, b = toRGB255(prop(heart, "ImageColor3") or prop(heart, "BackgroundColor3"))
			if r then src = "Heart" end
		end
	end

	if not r then
		return false, "NO-COLOR (nil)"
	end

	local fav = isFavRGB(r, g, b)
	return fav, string.format("%s [%s RGB(%d,%d,%d)]", fav and "FAV" or "NON-FAV", src, r, g, b)
end

local function getCM(face)
	local lbl = face and face:FindFirstChild("Length")
	local txt = lbl and prop(lbl, "Text")
	if type(txt) ~= "string" then return nil end
	local num = string.match(txt, "([%d%.]+)%s*[cC][mM]") or string.match(txt, "([%d%.]+)")
	return num and tonumber(num) or nil
end

local function matchCM(cm)
	if not CONFIG.CM.Enabled then return true end
	if not cm then return false end
	local r, v = CONFIG.CM.Rule, CONFIG.CM.Value
	if r == "Under" then return cm < v end
	if r == "UnderOrEqual" then return cm <= v end
	if r == "Over" then return cm > v end
	if r == "OverOrEqual" then return cm >= v end
	return false
end

local function matchName(name)
	if CONFIG.NameMode == "Ignore" then return NAME_SET[name] ~= true end
	if CONFIG.NameMode == "Only" then return NAME_SET[name] == true end
	return CONFIG.NameMode == "None"
end

local function shouldClick(face, nameLbl, name)
	local cm = getCM(face)
	local isFav, colorInfo = inspectColor(face, nameLbl)
	local okName = matchName(name)
	local okCM = matchCM(cm)

	if CONFIG.IgnoreFavorites and isFav then
		logColor(string.format("Skip '%s' (%.1f cm) -> %s", name, cm or 0, colorInfo))
		return false
	end

	if not okName or not okCM then
		logColor(string.format("Skip '%s' (%.1f cm) -> %s | nameOk=%s cmOk=%s", name, cm or 0, colorInfo, tostring(okName), tostring(okCM)))
		return false
	end

	logColor(string.format("Target '%s' (%.1f cm) -> %s", name, cm or 0, colorInfo))
	return true
end

local function getButton(target)
	local cls = prop(target, "ClassName")
	if cls == "TextButton" or cls == "ImageButton" then return target end
	for _, d in ipairs(safe(function() return target:GetDescendants() end) or {}) do
		local dCls = prop(d, "ClassName")
		if dCls == "TextButton" or dCls == "ImageButton" then return d end
	end
	return target
end

local function clickOnce()
	if type(mouse1click) == "function" then
		pcall(mouse1click)
	else
		mouse1press()
		task.wait(0.03)
		mouse1release()
	end
end

local function doubleClick(face, name, cm)
	local btn = getButton(face)
	local p, s = prop(btn, "AbsolutePosition"), prop(btn, "AbsoluteSize")
	if not (p and s and s.X > 0 and s.Y > 0) then return false end
	if not isrbxactive() then
		_G.FishDoubleClick.running = false
		log("Roblox window not focused, stopping.")
		return false
	end

	local x, y = p.X + s.X * 0.5, p.Y + s.Y * 0.5
	log(string.format("Double-clicking '%s' (%.1f cm) at (%.0f, %.0f)", name, cm or 0, x, y))

	pcall(mousemoveabs, x, y)
	task.wait(0.01)
	pcall(mousemoveabs, x + 1, y)
	task.wait(0.02)

	clickOnce()
	task.wait(0.02)
	clickOnce()
	return true
end

local function scanCurrentPosition(retries)
	local totalInPos = 0
	while _G.FishDoubleClick.running do
		local yours = findYours()
		if not yours then return totalInPos, false end
		local box = getClipBox(yours)
		local passClicks = 0

		for _, item in ipairs(safe(function() return yours:GetChildren() end) or {}) do
			if not _G.FishDoubleClick.running then break end
			local face = item:FindFirstChild("Face")
			local nameLbl = face and face:FindFirstChild("FishName")
			if not (face and nameLbl and isShown(item) and isShown(face) and isVisibleInBox(face, box)) then
				continue
			end

			local id = tostring(prop(item, "Name") or "")
			if (retries[id] or 0) >= MAX_RETRIES then continue end

			local raw = tostring(prop(nameLbl, "Text") or "")
			local clean = string.match(raw, "^%s*(.-)%s*$")
			if clean ~= "" and shouldClick(face, nameLbl, clean) then
				if doubleClick(face, clean, getCM(face)) then
					retries[id] = (retries[id] or 0) + 1
					passClicks += 1
					totalInPos += 1
					task.wait(0.04)
				elseif not _G.FishDoubleClick.running then
					return totalInPos, false
				end
			end
		end

		if passClicks == 0 then
			return totalInPos, true
		end
		task.wait(0.12)
	end
	return totalInPos, false
end

local function scrollStepDown(box)
	if type(mousescroll) ~= "function" or not isrbxactive() then return false end
	local bp, bs = prop(box, "AbsolutePosition"), prop(box, "AbsoluteSize")
	if not (bp and bs) then return false end
	pcall(mousemoveabs, bp.X + bs.X * 0.5, bp.Y + bs.Y * 0.5)
	task.wait(0.04)
	pcall(mousescroll, SCROLL_TICKS)
	task.wait(SCROLL_SETTLE_DELAY)
	return true
end

local function scrollToTop(box)
	if type(mousescroll) ~= "function" or not isrbxactive() then return end
	local bp, bs = prop(box, "AbsolutePosition"), prop(box, "AbsoluteSize")
	if not (bp and bs) then return end
	log("Scrolling back to top...")
	pcall(mousemoveabs, bp.X + bs.X * 0.5, bp.Y + bs.Y * 0.5)
	task.wait(0.05)
	for _ = 1, SCROLL_UP_STEPS do
		if not _G.FishDoubleClick.running or not isrbxactive() then break end
		pcall(mousescroll, SCROLL_UP_TICKS)
		task.wait(0.04)
	end
	task.wait(0.3)
end

local function runPass(passIndex)
	log(string.format("--- Pass #%d started ---", passIndex))
	local clicks, rounds, emptyScrolls = 0, 0, 0
	local retries = {}

	while _G.FishDoubleClick.running and rounds < MAX_ROUNDS do
		rounds += 1
		local yours = findYours()
		if not yours then
			log("Target container not found: " .. YOURS_PATH)
			break
		end

		local posClicks, okScan = scanCurrentPosition(retries)
		if not okScan then break end
		clicks += posClicks

		if posClicks > 0 then
			emptyScrolls = 0
		else
			if emptyScrolls >= MAX_EMPTY_SCROLLS then
				log(string.format("Pass #%d finished.", passIndex))
				break
			end
			local freshYours = findYours()
			if not freshYours then break end
			local box = getClipBox(freshYours)
			if scrollStepDown(box) then
				emptyScrolls += 1
				log(string.format("Step scroll (%d) -> scanning", SCROLL_TICKS))
			else
				break
			end
		end
	end

	return clicks, rounds
end

log(string.format(
	"Starting in %ds | Passes: %d | Names: %s | CM: %s %s | SkipFav: %s",
	START_DELAY, PASSES, CONFIG.NameMode,
	CONFIG.CM.Enabled and CONFIG.CM.Rule or "OFF", tostring(CONFIG.CM.Value),
	tostring(CONFIG.IgnoreFavorites)
))
task.wait(START_DELAY)

local ok, err = pcall(function()
	local totalClicks, totalRounds = 0, 0

	for p = 1, PASSES do
		if not _G.FishDoubleClick.running then break end
		local c, r = runPass(p)
		totalClicks += c
		totalRounds += r
		if p < PASSES and _G.FishDoubleClick.running then
			local yours = findYours()
			if yours then scrollToTop(getClipBox(yours)) end
		end
	end

	task.wait(0.2)
	local yours = findYours()
	local remFavs, remTargets = 0, 0
	if yours then
		local box = getClipBox(yours)
		for _, item in ipairs(safe(function() return yours:GetChildren() end) or {}) do
			local face = item:FindFirstChild("Face")
			local nameLbl = face and face:FindFirstChild("FishName")
			if face and nameLbl and isShown(item) and isShown(face) and isVisibleInBox(face, box) then
				local clean = string.match(tostring(prop(nameLbl, "Text") or ""), "^%s*(.-)%s*$")
				local fav = inspectColor(face, nameLbl)
				if fav then
					remFavs += 1
				elseif clean ~= "" and shouldClick(face, nameLbl, clean) then
					remTargets += 1
				end
			end
		end
	end

	log(string.format(
		"Done (passes: %d, rounds: %d) | Double-clicks: %d | Visible favs: %d | Remaining targets: %d",
		PASSES, totalRounds, totalClicks, remFavs, remTargets
	))
end)

if not ok then
	log("Error: " .. tostring(err))
end
