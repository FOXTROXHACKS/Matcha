------------------------------ AJUSTES
local BATCH_SIZE          = 15       -- Cuántos IDs enviar por llamada a InvokeServer (cámbialo a tu gusto)
local BATCH_DELAY         = 0.35     -- Pausa entre lotes de venta

local SHOP_CF             = { -138.44, 5.82, 2033.29, -0.86, 0, -0.51, 0, 1, 0, 0.51, 0, -0.86 }
local SHOP_POS            = { -138.55, 5.82, 2033.42 }
local RETURN_TO_POS       = true     -- true: vuelve a donde estabas al terminar
local RESTORE_MOUSE       = true     -- true: devuelve el mouse a su posición guardada
local OPEN_BAG_KEY        = 0x32     -- Tecla #2 para abrir/cerrar mochila (nil si no quieres pulsarla)
local CLOSE_BAG_AFTER     = true     -- true: vuelve a pulsar #2 después de vender para cerrar la mochila
local AFTER_BAG_WAIT      = 0.5      -- Espera tras pulsar #2
local SCROLL_WHEEL_TICKS  = -5       -- Negativo = bajar con mousescroll
local SCROLL_STEP_DELAY   = 0.30     -- Pausa tras cada scroll down
local MAX_EMPTY_SCROLLS   = 4        -- Scrolls seguidos sin IDs nuevos antes de terminar el escaneo
local MAX_SCROLL_ROUNDS   = 60       -- Tope de scrolls por seguridad
local AFTER_TP_WAIT       = 0.7      -- Espera tras hacer TP a la tienda antes de vender
local WAIT_AFTER_SELL     = 2.0      -- Espera en la tienda tras terminar de vender y antes de regresar
local PAUSE_AUTOFISH      = true     -- Pausa y reactiva _G.MeowAutoReel si está activo

-- Filtro opcional por color del corazón favorito ([200, 86, 107])
local SKIP_FAV_COLOR      = true
local FAV_RGB             = { 200, 86, 107 }
local COLOR_TOLERANCE     = 3

local CONFIG = {
	CM = {
		Enabled = true,
		Rule = "Under", -- "Under" | "UnderOrEqual" | "Over" | "OverOrEqual"
		Value = 200,
	},
	NameMode = "Ignore", -- "Ignore" | "Only" | "None"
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
}

------------------------------ UTILIDADES
local player = game:GetService("Players").LocalPlayer
local grid = player.PlayerGui.Hotbar.Window.Bag.Sheet.Grid
local sellRemote = game:GetService("ReplicatedStorage").Shop.Sell

local function safe(f, ...)
	local ok, r = pcall(f, ...)
	if ok then return r end
end
local function prop(i, n) return safe(function() return i[n] end) end

local NAME_SET = {}
for _, n in ipairs(CONFIG.Names) do NAME_SET[n] = true end

local function tapKey(code, name)
	if not code then return false end
	if type(keypress) ~= "function" or type(keyrelease) ~= "function" then
		print("[SELL] keypress/keyrelease no disponibles")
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

local function getHRP()
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

local function hrpPos()
	local hrp = getHRP()
	local p = hrp and prop(hrp, "Position")
	if p and type(p.X) == "number" then return p end
end

local function dist(p, v)
	local dx, dy, dz = p.X - v.X, p.Y - v.Y, p.Z - v.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function teleport(cf, pos, label)
	local hrp = getHRP()
	if not hrp then
		print("[SELL] sin HumanoidRootPart")
		return false
	end
	local attempts = {
		{ "CFrame",   function() hrp.CFrame = cf end },
		{ "Position", function() hrp.Position = pos end },
	}
	for _, a in ipairs(attempts) do
		local ok, err = pcall(a[2])
		if not ok then
			print("[SELL] teleport por " .. a[1] .. " fallo:", err)
		end
		task.wait(0.45)
		local p = hrpPos()
		if p and dist(p, pos) < 6 then
			print(string.format("[SELL] teleport a %s OK (por %s)", label, a[1]))
			return true
		end
	end
	print("[SELL] el teleport a " .. label .. " no se confirmo")
	return false
end

local function getMouse()
	local m = safe(function() return player:GetMouse() end)
	if m then
		local x, y = prop(m, "X"), prop(m, "Y")
		if type(x) == "number" and type(y) == "number" then return x, y end
	end
	local v = safe(function() return game:GetService("UserInputService"):GetMouseLocation() end)
	if v and type(prop(v, "X")) == "number" then return v.X, v.Y end
	return nil, nil
end

local function moveTo(x, y)
	if type(mousemoveabs) == "function" then
		pcall(mousemoveabs, x, y)
	end
end

local function findClipContainer(target)
	local cur = target
	for _ = 1, 6 do
		if not cur then break end
		local cls = prop(cur, "ClassName")
		if cls == "ScrollingFrame" or prop(cur, "ClipsDescendants") == true then
			return cur
		end
		cur = prop(cur, "Parent")
	end
	return target
end

local function scrollDownAtContainer(clipBox)
	if not isrbxactive() then
		print("[SELL] Roblox sin foco, no puedo hacer mousescroll")
		return false
	end
	local cPos = prop(clipBox, "AbsolutePosition")
	local cSize = prop(clipBox, "AbsoluteSize")
	if not (cPos and cSize) then return false end

	local cx = cPos.X + cSize.X / 2
	local cy = cPos.Y + cSize.Y / 2

	moveTo(cx, cy)
	task.wait(0.05)

	if type(mousescroll) == "function" then
		pcall(mousescroll, SCROLL_WHEEL_TICKS)
		return true
	else
		print("[SELL] AVISO: mousescroll no esta disponible.")
		return false
	end
end

local function isFavoriteHeart(face)
	if not SKIP_FAV_COLOR then return false end
	local heart = face and face:FindFirstChild("Heart")
	if not heart then return false end
	if prop(heart, "Visible") == false then return false end

	local col = prop(heart, "ImageColor3") or prop(heart, "BackgroundColor3")
	if not col then return false end

	local r, g, b = col.R * 255, col.G * 255, col.B * 255
	return math.abs(r - FAV_RGB[1]) <= COLOR_TOLERANCE
		and math.abs(g - FAV_RGB[2]) <= COLOR_TOLERANCE
		and math.abs(b - FAV_RGB[3]) <= COLOR_TOLERANCE
end

local function getCM(face)
	local lbl = face and face:FindFirstChild("Length")
	local txt = lbl and prop(lbl, "Text")
	if type(txt) ~= "string" then return nil end
	local num = txt:match("([%d%.]+)%s*[cC][mM]") or txt:match("([%d%.]+)")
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

local function scanGrid(collectedIds, seenAllSet)
	local newCandidates = 0
	for _, item in ipairs(safe(function() return grid:GetChildren() end) or {}) do
		local id = tonumber(tostring(prop(item, "Name") or ""):match("^Fish_(%d+)$"))
		if id and not seenAllSet[id] then
			seenAllSet[id] = true

			local face = item:FindFirstChild("Face")
			local lbl = face and face:FindFirstChild("FishName")
			local name = lbl and tostring(prop(lbl, "Text") or ""):match("^%s*(.-)%s*$") or "?"
			local cm = getCM(face)

			if not isFavoriteHeart(face) and matchName(name) and matchCM(cm) then
				table.insert(collectedIds, id)
				newCandidates += 1
			end
		end
	end
	return newCandidates
end

------------------------------ FLUJO PRINCIPAL
local pausedByUs, prevEnabled = false, nil
local af = _G.MeowAutoReel
if PAUSE_AUTOFISH and af and af.running then
	prevEnabled = af.enabled
	af.enabled = false
	pausedByUs = true
	print("[SELL] autofish pausado")
end

local hrp = getHRP()
local savedCF  = hrp and prop(hrp, "CFrame")
local savedPos = hrpPos()
local mx, my   = getMouse()

if not savedPos then
	print("[SELL] No pude leer mi posicion inicial.")
	if pausedByUs and _G.MeowAutoReel then _G.MeowAutoReel.enabled = prevEnabled end
	return
end
print(string.format("[SELL] Posicion guardada: (%.1f, %.1f, %.1f)", savedPos.X, savedPos.Y, savedPos.Z))
if mx and my then
	print(string.format("[SELL] Mouse guardado: (%.0f, %.0f)", mx, my))
end

-- 1. Abrir mochila con #2 antes de escanear
if OPEN_BAG_KEY then
	print("[SELL] Pulsando #2 para abrir mochila...")
	tapKey(OPEN_BAG_KEY, "2")
	task.wait(AFTER_BAG_WAIT)
end

-- 2. Escanear -> mousescroll -> nuevos IDs -> repetir hasta que ya no salgan IDs nuevos
local clipBox = findClipContainer(grid)
local collectedIds, seenAllSet = {}, {}

scanGrid(collectedIds, seenAllSet)
print(string.format("[SELL] Vista inicial -> Candidatos: %d", #collectedIds))

local emptyScrolls = 0
for round = 1, MAX_SCROLL_ROUNDS do
	if not scrollDownAtContainer(clipBox) then
		break
	end
	task.wait(SCROLL_STEP_DELAY)

	local beforeTotal = 0
	for _ in pairs(seenAllSet) do beforeTotal += 1 end

	scanGrid(collectedIds, seenAllSet)

	local afterTotal = 0
	for _ in pairs(seenAllSet) do afterTotal += 1 end

	if afterTotal > beforeTotal then
		emptyScrolls = 0
		print(string.format("[SELL] Scroll %d -> Nuevos vistos: +%d | Candidatos acumulados: %d",
			round, afterTotal - beforeTotal, #collectedIds))
	else
		emptyScrolls += 1
		if emptyScrolls >= MAX_EMPTY_SCROLLS then
			print(string.format("[SELL] Sin IDs nuevos tras %d scrolls. Total candidatos: %d",
				MAX_EMPTY_SCROLLS, #collectedIds))
			break
		end
	end
end

-- 3. Ir a la tienda, vender en lotes, pulsar #2 para cerrar mochila, esperar 2s y volver
if #collectedIds > 0 then
	local shopCF  = safe(function() return CFrame.new(table.unpack(SHOP_CF)) end)
	local shopPos = safe(function() return Vector3.new(table.unpack(SHOP_POS)) end)

	if teleport(shopCF, shopPos, "la tienda") then
		task.wait(AFTER_TP_WAIT)

		local chunkSize = math.max(1, BATCH_SIZE)
		local totalChunks = math.ceil(#collectedIds / chunkSize)
		print(string.format("[SELL] Vendiendo %d IDs en %d lote(s) de hasta %d...",
			#collectedIds, totalChunks, chunkSize))

		for c = 1, totalChunks do
			local startIdx = (c - 1) * chunkSize + 1
			local endIdx = math.min(#collectedIds, c * chunkSize)
			local chunk = {}
			for i = startIdx, endIdx do
				table.insert(chunk, collectedIds[i])
			end

			local ok, res = pcall(function()
				return sellRemote:InvokeServer(chunk, {})
			end)
			print(string.format("[SELL] Lote %d/%d (%d IDs) -> ok=%s | res=%s",
				c, totalChunks, #chunk, tostring(ok), tostring(res)))

			if c < totalChunks then
				task.wait(BATCH_DELAY)
			end
		end

		if OPEN_BAG_KEY and CLOSE_BAG_AFTER then
			print("[SELL] Pulsando #2 para cerrar mochila...")
			tapKey(OPEN_BAG_KEY, "2")
			task.wait(0.25)
		end

		print(string.format("[SELL] Esperando %.1f s en la tienda antes de regresar...", WAIT_AFTER_SELL))
		task.wait(WAIT_AFTER_SELL)

		if RETURN_TO_POS then
			local backCF = savedCF or safe(function() return CFrame.new(savedPos.X, savedPos.Y, savedPos.Z) end)
			local back = teleport(backCF, savedPos, "el punto de pesca")
			if not back then
				teleport(backCF, savedPos, "el punto de pesca (2do intento)")
			end
		end
	else
		print("[SELL] No se confirmo el TP a la tienda; no se envio la venta.")
	end
else
	print("[SELL] No hubo peces que cumplan los filtros para vender.")
	if OPEN_BAG_KEY and CLOSE_BAG_AFTER then
		print("[SELL] Pulsando #2 para cerrar mochila...")
		tapKey(OPEN_BAG_KEY, "2")
		task.wait(0.25)
	end
end

-- 4. Restaurar mouse y autofish
if RESTORE_MOUSE and mx and my then
	moveTo(mx, my)
	print(string.format("[SELL] Mouse restaurado a (%.0f, %.0f)", mx, my))
end

if pausedByUs and _G.MeowAutoReel and _G.MeowAutoReel.running then
	_G.MeowAutoReel.enabled = prevEnabled
	print("[SELL] autofish reactivado")
end
