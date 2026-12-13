-- Kasino (Client): das Fenster für Spielautomat, Glücksrad und Münzwurf.
--
--   1. Drückst du im Kasino an einem Automaten, Tisch oder am Glücksrad-Pult E ("Spielen"),
--      geht das Fenster für dieses Spiel auf.
--   2. Unten wählst du deinen Einsatz (beim Münzwurf auch Kopf oder Zahl) und drückst "Spielen".
--   3. Der Server würfelt das Ergebnis aus. Hier drehen sich dann die Walzen, die Münze
--      oder das große Glücksrad an der Wand, und am Ende steht, was du gewonnen hast.
--   4. Außerdem blinken die Lämpchen am Kasino.
--
-- Was wirklich passiert (Gold abziehen, auswürfeln, auszahlen), entscheidet der Server
-- (siehe src/server/Kasino.server.luau). Die Regeln stehen in GameConfig.Kasino.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local K = GameConfig.Kasino
local spieler = Players.LocalPlayer

local remotesOrdner = ReplicatedStorage:WaitForChild("Remotes")
local oeffnenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.KasinoOeffnen)
local spielenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.KasinoSpielen)
local ergebnisEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.KasinoErgebnis)

-- Farben wie in den Ladenfenstern, dazu Kasino-Rot
local DUNKEL = Color3.fromRGB(40, 25, 28)
local MITTEL = Color3.fromRGB(70, 40, 45)
local HELL = Color3.fromRGB(240, 230, 220)
local GRAU = Color3.fromRGB(190, 170, 165)
local GRUEN = Color3.fromRGB(90, 170, 90)
local GOLD = Color3.fromRGB(255, 200, 60)
local ROT = Color3.fromRGB(190, 40, 50)
local AUS = Color3.fromRGB(90, 80, 80)

local function goldWert()
	local leaderstats = spieler:FindFirstChild("leaderstats")
	local gold = leaderstats and leaderstats:FindFirstChild("Gold")
	return if gold then gold.Value else 0
end

local function zahl(wert)
	local text = string.format("%.2f", wert):gsub("0+$", ""):gsub("%.$", "")
	return (text:gsub("%.", ","))
end

----------------------------------------------------------------------
-- Kleine Bau-Werkzeuge für die Oberfläche
----------------------------------------------------------------------

local function ecken(objekt, radius)
	local ecke = Instance.new("UICorner")
	ecke.CornerRadius = radius
	ecke.Parent = objekt
end

local function label(eltern, textGroesse, fett)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = if fett then Enum.Font.GothamBold else Enum.Font.GothamMedium
	l.TextSize = textGroesse
	l.TextColor3 = HELL
	l.Text = ""
	l.Parent = eltern
	return l
end

local function knopf(eltern, textGroesse, farbe)
	local k = Instance.new("TextButton")
	k.Font = Enum.Font.GothamBold
	k.TextSize = textGroesse
	k.TextColor3 = Color3.new(1, 1, 1)
	k.BackgroundColor3 = farbe or GRUEN
	k.AutoButtonColor = true
	k.Parent = eltern
	ecken(k, UDim.new(0, 8))
	return k
end

local function knopfAktiv(k, aktiv, farbe)
	k.Active = aktiv
	k.AutoButtonColor = aktiv
	k.BackgroundColor3 = if aktiv then farbe else AUS
	k.TextColor3 = if aktiv then Color3.new(1, 1, 1) else Color3.fromRGB(200, 190, 190)
end

----------------------------------------------------------------------
-- Das Fenster
----------------------------------------------------------------------

local BREITE, HOEHE = 480, 500

local gui = Instance.new("ScreenGui")
gui.Name = "KasinoFenster"
gui.ResetOnSpawn = false
gui.Parent = spieler:WaitForChild("PlayerGui")

local fenster = Instance.new("Frame")
fenster.Name = "Fenster"
fenster.AnchorPoint = Vector2.new(0.5, 0.5)
fenster.Position = UDim2.fromScale(0.5, 0.5)
fenster.Size = UDim2.fromOffset(BREITE, HOEHE)
fenster.BackgroundColor3 = DUNKEL
fenster.BackgroundTransparency = 0.05
fenster.Visible = false
fenster.Parent = gui
ecken(fenster, UDim.new(0, 12))
local rahmen = Instance.new("UIStroke")
rahmen.Color = GOLD
rahmen.Thickness = 2
rahmen.Parent = fenster

local skalierung = Instance.new("UIScale")
skalierung.Parent = fenster
local function anpassen()
	local bildschirm = workspace.CurrentCamera.ViewportSize
	skalierung.Scale = math.min(1, (bildschirm.X - 20) / BREITE, (bildschirm.Y - 60) / HOEHE)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(anpassen)
anpassen()

local titel = label(fenster, 26, true)
titel.Position = UDim2.fromOffset(16, 10)
titel.Size = UDim2.new(1, -70, 0, 32)
titel.TextXAlignment = Enum.TextXAlignment.Left
titel.TextColor3 = GOLD
titel.Font = Enum.Font.Bangers

local schliessen = knopf(fenster, 18, Color3.fromRGB(90, 60, 60))
schliessen.AnchorPoint = Vector2.new(1, 0)
schliessen.Position = UDim2.new(1, -12, 0, 12)
schliessen.Size = UDim2.fromOffset(30, 30)
schliessen.Text = "X"
schliessen.Modal = true -- Maus frei, solange das Fenster offen ist

local info = label(fenster, 14, false)
info.Position = UDim2.fromOffset(16, 46)
info.Size = UDim2.new(1, -32, 0, 40)
info.TextWrapped = true
info.TextColor3 = GRAU
info.TextXAlignment = Enum.TextXAlignment.Left
info.TextYAlignment = Enum.TextYAlignment.Top

-- Spielfläche in der Mitte
local flaeche = Instance.new("Frame")
flaeche.Position = UDim2.fromOffset(16, 92)
flaeche.Size = UDim2.new(1, -32, 0, 190)
flaeche.BackgroundColor3 = MITTEL
flaeche.Parent = fenster
ecken(flaeche, UDim.new(0, 10))

-- Ergebnis-Zeile
local ergebnisText = label(fenster, 22, true)
ergebnisText.Position = UDim2.fromOffset(16, 288)
ergebnisText.Size = UDim2.new(1, -32, 0, 30)

-- Kopf oder Zahl (nur beim Münzwurf)
local wahlZeile = Instance.new("Frame")
wahlZeile.BackgroundTransparency = 1
wahlZeile.Position = UDim2.fromOffset(16, 322)
wahlZeile.Size = UDim2.new(1, -32, 0, 36)
wahlZeile.Parent = fenster

-- Einsatz-Knöpfe
local einsatzTitel = label(fenster, 14, true)
einsatzTitel.Position = UDim2.fromOffset(16, 364)
einsatzTitel.Size = UDim2.new(1, -32, 0, 18)
einsatzTitel.TextXAlignment = Enum.TextXAlignment.Left
einsatzTitel.Text = "Einsatz wählen (dein Gold: 0)"

local einsatzZeile = Instance.new("Frame")
einsatzZeile.BackgroundTransparency = 1
einsatzZeile.Position = UDim2.fromOffset(16, 386)
einsatzZeile.Size = UDim2.new(1, -32, 0, 34)
einsatzZeile.Parent = fenster
local einsatzLayout = Instance.new("UIListLayout")
einsatzLayout.FillDirection = Enum.FillDirection.Horizontal
einsatzLayout.Padding = UDim.new(0, 6)
einsatzLayout.Parent = einsatzZeile

local spielenKnopf = knopf(fenster, 22, ROT)
spielenKnopf.Position = UDim2.fromOffset(16, 432)
spielenKnopf.Size = UDim2.new(1, -32, 0, 52)
spielenKnopf.Text = "Spielen"

----------------------------------------------------------------------
-- Zustand
----------------------------------------------------------------------

local aktuellesSpiel = nil -- "Automat", "Rad" oder "Muenze"
local einsatz = K.Einsaetze[1]
local wahl = nil -- "Kopf" oder "Zahl"
local laeuft = false
local laufNummer = 0
local aktualisieren -- kommt weiter unten

local einsatzKnoepfe = {}
for i, betrag in K.Einsaetze do
	local k = knopf(einsatzZeile, 14, MITTEL)
	k.LayoutOrder = i
	k.Size = UDim2.new(1 / #K.Einsaetze, -6, 1, 0)
	k.Text = tostring(betrag)
	einsatzKnoepfe[betrag] = k
	k.Activated:Connect(function()
		if not laeuft and goldWert() >= betrag then
			einsatz = betrag
			aktualisieren()
		end
	end)
end

local wahlKnoepfe = {}
for i, seite in { "Kopf", "Zahl" } do
	local k = knopf(wahlZeile, 18, MITTEL)
	k.Position = UDim2.new((i - 1) * 0.5, if i == 2 then 4 else 0, 0, 0)
	k.Size = UDim2.new(0.5, -4, 1, 0)
	k.Text = seite
	wahlKnoepfe[seite] = k
	k.Activated:Connect(function()
		if not laeuft then
			wahl = seite
			aktualisieren()
		end
	end)
end

----------------------------------------------------------------------
-- Spielflächen: Münze, Walzen, Glücksrad-Hinweis
----------------------------------------------------------------------

-- Münze
local muenzFlaeche = Instance.new("Frame")
muenzFlaeche.BackgroundTransparency = 1
muenzFlaeche.Size = UDim2.fromScale(1, 1)
muenzFlaeche.Parent = flaeche

local muenze = Instance.new("TextLabel")
muenze.AnchorPoint = Vector2.new(0.5, 0.5)
muenze.Position = UDim2.fromScale(0.5, 0.5)
muenze.Size = UDim2.fromOffset(150, 150)
muenze.BackgroundColor3 = GOLD
muenze.Font = Enum.Font.Bangers
muenze.TextSize = 40
muenze.TextColor3 = Color3.fromRGB(120, 80, 20)
muenze.Text = "?"
muenze.Parent = muenzFlaeche
ecken(muenze, UDim.new(1, 0))
local muenzRand = Instance.new("UIStroke")
muenzRand.Color = Color3.fromRGB(180, 130, 30)
muenzRand.Thickness = 5
muenzRand.Parent = muenze

-- Spielautomat: drei Walzen
local automatFlaeche = Instance.new("Frame")
automatFlaeche.BackgroundTransparency = 1
automatFlaeche.Size = UDim2.fromScale(1, 1)
automatFlaeche.Parent = flaeche

local walzen = {}
for i = 1, 3 do
	local w = Instance.new("TextLabel")
	w.AnchorPoint = Vector2.new(0.5, 0)
	w.Position = UDim2.new(i * 0.25, 0, 0, 14)
	w.Size = UDim2.fromOffset(110, 110)
	w.BackgroundColor3 = K.Automat.Bilder[i].Farbe
	w.Font = Enum.Font.GothamBlack
	w.TextSize = 22
	w.TextColor3 = Color3.new(1, 1, 1)
	w.TextStrokeTransparency = 0.4
	w.Text = K.Automat.Bilder[i].Name
	w.Parent = automatFlaeche
	ecken(w, UDim.new(0, 10))
	walzen[i] = w
end

local gewinnTabelle = label(automatFlaeche, 12, false)
gewinnTabelle.Position = UDim2.fromOffset(10, 132)
gewinnTabelle.Size = UDim2.new(1, -20, 0, 52)
gewinnTabelle.TextWrapped = true
gewinnTabelle.TextColor3 = GRAU
do
	local teile = {}
	for _, bild in K.Automat.Bilder do
		table.insert(teile, bild.Name .. " x" .. bild.Dreier)
	end
	gewinnTabelle.Text = "3 gleiche: "
		.. table.concat(teile, ", ")
		.. "\n2 Drachen: x"
		.. K.Automat.ZweiDrachen
		.. "   2 gleiche: Einsatz zurück"
end

local function walzeZeigen(w, bild)
	w.Text = bild.Name
	w.BackgroundColor3 = bild.Farbe
end

local function bildVon(id)
	for _, bild in K.Automat.Bilder do
		if bild.Id == id then
			return bild
		end
	end
	return K.Automat.Bilder[1]
end

-- Glücksrad: Hinweis und Felder
local radFlaeche = Instance.new("Frame")
radFlaeche.BackgroundTransparency = 1
radFlaeche.Size = UDim2.fromScale(1, 1)
radFlaeche.Parent = flaeche

local radHinweis = label(radFlaeche, 18, true)
radHinweis.Position = UDim2.fromOffset(10, 20)
radHinweis.Size = UDim2.new(1, -20, 0, 60)
radHinweis.TextWrapped = true
radHinweis.Text = "Schau aufs große Glücksrad an der Wand!\nWo der rote Zeiger stehen bleibt, das gewinnst du."

local radFelder = label(radFlaeche, 14, false)
radFelder.Position = UDim2.fromOffset(10, 96)
radFelder.Size = UDim2.new(1, -20, 0, 80)
radFelder.TextWrapped = true
radFelder.TextColor3 = GRAU
do
	local anzahl = {}
	for _, wert in K.Rad.Felder do
		anzahl[wert] = (anzahl[wert] or 0) + 1
	end
	local werte = {}
	for wert in anzahl do
		table.insert(werte, wert)
	end
	table.sort(werte, function(a, b)
		return a > b
	end)
	local teile = {}
	for _, wert in werte do
		local name = if wert == 0 then "nichts" elseif wert == 1 then "Einsatz zurück" else "x" .. zahl(wert)
		table.insert(teile, anzahl[wert] .. " Feld" .. (if anzahl[wert] == 1 then "" else "er") .. ": " .. name)
	end
	radFelder.Text = table.concat(teile, "   ")
end

----------------------------------------------------------------------
-- Knöpfe aktualisieren
----------------------------------------------------------------------

function aktualisieren()
	if not aktuellesSpiel then
		return
	end
	local gold = goldWert()
	einsatzTitel.Text = "Einsatz wählen (dein Gold: " .. gold .. ")"
	-- zu teurer Einsatz gewählt? Dann den größten, den man sich leisten kann
	if gold < einsatz and not laeuft then
		for _, betrag in K.Einsaetze do
			if betrag <= gold then
				einsatz = betrag
			end
		end
	end
	for betrag, k in einsatzKnoepfe do
		local leistbar = gold >= betrag
		k.AutoButtonColor = leistbar and not laeuft
		k.BackgroundColor3 = if betrag == einsatz then GOLD elseif leistbar then MITTEL else AUS
		k.TextColor3 = if betrag == einsatz then Color3.fromRGB(60, 30, 10) else Color3.new(1, 1, 1)
	end
	for seite, k in wahlKnoepfe do
		k.BackgroundColor3 = if wahl == seite then GOLD else MITTEL
		k.TextColor3 = if wahl == seite then Color3.fromRGB(60, 30, 10) else Color3.new(1, 1, 1)
	end
	local bereit = not laeuft and gold >= einsatz and (aktuellesSpiel ~= "Muenze" or wahl ~= nil)
	knopfAktiv(spielenKnopf, bereit, ROT)
	if laeuft then
		spielenKnopf.Text = "..."
	elseif aktuellesSpiel == "Muenze" and not wahl then
		spielenKnopf.Text = "Erst Kopf oder Zahl wählen"
	elseif gold < einsatz then
		spielenKnopf.Text = "Nicht genug Gold"
	else
		spielenKnopf.Text = (if aktuellesSpiel == "Rad" then "Drehen" elseif aktuellesSpiel == "Automat" then "Hebel ziehen" else "Werfen") .. " (" .. einsatz .. " Gold)"
	end
end

task.spawn(function()
	local gold = spieler:WaitForChild("leaderstats"):WaitForChild("Gold")
	gold.Changed:Connect(aktualisieren)
end)

----------------------------------------------------------------------
-- Öffnen und Schließen
----------------------------------------------------------------------

local offenerPlatz = nil -- Automat, Tisch oder Pult, an dem das Fenster aufging

local function naechsterPlatz(spiel)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	local beste, bester = nil, math.huge
	for _, platz in CollectionService:GetTagged(GameConfig.Tags.Kasino) do
		if platz:GetAttribute("Spiel") == spiel then
			local abstand = if wurzel then (platz.Position - wurzel.Position).Magnitude else 0
			if abstand < bester then
				beste, bester = platz, abstand
			end
		end
	end
	return beste
end

local INFOS = {
	Automat = "Drei Walzen. Drei gleiche Bilder bringen viel Gold, drei Drachen sogar das Hundertfache!",
	Rad = "Das große Rad dreht sich. Bleibt der Zeiger auf einer Zahl stehen, bekommst du so viel mal deinen Einsatz.",
	Muenze = "Kopf oder Zahl? Richtig geraten gibt x" .. zahl(K.Muenze.Gewinn) .. " deines Einsatzes.",
}

oeffnenEvent.OnClientEvent:Connect(function(spiel)
	if not K[spiel] then
		return
	end
	if aktuellesSpiel ~= spiel then
		ergebnisText.Text = ""
	end
	aktuellesSpiel = spiel
	titel.Text = K[spiel].Name
	info.Text = INFOS[spiel] .. "  Nur Spielgold, höchstens " .. K.MaxEinsatz .. " pro Spiel."
	muenzFlaeche.Visible = spiel == "Muenze"
	automatFlaeche.Visible = spiel == "Automat"
	radFlaeche.Visible = spiel == "Rad"
	wahlZeile.Visible = spiel == "Muenze"
	offenerPlatz = naechsterPlatz(spiel)
	fenster.Visible = true
	UserInputService.MouseIconEnabled = true
	aktualisieren()
end)

schliessen.Activated:Connect(function()
	fenster.Visible = false
end)

RunService.RenderStepped:Connect(function()
	if not fenster.Visible then
		return
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	-- Wer weggeht, dem geht das Fenster von selbst zu
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if offenerPlatz and wurzel and (offenerPlatz.Position - wurzel.Position).Magnitude > 20 then
		fenster.Visible = false
	end
end)

----------------------------------------------------------------------
-- Animationen
----------------------------------------------------------------------

local function muenzeWerfen(ergebnis, dauer)
	local start = os.clock()
	local wuerfe = 7 -- so oft dreht sich die Münze pro Sekunde
	while os.clock() - start < dauer - 0.15 do
		local t = os.clock() - start
		local abbremsen = 1 - (t / dauer) * 0.6
		local phase = t * wuerfe * abbremsen
		muenze.Size = UDim2.fromOffset(math.max(6, 150 * math.abs(math.cos(phase * math.pi))), 150)
		muenze.Text = if math.floor(phase + 0.5) % 2 == 0 then "KOPF" else "ZAHL"
		task.wait()
	end
	muenze.Size = UDim2.fromOffset(150, 150)
	muenze.Text = string.upper(ergebnis.Seite)
end

local function automatDrehen(ergebnis, dauer)
	local start = os.clock()
	local stopp = { dauer * 0.45, dauer * 0.7, dauer * 0.95 }
	local bilder = K.Automat.Bilder
	local fertig = { false, false, false }
	while not fertig[3] do
		local t = os.clock() - start
		for i, w in walzen do
			if not fertig[i] then
				if t >= stopp[i] then
					fertig[i] = true
					walzeZeigen(w, bildVon(ergebnis.Walzen[i]))
				else
					walzeZeigen(w, bilder[math.random(1, #bilder)])
				end
			end
		end
		task.wait(0.06)
	end
end

-- Das große Rad an der Wand. Wir merken uns, wie es am Anfang stand und wie weit es schon gedreht ist.
local radStart = {} -- [Modell] = Drehpunkt am Anfang
local radWinkel = {} -- [Modell] = aktueller Winkel

local function naechstesRad()
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	local beste, bester = nil, math.huge
	for _, modell in CollectionService:GetTagged(GameConfig.Tags.KasinoRad) do
		if modell:IsA("Model") then
			if not radStart[modell] then
				radStart[modell] = modell:GetPivot()
				radWinkel[modell] = 0
			end
			local abstand = if wurzel then (modell:GetPivot().Position - wurzel.Position).Magnitude else 0
			if abstand < bester then
				beste, bester = modell, abstand
			end
		end
	end
	return beste
end

local function radDrehen(ergebnis, dauer)
	local rad = naechstesRad()
	if not rad then
		task.wait(dauer)
		return
	end
	local anzahl = #K.Rad.Felder
	local schritt = 2 * math.pi / anzahl
	-- Feld i liegt bei (i - 1) * schritt. Damit es oben beim Zeiger landet, muss das Rad
	-- um genau diesen Winkel gedreht sein (plus ein paar ganze Runden). Ein kleiner Zufall
	-- sorgt dafür, dass der Zeiger nicht immer genau in der Mitte des Felds steht.
	local zielFeld = (ergebnis.Feld - 1) * schritt + (math.random() - 0.5) * schritt * 0.6
	local vorher = radWinkel[rad]
	local bis = zielFeld - vorher
	bis = bis % (2 * math.pi)
	local ende = vorher + bis + 2 * math.pi * 4
	local start = os.clock()
	local zeit = dauer - 0.2
	while true do
		local u = math.min(1, (os.clock() - start) / zeit)
		local glatt = 1 - (1 - u) ^ 4 -- schnell anfangen, langsam ausrollen
		local winkel = vorher + (ende - vorher) * glatt
		rad:PivotTo(radStart[rad] * CFrame.Angles(0, 0, winkel))
		if u >= 1 then
			break
		end
		task.wait()
	end
	radWinkel[rad] = ende % (2 * math.pi)
end

local function ergebnisZeigen(ergebnis)
	if ergebnis.Gewinn > ergebnis.Einsatz then
		ergebnisText.TextColor3 = GOLD
		ergebnisText.Text = "Gewonnen! +" .. ergebnis.Gewinn .. " Gold (x" .. zahl(ergebnis.Faktor) .. ")"
	elseif ergebnis.Gewinn == ergebnis.Einsatz then
		ergebnisText.TextColor3 = GRUEN
		ergebnisText.Text = "Einsatz zurück: " .. ergebnis.Gewinn .. " Gold"
	elseif ergebnis.Gewinn > 0 then
		ergebnisText.TextColor3 = GRAU
		ergebnisText.Text = "Etwas zurück: " .. ergebnis.Gewinn .. " Gold"
	else
		ergebnisText.TextColor3 = Color3.fromRGB(255, 120, 100)
		ergebnisText.Text = "Leider verloren."
	end
end

----------------------------------------------------------------------
-- Spielen
----------------------------------------------------------------------

spielenKnopf.Activated:Connect(function()
	if laeuft or not aktuellesSpiel or goldWert() < einsatz then
		return
	end
	if aktuellesSpiel == "Muenze" and not wahl then
		return
	end
	laeuft = true
	laufNummer += 1
	local meineNummer = laufNummer
	ergebnisText.Text = ""
	aktualisieren()
	spielenEvent:FireServer(aktuellesSpiel, einsatz, wahl)
	-- Kommt keine Antwort (z. B. zu weit weg), wird der Knopf nach kurzer Zeit wieder frei
	task.delay(2, function()
		if laeuft and laufNummer == meineNummer and ergebnisText.Text == "" then
			laeuft = false
			aktualisieren()
		end
	end)
end)

ergebnisEvent.OnClientEvent:Connect(function(ergebnis)
	if type(ergebnis) ~= "table" then
		return
	end
	if ergebnis.Abgelehnt then
		laeuft = false
		aktualisieren()
		return
	end
	laufNummer += 1 -- die Notbremse oben greift jetzt nicht mehr
	laeuft = true
	ergebnisText.TextColor3 = GRAU
	ergebnisText.Text = "..."
	aktualisieren()
	local dauer = K[ergebnis.Spiel].Dauer
	if ergebnis.Spiel == "Muenze" then
		muenzeWerfen(ergebnis, dauer)
	elseif ergebnis.Spiel == "Automat" then
		automatDrehen(ergebnis, dauer)
	elseif ergebnis.Spiel == "Rad" then
		radDrehen(ergebnis, dauer)
	end
	ergebnisZeigen(ergebnis)
	laeuft = false
	aktualisieren()
end)

----------------------------------------------------------------------
-- Blinkende Lämpchen am Kasino
----------------------------------------------------------------------

local AN = Enum.Material.Neon
local AUS_MATERIAL = Enum.Material.SmoothPlastic

task.spawn(function()
	local phase = 0
	while true do
		task.wait(0.45)
		phase = 1 - phase
		local kamera = workspace.CurrentCamera
		local auge = kamera and kamera.CFrame.Position or Vector3.zero
		for _, lampe in CollectionService:GetTagged(GameConfig.Tags.KasinoLicht) do
			if lampe:IsA("BasePart") and (lampe.Position - auge).Magnitude < 250 then
				lampe.Material = if lampe:GetAttribute("Gruppe") == phase then AN else AUS_MATERIAL
			end
		end
	end
end)
