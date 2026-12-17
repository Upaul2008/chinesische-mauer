-- TestModus (Client): das Cheat-Fenster zum schnellen Ausprobieren.
--
-- Öffnen: Taste P oder der Knopf "TEST" am linken Rand (geht auch auf Handy und Tablet).
-- Den Knopf sieht nur, wer cheaten darf: in Roblox Studio jeder, im echten Spiel nur der
-- Besitzer des Spiels. Das entscheidet der Server (src/server/TestModus.server.luau) und
-- setzt dafür das Attribut "TestModus" am Spieler.
--
-- Die meisten Befehle führt der Server aus (Liste: TestBefehleKern.luau und
-- TestBefehleExtras.luau). Nur das Bewegen läuft hier im Client, weil die eigene
-- Spielfigur vom Client gesteuert wird:
--   G = schnell laufen an/aus
--   F = fliegen an/aus   (W/A/S/D oder Stick = Richtung, Leertaste = hoch, Q = runter,
--                          auf dem Handy mit den Knöpfen "Hoch" und "Runter")
--   Durch Wände gehen, Super-Sprung: nur im Fenster

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local TestModusConfig = require(ReplicatedStorage.Shared.TestModusConfig)

local spieler = Players.LocalPlayer
local kamera = workspace.CurrentCamera

-- Warten, bis der Server sagt: dieser Spieler darf. Sonst passiert hier gar nichts.
if not spieler:GetAttribute("TestModus") then
	spieler:GetAttributeChangedSignal("TestModus"):Wait()
end

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(TestModusConfig.Remote)

----------------------------------------------------------------------
-- Farben und kleine Bau-Helfer
----------------------------------------------------------------------

local DUNKEL = Color3.fromRGB(40, 35, 30)
local MITTEL = Color3.fromRGB(62, 54, 47)
local HELL = Color3.fromRGB(235, 230, 220)
local GRAU = Color3.fromRGB(170, 160, 150)
local ROT = Color3.fromRGB(185, 50, 40)
local GOLD = Color3.fromRGB(240, 195, 80)
local GRUEN = Color3.fromRGB(70, 150, 70)
local AUS = Color3.fromRGB(90, 85, 80)

local function ecke(objekt, radius)
	local e = Instance.new("UICorner")
	e.CornerRadius = UDim.new(0, radius or 6)
	e.Parent = objekt
end

local function text(eltern, inhalt, groesse, farbe, schrift)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = inhalt
	label.TextSize = groesse or 15
	label.TextColor3 = farbe or HELL
	label.Font = schrift or Enum.Font.Gotham
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.Parent = eltern
	return label
end

local function knopf(eltern, inhalt, farbe)
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = farbe or MITTEL
	b.Text = inhalt
	b.TextColor3 = HELL
	b.TextSize = 14
	b.Font = Enum.Font.GothamBold
	b.AutoButtonColor = true
	b.TextWrapped = true
	b.Parent = eltern
	ecke(b, 5)
	return b
end

----------------------------------------------------------------------
-- Bildschirm: Knopf am Rand und das Fenster
----------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "TestModus"
gui.ResetOnSpawn = false
gui.DisplayOrder = 50 -- über den anderen Fenstern
gui.Parent = spieler:WaitForChild("PlayerGui")

local oeffnenKnopf = knopf(gui, "TEST (P)", ROT)
oeffnenKnopf.Size = UDim2.fromOffset(78, 34)
-- Oben links unter "Zum Bauende", damit er den Auftragskasten links nicht verdeckt
oeffnenKnopf.Position = UDim2.fromOffset(12, 54)

local fenster = Instance.new("Frame")
fenster.Name = "Fenster"
fenster.Size = UDim2.fromOffset(600, 440)
fenster.AnchorPoint = Vector2.new(0.5, 0.5)
fenster.Position = UDim2.fromScale(0.5, 0.5)
fenster.BackgroundColor3 = DUNKEL
fenster.Visible = false
fenster.Active = true
fenster.Parent = gui
ecke(fenster, 10)

local rand = Instance.new("UIStroke")
rand.Color = ROT
rand.Thickness = 2
rand.Parent = fenster

-- Kleinere Bildschirme (Handy): Fenster passend schrumpfen
local skala = Instance.new("UIScale")
skala.Parent = fenster
local function skalaAnpassen()
	local platz = kamera.ViewportSize
	skala.Scale = math.clamp(math.min((platz.X - 20) / 600, (platz.Y - 20) / 440), 0.45, 1)
end
kamera:GetPropertyChangedSignal("ViewportSize"):Connect(skalaAnpassen)
skalaAnpassen()

local titel = text(fenster, "Test-Modus  –  alles cheaten (nur du siehst das)", 18, GOLD, Enum.Font.GothamBold)
titel.Size = UDim2.new(1, -60, 0, 36)
titel.Position = UDim2.fromOffset(14, 4)

local schliessen = knopf(fenster, "X", ROT)
schliessen.Size = UDim2.fromOffset(30, 30)
schliessen.Position = UDim2.new(1, -38, 0, 6)

-- Links: die Reiter
local reiterListe = Instance.new("ScrollingFrame")
reiterListe.Size = UDim2.new(0, 130, 1, -86)
reiterListe.Position = UDim2.fromOffset(10, 44)
reiterListe.BackgroundTransparency = 1
reiterListe.BorderSizePixel = 0
reiterListe.ScrollBarThickness = 4
reiterListe.AutomaticCanvasSize = Enum.AutomaticSize.Y
reiterListe.CanvasSize = UDim2.new()
reiterListe.Parent = fenster
local reiterLayout = Instance.new("UIListLayout")
reiterLayout.Padding = UDim.new(0, 4)
reiterLayout.SortOrder = Enum.SortOrder.LayoutOrder
reiterLayout.Parent = reiterListe

-- Rechts: die Befehle des gewählten Reiters
local befehlListe = Instance.new("ScrollingFrame")
befehlListe.Size = UDim2.new(1, -160, 1, -86)
befehlListe.Position = UDim2.fromOffset(150, 44)
befehlListe.BackgroundColor3 = Color3.fromRGB(30, 26, 22)
befehlListe.BorderSizePixel = 0
befehlListe.ScrollBarThickness = 6
befehlListe.AutomaticCanvasSize = Enum.AutomaticSize.Y
befehlListe.CanvasSize = UDim2.new()
befehlListe.Parent = fenster
ecke(befehlListe, 6)
local befehlLayout = Instance.new("UIListLayout")
befehlLayout.Padding = UDim.new(0, 6)
befehlLayout.SortOrder = Enum.SortOrder.LayoutOrder
befehlLayout.Parent = befehlListe
local befehlAbstand = Instance.new("UIPadding")
befehlAbstand.PaddingLeft = UDim.new(0, 8)
befehlAbstand.PaddingRight = UDim.new(0, 12)
befehlAbstand.PaddingTop = UDim.new(0, 8)
befehlAbstand.PaddingBottom = UDim.new(0, 8)
befehlAbstand.Parent = befehlListe

-- Unten: was zuletzt passiert ist
local status = text(fenster, "Wähle links einen Bereich.", 14, GRAU)
status.Size = UDim2.new(1, -24, 0, 34)
status.Position = UDim2.new(0, 12, 1, -40)

----------------------------------------------------------------------
-- Bewegen: schnell laufen, fliegen, durch Wände, Super-Sprung (alles im Client)
----------------------------------------------------------------------

local NORMAL_LAUFEN = 16
local SCHNELL_LAUFEN = 120
local NORMAL_FLIEGEN = 60
local SCHNELL_FLIEGEN = 250

local lokal = { Schnell = false, Fliegen = false, Noclip = false, Sprung = false }
local anker, schub, ausrichtung
local hochGedrueckt, runterGedrueckt = false, false

local function holeFigur()
	local figur = spieler.Character
	if not figur then
		return nil, nil
	end
	return figur:FindFirstChildOfClass("Humanoid"), figur:FindFirstChild("HumanoidRootPart")
end

local function laufTempoSetzen()
	local humanoid = holeFigur()
	if humanoid then
		humanoid.WalkSpeed = if lokal.Schnell then SCHNELL_LAUFEN else (spieler:GetAttribute("Laufen") or NORMAL_LAUFEN)
	end
end

local function sprungSetzen()
	local humanoid = holeFigur()
	if humanoid then
		humanoid.JumpHeight = if lokal.Sprung then 60 else 7.2
		humanoid.JumpPower = if lokal.Sprung then 150 else 50
	end
end

-- Knöpfe "Hoch" / "Runter" beim Fliegen (für Handy, gehen aber überall)
local flugKnoepfe = Instance.new("Frame")
flugKnoepfe.BackgroundTransparency = 1
flugKnoepfe.Size = UDim2.fromOffset(78, 86)
flugKnoepfe.AnchorPoint = Vector2.new(0, 0.5)
flugKnoepfe.Position = UDim2.new(0, 8, 0.42, 66)
flugKnoepfe.Visible = false
flugKnoepfe.Parent = gui
local hochKnopf = knopf(flugKnoepfe, "Hoch", MITTEL)
hochKnopf.Size = UDim2.fromOffset(78, 40)
local runterKnopf = knopf(flugKnoepfe, "Runter", MITTEL)
runterKnopf.Size = UDim2.fromOffset(78, 40)
runterKnopf.Position = UDim2.fromOffset(0, 46)
hochKnopf.MouseButton1Down:Connect(function()
	hochGedrueckt = true
end)
hochKnopf.MouseButton1Up:Connect(function()
	hochGedrueckt = false
end)
hochKnopf.MouseLeave:Connect(function()
	hochGedrueckt = false
end)
runterKnopf.MouseButton1Down:Connect(function()
	runterGedrueckt = true
end)
runterKnopf.MouseButton1Up:Connect(function()
	runterGedrueckt = false
end)
runterKnopf.MouseLeave:Connect(function()
	runterGedrueckt = false
end)

local function fliegenStoppen()
	lokal.Fliegen = false
	flugKnoepfe.Visible = false
	if anker then
		anker:Destroy() -- löscht auch Schub und Ausrichtung, weil sie im Anker liegen
		anker, schub, ausrichtung = nil, nil, nil
	end
	local humanoid = holeFigur()
	if humanoid then
		humanoid.PlatformStand = false
	end
end

local function fliegenStarten()
	local humanoid, wurzel = holeFigur()
	if not humanoid or not wurzel then
		return
	end
	lokal.Fliegen = true
	flugKnoepfe.Visible = true
	humanoid.PlatformStand = true

	anker = Instance.new("Attachment")
	anker.Name = "FliegenAnker"
	anker.Parent = wurzel

	schub = Instance.new("LinearVelocity")
	schub.Attachment0 = anker
	schub.MaxForce = math.huge
	schub.VectorVelocity = Vector3.zero
	schub.Parent = anker

	ausrichtung = Instance.new("AlignOrientation")
	ausrichtung.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ausrichtung.Attachment0 = anker
	ausrichtung.RigidityEnabled = true
	ausrichtung.Parent = anker
end

-- Durch Wände: gemerkte Teile, die vorher fest waren
local warFest = {}
local function noclipAus()
	for teil in warFest do
		if teil.Parent then
			teil.CanCollide = true
		end
	end
	warFest = {}
end

RunService.Stepped:Connect(function()
	if not lokal.Noclip or not spieler.Character then
		return
	end
	for _, teil in spieler.Character:GetDescendants() do
		if teil:IsA("BasePart") and teil.CanCollide then
			warFest[teil] = true
			teil.CanCollide = false
		end
	end
end)

-- Jedes Bild: beim Fliegen die Richtung berechnen
RunService.RenderStepped:Connect(function()
	if not lokal.Fliegen or not schub then
		return
	end
	local function gedrueckt(taste)
		return if UserInputService:IsKeyDown(taste) then 1 else 0
	end
	local blick = kamera.CFrame
	local richtung = blick.LookVector * (gedrueckt(Enum.KeyCode.W) - gedrueckt(Enum.KeyCode.S))
		+ blick.RightVector * (gedrueckt(Enum.KeyCode.D) - gedrueckt(Enum.KeyCode.A))
	-- Ohne Tastatur (Handy-Stick, Controller): die Richtung, in die die Figur laufen will
	local humanoid = holeFigur()
	if richtung.Magnitude < 0.01 and humanoid then
		richtung = humanoid.MoveDirection
	end
	local hoch = (if hochGedrueckt then 1 else 0) - (if runterGedrueckt then 1 else 0)
	hoch += gedrueckt(Enum.KeyCode.Space) - gedrueckt(Enum.KeyCode.Q)
	richtung += Vector3.yAxis * hoch

	local tempo = if lokal.Schnell then SCHNELL_FLIEGEN else NORMAL_FLIEGEN
	schub.VectorVelocity = if richtung.Magnitude > 0.01 then richtung.Unit * tempo else Vector3.zero

	local flacherBlick = Vector3.new(blick.LookVector.X, 0, blick.LookVector.Z)
	if flacherBlick.Magnitude > 0.01 then
		ausrichtung.CFrame = CFrame.lookAt(Vector3.zero, flacherBlick)
	end
end)

-- Nach dem Wiederbeleben: Tempo und Sprung behalten, Fliegen aus
spieler.CharacterAdded:Connect(function(figur)
	figur:WaitForChild("Humanoid")
	fliegenStoppen()
	warFest = {}
	laufTempoSetzen()
	sprungSetzen()
end)

-- Die Befehle, die nur der Client kennt (erscheinen im Reiter "Bewegen")
local LOKALE_BEFEHLE = {
	{ Id = "Lokal_Schnell", Name = "Schnell laufen (G)", Lokal = "Schnell", Text = "Auch beim Fliegen schneller." },
	{ Id = "Lokal_Fliegen", Name = "Fliegen (F)", Lokal = "Fliegen", Text = "W/A/S/D = Richtung, Leertaste = hoch, Q = runter. Auf dem Handy: Stick und die Knöpfe Hoch/Runter." },
	{ Id = "Lokal_Noclip", Name = "Durch Wände gehen", Lokal = "Noclip", Text = "Am besten zusammen mit Fliegen (sonst fällst du durch den Boden)." },
	{ Id = "Lokal_Sprung", Name = "Super-Sprung", Lokal = "Sprung" },
}

local lokalGeaendert = Instance.new("BindableEvent")

local function lokalUmschalten(name)
	local an = not lokal[name]
	if name == "Fliegen" then
		if an then
			fliegenStarten()
		else
			fliegenStoppen()
		end
	else
		lokal[name] = an
		if name == "Schnell" then
			laufTempoSetzen()
		elseif name == "Sprung" then
			sprungSetzen()
		elseif name == "Noclip" and not an then
			noclipAus()
		end
	end
	lokalGeaendert:Fire()
	return name .. ": " .. (if lokal[name] then "AN" else "aus")
end

----------------------------------------------------------------------
-- Die Befehlsliste anzeigen
----------------------------------------------------------------------

local befehle = {} -- vom Server + die lokalen
local kategorien = {}
local aktuelleKategorie = "Schnell"
local verbindungen = {} -- Signale der gerade gezeigten Zeilen (beim Neuzeichnen trennen)

local function statusSetzen(inhalt, gut)
	status.Text = inhalt
	status.TextColor3 = if gut == false then Color3.fromRGB(255, 120, 100) else GOLD
end

-- Einen Server-Befehl ausführen (im Hintergrund, damit das Fenster nicht hängt)
local function ausfuehren(befehl, zahl, optionId)
	statusSetzen("...", true)
	task.spawn(function()
		local ok, antwort = remote:InvokeServer("Ausfuehren", befehl.Id, zahl, optionId)
		statusSetzen(tostring(antwort or ""), ok)
	end)
end

-- Gefährliche Befehle: erst beim zweiten Druck innerhalb von 3 Sekunden
local function sicherheitsKlick(b, inhalt, danach)
	local wartet = false
	b.Activated:Connect(function()
		if not wartet then
			wartet = true
			b.Text = "Sicher? Nochmal!"
			b.BackgroundColor3 = ROT
			task.delay(3, function()
				if wartet then
					wartet = false
					b.Text = inhalt
					b.BackgroundColor3 = MITTEL
				end
			end)
			return
		end
		wartet = false
		b.Text = inhalt
		b.BackgroundColor3 = MITTEL
		danach()
	end)
end

local function zeileBauen(befehl, reihenfolge)
	local zeile = Instance.new("Frame")
	zeile.BackgroundColor3 = MITTEL
	zeile.Size = UDim2.new(1, 0, 0, 0)
	zeile.AutomaticSize = Enum.AutomaticSize.Y
	zeile.LayoutOrder = reihenfolge
	zeile.Parent = befehlListe
	ecke(zeile, 6)
	local innen = Instance.new("UIPadding")
	innen.PaddingLeft = UDim.new(0, 8)
	innen.PaddingRight = UDim.new(0, 8)
	innen.PaddingTop = UDim.new(0, 6)
	innen.PaddingBottom = UDim.new(0, 6)
	innen.Parent = zeile
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = zeile

	-- Oben: Name links, Zahlenfeld und Knopf rechts
	local kopf = Instance.new("Frame")
	kopf.BackgroundTransparency = 1
	kopf.Size = UDim2.new(1, 0, 0, 30)
	kopf.LayoutOrder = 1
	kopf.Parent = zeile

	local hatOptionen = type(befehl.Optionen) == "table" and #befehl.Optionen > 0
	local rechtsBreite = 0
	local zahlFeld = nil

	local function zahlLesen()
		return if zahlFeld then tonumber((zahlFeld.Text:gsub("[%.%s]", ""))) else nil
	end

	-- Hauptknopf (wenn es keine Options-Knöpfe gibt)
	if befehl.Schalter or befehl.Lokal then
		local b = knopf(kopf, "", AUS)
		b.Size = UDim2.fromOffset(70, 30)
		b.Position = UDim2.new(1, -70, 0, 0)
		rechtsBreite = 76
		local function zeigen()
			local an = if befehl.Lokal then lokal[befehl.Lokal] else spieler:GetAttribute(befehl.Schalter)
			b.Text = if an then "AN" else "aus"
			b.BackgroundColor3 = if an then GRUEN else AUS
		end
		zeigen()
		if befehl.Lokal then
			table.insert(verbindungen, lokalGeaendert.Event:Connect(zeigen))
			b.Activated:Connect(function()
				statusSetzen(lokalUmschalten(befehl.Lokal), true)
			end)
		else
			table.insert(verbindungen, spieler:GetAttributeChangedSignal(befehl.Schalter):Connect(zeigen))
			b.Activated:Connect(function()
				ausfuehren(befehl, nil, nil)
			end)
		end
	elseif not hatOptionen then
		local b = knopf(kopf, "Los", GRUEN)
		b.Size = UDim2.fromOffset(70, 30)
		b.Position = UDim2.new(1, -70, 0, 0)
		rechtsBreite = 76
		if befehl.Gefaehrlich then
			b.BackgroundColor3 = MITTEL
			b.Text = "Los"
			sicherheitsKlick(b, "Los", function()
				ausfuehren(befehl, zahlLesen(), nil)
			end)
		else
			b.Activated:Connect(function()
				ausfuehren(befehl, zahlLesen(), nil)
			end)
		end
	end

	if befehl.Zahl ~= nil then
		zahlFeld = Instance.new("TextBox")
		zahlFeld.Size = UDim2.fromOffset(100, 30)
		zahlFeld.Position = UDim2.new(1, -rechtsBreite - 100, 0, 0)
		zahlFeld.BackgroundColor3 = Color3.fromRGB(25, 22, 19)
		zahlFeld.TextColor3 = HELL
		zahlFeld.Font = Enum.Font.GothamBold
		zahlFeld.TextSize = 15
		zahlFeld.ClearTextOnFocus = false
		zahlFeld.Text = tostring(befehl.Zahl)
		zahlFeld.Parent = kopf
		ecke(zahlFeld, 5)
		rechtsBreite += 106
	end

	local name = text(kopf, befehl.Name, 15, HELL, Enum.Font.GothamBold)
	name.Size = UDim2.new(1, -rechtsBreite - 4, 1, 0)
	name.TextYAlignment = Enum.TextYAlignment.Center
	name.TextTruncate = Enum.TextTruncate.AtEnd

	if befehl.Text then
		local erklaerung = text(zeile, befehl.Text, 13, GRAU)
		erklaerung.Size = UDim2.new(1, 0, 0, 0)
		erklaerung.AutomaticSize = Enum.AutomaticSize.Y
		erklaerung.LayoutOrder = 2
	end

	-- Ein Knopf pro Option (z. B. Steinart, Teleport-Ziel, Wetter)
	if hatOptionen then
		local raster = Instance.new("Frame")
		raster.BackgroundTransparency = 1
		raster.Size = UDim2.new(1, 0, 0, 0)
		raster.AutomaticSize = Enum.AutomaticSize.Y
		raster.LayoutOrder = 3
		raster.Parent = zeile
		local gitter = Instance.new("UIGridLayout")
		gitter.CellSize = UDim2.fromOffset(128, 30)
		gitter.CellPadding = UDim2.fromOffset(5, 5)
		gitter.SortOrder = Enum.SortOrder.LayoutOrder
		gitter.Parent = raster
		for i, option in befehl.Optionen do
			local b = knopf(raster, option.Name or option.Id, Color3.fromRGB(85, 72, 60))
			b.TextSize = 13
			b.LayoutOrder = i
			if befehl.Gefaehrlich then
				sicherheitsKlick(b, b.Text, function()
					ausfuehren(befehl, zahlLesen(), option.Id)
				end)
			else
				b.Activated:Connect(function()
					ausfuehren(befehl, zahlLesen(), option.Id)
				end)
			end
		end
	end
end

local reiterKnoepfe = {}

local function befehleZeigen()
	for _, verbindung in verbindungen do
		verbindung:Disconnect()
	end
	verbindungen = {}
	for _, kind in befehlListe:GetChildren() do
		if kind:IsA("Frame") then
			kind:Destroy()
		end
	end
	local nummer = 0
	for _, befehl in befehle do
		if befehl.Kategorie == aktuelleKategorie then
			nummer += 1
			zeileBauen(befehl, nummer)
		end
	end
	befehlListe.CanvasPosition = Vector2.zero
	for name, b in reiterKnoepfe do
		b.BackgroundColor3 = if name == aktuelleKategorie then ROT else MITTEL
	end
end

local KATEGORIE_NAMEN = {
	Schnell = "Schnell",
	Bewegen = "Bewegen",
	Geld = "Gold & Sachen",
	Freischalten = "Freischalten",
	Werkstatt = "Werkstatt",
	Mauer = "Mauer",
	Rebirth = "Rebirth",
	Teleport = "Teleport",
	Welt = "Zeit & Wetter",
	Ziele = "Aufträge",
	Automatik = "Fabrik",
	Spielstand = "Spielstand",
}

local function reiterBauen()
	for _, b in reiterKnoepfe do
		b:Destroy()
	end
	reiterKnoepfe = {}
	-- Nur Reiter, in denen auch etwas steht
	local belegt = {}
	for _, befehl in befehle do
		belegt[befehl.Kategorie] = true
	end
	local reihe = {}
	for _, name in kategorien do
		if belegt[name] then
			table.insert(reihe, name)
			belegt[name] = nil
		end
	end
	for name in belegt do
		table.insert(reihe, name) -- Kategorien, die der Server nicht kennt
	end
	for i, name in reihe do
		local b = knopf(reiterListe, KATEGORIE_NAMEN[name] or name, MITTEL)
		b.Size = UDim2.new(1, -6, 0, 32)
		b.LayoutOrder = i
		b.Activated:Connect(function()
			aktuelleKategorie = name
			befehleZeigen()
		end)
		reiterKnoepfe[name] = b
	end
end

-- Liste vom Server holen (bei jedem Öffnen neu, z. B. kommen Läden erst nach dem Kartenbau dazu)
local function listeLaden()
	local ok, liste, kategorieListe = remote:InvokeServer("Liste")
	if not ok then
		statusSetzen(tostring(liste), false)
		return
	end
	befehle = {}
	for _, befehl in liste do
		table.insert(befehle, befehl)
	end
	for _, befehl in LOKALE_BEFEHLE do
		befehl.Kategorie = "Bewegen"
		table.insert(befehle, befehl)
	end
	kategorien = table.clone(kategorieListe or {})
	table.insert(kategorien, 2, "Bewegen")
	reiterBauen()
	befehleZeigen()
end

----------------------------------------------------------------------
-- Öffnen und Schließen
----------------------------------------------------------------------

local function umschalten()
	fenster.Visible = not fenster.Visible
	if fenster.Visible then
		task.spawn(listeLaden)
	end
end

oeffnenKnopf.Activated:Connect(umschalten)
schliessen.Activated:Connect(function()
	fenster.Visible = false
end)

UserInputService.InputBegan:Connect(function(eingabe, vomSpielBenutzt)
	if vomSpielBenutzt then
		return -- z. B. beim Tippen im Chat oder in einem Textfeld
	end
	if eingabe.KeyCode == TestModusConfig.Taste then
		umschalten()
	elseif eingabe.KeyCode == Enum.KeyCode.G then
		lokalUmschalten("Schnell")
	elseif eingabe.KeyCode == Enum.KeyCode.F then
		lokalUmschalten("Fliegen")
	end
end)
