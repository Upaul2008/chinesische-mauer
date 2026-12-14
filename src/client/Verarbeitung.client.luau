-- Verarbeitung (Client): die Fenster der vier Werkstatt-Stationen mit den Minispielen.
--
-- Drückst du an einer Station E ("Benutzen"), geht ihr Fenster auf:
--   1. Schmelzofen:   "Einlegen" legt alle Steine hinein. Dann schnell tippen (Leertaste oder
--                     Knopf "Blasebalg"). Jeder Tipp heizt das Feuer an, von selbst kühlt es ab.
--                     Nur wenn es heiß genug ist, füllt sich der Balken.
--   2. Formpresse:    Gedrückt halten (Leertaste oder Knopf), bis die Form voll ist.
--   3. Kühlbecken:    Warten. Du darfst weggehen, unten in der Mitte siehst du den Fortschritt.
--                     Danach "Abholen".
--   4. Veredelungstisch: "Polieren" / "Verzaubern" (wenn im Skilltree gelernt).
-- Unten in jedem Fenster kannst du die Station verbessern (Upgrade für Gold).
-- Ist gerade eine andere Station dran, sagt das Fenster, wohin du gehen musst.
--
-- Was wirklich passiert, entscheidet der Server (siehe src/server/Verarbeitung.server.luau).
-- Dieses Skript liest die Attribute WerkbankPhase, WerkbankAnzahl, WerkbankArt,
-- WerkbankPhaseStart, WerkbankPhaseDauer und Kann_<Veredelung> am Spieler.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local TouchSteuerung = require(script.Parent.TouchSteuerung)
local Verarbeitung = GameConfig.Verarbeitung

local spieler = Players.LocalPlayer

local remotesOrdner = ReplicatedStorage:WaitForChild("Remotes")
local werkbankOeffnenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.WerkbankOeffnen)
local werkbankAktionEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.WerkbankAktion)
local fortschrittDatenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.FortschrittDaten)

local inventar = spieler:WaitForChild("Inventar")

-- Farben, damit alles zur Inventar-Anzeige oben rechts passt
local DUNKEL = Color3.fromRGB(40, 35, 30)
local HELL = Color3.fromRGB(235, 230, 220)
local GRAU = Color3.fromRGB(170, 160, 150)
local GRUEN = Color3.fromRGB(90, 160, 90)
local ORANGE = Color3.fromRGB(230, 120, 50)
local GESPERRT = Color3.fromRGB(90, 85, 80)

-- Namen der Schritte, wie sie im Fenster stehen
local SCHRITT_NAMEN = {
	Schmelzen = "Schmelzen",
	Formen = "Formen",
	Abkuehlen = "Abkühlen",
	Fertig = "Fertig",
	Poliert = "Polieren",
	Verzaubert = "Verzaubern",
}

----------------------------------------------------------------------
-- Kleine Bau-Werkzeuge für die Oberfläche
----------------------------------------------------------------------

local function ecken(objekt, radius)
	local ecke = Instance.new("UICorner")
	ecke.CornerRadius = UDim.new(0, radius)
	ecke.Parent = objekt
end

local function text(name, groesse, reihenfolge, eltern)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, groesse + 8)
	label.Font = if groesse >= 22 then Enum.Font.GothamBold else Enum.Font.GothamMedium
	label.TextSize = groesse
	label.TextColor3 = HELL
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.LayoutOrder = reihenfolge
	label.Text = ""
	label.Parent = eltern
	return label
end

-- Ein mehrzeiliger grauer Hinweistext
local function hinweis(name, reihenfolge, eltern)
	local label = text(name, 15, reihenfolge, eltern)
	label.TextColor3 = GRAU
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	return label
end

-- Ein Balken: dunkler Hintergrund, darin ein farbiger Teil, der von links nach rechts wächst
local function balken(name, hoehe, reihenfolge, eltern)
	local hintergrund = Instance.new("Frame")
	hintergrund.Name = name
	hintergrund.Size = UDim2.new(1, 0, 0, hoehe)
	hintergrund.BackgroundColor3 = Color3.fromRGB(20, 18, 15)
	hintergrund.LayoutOrder = reihenfolge
	hintergrund.Parent = eltern
	ecken(hintergrund, hoehe // 2)

	local fuellung = Instance.new("Frame")
	fuellung.Name = "Fuellung"
	fuellung.Size = UDim2.new(0, 0, 1, 0)
	fuellung.BackgroundColor3 = GRUEN
	fuellung.Parent = hintergrund
	ecken(fuellung, hoehe // 2)

	return hintergrund, fuellung
end

local function knopf(name, hoehe, reihenfolge, eltern)
	local k = Instance.new("TextButton")
	k.Name = name
	k.Size = UDim2.new(1, 0, 0, hoehe)
	k.BackgroundColor3 = GRUEN
	k.Font = Enum.Font.GothamBold
	k.TextSize = 19
	k.TextColor3 = Color3.new(1, 1, 1)
	k.TextWrapped = true
	k.LayoutOrder = reihenfolge
	k.Parent = eltern
	ecken(k, 8)
	return k
end

-- Ein Bereich im Fenster, der nur bei einem bestimmten Schritt zu sehen ist
local function seite(name, reihenfolge, eltern)
	local rahmen = Instance.new("Frame")
	rahmen.Name = name
	rahmen.BackgroundTransparency = 1
	rahmen.Size = UDim2.new(1, 0, 0, 0)
	rahmen.AutomaticSize = Enum.AutomaticSize.Y
	rahmen.LayoutOrder = reihenfolge
	rahmen.Visible = false
	rahmen.Parent = eltern

	local liste = Instance.new("UIListLayout")
	liste.SortOrder = Enum.SortOrder.LayoutOrder
	liste.Padding = UDim.new(0, 6)
	liste.Parent = rahmen
	return rahmen
end

-- Sekunden als "0:14" oder "2:05"
local function zeitText(sekunden)
	sekunden = math.max(0, math.ceil(sekunden))
	return string.format("%d:%02d", sekunden // 60, sekunden % 60)
end

local function prozent(faktor)
	return math.floor((faktor - 1) * 100 + 0.5) .. " %"
end

----------------------------------------------------------------------
-- Das Werkbank-Fenster
----------------------------------------------------------------------

local oberflaeche = Instance.new("ScreenGui")
oberflaeche.Name = "WerkbankFenster"
oberflaeche.ResetOnSpawn = false
oberflaeche.Parent = spieler:WaitForChild("PlayerGui")

local fenster = Instance.new("Frame")
fenster.Name = "Fenster"
fenster.AnchorPoint = Vector2.new(0.5, 0.5)
fenster.Position = UDim2.fromScale(0.5, 0.5)
fenster.Size = UDim2.fromOffset(380, 0)
fenster.AutomaticSize = Enum.AutomaticSize.Y
fenster.BackgroundColor3 = DUNKEL
fenster.BackgroundTransparency = 0.1
fenster.Visible = false
fenster.Parent = oberflaeche
ecken(fenster, 12)
TouchSteuerung.fensterAnpassen(fenster) -- passt auch auf kleine Handys

local innen = Instance.new("UIPadding")
innen.PaddingTop = UDim.new(0, 12)
innen.PaddingBottom = UDim.new(0, 16)
innen.PaddingLeft = UDim.new(0, 16)
innen.PaddingRight = UDim.new(0, 16)
innen.Parent = fenster

local liste = Instance.new("UIListLayout")
liste.SortOrder = Enum.SortOrder.LayoutOrder
liste.Padding = UDim.new(0, 6)
liste.Parent = fenster

local titel = text("Titel", 24, 0, fenster)
titel.Text = "Werkbank"

-- Schließen-Knopf oben rechts
local schliessen = Instance.new("TextButton")
schliessen.Name = "Schliessen"
schliessen.AnchorPoint = Vector2.new(1, 0)
schliessen.Position = UDim2.new(1, 0, 0, 0)
schliessen.Size = UDim2.fromOffset(30, 30)
schliessen.BackgroundColor3 = Color3.fromRGB(80, 70, 60)
schliessen.Font = Enum.Font.GothamBold
schliessen.TextSize = 18
schliessen.TextColor3 = HELL
schliessen.Text = "X"
-- Modal = true: Solange das Fenster offen ist, ist die Maus frei, auch in der Ich-Ansicht
-- (ganz reingezoomt) oder mit Shift-Lock. Sonst klebt der Cursor in der Mitte und dreht die Kamera.
schliessen.Modal = true
schliessen.Parent = titel
ecken(schliessen, 6)

-- Die Schritte oben: der aktuelle leuchtet
local schrittLeiste = text("Schritte", 15, 1, fenster)
schrittLeiste.RichText = true

-- Seite 1: Leer (Steine einlegen)
local leerSeite = seite("Leer", 10, fenster)
text("DabeiTitel", 17, 1, leerSeite).Text = "Du hast dabei:"
local artZeilen = {}
for nummer, art in GameConfig.Steinarten do
	local zeile = text("Stein_" .. art.Id, 17, 1 + nummer, leerSeite)
	zeile.TextColor3 = art.Farbe:Lerp(Color3.new(1, 1, 1), 0.3)
	artZeilen[art.Id] = zeile
end
local leerHinweis = hinweis("Hinweis", 20, leerSeite)
leerHinweis.Text = "Aus jedem Stein wird ein Ziegel (edle Steine geben mehr): erst schmelzen, dann formen, dann abkühlen lassen."
local einlegenKnopf = knopf("Einlegen", 44, 30, leerSeite)

-- Seite 2: Schmelzen (schnell tippen)
local schmelzSeite = seite("Schmelzen", 11, fenster)
hinweis("Hinweis", 1, schmelzSeite).Text = "Tippe schnell auf den Blasebalg (Leertaste oder Knopf)! "
	.. "Nur wenn das Feuer heiß genug ist (über dem weißen Strich), schmilzt der Stein."
text("HitzeTitel", 15, 2, schmelzSeite).Text = "Hitze"
local hitzeBalken, hitzeFuellung = balken("Hitze", 18, 3, schmelzSeite)
local strich = Instance.new("Frame")
strich.Name = "MindestHitze"
strich.AnchorPoint = Vector2.new(0.5, 0)
strich.Position = UDim2.new(Verarbeitung.Schmelzen.MindestHitze, 0, 0, -3)
strich.Size = UDim2.new(0, 3, 1, 6)
strich.BackgroundColor3 = Color3.new(1, 1, 1)
strich.BorderSizePixel = 0
strich.ZIndex = 2
strich.Parent = hitzeBalken
text("SchmelzTitel", 15, 4, schmelzSeite).Text = "Geschmolzen"
local _, schmelzFuellung = balken("Fortschritt", 18, 5, schmelzSeite)
local blasebalgKnopf = knopf("Blasebalg", 64, 6, schmelzSeite)
blasebalgKnopf.BackgroundColor3 = ORANGE
blasebalgKnopf.TextSize = 24
blasebalgKnopf.Text = "Blasebalg! (Leertaste)"

-- Seite 3: Formen (gedrückt halten)
local formSeite = seite("Formen", 12, fenster)
hinweis("Hinweis", 1, formSeite).Text = "Halte gedrückt (Leertaste oder Knopf), bis die Form voll ist. Loslassen pausiert nur."
text("FormTitel", 15, 2, formSeite).Text = "Geformt"
local _, formFuellung = balken("Fortschritt", 18, 3, formSeite)
local pressKnopf = knopf("Pressen", 64, 4, formSeite)
pressKnopf.BackgroundColor3 = Color3.fromRGB(110, 110, 160)
pressKnopf.TextSize = 24
pressKnopf.Text = "Gedrückt halten (Leertaste)"

-- Seite 4: Warten (Abkühlen, Polieren, Verzaubern)
local warteSeite = seite("Warten", 13, fenster)
local warteTitel = text("Titel", 18, 1, warteSeite)
local _, warteFuellung = balken("Fortschritt", 18, 2, warteSeite)
local warteRest = text("Rest", 16, 3, warteSeite)
warteRest.TextColor3 = GRAU
hinweis("Hinweis", 4, warteSeite).Text = "Du kannst solange weggehen, z. B. schon wieder graben. Unten in der Mitte siehst du, wie weit es ist."

-- Seite 5: Fertig (Abholen oder Veredeln)
local fertigSeite = seite("Fertig", 14, fenster)
local fertigTitel = text("Titel", 18, 1, fertigSeite)
local fertigHinweis = hinweis("Hinweis", 2, fertigSeite)
local abholenKnopf = knopf("Abholen", 44, 3, fertigSeite)
abholenKnopf.Text = "Abholen"
local veredelnKnoepfe = {}
for nummer, veredelung in Verarbeitung.Veredelungen do
	local k = knopf(veredelung.Id, 44, 3 + nummer, fertigSeite)
	veredelnKnoepfe[veredelung.Id] = k
end

-- Seite 6: Hier ist gerade nichts zu tun (eine andere Station ist dran)
local andereSeite = seite("Andere", 15, fenster)
local andereText = text("Text", 17, 1, andereSeite)
andereText.Size = UDim2.new(1, 0, 0, 0)
andereText.AutomaticSize = Enum.AutomaticSize.Y

-- Ganz unten: Diese Station verbessern
local upgradeSeite = seite("Upgrade", 50, fenster)
local trenner = Instance.new("Frame")
trenner.Name = "Trenner"
trenner.Size = UDim2.new(1, 0, 0, 2)
trenner.BackgroundColor3 = Color3.fromRGB(80, 70, 60)
trenner.BorderSizePixel = 0
trenner.LayoutOrder = 1
trenner.Parent = upgradeSeite
local upgradeName = text("Name", 18, 2, upgradeSeite)
upgradeName.TextColor3 = Color3.fromRGB(150, 210, 150)
local upgradeStufe = text("Stufe", 15, 3, upgradeSeite)
upgradeStufe.TextColor3 = Color3.fromRGB(150, 210, 150)
local upgradeText = hinweis("Wirkung", 4, upgradeSeite)
local upgradeKnopf = knopf("Kaufen", 40, 5, upgradeSeite)

----------------------------------------------------------------------
-- Kleiner Balken unten in der Mitte (wenn das Fenster zu ist)
----------------------------------------------------------------------

local mini = Instance.new("Frame")
mini.Name = "MiniFortschritt"
mini.AnchorPoint = Vector2.new(0.5, 1)
mini.Position = UDim2.new(0.5, 0, 1, -90)
mini.Size = UDim2.fromOffset(300, 0)
mini.AutomaticSize = Enum.AutomaticSize.Y
mini.BackgroundColor3 = DUNKEL
mini.BackgroundTransparency = 0.2
mini.Visible = false
mini.Parent = oberflaeche
ecken(mini, 10)
TouchSteuerung.hudAnpassen(mini)

local miniInnen = Instance.new("UIPadding")
miniInnen.PaddingTop = UDim.new(0, 6)
miniInnen.PaddingBottom = UDim.new(0, 8)
miniInnen.PaddingLeft = UDim.new(0, 10)
miniInnen.PaddingRight = UDim.new(0, 10)
miniInnen.Parent = mini

local miniListe = Instance.new("UIListLayout")
miniListe.SortOrder = Enum.SortOrder.LayoutOrder
miniListe.Padding = UDim.new(0, 3)
miniListe.Parent = mini

local miniText = text("Text", 15, 1, mini)
local miniBalken, miniFuellung = balken("Balken", 10, 2, mini)

----------------------------------------------------------------------
-- Was der Server über die Werkbank sagt
----------------------------------------------------------------------

local function zustand()
	local start = spieler:GetAttribute("WerkbankPhaseStart") or 0
	local dauer = spieler:GetAttribute("WerkbankPhaseDauer") or 0
	return {
		Phase = spieler:GetAttribute("WerkbankPhase"), -- nil = Werkbank ist leer
		Anzahl = spieler:GetAttribute("WerkbankAnzahl") or 0,
		Ziegel = spieler:GetAttribute("WerkbankZiegel") or spieler:GetAttribute("WerkbankAnzahl") or 0,
		Art = GameConfig.steinart(spieler:GetAttribute("WerkbankArt") or ""),
		Start = start,
		Dauer = dauer,
		Uebrig = math.max(0, start + dauer - workspace:GetServerTimeNow()),
	}
end

local function steineDabei()
	local summe = 0
	for _, art in GameConfig.Steinarten do
		local anzahl = inventar:FindFirstChild(art.Id)
		local wert = if anzahl then anzahl.Value else 0
		summe += wert
		artZeilen[art.Id].Text = "   " .. art.Name .. ": " .. wert
		artZeilen[art.Id].Visible = wert > 0 or art.Id == "Rohstein"
	end
	return summe
end

-- Wie lange dauern alle drei Schritte zusammen für so viele Steine? (mit Upgrades)
local function gesamtDauer(anzahl)
	local tempo = (spieler:GetAttribute("ZeitProStein") or Verarbeitung.ZeitProStein) / Verarbeitung.ZeitProStein
	local summe = 0
	summe += GameConfig.schrittDauer(Verarbeitung.Schmelzen, anzahl) * (spieler:GetAttribute("TempoSchmelzen") or 1)
	summe += GameConfig.schrittDauer(Verarbeitung.Formen, anzahl) * (spieler:GetAttribute("TempoFormen") or 1)
	summe += GameConfig.schrittDauer(Verarbeitung.Abkuehlen, anzahl) * (spieler:GetAttribute("TempoAbkuehlen") or 1)
	return summe * tempo
end

----------------------------------------------------------------------
-- Die Minispiele (Schmelzen und Formen laufen hier auf dem Client)
----------------------------------------------------------------------

-- Der Zustand liegt in einem gemeinsamen Modul, damit WerkstattEffekte.client.luau
-- die Animationen passend zum Minispiel zeigen kann.
local spiel = require(script.Parent.WerkstattZustand)
spiel.PhaseStart = nil -- an welchem Schritt gerade gespielt wird (ändert sich bei jedem neuen Schritt)
spiel.GemeldetUm = nil -- wann wir dem Server "fertig" geschickt haben

-- Gehört dieser Schritt zur Station, deren Fenster gerade offen ist?
local function stationIstDran(phase)
	local station = GameConfig.stationFuerSchritt(phase or "")
	return station ~= nil and station.Id == spiel.Station
end

local function blasebalgTipp()
	-- Upgrade "Größerer Blasebalg": jeder Tipp heizt mehr
	local staerke = spieler:GetAttribute("Blasebalg") or 1
	spiel.Hitze = math.min(1, spiel.Hitze + Verarbeitung.Schmelzen.HitzeProTipp * staerke)
	spiel.LetzterTipp = os.clock()
	-- Der Knopf zuckt kurz, damit sich das Tippen nach etwas anfühlt
	blasebalgKnopf.Size = UDim2.new(0.94, 0, 0, 60)
	task.delay(0.06, function()
		blasebalgKnopf.Size = UDim2.new(1, 0, 0, 64)
	end)
end

-- Leertaste: tippen beim Schmelzen, halten beim Formen. Solange das Fenster offen ist,
-- springt die Figur dabei nicht (Sink = die Taste wird nur hier benutzt).
local function leertaste(_, eingabeZustand)
	local phase = spieler:GetAttribute("WerkbankPhase")
	if not stationIstDran(phase) then
		return Enum.ContextActionResult.Pass -- hier gibt es nichts zu tippen: normal springen
	end
	if phase == "Schmelzen" and eingabeZustand == Enum.UserInputState.Begin then
		blasebalgTipp()
	elseif phase == "Formen" then
		spiel.Gehalten = eingabeZustand == Enum.UserInputState.Begin
	end
	return Enum.ContextActionResult.Sink
end

-- Maus oder Finger auf den Knöpfen
local function istDruecken(eingabe)
	return eingabe.UserInputType == Enum.UserInputType.MouseButton1 or eingabe.UserInputType == Enum.UserInputType.Touch
end

blasebalgKnopf.InputBegan:Connect(function(eingabe)
	if istDruecken(eingabe) then
		blasebalgTipp()
	end
end)
pressKnopf.InputBegan:Connect(function(eingabe)
	if istDruecken(eingabe) then
		spiel.Gehalten = true
	end
end)
-- Loslassen zählt überall, auch wenn die Maus inzwischen neben dem Knopf ist
UserInputService.InputEnded:Connect(function(eingabe)
	if istDruecken(eingabe) then
		spiel.Gehalten = false
	end
end)

-- Jedes Bild: Minispiel weiterrechnen
local function minispielSchritt(z, dt)
	if spiel.PhaseStart ~= z.Start then
		-- Ein neuer Schritt hat angefangen: von vorn
		spiel.PhaseStart = z.Start
		spiel.Fortschritt = 0
		spiel.Hitze = 0
		spiel.Gehalten = false
		spiel.GemeldetUm = nil
	end
	if (z.Phase ~= "Schmelzen" and z.Phase ~= "Formen") or not stationIstDran(z.Phase) then
		return
	end
	local dauer = math.max(0.5, z.Dauer)

	if z.Phase == "Schmelzen" then
		spiel.Hitze = math.max(0, spiel.Hitze - Verarbeitung.Schmelzen.Abkuehlen * dt)
		if spiel.Hitze >= Verarbeitung.Schmelzen.MindestHitze then
			spiel.Fortschritt = math.min(1, spiel.Fortschritt + dt / dauer)
		end
	elseif spiel.Gehalten then
		spiel.Fortschritt = math.min(1, spiel.Fortschritt + dt / dauer)
	end

	-- Fertig? Dem Server Bescheid sagen (und nach 1 Sekunde nochmal, falls es nicht geklappt hat)
	if spiel.Fortschritt >= 1 and (not spiel.GemeldetUm or os.clock() - spiel.GemeldetUm > 1) then
		spiel.GemeldetUm = os.clock()
		werkbankAktionEvent:FireServer(z.Phase)
	end
end

----------------------------------------------------------------------
-- Anzeige aktualisieren
----------------------------------------------------------------------

local function schritteText(phase)
	local reihe = { "Schmelzen", "Formen", "Abkuehlen", "Veredeln" }
	local teile = {}
	for _, name in reihe do
		local aktiv = name == phase or (name == "Veredeln" and (phase == "Fertig" or phase == "Poliert" or phase == "Verzaubert"))
		local anzeigeName = if name == "Abkuehlen" then "Abkühlen" else name
		if aktiv then
			table.insert(teile, '<b><font color="#FFB060">' .. anzeigeName .. "</font></b>")
		else
			table.insert(teile, anzeigeName)
		end
	end
	return table.concat(teile, "  ›  ")
end

-- Welche Seite zeigt diese Station bei diesem Schritt?
local function seiteFuer(stationId, phase)
	if stationId == "Ofen" then
		if phase == nil then
			return "Leer"
		elseif phase == "Schmelzen" then
			return "Schmelzen"
		end
	elseif stationId == "Presse" and phase == "Formen" then
		return "Formen"
	elseif stationId == "Kuehlbecken" then
		if phase == "Abkuehlen" then
			return "Warten"
		elseif phase == "Fertig" then
			return "Fertig"
		end
	elseif stationId == "Veredelung" then
		if phase == "Poliert" or phase == "Verzaubert" then
			return "Warten"
		elseif phase == "Fertig" then
			return "Fertig"
		end
	end
	return "Andere"
end

-- Text für "Hier ist gerade nichts zu tun"
local function andererText(z)
	if z.Phase == nil then
		if spiel.Station == "Veredelung" then
			return "Hier veredelst du fertige Ziegel. Leg erst Steine in den Schmelzofen (1)."
		end
		return "Die Werkstatt ist leer. Leg deine Steine in den Schmelzofen (1)."
	end
	local station = GameConfig.stationFuerSchritt(z.Phase)
	local wo = if station then station.Name .. " (" .. station.Nummer .. ")" else "eine andere Station"
	if z.Phase == "Schmelzen" or z.Phase == "Formen" then
		return "Jetzt ist der " .. wo .. " dran: " .. SCHRITT_NAMEN[z.Phase] .. ". Geh zur leuchtenden Station!"
	end
	return SCHRITT_NAMEN[z.Phase] .. " läuft am " .. wo .. ", fertig in " .. zeitText(z.Uebrig) .. "."
end

-- Stufen der Upgrades (schickt der Server nach jedem Kauf)
local upgradeStufen = {}
fortschrittDatenEvent.OnClientEvent:Connect(function(daten)
	if type(daten) == "table" and type(daten.Upgrades) == "table" then
		upgradeStufen = daten.Upgrades
	end
end)

local function goldWert()
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	return if gold then gold.Value else 0
end

-- Was ein Upgrade pro Stufe bewirkt, als Text
local function upgradeWirkungText(upgrade)
	local teile = {}
	local w = upgrade.ProStufe
	if w.Blasebalg then
		table.insert(teile, "Jeder Tipp heizt " .. math.floor(w.Blasebalg * 100 + 0.5) .. " % mehr")
	end
	for name, schritt in { ZeitSchmelzen = "Schmelzen", ZeitFormen = "Formen", ZeitAbkuehlen = "Abkühlen", ZeitVeredeln = "Veredeln" } do
		if w[name] then
			table.insert(teile, schritt .. " geht " .. math.floor(-w[name] * 100 + 0.5) .. " % schneller")
		end
	end
	if w.VeredelGold then
		table.insert(teile, "veredelte Ziegel +" .. math.floor(w.VeredelGold * 100 + 0.5) .. " % Gold")
	end
	return "Pro Stufe: " .. table.concat(teile, ", ") .. "."
end

local function upgradeAktualisieren()
	local upgrade = GameConfig.stationsUpgrade(spiel.Station or "")
	upgradeSeite.Visible = upgrade ~= nil
	if not upgrade then
		return
	end
	local stufe = upgradeStufen[upgrade.Id] or 0
	upgradeName.Text = "Verbessern: " .. upgrade.Name
	upgradeStufe.Text = "Stufe " .. stufe .. " / " .. upgrade.MaxStufe .. "   " .. string.rep("■", stufe) .. string.rep("□", upgrade.MaxStufe - stufe)
	upgradeText.Text = upgradeWirkungText(upgrade)
	if stufe >= upgrade.MaxStufe then
		upgradeKnopf.Text = "Ganz ausgebaut"
		upgradeKnopf.BackgroundColor3 = GESPERRT
		upgradeKnopf.AutoButtonColor = false
	else
		local preis = GameConfig.upgradePreis(upgrade, stufe)
		local genug = goldWert() >= preis
		upgradeKnopf.Text = "Ausbauen: " .. preis .. " Gold"
		upgradeKnopf.BackgroundColor3 = if genug then GRUEN else GESPERRT
		upgradeKnopf.AutoButtonColor = genug
	end
end

local function fensterAktualisieren(z)
	local phase = z.Phase
	local station = GameConfig.station(spiel.Station or "")
	titel.Text = if station then station.Nummer .. "  " .. station.Name else "Werkstatt"

	local welche = seiteFuer(spiel.Station, phase)
	leerSeite.Visible = welche == "Leer"
	schmelzSeite.Visible = welche == "Schmelzen"
	formSeite.Visible = welche == "Formen"
	warteSeite.Visible = welche == "Warten"
	fertigSeite.Visible = welche == "Fertig"
	andereSeite.Visible = welche == "Andere"
	schrittLeiste.Visible = phase ~= nil
	schrittLeiste.Text = schritteText(phase)
	upgradeAktualisieren()

	if welche == "Andere" then
		andereText.Text = andererText(z)
	elseif welche == "Leer" then
		local platz = spieler:GetAttribute("OfenPlatz") or Verarbeitung.OfenPlatz
		local dabei = math.min(steineDabei(), platz)
		leerHinweis.Text = "In den Ofen passen " .. platz .. " Steine auf einmal (größerer Ofen im Upgrades-Laden). "
			.. "Aus jedem Stein wird ein Ziegel: erst schmelzen, dann formen, dann abkühlen lassen."
		einlegenKnopf.BackgroundColor3 = if dabei > 0 then GRUEN else GESPERRT
		einlegenKnopf.AutoButtonColor = dabei > 0
		einlegenKnopf.Text = if dabei > 0
			then dabei .. " Steine einlegen (ca. " .. zeitText(gesamtDauer(dabei)) .. ")"
			else "Keine Steine dabei"
	elseif welche == "Schmelzen" then
		hitzeFuellung.Size = UDim2.new(spiel.Hitze, 0, 1, 0)
		local heissGenug = spiel.Hitze >= Verarbeitung.Schmelzen.MindestHitze
		hitzeFuellung.BackgroundColor3 = if heissGenug then Color3.fromRGB(255, 90, 40) else Color3.fromRGB(120, 140, 200)
		schmelzFuellung.Size = UDim2.new(spiel.Fortschritt, 0, 1, 0)
		schmelzFuellung.BackgroundColor3 = ORANGE
	elseif welche == "Formen" then
		formFuellung.Size = UDim2.new(spiel.Fortschritt, 0, 1, 0)
		pressKnopf.BackgroundColor3 = if spiel.Gehalten then Color3.fromRGB(150, 150, 210) else Color3.fromRGB(110, 110, 160)
	elseif welche == "Fertig" then
		fertigTitel.Text = z.Ziegel .. " Ziegel sind fertig!"
		local amTisch = spiel.Station == "Veredelung"
		for _, veredelung in Verarbeitung.Veredelungen do
			local k = veredelnKnoepfe[veredelung.Id]
			local frei = spieler:GetAttribute("Kann_" .. veredelung.Id) == true
			-- Veredeln geht nur am Veredelungstisch
			k.Visible = amTisch
			k.AutoButtonColor = frei
			k.BackgroundColor3 = if frei then veredelung.Farbe:Lerp(Color3.new(0, 0, 0), 0.3) else GESPERRT
			if frei then
				local tempo = (spieler:GetAttribute("ZeitProStein") or Verarbeitung.ZeitProStein) / Verarbeitung.ZeitProStein
				local dauer = GameConfig.schrittDauer(veredelung, z.Anzahl) * tempo * (spieler:GetAttribute("TempoVeredeln") or 1)
				local faktor = veredelung.Faktor + (spieler:GetAttribute("VeredelGold") or 0)
				k.Text = veredelung.Name .. ": +" .. prozent(faktor) .. " Gold (" .. zeitText(dauer) .. ")"
			else
				k.Text = veredelung.Name .. " (gesperrt: im Skilltree unter Handwerk lernen)"
			end
		end
		fertigHinweis.Text = if amTisch
			then "Veredelte Ziegel bringen mehr Gold an der Mauer, dauern aber länger."
			else "Oder bring sie zum Veredelungstisch (4): Polierte und verzauberte Ziegel bringen mehr Gold."
	else
		-- Abkühlen, Polieren oder Verzaubern: warten
		warteTitel.Text = SCHRITT_NAMEN[phase] .. " ..."
		local anteil = if z.Dauer > 0 then 1 - z.Uebrig / z.Dauer else 1
		warteFuellung.Size = UDim2.new(anteil, 0, 1, 0)
		local veredelung = GameConfig.veredelung(phase)
		warteFuellung.BackgroundColor3 = if veredelung then veredelung.Farbe else Color3.fromRGB(110, 150, 200)
		warteRest.Text = z.Ziegel .. " Ziegel, fertig in " .. zeitText(z.Uebrig)
	end
end

local function miniAktualisieren(z)
	local phase = z.Phase
	mini.Visible = phase ~= nil and not fenster.Visible
	if not mini.Visible then
		return
	end
	if phase == "Schmelzen" or phase == "Formen" then
		local station = GameConfig.stationFuerSchritt(phase)
		miniText.Text = "Werkstatt wartet auf dich: " .. SCHRITT_NAMEN[phase] .. (if station then " am " .. station.Name else "")
		miniBalken.Visible = false
	elseif phase == "Fertig" then
		miniText.Text = "Ziegel fertig! Hol sie am Kühlbecken ab."
		miniBalken.Visible = false
	else
		miniText.Text = "Werkstatt: " .. SCHRITT_NAMEN[phase] .. ", fertig in " .. zeitText(z.Uebrig)
		miniBalken.Visible = true
		miniFuellung.Size = UDim2.new(if z.Dauer > 0 then 1 - z.Uebrig / z.Dauer else 1, 0, 1, 0)
		local veredelung = GameConfig.veredelung(phase)
		miniFuellung.BackgroundColor3 = if veredelung then veredelung.Farbe else Color3.fromRGB(110, 150, 200)
	end
end

----------------------------------------------------------------------
-- Öffnen, Schließen, Knöpfe
----------------------------------------------------------------------

local LEERTASTE_AKTION = "WerkbankLeertaste"

local function oeffnen(stationId)
	spiel.Station = if type(stationId) == "string" then stationId else "Ofen"
	spiel.Gehalten = false
	fenster.Visible = true
	UserInputService.MouseIconEnabled = true
	-- Hohe Priorität, damit die Leertaste vor dem Springen drankommt
	ContextActionService:BindActionAtPriority(LEERTASTE_AKTION, leertaste, false, Enum.ContextActionPriority.High.Value + 10, Enum.KeyCode.Space)
end

-- Beim Schließen bestimmt wieder die Kamera, was die Maus macht (z. B. Ich-Ansicht oder Shift-Lock)
local function schliessenFenster()
	fenster.Visible = false
	spiel.Gehalten = false
	spiel.Station = nil
	ContextActionService:UnbindAction(LEERTASTE_AKTION)
end

werkbankOeffnenEvent.OnClientEvent:Connect(oeffnen)
schliessen.Activated:Connect(schliessenFenster)

-- Doppelklicks abfangen
local letzterKlick = 0
local function aktion(name, extra)
	if os.clock() - letzterKlick < 0.4 then
		return
	end
	letzterKlick = os.clock()
	werkbankAktionEvent:FireServer(name, extra)
end

upgradeKnopf.Activated:Connect(function()
	local upgrade = GameConfig.stationsUpgrade(spiel.Station or "")
	if upgrade then
		aktion("Upgrade", upgrade.Id)
	end
end)

einlegenKnopf.Activated:Connect(function()
	if steineDabei() > 0 then
		aktion("Einlegen")
	end
end)
abholenKnopf.Activated:Connect(function()
	aktion("Abholen")
end)
for _, veredelung in Verarbeitung.Veredelungen do
	veredelnKnoepfe[veredelung.Id].Activated:Connect(function()
		if spieler:GetAttribute("Kann_" .. veredelung.Id) then
			aktion(veredelung.Id)
		end
	end)
end

-- Wie weit ist der Spieler von der Station weg, deren Fenster offen ist?
local function abstandZurStation()
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return math.huge
	end
	local naechster = math.huge
	for _, werkbank in CollectionService:GetTagged(GameConfig.Tags.Werkbank) do
		local stationId = werkbank:GetAttribute("Station")
		if stationId == nil or stationId == spiel.Station then
			local position = if werkbank:IsA("Model") then werkbank:GetPivot().Position else werkbank.Position
			naechster = math.min(naechster, (position - wurzel.Position).Magnitude)
		end
	end
	return naechster
end

RunService.RenderStepped:Connect(function(dt)
	if fenster.Visible then
		-- Fenster offen: Maus freigeben, damit man die Knöpfe anklicken kann
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		-- Wer von der Werkbank weggeht, dem geht das Fenster von selbst zu
		if abstandZurStation() > Verarbeitung.Reichweite + 5 then
			schliessenFenster()
		end
	end

	local z = zustand()
	-- Die Minispiele laufen nur, solange das Fenster offen ist
	if fenster.Visible then
		minispielSchritt(z, dt)
		fensterAktualisieren(z)
	end
	miniAktualisieren(z)
end)
