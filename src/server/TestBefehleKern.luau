-- TestBefehleKern: die Cheats für alles, was es im Grundspiel gibt.
-- (Gold, Steine, Ziegel, Werkzeuge, Skilltree, Upgrades, Fahrzeuge, Werkstatt, Mauer,
--  Rebirth, Teleport, Spielstand.) Wie man Befehle anmeldet: siehe TestBefehle.luau.

local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Fortschritt = require(script.Parent.Fortschritt)
local FahrzeugBesitz = require(script.Parent.FahrzeugBesitz)
local MauerSlots = require(script.Parent.MauerSlots)
local TestBefehle = require(script.Parent.TestBefehle)

local neu = TestBefehle.neu
local zahlText = TestBefehle.zahlText

local function inventar(spieler)
	return spieler:FindFirstChild("Inventar")
end

local function steinartOptionen(mitAllen)
	local liste = {}
	if mitAllen then
		table.insert(liste, { Id = "Alle", Name = "Alle Sorten" })
	end
	for _, art in GameConfig.Steinarten do
		table.insert(liste, { Id = art.Id, Name = art.Name })
	end
	return liste
end

-- Für "Alle" alle Steinarten, sonst nur die eine
local function gewaehlteArten(optionId)
	if optionId == nil or optionId == "Alle" then
		return GameConfig.Steinarten
	end
	local art = GameConfig.steinart(optionId)
	return if art then { art } else {}
end

local function wertvollsteArt()
	local beste = GameConfig.Steinarten[1]
	for _, art in GameConfig.Steinarten do
		if art.Wert > beste.Wert then
			beste = art
		end
	end
	return beste
end

----------------------------------------------------------------------
-- Schnell: die wichtigsten Schalter und ein "reich werden"-Knopf
----------------------------------------------------------------------

neu({
	Id = "ReichWerden",
	Kategorie = "Schnell",
	Name = "Reich werden",
	Text = "+10 Mio. Gold, +100 Skillpunkte, +100 Dynamit",
	Alles = 1,
	Ausfuehren = function(spieler)
		local gold = TestBefehle.gold(spieler)
		if gold then
			gold.Value += 10000000
		end
		local d = Fortschritt.holen(spieler)
		d.Skilltree.Punkte += 100
		d.Werkzeuge.Dynamit += 100
		Fortschritt.aktualisieren(spieler)
		return "+10 Mio. Gold, +100 Skillpunkte, +100 Dynamit"
	end,
})

neu({ Id = "Turbo", Kategorie = "Schnell", Name = "Turbo-Werkstatt", Schalter = "TestTurbo", Text = "Schmelzen, Formen, Abkühlen und Veredeln dauern fast nichts. Ziegel setzen geht sofort." })
neu({ Id = "SuperGraben", Kategorie = "Schnell", Name = "Super-Graben", Schalter = "TestSuperGraben", Text = "Viel größere Krater, fast keine Pause zwischen den Schlägen, größere Reichweite." })
neu({ Id = "UnendlichTragen", Kategorie = "Schnell", Name = "Unendlich tragen", Schalter = "TestUnendlichTragen", Text = "Der Rucksack wird nie voll." })
neu({ Id = "KeineAbnutzung", Kategorie = "Schnell", Name = "Werkzeuge gehen nie kaputt", Schalter = "TestKeineAbnutzung" })
neu({ Id = "GoldMal10", Kategorie = "Schnell", Name = "10x Gold pro Ziegel", Schalter = "TestGoldMal10" })

----------------------------------------------------------------------
-- Geld und Sachen
----------------------------------------------------------------------

neu({
	Id = "GoldGeben",
	Kategorie = "Geld",
	Name = "Gold dazu",
	Zahl = 100000,
	Ausfuehren = function(spieler, zahl)
		local gold = TestBefehle.gold(spieler)
		if not gold then
			return "Noch kein Gold-Zähler da (kurz warten)."
		end
		gold.Value = math.max(0, gold.Value + zahl)
		return "Gold: " .. zahlText(gold.Value)
	end,
})

neu({
	Id = "GoldSetzen",
	Kategorie = "Geld",
	Name = "Gold genau auf diese Zahl setzen",
	Zahl = 0,
	Ausfuehren = function(spieler, zahl)
		local gold = TestBefehle.gold(spieler)
		if not gold then
			return "Noch kein Gold-Zähler da (kurz warten)."
		end
		gold.Value = math.max(0, zahl)
		return "Gold: " .. zahlText(gold.Value)
	end,
})

-- Gold an andere Spieler auf dem Server geben (oder mit einer Minus-Zahl wegnehmen).
-- Die Liste der Spieler holt der Server jedes Mal frisch, wenn man das Fenster öffnet.
-- Option-Id ist die UserId; der Server sucht den Spieler selbst und prüft, ob er noch da ist.
local function andereSpielerOptionen(spieler)
	local liste = {}
	for _, anderer in Players:GetPlayers() do
		if anderer ~= spieler then
			local name = anderer.DisplayName
			if name ~= anderer.Name then
				name ..= " (@" .. anderer.Name .. ")"
			end
			table.insert(liste, { Id = tostring(anderer.UserId), Name = name })
		end
	end
	table.sort(liste, function(a, b)
		return a.Name:lower() < b.Name:lower()
	end)
	if #liste > 1 then
		table.insert(liste, 1, { Id = "Alle", Name = "Alle anderen" })
	end
	return liste
end

local function meldungAn(empfaenger, text)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local event = remotes and remotes:FindFirstChild(GameConfig.Remotes.AbbauMeldung)
	if event and event:IsA("RemoteEvent") then
		event:FireClient(empfaenger, text)
	end
end

neu({
	Id = "GoldAnSpieler",
	Kategorie = "Geld",
	Name = "Gold an anderen Spieler geben",
	Text = "Zahl eintragen, dann auf den Namen drücken. Mit Minus davor nimmst du Gold weg. "
		.. "Neue Spieler erscheinen, wenn du das Fenster (P) neu öffnest.",
	Zahl = 100000,
	Optionen = andereSpielerOptionen,
	Ausfuehren = function(spieler, zahl, optionId)
		if optionId == nil then
			return "Gerade ist niemand anderes auf dem Server."
		end
		local empfaengerListe = {}
		if optionId == "Alle" then
			for _, anderer in Players:GetPlayers() do
				if anderer ~= spieler then
					table.insert(empfaengerListe, anderer)
				end
			end
		else
			local userId = tonumber(optionId)
			local anderer = userId and Players:GetPlayerByUserId(userId)
			if not anderer then
				return "Dieser Spieler ist nicht mehr auf dem Server (Fenster neu öffnen)."
			end
			table.insert(empfaengerListe, anderer)
		end

		local namen = {}
		for _, anderer in empfaengerListe do
			local gold = TestBefehle.gold(anderer)
			if gold then
				local vorher = gold.Value
				gold.Value = math.max(0, vorher + zahl)
				local geaendert = gold.Value - vorher -- beim Wegnehmen nie mehr, als er hatte
				table.insert(namen, anderer.DisplayName)
				if geaendert > 0 then
					meldungAn(anderer, spieler.DisplayName .. " hat dir " .. zahlText(geaendert) .. " Gold geschenkt!")
				elseif geaendert < 0 then
					meldungAn(anderer, spieler.DisplayName .. " hat dir " .. zahlText(-geaendert) .. " Gold weggenommen.")
				end
			end
		end
		if #namen == 0 then
			return "Bei diesem Spieler gibt es noch keinen Gold-Zähler (kurz warten)."
		end
		local wort = if zahl >= 0 then " Gold an " else " Gold weggenommen von "
		local betrag = zahlText(math.abs(zahl))
		if #namen == 1 then
			local gold = TestBefehle.gold(empfaengerListe[1])
			local jetzt = zahlText(gold and gold.Value or 0)
			if zahl < 0 then
				return "Gold weggenommen von " .. namen[1] .. " (hat jetzt " .. jetzt .. ")"
			end
			return betrag .. wort .. namen[1] .. " (hat jetzt " .. jetzt .. ")"
		end
		return betrag .. wort .. #namen .. " Spieler: " .. table.concat(namen, ", ")
	end,
})

neu({
	Id = "SkillpunkteGeben",
	Kategorie = "Geld",
	Name = "Skillpunkte dazu",
	Zahl = 20,
	Ausfuehren = function(spieler, zahl)
		local baum = Fortschritt.holen(spieler).Skilltree
		baum.Punkte = math.max(0, baum.Punkte + zahl)
		Fortschritt.aktualisieren(spieler)
		return "Skillpunkte: " .. baum.Punkte
	end,
})

neu({
	Id = "DynamitGeben",
	Kategorie = "Geld",
	Name = "Dynamit dazu",
	Zahl = 50,
	Ausfuehren = function(spieler, zahl)
		local w = Fortschritt.holen(spieler).Werkzeuge
		w.Dynamit = math.max(0, w.Dynamit + zahl)
		Fortschritt.aktualisieren(spieler)
		return "Dynamit: " .. w.Dynamit .. " (werfen mit T)"
	end,
})

neu({
	Id = "SteineGeben",
	Kategorie = "Geld",
	Name = "Rohsteine dazu",
	Text = "Rohsteine kommen in den Rucksack (für die Werkstatt).",
	Zahl = 100,
	Optionen = function()
		return steinartOptionen(true)
	end,
	Ausfuehren = function(spieler, zahl, optionId)
		local ordner = inventar(spieler)
		if not ordner then
			return "Noch kein Inventar da (kurz warten)."
		end
		local arten = gewaehlteArten(optionId)
		for _, art in arten do
			TestBefehle.dazu(ordner, art.Id, zahl)
		end
		return zahl .. " Rohsteine von " .. #arten .. " Sorte(n) dazu."
	end,
})

neu({
	Id = "ZiegelGeben",
	Kategorie = "Geld",
	Name = "Ziegel dazu",
	Text = "Fertige Ziegel, direkt zum Setzen an der Mauer.",
	Zahl = 100,
	Optionen = function()
		return steinartOptionen(true)
	end,
	Ausfuehren = function(spieler, zahl, optionId)
		local ordner = inventar(spieler) and inventar(spieler):FindFirstChild("Ziegel")
		if not ordner then
			return "Noch kein Inventar da (kurz warten)."
		end
		local arten = gewaehlteArten(optionId)
		for _, art in arten do
			TestBefehle.dazu(ordner, art.Id, zahl)
		end
		return zahl .. " Ziegel von " .. #arten .. " Sorte(n) dazu."
	end,
})

neu({
	Id = "VeredelteZiegelGeben",
	Kategorie = "Geld",
	Name = "Veredelte Ziegel dazu (wertvollste Steinart)",
	Zahl = 50,
	Optionen = function()
		local liste = {}
		for _, veredelung in GameConfig.Verarbeitung.Veredelungen or {} do
			table.insert(liste, { Id = veredelung.Id, Name = veredelung.Id })
		end
		return liste
	end,
	Ausfuehren = function(spieler, zahl, optionId)
		local ordner = inventar(spieler) and inventar(spieler):FindFirstChild("Ziegel")
		if not ordner or not optionId or not GameConfig.veredelung(optionId) then
			return "Geht gerade nicht."
		end
		local art = wertvollsteArt()
		TestBefehle.dazu(ordner, GameConfig.ziegelName(art.Id, optionId), zahl)
		return zahl .. " " .. optionId .. "e " .. art.Name .. "-Ziegel dazu."
	end,
})

neu({
	Id = "FundeGeben",
	Kategorie = "Geld",
	Name = "Von jedem Fund ein paar (für den Antiquitätenladen)",
	Zahl = 5,
	Ausfuehren = function(spieler, zahl)
		local ordner = inventar(spieler) and inventar(spieler):FindFirstChild("Funde")
		if not ordner then
			return "Noch kein Inventar da (kurz warten)."
		end
		for _, fund in GameConfig.Funde do
			TestBefehle.dazu(ordner, fund.Id, zahl)
		end
		return zahl .. " von jedem Fund dazu."
	end,
})

neu({
	Id = "InventarLeeren",
	Kategorie = "Geld",
	Name = "Rucksack leeren (Steine, Ziegel, Funde)",
	Gefaehrlich = true,
	Ausfuehren = function(spieler)
		local ordner = inventar(spieler)
		if not ordner then
			return "Kein Inventar."
		end
		for _, wert in ordner:GetDescendants() do
			if wert:IsA("IntValue") then
				wert.Value = 0
			end
		end
		return "Rucksack ist leer."
	end,
})

----------------------------------------------------------------------
-- Freischalten: Werkzeuge, Upgrades, Skilltree, Fahrzeuge
----------------------------------------------------------------------

local function werkzeugGeben(spieler, werkzeug, stufe)
	local w = Fortschritt.holen(spieler).Werkzeuge
	w.Freigeschaltet[werkzeug.Id] = true
	if stufe then
		w.Stufen[werkzeug.Id] = stufe
	end
	if werkzeug.Haltbarkeit > 0 then
		w.Haltbarkeit[werkzeug.Id] = Fortschritt.maxHaltbarkeit(spieler, werkzeug)
	end
end

neu({
	Id = "WerkzeugeAlle",
	Kategorie = "Freischalten",
	Name = "Alle Werkzeuge, ganz verbessert",
	Text = "Schaltet alle Werkzeuge frei, alle auf die höchste Stufe, alle wie neu. Du hältst danach das stärkste.",
	Alles = 10,
	Ausfuehren = function(spieler)
		local w = Fortschritt.holen(spieler).Werkzeuge
		for _, werkzeug in GameConfig.Werkzeuge do
			werkzeugGeben(spieler, werkzeug, GameConfig.WerkzeugUpgrade.MaxStufe)
		end
		w.Ausgeruestet = GameConfig.Werkzeuge[#GameConfig.Werkzeuge].Id
		Fortschritt.aktualisieren(spieler)
		return "Alle " .. #GameConfig.Werkzeuge .. " Werkzeuge auf Stufe " .. GameConfig.WerkzeugUpgrade.MaxStufe .. "."
	end,
})

neu({
	Id = "WerkzeugNehmen",
	Kategorie = "Freischalten",
	Name = "Dieses Werkzeug in die Hand",
	Text = "Schaltet es frei (falls nötig) und rüstet es aus.",
	Optionen = function()
		local liste = {}
		for _, werkzeug in GameConfig.Werkzeuge do
			table.insert(liste, { Id = werkzeug.Id, Name = werkzeug.Name })
		end
		return liste
	end,
	Ausfuehren = function(spieler, _, optionId)
		local werkzeug = GameConfig.werkzeug(optionId)
		if not werkzeug then
			return "Unbekanntes Werkzeug."
		end
		local w = Fortschritt.holen(spieler).Werkzeuge
		if not Fortschritt.werkzeugHeil(spieler, werkzeug.Id) then
			werkzeugGeben(spieler, werkzeug, nil)
		end
		w.Ausgeruestet = werkzeug.Id
		Fortschritt.aktualisieren(spieler)
		return "Du hältst jetzt: " .. werkzeug.Name
	end,
})

neu({
	Id = "WerkzeugeReparieren",
	Kategorie = "Freischalten",
	Name = "Alle Werkzeuge reparieren",
	Ausfuehren = function(spieler)
		local w = Fortschritt.holen(spieler).Werkzeuge
		for _, werkzeug in GameConfig.Werkzeuge do
			if w.Freigeschaltet[werkzeug.Id] and werkzeug.Haltbarkeit > 0 then
				w.Haltbarkeit[werkzeug.Id] = Fortschritt.maxHaltbarkeit(spieler, werkzeug)
			end
		end
		Fortschritt.aktualisieren(spieler)
		return "Alle Werkzeuge sind wie neu."
	end,
})

neu({
	Id = "WerkzeugeZuruecksetzen",
	Kategorie = "Freischalten",
	Name = "Werkzeuge zurücksetzen (nur Faust)",
	Gefaehrlich = true,
	Ausfuehren = function(spieler)
		local w = Fortschritt.holen(spieler).Werkzeuge
		local erstes = GameConfig.Werkzeuge[1].Id
		w.Freigeschaltet = { [erstes] = true }
		w.Haltbarkeit = {}
		w.Stufen = {}
		w.Ausgeruestet = erstes
		Fortschritt.aktualisieren(spieler)
		return "Nur noch die Faust."
	end,
})

neu({
	Id = "UpgradesMax",
	Kategorie = "Freischalten",
	Name = "Alle Upgrades ganz ausbauen",
	Text = "Upgrades-Laden und die Upgrades an den Werkstatt-Stationen.",
	Alles = 20,
	Ausfuehren = function(spieler)
		local stufen = Fortschritt.holen(spieler).Upgrades
		for _, upgrade in GameConfig.Upgrades do
			stufen[upgrade.Id] = upgrade.MaxStufe
		end
		Fortschritt.aktualisieren(spieler)
		return "Alle " .. #GameConfig.Upgrades .. " Upgrades auf der höchsten Stufe."
	end,
})

neu({
	Id = "UpgradesZuruecksetzen",
	Kategorie = "Freischalten",
	Name = "Alle Upgrades auf 0",
	Gefaehrlich = true,
	Ausfuehren = function(spieler)
		Fortschritt.holen(spieler).Upgrades = {}
		Fortschritt.aktualisieren(spieler)
		return "Alle Upgrades auf Stufe 0."
	end,
})

neu({
	Id = "FaehigkeitenAlle",
	Kategorie = "Freischalten",
	Name = "Ganzen Skilltree lernen (kostenlos)",
	Alles = 30,
	Ausfuehren = function(spieler)
		local baum = Fortschritt.holen(spieler).Skilltree
		for _, faehigkeit in GameConfig.Skilltree.Faehigkeiten do
			baum.Gelernt[faehigkeit.Id] = true
		end
		Fortschritt.aktualisieren(spieler)
		return "Alle " .. #GameConfig.Skilltree.Faehigkeiten .. " Fähigkeiten gelernt."
	end,
})

neu({
	Id = "SkilltreeZuruecksetzen",
	Kategorie = "Freischalten",
	Name = "Skilltree vergessen (Punkte zurück)",
	Gefaehrlich = true,
	Ausfuehren = function(spieler)
		local baum = Fortschritt.holen(spieler).Skilltree
		local zurueck = 0
		for id in baum.Gelernt do
			local faehigkeit = GameConfig.faehigkeit(id)
			zurueck += if faehigkeit then faehigkeit.Kosten else 0
		end
		baum.Gelernt = {}
		baum.Punkte += zurueck
		Fortschritt.aktualisieren(spieler)
		return "Skilltree leer, " .. zurueck .. " Punkte zurück."
	end,
})

neu({
	Id = "FahrzeugeAlle",
	Kategorie = "Freischalten",
	Name = "Alle Fahrzeuge",
	Text = "Rufen mit V.",
	Alles = 40,
	Ausfuehren = function(spieler)
		local ids = {}
		for _, info in GameConfig.Fahrzeuge do
			table.insert(ids, info.Id)
		end
		-- "laden" fügt nur hinzu und schickt die neuen Daten an den Client
		FahrzeugBesitz.laden(spieler, { Besitz = ids, Ausgewaehlt = FahrzeugBesitz.ausgewaehlt(spieler) })
		return "Alle " .. #ids .. " Fahrzeuge gehören dir. Rufen mit V."
	end,
})

----------------------------------------------------------------------
-- Werkstatt
----------------------------------------------------------------------

neu({
	Id = "SofortZiegel",
	Kategorie = "Werkstatt",
	Name = "Alle Rohsteine sofort zu Ziegeln",
	Text = "Ohne Werkstatt. Wähle, ob normal, poliert oder verzaubert.",
	Optionen = function()
		local liste = { { Id = "Normal", Name = "Normal" } }
		for _, veredelung in GameConfig.Verarbeitung.Veredelungen or {} do
			table.insert(liste, { Id = veredelung.Id, Name = veredelung.Id })
		end
		return liste
	end,
	Ausfuehren = function(spieler, _, optionId)
		local ordner = inventar(spieler)
		local ziegel = ordner and ordner:FindFirstChild("Ziegel")
		if not ziegel then
			return "Noch kein Inventar da."
		end
		local veredelung = if optionId and GameConfig.veredelung(optionId) then optionId else nil
		local summe = 0
		for _, art in GameConfig.Steinarten do
			local roh = ordner:FindFirstChild(art.Id)
			if roh and roh:IsA("IntValue") and roh.Value > 0 then
				TestBefehle.dazu(ziegel, GameConfig.ziegelName(art.Id, veredelung), roh.Value)
				summe += roh.Value
				roh.Value = 0
			end
		end
		if summe == 0 then
			return "Keine Rohsteine im Rucksack."
		end
		return summe .. " Steine sind jetzt Ziegel" .. (if veredelung then " (" .. veredelung .. ")" else "") .. "."
	end,
})

----------------------------------------------------------------------
-- Mauer
----------------------------------------------------------------------

-- Wie viele Plätze im aktuellen Abschnitt sind noch frei?
local function freiePlaetze(spieler)
	local frei = 0
	for _, slot in MauerSlots.aktuelleSlots(spieler) do
		if not slot:GetAttribute("Belegt") then
			frei += 1
		end
	end
	return frei
end

-- So viele Ziegel einzeln setzen (wie ein Spieler, also mit allem, was dabei passiert)
local function ziegelSetzen(spieler, art, anzahl)
	local fertig = nil
	for i = 1, anzahl do
		local _, abschnittFertig = MauerSlots.setzen(spieler, art, false)
		fertig = abschnittFertig or fertig
		if abschnittFertig then
			break
		end
		if i % 80 == 0 then
			task.wait() -- dem Server kurz Luft lassen
		end
	end
	MauerSlots.Geladen:Fire(spieler) -- Mauer.server sucht den nächsten freien Platz
	return fertig
end

neu({
	Id = "AbschnittFertig",
	Kategorie = "Mauer",
	Name = "Aktuellen Abschnitt fertig bauen",
	Text = "Setzt alle freien Plätze (ohne Gold). Wie beim echten Bauen, mit allem was beim Fertigwerden passiert.",
	Optionen = function()
		return steinartOptionen(false)
	end,
	Ausfuehren = function(spieler, _, optionId)
		local art = GameConfig.steinart(optionId or "") or GameConfig.Steinarten[1]
		local fertig = ziegelSetzen(spieler, art, freiePlaetze(spieler))
		-- Meilensteine (aus dem Meilenstein-Zweig) feiern, wenn es dieses Event gibt
		if fertig and MauerSlots.AbschnittFertig then
			MauerSlots.AbschnittFertig:Fire(spieler, fertig)
		end
		return "Abschnitt " .. tostring(fertig or MauerSlots.fertigeAbschnitte(spieler)) .. " ist fertig."
	end,
})

neu({
	Id = "AbschnittFastFertig",
	Kategorie = "Mauer",
	Name = "Abschnitt bis auf 1 Ziegel füllen",
	Text = "Dann setzt du den letzten Ziegel selbst und siehst, was beim Fertigwerden passiert.",
	Ausfuehren = function(spieler)
		local frei = freiePlaetze(spieler)
		if frei > 1 then
			ziegelSetzen(spieler, GameConfig.Steinarten[1], frei - 1)
		end
		return "Noch 1 Platz frei. Setz den letzten Ziegel mit E!"
	end,
})

neu({
	Id = "AbschnitteDazu",
	Kategorie = "Mauer",
	Name = "So viele fertige Abschnitte dazu (schnell)",
	Text = "Baut die Mauer neu auf, mit mehr fertigen Abschnitten. Gut für Rebirth, Meilensteine und Landschaften. (Ohne Gold und ohne Feier.)",
	Zahl = 5,
	Optionen = function()
		return steinartOptionen(false)
	end,
	Ausfuehren = function(spieler, zahl, optionId)
		zahl = math.clamp(zahl or 1, 1, 200)
		local art = GameConfig.steinart(optionId or "") or GameConfig.Steinarten[1]
		local stand = MauerSlots.speichern(spieler)
		local arten = stand.Arten or {}
		for i = 1, zahl do
			arten[stand.Abschnitte + i] = art.Id
		end
		MauerSlots.laden(spieler, { Format = 2, Abschnitte = stand.Abschnitte + zahl, Arten = arten, Aktuell = {} })
		return "Die Mauer hat jetzt " .. MauerSlots.fertigeAbschnitte(spieler) .. " fertige Abschnitte."
	end,
})

neu({
	Id = "MauerAbreissen",
	Kategorie = "Mauer",
	Name = "Ganze Mauer abreißen",
	Gefaehrlich = true,
	Ausfuehren = function(spieler)
		MauerSlots.zuruecksetzen(spieler)
		return "Die Mauer ist weg. Du fängst bei Abschnitt 1 an."
	end,
})

----------------------------------------------------------------------
-- Rebirth
----------------------------------------------------------------------

neu({
	Id = "RebirthsSetzen",
	Kategorie = "Rebirth",
	Name = "Anzahl Rebirths setzen",
	Text = "Ändert nur die Zahl (mehr Gold pro Ziegel usw.), setzt sonst nichts zurück. Einen echten Rebirth machst du am Altar (in Studio geht er auch ohne lange Mauer).",
	Zahl = 3,
	Ausfuehren = function(spieler, zahl)
		local d = Fortschritt.holen(spieler)
		d.Rebirths = math.max(0, zahl or 0)
		if type(d.Prestige) == "table" and type(d.Prestige.RebirthsGesamt) == "number" then
			d.Prestige.RebirthsGesamt = math.max(d.Prestige.RebirthsGesamt, d.Rebirths)
		end
		Fortschritt.aktualisieren(spieler)
		return "Rebirths: " .. d.Rebirths
	end,
})

----------------------------------------------------------------------
-- Teleport
----------------------------------------------------------------------

-- Boden unter einem Punkt finden (von oben nach unten), Spielfiguren und Fahrzeuge zählen nicht
local function bodenUnter(x, z, vonHoehe)
	local filter = {}
	for _, s in game:GetService("Players"):GetPlayers() do
		if s.Character then
			table.insert(filter, s.Character)
		end
	end
	local parameter = RaycastParams.new()
	parameter.FilterType = Enum.RaycastFilterType.Exclude
	parameter.FilterDescendantsInstances = filter
	local treffer = workspace:Raycast(Vector3.new(x, vonHoehe, z), Vector3.new(0, -vonHoehe - 200, 0), parameter)
	return if treffer then treffer.Position.Y else 0
end

-- Alle Ziele: { Id, Name, Ort = function() -> Vector3 }
local function teleportZiele()
	local ziele = {}
	local function dazu(id, name, ort)
		table.insert(ziele, { Id = id, Name = name, Ort = ort })
	end
	local function aufBoden(position, vonHoehe)
		return function()
			return Vector3.new(position.X, bodenUnter(position.X, position.Z, vonHoehe or 300), position.Z)
		end
	end

	dazu("Spawn", "Start (Spawn)", aufBoden(GameConfig.SpawnPosition))

	-- Steinbrüche (aus dem Steinbruch-Zweig), sonst die eine Grube
	if type(GameConfig.Steinbrueche) == "table" then
		for _, bruch in GameConfig.Steinbrueche do
			if typeof(bruch.Position) == "Vector3" then
				-- in der eigenen Parzelle, am Rand der Grube auf der Straßenseite
				dazu("Bruch_" .. bruch.Id, "Steinbruch: " .. (bruch.Name or bruch.Id), function(spieler)
					local p = GameConfig.bruchMitte(bruch, GameConfig.parzelleVon(spieler)) + Vector3.new(0, 0, bruch.Laenge / 2 + 6)
					return Vector3.new(p.X, bodenUnter(p.X, p.Z, 300), p.Z)
				end)
			end
		end
	end

	-- Zonen aus GameConfig (Steinbruch, Werkstatt, Stadt, Mauer, Arbeiterlager, ...)
	local zonenNamen = {}
	for id in GameConfig.Zonen do
		table.insert(zonenNamen, id)
	end
	table.sort(zonenNamen)
	for _, id in zonenNamen do
		local zone = GameConfig.Zonen[id]
		if typeof(zone.Position) == "Vector3" then
			-- In der Werkstatt nicht auf dem Dach landen: von knapp über dem Boden suchen
			local vonHoehe = if id == "Verarbeitung" then 8 else 300
			dazu("Zone_" .. id, zone.Name or id, aufBoden(zone.Position, vonHoehe))
		end
	end

	-- Läden: das Teil mit dem Tag "Laden", das der Straße am nächsten ist (der Eingang)
	local eingaenge = {}
	for _, teil in CollectionService:GetTagged(GameConfig.Tags.Laden) do
		local ladenId = teil:GetAttribute("LadenId")
		if teil:IsA("BasePart") and ladenId then
			local bisher = eingaenge[ladenId]
			if not bisher or math.abs(teil.Position.Z) < math.abs(bisher.Position.Z) then
				eingaenge[ladenId] = teil
			end
		end
	end
	for _, laden in GameConfig.Laeden do
		local eingang = eingaenge[laden.Id]
		if eingang then
			dazu("Laden_" .. laden.Id, "Laden: " .. laden.Name, function()
				-- ein paar Schritte vor dem Eingang, Richtung Straße
				local p = eingang.Position
				local richtung = if p.Z > 0 then -1 else 1
				local x, z = p.X, p.Z + richtung * 7
				return Vector3.new(x, bodenUnter(x, z, p.Y + 6), z)
			end)
		end
	end

	-- Fabrik: in der eigenen Halle (jede Parzelle hat ihre eigene), nicht auf dem Dach
	if type(GameConfig.fabrikMitte) == "function" then
		dazu("Fabrik", "Fabrik", function(spieler)
			local p = GameConfig.fabrikMitte(GameConfig.parzelleVon(spieler))
			return Vector3.new(p.X, bodenUnter(p.X, p.Z, 8), p.Z)
		end)
	end

	if GameConfig.Rebirth and typeof(GameConfig.Rebirth.AltarPosition) == "Vector3" then
		dazu("Altar", "Rebirth-Altar", aufBoden(GameConfig.Rebirth.AltarPosition + Vector3.new(0, 0, 10)))
	end

	dazu("Bauende", "Mauer: Bauende", function(spieler)
		-- wie Taste M: am Straßenrand direkt neben der eigenen Mauer, nah genug für "Ziegel setzen"
		local x = MauerSlots.bauEnde(spieler).X - 8
		local z = GameConfig.parzelleZ(GameConfig.parzelleVon(spieler)) - 6
		return Vector3.new(x, bodenUnter(x, z, 300), z)
	end)

	return ziele
end

local function teleportieren(spieler, ziel)
	local figur = spieler.Character
	local humanoid = figur and figur:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	pcall(function()
		spieler:RequestStreamAroundAsync(ziel, 3)
	end)
	-- Aus dem Fahrzeug aussteigen, sonst bleibt die Figur am Sitz hängen
	local sitz = humanoid.SeatPart
	if sitz then
		humanoid.Sit = false
		local schweiss = sitz:FindFirstChild("SeatWeld")
		if schweiss then
			schweiss:Destroy()
		end
	end
	figur:PivotTo(CFrame.new(ziel + Vector3.new(0, 4, 0)))
	local wurzel = figur:FindFirstChild("HumanoidRootPart")
	if wurzel then
		wurzel.AssemblyLinearVelocity = Vector3.zero
	end
	return true
end

neu({
	Id = "Teleport",
	Kategorie = "Teleport",
	Name = "Hinbeamen",
	Optionen = function()
		local liste = {}
		for _, ziel in teleportZiele() do
			table.insert(liste, { Id = ziel.Id, Name = ziel.Name })
		end
		return liste
	end,
	Ausfuehren = function(spieler, _, optionId)
		for _, ziel in teleportZiele() do
			if ziel.Id == optionId then
				if teleportieren(spieler, ziel.Ort(spieler)) then
					return "Gebeamt: " .. ziel.Name
				end
				return "Deine Figur ist gerade nicht da."
			end
		end
		return "Dieses Ziel gibt es (noch) nicht."
	end,
})

----------------------------------------------------------------------
-- Spielstand
----------------------------------------------------------------------

neu({
	Id = "NichtSpeichern",
	Kategorie = "Spielstand",
	Name = "Diese Sitzung NICHT speichern",
	Text = "An = alles, was du jetzt cheatest, wird nicht gespeichert. Beim nächsten Start ist dein alter Spielstand wieder da.",
	Schalter = "TestNichtSpeichern",
})

neu({
	Id = "SpielstandLoeschen",
	Kategorie = "Spielstand",
	Name = "Spielstand löschen und neu anfangen",
	Text = "Löscht deinen gespeicherten Spielstand und wirft dich aus dem Spiel. Danach startest du wie ein neuer Spieler.",
	Gefaehrlich = true,
	Ausfuehren = function(spieler)
		local name = GameConfig.speicherName(GameConfig.DataStore.Name)
		-- Zuerst das Speichern ausschalten, sonst schreibt ein laufendes Speichern den Stand gleich wieder hin
		local vorher = spieler:GetAttribute("TestNichtSpeichern")
		spieler:SetAttribute("TestNichtSpeichern", true)
		local ok, fehler = pcall(function()
			DataStoreService:GetDataStore(name):RemoveAsync("Spieler_" .. spieler.UserId)
		end)
		if not ok then
			spieler:SetAttribute("TestNichtSpeichern", vorher)
			return "Löschen ging nicht: " .. tostring(fehler)
		end
		task.delay(1, function()
			if spieler.Parent then
				spieler:Kick("Test-Modus: Spielstand gelöscht. Starte das Spiel neu, dann fängst du ganz von vorne an.")
			end
		end)
		return "Spielstand gelöscht. Du wirst gleich aus dem Spiel geworfen."
	end,
})

return true
