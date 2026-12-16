--!nocheck
-- Wirtschafts-Simulator: Wie schnell kommt ein Spieler voran?
-- Ein gedachter Spieler läuft immer die gleiche Runde (Grube -> Werkstatt -> Mauer -> Grube)
-- und kauft immer das, was ihm pro Gold am meisten bringt. Alle Zahlen kommen aus
-- src/shared/GameConfig.luau (und MeilensteinConfig), also zeigt der Simulator sofort,
-- was eine Änderung dort bewirkt.
--
-- Aufruf im Projektordner:  lune run tests/wirtschaft [Stunden] [-v]
--   -v zeigt jeden Kauf.
-- Grob vereinfacht: Wege sind Straßenlängen, Aufträge/Erfolge/Kasino zählen nicht mit,
-- und der Spieler macht keine Pausen. Echte Kinder spielen langsamer (etwa x1,3 bis x2).
local process = require("@lune/process")
local M = require("./mock")

M.weltNeu()
local shared = M.ordnerLaden("src/shared", "Shared")
M.einhaengen(shared, M.spiel().ReplicatedStorage)
local G = M.modul(shared.GameConfig, "client")
local MC = M.modul(shared.MeilensteinConfig, "client")

local STUNDEN = tonumber(process.args[1]) or 12
local LAUT = table.find(process.args, "-v") ~= nil

----------------------------------------------------------------------
-- Annahmen über das Spielen (nicht in GameConfig)
----------------------------------------------------------------------
local A = {
	TerrainAnteil = 0.75, -- so viel der Kugel nimmt das echte (weiche) Terrain pro Schlag weg
	Netz = 0.1, -- Sekunden Verzögerung pro Schlag (Klicken, Internet)
	GrubeExtra = 12, -- Sekunden pro Runde: in die Grube klettern, Stellen suchen, Leiter
	StationenWege = 15, -- Sekunden pro Runde in der Werkstatt von Station zu Station
	MauerReise = 5, -- Sekunden: mit M zum Bauende reisen
	BusWarten = G.Bus.Takt / 2, -- im Schnitt so lange auf den Bus warten (halber Takt)
	LagenAnteil = 0.7, -- bis zu diesem Anteil der Lagen gräbt man im Schnitt, bevor die Grube neu gefüllt wird
	WERKSTATT_X = 45,
}

----------------------------------------------------------------------
-- Hilfen
----------------------------------------------------------------------
local function steinart(id)
	return G.steinart(id)
end
local function steinWert(id) -- Gold pro Stein (mit Ziegeln pro Stein)
	local a = steinart(id)
	return a.Wert * (a.ZiegelProStein or 1)
end

-- Durchschnittlicher Wert eines Steins aus einer Grube (und Funde-Chance)
local function grubenWert(lagen, abLage, bisAnteil)
	local n = #lagen
	local von = abLage or 1
	local bis = math.max(von, math.min(n, math.ceil(n * (bisAnteil or A.LagenAnteil)) + (von - 1)))
	-- Harte Steine (Haerte) geben pro abgegrabenem Volumen weniger Steine:
	-- Man gräbt in jeder Lage gleich viel Volumen, harte Steine machen davon einen kleineren Teil aus.
	local summe, fund, k, steine = 0, 0, 0, 0
	for i = von, bis do
		local lage = lagen[i]
		local basis = G.steinartVonMaterial(lage.Material)
		local rest = 1
		local w, n = 0, 0 -- Gold und Steine pro Volumen-Einheit
		for id, anteil in lage.Seltene do
			w += anteil / G.haerte(id) * steinWert(id)
			n += anteil / G.haerte(id)
			rest -= anteil
		end
		local grund = basis and basis.Id or "Rohstein"
		w += rest / G.haerte(grund) * steinWert(grund)
		n += rest / G.haerte(grund)
		summe += w
		steine += n
		fund += lage.FundChance
		k += 1
	end
	-- Wert pro Stein, Fund-Chance pro Stein, mittlere Härte (Volumen pro Stein im Vergleich zu Rohstein)
	return summe / steine, fund / k, k / steine
end

local FUND_WERT = 0
do
	local gw, sw = 0, 0
	for _, f in G.Funde do
		gw += f.Gewicht
		sw += f.Gewicht * f.Wert
	end
	FUND_WERT = sw / gw
end

----------------------------------------------------------------------
-- Spielerzustand
----------------------------------------------------------------------
local function neuerSpieler()
	return {
		Gold = 0,
		Zeit = 0,
		Werkzeuge = { Faust = 0 }, -- [Id] = Upgrade-Stufe
		Upgrades = {},
		Gelernt = {},
		PunkteGekauft = 0,
		Punkte = 0,
		Gesetzt = 0, -- alle gesetzten Ziegel (für das Level)
		GesetztBeiRebirth = 0,
		LevelBelohnt = 1,
		Brueche = { Alt = true },
		Fahrzeug = nil,
		Rebirths = 0,
		RebirthsGesamt = 0,
		Prestige = 0,
		Siegel = 0,
		Boni = {},
		Abschnitte = 0,
		ZiegelImAbschnitt = 0,
		Rekord = 0,
		Mitarbeiter = { Steinhauer = 0, Traeger = 0 },
		Fabrik = false,
		Ereignisse = {},
	}
end

local function summe(s, name)
	local skill, upg, sie = 0, 0, 0
	local segen = G.rebirthWirkung(s.Rebirths)[name]
	if segen and (name == "Tragkraft" or name == "Laufen") then
		skill += segen
	elseif segen then
		sie = (1 + sie) * (1 + segen) - 1 -- als eigener Faktor (wird unten malgenommen)
	end
	for id in s.Gelernt do
		local f = G.faehigkeit(id)
		skill += f.Wirkung[name] or 0
	end
	for id, stufe in s.Upgrades do
		local u = G.upgrade(id)
		upg += (u.ProStufe[name] or 0) * stufe
	end
	for id, stufe in s.Boni do
		local b = G.siegelBonus(id)
		sie += (b.ProStufe[name] or 0) * stufe
	end
	return skill, upg, sie
end
local function faktor(s, name)
	local a, b, c = summe(s, name)
	return math.max(0.05, (1 + a) * (1 + b) * (1 + c))
end
local function plus(s, name)
	local a, b, c = summe(s, name)
	return a + b + c
end

local function bestesWerkzeug(s)
	local beste = G.Werkzeuge[1]
	for _, w in G.Werkzeuge do
		if s.Werkzeuge[w.Id] then
			beste = w
		end
	end
	return beste
end

-- Gold pro Ziegel-Faktor (Skills, Siegel, Rebirth, Prestige)
local function goldFaktor(s)
	local frei = {}
	for id in s.Werkzeuge do
		frei[id] = true
	end
	-- Glückskelle: Chance auf fünffaches Gold = im Schnitt (1 + 4 * Chance)
	return faktor(s, "Gold") * G.verzauberungsFaktor(s.Rebirths, s.Prestige) * G.werkzeugGold(frei, s.Werkzeuge)
		* (1 + 4 * math.min(1, plus(s, "Glueckskelle")))
end

local function bruchPos(id)
	return G.steinbruch(id).Position
end

local function wandEndeX(s)
	local S = G.MauerStrecke
	local laenge = S.LaengeInZiegeln * G.ZiegelGroesse.Z
	return S.StartX + s.Abschnitte * laenge + math.floor(s.Abschnitte / S.TurmAlle) * S.TurmBreite
end

local ZIEGEL_PRO_ABSCHNITT = G.MauerStrecke.LaengeInZiegeln * G.MauerStrecke.HoeheInZiegeln * G.MauerStrecke.DickeInZiegeln

-- Weg in Sekunden zwischen zwei X-Positionen (plus Abstecher zur Seite)
local function reise(s, vonX, nachX, seitlich)
	local d = math.abs(vonX - nachX) + math.abs(seitlich or 0)
	local laufen = G.Laufen + plus(s, "Laufen")
	local t = d / laufen
	if s.Fahrzeug then
		-- fast der ganze Weg ist Straße (dort schneller, GameConfig.Fahren.StrassenFaktor)
		t = math.min(t, d / (G.fahrzeug(s.Fahrzeug).Tempo * (G.Fahren.StrassenFaktor or 1)) + 4)
	else
		-- Bus fährt nur auf der Hauptstraße zwischen Grube und Mauer
		local bus = A.BusWarten + math.abs(vonX - nachX) / G.Bus.Tempo + G.Bus.HalteZeit + math.abs(seitlich or 0) / laufen
		t = math.min(t, bus)
	end
	return t
end

-- Eine Runde mit allem Drum und Dran. Gibt zurück: Sekunden, Ziegel, Gold
local function runde(s, bruchId)
	local w = bestesWerkzeug(s)
	local stufe = s.Werkzeuge[w.Id] or 0
	local up = G.WerkzeugUpgrade
	local radius = w.Radius * (1 + up.Radius * stufe) * faktor(s, "Kraft") ^ (1 / 3)
	local bruch = G.steinbruch(bruchId)
	local wert, fundChance, haerte = grubenWert(bruch.Lagen)
	local proSchlag = (4 / 3 * math.pi * radius ^ 3) * A.TerrainAnteil / (G.Abbau.VolumenProStein * haerte)
	local pause = math.max(0.08, w.Abklingzeit * math.max(0.3, 1 + up.Abklingzeit * stufe) * faktor(s, "Abklingzeit")) + (if w.Halten then 0.02 else A.Netz)
	local tragen = G.Abbau.Tragkraft + plus(s, "Tragkraft")
	local ladung = if s.Fahrzeug then G.fahrzeug(s.Fahrzeug).Ladeplatz else 0
	local n = tragen + ladung

	-- Rohsteine bilden auch Funde
	local zeit = 0
	local grabZeit = n / proSchlag * pause
	zeit += grabZeit + A.GrubeExtra
	if ladung > 0 then
		zeit += math.min(ladung * G.Beladen.Takt, G.Beladen.DauerMax) * 2 -- Beladen und Abladen
		-- Für Ladungen muss man mehrmals den Rucksack füllen und zum Auto laufen
		zeit += math.ceil(ladung / tragen) * 6
	end
	local p = bruch.Position
	zeit += reise(s, p.X, A.WERKSTATT_X, p.Z)

	-- Werkstatt
	local V = G.Verarbeitung
	local zps = math.max(0.1, V.ZeitProStein * faktor(s, "ZeitProStein")) / V.ZeitProStein
	zeit += G.schrittDauer(V.Schmelzen, n) * zps * faktor(s, "ZeitSchmelzen")
	zeit += G.schrittDauer(V.Formen, n) * zps * faktor(s, "ZeitFormen")
	zeit += G.schrittDauer(V.Abkuehlen, n) * zps * faktor(s, "ZeitAbkuehlen")
	zeit += A.StationenWege
	-- Veredeln, wenn es sich lohnt
	local vf = 1
	for _, v in V.Veredelungen do
		if s.Gelernt[v.Faehigkeit] then
			vf = math.max(vf, v.Faktor + plus(s, "VeredelGold"))
		end
	end
	if vf > 1 then
		local v = if vf >= 2 then V.Veredelungen[2] else V.Veredelungen[1]
		zeit += G.schrittDauer(v, n) * zps * faktor(s, "ZeitVeredeln")
	end

	-- Mauer
	zeit += A.MauerReise + G.Mauer.AlleSetzenHalten
	zeit += n * math.max(0.02, G.Mauer.ZeitProZiegel * faktor(s, "ZeitProZiegel"))
	-- Zurück zur Grube (Auto reist mit)
	zeit += reise(s, wandEndeX(s), p.X, p.Z)

	local gold = n * wert * vf * goldFaktor(s) + n * fundChance * faktor(s, "Funde") * FUND_WERT
	return zeit, n, gold, grabZeit
end

-- Was bringen Mitarbeiter und Fabrik pro Sekunde (Ziegel und Gold)?
local function automatik(s)
	local MA = G.Mitarbeiter
	if s.Mitarbeiter.Steinhauer == 0 then
		return 0, 0
	end
	local hauer = s.Mitarbeiter.Steinhauer * MA.SteineProMinute / 60 * faktor(s, "HauerTempo")
	-- Steinhauer arbeiten im besten freigeschalteten Steinbruch (Automatik.besterBruch)
	local bruch = G.Steinbrueche[1]
	for _, b in G.Steinbrueche do
		if s.Brueche[b.Id] then
			bruch = b
		end
	end
	local lage = 1 + plus(s, "HauerLage")
	local wert = grubenWert(bruch.Lagen, math.min(lage, #bruch.Lagen), 0.01)
	hauer /= G.lagenHaerte(bruch, math.floor(lage)) -- harter Stein dauert auch für Steinhauer länger
	if not s.Fabrik or s.Mitarbeiter.Traeger == 0 then
		-- Ohne Fabrik: Steine liegen im Steinlager, der Spieler nimmt sie mit (spart nur Graben).
		return 0, 0, hauer
	end
	local weg = math.abs(G.Zonen.Arbeiterlager.Position.X - G.Fabrik.Position.X) * 2
	local traeger = s.Mitarbeiter.Traeger * (MA.TraegerLadung + plus(s, "TraegerLadung")) / (weg / (MA.TraegerTempo * faktor(s, "TraegerTempo")) + 10)
	-- Fabrik: eine Linie, langsamste Maschine bestimmt das Tempo
	local F = G.Fabrik
	local stapel = F.Stapel + plus(s, "Stapel")
	local langsamste = 0
	for _, m in F.Maschinen do
		if m.Zeit and (m.Id == "Ofen" or m.Id == "Presse" or m.Id == "Kuehler") then
			-- kleine Maschinen schaffen nur ein paar Steine auf einmal (Kapazität, Gruppen-Upgrades)
			local kapazitaet = if G.maschinenKapazitaet then G.maschinenKapazitaet(m, s.Upgrades) else stapel
			local zeit = if G.paletteZeit then G.paletteZeit(m, stapel, kapazitaet, faktor(s, "MaschinenZeit")) else m.Zeit * faktor(s, "MaschinenZeit")
			langsamste = math.max(langsamste, zeit)
		end
	end
	langsamste = math.max(langsamste, F.BandZeit * faktor(s, "BandZeit"))
	local fabrik = stapel / langsamste
	local rate = math.min(hauer, traeger, fabrik)
	return rate, rate * wert * goldFaktor(s), hauer
end

-- Gold pro Sekunde mit dem besten Steinbruch
local function tempo(s)
	local beste, besterBruch = 0, "Alt"
	for id in s.Brueche do
		-- Harter Stein: ohne das nötige Werkzeug kann man dort nicht graben
		if not G.werkzeugReicht(G.steinbruch(id), bestesWerkzeug(s).Id) then
			continue
		end
		local t, n, gold = runde(s, id)
		local _, autoGold, hauer = automatik(s)
		local g = gold / t + autoGold
		if hauer and hauer > 0 and autoGold == 0 then
			-- Steinlager ohne Fabrik: Die Steine der Hauer nimmt man mit und spart sich das Graben
			-- (aber nicht die Wege; die Steine sind aus der obersten Lage, also nicht besser)
			local _, _, _, grabZeit = runde(s, id)
			g = gold / (t - math.min(1, hauer * t / n) * grabZeit)
		end
		if g > beste then
			beste, besterBruch = g, id
		end
	end
	return beste, besterBruch
end

----------------------------------------------------------------------
-- Was kann man kaufen? Jede Möglichkeit: { Name, Preis, anwenden(s) }
----------------------------------------------------------------------
local function kopie(t)
	local k = {}
	for a, b in t do
		k[a] = if type(b) == "table" then kopie(b) else b
	end
	return k
end

local NUR_SKILLS = false -- Fähigkeiten lernt lernen() extra (kosten keine Gold)
local function moeglichkeiten(s)
	local liste = {}
	-- Werkzeuge
	for _, w in G.Werkzeuge do
		if not s.Werkzeuge[w.Id] and (not w.BrauchtFaehigkeit or s.Gelernt[w.BrauchtFaehigkeit]) then
			table.insert(liste, { Name = "Werkzeug " .. w.Name, Preis = w.Preis, Art = "Werkzeug", tun = function(x)
				x.Werkzeuge[w.Id] = 0
			end })
		end
	end
	local w = bestesWerkzeug(s)
	local st = s.Werkzeuge[w.Id] or 0
	if st < G.WerkzeugUpgrade.MaxStufe then
		table.insert(liste, { Name = w.Name .. " Stufe " .. st + 1, Preis = G.werkzeugUpgradePreis(w, st), tun = function(x)
			x.Werkzeuge[w.Id] = st + 1
		end })
	end
	-- Upgrades (Laden und Werkstatt)
	for _, u in G.Upgrades do
		local gesperrt = (u.AbLevel and G.levelAus(s.Gesetzt) < u.AbLevel) or (u.AbRebirth and s.RebirthsGesamt < u.AbRebirth)
		if gesperrt then
			continue
		end
		if u.Station ~= "Arbeiterlager" and u.Station ~= "Fabrik" or (u.Station == "Arbeiterlager" and s.Mitarbeiter.Steinhauer > 0) or (u.Station == "Fabrik" and s.Fabrik) then
			local stufe = s.Upgrades[u.Id] or 0
			if stufe < u.MaxStufe then
				table.insert(liste, { Name = u.Name .. " " .. stufe + 1, Preis = G.upgradePreis(u, stufe), tun = function(x)
					x.Upgrades[u.Id] = stufe + 1
				end })
			end
		end
	end
	-- Fähigkeiten (mit gekauften Punkten)
	for _, f in G.Skilltree.Faehigkeiten do
		if not s.Gelernt[f.Id] then
			local ok = true
			for _, b in f.Braucht or {} do
				if not s.Gelernt[b] then
					ok = false
				end
			end
			-- Skillpunkte gibt es nur für Level und Rebirths (nicht für Gold)
			if (f.AbLevel and G.levelAus(s.Gesetzt) < f.AbLevel) or (f.AbRebirth and s.RebirthsGesamt < f.AbRebirth) or s.Punkte < f.Kosten then
				ok = false
			end
			if ok and NUR_SKILLS then
				table.insert(liste, { Name = "Fähigkeit " .. f.Name, Preis = 0, Skill = true, Kosten = f.Kosten, tun = function(x)
					x.Punkte -= f.Kosten
					x.Gelernt[f.Id] = true
				end })
			end
		end
	end
	-- Steinbrüche
	for _, b in G.Steinbrueche do
		if not s.Brueche[b.Id] and s.RebirthsGesamt >= (b.BrauchtRebirths or 0) then
			-- Harter Stein: Fehlt das nötige Werkzeug, kauft man es gleich mit
			local reicht, noetig = G.werkzeugReicht(b, bestesWerkzeug(s).Id)
			if reicht then
				table.insert(liste, { Name = "Steinbruch " .. b.Name, Preis = b.Preis, Art = "Bruch", tun = function(x)
					x.Brueche[b.Id] = true
				end })
			elseif not noetig.BrauchtFaehigkeit or s.Gelernt[noetig.BrauchtFaehigkeit] then
				table.insert(liste, { Name = "Steinbruch " .. b.Name .. " + " .. noetig.Name, Preis = b.Preis + noetig.Preis, Art = "Bruch", tun = function(x)
					x.Brueche[b.Id] = true
					x.Werkzeuge[noetig.Id] = x.Werkzeuge[noetig.Id] or 0
				end })
			end
		end
	end
	-- Fahrzeuge (nur besser als das jetzige)
	local jetzt = s.Fahrzeug and G.fahrzeug(s.Fahrzeug)
	for _, f in G.Fahrzeuge do
		if f.Ladeplatz > 0 and (not jetzt or f.Preis > jetzt.Preis) then
			table.insert(liste, { Name = "Fahrzeug " .. f.Name, Preis = f.Preis, Art = "Fahrzeug", tun = function(x)
				x.Fahrzeug = f.Id
			end })
		end
	end
	-- Mitarbeiter und Fabrik
	if s.Gelernt[G.Mitarbeiter.BrauchtFaehigkeit] then
		for _, art in G.Mitarbeiter.Arten do
			local n = s.Mitarbeiter[art.Id]
			if n < art.Max then
				table.insert(liste, { Name = art.Name .. " " .. n + 1, Preis = G.mitarbeiterPreis(art, n), Art = "Mitarbeiter", tun = function(x)
					x.Mitarbeiter[art.Id] = n + 1
				end })
			end
		end
	end
	if s.Gelernt[G.Fabrik.BrauchtFaehigkeit] and not s.Fabrik then
		local preis = G.Fabrik.Preis
		for _, id in { "Ofen", "Presse", "Kuehler" } do
			preis += G.maschine(id).Preis
		end
		preis += 6 * G.maschine("Band").Preis -- ein paar Bänder mehr als geschenkt
		-- ohne Träger kommt nichts in der Fabrik an: den ersten gleich mit einplanen
		local traeger = G.mitarbeiterArt("Traeger")
		local hauer = G.mitarbeiterArt("Steinhauer")
		-- so viele Träger, wie es Steinhauer gibt (beide schaffen etwa gleich viel)
		local brauchtTraeger = math.min(traeger.Max, math.max(1, s.Mitarbeiter.Steinhauer))
		for i = s.Mitarbeiter.Traeger, brauchtTraeger - 1 do
			preis += G.mitarbeiterPreis(traeger, i)
		end
		if s.Mitarbeiter.Steinhauer == 0 and s.Gelernt[G.Mitarbeiter.BrauchtFaehigkeit] then
			preis += G.mitarbeiterPreis(hauer, 0)
		end
		if s.Gelernt[G.Mitarbeiter.BrauchtFaehigkeit] then
			table.insert(liste, { Name = "Fabrik mit Linie", Preis = preis, Art = "Fabrik", tun = function(x)
				x.Fabrik = true
				x.Mitarbeiter.Traeger = math.max(brauchtTraeger, x.Mitarbeiter.Traeger)
				x.Mitarbeiter.Steinhauer = math.max(1, x.Mitarbeiter.Steinhauer)
			end })
		end
	end
	return liste
end

-- Bewertung: zusätzliches Gold pro Sekunde je Gold Preis
local function bewerten(s, m)
	local vorher = tempo(s)
	local k = kopie(s)
	m.tun(k)
	local nachher = tempo(k)
	-- Freischaltungen ohne direkten Nutzen (z. B. Meisterschmied) bekommen den Wert dessen, was sie öffnen
	if nachher <= vorher and m.Skill then
		local bester = 0
		for _, m2 in moeglichkeiten(k) do
			if not m2.Skill and m2.Preis > 0 and m2.Preis < 5000000 then
				local k2 = kopie(k)
				m2.tun(k2)
				bester = math.max(bester, (tempo(k2) - vorher) / (m.Preis + m2.Preis))
			end
		end
		return bester * 0.8
	end
	if m.Preis <= 0 then
		return math.huge
	end
	return (nachher - vorher) / m.Preis
end

----------------------------------------------------------------------
-- Simulation
----------------------------------------------------------------------
local function ereignis(s, text)
	table.insert(s.Ereignisse, { s.Zeit, text })
	if LAUT then
		print(("%6.1f min  %s  (Gold %d)"):format(s.Zeit / 60, text, s.Gold))
	end
end
local ersteMal = {}
local function einmal(s, schluessel, text)
	if not ersteMal[schluessel] then
		ersteMal[schluessel] = s.Zeit
		ereignis(s, text)
	end
end

-- Skillpunkte ausgeben: erst was am meisten Tempo pro Punkt bringt, sonst die billigste
-- (Freischaltungen wie Vorarbeiter oder Meisterschmied lohnen sich erst später)
local function lernen(s)
	for _ = 1, 30 do
		NUR_SKILLS = true
		local liste = moeglichkeiten(s)
		NUR_SKILLS = false
		local skills = {}
		for _, m in liste do
			if m.Skill then
				table.insert(skills, m)
			end
		end
		if #skills == 0 then
			return
		end
		local vorher = tempo(s)
		local beste, besterWert = nil, -1
		for _, m in skills do
			local k = kopie(s)
			m.tun(k)
			local wert = (tempo(k) - vorher) / m.Kosten
			if wert > besterWert + 1e-9 or (math.abs(wert - besterWert) <= 1e-9 and m.Kosten < beste.Kosten) then
				beste, besterWert = m, wert
			end
		end
		beste.tun(s)
		if LAUT then
			ereignis(s, "lernt " .. beste.Name)
		end
	end
end

local function einkaufen(s)
	lernen(s)
	for _ = 1, 50 do
		local beste, besterWert = nil, 0
		for _, m in moeglichkeiten(s) do
			local wert = bewerten(s, m)
			if wert > besterWert then
				beste, besterWert = m, wert
			end
		end
		if not beste or beste.Preis > s.Gold then
			return
		end
		s.Gold -= beste.Preis
		beste.tun(s)
		if LAUT then
			ereignis(s, "kauft " .. beste.Name .. " für " .. beste.Preis)
		end
		if beste.Art == "Bruch" then
			einmal(s, beste.Name, "kauft " .. beste.Name .. " (" .. beste.Preis .. " Gold)")
		elseif beste.Art == "Fahrzeug" then
			einmal(s, beste.Name, "kauft " .. beste.Name)
		elseif beste.Art == "Werkzeug" then
			einmal(s, beste.Name, "kauft " .. beste.Name)
		elseif beste.Art == "Fabrik" then
			einmal(s, "Fabrik", "kauft die Fabrik")
		elseif beste.Art == "Mitarbeiter" then
			einmal(s, "Mitarbeiter", "stellt ersten Mitarbeiter ein")
		end
	end
end

local function siegelLaden(s)
	for _ = 1, 30 do
		local beste, wert = nil, 0
		for _, b in G.SiegelBoni do
			local stufe = s.Boni[b.Id] or 0
			local preis = G.siegelPreis(b, stufe)
			if stufe < b.MaxStufe and preis <= s.Siegel then
				local k = kopie(s)
				k.Boni[b.Id] = stufe + 1
				local w = (tempo(k) - tempo(s)) / preis + (if b.ProStufe.StartGold then b.ProStufe.StartGold / 20000 / preis else 0)
				if w > wert then
					beste, wert = b, w
				end
			end
		end
		if not beste then
			return
		end
		local stufe = s.Boni[beste.Id] or 0
		s.Siegel -= G.siegelPreis(beste, stufe)
		s.Boni[beste.Id] = stufe + 1
	end
end

local function zuruecksetzen(s)
	s.Gold = 0
	s.Werkzeuge = { Faust = 0 }
	-- Skilltree "Schnellstart": die ersten Werkzeuge gibt es gleich wieder
	local start = 0
	for id in s.Gelernt do
		start = math.max(start, G.faehigkeit(id).Wirkung.StartWerkzeug or 0)
	end
	for i = 1, start do
		s.Werkzeuge[G.Werkzeuge[i].Id] = 0
	end
	-- Skilltree "Erbe des Baumeisters": ein Teil der Upgrade-Stufen bleibt
	local behalten = 0
	for id in s.Gelernt do
		behalten += G.faehigkeit(id).Wirkung.UpgradesBehalten or 0
	end
	local alt = s.Upgrades
	s.Upgrades = {}
	for id, stufe in alt do
		if math.floor(stufe * behalten) > 0 then
			s.Upgrades[id] = math.floor(stufe * behalten)
		end
	end
	s.GesetztBeiRebirth = s.Gesetzt
	s.Abschnitte = 0
	s.ZiegelImAbschnitt = 0
	s.Mitarbeiter = { Steinhauer = 0, Traeger = 0 }
end

local function rebirth(s)
	local ziel = G.rebirthZiel(s.Rebirths)
	s.Siegel += G.siegelFuerRebirth(s.Abschnitte, ziel, s.Prestige)
	local werkzeuge = s.Werkzeuge
	zuruecksetzen(s)
	if (s.Boni.Werkzeugerbe or 0) > 0 then
		for id in werkzeuge do
			s.Werkzeuge[id] = 0
		end
	end
	s.Rebirths += 1
	s.RebirthsGesamt += 1
	s.Punkte += G.rebirthSkillpunkte(s.Rebirths) + plus(s, "RebirthPunkte")
	siegelLaden(s)
	s.Gold += plus(s, "StartGold")
	ereignis(s, ("Rebirth %d (gesamt %d, Level %d, %d Skills gelernt)"):format(s.Rebirths, s.RebirthsGesamt, G.levelAus(s.Gesetzt), (function() local n = 0 for _ in s.Gelernt do n += 1 end return n end)()))
end

local function prestige(s)
	zuruecksetzen(s)
	s.Prestige += 1
	s.Rebirths = 0
	s.Siegel = 0
	s.Boni = {}
	s.Werkzeuge = { Faust = 0 }
	s.Punkte += G.Prestige.SkillpunkteProPrestige
	ereignis(s, "PRESTIGE " .. s.Prestige)
end

local s = neuerSpieler()
local ende = STUNDEN * 3600
local naechsterBericht = 0
local verlauf = {}
local offlineGold = 0
local function rebirthBereit(s)
	return s.Abschnitte >= G.rebirthZiel(s.Rebirths) and s.Gesetzt - s.GesetztBeiRebirth >= G.rebirthZiegel(s.Rebirths)
end
while s.Zeit < ende do
	-- Ist die Mauer für den Rebirth fertig, spart der Spieler auf die Opfergabe
	if not rebirthBereit(s) then
		einkaufen(s)
	else
		lernen(s)
	end
	local _, bruch = tempo(s)
	local t, n, gold = runde(s, bruch)
	local autoZiegel, autoGold = automatik(s)
	s.Zeit += t
	s.Gold += gold + autoGold * t
	-- Ziegel an die Mauer
	local ziegel = n + autoZiegel * t
	s.ZiegelImAbschnitt += ziegel
	s.Gesetzt += ziegel
	-- Level: Skillpunkte für jedes neue Level
	local level = G.levelAus(s.Gesetzt)
	while s.LevelBelohnt < level do
		s.LevelBelohnt += 1
		s.Punkte += G.punkteFuerLevel(s.LevelBelohnt)
	end
	while s.ZiegelImAbschnitt >= ZIEGEL_PRO_ABSCHNITT do
		s.ZiegelImAbschnitt -= ZIEGEL_PRO_ABSCHNITT
		s.Abschnitte += 1
		local m = MC.bei(s.Abschnitte)
		if m then
			local erst = s.Abschnitte > s.Rekord
			local g, punkte = MC.belohnung(m, erst)
			s.Gold += g or 0 -- Meilenstein-Gold ist fest (ohne Gold-Faktor), siehe Meilensteine.luau
			s.Punkte += punkte or 0
		end
		s.Rekord = math.max(s.Rekord, s.Abschnitte)
		einmal(s, "Abschnitt" .. s.Abschnitte .. "_" .. s.RebirthsGesamt, "") -- still
	end
	if s.Zeit >= naechsterBericht then
		local g = tempo(s)
		local t, _, _, grab = runde(s, bruch)
		table.insert(verlauf, { s.Zeit, g, s.Gold, s.Abschnitte, s.RebirthsGesamt, s.Prestige, bruch, bestesWerkzeug(s).Name, grab / t })
		if table.find(process.args, "-d") then
			-- Woher kommt das Gold? Alle Faktoren einer Runde einzeln
			local frei = {}
			for id in s.Werkzeuge do
				frei[id] = true
			end
			local _, n = runde(s, bruch)
			local wert = grubenWert(G.steinbruch(bruch).Lagen)
			print(("  %5.0f min  Steine/Runde %d  Wert/Stein %.0f  Runde %.0f s  Gold-Faktoren: Skills/Upgrades %.2f  Rebirth+Prestige %.2f  Werkzeug %.2f  Glück %.2f  Fahrzeug %s"):format(
				s.Zeit / 60, n, wert, t, faktor(s, "Gold"), G.verzauberungsFaktor(s.Rebirths, s.Prestige), G.werkzeugGold(frei, s.Werkzeuge),
				1 + 4 * math.min(1, plus(s, "Glueckskelle")), tostring(s.Fahrzeug)))
		end
		naechsterBericht += 15 * 60
	end
	if rebirthBereit(s) and s.Gold >= G.rebirthPreis(s.Rebirths) then
		rebirth(s)
		if s.Rebirths >= G.prestigeZiel(s.Prestige) then
			prestige(s)
		end
	end
end

----------------------------------------------------------------------
-- Bericht
----------------------------------------------------------------------
local function zeit(sek)
	if sek < 3600 then
		return ("%d min"):format(sek / 60)
	end
	return ("%d h %02d min"):format(sek // 3600, (sek % 3600) / 60)
end
print("Wichtige Momente (gedachter Spieler ohne Pausen):")
for _, e in s.Ereignisse do
	if e[2] ~= "" and not e[2]:find("^kauft .* für") then
		print(("  %10s  %s"):format(zeit(e[1]), e[2]))
	end
end
print("\nVerlauf alle 15 Minuten:")
-- Graben = Anteil einer Runde, den man mit Graben verbringt (der Rest: Wege, Werkstatt, Mauer)
print("     Zeit   Gold/min    Gold  Abschn. Rebirths Prestige  Steinbruch  Graben  Werkzeug")
for _, v in verlauf do
	print(("%9s %9.0f %8.0f %6d %7d %8d    %-10s %4.0f %%  %s"):format(zeit(v[1]), v[2] * 60, v[3], v[4], v[5], v[6], v[7], v[9] * 100, v[8]))
end

-- Kasino: Wie viel kommt im Schnitt zurück? (muss unter 1 sein)
local K = G.Kasino
local rad = 0
for _, f in K.Rad.Felder do
	rad += f / #K.Rad.Felder
end
local gw = 0
for _, b in K.Automat.Bilder do
	gw += b.Gewicht
end
local automat = 0
local bilder = K.Automat.Bilder
for _, a in bilder do
	for _, b in bilder do
		for _, c in bilder do
			local p = a.Gewicht * b.Gewicht * c.Gewicht / gw ^ 3
			local f = 0
			if a == b and b == c then
				f = a.Dreier
			else
				local drachen = (if a.Id == "Drache" then 1 else 0) + (if b.Id == "Drache" then 1 else 0) + (if c.Id == "Drache" then 1 else 0)
				if drachen >= 2 then
					f = K.Automat.ZweiDrachen
				elseif a == b or b == c or a == c then
					f = K.Automat.ZweiGleiche
				end
			end
			automat += p * f
		end
	end
end
print(("\nKasino, im Schnitt zurück pro 1 Gold Einsatz: Münze %.3f, Rad %.3f, Automat %.3f, Roulette %.3f"):format(K.Muenze.Gewinn / 2, rad, automat, 36 / 37))
