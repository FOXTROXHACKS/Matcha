if _G.FishDoubleClick then _G.FishDoubleClick.running = false end
task.wait(0.15)
_G.FishDoubleClick = { running = true }

local player = game:GetService("Players").LocalPlayer

-- ==========================================
-- CONFIG
-- ==========================================
local LOGS = false

local CONFIG = {--not working atm
	IgnoreFavorites = true, -- skip heart color [200, 86, 107]
	NameMode = "Ignore",    -- "Ignore" | "Only" | "None"
	Names = {
		"Papewing Dragon",
		"Tidesaw",
		"Wing Dragon",
		"Bog King",
		"Stragfin Trout",
		"Prism Jaw",
		"AnchorHead",
		"Mammoth Fish",
	},
	CM = {
		Enabled = true,
		Rule = "Under", -- "Under" | "UnderOrEqual" | "Over" | "OverOrEqual"
		Value = 100,
	},
}

local FAV_RGB = { 200, 86, 107 }
local TOLERANCE = 3
local PASSES = 2
local START_DELAY = 3
local SCROLL_TICKS = -6
local SCROLL_UP_TICKS = 20
local SCROLL_UP_STEPS = 14
local MAX_EMPTY_SCROLLS = 5
local MAX_RETRIES = 2
local MAX_ROUNDS = 120
local YOURS_PATH = "HudShop.Holder.Sheet.SellSide.Yours"

local function log(msg)
	if LOGS then print(msg) end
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

local function isFavorite(face)
	local heart = face and face:FindFirstChild("Heart")
	if not heart or prop(heart, "Visible") == false then return false end
	local col = prop(heart, "ImageColor3") or prop(heart, "BackgroundColor3")
	if not col then return false end
	return math.abs(col.R * 255 - FAV_RGB[1]) <= TOLERANCE
		and math.abs(col.G * 255 - FAV_RGB[2]) <= TOLERANCE
		and math.abs(col.B * 255 - FAV_RGB[3]) <= TOLERANCE
end

local function getCM(face)
	local lbl = face and face:FindFirstChild("Length")
	local txt = lbl and prop(lbl, "Text")
	if type(txt) ~= "string" then return nil end
	local num = string.match(txt, "([%d%.]+)%s*[cC][mM]") or string.match(txt, "([%d%.]+)")
	return num and tonumber(num) or nil
end

local function matchCM(face)
	if not CONFIG.CM.Enabled then return true end
	local cm = getCM(face)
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

local function shouldClick(face, name)
	if CONFIG.IgnoreFavorites and isFavorite(face) then return false end
	return matchName(name) and matchCM(face)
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

local function scrollBox(box, ticks)
	if type(mousescroll) ~= "function" or not isrbxactive() then return false end
	local bp, bs = prop(box, "AbsolutePosition"), prop(box, "AbsoluteSize")
	if not (bp and bs) then return false end
	pcall(mousemoveabs, bp.X + bs.X * 0.5, bp.Y + bs.Y * 0.5)
	task.wait(0.05)
	pcall(mousescroll, ticks)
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

		local box = getClipBox(yours)
		local roundClicks = 0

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
			if clean ~= "" and shouldClick(face, clean) then
				if doubleClick(face, clean, getCM(face)) then
					retries[id] = (retries[id] or 0) + 1
					clicks += 1
					roundClicks += 1
					emptyScrolls = 0
					task.wait(0.04)
				elseif not _G.FishDoubleClick.running then
					break
				end
			end
		end

		if not _G.FishDoubleClick.running then break end

		if roundClicks > 0 then
			task.wait(0.15)
		elseif emptyScrolls >= MAX_EMPTY_SCROLLS then
			log(string.format("Pass #%d finished.", passIndex))
			break
		elseif scrollBox(box, SCROLL_TICKS) then
			emptyScrolls += 1
			log(string.format("Scrolled down (%d)", SCROLL_TICKS))
			task.wait(0.35)
		else
			break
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
				if isFavorite(face) then
					remFavs += 1
				elseif clean ~= "" and shouldClick(face, clean) then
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
