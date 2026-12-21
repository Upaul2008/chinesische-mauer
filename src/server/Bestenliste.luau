-- Bestenliste: wer ist der beste Baumeister? Drei Listen über ALLE Server hinweg:
--   Gold    verdientes Gold insgesamt (Statistik "GoldVerdient", wird beim Rebirth nicht weniger)
--   Mauer   gebaute Mauer insgesamt in Metern (aus Statistik "Gesetzt", zählt über alle Rebirths)
--   Steine  abgebaute Steine insgesamt (hängt im Kasino, solange dort nicht gespielt werden kann)
--   Kasino  der größte Gewinn bei einem einzigen Kasino-Spiel (Auszahlung minus Einsatz)
-- Die Einstellungen (Titel, wie viele Plätze, wie oft gelesen und geschrieben wird) stehen in
-- GameConfig.Bestenliste.
--
-- So funktioniert es:
--   - Jede Liste ist ein OrderedDataStore bei Roblox (sortierte Zahlen, Schlüssel = UserId).
--     Der Name hängt an GameConfig.DataStore.Version: Werden alle Spielstände zurückgesetzt,
--     fangen auch die Bestenlisten neu an.
--   - Alle paar Minuten (und beim Verlassen) schreibt der Server die Werte seiner Spieler hinein.
--     Ein Wert wird nur größer, nie kleiner (UpdateAsync mit "nur wenn höher").
--   - Jede Minute holt der Server die besten 10 jeder Liste.
--   - Alle paar Sekunden mischt er die Spieler dieses Servers mit ihren aktuellen Zahlen dazu
--     und schreibt das Ergebnis auf die Tafeln. So sieht man eigene Fortschritte sofort.
--   - Ohne Speicher (Studio ohne API-Zugriff) zeigen die Tafeln nur die Spieler dieses Servers.
--
-- Tafeln: zwei freistehende Ehrentafeln auf dem Stadtplatz vor der Werkstatt (Gold links,
-- Mauer rechts) und eine Tafel im Kasino an der hinteren Wand links.
--
-- Benutzt von: BestenlisteStart.server.luau (starten), Kasino.server.luau (kasinoGewinn).

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Statistik = require(script.Parent.Statistik)
local Deko = require(script.Parent.Deko)

local B = GameConfig.Bestenliste
local F = Deko.Farben

local Bestenliste = {}

local GROESSTE_ZAHL = 2 ^ 53 -- mehr kann eine Zahl in Luau nicht genau speichern

-- Meter Mauer pro gesetztem Ziegel (wie in MauerSlots: Abschnittslänge / Ziegel pro Abschnitt)
local S = GameConfig.MauerStrecke
local METER_PRO_ZIEGEL = GameConfig.ZiegelGroesse.Z * S.MeterProStud / (S.HoeheInZiegeln * S.DickeInZiegeln)

----------------------------------------------------------------------
-- Die Werte der Spieler auf diesem Server
----------------------------------------------------------------------

local kasinoRekord = {} -- [spieler] = größter Kasino-Gewinn in dieser Sitzung (oder aus der Liste)

local WERTE = {
	Gold = function(spieler)
		return Statistik.wert(spieler, "GoldVerdient")
	end,
	Mauer = function(spieler)
		return Statistik.wert(spieler, "Gesetzt") * METER_PRO_ZIEGEL
	end,
	Steine = function(spieler)
		return Statistik.wert(spieler, "Steine")
	end,
	Kasino = function(spieler)
		return kasinoRekord[spieler] or 0
	end,
}

local function ganz(wert)
	if type(wert) ~= "number" or wert ~= wert then
		return 0
	end
	return math.clamp(math.floor(wert), 0, GROESSTE_ZAHL)
end

function Bestenliste.wert(spieler, listeId)
	local f = WERTE[listeId]
	return if f then ganz(f(spieler)) else 0
end

-- Aufgerufen von Kasino.server, sobald ein Spiel entschieden ist.
-- reingewinn = Auszahlung minus Einsatz (verloren = 0 oder weniger, zählt dann nicht).
function Bestenliste.kasinoGewinn(spieler, reingewinn)
	if type(reingewinn) ~= "number" or reingewinn <= 0 then
		return
	end
	if reingewinn > (kasinoRekord[spieler] or 0) then
		kasinoRekord[spieler] = reingewinn
	end
end

----------------------------------------------------------------------
-- Speicher bei Roblox
----------------------------------------------------------------------

local speicher = {} -- [listeId] = OrderedDataStore
local speicherAn = false

local function speicherOeffnen()
	local einstellungen = GameConfig.DataStore
	if RunService:IsStudio() and not einstellungen.InStudioSpeichern then
		return
	end
	local ok, fehler = pcall(function()
		for _, liste in GameConfig.bestenListen() do
			local name = GameConfig.speicherName("Bestenliste_" .. liste.Id)
			speicher[liste.Id] = DataStoreService:GetOrderedDataStore(name)
		end
	end)
	speicherAn = ok
	if not ok then
		warn("[Bestenliste] Kein Speicher, die Tafeln zeigen nur diesen Server: " .. tostring(fehler))
	end
end

local geschrieben = {} -- [spieler] = { [listeId] = zuletzt geschriebener Wert }

local function darfSchreiben(spieler)
	-- Wer im Testmodus "nicht speichern" eingeschaltet hat, kommt auch nicht in die Bestenliste
	return speicherAn and not spieler:GetAttribute("TestNichtSpeichern")
end

local function schreiben(spieler)
	if not darfSchreiben(spieler) then
		return
	end
	local alt = geschrieben[spieler]
	if not alt then
		alt = {}
		geschrieben[spieler] = alt
	end
	local schluessel = tostring(spieler.UserId)
	for _, liste in GameConfig.bestenListen() do
		local wert = Bestenliste.wert(spieler, liste.Id)
		local ds = speicher[liste.Id]
		if ds and wert > 0 and wert > (alt[liste.Id] or 0) then
			local ok, fehler = pcall(function()
				ds:UpdateAsync(schluessel, function(bisher)
					if type(bisher) == "number" and bisher >= wert then
						return nil -- der gespeicherte Wert ist schon höher: nichts ändern
					end
					return wert
				end)
			end)
			if ok then
				alt[liste.Id] = wert
			else
				warn("[Bestenliste] Schreiben ging nicht (" .. liste.Id .. "): " .. tostring(fehler))
			end
		end
	end
end

-- Die besten Einträge jeder Liste aus dem Speicher: [listeId] = { {UserId, Wert}, ... }
local weltweit = {}
local zuletztGelesen = false

local function lesen()
	if not speicherAn then
		return
	end
	local allesOk = true
	for _, liste in GameConfig.bestenListen() do
		local ds = speicher[liste.Id]
		local ok, ergebnis = pcall(function()
			return ds:GetSortedAsync(false, B.Plaetze):GetCurrentPage()
		end)
		if ok and type(ergebnis) == "table" then
			local eintraege = {}
			for _, eintrag in ergebnis do
				local id = tonumber(eintrag.key)
				if id and type(eintrag.value) == "number" then
					table.insert(eintraege, { UserId = id, Wert = eintrag.value })
				end
			end
			weltweit[liste.Id] = eintraege
		else
			allesOk = false
			warn("[Bestenliste] Lesen ging nicht (" .. liste.Id .. "): " .. tostring(ergebnis))
		end
	end
	zuletztGelesen = allesOk
end

----------------------------------------------------------------------
-- Namen (Spieler, die gerade nicht da sind, kennt der Server nur als Nummer)
----------------------------------------------------------------------

local namen = {} -- [UserId] = Name
local namenSuche = {} -- [UserId] = true, solange gesucht wird

local function nameVon(userId)
	if namen[userId] then
		return namen[userId]
	end
	local spieler = Players:GetPlayerByUserId(userId)
	if spieler then
		namen[userId] = spieler.Name
		return spieler.Name
	end
	if not namenSuche[userId] then
		namenSuche[userId] = true
		task.spawn(function()
			local ok, name = pcall(function()
				return Players:GetNameFromUserIdAsync(userId)
			end)
			if ok and type(name) == "string" then
				namen[userId] = name
			end
			namenSuche[userId] = nil
		end)
	end
	return "Spieler " .. userId
end

----------------------------------------------------------------------
-- Rangliste: weltweite Einträge + Spieler auf diesem Server
----------------------------------------------------------------------

function Bestenliste.rangliste(listeId)
	local nachId = {}
	for _, eintrag in weltweit[listeId] or {} do
		nachId[eintrag.UserId] = eintrag.Wert
	end
	for _, spieler in Players:GetPlayers() do
		local wert = Bestenliste.wert(spieler, listeId)
		if listeId == "Kasino" then
			-- Den alten Rekord aus der Liste nicht vergessen, wenn der Spieler wieder da ist
			local alt = nachId[spieler.UserId] or 0
			if alt > (kasinoRekord[spieler] or 0) then
				kasinoRekord[spieler] = alt
			end
		end
		if wert > 0 and wert > (nachId[spieler.UserId] or 0) then
			nachId[spieler.UserId] = wert
		end
	end
	local liste = {}
	for id, wert in nachId do
		table.insert(liste, { UserId = id, Wert = wert })
	end
	table.sort(liste, function(a, b)
		if a.Wert ~= b.Wert then
			return a.Wert > b.Wert
		end
		return a.UserId < b.UserId
	end)
	while #liste > B.Plaetze do
		table.remove(liste)
	end
	for _, eintrag in liste do
		eintrag.Name = nameVon(eintrag.UserId)
	end
	return liste
end

-- 1234 -> "1.234", 12500000 -> "12,5 Mio."
function Bestenliste.zahlText(zahl)
	zahl = math.floor(zahl)
	local function komma(wert)
		local text = string.format("%.1f", wert):gsub("%.0$", "")
		return (text:gsub("%.", ","))
	end
	if zahl >= 1e15 then
		return komma(zahl / 1e15) .. " Brd."
	elseif zahl >= 1e12 then
		return komma(zahl / 1e12) .. " Bio."
	elseif zahl >= 1e9 then
		return komma(zahl / 1e9) .. " Mrd."
	elseif zahl >= 1e6 then
		return komma(zahl / 1e6) .. " Mio."
	end
	local text = tostring(zahl)
	local mitPunkten = text:reverse():gsub("(%d%d%d)", "%1."):reverse()
	return (mitPunkten:gsub("^%.", ""))
end

----------------------------------------------------------------------
-- Die Tafeln in der Welt
----------------------------------------------------------------------

local tafeln = {} -- { { Liste = listeId, Zeilen = { {Platz, Name, Wert}, ... }, Fuss = TextLabel } }

local function listeInfo(listeId)
	for _, liste in GameConfig.bestenListen() do
		if liste.Id == listeId then
			return liste
		end
	end
	error("Unbekannte Bestenliste: " .. tostring(listeId))
end

local function text(eltern, groesse, position, inhalt, farbe, schrift, ausrichtung)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = groesse
	l.Position = position
	l.Text = inhalt
	l.TextColor3 = farbe
	l.Font = schrift
	l.TextScaled = true
	l.TextXAlignment = ausrichtung or Enum.TextXAlignment.Center
	l.Parent = eltern
	return l
end

local CREME = Color3.fromRGB(250, 232, 190)
local GOLDTEXT = Color3.fromRGB(255, 210, 90)
local PLATZ_FARBEN = {
	Color3.fromRGB(255, 205, 60), -- Gold
	Color3.fromRGB(215, 215, 225), -- Silber
	Color3.fromRGB(215, 140, 80), -- Bronze
}

-- Die beschriftete Fläche (SurfaceGui) auf der Tafel
local function beschriften(brett, liste)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Bestenliste"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0.2
	gui.MaxDistance = 140
	gui.Parent = brett

	local rand = Instance.new("Frame")
	rand.Size = UDim2.new(1, -24, 1, -24)
	rand.Position = UDim2.fromOffset(12, 12)
	rand.BackgroundColor3 = Color3.fromRGB(70, 14, 18)
	rand.BorderSizePixel = 0
	rand.Parent = gui
	local linie = Instance.new("UIStroke")
	linie.Color = F.Gold
	linie.Thickness = 4
	linie.Parent = rand

	text(rand, UDim2.fromScale(0.2, 0.12), UDim2.fromScale(0, 0.015), liste.Zeichen or "榜", GOLDTEXT, Enum.Font.GothamBlack)
	text(rand, UDim2.fromScale(0.2, 0.12), UDim2.fromScale(0.8, 0.015), liste.Zeichen or "榜", GOLDTEXT, Enum.Font.GothamBlack)
	text(rand, UDim2.fromScale(0.62, 0.1), UDim2.fromScale(0.19, 0.02), liste.Titel, GOLDTEXT, Enum.Font.Antique)
	text(rand, UDim2.fromScale(0.8, 0.05), UDim2.fromScale(0.1, 0.12), liste.Untertitel, CREME, Enum.Font.GothamMedium)

	local strich = Instance.new("Frame")
	strich.Size = UDim2.new(0.9, 0, 0, 3)
	strich.Position = UDim2.fromScale(0.05, 0.185)
	strich.BackgroundColor3 = F.Gold
	strich.BorderSizePixel = 0
	strich.Parent = rand

	local zeilen = {}
	local hoehe = 0.72 / B.Plaetze
	for i = 1, B.Plaetze do
		local y = 0.2 + (i - 1) * hoehe
		local farbe = PLATZ_FARBEN[i] or CREME
		if i % 2 == 0 then
			local streifen = Instance.new("Frame")
			streifen.Size = UDim2.fromScale(0.94, hoehe)
			streifen.Position = UDim2.fromScale(0.03, y)
			streifen.BackgroundColor3 = Color3.fromRGB(95, 22, 26)
			streifen.BorderSizePixel = 0
			streifen.Parent = rand
		end
		local platz = text(rand, UDim2.fromScale(0.1, hoehe * 0.8), UDim2.fromScale(0.04, y + hoehe * 0.1), i .. ".", farbe, Enum.Font.GothamBlack, Enum.TextXAlignment.Left)
		local name = text(rand, UDim2.fromScale(0.5, hoehe * 0.7), UDim2.fromScale(0.15, y + hoehe * 0.15), "", farbe, Enum.Font.GothamBold, Enum.TextXAlignment.Left)
		local wert = text(rand, UDim2.fromScale(0.3, hoehe * 0.7), UDim2.fromScale(0.66, y + hoehe * 0.15), "", farbe, Enum.Font.GothamBold, Enum.TextXAlignment.Right)
		zeilen[i] = { Platz = platz, Name = name, Wert = wert }
	end

	local fuss = text(rand, UDim2.fromScale(0.9, 0.045), UDim2.fromScale(0.05, 0.935), "", Color3.fromRGB(210, 180, 140), Enum.Font.Gotham)
	table.insert(tafeln, { Liste = liste.Id, Zeilen = zeilen, Fuss = fuss })
end

-- Freistehende Ehrentafel mit zwei roten Säulen, goldenem Rahmen und kleinem Ziegeldach.
-- cf = Mitte am Boden, die Schrift zeigt in Blickrichtung von cf.
-- optionen.wand = true: ohne Säulen, zum Aufhängen an eine Wand (z. B. im Kasino).
function Bestenliste.tafel(cf, listeId, eltern, optionen)
	optionen = optionen or {}
	local liste = listeInfo(listeId)
	local wand = optionen.wand
	local breite = optionen.breite or 9
	local hoehe = optionen.hoehe or 11
	local unten = optionen.unten or 1.6 -- so hoch über dem Boden beginnt das Brett

	local m = Deko.modell("Bestenliste_" .. listeId, eltern)
	m:SetAttribute("Liste", listeId)

	local mitteY = unten + hoehe / 2
	local brett = Deko.teil("Tafel", Vector3.new(breite, hoehe, 0.4), cf * CFrame.new(0, mitteY, 0), F.Dunkelrot, Enum.Material.Wood, m)
	-- Goldener Rahmen (etwas vor dem Brett)
	local r = 0.35
	Deko.deko("Rahmen", Vector3.new(breite + 2 * r, r, 0.5), cf * CFrame.new(0, unten + hoehe + r / 2, -0.05), F.Gold, Enum.Material.Metal, m)
	Deko.deko("Rahmen", Vector3.new(breite + 2 * r, r, 0.5), cf * CFrame.new(0, unten - r / 2, -0.05), F.Gold, Enum.Material.Metal, m)
	for _, sx in { -1, 1 } do
		Deko.deko("Rahmen", Vector3.new(r, hoehe, 0.5), cf * CFrame.new(sx * (breite / 2 + r / 2), mitteY, -0.05), F.Gold, Enum.Material.Metal, m)
	end
	beschriften(brett, liste)

	local obenY = unten + hoehe + r
	if wand then
		-- Bemalter Balken und ein schmales Ziegel-Vordach über der Tafel (schräg zum Saal hin)
		Deko.teil("Balken", Vector3.new(breite + 1.4, 0.6, 0.7), cf * CFrame.new(0, obenY + 0.3, 0.1), F.Gruenblau, Enum.Material.Wood, m)
		Deko.keil("Vordach", Vector3.new(breite + 1.8, 0.9, 1.4), cf * CFrame.new(0, obenY + 1.05, -0.2), F.DachGelb, Enum.Material.ClayRoofTiles, m)
		Deko.deko("Firstkante", Vector3.new(breite + 1.9, 0.25, 0.3), cf * CFrame.new(0, obenY + 1.55, 0.35), F.Gold, Enum.Material.Metal, m)
		for _, sx in { -1, 1 } do
			Deko.lampion((cf * CFrame.new(sx * (breite / 2 + 1.1), obenY, -0.6)).Position, m, false)
		end
		return m
	end

	-- Steinsockel, zwei rote Säulen und ein Querbalken mit Dach
	Deko.teil("Sockel", Vector3.new(breite + 3, 0.6, 2), cf * CFrame.new(0, 0.3, 0), F.SteinDunkel, Enum.Material.Granite, m)
	local saeulenHoehe = obenY + 1.2
	for _, sx in { -1, 1 } do
		local fuss = (cf * CFrame.new(sx * (breite / 2 + 0.9), 0.6, 0)).Position
		Deko.saeule("Saeule", 1, saeulenHoehe - 0.6, fuss, F.Rot, Enum.Material.Wood, m)
		Deko.saeule("Saeulenfuss", 1.5, 0.6, fuss, F.Gold, Enum.Material.Metal, m)
	end
	Deko.teil("Balken", Vector3.new(breite + 3.4, 0.8, 0.9), cf * CFrame.new(0, saeulenHoehe - 0.4, 0), F.Gruenblau, Enum.Material.Wood, m)
	Deko.dach(m, cf * CFrame.new(0, saeulenHoehe, 0), breite + 2.4, 1.2, 2, F.DachGelb, { ueberstand = 0.8, ohneDetails = true })
	-- Lampions an den Dachecken (leuchten nachts)
	for _, sx in { -1, 1 } do
		Deko.lampion((cf * CFrame.new(sx * (breite / 2 + 1.6), saeulenHoehe - 0.2, -0.9)).Position, m, sx == 1)
	end
	return m
end

local function tafelnAuffrischen()
	local status
	if not speicherAn then
		status = "Nur Spieler auf diesem Server"
	elseif zuletztGelesen then
		status = "Alle Server · alle " .. B.LesenSekunden .. " Sekunden neu"
	else
		status = "Gerade keine Verbindung, zeige diesen Server"
	end
	local cache = {}
	for _, tafel in tafeln do
		local liste = cache[tafel.Liste]
		if not liste then
			liste = Bestenliste.rangliste(tafel.Liste)
			cache[tafel.Liste] = liste
		end
		local einheit = listeInfo(tafel.Liste).Einheit
		for i, zeile in tafel.Zeilen do
			local eintrag = liste[i]
			zeile.Name.Text = if eintrag then eintrag.Name else "—"
			zeile.Wert.Text = if eintrag then Bestenliste.zahlText(eintrag.Wert) .. " " .. einheit else ""
		end
		tafel.Fuss.Text = status
	end
end

----------------------------------------------------------------------
-- Wo die Tafeln stehen
----------------------------------------------------------------------

local function tafelnAufstellen()
	local ordner = Instance.new("Folder")
	ordner.Name = "Bestenlisten"
	ordner.Parent = workspace

	-- Stadtplatz: links und rechts vor der Werkstatt, die Schrift zeigt zur Hauptstraße (Süden)
	local werkstatt = GameConfig.Zonen.Verarbeitung.Position
	for _, platz in B.Stadtplatz do
		local p = werkstatt + platz.Versatz
		Bestenliste.tafel(CFrame.lookAt(p, p + Vector3.new(0, 0, 1)), platz.Liste, ordner)
	end

	-- Kasino: an der hinteren Wand links, die Schrift zeigt in den Saal
	task.spawn(function()
		local kasino = nil
		for _ = 1, 60 do
			local schild = workspace:FindFirstChild("Kasinoschild", true)
			if schild then
				kasino = schild
				break
			end
			task.wait(1)
		end
		if not kasino then
			warn("[Bestenliste] Kasino nicht gefunden, keine Kasino-Tafel")
			return
		end
		-- Das Schild hängt bei (0, Höhe - 2,6, -0,4) vom Kasino-Eingang (siehe KasinoBau.luau)
		local k = B.Kasino
		local eingang = kasino.CFrame * CFrame.new(0, -(k.HausHoehe - 2.6), 0.4)
		-- Die Rückwand des Kasinos finden: so tief ist der Saal
		local tiefe = 30
		local rueckwand = kasino.Parent and kasino.Parent:FindFirstChild("Rueckwand")
		if rueckwand and rueckwand:IsA("BasePart") then
			tiefe = eingang:PointToObjectSpace(rueckwand.Position).Z - rueckwand.Size.Z / 2
		end
		local cf = eingang * CFrame.new(k.X, 0, tiefe - k.WandAbstand)
		Bestenliste.tafel(cf, if GameConfig.Kasino.Spielbar then "Kasino" else "Steine", ordner, { wand = true, breite = 8, hoehe = 8.5, unten = 1.6 })
		tafelnAuffrischen()
	end)
end

----------------------------------------------------------------------
-- Start
----------------------------------------------------------------------

local gestartet = false

function Bestenliste.starten()
	if gestartet then
		return
	end
	gestartet = true
	speicherOeffnen()
	tafelnAufstellen()
	tafelnAuffrischen()

	Players.PlayerRemoving:Connect(function(spieler)
		-- Statistik vergisst die Zahlen erst nach 10 Sekunden, also jetzt noch schnell schreiben
		task.spawn(function()
			schreiben(spieler)
			geschrieben[spieler] = nil
			kasinoRekord[spieler] = nil
		end)
	end)

	game:BindToClose(function()
		for _, spieler in Players:GetPlayers() do
			task.spawn(schreiben, spieler)
		end
		task.wait(2)
	end)

	-- Lesen (jede Minute) und Schreiben (alle paar Minuten), dazwischen Tafeln auffrischen
	task.spawn(function()
		lesen()
		tafelnAuffrischen()
		local seitLesen, seitSchreiben = 0, 0
		while true do
			task.wait(B.TafelSekunden)
			seitLesen += B.TafelSekunden
			seitSchreiben += B.TafelSekunden
			if seitSchreiben >= B.SchreibenSekunden then
				seitSchreiben = 0
				for _, spieler in Players:GetPlayers() do
					schreiben(spieler)
				end
			end
			if seitLesen >= B.LesenSekunden then
				seitLesen = 0
				lesen()
			end
			tafelnAuffrischen()
		end
	end)
end

-- Für den Testmodus: sofort schreiben und neu lesen
function Bestenliste.jetztAktualisieren()
	for _, spieler in Players:GetPlayers() do
		schreiben(spieler)
	end
	lesen()
	tafelnAuffrischen()
	return speicherAn
end

return Bestenliste
