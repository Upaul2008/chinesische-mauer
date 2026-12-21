-- Umgebung (Client): macht die Welt lebendig.
--
--   - Fahnen wehen (Tag "WehendeFahne") und Lampions pendeln im Wind (Tag "Pendelt")
--   - am Tag ziehen Vögel ihre Kreise, Kirschblüten segeln durch die Luft
--   - in der Nacht leuchten Glühwürmchen
--   - der Wind wird bei Regen und Gewitter stärker (auch Wolken, Rauch und Gras folgen ihm)
--
-- Alles läuft nur auf deinem Computer und nur in deiner Nähe, damit es nicht ruckelt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local WetterConfig = require(ReplicatedStorage.Shared.WetterConfig)

local spieler = Players.LocalPlayer
local istHandy = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local FAHNEN_WEITE = if istHandy then 110 else 220
local LAMPION_WEITE = if istHandy then 50 else 90
local HOECHSTENS = if istHandy then 14 else 40 -- so viele Fahnen und Lampions bewegen sich gleichzeitig
local BLUETEN = if istHandy then 8 else 22
local VOEGEL = if istHandy then 5 else 12

local ordner = Instance.new("Folder")
ordner.Name = "Umgebung"
ordner.Parent = workspace

local function deko(klasse, groesse, farbe, material)
	local t = Instance.new(klasse)
	t.Size = groesse
	t.Color = farbe
	t.Material = material
	t.Anchored = true
	t.CanCollide = false
	t.CanQuery = false
	t.CanTouch = false
	t.CastShadow = false
	t.Parent = ordner
	return t
end

local function kameraOrt()
	return workspace.CurrentCamera.CFrame.Position
end

local function uhrzeit()
	local start = workspace:GetAttribute("TagStart")
	return if start then WetterConfig.uhrzeit(workspace:GetServerTimeNow(), start) else WetterConfig.Startzeit
end

----------------------------------------------------------------------
-- Fahnen und Lampions merken
----------------------------------------------------------------------

local fahnen = {} -- [Modell] = { Oben, Streifen, Phase }
local lampions = {} -- [Modell] = { Oben, Teile, Versatz, Phase }

local function fahneDazu(m)
	local oben = m:GetAttribute("Oben")
	if typeof(oben) ~= "Vector3" then
		return
	end
	local streifen = {}
	for i = 1, 6 do
		streifen[i] = m:FindFirstChild("Tuch" .. i)
	end
	fahnen[m] = { Oben = oben, Streifen = streifen, Saum = m:FindFirstChild("Saum"), Phase = oben.X * 0.13 + oben.Z * 0.07 }
end

local function lampionDazu(m)
	local oben = m:GetAttribute("Oben")
	if typeof(oben) ~= "Vector3" then
		return
	end
	local teile, versatz = {}, {}
	for _, t in m:GetChildren() do
		if t:IsA("BasePart") then
			table.insert(teile, t)
			table.insert(versatz, CFrame.new(oben):ToObjectSpace(t.CFrame))
		end
	end
	lampions[m] = { Oben = oben, Teile = teile, Versatz = versatz, Phase = oben.X * 0.21 + oben.Z * 0.17 }
end

local function beobachten(tag, dazu, liste)
	for _, m in CollectionService:GetTagged(tag) do
		dazu(m)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(m)
		task.defer(dazu, m) -- erst warten, bis alle Teile da sind
	end)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(m)
		liste[m] = nil
	end)
end
beobachten("WehendeFahne", fahneDazu, fahnen)
beobachten("Pendelt", lampionDazu, lampions)

local naheFahnen, naheLampions = {}, {}
local function naheSuchen(liste, weite)
	local ort = kameraOrt()
	local gefunden = {}
	for _, e in liste do
		local abstand = (e.Oben - ort).Magnitude
		if abstand < weite then
			e.Abstand = abstand
			table.insert(gefunden, e)
		end
	end
	table.sort(gefunden, function(a, b)
		return a.Abstand < b.Abstand
	end)
	for i = #gefunden, HOECHSTENS + 1, -1 do
		gefunden[i] = nil
	end
	return gefunden
end

----------------------------------------------------------------------
-- Vögel: ein Rumpf und zwei Flügel, fliegen in weiten Kreisen
----------------------------------------------------------------------

local voegel = {}
for i = 1, VOEGEL do
	local farbe = if i % 4 == 0 then Color3.fromRGB(240, 240, 235) else Color3.fromRGB(60, 55, 60)
	voegel[i] = {
		Rumpf = deko("Part", Vector3.new(0.45, 0.4, 1.7), farbe, Enum.Material.SmoothPlastic),
		Links = deko("Part", Vector3.new(1.7, 0.08, 0.8), farbe, Enum.Material.SmoothPlastic),
		Rechts = deko("Part", Vector3.new(1.7, 0.08, 0.8), farbe, Enum.Material.SmoothPlastic),
		Radius = 55 + (i % 3) * 22 + i * 1.5,
		Hoehe = 48 + (i % 5) * 5,
		Tempo = 0.16 + (i % 4) * 0.012,
		Start = (i % 2) * math.pi + i * 0.13,
	}
end
local vogelMitte = nil -- wandert langsam mit dem Spieler mit

----------------------------------------------------------------------
-- Kirschblüten: segeln schräg nach unten und tauchen oben wieder auf
----------------------------------------------------------------------

local blueten = {}
for i = 1, BLUETEN do
	local rosa = Color3.fromRGB(255, 190, 205):Lerp(Color3.fromRGB(255, 235, 240), math.random())
	blueten[i] = { Teil = deko("Part", Vector3.new(0.22, 0.03, 0.16), rosa, Enum.Material.SmoothPlastic), Ort = nil, Phase = math.random() * 6.28 }
end

----------------------------------------------------------------------
-- Glühwürmchen: Partikel in einem unsichtbaren Kasten um die Kamera
----------------------------------------------------------------------

local kasten = deko("Part", Vector3.new(70, 9, 70), Color3.new(), Enum.Material.SmoothPlastic)
kasten.Transparency = 1
local wuermchen = Instance.new("ParticleEmitter")
wuermchen.Shape = Enum.ParticleEmitterShape.Box
wuermchen.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
wuermchen.Color = ColorSequence.new(Color3.fromRGB(215, 255, 120))
wuermchen.LightEmission = 1
wuermchen.Brightness = 3
wuermchen.Size = NumberSequence.new(0.22)
wuermchen.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.2, 0.1),
	NumberSequenceKeypoint.new(0.4, 0.8),
	NumberSequenceKeypoint.new(0.65, 0.1),
	NumberSequenceKeypoint.new(1, 1),
})
wuermchen.Lifetime = NumberRange.new(4, 7)
wuermchen.Speed = NumberRange.new(0.4, 1.2)
wuermchen.SpreadAngle = Vector2.new(180, 180)
wuermchen.Rate = 0
wuermchen.Parent = kasten

----------------------------------------------------------------------
-- Zwei Mal pro Sekunde: Was ist in der Nähe? Wie ist das Wetter?
----------------------------------------------------------------------

local draussen = true
local nacht = 0
local regen = 0
local wind = 1 -- 1 = leichte Brise, 2.5 = Sturm
local strahl = RaycastParams.new()
strahl.FilterType = Enum.RaycastFilterType.Exclude

task.spawn(function()
	while true do
		naheFahnen = naheSuchen(fahnen, FAHNEN_WEITE)
		naheLampions = naheSuchen(lampions, LAMPION_WEITE)

		local ort = kameraOrt()
		strahl.FilterDescendantsInstances = { ordner, spieler.Character }
		draussen = ort.Y > -4 and workspace:Raycast(ort, Vector3.new(0, 60, 0), strahl) == nil
		nacht = WetterConfig.nachtWert(uhrzeit())
		regen = WetterConfig.art(workspace:GetAttribute("Wetter") or "Sonnig").Regen or 0

		local ziel = 1 + regen * 1.5
		wind += (ziel - wind) * 0.15
		workspace.GlobalWind = Vector3.new(7, 0, 3) * wind

		kasten.Position = Vector3.new(ort.X, math.max(3, ort.Y - 3), ort.Z)
		wuermchen.Rate = if nacht > 0.6 and regen == 0 and draussen then (if istHandy then 5 else 14) else 0
		task.wait(0.5)
	end
end)

----------------------------------------------------------------------
-- Jedes Bild bewegen (alle Teile auf einmal, das ist am schnellsten)
----------------------------------------------------------------------

local teile, orte = {}, {}
local VERSTECK = CFrame.new(0, -500, 0)

RunService.RenderStepped:Connect(function(dt)
	table.clear(teile)
	table.clear(orte)
	local n = 0
	local function stellen(t, cf)
		if t and t.Parent then
			n += 1
			teile[n] = t
			orte[n] = cf
		end
	end
	local jetzt = os.clock()
	local ort = kameraOrt()

	-- Fahnen: jeder Streifen hängt am vorigen, die Welle läuft von oben nach unten durch
	for _, f in naheFahnen do
		local cf = CFrame.new(f.Oben)
		local boe = 0.6 + 0.4 * math.noise(jetzt * 0.35, f.Phase)
		for i, t in f.Streifen do
			local winkel = math.sin(jetzt * (2.1 + wind * 0.7) + f.Phase - i * 0.85) * (0.05 + i * 0.022) * wind + 0.045 * wind * boe
			cf *= CFrame.Angles(winkel, 0, math.sin(jetzt * 1.3 + f.Phase - i * 0.5) * 0.012 * wind)
			stellen(t, cf * CFrame.new(0, -0.5, 0))
			cf *= CFrame.new(0, -1, 0)
		end
		stellen(f.Saum, cf * CFrame.new(0, 0.2, 0))
	end

	-- Lampions pendeln an ihrer Schnur
	for _, l in naheLampions do
		local a = math.sin(jetzt * 1.5 + l.Phase) * 0.055 * wind
		local b = math.sin(jetzt * 1.15 + l.Phase * 1.7) * 0.04 * wind
		local cf = CFrame.new(l.Oben) * CFrame.Angles(a, 0, b)
		for i, t in l.Teile do
			stellen(t, cf * l.Versatz[i])
		end
	end

	-- Vögel (nur am Tag und ohne Regen)
	vogelMitte = if vogelMitte then vogelMitte:Lerp(ort, math.min(1, dt * 0.08)) else ort
	local fliegen = nacht < 0.5 and regen < 0.3
	for i, v in voegel do
		if fliegen then
			local w = v.Start + jetzt * v.Tempo
			local p = Vector3.new(vogelMitte.X, 0, vogelMitte.Z)
				+ Vector3.new(math.cos(w) * v.Radius, v.Hoehe + math.sin(jetzt * 0.4 + i) * 3, math.sin(w) * v.Radius * 0.75)
			local blick = Vector3.new(-math.sin(w), math.cos(jetzt * 0.4 + i) * 0.08, math.cos(w) * 0.75)
			local cf = CFrame.lookAt(p, p + blick) * CFrame.Angles(0, 0, 0.25)
			-- ein paar Schläge, dann gleiten
			local schlaegt = math.clamp(math.sin(jetzt * 0.7 + i * 1.9) * 2 + 0.6, 0, 1)
			local schlag = math.sin(jetzt * 11 + i) * 0.75 * schlaegt + 0.12
			stellen(v.Rumpf, cf)
			stellen(v.Links, cf * CFrame.new(-0.2, 0.1, 0) * CFrame.Angles(0, 0, -schlag) * CFrame.new(-0.85, 0, 0))
			stellen(v.Rechts, cf * CFrame.new(0.2, 0.1, 0) * CFrame.Angles(0, 0, schlag) * CFrame.new(0.85, 0, 0))
		else
			stellen(v.Rumpf, VERSTECK)
			stellen(v.Links, VERSTECK)
			stellen(v.Rechts, VERSTECK)
		end
	end

	-- Kirschblüten
	local segeln = draussen and nacht < 0.8 and regen < 0.3
	for _, b in blueten do
		local p = b.Ort
		if not segeln then
			b.Ort = nil
			stellen(b.Teil, VERSTECK)
			continue
		end
		if not p or (p - ort).Magnitude > 48 or p.Y < math.max(0.2, ort.Y - 14) then
			-- nicht direkt vor der Kamera, sonst sieht ein Blütenblatt riesig aus
			local w, weit = math.random() * 6.28, math.random(16, 40)
			p = ort + Vector3.new(math.cos(w) * weit - 6, math.random(2, 16), math.sin(w) * weit - 3)
		end
		p += Vector3.new(2.2 * wind + math.sin(jetzt * 1.7 + b.Phase) * 1.4, -1.3, 0.9 * wind + math.cos(jetzt * 1.3 + b.Phase) * 1.4) * dt
		b.Ort = p
		if (p - ort).Magnitude < 9 then
			b.Ort = nil
			stellen(b.Teil, VERSTECK)
			continue
		end
		stellen(b.Teil, CFrame.new(p) * CFrame.Angles(jetzt * 1.6 + b.Phase, b.Phase, math.sin(jetzt * 2.3 + b.Phase) * 0.9))
	end

	if n > 0 then
		workspace:BulkMoveTo(teile, orte, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
