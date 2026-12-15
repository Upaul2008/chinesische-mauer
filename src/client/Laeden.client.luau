-- Läden (Client): die Fenster für Werkzeugladen und Skilltree, und die Hacken-Anzeige.
--
-- Was dieses Skript macht:
--   1. Drückst du vor dem Werkzeugladen E ("Einkaufen"), geht das Werkzeug-Fenster auf.
--      Dort schaltest du Werkzeuge frei, verbesserst sie einzeln, kaufst Ersatz, wenn eins
--      kaputt ist, nimmst eins in die Hand und kaufst Dynamit.
--   2. Vor dem Laden "Fähigkeiten" geht der Skilltree auf. Skillpunkte gibt es für jedes neue Level,
--      darunter klickst du eine Fähigkeit an und lernst sie mit "Lernen".
--   3. Im Laden "Upgrades" baust du Rucksack, Griff, Schuhe, Werkbank und Kelle Stufe für Stufe aus.
--   4. Im Antiquitätenladen verkaufst du deine Funde aus der Grube.
--   5. Unten links steht immer, welches Werkzeug du in der Hand hast, wie lange es noch hält
--      und wie viel Dynamit du hast.
--   6. Nur in Studio: Taste H gibt 1000 Gold zum Testen.
--
-- Was wirklich passiert (Gold abziehen usw.), entscheidet der Server
-- (siehe src/server/Laeden.server.luau und src/server/Fortschritt.luau).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local TouchSteuerung = require(script.Parent.TouchSteuerung)

local spieler = Players.LocalPlayer

local remotesOrdner = ReplicatedStorage:WaitForChild("Remotes")
local ladenOeffnenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.LadenOeffnen)
local datenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.FortschrittDaten)
local ladenAktionEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.LadenAktion)
local testGoldEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.TestGold)

-- Farben wie im Werkbank-Fenster
local DUNKEL = Color3.fromRGB(40, 35, 30)
local MITTEL = Color3.fromRGB(60, 54, 47)
local HELL = Color3.fromRGB(235, 230, 220)
local GRAU = Color3.fromRGB(170, 160, 150)
local GRUEN = Color3.fromRGB(90, 160, 90)
local GOLD = Color3.fromRGB(255, 200, 60)
local AUS = Color3.fromRGB(90, 85, 80)
local ROT = Color3.fromRGB(255, 120, 100)

-- Die Hacke ist ein Roblox-"Tool" in der Hand. Die Werkzeugleiste unten brauchen wir nicht:
-- Ohne sie kann man die Hacke auch nicht aus Versehen weglegen.
task.spawn(function()
	for _ = 1, 10 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		end)
		if ok then
			break
		end
		task.wait(0.5)
	end
end)

-- Was der Server über unsere Werkzeuge und den Skilltree geschickt hat
local daten = nil

local function goldWert()
	local leaderstats = spieler:FindFirstChild("leaderstats")
	local gold = leaderstats and leaderstats:FindFirstChild("Gold")
	return if gold then gold.Value else 0
end

----------------------------------------------------------------------
-- Kleine Bau-Werkzeuge für die Oberfläche
----------------------------------------------------------------------

local function ecken(objekt, radius)
	local ecke = Instance.new("UICorner")
	ecke.CornerRadius = UDim.new(0, radius)
	ecke.Parent = objekt
end

local function rand(objekt, farbe, dicke)
	local strich = Instance.new("UIStroke")
	strich.Color = farbe
	strich.Thickness = dicke
	strich.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	strich.Parent = objekt
	return strich
end

local function label(eltern, textGroesse, fett)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = if fett then Enum.Font.GothamBold else Enum.Font.GothamMedium
	l.TextSize = textGroesse
	l.TextColor3 = HELL
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = ""
	l.Parent = eltern
	return l
end

local function knopf(eltern, textGroesse)
	local k = Instance.new("TextButton")
	k.Font = Enum.Font.GothamBold
	k.TextSize = textGroesse
	k.TextColor3 = Color3.new(1, 1, 1)
	k.BackgroundColor3 = GRUEN
	k.AutoButtonColor = true
	k.Parent = eltern
	ecken(k, 8)
	return k
end

-- Knopf an- oder ausgrauen
local function knopfAktiv(k, aktiv, farbe)
	k.Active = aktiv
	k.AutoButtonColor = aktiv
	k.BackgroundColor3 = if aktiv then farbe else AUS
	k.TextColor3 = if aktiv then Color3.new(1, 1, 1) else Color3.fromRGB(200, 195, 190)
end

-- Ein Fenster in der Bildschirmmitte mit Titel und X-Knopf
local function neuesFenster(name, breite, hoehe, titelText)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.Parent = spieler:WaitForChild("PlayerGui")

	local fenster = Instance.new("Frame")
	fenster.Name = "Fenster"
	fenster.AnchorPoint = Vector2.new(0.5, 0.5)
	fenster.Position = UDim2.fromScale(0.5, 0.5)
	fenster.Size = UDim2.fromOffset(breite, hoehe)
	fenster.BackgroundColor3 = DUNKEL
	fenster.BackgroundTransparency = 0.05
	fenster.Visible = false
	fenster.Parent = gui
	ecken(fenster, 12)

	-- Passt das Fenster nicht auf den Bildschirm, wird es kleiner
	local skalierung = Instance.new("UIScale")
	skalierung.Parent = fenster
	local function anpassen()
		local bildschirm = workspace.CurrentCamera.ViewportSize
		skalierung.Scale = math.min(1, (bildschirm.X - 20) / breite, (bildschirm.Y - 60) / hoehe)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(anpassen)
	anpassen()

	local titel = label(fenster, 24, true)
	titel.Position = UDim2.fromOffset(16, 10)
	titel.Size = UDim2.new(1, -70, 0, 32)
	titel.Text = titelText

	local schliessen = knopf(fenster, 18)
	schliessen.Name = "Schliessen"
	schliessen.AnchorPoint = Vector2.new(1, 0)
	schliessen.Position = UDim2.new(1, -12, 0, 12)
	schliessen.Size = UDim2.fromOffset(30, 30)
	schliessen.BackgroundColor3 = Color3.fromRGB(80, 70, 60)
	schliessen.Text = "X"
	-- Modal = true: Solange das Fenster offen ist, ist die Maus frei (auch in der Ich-Ansicht
	-- oder mit Shift-Lock). Sonst klebt der Cursor in der Mitte und man kann nichts anklicken.
	schliessen.Modal = true

	schliessen.Activated:Connect(function()
		fenster.Visible = false
	end)

	return fenster
end

----------------------------------------------------------------------
-- Werkzeugladen-Fenster
----------------------------------------------------------------------

local werkzeugFenster = neuesFenster("WerkzeugladenFenster", 600, 540, "Werkzeugladen")

local werkzeugInfo = label(werkzeugFenster, 15, false)
werkzeugInfo.Position = UDim2.fromOffset(16, 44)
werkzeugInfo.Size = UDim2.new(1, -32, 0, 36)
werkzeugInfo.TextColor3 = GRAU
werkzeugInfo.TextWrapped = true
werkzeugInfo.TextYAlignment = Enum.TextYAlignment.Top
werkzeugInfo.Text = "Jedes Werkzeug gräbt anders. Einmal freischalten, dann einzeln verbessern. Ist es kaputt, kaufst du billig Ersatz."

local werkzeugListe = Instance.new("ScrollingFrame")
werkzeugListe.Position = UDim2.fromOffset(12, 86)
werkzeugListe.Size = UDim2.new(1, -24, 1, -98)
werkzeugListe.BackgroundTransparency = 1
werkzeugListe.BorderSizePixel = 0
werkzeugListe.ScrollBarThickness = 6
werkzeugListe.AutomaticCanvasSize = Enum.AutomaticSize.Y
werkzeugListe.CanvasSize = UDim2.new()
werkzeugListe.Parent = werkzeugFenster

local werkzeugLayout = Instance.new("UIListLayout")
werkzeugLayout.SortOrder = Enum.SortOrder.LayoutOrder
werkzeugLayout.Padding = UDim.new(0, 6)
werkzeugLayout.Parent = werkzeugListe

local function zahl(wert)
	-- 0.65 -> "0,65" (deutsches Komma)
	local text = string.format("%.2f", wert):gsub("0+$", ""):gsub("%.$", "")
	return (text:gsub("%.", ","))
end

local function faehigkeitName(id)
	local faehigkeit = GameConfig.faehigkeit(id)
	return if faehigkeit then faehigkeit.Name else id
end

-- Was das Werkzeug besonders macht (eine kurze Zeile)
local BESONDERS = {
	Faust = "Deine Hände. Gehen nie kaputt.",
	Schraubenzieher = "Kratzt etwas mehr Stein ab als die Faust.",
	Schaufel = "Gräbt deutlich größere Kuhlen.",
	Spitzhacke = "Große Kuhlen, kräftige Schläge.",
	Bohrer = "Kleinere Kuhle, aber fast keine Pause: Maustaste gedrückt halten!",
	Maschine = "Ein Kettenfahrzeug mit Riesenbohrer: einsteigen (X), herumfahren und aus der Kabine bohren.",
}

local UP = GameConfig.WerkzeugUpgrade
local werkzeugZeilen = {} -- [Id] = { Teile der Zeile }

local function zeilenKnopf(zeile, y, farbe)
	local k = knopf(zeile, 13)
	k.AnchorPoint = Vector2.new(1, 0)
	k.Position = UDim2.new(1, -10, 0, y)
	k.Size = UDim2.fromOffset(150, 26)
	k.BackgroundColor3 = farbe
	return k
end

for nummer, werkzeug in GameConfig.Werkzeuge do
	local zeile = Instance.new("Frame")
	zeile.Name = werkzeug.Id
	zeile.Size = UDim2.new(1, -8, 0, 100)
	zeile.BackgroundColor3 = MITTEL
	zeile.LayoutOrder = nummer
	zeile.Parent = werkzeugListe
	ecken(zeile, 8)

	-- Farbiges Kästchen mit der Nummer
	local bild = Instance.new("TextLabel")
	bild.Position = UDim2.fromOffset(10, 10)
	bild.Size = UDim2.fromOffset(44, 44)
	bild.BackgroundColor3 = werkzeug.Farbe
	bild.Font = Enum.Font.GothamBold
	bild.TextSize = 20
	bild.TextColor3 = Color3.new(1, 1, 1)
	bild.TextStrokeTransparency = 0.4
	bild.Text = tostring(nummer)
	bild.Parent = zeile
	ecken(bild, 8)

	local name = label(zeile, 18, true)
	name.Position = UDim2.fromOffset(64, 4)
	name.Size = UDim2.new(1, -240, 0, 22)

	local besonders = label(zeile, 12, false)
	besonders.Position = UDim2.fromOffset(64, 25)
	besonders.Size = UDim2.new(1, -240, 0, 16)
	besonders.TextColor3 = Color3.fromRGB(210, 200, 180)
	besonders.TextWrapped = true
	besonders.Text = BESONDERS[werkzeug.Art] or ""

	local werte = label(zeile, 13, false)
	werte.Position = UDim2.fromOffset(64, 44)
	werte.Size = UDim2.new(1, -240, 0, 18)
	werte.TextColor3 = GRAU

	local zustand = label(zeile, 13, false)
	zustand.Position = UDim2.fromOffset(64, 76)
	zustand.Size = UDim2.new(1, -240, 0, 18)

	-- Haltbarkeits-Balken (nur bei freigeschalteten Werkzeugen, die kaputtgehen können)
	local balken = Instance.new("Frame")
	balken.Position = UDim2.fromOffset(64, 80)
	balken.Size = UDim2.new(1, -330, 0, 10)
	balken.BackgroundColor3 = Color3.fromRGB(20, 18, 15)
	balken.Parent = zeile
	ecken(balken, 5)
	local fuellung = Instance.new("Frame")
	fuellung.Size = UDim2.fromScale(1, 1)
	fuellung.BackgroundColor3 = GRUEN
	fuellung.Parent = balken
	ecken(fuellung, 5)

	local stufenText = label(zeile, 13, true)
	stufenText.Position = UDim2.fromOffset(64, 60)
	stufenText.Size = UDim2.new(1, -240, 0, 16)
	stufenText.TextColor3 = Color3.fromRGB(150, 210, 150)

	local kaufen = zeilenKnopf(zeile, 6, Color3.fromRGB(200, 150, 40))
	local upgraden = zeilenKnopf(zeile, 37, GRUEN)
	local ausruesten = zeilenKnopf(zeile, 68, Color3.fromRGB(70, 110, 180))

	kaufen.Activated:Connect(function()
		if kaufen.Active then
			ladenAktionEvent:FireServer("WerkzeugKaufen", werkzeug.Id)
		end
	end)
	upgraden.Activated:Connect(function()
		if upgraden.Active then
			ladenAktionEvent:FireServer("WerkzeugUpgraden", werkzeug.Id)
		end
	end)
	ausruesten.Activated:Connect(function()
		if ausruesten.Active then
			ladenAktionEvent:FireServer("Ausruesten", werkzeug.Id)
		end
	end)

	werkzeugZeilen[werkzeug.Id] = {
		Zeile = zeile,
		Name = name,
		Werte = werte,
		Zustand = zustand,
		Stufe = stufenText,
		Balken = balken,
		Fuellung = fuellung,
		Kaufen = kaufen,
		Upgraden = upgraden,
		Ausruesten = ausruesten,
	}
end

-- Ganz unten: Dynamit (immer kaufbar)
local dynamitZeile = Instance.new("Frame")
dynamitZeile.Size = UDim2.new(1, -8, 0, 70)
dynamitZeile.BackgroundColor3 = Color3.fromRGB(75, 45, 40)
dynamitZeile.LayoutOrder = 1000
dynamitZeile.Parent = werkzeugListe
ecken(dynamitZeile, 8)

local dynamitBild = Instance.new("TextLabel")
dynamitBild.Position = UDim2.fromOffset(10, 13)
dynamitBild.Size = UDim2.fromOffset(44, 44)
dynamitBild.BackgroundColor3 = Color3.fromRGB(200, 40, 35)
dynamitBild.Font = Enum.Font.GothamBold
dynamitBild.TextSize = 13
dynamitBild.TextColor3 = Color3.new(1, 1, 1)
dynamitBild.Text = "TNT"
dynamitBild.Parent = dynamitZeile
ecken(dynamitBild, 8)

local dynamitName = label(dynamitZeile, 18, true)
dynamitName.Position = UDim2.fromOffset(64, 6)
dynamitName.Size = UDim2.new(1, -240, 0, 22)
dynamitName.Text = "Dynamit"

local dynamitText = label(dynamitZeile, 13, false)
dynamitText.Position = UDim2.fromOffset(64, 28)
dynamitText.Size = UDim2.new(1, -240, 0, 36)
dynamitText.TextWrapped = true
dynamitText.TextYAlignment = Enum.TextYAlignment.Top
dynamitText.TextColor3 = GRAU

local dynamitEins = zeilenKnopf(dynamitZeile, 6, Color3.fromRGB(200, 60, 40))
local dynamitZehn = zeilenKnopf(dynamitZeile, 37, Color3.fromRGB(200, 60, 40))
dynamitEins.Activated:Connect(function()
	if dynamitEins.Active then
		ladenAktionEvent:FireServer("DynamitKaufen", "1")
	end
end)
dynamitZehn.Activated:Connect(function()
	if dynamitZehn.Active then
		ladenAktionEvent:FireServer("DynamitKaufen", "10")
	end
end)

-- Runen: das Werkzeug in der Hand verzaubern (ab dem 1. Rebirth, Skilltree-Reiter "Runen")
local runenKasten = Instance.new("Frame")
runenKasten.Name = "Runen"
runenKasten.Size = UDim2.new(1, -8, 0, 0)
runenKasten.AutomaticSize = Enum.AutomaticSize.Y
runenKasten.BackgroundColor3 = Color3.fromRGB(55, 40, 75)
runenKasten.LayoutOrder = 999
runenKasten.Parent = werkzeugListe
ecken(runenKasten, 8)
local runenLayout = Instance.new("UIListLayout")
runenLayout.SortOrder = Enum.SortOrder.LayoutOrder
runenLayout.Padding = UDim.new(0, 4)
runenLayout.Parent = runenKasten
local runenAbstand = Instance.new("UIPadding")
runenAbstand.PaddingTop = UDim.new(0, 8)
runenAbstand.PaddingBottom = UDim.new(0, 8)
runenAbstand.PaddingLeft = UDim.new(0, 10)
runenAbstand.PaddingRight = UDim.new(0, 10)
runenAbstand.Parent = runenKasten

local runenTitel = label(runenKasten, 17, true)
runenTitel.Size = UDim2.new(1, 0, 0, 22)
runenTitel.TextColor3 = Color3.fromRGB(215, 180, 255)
runenTitel.LayoutOrder = 0
local runenInfo = label(runenKasten, 13, false)
runenInfo.Size = UDim2.new(1, 0, 0, 0)
runenInfo.AutomaticSize = Enum.AutomaticSize.Y
runenInfo.TextWrapped = true
runenInfo.TextColor3 = GRAU
runenInfo.LayoutOrder = 1

local runenZeilen = {} -- [RunenId] = { Zeile, Name, Text, Knopf }
for nummer, rune in GameConfig.Runen.Liste do
	local zeile = Instance.new("Frame")
	zeile.Size = UDim2.new(1, 0, 0, 40)
	zeile.BackgroundColor3 = Color3.fromRGB(70, 55, 90)
	zeile.LayoutOrder = 10 + nummer
	zeile.Parent = runenKasten
	ecken(zeile, 6)
	local zeichen = label(zeile, 20, true)
	zeichen.Position = UDim2.fromOffset(6, 4)
	zeichen.Size = UDim2.fromOffset(32, 32)
	zeichen.TextXAlignment = Enum.TextXAlignment.Center
	zeichen.TextColor3 = rune.Farbe
	zeichen.Text = rune.Zeichen
	local name = label(zeile, 14, true)
	name.Position = UDim2.fromOffset(44, 3)
	name.Size = UDim2.new(1, -210, 0, 18)
	local text = label(zeile, 12, false)
	text.Position = UDim2.fromOffset(44, 20)
	text.Size = UDim2.new(1, -210, 0, 16)
	text.TextColor3 = GRAU
	text.TextTruncate = Enum.TextTruncate.AtEnd
	local k = zeilenKnopf(zeile, 7, rune.Farbe)
	k.Size = UDim2.fromOffset(150, 26)
	k.Activated:Connect(function()
		if k.Active then
			ladenAktionEvent:FireServer("Rune", rune.Id)
		end
	end)
	runenZeilen[rune.Id] = { Zeile = zeile, Name = name, Text = text, Knopf = k }
end

-- Welche Runen hat der Spieler im Skilltree freigeschaltet?
local function runeFrei(runenId)
	for _, faehigkeit in GameConfig.Skilltree.Faehigkeiten do
		if faehigkeit.Runen and daten.Skilltree.Gelernt[faehigkeit.Id] and table.find(faehigkeit.Runen, runenId) then
			return true
		end
	end
	return false
end

local wirkungText -- weiter unten (beim Skilltree)

local function runenAktualisieren(gold)
	local w = daten.Werkzeuge
	local werkzeug = GameConfig.werkzeug(w.Ausgeruestet) or GameConfig.Werkzeuge[1]
	local auf = (w.Runen or {})[werkzeug.Id] or {}
	local belegt = 0
	for _ in auf do
		belegt += 1
	end
	local plaetze = spieler:GetAttribute("RunenPlaetze") or GameConfig.Runen.Plaetze
	local maxStufe = spieler:GetAttribute("RunenMax") or GameConfig.Runen.MaxStufe
	local rabatt = spieler:GetAttribute("RunenRabatt") or 1
	local irgendeine = false
	runenTitel.Text = "Runen auf: " .. werkzeug.Name .. "   (Plätze " .. belegt .. "/" .. plaetze .. ")"
	for _, rune in GameConfig.Runen.Liste do
		local z = runenZeilen[rune.Id]
		local frei = runeFrei(rune.Id)
		irgendeine = irgendeine or frei
		z.Zeile.Visible = frei
		local stufe = auf[rune.Id] or 0
		z.Name.Text = rune.Name .. "  " .. string.rep("■", stufe) .. string.rep("□", math.max(0, maxStufe - stufe))
		z.Text.Text = wirkungText(rune.ProStufe):gsub("%.$", "") .. " pro Stufe"
		if stufe >= maxStufe then
			z.Knopf.Text = "Ganz stark"
			knopfAktiv(z.Knopf, false, rune.Farbe)
		elseif stufe == 0 and belegt >= plaetze then
			z.Knopf.Text = "Kein Platz frei"
			knopfAktiv(z.Knopf, false, rune.Farbe)
		else
			local preis = GameConfig.runenPreis(werkzeug, rune, stufe, rabatt)
			z.Knopf.Text = (if stufe == 0 then "Aufbringen: " else "Stärker: ") .. preis .. " Gold"
			knopfAktiv(z.Knopf, gold >= preis, rune.Farbe:Lerp(Color3.new(0, 0, 0), 0.25))
		end
	end
	if irgendeine then
		runenInfo.Text = "Runen wirken, solange das Werkzeug in der Hand ist. Jedes Werkzeug hat eigene Runen. Bei einem Rebirth sind sie weg."
	else
		runenInfo.Text = "Ab dem 1. Rebirth kannst du im Skilltree (Reiter \"Runen\") Runen freischalten und hier deine Werkzeuge verzaubern: größere Kuhlen, kürzere Pausen, doppelte Steine, mehr Gold ..."
	end
end

local function werkzeugFensterAktualisieren()
	if not daten then
		return
	end
	local w = daten.Werkzeuge
	local gold = goldWert()
	local gelernt = daten.Skilltree.Gelernt
	local stufen = w.Stufen or {}

	for _, werkzeug in GameConfig.Werkzeuge do
		local z = werkzeugZeilen[werkzeug.Id]
		local frei = w.Freigeschaltet[werkzeug.Id] == true
		local rest = w.Haltbarkeit[werkzeug.Id] or 0
		local stufe = stufen[werkzeug.Id] or 0
		local voll = GameConfig.werkzeugHaltbarkeit(werkzeug, stufe)
		local ewig = GameConfig.werkzeugEwig(werkzeug)
		local heil = frei and (ewig or rest > 0)
		local inDerHand = w.Ausgeruestet == werkzeug.Id
		local gesperrt = werkzeug.BrauchtFaehigkeit ~= nil and not gelernt[werkzeug.BrauchtFaehigkeit]
		local nachkauf = (daten.NachkaufPreise and daten.NachkaufPreise[werkzeug.Id]) or werkzeug.NachkaufPreis

		-- Werte mit der aktuellen Stufe (ohne Skilltree, damit man die Werkzeuge vergleichen kann)
		local radius = werkzeug.Radius * (1 + UP.Radius * stufe)
		local pause = werkzeug.Abklingzeit * math.max(0.3, 1 + UP.Abklingzeit * stufe)
		z.Name.Text = werkzeug.Name .. (if stufe > 0 then "  +" .. stufe else "")
		local ziegelGold = (werkzeug.Gold or 1) * (1 + GameConfig.WerkzeugUpgrade.Gold) ^ stufe
		z.Werte.Text = "Ziegel x" .. zahl(ziegelGold) .. " Gold  ·  Kuhle " .. zahl(radius) .. "  ·  Pause " .. zahl(pause) .. " s"
			.. (if ewig then "" else "  ·  hält " .. voll .. " Schläge")

		z.Zeile.BackgroundColor3 = if inDerHand then Color3.fromRGB(70, 82, 60) else MITTEL
		z.Balken.Visible = frei and not ewig
		z.Zustand.Visible = not z.Balken.Visible
		z.Stufe.Visible = frei
		z.Stufe.Text = "Stufe " .. stufe .. " / " .. UP.MaxStufe .. "   " .. string.rep("■", stufe) .. string.rep("□", UP.MaxStufe - stufe)

		if z.Balken.Visible then
			local anteil = math.clamp(rest / math.max(1, voll), 0, 1)
			z.Fuellung.Size = UDim2.fromScale(anteil, 1)
			z.Fuellung.BackgroundColor3 = if anteil > 0.5 then GRUEN elseif anteil > 0.2 then GOLD else ROT
			z.Fuellung.Visible = anteil > 0
		end

		-- Knopf 1: freischalten oder Ersatz kaufen
		if werkzeug.Preis == 0 then -- die Faust hat man immer
			z.Kaufen.Visible = false
			z.Zustand.Text = ""
		elseif not frei and gesperrt then
			z.Kaufen.Visible = true
			z.Kaufen.Text = "Gesperrt"
			knopfAktiv(z.Kaufen, false, GOLD)
			local f = GameConfig.faehigkeit(werkzeug.BrauchtFaehigkeit)
			z.Zustand.Text = "Braucht die Fähigkeit \"" .. faehigkeitName(werkzeug.BrauchtFaehigkeit) .. "\""
				.. (if f and f.AbRebirth then " (ab dem " .. f.AbRebirth .. ". Rebirth)" else "")
			z.Zustand.TextColor3 = Color3.fromRGB(200, 150, 220)
		elseif not frei then
			z.Kaufen.Visible = true
			z.Kaufen.Text = "Freischalten: " .. werkzeug.Preis .. " Gold"
			knopfAktiv(z.Kaufen, gold >= werkzeug.Preis, Color3.fromRGB(200, 150, 40))
			z.Zustand.Text = "Noch nicht freigeschaltet"
			z.Zustand.TextColor3 = GRAU
		else
			z.Kaufen.Visible = GameConfig.WerkzeugAbnutzung and rest < voll
			z.Kaufen.Text = (if rest <= 0 then "Ersatz: " else "Wie neu: ") .. nachkauf .. " Gold"
			knopfAktiv(z.Kaufen, gold >= nachkauf, Color3.fromRGB(200, 150, 40))
		end

		-- Knopf 2: verbessern
		z.Upgraden.Visible = frei
		if stufe >= UP.MaxStufe then
			z.Upgraden.Text = "Ganz verbessert"
			knopfAktiv(z.Upgraden, false, GRUEN)
		else
			local preis = GameConfig.werkzeugUpgradePreis(werkzeug, stufe)
			z.Upgraden.Text = "Verbessern: " .. preis .. " Gold"
			knopfAktiv(z.Upgraden, gold >= preis, GRUEN)
		end

		-- Knopf 3: in die Hand nehmen
		z.Ausruesten.Visible = frei
		if inDerHand then
			z.Ausruesten.Text = "In der Hand"
			knopfAktiv(z.Ausruesten, false, GRUEN)
		elseif heil then
			z.Ausruesten.Text = "In die Hand"
			knopfAktiv(z.Ausruesten, true, Color3.fromRGB(70, 110, 180))
		else
			z.Ausruesten.Text = "Kaputt"
			knopfAktiv(z.Ausruesten, false, GRUEN)
		end
	end

	local preis = GameConfig.Dynamit.Preis
	dynamitText.Text = "Sprengt ein riesiges Loch. In der Grube mit T werfen. Du hast: " .. (w.Dynamit or 0) .. " Stangen."
	dynamitEins.Text = "1 Stange: " .. preis .. " Gold"
	knopfAktiv(dynamitEins, gold >= preis, Color3.fromRGB(200, 60, 40))
	dynamitZehn.Text = "10 Stangen: " .. preis * 10 .. " Gold"
	knopfAktiv(dynamitZehn, gold >= preis * 10, Color3.fromRGB(200, 60, 40))
	runenAktualisieren(gold)
end

----------------------------------------------------------------------
-- Skilltree-Fenster: ein Reiter pro Zweig, darunter der Baum (scrollbar), unten die Details
----------------------------------------------------------------------

local baum = GameConfig.Skilltree
local skillFensterAktualisieren -- weiter unten
local FENSTER_BREITE = 720
local FENSTER_HOEHE = 640
local KNOTEN_BREITE = 132
local KNOTEN_HOEHE = 52
local REIHE_ABSTAND = 74
local BAUM_OBEN = 150 -- hier beginnt die Baumfläche im Fenster
local DETAILS_HOEHE = 104

local skillFenster = neuesFenster("SkilltreeFenster", FENSTER_BREITE, FENSTER_HOEHE, "Fähigkeiten")

-- Zeile oben: Skillpunkte und wie weit es bis zum nächsten Level ist
local punkteText = label(skillFenster, 20, true)
punkteText.Position = UDim2.fromOffset(16, 46)
punkteText.Size = UDim2.fromOffset(220, 30)
punkteText.TextColor3 = Color3.fromRGB(200, 160, 240)

local punktKaufen = knopf(skillFenster, 15)
punktKaufen.Name = "PunktKaufen"
punktKaufen.Position = UDim2.fromOffset(240, 46)
punktKaufen.Size = UDim2.new(1, -256, 0, 30)
punktKaufen.Activated:Connect(function()
	if punktKaufen.Active then
		ladenAktionEvent:FireServer("PunktKaufen")
	end
end)

-- Reiter: ein Knopf pro Zweig
local reiterLeiste = Instance.new("Frame")
reiterLeiste.Position = UDim2.fromOffset(16, 86)
reiterLeiste.Size = UDim2.new(1, -32, 0, 56)
reiterLeiste.BackgroundTransparency = 1
reiterLeiste.Parent = skillFenster
local reiterRaster = Instance.new("UIGridLayout")
reiterRaster.CellSize = UDim2.new(1 / 4, -6, 0, 25)
reiterRaster.CellPadding = UDim2.fromOffset(6, 6)
reiterRaster.SortOrder = Enum.SortOrder.LayoutOrder
reiterRaster.Parent = reiterLeiste

-- Die Baumfläche (scrollt nach unten, wenn ein Zweig lang ist)
local flaecheRahmen = Instance.new("ScrollingFrame")
flaecheRahmen.Name = "Baum"
flaecheRahmen.Position = UDim2.fromOffset(16, BAUM_OBEN)
flaecheRahmen.Size = UDim2.new(1, -32, 1, -(BAUM_OBEN + DETAILS_HOEHE + 22))
flaecheRahmen.BackgroundColor3 = Color3.fromRGB(30, 27, 24)
flaecheRahmen.BackgroundTransparency = 0.3
flaecheRahmen.BorderSizePixel = 0
flaecheRahmen.ScrollBarThickness = 8
flaecheRahmen.ScrollingDirection = Enum.ScrollingDirection.Y
flaecheRahmen.CanvasSize = UDim2.new()
flaecheRahmen.Parent = skillFenster
ecken(flaecheRahmen, 10)

local FLAECHE_BREITE = FENSTER_BREITE - 32 - 12 -- ohne Scrollbalken

local spalteNummer = {}
local zweigSeiten = {} -- [ZweigId] = Frame
local zweigHoehe = {} -- [ZweigId] = Pixel
local reiterKnoepfe = {} -- [ZweigId] = TextButton
local aktiverZweig = baum.Zweige[1].Id

for nummer, zweig in baum.Zweige do
	spalteNummer[zweig.Id] = nummer
	local maxReihe = 0
	for _, faehigkeit in baum.Faehigkeiten do
		if faehigkeit.Zweig == zweig.Id then
			maxReihe = math.max(maxReihe, faehigkeit.Platz[2])
		end
	end
	zweigHoehe[zweig.Id] = (maxReihe + 1) * REIHE_ABSTAND + 16

	local seite = Instance.new("Frame")
	seite.Name = zweig.Id
	seite.BackgroundTransparency = 1
	seite.Size = UDim2.fromOffset(FLAECHE_BREITE, zweigHoehe[zweig.Id])
	seite.Visible = false
	seite.Parent = flaecheRahmen
	zweigSeiten[zweig.Id] = seite

	local k = knopf(reiterLeiste, 14)
	k.Name = "Reiter_" .. zweig.Id
	k.LayoutOrder = nummer
	k.Text = zweig.Name
	k.BackgroundColor3 = MITTEL
	k.Activated:Connect(function()
		aktiverZweig = zweig.Id
		skillFensterAktualisieren()
	end)
	reiterKnoepfe[zweig.Id] = k
end

-- Mitte eines Knotens auf seiner Seite
local function knotenMitte(faehigkeit)
	local x = 12 + KNOTEN_BREITE / 2 + faehigkeit.Platz[1] * (FLAECHE_BREITE - KNOTEN_BREITE - 24)
	local y = 8 + faehigkeit.Platz[2] * REIHE_ABSTAND + REIHE_ABSTAND / 2
	return Vector2.new(x, y)
end

-- Linien von jeder Fähigkeit zu denen, die sie braucht (nur innerhalb eines Zweigs)
local linien = {} -- { Linie, VonId, NachId }
for _, faehigkeit in baum.Faehigkeiten do
	for _, vorherId in faehigkeit.Braucht or {} do
		local vorher = GameConfig.faehigkeit(vorherId)
		if vorher and vorher.Zweig == faehigkeit.Zweig then
			local a, b = knotenMitte(vorher), knotenMitte(faehigkeit)
			local linie = Instance.new("Frame")
			linie.AnchorPoint = Vector2.new(0.5, 0.5)
			linie.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
			linie.Size = UDim2.fromOffset((b - a).Magnitude, 4)
			linie.Rotation = math.deg(math.atan2(b.Y - a.Y, b.X - a.X))
			linie.BorderSizePixel = 0
			linie.ZIndex = 1
			linie.Parent = zweigSeiten[faehigkeit.Zweig]
			table.insert(linien, { Linie = linie, Vorher = vorherId, Nachher = faehigkeit.Id })
		end
	end
end

local ausgewaehlt = nil -- Id der angeklickten Fähigkeit
local knoten = {} -- [Id] = { Knopf, Rand }
local detailsAktualisieren -- weiter unten

for _, faehigkeit in baum.Faehigkeiten do
	local mitte = knotenMitte(faehigkeit)
	local k = knopf(zweigSeiten[faehigkeit.Zweig] or zweigSeiten[baum.Zweige[1].Id], 12)
	k.Name = faehigkeit.Id
	k.AnchorPoint = Vector2.new(0.5, 0.5)
	k.Position = UDim2.fromOffset(mitte.X, mitte.Y)
	k.Size = UDim2.fromOffset(KNOTEN_BREITE, KNOTEN_HOEHE)
	k.TextWrapped = true
	k.ZIndex = 2
	k.Text = faehigkeit.Name .. "\n" .. faehigkeit.Kosten .. " SP"
	local strich = rand(k, HELL, 0)
	k.Activated:Connect(function()
		ausgewaehlt = faehigkeit.Id
		detailsAktualisieren()
		skillFensterAktualisieren()
	end)
	knoten[faehigkeit.Id] = { Knopf = k, Rand = strich }
end

-- Unten: Beschreibung der angeklickten Fähigkeit und "Lernen"
local details = Instance.new("Frame")
details.Position = UDim2.new(0, 16, 1, -(DETAILS_HOEHE + 14))
details.Size = UDim2.new(1, -32, 0, DETAILS_HOEHE)
details.BackgroundColor3 = MITTEL
details.Parent = skillFenster
ecken(details, 8)

local detailName = label(details, 18, true)
detailName.Position = UDim2.fromOffset(12, 8)
detailName.Size = UDim2.new(1, -200, 0, 24)

local detailText = label(details, 14, false)
detailText.Position = UDim2.fromOffset(12, 34)
detailText.Size = UDim2.new(1, -200, 0, DETAILS_HOEHE - 40)
detailText.TextWrapped = true
detailText.TextYAlignment = Enum.TextYAlignment.Top
detailText.TextColor3 = GRAU

local lernen = knopf(details, 16)
lernen.Name = "Lernen"
lernen.AnchorPoint = Vector2.new(1, 0.5)
lernen.Position = UDim2.new(1, -12, 0.5, 0)
lernen.Size = UDim2.fromOffset(170, 44)
lernen.Activated:Connect(function()
	if lernen.Active and ausgewaehlt then
		ladenAktionEvent:FireServer("Lernen", ausgewaehlt)
	end
end)

-- Wirkung als Text, z. B. "+20 % Kraft (größere Kuhlen)"
local function prozent(wert)
	return math.floor(math.abs(wert) * 100 + 0.5) .. " %"
end

-- w = Wirkung einer Fähigkeit (oder einer Upgrade-Stufe), extra = zusätzlicher Satz
function wirkungText(w, extra)
	local teile = {}
	w = w or {}
	if w.Kraft then
		table.insert(teile, "+" .. prozent(w.Kraft) .. " Kraft: größere Kuhlen, mehr Steine pro Schlag")
	end
	if w.Abklingzeit then
		table.insert(teile, prozent(w.Abklingzeit) .. " kürzere Pause zwischen zwei Schlägen")
	end
	if w.Tragkraft then
		table.insert(teile, "Du kannst " .. w.Tragkraft .. " Steine mehr tragen")
	end
	if w.Laufen then
		table.insert(teile, "+" .. w.Laufen .. " Lauftempo")
	end
	if w.ZeitProStein then
		table.insert(teile, "Die Werkbank arbeitet " .. prozent(w.ZeitProStein) .. " schneller")
	end
	if w.ZeitProZiegel then
		table.insert(teile, "\"Alle setzen\" an der Mauer geht " .. prozent(w.ZeitProZiegel) .. " schneller")
	end
	if w.Gold then
		table.insert(teile, "+" .. prozent(w.Gold) .. " Gold für jeden Ziegel in der Mauer")
	end
	if w.Funde then
		table.insert(teile, prozent(w.Funde) .. " öfter Funde in der Grube")
	end
	if w.Abnutzung then
		table.insert(teile, "Deine Hacken nutzen sich " .. prozent(w.Abnutzung) .. " langsamer ab")
	end
	if w.Nachkauf then
		table.insert(teile, "Neue Hacken (Nachkauf) kosten " .. prozent(w.Nachkauf) .. " weniger")
	end
	if w.Ladeplatz then
		table.insert(teile, "+" .. prozent(w.Ladeplatz) .. " Platz auf der Ladefläche aller Fahrzeuge")
	end
	if w.FahrTempo then
		table.insert(teile, "Alle Fahrzeuge fahren " .. prozent(w.FahrTempo) .. " schneller")
	end
	if w.OfenPlatz or w.OfenStufe then
		table.insert(teile, if (w.OfenStufe or 1) > 1 then "Viermal so viele Steine passen in den Schmelzofen" else "Doppelt so viele Steine passen in den Schmelzofen")
	end
	if w.Springen then
		table.insert(teile, "Du springst " .. w.Springen .. " Studs höher")
	end
	if w.Doppelschlag then
		table.insert(teile, "Jeder abgebaute Stein ist mit " .. prozent(w.Doppelschlag) .. " Chance doppelt")
	end
	if w.Edelader then
		table.insert(teile, "Jeder abgebaute Stein wird mit " .. prozent(w.Edelader) .. " Chance zur nächstbesseren Steinsorte")
	end
	if w.Glueckskelle then
		table.insert(teile, "Jeder Ziegel bringt mit " .. prozent(w.Glueckskelle) .. " Chance fünfmal so viel Gold")
	end
	if w.DynamitRadius then
		table.insert(teile, "Dynamit sprengt " .. prozent(w.DynamitRadius) .. " größere Löcher")
	end
	if w.FundWert then
		table.insert(teile, "Funde bringen im Antiquitätenladen " .. prozent(w.FundWert) .. " mehr Gold")
	end
	if w.VeredelGold then
		table.insert(teile, "Polierte und verzauberte Ziegel bringen noch +" .. prozent(w.VeredelGold) .. " Gold")
	end
	if w.HauerTempo then
		table.insert(teile, "Steinhauer arbeiten " .. prozent(w.HauerTempo) .. " schneller")
	end
	if w.KraftDauer then
		table.insert(teile, "Aktive Kräfte halten " .. prozent(w.KraftDauer) .. " länger")
	end
	if w.KraftAbklingzeit then
		table.insert(teile, "Aktive Kräfte sind " .. prozent(w.KraftAbklingzeit) .. " schneller wieder bereit")
	end
	if w.RunenPlaetze then
		table.insert(teile, "Jedes Werkzeug hat " .. w.RunenPlaetze .. " Runenplatz mehr")
	end
	if w.RunenMax then
		table.insert(teile, "Runen gehen " .. w.RunenMax .. " Stufen höher")
	end
	if w.RunenPreis then
		table.insert(teile, "Runen kosten " .. prozent(w.RunenPreis) .. " weniger")
	end
	if w.StartWerkzeug then
		local werkzeug = GameConfig.Werkzeuge[w.StartWerkzeug]
		table.insert(teile, "Nach jedem Rebirth hast du schon alle Werkzeuge bis " .. (if werkzeug then werkzeug.Name else "?"))
	end
	if w.UpgradesBehalten then
		table.insert(teile, prozent(w.UpgradesBehalten) .. " jeder Upgrade-Stufe bleiben beim Rebirth")
	end
	if w.StartGold then
		table.insert(teile, "Nach jedem Rebirth hast du gleich " .. w.StartGold .. " Gold")
	end
	if w.RebirthPunkte then
		table.insert(teile, "Jeder Rebirth gibt " .. w.RebirthPunkte .. " Skillpunkte mehr")
	end
	if extra then
		table.insert(teile, (extra:gsub("%.$", "")))
	end
	return table.concat(teile, ". ") .. "."
end

-- Wie steht es um diese Fähigkeit? "gelernt", "lernbar" (alles davor gelernt) oder "gesperrt"
local function zustandVon(faehigkeit)
	local gelernt = daten.Skilltree.Gelernt
	if gelernt[faehigkeit.Id] then
		return "gelernt"
	end
	if faehigkeit.AbLevel and (spieler:GetAttribute("Level") or 1) < faehigkeit.AbLevel then
		return "gesperrt"
	end
	if faehigkeit.AbRebirth and (spieler:GetAttribute("RebirthsGesamt") or 0) < faehigkeit.AbRebirth then
		return "gesperrt"
	end
	for _, vorher in faehigkeit.Braucht or {} do
		if not gelernt[vorher] then
			return "gesperrt"
		end
	end
	return "lernbar"
end

-- Text für eine Fähigkeit, die eine Kraft oder Runen freischaltet
local function freischaltText(faehigkeit)
	local teile = {}
	if faehigkeit.Kraft then
		local kraft = GameConfig.kraft(faehigkeit.Kraft)
		if kraft then
			table.insert(teile, "Neue Kraft: " .. kraft.Name .. ". " .. kraft.Text .. " Danach " .. kraft.Abklingzeit
				.. " s warten. Auslösen mit Taste 1-6 oder dem Knopf unten am Bildschirm")
		end
	end
	for _, id in faehigkeit.Runen or {} do
		local rune = GameConfig.rune(id)
		if rune then
			table.insert(teile, "Neue Rune für Werkzeuge: " .. rune.Name .. " (" .. wirkungText(rune.ProStufe):gsub("%.$", "") .. " pro Stufe)")
		end
	end
	if #teile == 0 then
		return nil
	end
	return table.concat(teile, ". ")
end

function detailsAktualisieren()
	if not daten then
		return
	end
	local faehigkeit = ausgewaehlt and GameConfig.faehigkeit(ausgewaehlt)
	if not faehigkeit then
		detailName.Text = "Klick eine Fähigkeit an"
		detailText.Text = "Hell umrandet = kannst du jetzt lernen. Grau = lern erst die Fähigkeit darüber. Farbig = schon gelernt."
		lernen.Visible = false
		return
	end
	local zustand = zustandVon(faehigkeit)
	detailName.Text = faehigkeit.Name .. "  (" .. faehigkeit.Kosten .. " SP)"
	local zusatz = freischaltText(faehigkeit)
	local text = if next(faehigkeit.Wirkung or {}) or not zusatz then wirkungText(faehigkeit.Wirkung, faehigkeit.Text) else ""
	if zusatz then
		text = (if text ~= "" and text ~= "." then text .. " " else "") .. zusatz .. "." .. (if faehigkeit.Text and not next(faehigkeit.Wirkung or {}) then " " .. faehigkeit.Text else "")
	end
	if zustand == "gesperrt" then
		local fehlt = {}
		for _, vorher in faehigkeit.Braucht or {} do
			if not daten.Skilltree.Gelernt[vorher] then
				table.insert(fehlt, faehigkeitName(vorher))
			end
		end
		if #fehlt > 0 then
			text ..= "\nLern zuerst: " .. table.concat(fehlt, ", ")
		end
		if faehigkeit.AbLevel and (spieler:GetAttribute("Level") or 1) < faehigkeit.AbLevel then
			text ..= "\nGibt es erst ab Level " .. faehigkeit.AbLevel .. "."
		end
		if faehigkeit.AbRebirth and (spieler:GetAttribute("RebirthsGesamt") or 0) < faehigkeit.AbRebirth then
			text ..= "\nGibt es erst ab dem " .. faehigkeit.AbRebirth .. ". Rebirth."
		end
	elseif faehigkeit.AbLevel then
		text ..= "\n(ab Level " .. faehigkeit.AbLevel .. ")"
	end
	detailText.Text = text

	lernen.Visible = true
	if zustand == "gelernt" then
		lernen.Text = "Schon gelernt"
		knopfAktiv(lernen, false, GRUEN)
	elseif zustand == "gesperrt" then
		lernen.Text = "Noch gesperrt"
		knopfAktiv(lernen, false, GRUEN)
	elseif daten.Skilltree.Punkte < faehigkeit.Kosten then
		lernen.Text = "Zu wenig Punkte"
		knopfAktiv(lernen, false, GRUEN)
	else
		lernen.Text = "Lernen (" .. faehigkeit.Kosten .. " SP)"
		knopfAktiv(lernen, true, GRUEN)
	end
end

function skillFensterAktualisieren()
	if not daten then
		return
	end
	local b = daten.Skilltree
	punkteText.Text = "Skillpunkte: " .. b.Punkte
	-- Skillpunkte gibt es für jedes neue Level (nicht mehr für Gold)
	local level = spieler:GetAttribute("Level") or 1
	local ziegel = spieler:GetAttribute("LevelZiegel") or 0
	punktKaufen.Text = "Level " .. level .. ": noch " .. math.max(0, GameConfig.ziegelFuerLevel(level + 1) - ziegel) .. " Ziegel bis zum nächsten Punkt"
	knopfAktiv(punktKaufen, false, Color3.fromRGB(150, 90, 170))

	local zweigFarbe = {}
	local rebirths = spieler:GetAttribute("RebirthsGesamt") or 0
	for _, zweig in baum.Zweige do
		zweigFarbe[zweig.Id] = zweig.Farbe
		-- Reiter: aktiv = Farbe des Zweigs, gesperrt (erst nach Rebirths) = mit Schloss
		local k = reiterKnoepfe[zweig.Id]
		local zu = zweig.AbRebirth and rebirths < zweig.AbRebirth
		local gelernt, alle = 0, 0
		for _, f in baum.Faehigkeiten do
			if f.Zweig == zweig.Id then
				alle += 1
				if b.Gelernt[f.Id] then
					gelernt += 1
				end
			end
		end
		k.Text = (if zu then "🔒 " else "") .. zweig.Name .. " " .. gelernt .. "/" .. alle
		k.BackgroundColor3 = if zweig.Id == aktiverZweig then zweig.Farbe else MITTEL
		k.TextColor3 = if zu and zweig.Id ~= aktiverZweig then Color3.fromRGB(150, 140, 130) else Color3.new(1, 1, 1)
		zweigSeiten[zweig.Id].Visible = zweig.Id == aktiverZweig
	end
	flaecheRahmen.CanvasSize = UDim2.fromOffset(0, zweigHoehe[aktiverZweig] or 0)

	for _, faehigkeit in baum.Faehigkeiten do
		local k = knoten[faehigkeit.Id]
		local zustand = zustandVon(faehigkeit)
		local farbe = zweigFarbe[faehigkeit.Zweig] or GRUEN
		if zustand == "gelernt" then
			k.Knopf.BackgroundColor3 = farbe
			k.Knopf.TextColor3 = Color3.new(1, 1, 1)
			k.Rand.Thickness = 0
		elseif zustand == "lernbar" then
			k.Knopf.BackgroundColor3 = MITTEL
			k.Knopf.TextColor3 = HELL
			k.Rand.Color = farbe:Lerp(Color3.new(1, 1, 1), 0.4)
			k.Rand.Thickness = 2
		else
			k.Knopf.BackgroundColor3 = Color3.fromRGB(45, 42, 38)
			k.Knopf.TextColor3 = Color3.fromRGB(120, 115, 110)
			k.Rand.Thickness = 0
		end
		if faehigkeit.Id == ausgewaehlt then
			k.Rand.Color = Color3.new(1, 1, 1)
			k.Rand.Thickness = 3
		end
	end

	for _, l in linien do
		local an = b.Gelernt[l.Vorher] == true
		l.Linie.BackgroundColor3 = if an then Color3.fromRGB(220, 210, 190) else Color3.fromRGB(80, 75, 70)
	end

	detailsAktualisieren()
end

----------------------------------------------------------------------
-- Upgrades-Fenster
----------------------------------------------------------------------

-- Eine Liste mit Zeilen (für Upgrades und Antiquitäten): Erklärung oben, darunter scrollbar
local function listenFenster(name, titel, erklaerung, hoehe)
	local fenster = neuesFenster(name, 540, hoehe, titel)
	local info = label(fenster, 15, false)
	info.Position = UDim2.fromOffset(16, 44)
	info.Size = UDim2.new(1, -32, 0, 36)
	info.TextColor3 = GRAU
	info.TextWrapped = true
	info.TextYAlignment = Enum.TextYAlignment.Top
	info.Text = erklaerung

	local liste = Instance.new("ScrollingFrame")
	liste.Position = UDim2.fromOffset(12, 86)
	liste.Size = UDim2.new(1, -24, 1, -98)
	liste.BackgroundTransparency = 1
	liste.BorderSizePixel = 0
	liste.ScrollBarThickness = 6
	liste.AutomaticCanvasSize = Enum.AutomaticSize.Y
	liste.CanvasSize = UDim2.new()
	liste.Parent = fenster

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = liste
	return fenster, liste
end

-- Eine Zeile: Name, zwei Textzeilen und ein Knopf rechts
local function listenZeile(liste, nummer, farbe)
	local zeile = Instance.new("Frame")
	zeile.Size = UDim2.new(1, -8, 0, 70)
	zeile.BackgroundColor3 = MITTEL
	zeile.LayoutOrder = nummer
	zeile.Parent = liste
	ecken(zeile, 8)

	local streifen = Instance.new("Frame")
	streifen.Position = UDim2.fromOffset(0, 0)
	streifen.Size = UDim2.new(0, 6, 1, 0)
	streifen.BackgroundColor3 = farbe
	streifen.Parent = zeile
	ecken(streifen, 3)

	local name = label(zeile, 18, true)
	name.Position = UDim2.fromOffset(16, 6)
	name.Size = UDim2.new(1, -190, 0, 22)

	local zeile2 = label(zeile, 13, false)
	zeile2.Position = UDim2.fromOffset(16, 29)
	zeile2.Size = UDim2.new(1, -190, 0, 18)
	zeile2.TextColor3 = GRAU
	zeile2.TextWrapped = true

	local zeile3 = label(zeile, 13, false)
	zeile3.Position = UDim2.fromOffset(16, 47)
	zeile3.Size = UDim2.new(1, -190, 0, 18)

	local k = knopf(zeile, 14)
	k.AnchorPoint = Vector2.new(1, 0.5)
	k.Position = UDim2.new(1, -10, 0.5, 0)
	k.Size = UDim2.fromOffset(160, 40)
	k.TextWrapped = true

	return { Name = name, Zeile2 = zeile2, Zeile3 = zeile3, Knopf = k }
end

local upgradeFenster, upgradeListe = listenFenster(
	"UpgradesFenster",
	"Upgrades",
	"Bau deine Ausrüstung Stufe für Stufe mit Gold aus. Jede Stufe wird etwas teurer.",
	470
)

local upgradeZeilen = {}
for nummer, upgrade in GameConfig.Upgrades do
	if upgrade.Station then
		continue -- Werkstatt-Upgrades kauft man direkt an der Station
	end
	local z = listenZeile(upgradeListe, nummer, Color3.fromRGB(90, 160, 90))
	z.Name.Text = upgrade.Name
	z.Zeile2.Text = "Pro Stufe: " .. wirkungText(upgrade.ProStufe)
	z.Knopf.Activated:Connect(function()
		if z.Knopf.Active then
			ladenAktionEvent:FireServer("UpgradeKaufen", upgrade.Id)
		end
	end)
	upgradeZeilen[upgrade.Id] = z
end

local function upgradeFensterAktualisieren()
	if not daten then
		return
	end
	local gold = goldWert()
	for _, upgrade in GameConfig.Upgrades do
		local z = upgradeZeilen[upgrade.Id]
		if not z then
			continue -- Werkstatt-Upgrade (steht nicht im Laden)
		end
		local stufe = (daten.Upgrades and daten.Upgrades[upgrade.Id]) or 0
		-- Stufe als Kästchen: ■■■□□□
		z.Zeile3.Text = "Stufe " .. stufe .. " / " .. upgrade.MaxStufe
			.. (if upgrade.MaxStufe <= 15 then "   " .. string.rep("■", stufe) .. string.rep("□", upgrade.MaxStufe - stufe) else "")
		z.Zeile3.TextColor3 = Color3.fromRGB(150, 210, 150)
		if stufe >= upgrade.MaxStufe then
			z.Knopf.Text = "Ganz ausgebaut"
			knopfAktiv(z.Knopf, false, GRUEN)
		elseif upgrade.AbRebirth and (spieler:GetAttribute("RebirthsGesamt") or 0) < upgrade.AbRebirth then
			z.Knopf.Text = "Ab " .. upgrade.AbRebirth .. ". Rebirth"
			knopfAktiv(z.Knopf, false, GRUEN)
		elseif upgrade.AbLevel and (spieler:GetAttribute("Level") or 1) < upgrade.AbLevel then
			z.Knopf.Text = "Ab Level " .. upgrade.AbLevel
			knopfAktiv(z.Knopf, false, GRUEN)
		else
			local preis = GameConfig.upgradePreis(upgrade, stufe)
			z.Knopf.Text = "Ausbauen: " .. preis .. " Gold"
			knopfAktiv(z.Knopf, gold >= preis, GRUEN)
		end
	end
end

----------------------------------------------------------------------
-- Antiquitäten-Fenster
----------------------------------------------------------------------

local antikFenster, antikListe = listenFenster(
	"AntiquitaetenFenster",
	"Antiquitäten",
	"Hier kaufen wir alles, was du beim Graben in der Grube findest. Je tiefer du gräbst, desto öfter findest du etwas.",
	440
)

local antikZeilen = {}
for nummer, fund in GameConfig.Funde do
	local z = listenZeile(antikListe, nummer, Color3.fromRGB(255, 215, 110))
	z.Name.Text = fund.Name
	z.Zeile2.Text = "Wir zahlen " .. fund.Wert .. " Gold pro Stück"
	z.Knopf.Activated:Connect(function()
		if z.Knopf.Active then
			ladenAktionEvent:FireServer("Verkaufen", fund.Id)
		end
	end)
	antikZeilen[fund.Id] = z
end

-- Ganz unten: alles auf einmal verkaufen
local allesVerkaufen = knopf(antikListe, 18)
allesVerkaufen.Size = UDim2.new(1, -8, 0, 46)
allesVerkaufen.LayoutOrder = 1000
allesVerkaufen.Activated:Connect(function()
	if allesVerkaufen.Active then
		ladenAktionEvent:FireServer("Verkaufen")
	end
end)

local function antikFensterAktualisieren()
	local funde = spieler:FindFirstChild("Inventar") and spieler.Inventar:FindFirstChild("Funde")
	local gesamt = 0
	local faktor = spieler:GetAttribute("FundWert") or 1 -- Fähigkeit "Feilschen", Upgrade "Händlerwaage"
	for _, fund in GameConfig.Funde do
		local z = antikZeilen[fund.Id]
		local wert = funde and funde:FindFirstChild(fund.Id)
		local anzahl = if wert then wert.Value else 0
		local preis = fund.Wert * faktor
		gesamt += anzahl * preis
		z.Zeile2.Text = "Wir zahlen " .. math.floor(preis + 0.5) .. " Gold pro Stück"
		z.Zeile3.Text = "Du hast: " .. anzahl
		z.Zeile3.TextColor3 = if anzahl > 0 then Color3.fromRGB(255, 215, 110) else GRAU
		z.Knopf.Text = if anzahl > 0 then "Verkaufen: +" .. math.floor(anzahl * preis + 0.5) .. " Gold" else "Keine dabei"
		knopfAktiv(z.Knopf, anzahl > 0, Color3.fromRGB(200, 150, 40))
	end
	gesamt = math.floor(gesamt + 0.5)
	allesVerkaufen.Text = if gesamt > 0 then "Alles verkaufen: +" .. gesamt .. " Gold" else "Nichts zum Verkaufen"
	knopfAktiv(allesVerkaufen, gesamt > 0, Color3.fromRGB(200, 150, 40))
end

-- Funde ändern sich (neuer Fund, verkauft): Fenster aktuell halten
task.spawn(function()
	local funde = spieler:WaitForChild("Inventar"):WaitForChild("Funde")
	local function beobachten(wert)
		if wert:IsA("IntValue") then
			wert.Changed:Connect(antikFensterAktualisieren)
		end
	end
	funde.ChildAdded:Connect(function(wert)
		beobachten(wert)
		antikFensterAktualisieren()
	end)
	for _, wert in funde:GetChildren() do
		beobachten(wert)
	end
	antikFensterAktualisieren()
end)

----------------------------------------------------------------------
-- Hacken-Anzeige unten links
----------------------------------------------------------------------

local hud = Instance.new("ScreenGui")
hud.Name = "WerkzeugAnzeige"
hud.ResetOnSpawn = false
hud.Parent = spieler:WaitForChild("PlayerGui")

local hudKasten = Instance.new("Frame")
hudKasten.AnchorPoint = Vector2.new(0, 1)
hudKasten.Position = UDim2.new(0, 16, 1, -16)
hudKasten.Size = UDim2.fromOffset(230, 50)
hudKasten.BackgroundColor3 = DUNKEL
hudKasten.BackgroundTransparency = 0.2
hudKasten.Parent = hud
ecken(hudKasten, 10)
TouchSteuerung.hudAnpassen(hudKasten)
-- Auf dem Handy liegt unten links das Steuerkreuz: dort sitzt die Anzeige oben links
TouchSteuerung.position(hudKasten, UDim2.new(0, 16, 1, -16), UDim2.fromOffset(12, 8), Vector2.new(0, 0))

local hudName = label(hudKasten, 16, true)
hudName.Position = UDim2.fromOffset(12, 5)
hudName.Size = UDim2.new(1, -24, 0, 20)

-- Rechts oben im Kasten: wie viel Dynamit man hat
local hudDynamit = label(hudKasten, 13, true)
hudDynamit.AnchorPoint = Vector2.new(1, 0)
hudDynamit.Position = UDim2.new(1, -12, 0, 7)
hudDynamit.Size = UDim2.fromOffset(90, 18)
hudDynamit.TextXAlignment = Enum.TextXAlignment.Right
hudDynamit.TextColor3 = Color3.fromRGB(255, 130, 110)

local hudBalken = Instance.new("Frame")
hudBalken.Position = UDim2.fromOffset(12, 30)
hudBalken.Size = UDim2.new(1, -24, 0, 12)
hudBalken.BackgroundColor3 = Color3.fromRGB(20, 18, 15)
hudBalken.Parent = hudKasten
ecken(hudBalken, 6)

local hudFuellung = Instance.new("Frame")
hudFuellung.Size = UDim2.fromScale(1, 1)
hudFuellung.BackgroundColor3 = GRUEN
hudFuellung.Parent = hudBalken
ecken(hudFuellung, 6)

local hudZahl = label(hudBalken, 11, true)
hudZahl.Size = UDim2.fromScale(1, 1)
hudZahl.TextXAlignment = Enum.TextXAlignment.Center
hudZahl.TextStrokeTransparency = 0.3
hudZahl.ZIndex = 2

local function hudAktualisieren()
	local werkzeug = GameConfig.werkzeug(spieler:GetAttribute("Werkzeug") or "") or GameConfig.Werkzeuge[1]
	local stufe = spieler:GetAttribute("WerkzeugStufe") or 0
	hudName.Text = werkzeug.Name .. (if stufe > 0 then " +" .. stufe else "")
		.. (if spieler:GetAttribute("WerkzeugWeg") then "  (weggepackt)" else "")
	local dynamit = spieler:GetAttribute("Dynamit") or 0
	hudDynamit.Visible = dynamit > 0
	hudDynamit.Text = "TNT " .. dynamit .. TouchSteuerung.tasteText(GameConfig.Dynamit.Taste)
	hudName.TextColor3 = werkzeug.Farbe:Lerp(Color3.new(1, 1, 1), 0.4)
	if GameConfig.werkzeugEwig(werkzeug) then
		hudFuellung.Size = UDim2.fromScale(1, 1)
		hudFuellung.BackgroundColor3 = Color3.fromRGB(110, 100, 90)
		hudZahl.Text = "hält ewig"
		return
	end
	local rest = spieler:GetAttribute("WerkzeugHaltbarkeit") or 0
	local voll = GameConfig.werkzeugHaltbarkeit(werkzeug, stufe)
	local anteil = math.clamp(rest / math.max(1, voll), 0, 1)
	hudFuellung.Size = UDim2.fromScale(anteil, 1)
	hudFuellung.Visible = anteil > 0
	hudFuellung.BackgroundColor3 = if anteil > 0.5 then GRUEN elseif anteil > 0.2 then GOLD else ROT
	hudZahl.Text = math.ceil(rest) .. " / " .. voll
end

spieler:GetAttributeChangedSignal("Werkzeug"):Connect(hudAktualisieren)
spieler:GetAttributeChangedSignal("WerkzeugWeg"):Connect(hudAktualisieren)

-- Taste X (Handy: Knopf "Weg"): Werkzeug wegpacken oder wieder in die Hand nehmen
TouchSteuerung.knopf("WerkzeugWeg", {
	Text = "Weg",
	Taste = Enum.KeyCode.X,
	Farbe = Color3.fromRGB(110, 90, 60),
	Reihenfolge = 40,
	Druecken = function()
		ladenAktionEvent:FireServer("Wegpacken")
	end,
})
spieler:GetAttributeChangedSignal("WerkzeugHaltbarkeit"):Connect(hudAktualisieren)
spieler:GetAttributeChangedSignal("WerkzeugStufe"):Connect(hudAktualisieren)
spieler:GetAttributeChangedSignal("Dynamit"):Connect(hudAktualisieren)
TouchSteuerung.Geaendert:Connect(hudAktualisieren)
hudAktualisieren()

----------------------------------------------------------------------
-- Daten vom Server, Öffnen und Schließen
----------------------------------------------------------------------

local function allesAktualisieren()
	werkzeugFensterAktualisieren()
	skillFensterAktualisieren()
	upgradeFensterAktualisieren()
	antikFensterAktualisieren()
end

datenEvent.OnClientEvent:Connect(function(neu)
	daten = neu
	allesAktualisieren()
end)
ladenAktionEvent:FireServer("Daten") -- beim Start einmal nach unseren Daten fragen

-- Gold ändert sich: Knöpfe neu ein- oder ausgrauen
task.spawn(function()
	local leaderstats = spieler:WaitForChild("leaderstats")
	local gold = leaderstats:WaitForChild("Gold")
	gold.Changed:Connect(allesAktualisieren)
end)

local offenerLaden = nil -- Tür (Part) des Ladens, dessen Fenster offen ist

local function ladenTuer(ladenId)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	local beste, bester = nil, math.huge
	for _, eingang in CollectionService:GetTagged(GameConfig.Tags.Laden) do
		if eingang:GetAttribute("LadenId") == ladenId then
			local abstand = if wurzel then (eingang.Position - wurzel.Position).Magnitude else 0
			if abstand < bester then
				beste, bester = eingang, abstand
			end
		end
	end
	return beste
end

ladenOeffnenEvent.OnClientEvent:Connect(function(ladenId)
	werkzeugFenster.Visible = ladenId == "Werkzeuge"
	skillFenster.Visible = ladenId == "Faehigkeiten"
	upgradeFenster.Visible = ladenId == "Upgrades"
	antikFenster.Visible = ladenId == "Antiquitaeten"
	offenerLaden = ladenTuer(ladenId)
	UserInputService.MouseIconEnabled = true
	allesAktualisieren()
end)

RunService.RenderStepped:Connect(function()
	local offen = werkzeugFenster.Visible or skillFenster.Visible or upgradeFenster.Visible or antikFenster.Visible
	if not offen then
		return
	end
	-- Fenster offen: Maus freigeben, damit man die Knöpfe anklicken kann
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	-- Wer vom Laden weggeht, dem geht das Fenster von selbst zu
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if offenerLaden and wurzel and (offenerLaden.Position - wurzel.Position).Magnitude > 20 then
		werkzeugFenster.Visible = false
		skillFenster.Visible = false
		upgradeFenster.Visible = false
		antikFenster.Visible = false
	end
end)

----------------------------------------------------------------------
-- Nur in Studio: H = 1000 Gold zum Testen
----------------------------------------------------------------------

if RunService:IsStudio() and GameConfig.Test.GoldTaste then
	UserInputService.InputBegan:Connect(function(eingabe, vomSpielBenutzt)
		if not vomSpielBenutzt and eingabe.KeyCode == Enum.KeyCode.H then
			testGoldEvent:FireServer()
		end
	end)
end
