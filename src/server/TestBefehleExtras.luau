-- TestBefehleExtras: Cheats für Spielfunktionen, die in eigenen Zweigen gebaut wurden
-- (Steinbrüche, Prestige, Tag/Nacht und Wetter, Aufträge und Tutorial, Mitarbeiter und
-- Fabrik, Meilensteine).
--
-- Jeder Block prüft zuerst, ob es die Funktion im Spiel schon gibt (Modul, Config-Eintrag
-- oder Daten-Feld). Fehlt sie, erscheinen ihre Befehle einfach nicht im Fenster.
-- So funktioniert dieses Modul vor UND nach dem Zusammenführen aller Zweige.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Fortschritt = require(script.Parent.Fortschritt)
local MauerSlots = require(script.Parent.MauerSlots)
local TestBefehle = require(script.Parent.TestBefehle)

local neu = TestBefehle.neu
local server = script.Parent
local geteilt = ReplicatedStorage.Shared

local function zahl(wert)
	return math.max(0, math.floor(wert or 0))
end

----------------------------------------------------------------------
-- Steinbrüche (Zweig "Neue Steinbrüche + Leitern")
----------------------------------------------------------------------

if type(GameConfig.Steinbrueche) == "table" then
	neu({
		Id = "SteinbruecheAlle",
		Kategorie = "Freischalten",
		Name = "Alle Steinbrüche freischalten",
		Alles = 50,
		Ausfuehren = function(spieler)
			local d = Fortschritt.holen(spieler)
			if type(d.Steinbrueche) ~= "table" then
				return "Steinbrüche gibt es in dieser Version noch nicht."
			end
			for _, bruch in GameConfig.Steinbrueche do
				d.Steinbrueche[bruch.Id] = true
			end
			Fortschritt.aktualisieren(spieler)
			return "Alle " .. #GameConfig.Steinbrueche .. " Steinbrüche gehören dir."
		end,
	})
end

----------------------------------------------------------------------
-- Prestige und Kaisersiegel (Zweig "Rebirth ausbauen und Prestige")
----------------------------------------------------------------------

local function prestigeDaten(spieler)
	local p = Fortschritt.holen(spieler).Prestige
	return if type(p) == "table" then p else nil
end

if type(Fortschritt.siegelWirkung) == "function" then
	neu({
		Id = "SiegelGeben",
		Kategorie = "Rebirth",
		Name = "Kaisersiegel dazu",
		Zahl = 50,
		Alles = 60,
		Ausfuehren = function(spieler, anzahl)
			local p = prestigeDaten(spieler)
			if not p then
				return "Kaisersiegel gibt es noch nicht."
			end
			p.Siegel = zahl(p.Siegel + anzahl)
			Fortschritt.aktualisieren(spieler)
			return "Kaisersiegel: " .. p.Siegel
		end,
	})

	neu({
		Id = "PrestigeSetzen",
		Kategorie = "Rebirth",
		Name = "Prestige-Stufe setzen",
		Text = "Ändert nur die Zahl (Gold-Bonus, Titel), setzt sonst nichts zurück.",
		Zahl = 1,
		Ausfuehren = function(spieler, anzahl)
			local p = prestigeDaten(spieler)
			if not p then
				return "Prestige gibt es noch nicht."
			end
			p.Stufe = zahl(anzahl)
			Fortschritt.aktualisieren(spieler)
			return "Prestige-Stufe: " .. p.Stufe
		end,
	})

	if type(GameConfig.SiegelBoni) == "table" then
		neu({
			Id = "SiegelBoniMax",
			Kategorie = "Rebirth",
			Name = "Alle Siegel-Boni ganz ausbauen",
			Alles = 61,
			Ausfuehren = function(spieler)
				local p = prestigeDaten(spieler)
				if not p or type(p.Boni) ~= "table" then
					return "Siegel-Boni gibt es noch nicht."
				end
				for _, bonus in GameConfig.SiegelBoni do
					p.Boni[bonus.Id] = bonus.MaxStufe
				end
				Fortschritt.aktualisieren(spieler)
				return "Alle Siegel-Boni auf der höchsten Stufe."
			end,
		})
	end
end

----------------------------------------------------------------------
-- Tag/Nacht und Wetter (Zweig "Tag-Nacht-Zyklus und Wetter")
----------------------------------------------------------------------

local WetterConfig = TestBefehle.modul(geteilt, "WetterConfig")
if WetterConfig and type(WetterConfig.tagStartFuer) == "function" then
	neu({
		Id = "Uhrzeit",
		Kategorie = "Welt",
		Name = "Uhrzeit setzen",
		Optionen = function()
			local liste = {}
			for stunde = 0, 21, 3 do
				table.insert(liste, { Id = tostring(stunde), Name = stunde .. " Uhr" })
			end
			return liste
		end,
		Ausfuehren = function(_, _, optionId)
			local stunde = tonumber(optionId) or 12
			workspace:SetAttribute("TagStart", WetterConfig.tagStartFuer(workspace:GetServerTimeNow(), stunde))
			return "Es ist jetzt " .. stunde .. " Uhr."
		end,
	})
end

if WetterConfig and type(WetterConfig.Arten) == "table" then
	neu({
		Id = "Wetter",
		Kategorie = "Welt",
		Name = "Wetter wechseln",
		Text = "Hält, bis das Spiel von selbst das nächste Wetter auswürfelt (ein paar Minuten).",
		Optionen = function()
			local liste = {}
			for _, art in WetterConfig.Arten do
				table.insert(liste, { Id = art.Id, Name = art.Name or art.Id })
			end
			return liste
		end,
		Ausfuehren = function(_, _, optionId)
			for _, art in WetterConfig.Arten do
				if art.Id == optionId then
					workspace:SetAttribute("Wetter", art.Id)
					workspace:SetAttribute("WetterAbbauFaktor", art.AbbauFaktor or 1)
					return "Wetter: " .. (art.Name or art.Id)
				end
			end
			return "Dieses Wetter gibt es nicht."
		end,
	})
end

----------------------------------------------------------------------
-- Tutorial, Aufträge, tägliche Belohnung (Zweig "Tutorial, Aufträge, Erfolge")
----------------------------------------------------------------------

local Ziele = TestBefehle.modul(server, "Ziele")
local Statistik = TestBefehle.modul(server, "Statistik")
local ZieleConfig = TestBefehle.modul(geteilt, "ZieleConfig")

if Ziele and type(Ziele.speichern) == "function" and type(Ziele.laden) == "function" then
	-- Ziele-Stand holen, ändern und wieder laden. Statistik bleibt draußen,
	-- sonst würde sie beim Laden doppelt gezählt.
	local function zieleAendern(spieler, aendern)
		local stand = Ziele.speichern(spieler)
		if type(stand) ~= "table" or type(stand.Auftraege) ~= "table" then
			return "Die Ziele sind noch nicht geladen (ein paar Sekunden warten)."
		end
		stand.Statistik = nil
		local text = aendern(stand)
		Ziele.laden(spieler, stand)
		return text
	end

	neu({
		Id = "TutorialUeberspringen",
		Kategorie = "Ziele",
		Name = "Tutorial überspringen",
		Alles = 80,
		Ausfuehren = function(spieler)
			return zieleAendern(spieler, function(stand)
				stand.TutorialFertig = true
				stand.Tutorial = nil
				return "Tutorial übersprungen."
			end)
		end,
	})

	neu({
		Id = "TutorialNeu",
		Kategorie = "Ziele",
		Name = "Tutorial von vorne",
		Ausfuehren = function(spieler)
			return zieleAendern(spieler, function(stand)
				stand.TutorialFertig = false
				stand.Tutorial = { Schritt = 1, Start = 0 }
				return "Tutorial fängt von vorne an."
			end)
		end,
	})

	if Statistik and ZieleConfig and type(ZieleConfig.auftrag) == "function" then
		neu({
			Id = "AuftraegeFertig",
			Kategorie = "Ziele",
			Name = "Alle aktuellen Aufträge fertig",
			Text = "Danach im Aufträge-Fenster (J) die Belohnungen abholen.",
			Ausfuehren = function(spieler)
				return zieleAendern(spieler, function(stand)
					for _, eintrag in stand.Auftraege.Aktiv do
						local auftrag = ZieleConfig.auftrag(eintrag.Nr)
						if auftrag then
							eintrag.Start = Statistik.wert(spieler, auftrag.Stat) - auftrag.Menge
						end
					end
					return #stand.Auftraege.Aktiv .. " Aufträge fertig. Belohnung im Aufträge-Fenster (J) abholen!"
				end)
			end,
		})
	end

	neu({
		Id = "TaeglichNochmal",
		Kategorie = "Ziele",
		Name = "Tägliche Belohnung wieder abholbar",
		Text = "Tut so, als wäre schon morgen. Die Login-Serie zählt weiter.",
		Ausfuehren = function(spieler)
			return zieleAendern(spieler, function(stand)
				local t = if type(stand.Taeglich) == "table" then stand.Taeglich else { Serie = 0 }
				stand.Taeglich = { LetzterTag = math.floor(os.time() / 86400) - 1, Serie = t.Serie or 0 }
				return "Die tägliche Belohnung kann wieder abgeholt werden."
			end)
		end,
	})
end

----------------------------------------------------------------------
-- Mitarbeiter und Fabrik (Zweig "Automatisierung")
----------------------------------------------------------------------

local Automatik = TestBefehle.modul(server, "Automatik")

if Automatik and type(Automatik.holen) == "function" then
	local function neuAufbauen(spieler)
		if Automatik.NeuAufbauen then
			Automatik.NeuAufbauen:Fire(spieler)
		end
		if type(Automatik.geaendert) == "function" then
			Automatik.geaendert(spieler)
		end
	end

	if type(GameConfig.Fabrik) == "table" and type(GameConfig.Fabrik.Maschinen) == "table" then
		neu({
			Id = "FabrikGeben",
			Kategorie = "Automatik",
			Name = "Fabrik + viele Maschinen",
			Text = "Fabrik gekauft, 60 Fließbänder und 5 von jeder Maschine zum Aufstellen.",
			Alles = 70,
			Ausfuehren = function(spieler)
				local d = Automatik.holen(spieler)
				d.Fabrik.Gekauft = true
				for _, maschine in GameConfig.Fabrik.Maschinen do
					local soViele = if maschine.Id == "Band" then 60 else 5
					d.Fabrik.Besitz[maschine.Id] = math.max(d.Fabrik.Besitz[maschine.Id] or 0, soViele)
				end
				neuAufbauen(spieler)
				return "Die Fabrik gehört dir, Maschinen liegen bereit."
			end,
		})
	end

	-- Fabrik-Ausbau, Fabrik-Upgrades und Module (Thread "Fabrik und Maschinen-Upgrades")
	if type(GameConfig.Fabrik) == "table" and type(GameConfig.Fabrik.Ausbau) == "table" then
		neu({
			Id = "FabrikAusbauen",
			Kategorie = "Automatik",
			Name = "Fabrikhalle ganz ausbauen",
			Text = "Alle Reihen der Halle frei (sonst nur die ersten " .. GameConfig.Fabrik.Ausbau.StartTiefe .. ").",
			Alles = 72,
			Ausfuehren = function(spieler)
				local d = Automatik.holen(spieler)
				d.Fabrik.Gekauft = true
				d.Fabrik.Ausbau = #GameConfig.Fabrik.Ausbau.Preise
				neuAufbauen(spieler)
				return "Die ganze Halle ist frei."
			end,
		})
		neu({
			Id = "FabrikUpgradesStufe",
			Kategorie = "Automatik",
			Name = "Alle Fabrik-Upgrades auf Stufe ...",
			Text = "Bänder, Motoren, Paletten, Lager und Kapazität aller Maschinen-Gruppen (0 = zurücksetzen).",
			Zahl = 4,
			Ausfuehren = function(spieler, stufe)
				local stufen = Fortschritt.holen(spieler).Upgrades
				for _, upgrade in GameConfig.Upgrades do
					if upgrade.Station == "Fabrik" then
						stufen[upgrade.Id] = math.clamp(zahl(stufe), 0, upgrade.MaxStufe)
					end
				end
				Fortschritt.aktualisieren(spieler)
				neuAufbauen(spieler)
				return "Fabrik-Upgrades auf Stufe " .. zahl(stufe) .. "."
			end,
		})
	end
	if type(GameConfig.Fabrik) == "table" and type(GameConfig.Fabrik.Module) == "table" then
		neu({
			Id = "ModuleGeben",
			Kategorie = "Automatik",
			Name = "Von jedem Modul ein paar",
			Text = "So viele Turbo-, Kammer-, Spar- und Glücksmodule zum Einbauen.",
			Zahl = 5,
			Ausfuehren = function(spieler, anzahl)
				local d = Automatik.holen(spieler)
				d.Fabrik.Module = d.Fabrik.Module or {}
				for _, modul in GameConfig.Fabrik.Module do
					d.Fabrik.Module[modul.Id] = (d.Fabrik.Module[modul.Id] or 0) + zahl(anzahl)
				end
				neuAufbauen(spieler)
				return zahl(anzahl) .. " von jedem Modul."
			end,
		})
	end

	if type(GameConfig.Mitarbeiter) == "table" and type(GameConfig.Mitarbeiter.Arten) == "table" then
		neu({
			Id = "MitarbeiterAlle",
			Kategorie = "Automatik",
			Name = "Alle Mitarbeiter einstellen (so viele wie erlaubt)",
			Alles = 71,
			Ausfuehren = function(spieler)
				local d = Automatik.holen(spieler)
				for _, art in GameConfig.Mitarbeiter.Arten do
					d.Mitarbeiter[art.Id] = art.Max
				end
				neuAufbauen(spieler)
				return "Alle Mitarbeiter eingestellt."
			end,
		})
	end

	neu({
		Id = "LagerFuellen",
		Kategorie = "Automatik",
		Name = "Steinlager und Fabriklager füllen",
		Text = "So viele Rohsteine (wertvollste Sorte) ins Steinlager am Steinbruch und ins Fabriklager.",
		Zahl = 200,
		Ausfuehren = function(spieler, anzahl)
			local d = Automatik.holen(spieler)
			local beste = GameConfig.Steinarten[1]
			for _, art in GameConfig.Steinarten do
				if art.Wert > beste.Wert then
					beste = art
				end
			end
			d.Steinlager[beste.Id] = (d.Steinlager[beste.Id] or 0) + zahl(anzahl)
			d.Fabriklager[beste.Id] = (d.Fabriklager[beste.Id] or 0) + zahl(anzahl)
			neuAufbauen(spieler)
			return zahl(anzahl) .. " " .. beste.Name .. " in beide Lager gelegt."
		end,
	})
end

----------------------------------------------------------------------
-- Meilensteine (Zweig "Meilensteine an der Mauer"): hinbeamen
----------------------------------------------------------------------

local MeilensteinConfig = TestBefehle.modul(geteilt, "MeilensteinConfig")

if MeilensteinConfig and type(MeilensteinConfig.Feste) == "table" and type(MauerSlots.abschnittEndeX) == "function" then
	neu({
		Id = "MeilensteinBeamen",
		Kategorie = "Teleport",
		Name = "Zu einem Meilenstein",
		Text = "Steht erst da, wenn die Landschaft so weit gebaut ist (vorher Abschnitte dazubauen).",
		Optionen = function()
			local liste = {}
			for _, eintrag in MeilensteinConfig.Feste do
				table.insert(liste, { Id = tostring(eintrag.Abschnitt), Name = eintrag.Name .. " (" .. eintrag.Abschnitt .. ")" })
			end
			return liste
		end,
		Ausfuehren = function(spieler, _, optionId)
			local nummer = tonumber(optionId)
			local figur = spieler.Character
			if not nummer or not figur then
				return "Geht gerade nicht."
			end
			local x = MauerSlots.abschnittEndeX(nummer) + 10
			local z = GameConfig.parzelleZ(GameConfig.parzelleVon(spieler))
			pcall(function()
				spieler:RequestStreamAroundAsync(Vector3.new(x, 0, z), 3)
			end)
			local humanoid = figur:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.SeatPart then
				humanoid.Sit = false
			end
			figur:PivotTo(CFrame.new(x, 6, z))
			return "Gebeamt zu Abschnitt " .. nummer .. "."
		end,
	})
end

----------------------------------------------------------------------
-- Skilltree-Überarbeitung: Rebirth-Bedingungen, Kräfte, Runen (Zweig "Skilltree und Rebirth")
----------------------------------------------------------------------

if type(Fortschritt.kraftNutzen) == "function" then
	local Statistik = require(server.Statistik)

	neu({
		Id = "RebirthBedingungen",
		Kategorie = "Rebirth",
		Name = "Ziegel für den Rebirth geschenkt",
		Text = "Zählt so viele Ziegel, wie der nächste Rebirth braucht, als selbst gesetzt (die Mauer und das Gold musst du trotzdem haben).",
		Ausfuehren = function(spieler)
			local d = Fortschritt.holen(spieler)
			local ziel = GameConfig.rebirthZiegel(d.Rebirths)
			d.Prestige.GesetztBeiRebirth = Statistik.wert(spieler, "Gesetzt") - ziel
			Fortschritt.aktualisieren(spieler)
			return "Selbst gesetzte Ziegel: " .. Fortschritt.ziegelDurchgang(spieler) .. " von " .. ziel
		end,
	})

	neu({
		Id = "RebirthsGesamtSetzen",
		Kategorie = "Rebirth",
		Name = "Rebirths gesamt setzen (Freischaltungen)",
		Text = "Ändert nur, wie viele Rebirths insgesamt zählen. Damit siehst du, was der Skilltree ab welchem Rebirth freischaltet.",
		Zahl = 1,
		Ausfuehren = function(spieler, anzahl)
			local p = prestigeDaten(spieler)
			if not p then
				return "Geht in dieser Version nicht."
			end
			p.RebirthsGesamt = zahl(anzahl)
			Fortschritt.aktualisieren(spieler)
			return "Rebirths gesamt: " .. p.RebirthsGesamt
		end,
	})

	neu({
		Id = "KraefteBereit",
		Kategorie = "Freischalten",
		Name = "Alle Kräfte sofort wieder bereit",
		Alles = 70,
		Ausfuehren = function(spieler)
			Fortschritt.kraefteBereit(spieler)
			return "Alle Kräfte sind bereit."
		end,
	})

	neu({
		Id = "RunenVoll",
		Kategorie = "Freischalten",
		Name = "Werkzeug in der Hand: alle Runen voll",
		Text = "Bringt alle freigeschalteten Runen auf höchster Stufe auf das Werkzeug in der Hand (ohne Platz-Grenze).",
		Ausfuehren = function(spieler)
			local w = Fortschritt.holen(spieler).Werkzeuge
			w.Runen = w.Runen or {}
			local runen = {}
			for _, rune in GameConfig.Runen.Liste do
				if Fortschritt.hatRune(spieler, rune.Id) then
					runen[rune.Id] = spieler:GetAttribute("RunenMax") or GameConfig.Runen.MaxStufe
				end
			end
			w.Runen[w.Ausgeruestet] = runen
			Fortschritt.aktualisieren(spieler)
			return if next(runen) then "Runen aufgebracht." else "Lerne zuerst Runen im Skilltree (oder: Ganzen Skilltree lernen)."
		end,
	})
end

----------------------------------------------------------------------
-- Grabmaschine als Fahrzeug (Zweig "Bohrmaschine als Fahrzeug fahren")
----------------------------------------------------------------------

if server:FindFirstChild("Grabmaschine") then
	local Grabmaschine = require(server.Grabmaschine)
	neu({
		Id = "GrabmaschineFahren",
		Kategorie = "Freischalten",
		Name = "Grabmaschine holen und einsteigen",
		Text = "Schaltet die Grabmaschine frei (falls nötig), rüstet sie aus und setzt dich hinein. \"An der Grube\" beamt dich vorher an den Rand der ersten Grube.",
		Optionen = { { Id = "Hier", Name = "Hier" }, { Id = "Grube", Name = "An der Grube" } },
		Ausfuehren = function(spieler, _, optionId)
			local maschine = Grabmaschine.werkzeug()
			if not maschine then
				return "Es gibt keine Grabmaschine."
			end
			local w = Fortschritt.holen(spieler).Werkzeuge
			w.Freigeschaltet[maschine.Id] = true
			if maschine.Haltbarkeit > 0 and not Fortschritt.werkzeugHeil(spieler, maschine.Id) then
				w.Haltbarkeit[maschine.Id] = Fortschritt.maxHaltbarkeit(spieler, maschine)
			end
			w.Ausgeruestet = maschine.Id
			w.Weggepackt = false
			spieler:SetAttribute("WerkzeugWeg", nil)
			Fortschritt.aktualisieren(spieler)
			local figur = spieler.Character
			local humanoid = figur and figur:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.SeatPart then
				humanoid.Sit = false
				task.wait(0.2)
			end
			local bruch = type(GameConfig.Steinbrueche) == "table" and GameConfig.Steinbrueche[1]
			if optionId == "Grube" and figur and bruch and bruch.Position then
				local mitte = GameConfig.bruchMitte(bruch, GameConfig.parzelleVon(spieler))
				figur:PivotTo(CFrame.new(mitte.X + (bruch.Breite or 48) / 2 + 8, 4, mitte.Z))
				task.wait(0.3)
			end
			local ok, text = Grabmaschine.rufen(spieler, maschine)
			return if ok then "Du sitzt in der Grabmaschine. W/S fahren, A/D drehen, Klick = bohren." else (text or "Geht gerade nicht.")
		end,
	})
end

----------------------------------------------------------------------
-- Bestenlisten (Ehrentafeln auf dem Stadtplatz und im Kasino)
----------------------------------------------------------------------

if type(GameConfig.Bestenliste) == "table" and server:FindFirstChild("Bestenliste") then
	local Bestenliste = require(server.Bestenliste)
	neu({
		Id = "BestenlisteJetzt",
		Kategorie = "Spielstand",
		Name = "Bestenlisten jetzt aktualisieren",
		Text = "Schreibt deine Zahlen sofort in die Bestenlisten und holt sie neu (sonst jede Minute).",
		Ausfuehren = function()
			local an = Bestenliste.jetztAktualisieren()
			return if an then "Bestenlisten aktualisiert." else "Kein Speicher: die Tafeln zeigen nur diesen Server."
		end,
	})
	if GameConfig.Kasino.Spielbar then
	neu({
		Id = "BestenlisteKasino",
		Kategorie = "Spielstand",
		Name = "Kasino-Rekord setzen",
		Text = "Tut so, als hättest du im Kasino so viel Gold auf einmal gewonnen. Achtung: kommt auch in die echte Bestenliste.",
		Zahl = 50000,
		Ausfuehren = function(spieler, zahl)
			Bestenliste.kasinoGewinn(spieler, zahl)
			return "Kasino-Rekord: " .. TestBefehle.zahlText(Bestenliste.wert(spieler, "Kasino")) .. " Gold"
		end,
	})
	end
end

return true
