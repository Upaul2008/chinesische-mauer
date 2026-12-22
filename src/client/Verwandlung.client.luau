-- Verwandlung (Client): die große Szene bei Rebirth und Prestige.
--
-- Ablauf (Zeiten stehen in GameConfig.Rebirth.Verwandlung und GameConfig.Prestige.Verwandlung):
--   1. Die Kamera taucht ganz nah an deine Figur heran. Es wird lila und dunkel.
--   2. Sie zoomt in einer Spirale aus der Figur heraus. Die Figur steigt in die Luft, Runen kreisen am
--      Boden, Steine schweben, Kristalle fliegen heran und schließen sie ein.
--   3. BLITZ: Der Kristall zerspringt, Druckwelle, Lichtsäule. Genau jetzt setzt der Server alles zurück.
--   4. Du schwebst verwandelt im Licht, der Name deiner neuen Stufe erscheint. Danach geht es an den Start.
--   Beim Prestige ist alles goldener, dauert länger, und ein leuchtender Drache windet sich um dich.
--
-- Mitspieler in der Nähe sehen die Effekte auch, aber ihre Kamera bleibt, wo sie ist.
-- Der Server schickt den Start (src/server/Rebirth.server.luau) und hält die Figur so lange fest.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local FigurBewegung = require(script.Parent.FigurBewegung)
local dreh = FigurBewegung.dreh

local spieler = Players.LocalPlayer
local verwandlungEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(GameConfig.Remotes.Verwandlung)
local istHandy = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local SICHTWEITE = 300 -- weiter weg sieht ein Mitspieler die Szene nicht
local KRISTALLE = if istHandy then 24 else 46
local STEINE = if istHandy then 8 else 16
local BAENDER = if istHandy then 4 else 7
local DRACHENGLIEDER = if istHandy then 26 else 44
local ZEICHEN = { "福", "龍", "天", "地", "火", "水", "金", "木" }

local LILA = Color3.fromRGB(165, 70, 255)
local HELLLILA = Color3.fromRGB(215, 160, 255)
local TIEFLILA = Color3.fromRGB(80, 25, 150)
local GOLD = Color3.fromRGB(255, 200, 70)
local GLUTGOLD = Color3.fromRGB(255, 135, 20) -- für Neon: helles Gold wirkt dort zitronengelb
local WEISS = Color3.new(1, 1, 1)
local TAU = math.pi * 2

----------------------------------------------------------------------
-- Rechenhilfen
----------------------------------------------------------------------

local function anteil(t, von, bis)
	return math.clamp((t - von) / (bis - von), 0, 1)
end
local function weich(x)
	return x * x * (3 - 2 * x)
end
local function raus(x) -- schnell anfangen, langsam auslaufen
	return 1 - (1 - x) ^ 3
end
local function mischen(a, b, x)
	return a + (b - a) * x
end

----------------------------------------------------------------------
-- Die Effekte in der Welt. Gibt eine Funktion zurück, die jedes Bild mit der Zeit aufgerufen wird.
----------------------------------------------------------------------

local function weltBauen(figur, wurzel, daten)
	local prestige = daten.Art == "Prestige"
	local farbe = if prestige then GLUTGOLD else LILA
	local blitz, dauer = daten.Blitz, daten.Dauer
	local start = wurzel.CFrame
	local fuss = start.Position - Vector3.new(0, 2.9, 0)

	local ordner = Instance.new("Folder")
	ordner.Name = "Verwandlung"
	ordner.Parent = workspace

	local function teil(klasse, groesse, f, material, durchsichtig)
		local t = Instance.new(klasse)
		t.Size = groesse
		t.Color = f
		t.Material = material
		t.Transparency = durchsichtig or 0
		t.Anchored = true
		t.CanCollide = false
		t.CanQuery = false
		t.CanTouch = false
		t.CastShadow = false
		t.CFrame = start
		t.Parent = ordner
		return t
	end
	local NEON = Enum.Material.Neon

	-- Leuchten auf der ganzen Figur
	local schein = Instance.new("Highlight")
	schein.FillColor = LILA
	schein.OutlineColor = HELLLILA
	schein.FillTransparency = 1
	schein.OutlineTransparency = 1
	schein.DepthMode = Enum.HighlightDepthMode.Occluded
	schein.Adornee = figur
	schein.Parent = ordner

	local lampe = teil("Part", Vector3.one * 0.2, farbe, NEON, 1)
	local licht = Instance.new("PointLight")
	licht.Color = HELLLILA
	licht.Range = 45
	licht.Brightness = 0
	licht.Parent = lampe
	local funken = Instance.new("ParticleEmitter")
	funken.Color = ColorSequence.new(HELLLILA, farbe)
	funken.LightEmission = 1
	funken.Brightness = 3
	funken.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	funken.Lifetime = NumberRange.new(0.8, 1.6)
	funken.Speed = NumberRange.new(3, 9)
	funken.SpreadAngle = Vector2.new(180, 180)
	funken.Drag = 2
	funken.Rate = 0
	funken.Parent = lampe

	-- Zwei Ringe aus Leuchtstücken am Boden, dazwischen die Runen
	local ringe = {}
	for r, radius in { 5, 8.2 } do
		local stuecke = 20
		for i = 1, stuecke do
			local breite = TAU * radius / stuecke * 0.78
			table.insert(ringe, { Teil = teil("Part", Vector3.new(breite, 0.12, 0.28), if r == 1 then HELLLILA else farbe, NEON), Radius = radius, Winkel = i / stuecke * TAU, Tempo = if r == 1 then 0.9 else -0.6 })
		end
	end
	local runen = {}
	for i, zeichen in ZEICHEN do
		local platte = teil("Part", Vector3.new(2.2, 0.05, 2.2), WEISS, Enum.Material.SmoothPlastic, 1)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Top
		gui.LightInfluence = 0
		gui.Brightness = 1.3
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.Parent = platte
		local l = Instance.new("TextLabel")
		l.Size = UDim2.fromScale(1, 1)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBlack
		l.TextScaled = true
		l.TextColor3 = if prestige then GOLD else HELLLILA
		l.TextTransparency = 1
		l.Text = zeichen
		l.Parent = gui
		runen[i] = { Teil = platte, Text = l, Winkel = i / #ZEICHEN * TAU }
	end

	-- Schwebende Steine
	local steine = {}
	for i = 1, STEINE do
		local g = math.random(5, 14) / 10
		local w, weit = i / STEINE * TAU + math.random() * 0.4, math.random(60, 130) / 10
		steine[i] = {
			Teil = teil(if i % 2 == 0 then "WedgePart" else "Part", Vector3.new(g, g * 0.8, g * 1.2), Color3.fromRGB(110, 100, 120), Enum.Material.Slate),
			Ort = fuss + Vector3.new(math.cos(w) * weit, -g, math.sin(w) * weit),
			Hoehe = math.random(20, 90) / 10,
			Phase = math.random() * TAU,
			Weg = Vector3.new(math.cos(w), 0.5, math.sin(w)),
		}
	end

	-- Kristalle: fliegen heran, schließen die Figur ein, zerspringen im Blitz
	local kristalle = {}
	for i = 1, KRISTALLE do
		-- gleichmäßig auf einer Kugel verteilt (Spirale mit goldenem Winkel), etwas in die Höhe gezogen
		local y = 1 - 2 * (i - 0.5) / KRISTALLE
		local r = math.sqrt(1 - y * y)
		local w = i * 2.39996
		local richtung = Vector3.new(math.cos(w) * r, y, math.sin(w) * r)
		local k = teil("WedgePart", Vector3.new(0.5, math.random(12, 21) / 10, math.random(9, 15) / 10), LILA:Lerp(if i % 3 == 0 then TIEFLILA else HELLLILA, math.random() * 0.8), if i % 3 == 0 then NEON else Enum.Material.Glass, 0.1)
		kristalle[i] = {
			Teil = k,
			Groesse = k.Size,
			Platz = Vector3.new(richtung.X * 1.9, richtung.Y * 3.1, richtung.Z * 1.9),
			Richtung = richtung,
			Weit = math.random(16, 26),
			Los = mischen(1.3, blitz - 1.5, i / KRISTALLE),
			Drall = math.random(-60, 60) / 10,
			Schub = math.random(22, 48),
		}
	end

	-- Lichtbänder, die immer enger kreisen
	local baender = {}
	for i = 1, BAENDER do
		local kopf = teil("Part", Vector3.one * 0.35, HELLLILA, NEON)
		kopf.Shape = Enum.PartType.Ball
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		a.Position, b.Position = Vector3.new(0, 0.28, 0), Vector3.new(0, -0.28, 0)
		a.Parent, b.Parent = kopf, kopf
		local spur = Instance.new("Trail")
		spur.Attachment0, spur.Attachment1 = a, b
		spur.Color = ColorSequence.new(if i % 2 == 0 then farbe else HELLLILA, TIEFLILA)
		spur.LightEmission = 1
		spur.FaceCamera = true
		spur.Lifetime = 0.55
		spur.Transparency = NumberSequence.new(0.1, 1)
		spur.WidthScale = NumberSequence.new(1, 0)
		spur.Parent = kopf
		baender[i] = { Teil = kopf, Spur = spur, Phase = i / BAENDER * TAU }
	end

	-- Lichtsäule, Druckwellen
	local saeulen = {}
	for i = 1, 2 do
		saeulen[i] = teil("Part", Vector3.new(400, 0.1, 0.1), if i == 1 then WEISS else farbe, NEON, 1)
		saeulen[i].Shape = Enum.PartType.Cylinder
	end
	local kugeln = {}
	for i = 1, 3 do
		kugeln[i] = teil("Part", Vector3.one, if i == 2 then WEISS else farbe, if i == 3 then Enum.Material.ForceField else NEON, 1)
		kugeln[i].Shape = Enum.PartType.Ball
	end
	local welle = teil("Part", Vector3.new(0.3, 1, 1), HELLLILA, NEON, 1)
	welle.Shape = Enum.PartType.Cylinder

	-- Prestige: ein Drache aus leuchtenden Gliedern
	local drache = {}
	if prestige then
		for i = 1, DRACHENGLIEDER do
			local x = (i - 1) / (DRACHENGLIEDER - 1)
			-- schlanker Hals, dicker Bauch, spitzer Schwanz
			local dick = 0.35 + 1.25 * math.sin(math.pi * math.min(1, 0.32 + x * 0.68)) ^ 0.8
			local schuppe = Color3.fromRGB(255, 185, 45):Lerp(Color3.fromRGB(190, 60, 215), x * 0.7)
			local g = teil("Part", Vector3.one * dick * 1.15, if i % 2 == 0 then schuppe else schuppe:Lerp(WEISS, 0.25), Enum.Material.SmoothPlastic)
			g.Shape = Enum.PartType.Ball
			drache[i] = { Teil = g }
			if i > 1 and i % 2 == 0 then
				-- leuchtende Zacken auf dem Rücken
				table.insert(drache[i], {
					Teil = teil("WedgePart", Vector3.new(0.14, dick * 0.75, dick * 0.9), GLUTGOLD:Lerp(LILA, x), NEON),
					Versatz = CFrame.new(0, dick * 0.8, 0.1),
				})
			end
		end
		local function amKopf(groesse, cf, f, material)
			table.insert(drache[1], { Teil = teil("Part", groesse, f, material), Versatz = cf })
		end
		amKopf(Vector3.new(1.7, 1.3, 1.7), CFrame.new(0, 0.1, -0.5), GOLD, Enum.Material.SmoothPlastic)
		amKopf(Vector3.new(1.2, 0.55, 1.5), CFrame.new(0, 0, -1.9), GOLD, Enum.Material.SmoothPlastic)
		amKopf(Vector3.new(1, 0.25, 1.4), CFrame.new(0, -0.55, -1.7) * CFrame.Angles(math.rad(-22), 0, 0), Color3.fromRGB(200, 50, 50), Enum.Material.SmoothPlastic)
		for _, s in { -1, 1 } do
			amKopf(Vector3.new(0.2, 0.2, 2.4), CFrame.new(s * 0.6, 1.2, 0.7) * CFrame.Angles(math.rad(35), s * 0.3, 0), Color3.fromRGB(255, 240, 200), NEON)
			amKopf(Vector3.new(0.35, 0.35, 0.35), CFrame.new(s * 0.72, 0.5, -1.3), Color3.fromRGB(255, 60, 200), NEON)
			amKopf(Vector3.new(0.09, 0.09, 3.2), CFrame.new(s * 1.3, 0, -1.2) * CFrame.Angles(0, s * 0.7, 0), GLUTGOLD, NEON)
		end
	end
	local function drachenOrt(z)
		-- eine Schraube, die um die Figur nach oben läuft und nach dem Blitz in den Himmel steigt
		local w = z * 2.7
		local h = math.max(0, z - 0.6) * 2.1
		local weit = 5.4 + math.sin(z * 1.4) * 1.1 + math.max(0, z - 6) * 0.8
		return fuss + Vector3.new(math.cos(w) * weit, h + math.sin(z * 3.1) * 0.8, math.sin(w) * weit)
	end

	-- Haltung: erst zieht es die Figur auseinander, nach dem Blitz reißt sie die Arme hoch
	local zeit = 0
	FigurBewegung.dauernd(figur, function()
		if zeit < blitz then
			local x = weich(anteil(zeit, 0.8, blitz - 0.6))
			local beben = math.noise(zeit * 18, 3) * 5 * x
			return {
				SchulterR = dreh(-28 * x + beben, 0, 62 * x),
				SchulterL = dreh(-28 * x - beben, 0, -62 * x),
				EllbogenR = dreh(18 * x),
				EllbogenL = dreh(18 * x),
				Huefte = dreh(16 * x),
				Kopf = dreh(24 * x),
			}
		end
		local x = raus(anteil(zeit, blitz + 0.15, blitz + 0.6)) * (1 - weich(anteil(zeit, dauer - 1, dauer - 0.4)))
		return {
			SchulterR = dreh(168 * x, 0, 14 * x),
			SchulterL = dreh(28 * x, 0, -38 * x),
			EllbogenL = dreh(30 * x),
			Huefte = dreh(8 * x, -10 * x),
			Kopf = dreh(16 * x),
		}
	end)

	local hatGeblitzt = false
	local function mitte()
		return wurzel.Position
	end

	local function schritt(t)
		zeit = t
		local s = t - blitz -- Sekunden seit dem Blitz (vorher negativ)
		local auftrieb = weich(anteil(t, 0.9, blitz - 0.4)) * 5.5 * (1 - weich(anteil(t, dauer - 1.7, dauer - 0.5)))
		-- die Figur dreht sich immer schneller und steht im Blitz wieder nach vorne
		local drehung = if s < 0 then anteil(t, 1.4, blitz) ^ 3 * TAU * 3 else 0
		local schweben = if s > 0 then math.sin(s * 2) * 0.18 * math.min(1, auftrieb) else 0
		wurzel.CFrame = (start + Vector3.new(0, auftrieb + schweben, 0)) * CFrame.Angles(0, drehung, 0)
		local m = mitte()
		lampe.Position = m

		if s < 0 then
			local laden = weich(anteil(t, 0.6, blitz))
			schein.FillTransparency = 1 - laden * 0.75
			schein.OutlineTransparency = 1 - anteil(t, 0.4, 1.4)
			licht.Brightness = laden * 5 * (0.85 + math.sin(t * 24) * 0.15)
			funken.Rate = 20 + laden * 90
		else
			if not hatGeblitzt then
				hatGeblitzt = true
				funken.Speed = NumberRange.new(20, 55)
				funken:Emit(if istHandy then 60 else 160)
				funken.Speed = NumberRange.new(2, 6)
				schein.FillColor = if prestige then GOLD else HELLLILA
				schein.OutlineColor = WEISS
			end
			schein.FillTransparency = mischen(0, 1, raus(anteil(s, 0.1, 2.2)))
			schein.OutlineTransparency = weich(anteil(t, dauer - 1.6, dauer - 0.5))
			licht.Brightness = mischen(14, 4, raus(anteil(s, 0, 1.2))) * (1 - anteil(t, dauer - 0.8, dauer))
			funken.Rate = 45 * (1 - anteil(t, dauer - 1.5, dauer - 0.6))
		end

		-- Bodenkreis: wächst am Anfang, dreht sich, wird nach dem Blitz weggesprengt
		local kreis = raus(anteil(t, 0.3, 1.5))
		local weg = raus(anteil(s, 0, 0.9))
		for _, r in ringe do
			local w = r.Winkel + t * r.Tempo * (1 + anteil(t, 1, blitz) * 2.5)
			local radius = r.Radius * kreis * (1 + weg * 3.2)
			local hoch = 0.14 + math.sin(t * 5 + r.Winkel * 3) * 0.12 * kreis
			r.Teil.CFrame = CFrame.new(fuss + Vector3.new(math.cos(w) * radius, hoch, math.sin(w) * radius)) * CFrame.Angles(0, -w + math.pi / 2, 0)
			r.Teil.Transparency = math.max(1 - kreis, weg)
		end
		for _, r in runen do
			local w = r.Winkel - t * 0.7
			local radius = 6.6 * kreis * (1 + weg * 3.2)
			r.Teil.CFrame = CFrame.new(fuss + Vector3.new(math.cos(w) * radius, 0.25, math.sin(w) * radius)) * CFrame.Angles(0, -w - math.pi / 2, 0)
			r.Text.TextTransparency = math.max(1 - kreis, weg)
		end

		for _, st in steine do
			local x = weich(anteil(t, 1, blitz - 0.3))
			local p = st.Ort + Vector3.new(0, x * st.Hoehe + math.sin(t * 1.6 + st.Phase) * 0.3 * x, 0)
			if s > 0 then
				p += st.Weg * raus(anteil(s, 0, 1.4)) * 26 - Vector3.new(0, 14 * s * s, 0)
			end
			st.Teil.CFrame = CFrame.new(p) * CFrame.Angles(t * 0.9 + st.Phase, t * 0.6, st.Phase)
			st.Teil.Transparency = math.max(1 - anteil(t, 0.9, 1.2), anteil(s, 0.6, 1.3))
		end

		for _, k in kristalle do
			if s < 0 then
				local x = weich(anteil(t, k.Los, k.Los + 1.1))
				local kreisen = CFrame.Angles(0, (1 - x) * 4.2 + drehung * x, 0)
				local innen = kreisen * k.Platz
				local aussen = kreisen * (k.Richtung * k.Weit)
				local eng = 1 - weich(anteil(t, blitz - 0.35, blitz)) * 0.35 -- zieht sich kurz vor dem Blitz zusammen
				local p = m + aussen:Lerp(innen * eng, x)
				local blick = if (p - m).Magnitude > 0.05 then CFrame.lookAt(p, m) else CFrame.new(p)
				k.Teil.CFrame = blick * CFrame.Angles(math.rad(90) * x, (1 - x) * k.Drall, 0)
				k.Teil.Transparency = mischen(1, 0.08, anteil(t, k.Los, k.Los + 0.35))
			else
				local x = raus(anteil(s, 0, 1.9))
				local p = m + k.Platz + k.Richtung * k.Schub * x - Vector3.new(0, 4 * s * s, 0)
				k.Teil.CFrame = CFrame.new(p) * CFrame.Angles(s * k.Drall * 2, s * k.Drall, s * 5)
				k.Teil.Size = k.Groesse * math.max(0.02, 1 - anteil(s, 0.7, 1.9))
				k.Teil.Transparency = anteil(s, 1.2, 1.9)
			end
		end

		for i, b in baender do
			local x = anteil(t, 0.9, blitz)
			local w = b.Phase + t * (2.4 + x * 5) * (if i % 2 == 0 then 1 else -1)
			local radius = if s < 0 then mischen(11, 2.2, weich(x)) else 2.2 + raus(anteil(s, 0, 1)) * 20
			b.Teil.Position = m + Vector3.new(math.cos(w) * radius, math.sin(t * 2.6 + b.Phase * 2) * 3.4, math.sin(w) * radius)
			local da = t > 0.9 and s < 1
			b.Teil.Transparency = if da then 0 else 1
			b.Spur.Enabled = da
		end

		-- Lichtsäule: schießt im Blitz hoch und wird langsam dünner
		for i, saeule in saeulen do
			local dick = (if i == 1 then 2.2 else 5) * raus(anteil(s, 0, 0.12)) * (1 - weich(anteil(s, 0.7, 2.6)))
			saeule.Size = Vector3.new(400, math.max(0.05, dick), math.max(0.05, dick))
			saeule.CFrame = CFrame.new(fuss + Vector3.new(0, 200, 0)) * CFrame.Angles(0, 0, math.pi / 2)
			saeule.Transparency = if dick > 0.06 then (if i == 1 then 0.15 else 0.6) else 1
		end
		for i, kugel in kugeln do
			local x = raus(anteil(s, (i - 1) * 0.1, 0.9 + i * 0.25))
			kugel.Size = Vector3.one * math.max(0.1, x * (30 + i * 16))
			kugel.Position = m
			kugel.Transparency = if x > 0 then math.min(1, 0.55 + x * 0.5) else 1
		end
		local wx = raus(anteil(s, 0, 1.3))
		welle.Size = Vector3.new(0.3, math.max(0.1, wx * 110), math.max(0.1, wx * 110))
		welle.CFrame = CFrame.new(fuss + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		welle.Transparency = if wx > 0 then math.min(1, 0.5 + wx * 0.55) else 1

		for i, glied in drache do
			local z = (t - 1.6) * 1.15 - (i - 1) * 0.075 + (if s > 0 then s * s * 0.35 else 0)
			-- im Blitz schießt er nach oben, damit er danach nicht vor der Figur hängt
			local hoch = Vector3.new(0, raus(anteil(s, 0, 0.7)) * 9, 0)
			local ort, voraus = drachenOrt(z) + hoch, drachenOrt(z + 0.05) + hoch
			local cf = CFrame.lookAt(ort, voraus)
			glied.Teil.CFrame = cf
			local sichtbar = 1 - anteil(z, 0, 0.35) + anteil(t, dauer - 1.2, dauer - 0.5)
			glied.Teil.Transparency = math.clamp(sichtbar, 0, 1)
			for _, extra in ipairs(glied) do
				extra.Teil.CFrame = cf * extra.Versatz
				extra.Teil.Transparency = glied.Teil.Transparency
			end
		end
	end

	local function aufraeumen(zuruecksetzen)
		FigurBewegung.dauernd(figur, nil)
		ordner:Destroy()
		if zuruecksetzen and wurzel.Parent then
			wurzel.CFrame = start
		end
	end

	return schritt, aufraeumen, start, ordner
end

----------------------------------------------------------------------
-- Kamera, Farben und Schrift (nur für den Spieler, der sich verwandelt)
----------------------------------------------------------------------

local function regieBauen(figur, wurzel, daten, start, effekte)
	local prestige = daten.Art == "Prestige"
	local blitz, dauer = daten.Blitz, daten.Dauer
	local kamera = workspace.CurrentCamera
	local kopf = figur:FindFirstChild("Head")
	local altTyp, altSicht, altCF = kamera.CameraType, kamera.FieldOfView, kamera.CFrame
	kamera.CameraType = Enum.CameraType.Scriptable

	-- Alle Anzeigen ausblenden (und merken, welche an waren)
	local versteckt = {}
	for _, gui in spieler.PlayerGui:GetChildren() do
		if gui:IsA("ScreenGui") and gui.Enabled then
			gui.Enabled = false
			table.insert(versteckt, gui)
		end
	end

	-- Schilder und Namen in der Welt stören die Szene
	for _, schild in workspace:GetDescendants() do
		if schild:IsA("BillboardGui") and schild.Enabled then
			schild.Enabled = false
			table.insert(versteckt, schild)
		end
	end

	-- auch das Namensschild, das beim Prestige mitten in der Szene neu an die Figur kommt
	local schildNeu = figur.DescendantAdded:Connect(function(neu)
		if neu:IsA("BillboardGui") then
			neu.Enabled = false
			table.insert(versteckt, neu)
		end
	end)

	local ton = Instance.new("ColorCorrectionEffect")
	ton.Parent = Lighting
	local unscharf = Instance.new("BlurEffect")
	unscharf.Size = 0
	unscharf.Parent = Lighting
	local glanz = Instance.new("BloomEffect")
	glanz.Threshold = 1.2
	glanz.Size = 24
	glanz.Intensity = 0
	glanz.Parent = Lighting

	local gui = Instance.new("ScreenGui")
	gui.Name = "VerwandlungsSzene"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 100
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = spieler.PlayerGui
	local function flaeche(farbe, durchsichtig, zIndex)
		local f = Instance.new("Frame")
		f.BackgroundColor3 = farbe
		f.BackgroundTransparency = durchsichtig
		f.BorderSizePixel = 0
		f.Size = UDim2.fromScale(1, 1)
		f.ZIndex = zIndex
		f.Parent = gui
		return f
	end
	local balkenOben, balkenUnten = flaeche(Color3.new(), 0, 5), flaeche(Color3.new(), 0, 5)
	balkenUnten.AnchorPoint = Vector2.new(0, 1)
	balkenUnten.Position = UDim2.fromScale(0, 1)
	local licht = flaeche(if prestige then Color3.fromRGB(255, 244, 214) else Color3.fromRGB(240, 220, 255), 1, 8)
	local vorhang = flaeche(TIEFLILA, 1, 9)

	local function schrift(text, y, hoehe, farbe1, farbe2)
		local l = Instance.new("TextLabel")
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.Position = UDim2.fromScale(0.5, y)
		l.Size = UDim2.fromScale(0.9, hoehe)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBlack
		l.TextScaled = true
		l.TextColor3 = WEISS
		l.TextTransparency = 1
		l.Text = text
		l.ZIndex = 6
		l.Parent = gui
		local verlauf = Instance.new("UIGradient")
		verlauf.Rotation = 90
		verlauf.Color = ColorSequence.new(farbe1, farbe2)
		verlauf.Parent = l
		local rand = Instance.new("UIStroke")
		rand.Color = Color3.fromRGB(45, 10, 85)
		rand.Thickness = 4
		rand.Transparency = 1
		rand.Parent = l
		local groesse = Instance.new("UIScale")
		groesse.Parent = l
		return { Text = l, Rand = rand, Groesse = groesse }
	end
	local titel = schrift(daten.Titel, 0.22, 0.17, WEISS, if prestige then GOLD else HELLLILA)
	local unter = schrift(daten.Untertitel, 0.82, 0.055, WEISS, if prestige then GOLD else HELLLILA)

	local vorne = Vector3.new(start.LookVector.X, 0, start.LookVector.Z)
	vorne = if vorne.Magnitude > 0.01 then vorne.Unit else Vector3.new(0, 0, -1)
	local vorneWinkel = math.atan2(vorne.Z, vorne.X)
	local strahl = RaycastParams.new()
	strahl.FilterType = Enum.RaycastFilterType.Exclude
	strahl.FilterDescendantsInstances = { figur, effekte }

	-- Kamera auf einer Kreisbahn um ziel. Steht etwas im Weg (Altar, Turm), kommt sie näher heran.
	local function umkreisen(ziel, winkel, abstand, hoehe)
		local versatz = Vector3.new(math.cos(vorneWinkel + winkel) * abstand, hoehe, math.sin(vorneWinkel + winkel) * abstand)
		local treffer = workspace:Raycast(ziel, versatz, strahl)
		if treffer then
			versatz = versatz.Unit * math.max(1.5, treffer.Distance - 0.6)
		end
		return CFrame.lookAt(ziel + versatz, ziel)
	end

	local function schritt(t)
		local s = t - blitz
		local m = wurzel.Position
		local gesicht = if kopf and kopf.Parent then kopf.Position else m + Vector3.new(0, 1.5, 0)
		local cf, sicht, beben
		if t < 1.1 then
			-- heranstürzen bis kurz vor das Gesicht
			local x = weich(anteil(t, 0, 1.1))
			cf = altCF:Lerp(umkreisen(gesicht, 0, 2.3, 0.1), x)
			sicht = mischen(altSicht, 38, x)
			beben = 0
		elseif s < 0 then
			-- in einer Spirale aus der Figur heraus
			local x = anteil(t, 1.1, blitz - 0.45)
			local z = weich(x)
			local sog = weich(anteil(t, blitz - 0.45, blitz)) -- kurz vor dem Blitz zieht es die Kamera an
			local abstand = mischen(2.3, 19, z) * (1 - sog * 0.5)
			cf = umkreisen(gesicht:Lerp(m, z), -z * TAU * 1.35, abstand, mischen(0.1, 6.5, math.sin(z * math.pi * 0.75)))
			sicht = mischen(38, 72, z) - sog * 26
			beben = x * x * 0.1 + sog * 0.35
		else
			-- nach dem Blitz: von unten auf die verwandelte Figur, erst schnell weg, dann langsam kreisen
			local x = raus(anteil(s, 0, 0.7))
			local abstand = mischen(6, 13.5, x) + s * 0.5
			cf = umkreisen(m + Vector3.new(0, 0.8, 0), 0.5 - s * 0.16, abstand, mischen(-1.5, -2.6, x) + s * 0.9)
			sicht = mischen(108, 62, raus(anteil(s, 0, 0.9)))
			beben = 0.8 * math.exp(-s * 3.2)
		end
		if beben > 0.001 then
			local z = t * 21
			cf *= CFrame.new(math.noise(z, 0) * beben, math.noise(0, z) * beben, 0) * CFrame.Angles(0, 0, math.noise(z, z) * beben * 0.12)
		end
		kamera.CFrame = cf
		kamera.FieldOfView = sicht

		local laden = weich(anteil(t, 0.3, blitz - 0.3))
		local vorbei = weich(anteil(s, 0.2, 2))
		spieler:SetAttribute("SzenenNacht", weich(anteil(t, 0.7, 3))) -- TagNacht.client.luau macht es dunkel
		local lila = if s < 0 then laden else 1 - vorbei * 0.65
		ton.TintColor = WEISS:Lerp(Color3.fromRGB(196, 150, 255), lila * 0.75)
		ton.Brightness = if s < 0 then -0.05 * laden else 0.22 * math.exp(-s * 3)
		ton.Contrast = 0.1 * lila
		ton.Saturation = 0.18 * lila
		glanz.Intensity = if s < 0 then laden * 0.15 else mischen(1.4, 0.15, raus(anteil(s, 0, 1.2)))
		unscharf.Size = if s < 0 then 10 * weich(anteil(t, 0.2, 0.8)) * (1 - anteil(t, 0.9, 1.5)) else 26 * math.exp(-s * 5)
		licht.BackgroundTransparency = if s < 0 then 1 - 0.35 * anteil(t, blitz - 0.12, blitz) else mischen(0.04, 1, raus(anteil(s, 0.06, 0.85)))

		local balken = 0.105 * weich(anteil(t, 0, 0.6)) * (1 - weich(anteil(t, dauer - 0.35, dauer)))
		balkenOben.Size = UDim2.fromScale(1, balken)
		balkenUnten.Size = UDim2.fromScale(1, balken)

		-- Schrift knallt herein und schwebt dann weg
		local gehen = weich(anteil(t, dauer - 1.3, dauer - 0.7))
		local a = anteil(s, 0.45, 0.8)
		titel.Text.TextTransparency = math.max(1 - a, gehen)
		titel.Rand.Transparency = titel.Text.TextTransparency
		titel.Groesse.Scale = mischen(2.6, 1, raus(a)) + gehen * 0.4 + math.max(0, s - 0.8) * 0.012
		local b = anteil(s, 1.1, 1.6)
		unter.Text.TextTransparency = math.max(1 - b, gehen)
		unter.Rand.Transparency = unter.Text.TextTransparency
		unter.Groesse.Scale = mischen(0.7, 1, raus(b))
		vorhang.BackgroundTransparency = 1 - weich(anteil(t, dauer - 0.6, dauer - 0.15))
	end

	local function aufraeumen()
		spieler:SetAttribute("SzenenNacht", nil)
		schildNeu:Disconnect()
		ton:Destroy()
		unscharf:Destroy()
		glanz:Destroy()
		for _, g in versteckt do
			if g.Parent then
				g.Enabled = true
			end
		end
		kamera.FieldOfView = altSicht
		kamera.CameraType = if altTyp == Enum.CameraType.Scriptable then Enum.CameraType.Custom else altTyp
		local humanoid = figur:FindFirstChildOfClass("Humanoid")
		if humanoid then
			kamera.CameraSubject = humanoid
		end
		-- der lila Vorhang geht am Start langsam auf
		balkenOben:Destroy()
		balkenUnten:Destroy()
		licht:Destroy()
		task.spawn(function()
			local beginn = os.clock()
			vorhang.BackgroundTransparency = 0
			-- erst ganz zu lassen: In dieser Zeit setzt der Server die Figur an den Start
			while os.clock() - beginn < 1.5 do
				vorhang.BackgroundTransparency = weich(anteil(os.clock() - beginn, 0.75, 1.5))
				RunService.RenderStepped:Wait()
			end
			gui:Destroy()
		end)
	end
	return schritt, aufraeumen
end

----------------------------------------------------------------------
-- Abspielen
----------------------------------------------------------------------

local laufend = {} -- [Spieler] = Funktion, die die Szene sofort beendet

local function abspielen(werVerwandelt, daten)
	if laufend[werVerwandelt] then
		laufend[werVerwandelt]()
	end
	local figur = werVerwandelt.Character
	local wurzel = figur and figur:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return
	end
	local ich = werVerwandelt == spieler
	if not ich and (wurzel.Position - workspace.CurrentCamera.CFrame.Position).Magnitude > SICHTWEITE then
		return
	end

	local weltSchritt, weltWeg, start, effekte = weltBauen(figur, wurzel, daten)
	local regieSchritt, regieWeg
	if ich then
		regieSchritt, regieWeg = regieBauen(figur, wurzel, daten, start, effekte)
		spieler:SetAttribute("VerwandlungTon", "Laden") -- Sounds.client.luau hört darauf
	end

	local verbindung
	local fertig = false
	local function beenden(abbruch)
		if fertig then
			return
		end
		fertig = true
		laufend[werVerwandelt] = nil
		verbindung:Disconnect()
		weltWeg(abbruch)
		if regieWeg then
			regieWeg()
			spieler:SetAttribute("VerwandlungTon", nil)
		end
	end
	laufend[werVerwandelt] = function()
		beenden(true)
	end

	local beginn = os.clock()
	verbindung = RunService.RenderStepped:Connect(function()
		local t = os.clock() - beginn
		if t >= daten.Dauer or not wurzel.Parent then
			beenden(false)
			return
		end
		-- Geht in der Szene etwas schief, darf die Kamera nicht hängen bleiben
		local ok, fehler = pcall(function()
			weltSchritt(t)
			if regieSchritt then
				regieSchritt(t)
			end
		end)
		if ok then
			if ich and t >= daten.Blitz and spieler:GetAttribute("VerwandlungTon") == "Laden" then
				spieler:SetAttribute("VerwandlungTon", "Blitz")
			end
		else
			warn("[Verwandlung] abgebrochen: " .. tostring(fehler))
			beenden(true)
		end
	end)
end

verwandlungEvent.OnClientEvent:Connect(function(werVerwandelt, daten)
	if typeof(werVerwandelt) ~= "Instance" or type(daten) ~= "table" then
		return
	end
	if daten.Abbruch then
		if laufend[werVerwandelt] then
			laufend[werVerwandelt]()
		end
		return
	end
	abspielen(werVerwandelt, daten)
end)
