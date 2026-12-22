-- TagNacht: alles, was man von Tag, Nacht und Wetter SIEHT.
--
--   - Sonne und Mond wandern, Himmel und Licht werden abends dunkler und blauer
--   - Wolken, Dunst und Nebel je nach Wetter, Regentropfen um die Kamera, Blitze beim Gewitter
--   - Lampen, Fackeln und Fenster (Tags "Nachtlicht" / "Nachtfenster") leuchten nur nachts
--   - ein kleines Licht am eigenen Spieler in der Nacht
--   - Uhr und Wetter oben rechts
--
-- Welches Wetter gerade ist und wann der Tag begonnen hat, sagt der Server (src/server/Wetter.server.luau)
-- über Attribute an workspace. Einstellungen: src/shared/WetterConfig.luau
--
-- Nur in Roblox Studio: U = Uhr 3 Stunden vor, O = nächstes Wetter

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local WetterConfig = require(ReplicatedStorage.Shared.WetterConfig)

local spieler = Players.LocalPlayer
local kamera = workspace.CurrentCamera

local function mischen(a, b, t)
	return a + (b - a) * t
end

local function farbe(r, g, b)
	return Color3.fromRGB(r, g, b)
end

----------------------------------------------------------------------
-- Himmel und Licht vorbereiten
----------------------------------------------------------------------

local atmosphaere = Lighting:FindFirstChildOfClass("Atmosphere")
if not atmosphaere then
	atmosphaere = Instance.new("Atmosphere")
	atmosphaere.Parent = Lighting
end
atmosphaere.Offset = 0.25

local wolken = workspace.Terrain:FindFirstChildOfClass("Clouds")
if not wolken then
	wolken = Instance.new("Clouds")
	wolken.Parent = workspace.Terrain
end

local farbKorrektur = Instance.new("ColorCorrectionEffect")
farbKorrektur.Name = "WetterFarbe"
farbKorrektur.Parent = Lighting

local leuchten = Instance.new("BloomEffect")
leuchten.Name = "WetterLeuchten"
leuchten.Threshold = 1.9 -- erst sehr helle Stellen leuchten nach (sonst blendet Neon)
leuchten.Size = 30
leuchten.Intensity = 0.2
leuchten.Parent = Lighting

Lighting.GlobalShadows = true
Lighting.ShadowSoftness = 0.25
-- Der Himmel spiegelt sich in Gold, Glas und Wasser und färbt die Schatten
Lighting.EnvironmentSpecularScale = 0.9

local sonnenstrahlen = Instance.new("SunRaysEffect")
sonnenstrahlen.Name = "WetterSonnenstrahlen"
sonnenstrahlen.Intensity = 0
sonnenstrahlen.Spread = 0.75
sonnenstrahlen.Parent = Lighting

-- Klares, leicht grünliches Flusswasser mit kleinen Wellen
local gelaende = workspace.Terrain
gelaende.WaterColor = farbe(48, 112, 118)
gelaende.WaterTransparency = 0.55
gelaende.WaterReflectance = 0.7
gelaende.WaterWaveSize = 0.12
gelaende.WaterWaveSpeed = 9

-- Tag- und Nachtwerte für das Licht
local TAG = {
	Helligkeit = 2.0,
	Umgebung = farbe(88, 88, 92), -- Lighting.Ambient (in Innenräumen und Schatten)
	Draussen = farbe(104, 108, 118), -- Lighting.OutdoorAmbient
	Atmo = farbe(199, 205, 215),
	Abfall = farbe(106, 112, 125),
}
local NACHT = {
	Helligkeit = 0.8,
	Umgebung = farbe(66, 72, 104),
	Draussen = farbe(86, 96, 142),
	Atmo = farbe(60, 70, 100),
	Abfall = farbe(25, 30, 50),
}
-- Goldene Stunde: morgens und abends warmes, tiefes Licht
local GOLD = {
	Sonne = farbe(255, 176, 96),
	Atmo = farbe(255, 196, 142),
	Abfall = farbe(196, 98, 66),
	Ton = farbe(255, 236, 214),
}
-- Wie "golden" ist es gerade? 0 = gar nicht, 1 = mitten im Sonnenauf- oder -untergang
local function goldWert(uhr)
	local abstand = math.min(math.abs(uhr - 6.35), math.abs(uhr - 17.65))
	return math.clamp(1 - abstand / 1.5, 0, 1) ^ 1.2
end

-- Bei Roblox geht die Sonne um Punkt 18 Uhr unter, dann ist es sofort dunkel. Damit man etwas vom
-- Abendrot hat, bleibt die Sonne in der Dämmerung etwas länger am Horizont stehen.
-- { Uhrzeit im Spiel, Stand der Sonne }, dazwischen gleichmäßig
local SONNE = { { 0, 0 }, { 4.5, 4.5 }, { 5.4, 6.15 }, { 7.2, 7.2 }, { 16.8, 16.8 }, { 18.7, 17.85 }, { 19.6, 19.6 }, { 24, 24 } }
local function sonnenZeit(uhr)
	for i = 1, #SONNE - 1 do
		local a, b = SONNE[i], SONNE[i + 1]
		if uhr <= b[1] then
			return mischen(a[2], b[2], (uhr - a[1]) / (b[1] - a[1]))
		end
	end
	return uhr
end

local SCHLECHT = farbe(95, 100, 110) -- so grau wird das Licht bei Regen

----------------------------------------------------------------------
-- Uhrzeit und Wetter lesen
----------------------------------------------------------------------

local function uhrzeit()
	local start = workspace:GetAttribute("TagStart")
	if not start then
		return WetterConfig.Startzeit
	end
	return WetterConfig.uhrzeit(workspace:GetServerTimeNow(), start)
end

local function wetterArt()
	return WetterConfig.art(workspace:GetAttribute("Wetter") or "Sonnig")
end

-- Diese Werte gleiten langsam zum Wetter hin, damit der Wechsel nicht ruckelt
local WERTE = { "Helligkeit", "Wolken", "WolkenDunkel", "Dunst", "Regen" }
local aktuell = {}
for _, name in WERTE do
	aktuell[name] = wetterArt()[name] or 0
end

----------------------------------------------------------------------
-- Regen: Tropfen in einer unsichtbaren Platte über der Kamera
----------------------------------------------------------------------

local regenPlatte = Instance.new("Part")
regenPlatte.Name = "Regenwolke"
regenPlatte.Anchored = true
regenPlatte.CanCollide = false
regenPlatte.CanQuery = false
regenPlatte.CanTouch = false
regenPlatte.CastShadow = false
regenPlatte.Transparency = 1
regenPlatte.Size = Vector3.new(140, 1, 140)
regenPlatte.Parent = kamera

local tropfen = Instance.new("ParticleEmitter")
tropfen.Name = "Tropfen"
tropfen.Texture = "rbxasset://textures/particles/sparkles_main.dds"
tropfen.EmissionDirection = Enum.NormalId.Bottom
tropfen.Orientation = Enum.ParticleOrientation.VelocityParallel
tropfen.Speed = NumberRange.new(80, 100)
tropfen.Lifetime = NumberRange.new(0.8, 1)
tropfen.Size = NumberSequence.new(0.15)
tropfen.Squash = NumberSequence.new(2.5) -- lang und dünn wie ein Regenstrich
tropfen.Color = ColorSequence.new(farbe(190, 205, 225))
tropfen.Transparency = NumberSequence.new(0.35)
tropfen.LightInfluence = 1
tropfen.Acceleration = Vector3.new(6, 0, 3) -- etwas Wind
tropfen.Rate = 0
tropfen.Parent = regenPlatte

-- Steht die Kamera unter einem Dach? Dann regnet es dort nicht.
local unterDach = false
local dachStrahl = RaycastParams.new()
dachStrahl.FilterType = Enum.RaycastFilterType.Exclude

local function dachPruefen()
	local ausnahmen = { regenPlatte }
	if spieler.Character then
		table.insert(ausnahmen, spieler.Character)
	end
	dachStrahl.FilterDescendantsInstances = ausnahmen
	unterDach = workspace:Raycast(kamera.CFrame.Position, Vector3.new(0, 80, 0), dachStrahl) ~= nil
end

----------------------------------------------------------------------
-- Blitze
----------------------------------------------------------------------

local blitz = 0 -- 0 = kein Blitz, 1 = ganz hell
local naechsterBlitz = os.clock() + 6

local function blitzen()
	task.spawn(function()
		blitz = 1
		task.wait(0.08)
		blitz = 0
		task.wait(0.1)
		blitz = 0.7
		task.wait(0.12)
		blitz = 0
	end)
end

----------------------------------------------------------------------
-- Lichter, die nur nachts leuchten
----------------------------------------------------------------------

local lampen = {} -- [Teil] = { Farbe, Material, An }
local fenster = {} -- [Teil] = { Farbe, Material, Transparenz, Leuchtet (würfelt einmal), An }

local function lampeMerken(teil)
	if teil:IsA("BasePart") then
		lampen[teil] = { Farbe = teil.Color, Material = teil.Material, An = nil }
	end
end

-- Jedes Fenster entscheidet einmal (nach seinem Ort), ob es nachts leuchtet
local function fensterLeuchtet(teil)
	local p = teil.Position
	local wert = math.sin(p.X * 12.9898 + p.Y * 4.1414 + p.Z * 78.233) * 43758.5453
	return wert - math.floor(wert) < WetterConfig.FensterAnteil
end

local function fensterMerken(teil)
	if teil:IsA("BasePart") then
		fenster[teil] = {
			Farbe = teil.Color,
			Material = teil.Material,
			Transparenz = teil.Transparency,
			Leuchtet = fensterLeuchtet(teil),
			An = nil,
		}
	end
end

local function vergessen(liste)
	return function(teil)
		liste[teil] = nil
	end
end

local TAG_LICHT = WetterConfig.Tags.Nachtlicht
local TAG_FENSTER = WetterConfig.Tags.Nachtfenster
for _, teil in CollectionService:GetTagged(TAG_LICHT) do
	lampeMerken(teil)
end
for _, teil in CollectionService:GetTagged(TAG_FENSTER) do
	fensterMerken(teil)
end
CollectionService:GetInstanceAddedSignal(TAG_LICHT):Connect(lampeMerken)
CollectionService:GetInstanceRemovedSignal(TAG_LICHT):Connect(vergessen(lampen))
CollectionService:GetInstanceAddedSignal(TAG_FENSTER):Connect(fensterMerken)
CollectionService:GetInstanceRemovedSignal(TAG_FENSTER):Connect(vergessen(fenster))

-- Nachts: Neon in der Nachtfarbe (Attribut "NachtFarbe" oder die gebaute Farbe).
-- Tagsüber: war das Teil als Neon gebaut, wird es zu dunklem Glas; sonst bleibt es, wie es gebaut wurde.
local function lampeSchalten(teil, info, an)
	info.An = an
	local warNeon = info.Material == Enum.Material.Neon
	local dimmen = WetterConfig.LampenHelligkeit or 1
	if an then
		teil.Material = Enum.Material.Neon
		-- dunklere Farbe = Neon leuchtet weniger grell
		teil.Color = (teil:GetAttribute("NachtFarbe") or info.Farbe):Lerp(Color3.new(0, 0, 0), 1 - dimmen)
	elseif warNeon then
		teil.Material = Enum.Material.Glass
		teil.Color = info.Farbe:Lerp(farbe(90, 85, 75), 0.6)
	else
		teil.Material = info.Material
		teil.Color = info.Farbe
	end
	for _, kind in teil:GetDescendants() do
		if kind:IsA("Light") or kind:IsA("Fire") or kind:IsA("ParticleEmitter") then
			kind.Enabled = an
			if kind:IsA("Light") then
				-- Gebaute Helligkeit merken, dann gedämpft einschalten
				local voll = kind:GetAttribute("VolleHelligkeit") or kind.Brightness
				kind:SetAttribute("VolleHelligkeit", voll)
				kind.Brightness = voll * dimmen
			end
		end
	end
end

local function fensterSchalten(teil, info, an)
	info.An = an
	if an then
		teil.Material = Enum.Material.Neon
		teil.Color = WetterConfig.FensterFarbe
		teil.Transparency = 0.1
	else
		teil.Material = info.Material
		teil.Color = info.Farbe
		teil.Transparency = info.Transparenz
	end
end

local lichterSollenAn = false

local function lichterAktualisieren()
	local ort = kamera.CFrame.Position
	local reichweite = WetterConfig.LichtReichweite
	for teil, info in lampen do
		if teil.Parent then
			local an = lichterSollenAn and (teil.Position - ort).Magnitude < reichweite
			if info.An ~= an then
				lampeSchalten(teil, info, an)
			end
		end
	end
	for teil, info in fenster do
		if teil.Parent then
			local an = lichterSollenAn and info.Leuchtet and (teil.Position - ort).Magnitude < reichweite
			if info.An ~= an then
				fensterSchalten(teil, info, an)
			end
		end
	end
end

----------------------------------------------------------------------
-- Licht am eigenen Spieler
----------------------------------------------------------------------

local spielerLicht = nil

local function figurDa(figur)
	local wurzel = figur:WaitForChild("HumanoidRootPart", 10)
	if not wurzel then
		return
	end
	spielerLicht = Instance.new("PointLight")
	spielerLicht.Name = "Nachtlicht"
	spielerLicht.Color = farbe(255, 225, 180)
	spielerLicht.Range = WetterConfig.SpielerLicht.Reichweite
	spielerLicht.Brightness = 0
	spielerLicht.Shadows = false
	spielerLicht.Parent = wurzel
end

if WetterConfig.SpielerLicht.An then
	spieler.CharacterAdded:Connect(figurDa)
	if spieler.Character then
		task.spawn(figurDa, spieler.Character)
	end
end

----------------------------------------------------------------------
-- Anzeige oben rechts: Uhr und Wetter
----------------------------------------------------------------------

local anzeige = Instance.new("ScreenGui")
anzeige.Name = "UhrWetter"
anzeige.ResetOnSpawn = false
anzeige.Parent = spieler:WaitForChild("PlayerGui")

local kasten = Instance.new("Frame")
kasten.AnchorPoint = Vector2.new(1, 0)
kasten.Position = UDim2.new(1, -12, 0, 8)
kasten.Size = UDim2.fromOffset(190, 34)
kasten.AutomaticSize = Enum.AutomaticSize.Y
kasten.BackgroundColor3 = farbe(25, 25, 30)
kasten.BackgroundTransparency = 0.3
kasten.Parent = anzeige
Instance.new("UICorner", kasten).CornerRadius = UDim.new(0, 8)

-- Oben rechts steht schon der Steine-Kasten (Abbau.client.luau, "InventarAnzeige").
-- Uhr und Wetter stehen links daneben, sonst verdecken sie die Steine-Zahlen.
task.spawn(function()
	local inventar = spieler.PlayerGui:WaitForChild("InventarAnzeige", 30)
	local steineKasten = inventar and inventar:WaitForChild("Kasten", 30)
	if not steineKasten then
		return
	end
	local function nebenDenSteinen()
		kasten.Position = UDim2.new(1, -(16 + steineKasten.AbsoluteSize.X + 10), 0, 16)
	end
	steineKasten:GetPropertyChangedSignal("AbsoluteSize"):Connect(nebenDenSteinen)
	nebenDenSteinen()
end)
local polster = Instance.new("UIPadding")
polster.PaddingLeft = UDim.new(0, 10)
polster.PaddingRight = UDim.new(0, 10)
polster.PaddingTop = UDim.new(0, 5)
polster.PaddingBottom = UDim.new(0, 5)
polster.Parent = kasten
local liste = Instance.new("UIListLayout")
liste.SortOrder = Enum.SortOrder.LayoutOrder
liste.Parent = kasten

local zeile = Instance.new("TextLabel")
zeile.BackgroundTransparency = 1
zeile.Size = UDim2.new(1, 0, 0, 24)
zeile.Font = Enum.Font.GothamBold
zeile.TextSize = 18
zeile.TextColor3 = farbe(255, 255, 255)
zeile.TextXAlignment = Enum.TextXAlignment.Left
zeile.LayoutOrder = 1
zeile.Parent = kasten

local hinweis = Instance.new("TextLabel")
hinweis.BackgroundTransparency = 1
hinweis.Size = UDim2.new(1, 0, 0, 0)
hinweis.AutomaticSize = Enum.AutomaticSize.Y
hinweis.Font = Enum.Font.Gotham
hinweis.TextSize = 13
hinweis.TextWrapped = true
hinweis.TextColor3 = farbe(255, 215, 140)
hinweis.TextXAlignment = Enum.TextXAlignment.Left
hinweis.LayoutOrder = 2
hinweis.Text = ""
hinweis.Parent = kasten

local meldungText = nil
local meldungBis = 0

local function melden(text)
	meldungText = text
	meldungBis = os.clock() + 6
end

local WETTER_MELDUNG = {
	Sonnig = "Die Sonne kommt raus!",
	Bewoelkt = "Wolken ziehen auf.",
	Regen = "Es fängt an zu regnen. Nasser Stein ist schwerer abzubauen.",
	Gewitter = "Ein Gewitter zieht auf!",
	Nebel = "Nebel zieht auf.",
}

workspace:GetAttributeChangedSignal("Wetter"):Connect(function()
	local text = WETTER_MELDUNG[workspace:GetAttribute("Wetter")]
	if text then
		melden(text)
	end
end)

local function anzeigeAktualisieren(uhr, art)
	local stunde = math.floor(uhr)
	local minute = math.floor((uhr - stunde) * 60 / 10) * 10 -- in 10-Minuten-Schritten
	local mond = if WetterConfig.nachtWert(uhr) >= 0.5 and art.Id == "Sonnig" then "🌙" else art.Symbol
	local name = if mond == "🌙" then "Klare Nacht" else art.Name
	zeile.Text = string.format("%s  %s  %02d:%02d", mond, name, stunde, minute)
	if meldungText and os.clock() < meldungBis then
		hinweis.Text = meldungText
	else
		hinweis.Text = art.Hinweis or ""
	end
end

----------------------------------------------------------------------
-- Jedes Bild: Licht, Himmel, Regen
----------------------------------------------------------------------

local warNacht = nil

RunService.RenderStepped:Connect(function(dt)
	local uhr = uhrzeit()
	local art = wetterArt()
	local nacht = WetterConfig.nachtWert(uhr)
	local istNacht = nacht >= 0.5
	-- Bei der Verwandlung (Rebirth, Prestige) wird es für diesen Spieler lila Nacht: 0 = normal, 1 = ganz
	local szene = spieler:GetAttribute("SzenenNacht") or 0
	nacht = math.max(nacht, szene)

	-- Wetterwerte langsam angleichen (etwa 15 Sekunden für einen ganzen Wechsel)
	local weich = 1 - math.exp(-dt / 5)
	for _, name in WERTE do
		aktuell[name] = mischen(aktuell[name], art[name] or 0, weich)
	end
	local hell = aktuell.Helligkeit
	local schlecht = 1 - hell -- 0 bei Sonne, ~0.6 beim Gewitter

	-- Blitze
	if art.Blitze and os.clock() >= naechsterBlitz then
		naechsterBlitz = os.clock() + math.random(5, 14)
		blitzen()
	end

	local sonne = sonnenZeit(uhr)
	if szene > 0 then
		sonne = mischen(sonne, if sonne < 12 then 5.75 else 18.25, szene) -- die Sonne rast zum Horizont, der Himmel glüht noch
	end
	Lighting.ClockTime = sonne
	Lighting.EnvironmentDiffuseScale = 0.5 * (1 - nacht) -- nachts ist der Himmel schwarz und würde alles verdunkeln
	Lighting.Brightness = mischen(TAG.Helligkeit, NACHT.Helligkeit, nacht) * hell + blitz * 6
	Lighting.Ambient = TAG.Umgebung:Lerp(NACHT.Umgebung, nacht):Lerp(SCHLECHT, schlecht * 0.3)
	Lighting.OutdoorAmbient = TAG.Draussen:Lerp(NACHT.Draussen, nacht):Lerp(SCHLECHT, schlecht * 0.4):Lerp(farbe(230, 235, 255), blitz * 0.8)
	Lighting.ExposureCompensation = blitz * 1.2
	local gold = goldWert(sonne) * math.clamp(hell * 1.6 - 0.6, 0, 1) -- bei schlechtem Wetter kein Abendrot
	Lighting.ColorShift_Top = Color3.new(0, 0, 0):Lerp(GOLD.Sonne, gold * 0.55)
	sonnenstrahlen.Intensity = (0.05 + gold * 0.12) * (1 - nacht) * hell * (1 - aktuell.Wolken * 0.6)

	atmosphaere.Density = 0.28 + aktuell.Dunst * 0.32 + aktuell.Regen * 0.05
	atmosphaere.Haze = aktuell.Dunst * 2.6 + aktuell.Regen * 0.8
	atmosphaere.Color = TAG.Atmo:Lerp(NACHT.Atmo, nacht):Lerp(GOLD.Atmo, gold * 0.8):Lerp(SCHLECHT, schlecht * 0.6)
	atmosphaere.Decay = TAG.Abfall:Lerp(NACHT.Abfall, nacht):Lerp(GOLD.Abfall, gold * 0.75)
	if szene > 0 then
		atmosphaere.Color = atmosphaere.Color:Lerp(farbe(150, 70, 230), szene * 0.8)
		atmosphaere.Decay = atmosphaere.Decay:Lerp(farbe(90, 20, 160), szene * 0.8)
	end
	atmosphaere.Glare = (1 - aktuell.Wolken) * (0.4 + gold * 1.2)
	atmosphaere.Offset = 0.25

	wolken.Cover = math.clamp(aktuell.Wolken, 0, 1)
	wolken.Density = 0.45 + aktuell.WolkenDunkel * 0.5
	wolken.Color = farbe(255, 255, 255):Lerp(farbe(100, 105, 115), aktuell.WolkenDunkel)

	farbKorrektur.Saturation = 0.1 * hell - 0.3 * aktuell.Regen - 0.12 * nacht
	farbKorrektur.Contrast = 0.07 * hell
	farbKorrektur.TintColor = farbe(255, 255, 255):Lerp(farbe(215, 225, 255), nacht * 0.6):Lerp(GOLD.Ton, gold * 0.7)

	-- Regentropfen folgen der Kamera
	regenPlatte.CFrame = CFrame.new(kamera.CFrame.Position + Vector3.new(0, 45, 0))
	tropfen.Rate = if unterDach then 0 else aktuell.Regen * 600

	-- Lampen an, wenn es dunkel ist oder das Wetter sehr düster
	lichterSollenAn = nacht >= WetterConfig.LichterAnAb or (art.LichterAn == true and aktuell.Helligkeit < 0.85)

	if spielerLicht then
		spielerLicht.Brightness = WetterConfig.SpielerLicht.Helligkeit * math.max(nacht, schlecht * 0.5)
		spielerLicht.Enabled = spielerLicht.Brightness > 0.05
	end

	if warNacht ~= nil and istNacht ~= warNacht then
		melden(if istNacht then "Es wird Nacht. Die Fackeln brennen." else "Ein neuer Tag beginnt!")
	end
	warNacht = istNacht

	anzeigeAktualisieren(uhr, art)
end)

-- Seltener nötig: Lampen schalten und Dach prüfen
task.spawn(function()
	while true do
		lichterAktualisieren()
		dachPruefen()
		task.wait(0.5)
	end
end)

----------------------------------------------------------------------
-- Test in Roblox Studio
----------------------------------------------------------------------

if RunService:IsStudio() then
	local testEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(WetterConfig.TestRemote)
	UserInputService.InputBegan:Connect(function(eingabe, verarbeitet)
		if verarbeitet then
			return
		end
		if eingabe.KeyCode == Enum.KeyCode.U then
			testEvent:FireServer("Uhr")
		elseif eingabe.KeyCode == Enum.KeyCode.O then
			testEvent:FireServer("Wetter")
		end
	end)
end
