--!nocheck
-- Roblox-Attrappe für Tests ohne Roblox Studio (läuft mit Lune: https://lune-org.github.io)
-- Baut eine kleine Roblox-Welt nach: Instanzen mit Eigenschaften, Attributen, Tags und Events,
-- die wichtigsten Dienste (Players, CollectionService, DataStore, TweenService ...), Terrain mit
-- Voxeln, Raycasts und eine Uhr, die virtuell vorwärts läuft (eine Minute Spielzeit dauert so
-- nur ein paar Sekunden).
-- Was nicht nachgebaut ist, merkt sich die Attrappe in M.stubs (Methode gibt dann nil zurück).
-- Falsche Eigenschaftsnamen und falsche Typen geben wie in Roblox einen Fehler.

local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local M = {}

local Vector3, Vector2, CFrame, Color3 = roblox.Vector3, roblox.Vector2, roblox.CFrame, roblox.Color3
local UDim2, UDim, Enum = roblox.UDim2, roblox.UDim, roblox.Enum

local API = serde.decode("json", fs.readFile("tests/roblox_api.json"))
local KLASSEN = API.classes
local ERSTELLBAR = {}
for _, n in API.creatable do
	ERSTELLBAR[n] = true
end
ERSTELLBAR.Folder = true

----------------------------------------------------------------------
-- Protokoll
----------------------------------------------------------------------
M.fehler = {} -- { {wo, text} }
M.warnungen = {} -- { text }
M.ausgabe = {} -- alles, was die Skripte mit print ausgeben
M.stubs = {} -- ["Klasse:Methode"] = Anzahl
M.laut = false

local function fehlerMelden(wo, text)
	table.insert(M.fehler, { wo = wo, text = text })
	if M.laut then
		print("\27[31m[FEHLER] " .. wo .. ": " .. text .. "\27[0m")
	end
end
M.fehlerMelden = fehlerMelden

local warnGesehen = {}
local function warnung(text)
	if warnGesehen[text] then
		return
	end
	warnGesehen[text] = true
	table.insert(M.warnungen, text)
	if M.laut then
		print("\27[33m[WARN] " .. text .. "\27[0m")
	end
end
M.warnung = warnung

----------------------------------------------------------------------
-- Uhr und Ablaufplan (task.wait, task.spawn ...)
----------------------------------------------------------------------
local jetzt = 0
local ZEIT_BASIS = 1765000000 -- Unix-Zeit beim Start (für os.time, GetServerTimeNow)
M.zeitVersatz = 0 -- zum Vorspulen der echten Zeit (Offline-Tests, tägliche Belohnung)
local plan = {} -- { {t, nr, thread, args} }, sortiert
local planNr = 0
local kontext = setmetatable({}, { __mode = "k" }) -- thread -> { seite, name }
local abgebrochen = setmetatable({}, { __mode = "k" })
M.standardKontext = { seite = "server", name = "Test" }

function M.jetzt()
	return jetzt
end

local function aktuellerKontext()
	local co = coroutine.running()
	return kontext[co] or M.standardKontext
end
M.aktuellerKontext = aktuellerKontext

local function einplanen(t, co, ...)
	planNr += 1
	local eintrag = { t = t, nr = planNr, co = co, args = table.pack(...) }
	-- binär einsortieren
	local lo, hi = 1, #plan
	while lo <= hi do
		local mid = (lo + hi) // 2
		local e = plan[mid]
		if e.t < t or (e.t == t and e.nr < planNr) then
			lo = mid + 1
		else
			hi = mid - 1
		end
	end
	table.insert(plan, lo, eintrag)
end

local function fortsetzen(co, ...)
	if abgebrochen[co] or coroutine.status(co) ~= "suspended" then
		return
	end
	local t0 = os.clock()
	local ok, err = coroutine.resume(co, ...)
	if M.profil then
		local n = (kontext[co] or M.standardKontext).name
		M.profil[n] = (M.profil[n] or 0) + os.clock() - t0
	end
	if not ok then
		local ktx = kontext[co] or M.standardKontext
		fehlerMelden(ktx.name, tostring(err) .. "\n" .. debug.traceback(co))
	end
end

local function neuerThread(f, ktx)
	local co = coroutine.create(f)
	kontext[co] = ktx or aktuellerKontext()
	return co
end
M.neuerThread = neuerThread

-- Funktion sofort in eigenem Thread starten (wie task.spawn)
local function starten(ktx, f, ...)
	local co = if type(f) == "thread" then f else neuerThread(f, ktx)
	fortsetzen(co, ...)
	return co
end
M.starten = starten

local function warten(sek)
	local co = coroutine.running()
	if not kontext[co] then
		error("task.wait außerhalb eines Spiel-Threads", 2)
	end
	local start = jetzt
	einplanen(jetzt + math.max(sek or 0, 1 / 60), co)
	coroutine.yield()
	return jetzt - start
end
M.warten = warten

local task = {}
function task.wait(sek)
	return warten(sek)
end
function task.spawn(f, ...)
	return starten(nil, f, ...)
end
function task.defer(f, ...)
	local co = if type(f) == "thread" then f else neuerThread(f)
	einplanen(jetzt, co, ...)
	return co
end
function task.delay(sek, f, ...)
	local co = if type(f) == "thread" then f else neuerThread(f)
	einplanen(jetzt + (sek or 0), co, ...)
	return co
end
function task.cancel(co)
	abgebrochen[co] = true
end
function task.synchronize() end
function task.desynchronize() end
M.task = task

-- Signale, die jeden Frame feuern (RunService)
local frameSignale = {}
M.FRAME = 1 / 10 -- so lang ist ein Frame in der Attrappe (echte Spiele: 1/60)

-- Die Welt "sek" Sekunden weiterlaufen lassen
function M.laufen(sek)
	local ende = jetzt + sek
	local naechsterFrame = jetzt + M.FRAME
	while true do
		local e = plan[1]
		local tNaechst = if e then e.t else math.huge
		if naechsterFrame <= tNaechst and naechsterFrame <= ende then
			jetzt = naechsterFrame
			naechsterFrame += M.FRAME
			for _, s in frameSignale do
				s.signal:Fire(table.unpack(s.args()))
			end
		elseif e and e.t <= ende then
			table.remove(plan, 1)
			jetzt = math.max(jetzt, e.t)
			fortsetzen(e.co, table.unpack(e.args, 1, e.args.n))
		else
			break
		end
	end
	jetzt = ende
end

----------------------------------------------------------------------
-- Signale (RBXScriptSignal)
----------------------------------------------------------------------
local Signal = {}
Signal.__index = Signal
local Verbindung = {}
Verbindung.__index = Verbindung
local SIGNAL_TYP = setmetatable({}, { __mode = "k" })

function Signal.neu(name)
	local s = setmetatable({ _name = name or "Signal", _verb = {}, _warter = {} }, Signal)
	SIGNAL_TYP[s] = "RBXScriptSignal"
	return s
end
M.Signal = Signal

function Signal:Connect(f)
	if type(f) ~= "function" then
		error("Attempt to connect failed: Passed value is not a function", 2)
	end
	local v = setmetatable({ Connected = true, _f = f, _ktx = aktuellerKontext(), _s = self }, Verbindung)
	SIGNAL_TYP[v] = "RBXScriptConnection"
	table.insert(self._verb, v)
	return v
end
Signal.connect = Signal.Connect
function Signal:ConnectParallel(f)
	return self:Connect(f)
end
function Signal:Once(f)
	local v
	v = self:Connect(function(...)
		v:Disconnect()
		f(...)
	end)
	return v
end
function Signal:Wait()
	local co = coroutine.running()
	table.insert(self._warter, co)
	return coroutine.yield()
end
function Signal:Fire(...)
	local liste = table.clone(self._verb)
	for _, v in liste do
		if v.Connected then
			starten(v._ktx, v._f, ...)
		end
	end
	local warter = self._warter
	self._warter = {}
	for _, co in warter do
		fortsetzen(co, ...)
	end
end
function Signal:_alleTrennen()
	for _, v in self._verb do
		v.Connected = false
	end
	self._verb = {}
end
function Verbindung:Disconnect()
	self.Connected = false
	local i = table.find(self._s._verb, self)
	if i then
		table.remove(self._s._verb, i)
	end
end
Verbindung.disconnect = Verbindung.Disconnect

----------------------------------------------------------------------
-- Eigene Datentypen, die Lune nicht hat
----------------------------------------------------------------------
local EIGENE_TYPEN = setmetatable({}, { __mode = "k" })

local RandomMT = {}
RandomMT.__index = RandomMT
local Random = {}
function Random.new(seed)
	seed = math.floor(seed or (os.clock() * 1e6)) % 2147483647
	if seed <= 0 then
		seed += 2147483646
	end
	local r = setmetatable({ _s = seed }, RandomMT)
	EIGENE_TYPEN[r] = "Random"
	return r
end
function RandomMT:_next()
	self._s = (self._s * 48271) % 2147483647
	return self._s / 2147483647
end
function RandomMT:NextNumber(a, b)
	a = a or 0
	b = b or 1
	return a + (b - a) * self:_next()
end
function RandomMT:NextInteger(a, b)
	if type(a) ~= "number" or type(b) ~= "number" then
		error("invalid argument to NextInteger", 2)
	end
	if b < a then
		error("invalid argument #2 to 'NextInteger' (interval is empty)", 2)
	end
	return math.floor(a + (b - a + 1) * self:_next())
end
function RandomMT:NextUnitVector()
	local v = Vector3.new(self:NextNumber(-1, 1), self:NextNumber(-1, 1), self:NextNumber(-1, 1))
	return if v.Magnitude > 0 then v.Unit else Vector3.new(1, 0, 0)
end
function RandomMT:Shuffle(t)
	for i = #t, 2, -1 do
		local j = self:NextInteger(1, i)
		t[i], t[j] = t[j], t[i]
	end
end
function RandomMT:Clone()
	local r = Random.new(1)
	r._s = self._s
	return r
end
M.Random = Random

local TweenInfo = {}
function TweenInfo.new(zeit, stil, richtung, wiederholen, zurueck, verzoegerung)
	local t = {
		Time = zeit or 1,
		EasingStyle = stil or Enum.EasingStyle.Quad,
		EasingDirection = richtung or Enum.EasingDirection.Out,
		RepeatCount = wiederholen or 0,
		Reverses = zurueck or false,
		DelayTime = verzoegerung or 0,
	}
	EIGENE_TYPEN[t] = "TweenInfo"
	return table.freeze(t)
end

local function paramsNeu(typ)
	return function()
		local p = {
			FilterDescendantsInstances = {},
			FilterType = Enum.RaycastFilterType.Exclude,
			IgnoreWater = false,
			CollisionGroup = "Default",
			RespectCanCollide = false,
			MaxParts = 0,
			BruteForceAllSlow = false,
		}
		function p.AddToFilter(self, x)
			if type(x) == "table" and not M.istInstanz(x) then
				for _, i in x do
					table.insert(self.FilterDescendantsInstances, i)
				end
			else
				table.insert(self.FilterDescendantsInstances, x)
			end
		end
		EIGENE_TYPEN[p] = typ
		return p
	end
end
local RaycastParams = { new = paramsNeu("RaycastParams") }
local OverlapParams = { new = paramsNeu("OverlapParams") }

----------------------------------------------------------------------
-- Instanzen
----------------------------------------------------------------------
local S = {} -- [instanz] = innerer Zustand
local teileGeneration = 0 -- zählt jede Änderung am Baum (für den Teile-Cache)
local InstMT = {}
local impl = {} -- [Klasse][Methode] = function(self, ...)
local eigenschaftGet = {} -- [Klasse][Eigenschaft] = function(self, zustand) -> Wert
local eigenschaftSet = {} -- [Klasse][Eigenschaft] = function(self, zustand, wert)

function M.istInstanz(x)
	return type(x) == "table" and S[x] ~= nil
end
local istInstanz = M.istInstanz

local function kette(klasse)
	local k = {}
	local n = klasse
	while n do
		table.insert(k, n)
		local c = KLASSEN[n]
		n = c and c.s
	end
	return k
end
local KETTEN = {}
local function ketteVon(klasse)
	local k = KETTEN[klasse]
	if not k then
		k = kette(klasse)
		KETTEN[klasse] = k
	end
	return k
end

local function memberArt(klasse, name)
	for _, n in ketteVon(klasse) do
		local c = KLASSEN[n]
		local a = c and c.m[name]
		if a then
			return a, n
		end
	end
	return nil
end

local function istA(klasse, name)
	if name == "Instance" then
		return true
	end
	for _, n in ketteVon(klasse) do
		if n == name then
			return true
		end
	end
	return false
end

local function vollerName(inst)
	local teile = {}
	local i = inst
	while i and S[i] and S[i].Klasse ~= "DataModel" do
		table.insert(teile, 1, S[i].Name)
		i = S[i].Parent
	end
	return table.concat(teile, ".")
end
M.vollerName = vollerName

-- Standardwerte für Eigenschaften
local STANDARD = {
	BasePart = {
		Size = Vector3.new(4, 1, 2),
		Anchored = false,
		CanCollide = true,
		CanTouch = true,
		CanQuery = true,
		CastShadow = true,
		Color = Color3.fromRGB(163, 162, 165),
		Material = Enum.Material.Plastic,
		Transparency = 0,
		Reflectance = 0,
		CollisionGroup = "Default",
		Massless = false,
	},
	Humanoid = { WalkSpeed = 16, JumpPower = 50, JumpHeight = 7.2, Health = 100, MaxHealth = 100, UseJumpPower = true, HipHeight = 2, AutoRotate = true },
	GuiObject = { Visible = true, BackgroundTransparency = 0, Size = UDim2.new(), Position = UDim2.new(), AnchorPoint = Vector2.zero, ZIndex = 1, AbsoluteSize = Vector2.new(200, 50), AbsolutePosition = Vector2.zero, Active = false, BackgroundColor3 = Color3.fromRGB(163, 162, 165), TextTransparency = 0, ImageTransparency = 0, TextScaled = false, TextSize = 14, TextColor3 = Color3.new(0, 0, 0) },
	LayerCollector = { Enabled = true, ResetOnSpawn = true, AbsoluteSize = Vector2.new(1280, 720) },
	BillboardGui = { Enabled = true },
	SurfaceGui = { Enabled = true },
	Light = { Enabled = true, Brightness = 1, Range = 8, Color = Color3.new(1, 1, 1) },
	ParticleEmitter = { Enabled = true, Rate = 20 },
	Beam = { Enabled = true },
	Trail = { Enabled = true },
	Fire = { Enabled = true },
	Smoke = { Enabled = true },
	Sound = { Volume = 0.5, PlaybackSpeed = 1, TimeLength = 2, IsLoaded = true, Playing = false, Looped = false, RollOffMaxDistance = 10000 },
	Camera = { ViewportSize = Vector2.new(1280, 720), FieldOfView = 70, CFrame = CFrame.new(0, 60, 60) },
	UIListLayout = { AbsoluteContentSize = Vector2.new(200, 400) },
	UIGridLayout = { AbsoluteContentSize = Vector2.new(200, 400) },
	ScrollingFrame = { AbsoluteCanvasSize = Vector2.new(200, 400), CanvasSize = UDim2.new(0, 0, 2, 0) },
	ProximityPrompt = { Enabled = true, MaxActivationDistance = 10, HoldDuration = 0, KeyboardKeyCode = Enum.KeyCode.E, RequiresLineOfSight = true },
	ClickDetector = { MaxActivationDistance = 32 },
	Player = { UserId = 1, DisplayName = "Tester", AccountAge = 100 },
	Lighting = { ClockTime = 14, Brightness = 2 },
	Workspace = { Gravity = 196.2 },
	Atmosphere = { Density = 0.3 },
	Model = { LevelOfDetail = Enum.ModelLevelOfDetail.Automatic },
	Seat = { Disabled = false },
	VehicleSeat = { Disabled = false, MaxSpeed = 25, Torque = 10, TurnSpeed = 1 },
	TextLabel = { Text = "Label" },
	TextButton = { Text = "Button", AutoButtonColor = true },
	TextBox = { Text = "", ClearTextOnFocus = true },
}

local enumCache = {}
local function enumStandard(typ)
	local name = typ:sub(5)
	if enumCache[name] == nil then
		local ok, e = pcall(function()
			return Enum[name]:GetEnumItems()[1]
		end)
		enumCache[name] = if ok and e then e else false
	end
	return enumCache[name] or nil
end

local function standardWert(klasse, prop, art)
	for _, n in ketteVon(klasse) do
		local t = STANDARD[n]
		if t and t[prop] ~= nil then
			return t[prop]
		end
	end
	local typ = art:sub(3)
	if typ == "number" then
		return 0
	elseif typ == "boolean" or typ == "bool" then
		return false
	elseif typ == "string" or typ == "ContentId" or typ == "Content" then
		return ""
	elseif typ == "Vector3" then
		return Vector3.zero
	elseif typ == "Vector2" then
		return Vector2.zero
	elseif typ == "CFrame" then
		return CFrame.identity
	elseif typ == "Color3" then
		return Color3.new(0, 0, 0)
	elseif typ == "UDim2" then
		return UDim2.new()
	elseif typ == "UDim" then
		return UDim.new()
	elseif typ:sub(1, 4) == "Enum" then
		return enumStandard(typ)
	end
	return nil
end

local function zustand(inst)
	return S[inst]
end
M.zustand = zustand

local function neuesSignal(z, name)
	local s = z.signale[name]
	if not s then
		s = Signal.neu(name)
		z.signale[name] = s
	end
	return s
end

local function implSuchen(klasse, name)
	for _, n in ketteVon(klasse) do
		local t = impl[n]
		if t and t[name] then
			return t[name]
		end
	end
	return nil
end

local function getterSuchen(tab, klasse, name)
	for _, n in ketteVon(klasse) do
		local t = tab[n]
		if t and t[name] then
			return t[name]
		end
	end
	return nil
end

local CollectionService -- später gesetzt
local imSpiel -- function(inst)

-- Typprüfung beim Setzen einer Eigenschaft
local function pruefen(inst, z, prop, art, wert)
	local typ = art:sub(3)
	if wert == nil then
		return nil
	end
	local tw = typeof(wert)
	if istInstanz(wert) then
		tw = "Instance"
	end
	if typ == "number" or typ == "int" or typ == "float" or typ == "double" or typ == "int64" then
		if tw == "string" and tonumber(wert) then
			return tonumber(wert)
		end
		if tw ~= "number" then
			error(("Unable to assign property %s. number expected, got %s"):format(prop, tw), 3)
		end
		if wert ~= wert then
			warnung(("NaN gesetzt: %s.%s"):format(vollerName(inst), prop))
		end
	elseif typ == "boolean" or typ == "bool" then
		if tw ~= "boolean" then
			error(("Unable to assign property %s. boolean expected, got %s"):format(prop, tw), 3)
		end
	elseif typ == "string" then
		if tw == "number" then
			return tostring(wert)
		end
		if tw ~= "string" then
			error(("Unable to assign property %s. string expected, got %s"):format(prop, tw), 3)
		end
	elseif typ == "Vector3" or typ == "Vector2" or typ == "CFrame" or typ == "Color3" or typ == "UDim2" or typ == "UDim" or typ == "BrickColor" or typ == "NumberSequence" or typ == "ColorSequence" or typ == "NumberRange" then
		if typ == "NumberSequence" and tw == "number" then
			return roblox.NumberSequence.new(wert)
		end
		if typ == "ColorSequence" and tw == "Color3" then
			return roblox.ColorSequence.new(wert)
		end
		if tw ~= typ then
			error(("Unable to assign property %s. %s expected, got %s"):format(prop, typ, tw), 3)
		end
	elseif typ:sub(1, 4) == "Enum" then
		local enumName = typ:sub(5)
		if tw == "string" or tw == "number" then
			local ok, e = pcall(function()
				for _, item in Enum[enumName]:GetEnumItems() do
					if item.Name == wert or item.Value == wert then
						return item
					end
				end
				return nil
			end)
			if ok and e then
				return e
			end
			error(("Unable to assign property %s. Invalid value %s for enum %s"):format(prop, tostring(wert), enumName), 3)
		end
		if tw ~= "EnumItem" then
			error(("Unable to assign property %s. EnumItem expected, got %s"):format(prop, tw), 3)
		end
		local ok, passt = pcall(function()
			return wert.EnumType == Enum[enumName]
		end)
		if ok and passt == false then
			error(("Unable to assign property %s. %s is not a valid member of %s"):format(prop, tostring(wert), enumName), 3)
		end
	elseif KLASSEN[typ] then
		if tw ~= "Instance" then
			error(("Unable to assign property %s. Instance expected, got %s"):format(prop, tw), 3)
		end
	end
	return wert
end

local function eigenschaftGesetzt(inst, z, prop, wert)
	local s = z.propSignale[prop]
	if s then
		s:Fire()
	end
	local ch = z.signale.Changed
	if ch then
		if istA(z.Klasse, "ValueBase") then
			if prop == "Value" then
				ch:Fire(wert)
			end
		else
			ch:Fire(prop)
		end
	end
end

local function setzeRoh(inst, z, prop, wert)
	if z.props[prop] == wert then
		return
	end
	z.props[prop] = wert
	eigenschaftGesetzt(inst, z, prop, wert)
end

InstMT.__index = function(inst, k)
	local z = S[inst]
	if k == "Parent" then
		return z.Parent
	elseif k == "Name" then
		return z.Name
	elseif k == "ClassName" then
		return z.Klasse
	end
	local f = implSuchen(z.Klasse, k)
	if f then
		return f
	end
	local get = getterSuchen(eigenschaftGet, z.Klasse, k)
	if get then
		return get(inst, z)
	end
	local art = memberArt(z.Klasse, k)
	if art then
		if art == "f" then
			local schluessel = z.Klasse .. ":" .. k
			return function(...)
				M.stubs[schluessel] = (M.stubs[schluessel] or 0) + 1
				return nil
			end
		elseif art == "e" then
			return neuesSignal(z, k)
		else
			local w = z.props[k]
			if w == nil and not z.gesetzt[k] then
				w = standardWert(z.Klasse, k, art)
			end
			return w
		end
	end
	if type(k) == "string" then
		for _, kind in z.kinder do
			if S[kind].Name == k then
				return kind
			end
		end
	end
	error(("%s is not a valid member of %s \"%s\""):format(tostring(k), z.Klasse, vollerName(inst)), 2)
end

local function elternSetzen(inst, neu) end -- unten

InstMT.__newindex = function(inst, k, wert)
	local z = S[inst]
	if k == "Parent" then
		if wert ~= nil and not istInstanz(wert) then
			error("Unable to assign property Parent. Instance expected, got " .. typeof(wert), 2)
		end
		elternSetzen(inst, wert)
		return
	elseif k == "Name" then
		wert = if type(wert) == "number" then tostring(wert) else wert
		if type(wert) ~= "string" then
			error("Unable to assign property Name. string expected, got " .. typeof(wert), 2)
		end
		if z.Name ~= wert then
			z.Name = wert
			eigenschaftGesetzt(inst, z, "Name", wert)
		end
		return
	end
	local set = getterSuchen(eigenschaftSet, z.Klasse, k)
	local art = memberArt(z.Klasse, k)
	if not art and not set then
		error(("%s is not a valid member of %s \"%s\""):format(tostring(k), z.Klasse, vollerName(inst)), 2)
	end
	if art == "f" or art == "e" then
		error(("Unable to assign property %s. Property is read only"):format(k), 2)
	end
	if art then
		wert = pruefen(inst, z, k, art, wert)
	end
	if set then
		set(inst, z, wert)
		return
	end
	z.gesetzt[k] = true
	setzeRoh(inst, z, k, wert)
end

InstMT.__tostring = function(inst)
	return S[inst].Name
end

local zaehler = 0
local function erzeugen(klasse)
	zaehler += 1
	local inst = setmetatable({}, InstMT)
	S[inst] = {
		Klasse = klasse,
		Name = klasse,
		Parent = nil,
		kinder = {},
		props = {},
		gesetzt = {},
		attribute = {},
		tags = {},
		signale = {},
		propSignale = {},
		attrSignale = {},
		nr = zaehler,
	}
	return inst
end
M.erzeugen = erzeugen

local Instance = {}
function Instance.new(klasse, eltern)
	if type(klasse) ~= "string" then
		error("invalid argument #1 to 'new' (string expected)", 2)
	end
	if not KLASSEN[klasse] or not ERSTELLBAR[klasse] then
		error("Unable to create an Instance of type \"" .. klasse .. "\"", 2)
	end
	local inst = erzeugen(klasse)
	local nachher = impl[klasse] and impl[klasse].__neu
	if nachher then
		nachher(inst, S[inst])
	end
	if eltern then
		inst.Parent = eltern
	end
	return inst
end
function Instance.fromExisting(x)
	return x:Clone()
end
M.Instance = Instance

local function nachfahren(inst, liste)
	for _, k in S[inst].kinder do
		table.insert(liste, k)
		nachfahren(k, liste)
	end
	return liste
end

local function istNachfahre(inst, vorfahr)
	local p = S[inst].Parent
	while p do
		if p == vorfahr then
			return true
		end
		p = S[p].Parent
	end
	return false
end

local DataModel -- game

imSpiel = function(inst)
	return inst == DataModel or istNachfahre(inst, DataModel)
end
M.imSpiel = function(inst)
	return imSpiel(inst)
end

local tagSignale = {} -- [tag] = { hinzu, weg }
local tagIndex = {} -- [tag] = { [instanz] = true }
local function tagMerken(inst, tag)
	local t = tagIndex[tag]
	if not t then
		t = {}
		tagIndex[tag] = t
	end
	t[inst] = true
end
local function tagSignal(tag)
	local t = tagSignale[tag]
	if not t then
		t = { hinzu = Signal.neu("InstanceAdded"), weg = Signal.neu("InstanceRemoved") }
		tagSignale[tag] = t
	end
	return t
end

elternSetzen = function(inst, neu)
	local z = S[inst]
	if z.zerstoert then
		error("The Parent property of " .. z.Name .. " is locked, current parent: NULL, new parent " .. (neu and S[neu].Name or "NULL"), 3)
	end
	if neu == z.Parent then
		return
	end
	if neu == inst or (neu and istNachfahre(neu, inst)) then
		error("Attempt to set " .. vollerName(inst) .. " as its own parent", 3)
	end
	local alt = z.Parent
	teileGeneration += 1
	local warImSpiel = imSpiel(inst)
	local alle = nachfahren(inst, { inst })
	if alt then
		local za = S[alt]
		local i = table.find(za.kinder, inst)
		if i then
			table.remove(za.kinder, i)
		end
		local p = alt
		while p do
			local s = S[p].signale.DescendantRemoving
			if s then
				for _, d in alle do
					s:Fire(d)
				end
			end
			p = S[p].Parent
		end
		if za.signale.ChildRemoved then
			za.signale.ChildRemoved:Fire(inst)
		end
	end
	z.Parent = neu
	if neu then
		table.insert(S[neu].kinder, inst)
	end
	eigenschaftGesetzt(inst, z, "Parent", neu)
	for _, d in alle do
		local s = S[d].signale.AncestryChanged
		if s then
			s:Fire(inst, neu)
		end
	end
	if neu then
		local zn = S[neu]
		if zn.signale.ChildAdded then
			zn.signale.ChildAdded:Fire(inst)
		end
		local p = neu
		while p do
			local s = S[p].signale.DescendantAdded
			if s then
				for _, d in alle do
					s:Fire(d)
				end
			end
			p = S[p].Parent
		end
	end
	-- CollectionService: Tags werden "sichtbar", wenn die Instanz ins Spiel kommt
	local istJetzt = imSpiel(inst)
	if istJetzt ~= warImSpiel then
		for _, d in alle do
			for tag in S[d].tags do
				local ts = tagSignale[tag]
				if ts then
					if istJetzt then
						ts.hinzu:Fire(d)
					else
						ts.weg:Fire(d)
					end
				end
			end
		end
	end
end

local function zerstoeren(inst)
	local z = S[inst]
	if z.zerstoert then
		return
	end
	if z.signale.Destroying then
		z.signale.Destroying:Fire()
	end
	for _, k in table.clone(z.kinder) do
		zerstoeren(k)
	end
	if z.Parent then
		elternSetzen(inst, nil)
	end
	z.zerstoert = true
	for _, s in z.signale do
		s:_alleTrennen()
	end
	for _, s in z.propSignale do
		s:_alleTrennen()
	end
	for _, s in z.attrSignale do
		s:_alleTrennen()
	end
end

local ATTR_TYPEN = {
	string = true, boolean = true, number = true, UDim = true, UDim2 = true, BrickColor = true, Color3 = true, Vector2 = true, Vector3 = true, CFrame = true,
	NumberSequence = true, ColorSequence = true, NumberRange = true, Rect = true, Font = true, EnumItem = true,
}

local function kopieren(inst, eltern)
	local z = S[inst]
	if z.props.Archivable == false then
		return nil
	end
	local neu = erzeugen(z.Klasse)
	local zn = S[neu]
	zn.Name = z.Name
	zn.props = table.clone(z.props)
	zn.gesetzt = table.clone(z.gesetzt)
	zn.attribute = table.clone(z.attribute)
	zn.tags = table.clone(z.tags)
	for tag in zn.tags do
		tagMerken(neu, tag)
	end
	if z.extra then
		zn.extra = table.clone(z.extra)
	end
	for _, k in z.kinder do
		local kk = kopieren(k)
		if kk then
			S[kk].Parent = neu
			table.insert(zn.kinder, kk)
		end
	end
	return neu
end

-- AABB eines Teils (Mitte, halbe Größe)
local function teilAABB(teil)
	local z = S[teil]
	local cf = z.props.CFrame or CFrame.identity
	local size = z.props.Size or Vector3.new(4, 1, 2)
	local h = size / 2
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local ex = math.abs(r.X) * h.X + math.abs(u.X) * h.Y + math.abs(l.X) * h.Z
	local ey = math.abs(r.Y) * h.X + math.abs(u.Y) * h.Y + math.abs(l.Y) * h.Z
	local ez = math.abs(r.Z) * h.X + math.abs(u.Z) * h.Y + math.abs(l.Z) * h.Z
	return cf.Position, Vector3.new(ex, ey, ez)
end

local function boundingBox(teile)
	local minV, maxV
	for _, t in teile do
		local p, h = teilAABB(t)
		local a, b = p - h, p + h
		if not minV then
			minV, maxV = a, b
		else
			minV = Vector3.new(math.min(minV.X, a.X), math.min(minV.Y, a.Y), math.min(minV.Z, a.Z))
			maxV = Vector3.new(math.max(maxV.X, b.X), math.max(maxV.Y, b.Y), math.max(maxV.Z, b.Z))
		end
	end
	if not minV then
		return CFrame.identity, Vector3.zero
	end
	return CFrame.new((minV + maxV) / 2), maxV - minV
end

local function teileIn(inst)
	local liste = {}
	if istA(S[inst].Klasse, "BasePart") then
		table.insert(liste, inst)
	end
	for _, d in nachfahren(inst, {}) do
		if istA(S[d].Klasse, "BasePart") then
			table.insert(liste, d)
		end
	end
	return liste
end

----------------------------------------------------------------------
-- Methoden für alle Instanzen
----------------------------------------------------------------------
impl.Object = {
	IsA = function(self, n)
		return istA(S[self].Klasse, n)
	end,
	GetPropertyChangedSignal = function(self, prop)
		local z = S[self]
		if prop ~= "Name" and prop ~= "Parent" and not memberArt(z.Klasse, prop) then
			error(prop .. " is not a valid property name.", 2)
		end
		local s = z.propSignale[prop]
		if not s then
			s = Signal.neu("PropertyChanged")
			z.propSignale[prop] = s
		end
		return s
	end,
}
impl.Instance = {
	FindFirstChild = function(self, name, rekursiv)
		for _, k in S[self].kinder do
			if S[k].Name == name then
				return k
			end
		end
		if rekursiv then
			for _, k in S[self].kinder do
				local f = k:FindFirstChild(name, true)
				if f then
					return f
				end
			end
		end
		return nil
	end,
	FindFirstChildOfClass = function(self, klasse)
		for _, k in S[self].kinder do
			if S[k].Klasse == klasse then
				return k
			end
		end
		return nil
	end,
	FindFirstChildWhichIsA = function(self, klasse, rekursiv)
		for _, k in S[self].kinder do
			if istA(S[k].Klasse, klasse) then
				return k
			end
		end
		if rekursiv then
			for _, k in S[self].kinder do
				local f = k:FindFirstChildWhichIsA(klasse, true)
				if f then
					return f
				end
			end
		end
		return nil
	end,
	FindFirstAncestor = function(self, name)
		local p = S[self].Parent
		while p do
			if S[p].Name == name then
				return p
			end
			p = S[p].Parent
		end
		return nil
	end,
	FindFirstAncestorOfClass = function(self, klasse)
		local p = S[self].Parent
		while p do
			if S[p].Klasse == klasse then
				return p
			end
			p = S[p].Parent
		end
		return nil
	end,
	FindFirstAncestorWhichIsA = function(self, klasse)
		local p = S[self].Parent
		while p do
			if istA(S[p].Klasse, klasse) then
				return p
			end
			p = S[p].Parent
		end
		return nil
	end,
	FindFirstDescendant = function(self, name)
		for _, d in nachfahren(self, {}) do
			if S[d].Name == name then
				return d
			end
		end
		return nil
	end,
	WaitForChild = function(self, name, timeout)
		if type(name) ~= "string" then
			error("Argument 1 missing or nil", 2)
		end
		local k = self:FindFirstChild(name)
		if k then
			return k
		end
		local start = jetzt
		local gewarnt = false
		while true do
			warten(0.1)
			k = self:FindFirstChild(name)
			if k then
				return k
			end
			if timeout and jetzt - start >= timeout then
				return nil
			end
			if not timeout and not gewarnt and jetzt - start >= 5 then
				gewarnt = true
				warnung(("Infinite yield possible on '%s:WaitForChild(\"%s\")' (%s)"):format(vollerName(self), name, aktuellerKontext().name))
			end
		end
	end,
	GetChildren = function(self)
		return table.clone(S[self].kinder)
	end,
	GetDescendants = function(self)
		return nachfahren(self, {})
	end,
	IsDescendantOf = function(self, x)
		return istNachfahre(self, x)
	end,
	IsAncestorOf = function(self, x)
		return istNachfahre(x, self)
	end,
	Destroy = function(self)
		zerstoeren(self)
	end,
	Remove = function(self)
		self.Parent = nil
	end,
	ClearAllChildren = function(self)
		for _, k in table.clone(S[self].kinder) do
			zerstoeren(k)
		end
	end,
	Clone = function(self)
		return kopieren(self)
	end,
	GetFullName = function(self)
		return vollerName(self)
	end,
	GetAttribute = function(self, name)
		return S[self].attribute[name]
	end,
	GetAttributes = function(self)
		return table.clone(S[self].attribute)
	end,
	SetAttribute = function(self, name, wert)
		if type(name) ~= "string" or #name == 0 or #name > 100 or name:find("[^%w_]") or name:sub(1, 3) == "RBX" then
			error("Attribute name '" .. tostring(name) .. "' is invalid", 2)
		end
		if wert ~= nil and not ATTR_TYPEN[typeof(wert)] then
			error(("%s is not a supported attribute type"):format(if istInstanz(wert) then "Instance" else typeof(wert)), 2)
		end
		if wert ~= wert then
			warnung("NaN als Attribut " .. name .. " an " .. vollerName(self))
		end
		local z = S[self]
		if z.attribute[name] == wert then
			return
		end
		z.attribute[name] = wert
		local s = z.attrSignale[name]
		if s then
			s:Fire()
		end
		if z.signale.AttributeChanged then
			z.signale.AttributeChanged:Fire(name)
		end
	end,
	GetAttributeChangedSignal = function(self, name)
		local z = S[self]
		local s = z.attrSignale[name]
		if not s then
			s = Signal.neu("AttributeChanged")
			z.attrSignale[name] = s
		end
		return s
	end,
	AddTag = function(self, tag)
		CollectionService:AddTag(self, tag)
	end,
	RemoveTag = function(self, tag)
		CollectionService:RemoveTag(self, tag)
	end,
	HasTag = function(self, tag)
		return S[self].tags[tag] == true
	end,
	GetTags = function(self)
		local l = {}
		for t in S[self].tags do
			table.insert(l, t)
		end
		return l
	end,
	GetActor = function()
		return nil
	end,
}

----------------------------------------------------------------------
-- Teile, Modelle, Bewegung
----------------------------------------------------------------------
local function cfDrehung(cf)
	return cf - cf.Position
end

eigenschaftGet.BasePart = {
	Position = function(self, z)
		return (z.props.CFrame or CFrame.identity).Position
	end,
	Orientation = function(self, z)
		local x, y, zz = (z.props.CFrame or CFrame.identity):ToOrientation()
		return Vector3.new(math.deg(x), math.deg(y), math.deg(zz))
	end,
	Rotation = function(self, z)
		local x, y, zz = (z.props.CFrame or CFrame.identity):ToEulerAnglesXYZ()
		return Vector3.new(math.deg(x), math.deg(y), math.deg(zz))
	end,
	BrickColor = function(self, z)
		local ok, b = pcall(roblox.BrickColor.new, z.props.Color or Color3.fromRGB(163, 162, 165))
		return if ok then b else roblox.BrickColor.new("Medium stone grey")
	end,
	AssemblyRootPart = function(self)
		return self
	end,
	Mass = function(self, z)
		local s = z.props.Size or Vector3.new(4, 1, 2)
		return s.X * s.Y * s.Z * 0.7
	end,
	AssemblyMass = function(self, z)
		local s = z.props.Size or Vector3.new(4, 1, 2)
		return s.X * s.Y * s.Z * 0.7
	end,
	ExtentsSize = function(self, z)
		return z.props.Size or Vector3.new(4, 1, 2)
	end,
}
eigenschaftSet.BasePart = {
	Position = function(self, z, v)
		self.CFrame = CFrame.new(v) * cfDrehung(z.props.CFrame or CFrame.identity)
		eigenschaftGesetzt(self, z, "Position", v)
	end,
	Orientation = function(self, z, v)
		local p = (z.props.CFrame or CFrame.identity).Position
		self.CFrame = CFrame.new(p) * CFrame.fromOrientation(math.rad(v.X), math.rad(v.Y), math.rad(v.Z))
	end,
	Rotation = function(self, z, v)
		local p = (z.props.CFrame or CFrame.identity).Position
		self.CFrame = CFrame.new(p) * CFrame.fromEulerAnglesXYZ(math.rad(v.X), math.rad(v.Y), math.rad(v.Z))
	end,
	BrickColor = function(self, z, v)
		self.Color = v.Color
	end,
	Size = function(self, z, v)
		v = Vector3.new(math.max(v.X, 0.001), math.max(v.Y, 0.001), math.max(v.Z, 0.001))
		z.gesetzt.Size = true
		setzeRoh(self, z, "Size", v)
	end,
}

local function pivotVon(inst)
	local z = S[inst]
	if istA(z.Klasse, "BasePart") then
		return (z.props.CFrame or CFrame.identity) * (z.props.PivotOffset or CFrame.identity)
	end
	local pp = z.props.PrimaryPart
	if pp and S[pp] and not S[pp].zerstoert then
		return (S[pp].props.CFrame or CFrame.identity) * (S[pp].props.PivotOffset or CFrame.identity)
	end
	if z.props.WorldPivot then
		return z.props.WorldPivot
	end
	local cf = boundingBox(teileIn(inst))
	return cf
end

local function pivotSetzen(inst, ziel)
	local z = S[inst]
	local vorher = pivotVon(inst)
	local delta = ziel * vorher:Inverse()
	for _, t in teileIn(inst) do
		t.CFrame = delta * (S[t].props.CFrame or CFrame.identity)
	end
	if not istA(z.Klasse, "BasePart") and z.props.WorldPivot then
		z.props.WorldPivot = delta * z.props.WorldPivot
	end
end

impl.PVInstance = {
	GetPivot = function(self)
		return pivotVon(self)
	end,
	PivotTo = function(self, cf)
		if typeof(cf) ~= "CFrame" then
			error("Unable to cast " .. typeof(cf) .. " to CoordinateFrame", 2)
		end
		pivotSetzen(self, cf)
	end,
}
impl.Model = {
	GetBoundingBox = function(self)
		return boundingBox(teileIn(self))
	end,
	GetExtentsSize = function(self)
		local _, g = boundingBox(teileIn(self))
		return g
	end,
	SetPrimaryPartCFrame = function(self, cf)
		pivotSetzen(self, cf)
	end,
	GetPrimaryPartCFrame = function(self)
		return pivotVon(self)
	end,
	MoveTo = function(self, pos)
		local p = pivotVon(self)
		pivotSetzen(self, CFrame.new(pos) * cfDrehung(p))
	end,
	TranslateBy = function(self, v)
		pivotSetzen(self, pivotVon(self) + v)
	end,
	ScaleTo = function(self, f)
		S[self].props.Scale = f
	end,
	GetScale = function(self)
		return S[self].props.Scale or 1
	end,
	GetModelCFrame = function(self)
		return pivotVon(self)
	end,
}
eigenschaftSet.Model = {
	WorldPivot = function(self, z, v)
		z.props.WorldPivot = v
		z.gesetzt.WorldPivot = true
	end,
}
eigenschaftGet.Model = {
	WorldPivot = function(self, z)
		return pivotVon(self)
	end,
}
impl.BasePart = {
	GetMass = function(self)
		local s = self.Size
		return s.X * s.Y * s.Z * 0.7
	end,
	SetNetworkOwner = function(self, p)
		if p ~= nil and not (istInstanz(p) and S[p].Klasse == "Player") then
			error("SetNetworkOwner: Player expected", 2)
		end
		if not self.Anchored or true then
			S[self].extra = S[self].extra or {}
			S[self].extra.besitzer = p
		end
	end,
	GetNetworkOwner = function(self)
		return S[self].extra and S[self].extra.besitzer
	end,
	SetNetworkOwnershipAuto = function() end,
	CanSetNetworkOwnership = function()
		return true
	end,
	GetTouchingParts = function()
		return {}
	end,
	GetConnectedParts = function(self)
		return { self }
	end,
	GetJoints = function()
		return {}
	end,
	ApplyImpulse = function() end,
	ApplyAngularImpulse = function() end,
	ApplyImpulseAtPosition = function() end,
	GetVelocityAtPosition = function()
		return Vector3.zero
	end,
	BreakJoints = function() end,
	GetRootPart = function(self)
		return self
	end,
}

----------------------------------------------------------------------
-- Terrain mit Voxeln (4 Studs)
----------------------------------------------------------------------
local VOX = 4
local voxel = {} -- ["x,y,z"] = Material (Air = gelöscht)
local bloecke = {} -- große Füllungen: { min=Vector3 (Zellen), max=..., mat }
local function schl(x, y, z)
	return x .. "," .. y .. "," .. z
end
local function zelleMaterial(x, y, z)
	local m = voxel[schl(x, y, z)]
	if m then
		return m
	end
	for i = #bloecke, 1, -1 do
		local b = bloecke[i]
		if x >= b.ax and x <= b.bx and y >= b.ay and y <= b.by and z >= b.az and z <= b.bz then
			return b.mat
		end
	end
	return Enum.Material.Air
end
M.zelleMaterial = zelleMaterial
local function zelleSetzen(x, y, z, mat)
	voxel[schl(x, y, z)] = mat
end
local function zellBereich(minV, maxV)
	-- Zellen, deren Mitte im Bereich liegt
	local ax, ay, az = math.ceil(minV.X / VOX - 0.5), math.ceil(minV.Y / VOX - 0.5), math.ceil(minV.Z / VOX - 0.5)
	local bx, by, bz = math.floor(maxV.X / VOX - 0.5), math.floor(maxV.Y / VOX - 0.5), math.floor(maxV.Z / VOX - 0.5)
	return ax, ay, az, bx, by, bz
end

local function fuellBlock(cf, groesse, mat)
	local p = cf.Position
	local h = groesse / 2
	local ax, ay, az, bx, by, bz = zellBereich(p - h, p + h)
	local n = (bx - ax + 1) * (by - ay + 1) * (bz - az + 1)
	if n <= 0 then
		return
	end
	if n > 20000 then
		table.insert(bloecke, { ax = ax, ay = ay, az = az, bx = bx, by = by, bz = bz, mat = mat })
		for k in voxel do
			local x, y, z = string.match(k, "(-?%d+),(-?%d+),(-?%d+)")
			x, y, z = tonumber(x), tonumber(y), tonumber(z)
			if x >= ax and x <= bx and y >= ay and y <= by and z >= az and z <= bz then
				voxel[k] = nil
			end
		end
		return
	end
	for x = ax, bx do
		for y = ay, by do
			for z = az, bz do
				zelleSetzen(x, y, z, mat)
			end
		end
	end
end

local function matPruefen(mat)
	if typeof(mat) ~= "EnumItem" or mat.EnumType ~= Enum.Material then
		error("Material expected", 3)
	end
	local verboten = { Plastic = true, SmoothPlastic = true, Neon = true, Wood = true, WoodPlanks = true, Marble = true, Granite = true, Metal = true, CorrodedMetal = true, DiamondPlate = true, Foil = true, Fabric = true, Glass = true, ForceField = true, Brick = false }
	if verboten[mat.Name] then
		error("Invalid terrain material", 3)
	end
end

impl.Terrain = {
	FillBlock = function(self, cf, groesse, mat)
		matPruefen(mat)
		fuellBlock(cf, groesse, mat)
	end,
	FillBall = function(self, mitte, radius, mat)
		matPruefen(mat)
		local r = Vector3.new(radius, radius, radius)
		local ax, ay, az, bx, by, bz = zellBereich(mitte - r, mitte + r)
		for x = ax, bx do
			for y = ay, by do
				for z = az, bz do
					local c = Vector3.new((x + 0.5) * VOX, (y + 0.5) * VOX, (z + 0.5) * VOX)
					if (c - mitte).Magnitude <= radius then
						zelleSetzen(x, y, z, mat)
					end
				end
			end
		end
	end,
	FillRegion = function(self, region, res, mat)
		matPruefen(mat)
		fuellBlock(region.CFrame, region.Size, mat)
	end,
	FillCylinder = function(self, cf, hoehe, radius, mat)
		matPruefen(mat)
		fuellBlock(cf, Vector3.new(radius * 2, hoehe, radius * 2), mat)
	end,
	FillWedge = function(self, cf, groesse, mat)
		matPruefen(mat)
		fuellBlock(cf, groesse, mat)
	end,
	ReadVoxels = function(self, region, res)
		if res ~= 4 then
			error("ReadVoxels: resolution must be 4", 2)
		end
		local p, g = region.CFrame.Position, region.Size
		local minV, maxV = p - g / 2, p + g / 2
		local ax, ay, az = math.floor(minV.X / VOX + 1e-6), math.floor(minV.Y / VOX + 1e-6), math.floor(minV.Z / VOX + 1e-6)
		local bx, by, bz = math.ceil(maxV.X / VOX - 1e-6) - 1, math.ceil(maxV.Y / VOX - 1e-6) - 1, math.ceil(maxV.Z / VOX - 1e-6) - 1
		local mats, occ = {}, {}
		for x = ax, bx do
			local mx, ox = {}, {}
			for y = ay, by do
				local my, oy = {}, {}
				for z = az, bz do
					local m = zelleMaterial(x, y, z)
					table.insert(my, m)
					table.insert(oy, if m == Enum.Material.Air then 0 else 1)
				end
				table.insert(mx, my)
				table.insert(ox, oy)
			end
			table.insert(mats, mx)
			table.insert(occ, ox)
		end
		local groesse = roblox.Vector3int16.new(bx - ax + 1, by - ay + 1, bz - az + 1)
		mats.Size = groesse
		occ.Size = groesse
		return mats, occ
	end,
	WriteVoxels = function(self, region, res, mats, occ)
		local p, g = region.CFrame.Position, region.Size
		local minV = p - g / 2
		local ax, ay, az = math.floor(minV.X / VOX + 1e-6), math.floor(minV.Y / VOX + 1e-6), math.floor(minV.Z / VOX + 1e-6)
		for x = 1, #mats do
			for y = 1, #mats[x] do
				for z = 1, #mats[x][y] do
					local m = mats[x][y][z]
					if occ[x][y][z] <= 0 then
						m = Enum.Material.Air
					end
					zelleSetzen(ax + x - 1, ay + y - 1, az + z - 1, m)
				end
			end
		end
	end,
	Clear = function()
		voxel = {}
		bloecke = {}
	end,
	SetMaterialColor = function(self, mat, farbe)
		S[self].extra = S[self].extra or {}
		S[self].extra[mat.Name] = farbe
	end,
	GetMaterialColor = function(self, mat)
		return (S[self].extra and S[self].extra[mat.Name]) or Color3.new(0.5, 0.5, 0.5)
	end,
	ReplaceMaterial = function() end,
	CellCenterToWorld = function(self, x, y, z)
		return Vector3.new((x + 0.5) * VOX, (y + 0.5) * VOX, (z + 0.5) * VOX)
	end,
	WorldToCellPreferSolid = function(self, p)
		return Vector3.new(math.floor(p.X / VOX), math.floor(p.Y / VOX), math.floor(p.Z / VOX))
	end,
	WorldToCellPreferEmpty = function(self, p)
		return Vector3.new(math.floor(p.X / VOX), math.floor(p.Y / VOX), math.floor(p.Z / VOX))
	end,
}

----------------------------------------------------------------------
-- Raycast und Bereichsabfragen
----------------------------------------------------------------------
local function gefiltert(params)
	if not params then
		return function()
			return true
		end
	end
	local liste = params.FilterDescendantsInstances or {}
	local include = params.FilterType == Enum.RaycastFilterType.Include
	return function(teil)
		local drin = false
		for _, f in liste do
			if f == teil or istNachfahre(teil, f) then
				drin = true
				break
			end
		end
		if include then
			return drin
		end
		return not drin
	end
end

local alleTeileCache, alleTeileZeit = nil, -1
local function alleTeile()
	if alleTeileZeit ~= teileGeneration then
		alleTeileCache = {}
		for _, d in nachfahren(DataModel.Workspace, {}) do
			if istA(S[d].Klasse, "BasePart") and S[d].Klasse ~= "Terrain" then
				table.insert(alleTeileCache, d)
			end
		end
		alleTeileZeit = teileGeneration
	end
	return alleTeileCache
end

local function strahlTeil(start, richtung, teil)
	local z = S[teil]
	local cf = z.props.CFrame or CFrame.identity
	local h = (z.props.Size or Vector3.new(4, 1, 2)) / 2
	local o = cf:PointToObjectSpace(start)
	local d = cf:VectorToObjectSpace(richtung)
	local tmin, tmax = 0, 1
	local normal = nil
	for _, achse in { "X", "Y", "Z" } do
		local oa, da, ha = o[achse], d[achse], h[achse]
		if math.abs(da) < 1e-9 then
			if oa < -ha or oa > ha then
				return nil
			end
		else
			local t1, t2 = (-ha - oa) / da, (ha - oa) / da
			local n1 = -1
			if t1 > t2 then
				t1, t2 = t2, t1
				n1 = 1
			end
			if t1 > tmin then
				tmin = t1
				normal = { achse, n1 }
			end
			tmax = math.min(tmax, t2)
			if tmin > tmax then
				return nil
			end
		end
	end
	local nv = Vector3.new(0, 1, 0)
	if normal then
		local v = { X = 0, Y = 0, Z = 0 }
		v[normal[1]] = normal[2]
		nv = cf:VectorToWorldSpace(Vector3.new(v.X, v.Y, v.Z))
	end
	return tmin, nv
end

-- Raster über alle Teile, damit ein Strahl nicht alle 20 000 Teile prüfen muss.
-- Wird neu gebaut, wenn Teile dazukommen/wegfallen, sonst höchstens jede Sekunde.
local ZELLE = 32
local raster, rasterGen, rasterZeit = nil, -1, -1
local function rasterBauen()
	raster = {}
	for _, t in alleTeile() do
		local p, h = teilAABB(t)
		local ax, az = math.floor((p.X - h.X) / ZELLE), math.floor((p.Z - h.Z) / ZELLE)
		local bx, bz = math.floor((p.X + h.X) / ZELLE), math.floor((p.Z + h.Z) / ZELLE)
		if (bx - ax + 1) * (bz - az + 1) > 20000 then
			bx, bz = ax + 140, az + 140
		end
		for x = ax, bx do
			for z = az, bz do
				local k = x * 100000 + z
				local l = raster[k]
				if not l then
					l = {}
					raster[k] = l
				end
				table.insert(l, t)
			end
		end
	end
	rasterGen, rasterZeit = teileGeneration, jetzt
end
local function kandidaten(lo, hi)
	if rasterGen ~= teileGeneration or jetzt - rasterZeit >= 1 then
		rasterBauen()
	end
	local ax, az = math.floor(lo.X / ZELLE), math.floor(lo.Z / ZELLE)
	local bx, bz = math.floor(hi.X / ZELLE), math.floor(hi.Z / ZELLE)
	local gesehen, liste = {}, {}
	for x = ax, bx do
		for z = az, bz do
			local l = raster[x * 100000 + z]
			if l then
				for _, t in l do
					if not gesehen[t] then
						gesehen[t] = true
						table.insert(liste, t)
					end
				end
			end
		end
	end
	return liste
end

local function raycast(start, richtung, params)
	local passt = gefiltert(params)
	local bestT, bestTeil, bestN = math.huge, nil, nil
	local ende = start + richtung
	local lo = Vector3.new(math.min(start.X, ende.X), math.min(start.Y, ende.Y), math.min(start.Z, ende.Z))
	local hi = Vector3.new(math.max(start.X, ende.X), math.max(start.Y, ende.Y), math.max(start.Z, ende.Z))
	local liste
	if (hi.X - lo.X) * (hi.Z - lo.Z) > 4 * ZELLE * ZELLE * 64 then
		liste = alleTeile()
	else
		liste = kandidaten(lo, hi)
	end
	for _, t in liste do
		local z = S[t]
		if z and not z.zerstoert and z.props.CanQuery ~= false and (not params or not params.RespectCanCollide or z.props.CanCollide ~= false) then
			local p, h = teilAABB(t)
			if p.X + h.X >= lo.X and p.X - h.X <= hi.X and p.Y + h.Y >= lo.Y and p.Y - h.Y <= hi.Y and p.Z + h.Z >= lo.Z and p.Z - h.Z <= hi.Z then
				if passt(t) then
					local tt, n = strahlTeil(start, richtung, t)
					if tt and tt < bestT then
						bestT, bestTeil, bestN = tt, t, n
					end
				end
			end
		end
	end
	-- Terrain: in kleinen Schritten abtasten
	local terrain = DataModel.Workspace.Terrain
	if passt(terrain) then
		local laenge = richtung.Magnitude
		local schritte = math.min(math.ceil(laenge / 1), 2000)
		for i = 0, schritte do
			local t = i / schritte
			if t >= bestT then
				break
			end
			local p = start + richtung * t
			local m = zelleMaterial(math.floor(p.X / VOX), math.floor(p.Y / VOX), math.floor(p.Z / VOX))
			if m ~= Enum.Material.Air and not (params and params.IgnoreWater and m == Enum.Material.Water) then
				bestT, bestTeil, bestN = t, terrain, Vector3.new(0, 1, 0)
				S[terrain].extra = S[terrain].extra or {}
				S[terrain].extra.letztesMaterial = m
				break
			end
		end
	end
	if not bestTeil then
		return nil
	end
	local material = if bestTeil == terrain then S[terrain].extra.letztesMaterial else (S[bestTeil].props.Material or Enum.Material.Plastic)
	local r = {
		Instance = bestTeil,
		Position = start + richtung * bestT,
		Normal = bestN,
		Material = material,
		Distance = laengeVon and 0 or (richtung * bestT).Magnitude,
	}
	EIGENE_TYPEN[r] = "RaycastResult"
	return r
end

impl.WorldRoot = {
	Raycast = function(self, start, richtung, params)
		if typeof(start) ~= "Vector3" or typeof(richtung) ~= "Vector3" then
			error("Raycast: Vector3 expected", 2)
		end
		return raycast(start, richtung, params)
	end,
	GetPartBoundsInBox = function(self, cf, groesse, params)
		local passt = gefiltert(params)
		local p, h = cf.Position, groesse / 2
		local liste = {}
		for _, t in kandidaten(p - h, p + h) do
			local tp, th = teilAABB(t)
			if math.abs(tp.X - p.X) <= th.X + h.X and math.abs(tp.Y - p.Y) <= th.Y + h.Y and math.abs(tp.Z - p.Z) <= th.Z + h.Z and passt(t) then
				table.insert(liste, t)
			end
		end
		return liste
	end,
	GetPartBoundsInRadius = function(self, pos, radius, params)
		local passt = gefiltert(params)
		local liste = {}
		for _, t in alleTeile() do
			local tp, th = teilAABB(t)
			if (tp - pos).Magnitude <= radius + th.Magnitude and passt(t) then
				table.insert(liste, t)
			end
		end
		return liste
	end,
	GetPartsInPart = function()
		return {}
	end,
	Blockcast = function()
		return nil
	end,
	Spherecast = function()
		return nil
	end,
	Shapecast = function()
		return nil
	end,
	FindPartOnRay = function(self, ray, ignore)
		local r = raycast(ray.Origin, ray.Direction, nil)
		if r then
			return r.Instance, r.Position, r.Normal, r.Material
		end
		return nil, ray.Origin + ray.Direction
	end,
	BulkMoveTo = function(self, teile, cframes)
		for i, t in teile do
			t.CFrame = cframes[i]
		end
	end,
	ArePartsTouchingOthers = function()
		return false
	end,
}
impl.Workspace = {
	GetServerTimeNow = function()
		return ZEIT_BASIS + M.zeitVersatz + jetzt
	end,
	GetRealPhysicsFPS = function()
		return 60
	end,
	GetNumAwakeParts = function()
		return 0
	end,
}

----------------------------------------------------------------------
-- Dienste
----------------------------------------------------------------------
local dienste = {}
local function dienst(name)
	local d = dienste[name]
	if d then
		return d
	end
	if not KLASSEN[name] then
		error("'" .. tostring(name) .. "' is not a valid Service name", 3)
	end
	d = erzeugen(name)
	S[d].Name = name
	dienste[name] = d
	S[d].Parent = DataModel
	table.insert(S[DataModel].kinder, d)
	local nachher = impl[name] and impl[name].__neu
	if nachher then
		nachher(d, S[d])
	end
	return d
end
M.dienst = function(name)
	return dienst(name)
end

impl.ServiceProvider = {
	GetService = function(self, name)
		return dienst(name)
	end,
	FindService = function(self, name)
		return dienste[name]
	end,
}
local schliessenFunktionen = {}
impl.DataModel = {
	BindToClose = function(self, f)
		table.insert(schliessenFunktionen, { f = f, ktx = aktuellerKontext() })
	end,
	IsLoaded = function()
		return true
	end,
	GetJobsInfo = function()
		return {}
	end,
}
eigenschaftGet.DataModel = {
	PlaceId = function()
		return 0
	end,
	GameId = function()
		return 0
	end,
	JobId = function()
		return ""
	end,
	Workspace = function()
		return dienst("Workspace")
	end,
}

-- Läuft das gerade auf dem Server oder beim Spieler?
local function seite()
	return aktuellerKontext().seite
end
M.studio = true

impl.RunService = {
	IsStudio = function()
		return M.studio
	end,
	IsServer = function()
		return seite() == "server"
	end,
	IsClient = function()
		return seite() == "client"
	end,
	IsRunning = function()
		return true
	end,
	IsRunMode = function()
		return false
	end,
	IsEdit = function()
		return false
	end,
	BindToRenderStep = function(self, name, prio, f)
		if seite() ~= "client" then
			error("BindToRenderStep can only be called from a LocalScript", 2)
		end
		S[self].extra = S[self].extra or {}
		S[self].extra[name] = self.RenderStepped:Connect(f)
	end,
	UnbindFromRenderStep = function(self, name)
		local e = S[self].extra
		if e and e[name] then
			e[name]:Disconnect()
			e[name] = nil
		end
	end,
	__neu = function(self, z)
		local function frame(name, args)
			table.insert(frameSignale, { signal = neuesSignal(z, name), args = args })
		end
		frame("Heartbeat", function()
			return { M.FRAME }
		end)
		frame("Stepped", function()
			return { jetzt, M.FRAME }
		end)
		frame("PreSimulation", function()
			return { M.FRAME }
		end)
		frame("PostSimulation", function()
			return { M.FRAME }
		end)
		frame("RenderStepped", function()
			return { M.FRAME }
		end)
		frame("PreRender", function()
			return { M.FRAME }
		end)
	end,
}

-- RenderStepped darf nur beim Spieler benutzt werden: das prüft Connect nicht, aber
-- auf dem Server gibt es in Roblox dafür einen Fehler. Wir merken es uns als Warnung.

impl.CollectionService = {
	AddTag = function(self, inst, tag)
		local z = S[inst]
		if z.tags[tag] then
			return
		end
		z.tags[tag] = true
		tagMerken(inst, tag)
		if imSpiel(inst) then
			tagSignal(tag).hinzu:Fire(inst)
		end
	end,
	RemoveTag = function(self, inst, tag)
		local z = S[inst]
		if not z.tags[tag] then
			return
		end
		z.tags[tag] = nil
		if tagIndex[tag] then
			tagIndex[tag][inst] = nil
		end
		if imSpiel(inst) then
			tagSignal(tag).weg:Fire(inst)
		end
	end,
	HasTag = function(self, inst, tag)
		return S[inst].tags[tag] == true
	end,
	GetTags = function(self, inst)
		return inst:GetTags()
	end,
	GetTagged = function(self, tag)
		local l = {}
		for d in tagIndex[tag] or {} do
			local z = S[d]
			if z and not z.zerstoert and imSpiel(d) then
				table.insert(l, d)
			end
		end
		table.sort(l, function(a, b)
			return S[a].nr < S[b].nr
		end)
		return l
	end,
	GetInstanceAddedSignal = function(self, tag)
		return tagSignal(tag).hinzu
	end,
	GetInstanceRemovedSignal = function(self, tag)
		return tagSignal(tag).weg
	end,
	GetAllTags = function()
		local l = {}
		for t in tagSignale do
			table.insert(l, t)
		end
		return l
	end,
}

-- TweenService: setzt die Zielwerte nach Ablauf der Zeit (Zwischenwerte werden nicht berechnet)
impl.TweenService = {
	Create = function(self, inst, info, ziele)
		if not istInstanz(inst) then
			error("TweenService:Create: Instance expected", 2)
		end
		if EIGENE_TYPEN[info] ~= "TweenInfo" then
			error("TweenService:Create: TweenInfo expected", 2)
		end
		for k, v in ziele do
			local art = memberArt(S[inst].Klasse, k)
			if not art or art == "f" or art == "e" then
				error(("TweenService:Create property named '%s' cannot be tweened due to type mismatch (property is a 'nil', but given type is '%s')"):format(k, typeof(v)), 2)
			end
			local alt = inst[k]
			if alt ~= nil and typeof(alt) ~= typeof(v) then
				error(("TweenService:Create property named '%s' cannot be tweened due to type mismatch (property is a '%s', but given type is '%s')"):format(k, typeof(alt), typeof(v)), 2)
			end
		end
		local tw = erzeugen("Tween")
		local zt = S[tw]
		zt.props.PlaybackState = Enum.PlaybackState.Begin
		zt.extra = { inst = inst, info = info, ziele = ziele, lauf = 0 }
		return tw
	end,
	GetValue = function(self, alpha)
		return alpha
	end,
}
impl.TweenBase = {
	Play = function(self)
		local z = S[self]
		local e = z.extra
		e.lauf += 1
		local meinLauf = e.lauf
		z.props.PlaybackState = Enum.PlaybackState.Playing
		local dauer = e.info.Time + e.info.DelayTime
		task.delay(dauer, function()
			if e.lauf ~= meinLauf or S[e.inst].zerstoert then
				return
			end
			for k, v in e.ziele do
				e.inst[k] = v
			end
			if e.info.RepeatCount >= 0 then
				z.props.PlaybackState = Enum.PlaybackState.Completed
				neuesSignal(z, "Completed"):Fire(Enum.PlaybackState.Completed)
			end
		end)
	end,
	Cancel = function(self)
		local z = S[self]
		z.extra.lauf += 1
		z.props.PlaybackState = Enum.PlaybackState.Cancelled
		neuesSignal(z, "Completed"):Fire(Enum.PlaybackState.Cancelled)
	end,
	Pause = function(self)
		local z = S[self]
		z.extra.lauf += 1
		z.props.PlaybackState = Enum.PlaybackState.Paused
	end,
}

impl.Debris = {
	AddItem = function(self, inst, zeit)
		task.delay(zeit or 10, function()
			if S[inst] and not S[inst].zerstoert then
				zerstoeren(inst)
			end
		end)
	end,
}

impl.PhysicsService = {
	RegisterCollisionGroup = function() end,
	CollisionGroupSetCollidable = function() end,
	IsCollisionGroupRegistered = function()
		return true
	end,
	CollisionGroupsAreCollidable = function()
		return true
	end,
	GetRegisteredCollisionGroups = function()
		return {}
	end,
}

impl.ContentProvider = {
	PreloadAsync = function(self, liste, rueckruf)
		for _, x in liste do
			if rueckruf then
				rueckruf(if type(x) == "string" then x else (istInstanz(x) and (S[x].props.SoundId or "") or ""), Enum.AssetFetchStatus.Success)
			end
		end
		warten(0.1)
	end,
}

impl.HttpService = {
	JSONEncode = function(self, x)
		return serde.encode("json", x)
	end,
	JSONDecode = function(self, s)
		return serde.decode("json", s)
	end,
	GenerateGUID = function(self, klammern)
		zaehler += 1
		local g = ("%08x-0000-4000-8000-%012x"):format(zaehler, zaehler)
		return if klammern == false then g else "{" .. g .. "}"
	end,
}

impl.TextService = {
	GetTextSize = function(self, text, groesse)
		return Vector2.new(#text * groesse * 0.5, groesse)
	end,
}

impl.StarterGui = {
	SetCoreGuiEnabled = function() end,
	GetCoreGuiEnabled = function()
		return true
	end,
	SetCore = function() end,
	GetCore = function()
		return nil
	end,
}
impl.GuiService = {
	GetGuiInset = function()
		return Vector2.new(0, 58), Vector2.zero
	end,
}

-- Eingaben beim Spieler
local eingabeZustand = { gedrueckt = {} }
impl.UserInputService = {
	GetLastInputType = function()
		return M.eingabeTyp or (if M.handy then Enum.UserInputType.Touch else Enum.UserInputType.Keyboard)
	end,
	IsKeyDown = function(self, k)
		return eingabeZustand.gedrueckt[k] == true
	end,
	IsMouseButtonPressed = function()
		return false
	end,
	GetMouseLocation = function()
		return Vector2.new(640, 360)
	end,
	GetFocusedTextBox = function()
		return nil
	end,
	GetKeysPressed = function()
		return {}
	end,
	GetConnectedGamepads = function()
		return {}
	end,
	GetMouseDelta = function()
		return Vector2.zero
	end,
	GetStringForKeyCode = function(self, k)
		return k.Name
	end,
	GetPlatform = function()
		return Enum.Platform.Windows
	end,
	__neu = function(self, z)
		z.props.TouchEnabled = M.handy == true
		z.props.KeyboardEnabled = not M.handy
		z.props.MouseEnabled = not M.handy
		z.props.GamepadEnabled = false
		z.gesetzt.TouchEnabled = true
		z.gesetzt.GamepadEnabled = true
	end,
}

local aktionen = {} -- [name] = { f, tasten, prio }
impl.ContextActionService = {
	BindAction = function(self, name, f, knopf, ...)
		aktionen[name] = { f = f, tasten = { ... }, ktx = aktuellerKontext() }
	end,
	BindActionAtPriority = function(self, name, f, knopf, prio, ...)
		aktionen[name] = { f = f, tasten = { ... }, ktx = aktuellerKontext(), prio = prio }
	end,
	UnbindAction = function(self, name)
		aktionen[name] = nil
	end,
	UnbindAllActions = function()
		aktionen = {}
	end,
	GetButton = function()
		return nil
	end,
	SetTitle = function() end,
	SetImage = function() end,
	SetPosition = function() end,
	SetDescription = function() end,
	GetAllBoundActionInfo = function()
		return {}
	end,
}
M.aktionen = function()
	return aktionen
end

-- Eine Taste beim Spieler drücken (ContextActionService und UserInputService.InputBegan)
function M.taste(keyCode, dauer)
	local uis = dienst("UserInputService")
	local function eingabe(zustandE)
		local io = {
			KeyCode = keyCode,
			UserInputType = Enum.UserInputType.Keyboard,
			UserInputState = zustandE,
			Position = Vector3.new(640, 360, 0),
			Delta = Vector3.zero,
		}
		EIGENE_TYPEN[io] = "InputObject"
		return io
	end
	local ktx = { seite = "client", name = "Taste " .. keyCode.Name }
	local belegt = {}
	for name, a in aktionen do
		for _, t in a.tasten do
			if t == keyCode then
				table.insert(belegt, { name = name, a = a })
			end
		end
	end
	eingabeZustand.gedrueckt[keyCode] = true
	for _, b in belegt do
		starten(b.a.ktx, b.a.f, b.name, Enum.UserInputState.Begin, eingabe(Enum.UserInputState.Begin))
	end
	starten(ktx, function()
		neuesSignal(S[uis], "InputBegan"):Fire(eingabe(Enum.UserInputState.Begin), false)
	end)
	M.laufen(dauer or 0.2)
	eingabeZustand.gedrueckt[keyCode] = nil
	for _, b in belegt do
		if aktionen[b.name] then
			starten(b.a.ktx, b.a.f, b.name, Enum.UserInputState.End, eingabe(Enum.UserInputState.End))
		end
	end
	starten(ktx, function()
		neuesSignal(S[uis], "InputEnded"):Fire(eingabe(Enum.UserInputState.End), false)
	end)
	return #belegt
end

-- Sound
impl.Sound = {
	Play = function(self)
		local z = S[self]
		z.props.Playing = true
		z.props.TimePosition = 0
		if not z.props.Looped then
			task.delay((z.props.TimeLength or 2) / math.max(z.props.PlaybackSpeed or 1, 0.01), function()
				if S[self] and not z.zerstoert and z.props.Playing then
					z.props.Playing = false
					neuesSignal(z, "Ended"):Fire(z.props.SoundId)
				end
			end)
		end
	end,
	Stop = function(self)
		S[self].props.Playing = false
	end,
	Pause = function(self)
		S[self].props.Playing = false
	end,
	Resume = function(self)
		S[self].props.Playing = true
	end,
}
impl.SoundService = {
	PlayLocalSound = function() end,
	SetListener = function() end,
	GetListener = function()
		return Enum.ListenerType.Camera
	end,
}

-- Partikel und Effekte
impl.ParticleEmitter = {
	Emit = function(self, n)
		if n ~= nil and type(n) ~= "number" then
			error("Emit: number expected", 2)
		end
	end,
	Clear = function() end,
}

-- Animationen
local function spurNeu(anim)
	local spur = erzeugen("AnimationTrack")
	S[spur].props.Animation = anim
	S[spur].props.Length = 1
	return spur
end
impl.Animator = {
	LoadAnimation = function(self, anim)
		return spurNeu(anim)
	end,
	GetPlayingAnimationTracks = function()
		return {}
	end,
}
impl.Humanoid = {
	LoadAnimation = function(self, anim)
		return spurNeu(anim)
	end,
	MoveTo = function(self, ziel)
		local modell = S[self].Parent
		local wurzel = modell and modell:FindFirstChild("HumanoidRootPart")
		task.delay(0.5, function()
			if wurzel and S[wurzel] and not S[wurzel].zerstoert then
				wurzel.CFrame = CFrame.new(ziel + Vector3.new(0, 3, 0))
			end
			neuesSignal(S[self], "MoveToFinished"):Fire(true)
		end)
	end,
	ChangeState = function(self, st)
		S[self].extra = S[self].extra or {}
		S[self].extra.zustand = st
	end,
	GetState = function(self)
		return (S[self].extra and S[self].extra.zustand) or Enum.HumanoidStateType.Running
	end,
	SetStateEnabled = function() end,
	GetStateEnabled = function()
		return true
	end,
	TakeDamage = function(self, n)
		self.Health = math.max(0, self.Health - n)
	end,
	GetAppliedDescription = function()
		return nil
	end,
	UnequipTools = function() end,
	EquipTool = function() end,
	GetPlayingAnimationTracks = function()
		return {}
	end,
	ApplyDescription = function() end,
}
eigenschaftGet.Humanoid = {
	RootPart = function(self, z)
		local m = z.Parent
		return m and m:FindFirstChild("HumanoidRootPart")
	end,
	MoveDirection = function()
		return Vector3.zero
	end,
	FloorMaterial = function()
		return Enum.Material.Grass
	end,
}
impl.AnimationTrack = {
	Play = function(self)
		S[self].props.IsPlaying = true
	end,
	Stop = function(self)
		S[self].props.IsPlaying = false
		neuesSignal(S[self], "Stopped"):Fire()
	end,
	AdjustSpeed = function() end,
	AdjustWeight = function() end,
	GetMarkerReachedSignal = function()
		return Signal.neu("Marker")
	end,
}

-- Sitze
impl.Seat = {
	Sit = function(self, humanoid)
		S[self].props.Occupant = humanoid
		S[humanoid].extra = S[humanoid].extra or {}
		S[humanoid].extra.sitz = self
		eigenschaftGesetzt(self, S[self], "Occupant", humanoid)
	end,
}
impl.VehicleSeat = impl.Seat
eigenschaftGet.Humanoid.SeatPart = function(self, z)
	local sitz = z.extra and z.extra.sitz
	if sitz and S[sitz] and not S[sitz].zerstoert and S[sitz].props.Occupant == self then
		return sitz
	end
	return nil
end
eigenschaftGet.Humanoid.Sit = function(self, z)
	return eigenschaftGet.Humanoid.SeatPart(self, z) ~= nil
end
eigenschaftSet.Humanoid = {
	Sit = function(self, z, v)
		local d = not v and z.extra and z.extra.sitz
		if d and S[d] then
			local zd = S[d]
			if zd.props.Occupant == self then
				zd.props.Occupant = nil
				eigenschaftGesetzt(d, zd, "Occupant", nil)
			end
			z.extra.sitz = nil
		end
	end,
	Jump = function(self, z, v)
		if v then
			self.Sit = false
		end
	end,
}

-- Kamera
impl.Camera = {
	ScreenPointToRay = function(self, x, y, tiefe)
		local cf = self.CFrame
		return roblox.Ray.new(cf.Position, cf.LookVector)
	end,
	ViewportPointToRay = function(self, x, y)
		local cf = self.CFrame
		return roblox.Ray.new(cf.Position, cf.LookVector)
	end,
	WorldToViewportPoint = function(self, p)
		return Vector3.new(640, 360, (p - self.CFrame.Position).Magnitude), true
	end,
	WorldToScreenPoint = function(self, p)
		return Vector3.new(640, 360, (p - self.CFrame.Position).Magnitude), true
	end,
	GetPartsObscuringTarget = function()
		return {}
	end,
	ZoomToExtents = function() end,
}

-- GUI
impl.GuiObject = {
	TweenPosition = function(self, p)
		self.Position = p
		return true
	end,
	TweenSize = function(self, g)
		self.Size = g
		return true
	end,
	TweenSizeAndPosition = function(self, g, p)
		self.Size = g
		self.Position = p
		return true
	end,
}
impl.TextBox = {
	CaptureFocus = function() end,
	ReleaseFocus = function() end,
	IsFocused = function()
		return false
	end,
}
eigenschaftGet.TextLabel = {
	TextBounds = function(self, z)
		return Vector2.new(#(z.props.Text or "") * 7, 14)
	end,
	TextFits = function()
		return true
	end,
}
eigenschaftGet.TextButton = eigenschaftGet.TextLabel
eigenschaftGet.TextBox = eigenschaftGet.TextLabel

-- Remotes
local function kopieDaten(x, tiefe)
	tiefe = tiefe or 0
	if tiefe > 50 then
		error("Daten zu tief verschachtelt", 3)
	end
	local t = type(x)
	if t == "function" or t == "thread" then
		error("Remote: Funktionen können nicht übertragen werden", 3)
	end
	if t == "table" and not istInstanz(x) and not EIGENE_TYPEN[x] then
		local k = {}
		for a, b in x do
			if type(a) ~= "string" and type(a) ~= "number" and not istInstanz(a) then
				error("Remote: ungültiger Tabellen-Schlüssel", 3)
			end
			k[a] = kopieDaten(b, tiefe + 1)
		end
		return k
	end
	return x
end

local function spielerPruefen(p)
	if not (istInstanz(p) and S[p].Klasse == "Player") then
		error("FireClient: player argument must be a Player object", 3)
	end
end

M.lokalerSpieler = nil
M.clientKontext = { seite = "client", name = "Client" }

local function nurServer(name)
	if seite() ~= "server" then
		error(name .. " can only be called from the server", 3)
	end
end
local function nurClient(name)
	if seite() ~= "client" then
		error(name .. " can only be called from the client", 3)
	end
end

impl.RemoteEvent = {
	FireServer = function(self, ...)
		nurClient("FireServer")
		local args = kopieDaten(table.pack(...))
		local sp = M.lokalerSpieler
		task.defer(function()
			neuesSignal(S[self], "OnServerEvent"):Fire(sp, table.unpack(args, 1, args.n))
		end)
	end,
	FireClient = function(self, spieler, ...)
		nurServer("FireClient")
		spielerPruefen(spieler)
		local args = kopieDaten(table.pack(...))
		if spieler == M.lokalerSpieler then
			local co = neuerThread(function()
				neuesSignal(S[self], "OnClientEvent"):Fire(table.unpack(args, 1, args.n))
			end, M.clientKontext)
			einplanen(jetzt, co)
		end
	end,
	FireAllClients = function(self, ...)
		nurServer("FireAllClients")
		if M.lokalerSpieler then
			self:FireClient(M.lokalerSpieler, ...)
		end
	end,
}
impl.UnreliableRemoteEvent = impl.RemoteEvent
impl.RemoteFunction = {
	InvokeServer = function(self, ...)
		nurClient("InvokeServer")
		local z = S[self]
		local args = kopieDaten(table.pack(...))
		local f
		while true do
			f = z.props.OnServerInvoke
			if f then
				break
			end
			warten(0.1)
		end
		local co = coroutine.running()
		local fertig = false
		local ergebnis
		starten({ seite = "server", name = "OnServerInvoke " .. z.Name }, function()
			ergebnis = table.pack(pcall(f, M.lokalerSpieler, table.unpack(args, 1, args.n)))
			fertig = true
			einplanen(jetzt, co)
		end)
		if not fertig then
			coroutine.yield()
		end
		if not ergebnis[1] then
			error(ergebnis[2], 2)
		end
		return table.unpack(kopieDaten(ergebnis), 2, ergebnis.n)
	end,
	InvokeClient = function(self, spieler, ...)
		nurServer("InvokeClient")
		spielerPruefen(spieler)
		local f = S[self].props.OnClientInvoke
		if not f then
			return nil
		end
		return f(...)
	end,
}
impl.BindableEvent = {
	Fire = function(self, ...)
		neuesSignal(S[self], "Event"):Fire(...)
	end,
}
impl.BindableFunction = {
	Invoke = function(self, ...)
		local f = S[self].props.OnInvoke
		if not f then
			error("BindableFunction hat kein OnInvoke", 2)
		end
		return f(...)
	end,
}

-- Spieler
impl.Players = {
	GetPlayers = function(self)
		local l = {}
		for _, k in S[self].kinder do
			if S[k].Klasse == "Player" then
				table.insert(l, k)
			end
		end
		return l
	end,
	GetPlayerFromCharacter = function(self, modell)
		for _, p in self:GetPlayers() do
			if S[p].props.Character == modell then
				return p
			end
		end
		return nil
	end,
	GetPlayerByUserId = function(self, id)
		for _, p in self:GetPlayers() do
			if S[p].props.UserId == id then
				return p
			end
		end
		return nil
	end,
	GetUserThumbnailAsync = function()
		return "rbxasset://textures/ui/GuiImagePlaceholder.png", true
	end,
	GetNameFromUserIdAsync = function()
		return "Tester"
	end,
}
eigenschaftGet.Players = {
	LocalPlayer = function()
		if seite() == "client" then
			return M.lokalerSpieler
		end
		return nil
	end,
	MaxPlayers = function()
		return 1
	end,
}
local maus
impl.Player = {
	GetMouse = function(self)
		nurClient("GetMouse")
		if not maus then
			maus = erzeugen("PlayerMouse")
			local z = S[maus]
			z.props.Hit = CFrame.new(-900, -2, 0)
			z.props.X = 640
			z.props.Y = 360
			z.props.ViewSizeX = 1280
			z.props.ViewSizeY = 720
			z.props.Icon = ""
			z.props.UnitRay = roblox.Ray.new(Vector3.new(-900, 40, 40), Vector3.new(0, -0.7, -0.7).Unit)
			z.props.Origin = CFrame.new(-900, 40, 40)
		end
		return maus
	end,
	Kick = function(self, grund)
		warnung("Spieler gekickt: " .. tostring(grund))
	end,
	LoadCharacter = function(self)
		M.figurBauen(self)
	end,
	DistanceFromCharacter = function(self, p)
		local c = S[self].props.Character
		local w = c and c:FindFirstChild("HumanoidRootPart")
		return if w then (w.Position - p).Magnitude else 0
	end,
	GetNetworkPing = function()
		return 0.05
	end,
	IsInGroup = function()
		return false
	end,
	GetRankInGroup = function()
		return 0
	end,
	GetRoleInGroup = function()
		return "Guest"
	end,
	IsFriendsWith = function()
		return false
	end,
	RequestStreamAroundAsync = function() end,
	GetJoinData = function()
		return {}
	end,
	HasAppearanceLoaded = function()
		return true
	end,
}

-- DataStore (im Speicher, bleibt zwischen zwei "Server-Starts" in einem Test erhalten)
M.datenspeicher = {} -- [name] = { [schlüssel] = json }
-- Störung im Speicher für Tests: function(art, name, schlüssel) -> true = dieser Zugriff schlägt fehl.
-- art = "GetAsync", "SetAsync", "UpdateAsync". Nach dem Test wieder auf nil setzen.
M.speicherStoerung = nil
local function stoeren(self, art, key)
	if M.speicherStoerung and M.speicherStoerung(art, S[self].extra.name, key) then
		error("502: API Services rejected request (Störung im Test)", 3)
	end
end
local function speicherbar(x, pfad)
	local t = type(x)
	if t == "nil" or t == "boolean" or t == "string" then
		return
	end
	if t == "number" then
		if x ~= x or x == math.huge or x == -math.huge then
			error("DataStore: Zahl " .. tostring(x) .. " bei " .. pfad .. " kann nicht gespeichert werden", 4)
		end
		return
	end
	if t == "table" and not istInstanz(x) and not EIGENE_TYPEN[x] and getmetatable(x) == nil then
		local zahlen, texte = 0, 0
		for k, v in x do
			if type(k) == "number" then
				zahlen += 1
			elseif type(k) == "string" then
				texte += 1
			else
				error("DataStore: ungültiger Schlüssel-Typ " .. type(k) .. " bei " .. pfad, 4)
			end
			speicherbar(v, pfad .. "." .. tostring(k))
		end
		if zahlen > 0 and texte > 0 then
			error("DataStore: gemischte Tabelle (Zahlen- und Text-Schlüssel) bei " .. pfad, 4)
		end
		if zahlen > 0 and zahlen ~= #x then
			error("DataStore: Liste mit Lücken bei " .. pfad .. " (wird nicht richtig gespeichert)", 4)
		end
		return
	end
	error("DataStore: " .. (if istInstanz(x) then "Instance" else typeof(x)) .. " bei " .. pfad .. " kann nicht gespeichert werden", 4)
end
impl.DataStoreService = {
	GetDataStore = function(self, name)
		local ds = erzeugen("DataStore")
		S[ds].Name = name
		S[ds].extra = { name = name }
		M.datenspeicher[name] = M.datenspeicher[name] or {}
		return ds
	end,
	GetOrderedDataStore = function(self, name)
		local ds = erzeugen("OrderedDataStore")
		S[ds].Name = name
		S[ds].extra = { name = "ordered_" .. name }
		M.datenspeicher["ordered_" .. name] = M.datenspeicher["ordered_" .. name] or {}
		return ds
	end,
	GetRequestBudgetForRequestType = function()
		return 100
	end,
}
impl.GlobalDataStore = {
	GetAsync = function(self, key)
		warten(0.05)
		stoeren(self, "GetAsync", key)
		local s = M.datenspeicher[S[self].extra.name][key]
		if s == nil then
			return nil
		end
		return serde.decode("json", s)
	end,
	SetAsync = function(self, key, wert)
		speicherbar(wert, "Wert")
		local s = serde.encode("json", wert)
		if #s > 4000000 then
			error("DataStore: Wert zu groß", 2)
		end
		warten(0.05)
		stoeren(self, "SetAsync", key)
		M.datenspeicher[S[self].extra.name][key] = s
		return "v1"
	end,
	UpdateAsync = function(self, key, f)
		warten(0.05)
		stoeren(self, "UpdateAsync", key)
		local alt = M.datenspeicher[S[self].extra.name][key]
		local neu = f(if alt then serde.decode("json", alt) else nil)
		if neu ~= nil then
			speicherbar(neu, "Wert")
			M.datenspeicher[S[self].extra.name][key] = serde.encode("json", neu)
		end
		return neu
	end,
	RemoveAsync = function(self, key)
		M.datenspeicher[S[self].extra.name][key] = nil
	end,
	IncrementAsync = function(self, key, n)
		local alt = self:GetAsync(key) or 0
		self:SetAsync(key, alt + (n or 1))
		return alt + (n or 1)
	end,
}

-- Sortierte Liste: GetSortedAsync gibt eine Seite mit { key, value } zurück (nur ganze Zahlen)
impl.OrderedDataStore = {
	GetSortedAsync = function(self, aufsteigend, seitenGroesse)
		warten(0.05)
		local alle = {}
		for key, s in M.datenspeicher[S[self].extra.name] do
			local wert = serde.decode("json", s)
			if type(wert) ~= "number" or wert ~= math.floor(wert) then
				error("OrderedDataStore: nur ganze Zahlen erlaubt (" .. tostring(key) .. ")", 2)
			end
			table.insert(alle, { key = key, value = wert })
		end
		table.sort(alle, function(a, b)
			if aufsteigend then
				return a.value < b.value
			end
			return a.value > b.value
		end)
		local seite = {}
		for i = 1, math.min(seitenGroesse or 50, #alle) do
			seite[i] = alle[i]
		end
		local pages = erzeugen("DataStorePages")
		S[pages].extra = { seite = seite }
		S[pages].props.IsFinished = true
		return pages
	end,
}
impl.DataStorePages = {
	GetCurrentPage = function(self)
		return S[self].extra.seite
	end,
	AdvanceToNextPageAsync = function() end,
}

impl.MarketplaceService = {
	UserOwnsGamePassAsync = function()
		return false
	end,
	PromptGamePassPurchase = function() end,
	PromptProductPurchase = function() end,
	GetProductInfo = function()
		return { Name = "Test", PriceInRobux = 0 }
	end,
}
impl.BadgeService = {
	AwardBadge = function()
		return true
	end,
	UserHasBadgeAsync = function()
		return false
	end,
}
impl.Lighting = {
	GetMinutesAfterMidnight = function(self)
		return (self.ClockTime or 14) * 60
	end,
	SetMinutesAfterMidnight = function(self, m)
		self.ClockTime = m / 60
	end,
	GetSunDirection = function()
		return Vector3.new(0, 1, 0)
	end,
	GetMoonDirection = function()
		return Vector3.new(0, -1, 0)
	end,
}
eigenschaftSet.Lighting = {
	TimeOfDay = function(self, z, v)
		local h, m = string.match(v, "^(%d+):(%d+)")
		z.props.ClockTime = (tonumber(h) or 0) + (tonumber(m) or 0) / 60
	end,
}
eigenschaftGet.Lighting = {
	TimeOfDay = function(self, z)
		local c = z.props.ClockTime or 14
		return ("%02d:%02d:00"):format(math.floor(c), math.floor((c % 1) * 60))
	end,
}

-- Ein paar Klassen bekommen beim Erstellen ihre Kinder
impl.Workspace.__neu = function(self, z)
	local terrain = erzeugen("Terrain")
	S[terrain].Name = "Terrain"
	S[terrain].Parent = self
	table.insert(z.kinder, terrain)
	z.props.Terrain = terrain
	local kamera = erzeugen("Camera")
	S[kamera].Name = "Camera"
	S[kamera].Parent = self
	table.insert(z.kinder, kamera)
	z.props.CurrentCamera = kamera
end
impl.Tool = impl.Tool or {}
impl.Tool.Activate = function() end
impl.Tool.Deactivate = function() end

----------------------------------------------------------------------
-- Welt neu aufbauen (für einen zweiten "Server-Start")
----------------------------------------------------------------------
function M.weltNeu()
	S = {}
	dienste = {}
	plan = {}
	frameSignale = {}
	tagSignale = {}
	tagIndex = {}
	aktionen = {}
	voxel = {}
	bloecke = {}
	schliessenFunktionen = {}
	maus = nil
	jetzt = 0
	M.lokalerSpieler = nil
	alleTeileZeit = -1
	KETTEN = {}
	DataModel = erzeugen("DataModel")
	S[DataModel].Name = "Game"
	CollectionService = dienst("CollectionService")
	for _, n in { "Workspace", "Players", "ReplicatedStorage", "ServerScriptService", "ServerStorage", "StarterPlayer", "StarterGui", "Lighting", "RunService", "SoundService", "StarterPack", "Teams", "Chat", "TextChatService" } do
		dienst(n)
	end
	local sp = dienste.StarterPlayer
	for _, n in { "StarterPlayerScripts", "StarterCharacterScripts" } do
		local i = erzeugen(n)
		S[i].Name = n
		elternSetzen(i, sp)
	end
	return DataModel
end

function M.spiel()
	return DataModel
end

-- Spielfigur bauen (wie Roblox beim Spawnen)
function M.figurBauen(spieler, ort)
	local zs = S[spieler]
	local alt = zs.props.Character
	if alt and S[alt] and not S[alt].zerstoert then
		zerstoeren(alt)
	end
	local modell = Instance.new("Model")
	modell.Name = zs.Name
	local wurzel = Instance.new("Part")
	wurzel.Name = "HumanoidRootPart"
	wurzel.Size = Vector3.new(2, 2, 1)
	wurzel.Transparency = 1
	wurzel.CFrame = CFrame.new(ort or M.spawnOrt or Vector3.new(0, 5, 0))
	wurzel.Parent = modell
	local kopf = Instance.new("Part")
	kopf.Name = "Head"
	kopf.Size = Vector3.new(2, 1, 1)
	kopf.CFrame = wurzel.CFrame * CFrame.new(0, 1.5, 0)
	kopf.Parent = modell
	local torso = Instance.new("Part")
	torso.Name = "UpperTorso"
	torso.Size = Vector3.new(2, 2, 1)
	torso.CFrame = wurzel.CFrame
	torso.Parent = modell
	for _, n in { "RightHand", "LeftHand", "RightUpperArm", "LeftUpperArm", "RightLowerArm", "LeftLowerArm", "LowerTorso", "RightFoot", "LeftFoot" } do
		local t = Instance.new("MeshPart")
		t.Name = n
		t.Size = Vector3.new(1, 1, 1)
		t.CFrame = wurzel.CFrame
		t.Parent = modell
	end
	local att = Instance.new("Attachment")
	att.Name = "RightGripAttachment"
	att.Parent = modell.RightHand
	local mot = Instance.new("Motor6D")
	mot.Name = "RightShoulder"
	mot.Parent = modell.RightUpperArm
	local hum = Instance.new("Humanoid")
	hum.Parent = modell
	local animator = Instance.new("Animator")
	animator.Parent = hum
	modell.PrimaryPart = wurzel
	modell.Parent = dienste.Workspace
	zs.gesetzt.Character = true
	setzeRoh(spieler, zs, "Character", modell)
	neuesSignal(zs, "CharacterAdded"):Fire(modell)
	return modell
end

function M.spielerHinzu(name, userId)
	local p = erzeugen("Player")
	local z = S[p]
	z.Name = name
	z.props.UserId = userId
	z.props.DisplayName = name
	for _, n in { "PlayerGui", "Backpack", "PlayerScripts" } do
		local i = erzeugen(n)
		S[i].Name = n
		S[i].Parent = p
		table.insert(z.kinder, i)
	end
	M.lokalerSpieler = p
	elternSetzen(p, dienste.Players)
	neuesSignal(S[dienste.Players], "PlayerAdded"):Fire(p)
	return p
end

function M.spielerWeg(p)
	neuesSignal(S[dienste.Players], "PlayerRemoving"):Fire(p)
	M.laufen(0.5)
	local c = S[p].props.Character
	if c and not S[c].zerstoert then
		zerstoeren(c)
	end
	elternSetzen(p, nil)
	M.lokalerSpieler = nil
end

function M.herunterfahren(sek)
	for _, s in schliessenFunktionen do
		starten(s.ktx, s.f)
	end
	M.laufen(sek or 5)
end

----------------------------------------------------------------------
-- Skripte laden (wie Rojo: Ordner -> Folder, X.luau -> ModuleScript ...)
----------------------------------------------------------------------
local function skriptInstanz(klasse, name, pfad)
	local i = erzeugen(klasse)
	S[i].Name = name
	S[i].extra = { pfad = pfad, quelle = fs.readFile(pfad) }
	return i
end

local function ordnerLaden(pfad, name)
	local eintraege = fs.readDir(pfad)
	table.sort(eintraege)
	local wurzel
	for _, e in eintraege do
		if e == "init.server.luau" then
			wurzel = skriptInstanz("Script", name, pfad .. "/" .. e)
		elseif e == "init.client.luau" then
			wurzel = skriptInstanz("LocalScript", name, pfad .. "/" .. e)
		elseif e == "init.luau" then
			wurzel = skriptInstanz("ModuleScript", name, pfad .. "/" .. e)
		end
	end
	if not wurzel then
		wurzel = erzeugen("Folder")
		S[wurzel].Name = name
	end
	for _, e in eintraege do
		local voll = pfad .. "/" .. e
		local kind
		if fs.isDir(voll) then
			kind = ordnerLaden(voll, e)
		elseif e:match("^init%.") then
			kind = nil
		elseif e:match("%.server%.luau$") then
			kind = skriptInstanz("Script", e:gsub("%.server%.luau$", ""), voll)
		elseif e:match("%.client%.luau$") then
			kind = skriptInstanz("LocalScript", e:gsub("%.client%.luau$", ""), voll)
		elseif e:match("%.luau$") then
			kind = skriptInstanz("ModuleScript", e:gsub("%.luau$", ""), voll)
		end
		if kind then
			S[kind].Parent = wurzel
			table.insert(S[wurzel].kinder, kind)
		end
	end
	return wurzel
end
M.ordnerLaden = ordnerLaden

function M.einhaengen(inst, eltern)
	elternSetzen(inst, eltern)
end

-- Globale Werte für Skripte
local function typVon(x)
	if istInstanz(x) then
		return "Instance"
	end
	local e = SIGNAL_TYP[x] or EIGENE_TYPEN[x]
	if e then
		return e
	end
	return typeof(x)
end
M.typeof = typVon

local virtuellOs = setmetatable({
	clock = function()
		return jetzt
	end,
	time = function(t)
		if t then
			return os.time(t)
		end
		return ZEIT_BASIS + M.zeitVersatz + math.floor(jetzt)
	end,
	date = function(f, t)
		return os.date(f, t or (ZEIT_BASIS + M.zeitVersatz + math.floor(jetzt)))
	end,
}, { __index = os })

local GLOBALE = {
	game = nil,
	workspace = nil,
	Instance = Instance,
	Vector3 = Vector3,
	Vector2 = Vector2,
	Vector3int16 = roblox.Vector3int16,
	Vector2int16 = roblox.Vector2int16,
	CFrame = CFrame,
	Color3 = Color3,
	ColorSequence = roblox.ColorSequence,
	ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
	NumberSequence = roblox.NumberSequence,
	NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
	NumberRange = roblox.NumberRange,
	UDim = UDim,
	UDim2 = UDim2,
	Rect = roblox.Rect,
	Ray = roblox.Ray,
	Region3 = roblox.Region3,
	Region3int16 = roblox.Region3int16,
	BrickColor = roblox.BrickColor,
	PhysicalProperties = roblox.PhysicalProperties,
	Font = roblox.Font,
	Faces = roblox.Faces,
	Axes = roblox.Axes,
	Enum = Enum,
	Random = Random,
	TweenInfo = TweenInfo,
	RaycastParams = RaycastParams,
	OverlapParams = OverlapParams,
	DateTime = {
		now = function()
			return { UnixTimestamp = ZEIT_BASIS + M.zeitVersatz + math.floor(jetzt), UnixTimestampMillis = (ZEIT_BASIS + M.zeitVersatz + jetzt) * 1000 }
		end,
	},
	task = task,
	wait = function(s)
		local d = warten(s or 0.03)
		return d, jetzt
	end,
	delay = task.delay,
	spawn = task.defer,
	tick = function()
		return ZEIT_BASIS + M.zeitVersatz + jetzt
	end,
	time = function()
		return jetzt
	end,
	elapsedTime = function()
		return jetzt
	end,
	typeof = typVon,
	os = virtuellOs,
	settings = function()
		return setmetatable({}, { __index = function()
			return {}
		end })
	end,
	UserSettings = function()
		return { GetService = function()
			return {}
		end }
	end,
}
-- Standard-Luau-Bibliothek
for _, n in {
	"math", "string", "table", "coroutine", "utf8", "bit32", "buffer", "debug", "vector",
	"pairs", "ipairs", "next", "select", "type", "tostring", "tonumber", "pcall", "xpcall", "error", "assert",
	"setmetatable", "getmetatable", "rawget", "rawset", "rawequal", "rawlen", "unpack", "newproxy", "gcinfo",
} do
	GLOBALE[n] = (getfenv and getfenv(0)[n]) or _G[n]
end
GLOBALE.unpack = table.unpack

local modulCache = {} -- [seite][modul] = Ergebnis
local modulLaedt = {}

local function umgebung(inst, ktx)
	local env = {}
	env.script = inst
	env.game = DataModel
	env.workspace = dienste.Workspace
	env.Workspace = dienste.Workspace
	env.print = function(...)
		local teile = table.pack(...)
		for i = 1, teile.n do
			teile[i] = tostring(teile[i])
		end
		local text = table.concat(teile, " ", 1, teile.n)
		table.insert(M.ausgabe, "[" .. S[inst].Name .. "] " .. text)
		if M.laut then
			print("  " .. text)
		end
	end
	env.warn = function(...)
		local teile = table.pack(...)
		for i = 1, teile.n do
			teile[i] = tostring(teile[i])
		end
		warnung("warn() in " .. S[inst].Name .. ": " .. table.concat(teile, " ", 1, teile.n))
	end
	env.require = function(m)
		if not istInstanz(m) or S[m].Klasse ~= "ModuleScript" then
			error("Attempted to call require with invalid argument(s).", 2)
		end
		local s = aktuellerKontext().seite
		modulCache[s] = modulCache[s] or {}
		local c = modulCache[s][m]
		if c then
			return c.wert
		end
		local key = s .. tostring(S[m].nr)
		if modulLaedt[key] then
			error("Requested module was required recursively: " .. S[m].extra.pfad, 2)
		end
		modulLaedt[key] = true
		local f = luau.load(S[m].extra.quelle, { debugName = S[m].extra.pfad, environment = umgebung(m, ktx) })
		local erg = table.pack(pcall(f))
		modulLaedt[key] = nil
		if not erg[1] then
			error("Requested module experienced an error while loading: " .. S[m].extra.pfad .. ": " .. tostring(erg[2]), 2)
		end
		if erg.n ~= 2 then
			error("Module code did not return exactly one value: " .. S[m].extra.pfad, 2)
		end
		modulCache[s][m] = { wert = erg[2] }
		return erg[2]
	end
	for k, v in GLOBALE do
		if env[k] == nil then
			env[k] = v
		end
	end
	return env
end

function M.modulCacheLeeren()
	modulCache = {}
	modulLaedt = {}
end

-- Ein Skript starten (Script auf dem Server, LocalScript beim Spieler)
function M.skriptStarten(inst, seiteName)
	local z = S[inst]
	local ktx = { seite = seiteName, name = z.extra.pfad }
	local ok, f = pcall(luau.load, z.extra.quelle, { debugName = z.extra.pfad, environment = umgebung(inst, ktx) })
	if not ok then
		fehlerMelden(z.extra.pfad, "Syntaxfehler: " .. tostring(f))
		return
	end
	starten(ktx, f)
end

-- Ein Modul direkt aus dem Test heraus laden (z. B. GameConfig)
function M.modul(inst, seiteName)
	local ktx = { seite = seiteName or "server", name = "Test" }
	local env = umgebung(inst, ktx)
	local erg
	local co = neuerThread(function()
		erg = env.require(inst)
	end, ktx)
	fortsetzen(co)
	return erg
end

-- Im Test Code im Spiel-Kontext laufen lassen (damit task.wait geht)
function M.ausfuehren(seiteName, f, ...)
	local erg
	local args = table.pack(...)
	local co = neuerThread(function()
		erg = table.pack(f(table.unpack(args, 1, args.n)))
	end, { seite = seiteName, name = "Test" })
	fortsetzen(co)
	return if erg then table.unpack(erg, 1, erg.n) else nil
end

M.GLOBALE = GLOBALE
M.Enum = Enum
M.Vector3 = Vector3
M.CFrame = CFrame

return M
