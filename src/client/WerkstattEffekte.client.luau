-- WerkstattEffekte (Client): die Animationen in der Werkstatt.
--
-- Die Teile baut der Server (src/server/Werkstatt.luau). Dieses Skript lässt sie lebendig
-- werden, passend zu dem, was gerade passiert (Attribut WerkbankPhase am Spieler):
--   Schmelzofen:  Glut flackert und wird mit jedem Tipp heller, Feuer und Funken, Rauch aus dem
--                 Schornstein, der Blasebalg drückt sich bei jedem Tipp zusammen und pustet.
--   Formpresse:   Die Platte fährt herunter, solange du gedrückt hältst, das Handrad dreht sich,
--                 Funken und Dampf sprühen, der glühende Klumpen wird zum Ziegel.
--   Kühlbecken:   Die Ziegel tauchen zischend ins Wasser, Dampf und Blasen steigen auf,
--                 die Ziegel kühlen von glühend orange zu ihrer Steinfarbe ab.
--   Veredelung:   Polieren: Das Schleifrad rast, Funken fliegen, der Ziegel glänzt immer mehr.
--                 Verzaubern: Der Zauberkreis leuchtet, der Ziegel schwebt und dreht sich,
--                 Kristalle kreisen, Magie-Funken steigen auf.
-- Dazu fliegt der glühende Ziegel von einer Station zur nächsten, und die Station, die
-- gerade dran ist, leuchtet mit "Hier weiter!".
--
-- Die Animationen laufen nur auf deinem Bildschirm (das Spiel ist für einen Spieler gedacht).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local spiel = require(script.Parent.WerkstattZustand)

local spieler = Players.LocalPlayer
local inventar = spieler:WaitForChild("Inventar")

local GLUT = Color3.fromRGB(255, 120, 40)
local GLUT_HELL = Color3.fromRGB(255, 200, 90)
local DUNKELROT = Color3.fromRGB(90, 30, 15)
local LILA = Color3.fromRGB(190, 120, 255)

----------------------------------------------------------------------
-- Die Stationen finden
----------------------------------------------------------------------

local function stationModell(id)
	for _, werkbank in CollectionService:GetTagged(GameConfig.Tags.Werkbank) do
		if werkbank:GetAttribute("Station") == id then
			return werkbank
		end
	end
	return nil
end

-- Jedes Teil merkt sich seine Ausgangslage, damit wir es davon aus bewegen können
local ursprung = {} -- [Teil] = { CFrame = ..., Size = ... }
local function start(t)
	if not ursprung[t] then
		ursprung[t] = { CFrame = t.CFrame, Size = t.Size }
	end
	return ursprung[t]
end

-- Ein Teil einer Station (oder nil, wenn es noch nicht geladen ist)
local function teil(stationId, name)
	local m = stationModell(stationId)
	return m and m:FindFirstChild(name)
end

local function partikel(t, name)
	return t and t:FindFirstChild(name)
end

----------------------------------------------------------------------
-- "Hier weiter!": Die Station, die dran ist, leuchtet
----------------------------------------------------------------------

local markierungen = {} -- [Station-Id] = { Highlight, Billboard }

local function markierungFuer(stationId)
	local m = stationModell(stationId)
	if not m or not m.PrimaryPart then
		return nil
	end
	local vorhanden = markierungen[stationId]
	if vorhanden and vorhanden.Highlight.Parent == m then
		return vorhanden
	end
	local station = GameConfig.station(stationId)

	local leuchten = Instance.new("Highlight")
	leuchten.Name = "HierWeiter"
	leuchten.FillColor = station.Farbe
	leuchten.OutlineColor = station.Farbe:Lerp(Color3.new(1, 1, 1), 0.4)
	leuchten.DepthMode = Enum.HighlightDepthMode.Occluded
	leuchten.Enabled = false
	leuchten.Parent = m

	local schild = Instance.new("BillboardGui")
	schild.Name = "HierWeiter"
	schild.Size = UDim2.fromScale(6, 2)
	schild.StudsOffset = Vector3.new(0, 4.5, 0)
	schild.AlwaysOnTop = true
	schild.MaxDistance = 120
	schild.Enabled = false
	schild.Parent = m.PrimaryPart
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Text = "▼ Hier weiter! ▼"
	text.TextScaled = true
	text.Font = Enum.Font.GothamBlack
	text.TextColor3 = station.Farbe:Lerp(Color3.new(1, 1, 1), 0.3)
	text.TextStrokeTransparency = 0
	text.Parent = schild

	markierungen[stationId] = { Highlight = leuchten, Billboard = schild }
	return markierungen[stationId]
end

local function steineDabei()
	local summe = 0
	for _, art in GameConfig.Steinarten do
		local wert = inventar:FindFirstChild(art.Id)
		summe += if wert then wert.Value else 0
	end
	return summe
end

-- Welche Stationen sind gerade dran?
local function stationenDran(phase)
	if phase == nil then
		return if steineDabei() > 0 then { Ofen = true } else {}
	elseif phase == "Schmelzen" then
		return { Ofen = true }
	elseif phase == "Formen" then
		return { Presse = true }
	elseif phase == "Fertig" then
		local dran = { Kuehlbecken = true }
		for _, veredelung in GameConfig.Verarbeitung.Veredelungen do
			if spieler:GetAttribute("Kann_" .. veredelung.Id) then
				dran.Veredelung = true
			end
		end
		return dran
	end
	return {}
end

local function markierungenAktualisieren(phase, t)
	local dran = stationenDran(phase)
	for _, station in GameConfig.Werkstatt.Stationen do
		local mark = markierungFuer(station.Id)
		if mark then
			local an = dran[station.Id] == true and spiel.Station ~= station.Id
			mark.Highlight.Enabled = an
			mark.Billboard.Enabled = an
			if an then
				local puls = 0.5 + 0.5 * math.sin(t * 4)
				mark.Highlight.FillTransparency = 0.75 + 0.15 * puls
				mark.Highlight.OutlineTransparency = 0.3 * puls
				mark.Billboard.StudsOffset = Vector3.new(0, 4.5 + 0.4 * puls, 0)
			end
		end
	end
end

----------------------------------------------------------------------
-- Ein glühender Ziegel fliegt von einer Station zur nächsten
----------------------------------------------------------------------

local function flug(von, nach, farbe)
	if not von or not nach then
		return
	end
	local ziegel = Instance.new("Part")
	ziegel.Name = "FliegenderZiegel"
	ziegel.Size = Vector3.new(1.2, 0.7, 2.4)
	ziegel.Anchored = true
	ziegel.CanCollide = false
	ziegel.CanQuery = false
	ziegel.CanTouch = false
	ziegel.Material = Enum.Material.Neon
	ziegel.Color = farbe
	ziegel.Parent = workspace
	local licht = Instance.new("PointLight")
	licht.Color = farbe
	licht.Range = 10
	licht.Brightness = 2
	licht.Parent = ziegel
	local spur = Instance.new("ParticleEmitter")
	spur.Color = ColorSequence.new(farbe)
	spur.LightEmission = 1
	spur.Size = NumberSequence.new(0.4, 0)
	spur.Lifetime = NumberRange.new(0.3, 0.5)
	spur.Speed = NumberRange.new(0, 1)
	spur.Rate = 60
	spur.Parent = ziegel

	local a, b = von.Position, nach.Position
	local dauer = 0.9
	local beginn = os.clock()
	task.spawn(function()
		while true do
			local x = math.min(1, (os.clock() - beginn) / dauer)
			local weich = x * x * (3 - 2 * x) -- sanft anfahren und abbremsen
			local hoehe = math.sin(x * math.pi) * 6 -- im Bogen durch die Luft
			ziegel.CFrame = CFrame.new(a:Lerp(b, weich) + Vector3.new(0, hoehe, 0)) * CFrame.Angles(x * 6, x * 4, 0)
			if x >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		spur.Rate = 0
		ziegel.Transparency = 1
		task.delay(0.6, function()
			ziegel:Destroy()
		end)
	end)
end

----------------------------------------------------------------------
-- Die Stationen animieren
----------------------------------------------------------------------

local function phaseInfo()
	local start = spieler:GetAttribute("WerkbankPhaseStart") or 0
	local dauer = spieler:GetAttribute("WerkbankPhaseDauer") or 0
	local seit = workspace:GetServerTimeNow() - start
	return {
		Phase = spieler:GetAttribute("WerkbankPhase"),
		Art = GameConfig.steinart(spieler:GetAttribute("WerkbankArt") or ""),
		Seit = seit,
		Anteil = if dauer > 0 then math.clamp(seit / dauer, 0, 1) else 1,
	}
end

local function artFarbe(z)
	return if z.Art then z.Art.Farbe else Color3.fromRGB(150, 145, 135)
end

local letzterTipp = 0
local pressen = 0 -- 0 = Platte oben, 1 = ganz unten (weich nachgezogen)
local handradWinkel = 0
local radWinkel = 0
local radTempo = 0
local kreisWinkel = 0

local function ofen(z, t)
	local glut = teil("Ofen", "Glut")
	if not glut then
		return
	end
	local aktiv = z.Phase == "Schmelzen"
	local hitze = if aktiv then math.max(0.2, spiel.Hitze) else (if z.Phase then 0.12 else 0.05)
	local flackern = 0.85 + 0.3 * math.noise(t * 6, 0.5)

	glut.Color = DUNKELROT:Lerp(GLUT_HELL, hitze)
	local licht = glut:FindFirstChild("Licht")
	if licht then
		licht.Brightness = (0.3 + 4 * hitze) * flackern
		licht.Range = 8 + 10 * hitze
	end
	local feuer = glut:FindFirstChild("Feuer")
	if feuer then
		feuer.Enabled = aktiv
		feuer.Size = 2 + 6 * hitze
		feuer.Heat = 4 + 10 * hitze
	end
	local funken = partikel(glut, "Funken")
	if funken then
		funken.Rate = if aktiv then 4 + 50 * hitze else 0
	end
	local rauch = partikel(teil("Ofen", "Rauchquelle"), "Rauch")
	if rauch then
		rauch.Rate = if aktiv then 3 + 10 * hitze elseif z.Phase then 1 else 0
	end

	-- Der Stein im Ofen glüht, je weiter er geschmolzen ist, und wird kleiner
	local stein = teil("Ofen", "Stein")
	if stein then
		local s = start(stein)
		stein.Transparency = if aktiv then 0 else 1
		if aktiv then
			local geschmolzen = spiel.Fortschritt
			stein.Color = artFarbe(z):Lerp(GLUT, math.min(1, geschmolzen * 1.5))
			stein.Material = if geschmolzen > 0.4 then Enum.Material.Neon else Enum.Material.Slate
			local wackeln = 1 + 0.04 * math.sin(t * 9)
			stein.Size = s.Size * (1 - 0.35 * geschmolzen) * wackeln
		end
	end

	-- Der Blasebalg drückt sich bei jedem Tipp zusammen
	local leder = teil("Ofen", "BlasebalgLeder")
	local oben = teil("Ofen", "BlasebalgOben")
	local griff = teil("Ofen", "BlasebalgGriff")
	if leder and oben and griff then
		local l, o, g = start(leder), start(oben), start(griff)
		local druck = math.clamp(1 - (os.clock() - spiel.LetzterTipp) / 0.25, 0, 1)
		druck = druck * druck
		local weg = l.Size.Y * 0.55 * druck
		leder.Size = l.Size - Vector3.new(0, weg, 0)
		leder.CFrame = l.CFrame * CFrame.new(0, -weg / 2, 0)
		oben.CFrame = o.CFrame * CFrame.new(0, -weg, 0)
		griff.CFrame = g.CFrame * CFrame.new(0, -weg, 0)
	end

	-- Bei jedem neuen Tipp: ein Luftstoß und ein Schwall Funken
	if spiel.LetzterTipp ~= letzterTipp then
		letzterTipp = spiel.LetzterTipp
		local luft = partikel(teil("Ofen", "Duese"), "Luft")
		if luft then
			luft:Emit(6)
		end
		if funken then
			funken:Emit(6)
		end
	end
end

local function presse(z, t, dt)
	local platte = teil("Presse", "Pressplatte")
	if not platte then
		return
	end
	local aktiv = z.Phase == "Formen"
	local ziel = if aktiv then (if spiel.Gehalten then 1 else 0.12) else 0
	pressen += (ziel - pressen) * math.min(1, dt * 7)

	local p = start(platte)
	local weg = 4 * pressen
	local zittern = if aktiv and spiel.Gehalten then 0.04 * math.sin(t * 60) else 0
	platte.CFrame = p.CFrame * CFrame.new(zittern, -weg, 0)

	local spindel = teil("Presse", "Spindel")
	if spindel then
		local s = start(spindel)
		spindel.Size = s.Size + Vector3.new(0, weg, 0)
		spindel.CFrame = s.CFrame * CFrame.new(0, -weg / 2, 0)
	end
	local handrad = teil("Presse", "Handrad")
	if handrad then
		handradWinkel += dt * (if aktiv and spiel.Gehalten then 5 else 0)
		handrad.CFrame = start(handrad).CFrame * CFrame.Angles(handradWinkel, 0, 0)
	end

	-- Der glühende Klumpen wird beim Pressen flach und lang wie ein Ziegel
	local ziegel = teil("Presse", "Ziegel")
	if ziegel then
		local s = start(ziegel)
		ziegel.Transparency = if aktiv then 0 else 1
		if aktiv then
			local f = spiel.Fortschritt
			local klumpen = Vector3.new(1.6, 1.3, 1.6)
			ziegel.Size = klumpen:Lerp(s.Size, f)
			ziegel.CFrame = s.CFrame * CFrame.new(0, (ziegel.Size.Y - s.Size.Y) / 2, 0)
			ziegel.Color = GLUT:Lerp(GLUT_HELL, 0.3 + 0.3 * math.sin(t * 5))
		end
		local licht = ziegel:FindFirstChild("Licht")
		if licht then
			licht.Brightness = if aktiv then 2 + pressen else 0
		end
		local funken = partikel(ziegel, "Funken")
		if funken then
			funken.Rate = if aktiv and spiel.Gehalten then 45 else 0
		end
		local dampf = partikel(ziegel, "Dampf")
		if dampf then
			dampf.Rate = if aktiv and spiel.Gehalten then 10 else 0
		end
	end
end

local function kuehlbecken(z, t)
	local wasser = teil("Kuehlbecken", "Wasser")
	if not wasser then
		return
	end
	local kuehlt = z.Phase == "Abkuehlen"
	local fertig = z.Phase == "Fertig"
	local w = start(wasser)
	wasser.CFrame = w.CFrame * CFrame.new(0, 0.06 * math.sin(t * 2), 0)
	local warm = if kuehlt then 1 - z.Anteil else 0
	wasser.Color = Color3.fromRGB(60, 130, 190):Lerp(Color3.fromRGB(180, 150, 140), 0.35 * warm)

	local dampf = partikel(wasser, "Dampf")
	if dampf then
		dampf.Rate = if kuehlt then 4 + 40 * warm elseif fertig then 1 else 0
	end
	local blasen = partikel(wasser, "Blasen")
	if blasen then
		blasen.Rate = if kuehlt then 30 * warm else 0
	end

	for nummer = 1, 3 do
		local ziegel = teil("Kuehlbecken", "Ziegel" .. nummer)
		if ziegel then
			local s = start(ziegel)
			ziegel.Transparency = if kuehlt or fertig then 0 else 1
			if kuehlt then
				-- In der ersten Sekunde tauchen die Ziegel nacheinander ein
				local eintauchen = math.clamp(1 - (z.Seit - nummer * 0.15) / 0.6, 0, 1)
				ziegel.CFrame = s.CFrame * CFrame.new(0, 1.8 * eintauchen, 0)
				ziegel.Color = GLUT:Lerp(artFarbe(z), z.Anteil)
				ziegel.Material = if z.Anteil < 0.6 then Enum.Material.Neon else Enum.Material.Slate
			elseif fertig then
				-- Fertig: Die Ziegel liegen auf dem Rand und warten
				ziegel.CFrame = s.CFrame * CFrame.new(0, 1.6 + 0.08 * math.sin(t * 3 + nummer), 0)
				ziegel.Color = artFarbe(z)
				ziegel.Material = Enum.Material.Slate
			end
		end
	end
end

local function veredelung(z, t, dt)
	local poliert = z.Phase == "Poliert"
	local verzaubert = z.Phase == "Verzaubert"

	-- Polieren: Das Schleifrad dreht sich schnell, Funken fliegen, der Ziegel glänzt
	local rad = teil("Veredelung", "Schleifrad")
	if rad then
		radTempo += ((if poliert then 18 else 0) - radTempo) * math.min(1, dt * 2)
		radWinkel += radTempo * dt
		rad.CFrame = start(rad).CFrame * CFrame.Angles(radWinkel, 0, 0)
		local funken = partikel(rad, "Funken")
		if funken then
			funken.Rate = if poliert then 70 else 0
		end
	end
	local polierZiegel = teil("Veredelung", "PolierZiegel")
	if polierZiegel then
		local s = start(polierZiegel)
		polierZiegel.Transparency = if poliert then 0 else 1
		if poliert then
			polierZiegel.Color = artFarbe(z)
			polierZiegel.Reflectance = 0.6 * z.Anteil
			polierZiegel.CFrame = s.CFrame * CFrame.new(0, 0, 0.12 * math.sin(t * 18))
		end
	end

	-- Verzaubern: Kreis leuchtet, Ziegel schwebt und dreht sich, Kristalle kreisen
	local kreis = teil("Veredelung", "Zauberkreis")
	if kreis then
		local k = start(kreis)
		kreisWinkel += dt * (if verzaubert then 2.5 else 0.3)
		kreis.CFrame = k.CFrame * CFrame.Angles(kreisWinkel, 0, 0)
		kreis.Transparency = if verzaubert then 0.25 + 0.2 * math.sin(t * 4) else 0.75
		local licht = kreis:FindFirstChild("Licht")
		if licht then
			licht.Brightness = if verzaubert then 3 + math.sin(t * 5) else 0.3
		end
		local magie = partikel(kreis, "Magie")
		if magie then
			magie.Rate = if verzaubert then 45 else 2
		end

		local mitte = k.CFrame.Position
		for nummer = 1, 3 do
			local kristall = teil("Veredelung", "Kristall" .. nummer)
			if kristall then
				local winkel = kreisWinkel * 1.5 + nummer * math.pi * 2 / 3
				local radius = if verzaubert then 1.8 else 1.4
				local hoehe = 1 + 0.3 * math.sin(t * 3 + nummer)
				kristall.CFrame = CFrame.new(mitte + Vector3.new(math.cos(winkel) * radius, hoehe, math.sin(winkel) * radius))
					* CFrame.Angles(0, winkel * 2, 0)
				kristall.Transparency = if verzaubert then 0.1 else 0.5
			end
		end
	end
	local schwebe = teil("Veredelung", "Schwebeziegel")
	if schwebe then
		local s = start(schwebe)
		schwebe.Transparency = if verzaubert then 0 else 1
		if verzaubert then
			schwebe.CFrame = s.CFrame * CFrame.new(0, 0.4 * math.sin(t * 2), 0) * CFrame.Angles(0, t * 1.5, 0)
			schwebe.Color = artFarbe(z):Lerp(LILA, 0.6 * z.Anteil)
			schwebe.Material = if z.Anteil > 0.5 then Enum.Material.Neon else Enum.Material.Slate
		end
		local funkeln = schwebe:FindFirstChild("Funkeln")
		if funkeln then
			funkeln.Enabled = verzaubert
		end
	end
end

----------------------------------------------------------------------
-- Wenn ein Schritt fertig ist: Ziegel fliegt weiter, ein Schwall Funken
----------------------------------------------------------------------

local letztePhase = spieler:GetAttribute("WerkbankPhase")

local function phaseGewechselt(alt, neu)
	local farbe = GLUT
	if alt == "Schmelzen" and neu == "Formen" then
		local funken = partikel(teil("Ofen", "Glut"), "Funken")
		if funken then
			funken:Emit(40)
		end
		flug(teil("Ofen", "Stein") or teil("Ofen", "Glut"), teil("Presse", "Ziegel"), farbe)
	elseif alt == "Formen" and neu == "Abkuehlen" then
		local funken = partikel(teil("Presse", "Ziegel"), "Funken")
		if funken then
			funken:Emit(40)
		end
		flug(teil("Presse", "Ziegel"), teil("Kuehlbecken", "Ziegel2"), farbe)
		-- Zischen: eine große Dampfwolke, sobald der Ziegel im Wasser ist
		task.delay(0.9, function()
			local dampf = partikel(teil("Kuehlbecken", "Wasser"), "Dampf")
			if dampf then
				dampf:Emit(60)
			end
		end)
	elseif neu == "Poliert" or neu == "Verzaubert" then
		local z = phaseInfo()
		local ziel = if neu == "Poliert" then teil("Veredelung", "PolierZiegel") else teil("Veredelung", "Schwebeziegel")
		flug(teil("Kuehlbecken", "Ziegel2"), ziel, artFarbe(z))
	elseif (alt == "Poliert" or alt == "Verzaubert") and neu == nil then
		local magie = partikel(teil("Veredelung", "Zauberkreis"), "Magie")
		if magie then
			magie:Emit(60)
		end
		local funken = partikel(teil("Veredelung", "Schleifrad"), "Funken")
		if funken and alt == "Poliert" then
			funken:Emit(60)
		end
	end
end

----------------------------------------------------------------------
-- Jedes Bild
----------------------------------------------------------------------

RunService.RenderStepped:Connect(function(dt)
	local t = os.clock()
	local z = phaseInfo()
	if z.Phase ~= letztePhase then
		phaseGewechselt(letztePhase, z.Phase)
		letztePhase = z.Phase
	end

	-- Nur rechnen, wenn die Werkstatt in der Nähe ist (spart Leistung, wenn man in der Grube ist)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	local mitte = GameConfig.Zonen.Verarbeitung.Position
	if wurzel and (wurzel.Position - mitte).Magnitude > 250 then
		return
	end

	ofen(z, t)
	presse(z, t, dt)
	kuehlbecken(z, t)
	veredelung(z, t, dt)
	markierungenAktualisieren(z.Phase, t)
end)
