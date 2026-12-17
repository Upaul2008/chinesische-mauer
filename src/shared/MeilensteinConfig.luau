-- MeilensteinConfig: Besondere Orte entlang der endlosen Mauer und die Landschaften.
--
-- Alle paar Abschnitte kommt etwas Besonderes: ein Rastplatz, ein Ehrentor über der Straße,
-- ein Dorf, eine Garnison, ein Fluss mit Brücke, eine Pagode ... Man sieht es schon von weitem
-- (dunkel, mit einem Schild darüber). Sobald der Abschnitt davor fertig ist, wird gefeiert:
-- Feuerwerk, die Laternen gehen an, die Fahnen gehen hoch und es gibt eine Belohnung.
--
-- Außerdem ändert sich alle 12 Abschnitte die Landschaft (Wiese, Steppe, Berge, Bambus, Schnee).
--
-- Benutzt von: src/server/Meilensteine.luau (bauen, feiern, belohnen),
--              src/server/Landschaften.luau (Boden und Pflanzen je Landschaft),
--              src/client/Meilensteine.client.luau (Banner, Anzeige "Nächstes Ziel").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local MeilensteinConfig = {}

MeilensteinConfig.Remote = "MeilensteinErreicht" -- Server -> Client: Banner zeigen

-- Knopf "Zum Bauende": von überall aus ans Ende der Mauer reisen (das eigene Auto reist mit)
MeilensteinConfig.ReiseRemote = "ZumBauendeReisen" -- Client -> Server
MeilensteinConfig.ReiseTaste = Enum.KeyCode.M
MeilensteinConfig.ReiseAbklingzeit = 8 -- Sekunden
-- Der Knopf erscheint erst, wenn die Mauer so viele fertige Abschnitte hat, und nur an der Mauer
-- selbst (östlich von GameConfig.MauerStrecke.StartX). Sonst wäre er eine Abkürzung vom
-- Steinbruch zur Mauer, und der Transport (Laufen, Bus, Fahrzeuge) wäre egal.
MeilensteinConfig.ReiseAbAbschnitten = 3
MeilensteinConfig.ReiseAbstandVorMauer = 30 -- so weit vor dem Mauerbeginn (Studs) zählt man schon als "an der Mauer"

----------------------------------------------------------------------
-- Belohnung
----------------------------------------------------------------------

-- Gold beim ersten Erreichen: GoldProAbschnitt * Abschnitt * Faktor der Art
MeilensteinConfig.GoldProAbschnitt = 120
-- Nach einem Rebirth erreicht man dieselben Meilensteine noch einmal. Dann gibt es nur so viel
-- vom Gold (und keine Skillpunkte mehr).
MeilensteinConfig.WiederholFaktor = 0.4

----------------------------------------------------------------------
-- Die Arten von Meilensteinen (wie sie aussehen, baut Meilensteine.luau)
----------------------------------------------------------------------
-- GoldFaktor   = mal so viel Gold wie normal
-- Skillpunkte  = so viele Skillpunkte beim ersten Mal
MeilensteinConfig.Arten = {
	Rastplatz = { GoldFaktor = 1, Skillpunkte = 0, Text = "Ein Teehaus für müde Bauarbeiter." },
	Tor = { GoldFaktor = 1.2, Skillpunkte = 1, Text = "Ein prächtiges Ehrentor über der Straße." },
	Dorf = { GoldFaktor = 1.2, Skillpunkte = 0, Text = "Die Leute ziehen in den Schutz deiner Mauer." },
	Garnison = { GoldFaktor = 1.5, Skillpunkte = 1, Text = "Soldaten bewachen jetzt diesen Teil der Mauer." },
	Fluss = { GoldFaktor = 1.5, Skillpunkte = 1, Text = "Deine Mauer überquert einen Fluss!" },
	Oase = { GoldFaktor = 1.3, Skillpunkte = 0, Text = "Händler mit Kamelen rasten an der Oase." },
	Pagode = { GoldFaktor = 1.5, Skillpunkte = 1, Text = "Eine Pagode mit fünf Dächern." },
	Pass = { GoldFaktor = 1.5, Skillpunkte = 1, Text = "Eine Festung bewacht den Weg in die neue Landschaft." },
	Drachentor = { GoldFaktor = 3, Skillpunkte = 3, Text = "Das Drachentor! Ein Wunder der Baukunst." },
}

----------------------------------------------------------------------
-- Die Landschaften. Jede gilt für LandschaftLaenge Abschnitte, dann kommt die nächste.
-- Nach der letzten geht es wieder von vorne los.
----------------------------------------------------------------------
MeilensteinConfig.LandschaftLaenge = 12

MeilensteinConfig.Landschaften = {
	{
		Id = "Wiese",
		Name = "Grüne Wiesen",
		Boden = Color3.fromRGB(106, 140, 72),
		BodenMaterial = Enum.Material.Grass,
		Pflanzen = "Laubbaum",
		PflanzenProStueck = 10,
	},
	{
		Id = "Steppe",
		Name = "Gelbe Steppe",
		Boden = Color3.fromRGB(205, 175, 110),
		BodenMaterial = Enum.Material.Sand,
		Pflanzen = "Steppe", -- trockene Büsche, Felsen, Dünen
		PflanzenProStueck = 12,
	},
	{
		Id = "Berge",
		Name = "Hohe Berge",
		Boden = Color3.fromRGB(120, 125, 95),
		BodenMaterial = Enum.Material.Ground,
		Pflanzen = "Berge", -- große Berge im Hintergrund, Kiefern, Felsen
		PflanzenProStueck = 8,
	},
	{
		Id = "Bambus",
		Name = "Bambuswald",
		Boden = Color3.fromRGB(85, 130, 60),
		BodenMaterial = Enum.Material.Grass,
		Pflanzen = "Bambus",
		PflanzenProStueck = 16,
	},
	{
		Id = "Schnee",
		Name = "Verschneite Ebene",
		Boden = Color3.fromRGB(235, 240, 245),
		BodenMaterial = Enum.Material.Snow,
		Pflanzen = "Schnee", -- verschneite Tannen
		PflanzenProStueck = 10,
	},
}

-- Die Landschaft für Abschnitt nummer (1, 2, 3 ...)
function MeilensteinConfig.landschaftFuerAbschnitt(nummer)
	local index = math.floor((math.max(nummer, 1) - 1) / MeilensteinConfig.LandschaftLaenge)
	local liste = MeilensteinConfig.Landschaften
	return liste[index % #liste + 1], index
end

----------------------------------------------------------------------
-- Die festen Meilensteine (danach geht es nach einem Muster endlos weiter).
-- Abschnitt = steht direkt hinter diesem Abschnitt. Fertig gebaut = erreicht.
----------------------------------------------------------------------
MeilensteinConfig.Feste = {
	{ Abschnitt = 2, Art = "Rastplatz", Name = "Teehaus am Wegesrand" },
	{ Abschnitt = 4, Art = "Tor", Name = "Das Jadetor" },
	{ Abschnitt = 6, Art = "Dorf", Name = "Dorf Hongqiao" },
	{ Abschnitt = 9, Art = "Garnison", Name = "Garnison des Nordens" },
	{ Abschnitt = 12, Art = "Fluss", Name = "Der Gelbe Fluss" },
	{ Abschnitt = 15, Art = "Oase", Name = "Karawanserei" },
	{ Abschnitt = 18, Art = "Tor", Name = "Das Wüstentor" },
	{ Abschnitt = 21, Art = "Dorf", Name = "Steppendorf Baiyin" },
	{ Abschnitt = 24, Art = "Pass", Name = "Der Bergpass" },
	{ Abschnitt = 27, Art = "Garnison", Name = "Adlerfeste" },
	{ Abschnitt = 30, Art = "Pagode", Name = "Wolkenpagode" },
	{ Abschnitt = 33, Art = "Dorf", Name = "Bergdorf Shimen" },
	{ Abschnitt = 36, Art = "Pass", Name = "Tor zum Bambuswald" },
	{ Abschnitt = 39, Art = "Tor", Name = "Das Bambustor" },
	{ Abschnitt = 42, Art = "Dorf", Name = "Dorf der Panda-Freunde" },
	{ Abschnitt = 45, Art = "Pagode", Name = "Pagode des Grünen Drachen" },
	{ Abschnitt = 48, Art = "Pass", Name = "Der Schneepass" },
	{ Abschnitt = 51, Art = "Garnison", Name = "Eisfestung" },
	{ Abschnitt = 54, Art = "Tor", Name = "Das Kristalltor" },
	{ Abschnitt = 57, Art = "Dorf", Name = "Schneedorf Bingcun" },
	{ Abschnitt = 60, Art = "Drachentor", Name = "Das Große Drachentor" },
}

-- Ab hier: alle EndlosAbstand Abschnitte ein Meilenstein nach diesem Muster
MeilensteinConfig.EndlosAb = 60
MeilensteinConfig.EndlosAbstand = 4
MeilensteinConfig.EndlosMuster = { "Tor", "Dorf", "Garnison", "Pagode", "Rastplatz", "Dorf" }
MeilensteinConfig.Namen = {
	Tor = { "Phönixtor", "Tor des Mondes", "Tigertor", "Kranichtor", "Tor der Morgenröte" },
	Dorf = { "Dorf Anping", "Dorf Liushu", "Dorf Taoyuan", "Dorf Qinghe", "Dorf Fengcun" },
	Garnison = { "Wolfsfeste", "Sturmfeste", "Feste der tausend Speere", "Himmelsfeste" },
	Pagode = { "Pagode der Stille", "Mondpagode", "Pagode der Weisheit" },
	Rastplatz = { "Teehaus zur Laterne", "Rasthaus am Hang", "Teehaus der Reisenden" },
	Pass = { "Neuer Pass" },
}

-- Steht bei Abschnitt nummer (hinter ihm) ein Meilenstein? Gibt ihn zurück oder nil.
-- Ergebnis: { Abschnitt, Art, Name, Id }
local cache = {}
function MeilensteinConfig.bei(nummer)
	if cache[nummer] ~= nil then
		return cache[nummer] or nil
	end
	local ergebnis = nil
	for _, eintrag in MeilensteinConfig.Feste do
		if eintrag.Abschnitt == nummer then
			ergebnis = table.clone(eintrag)
		end
	end
	if not ergebnis and nummer > MeilensteinConfig.EndlosAb then
		local laenge = MeilensteinConfig.LandschaftLaenge
		if nummer % laenge == 0 then
			-- Am Ende jeder Landschaft: ein Pass in die nächste, alle 60 ein Drachentor
			local naechste = MeilensteinConfig.landschaftFuerAbschnitt(nummer + 1)
			if nummer % 60 == 0 then
				ergebnis = { Abschnitt = nummer, Art = "Drachentor", Name = "Drachentor Nr. " .. (nummer // 60) }
			else
				ergebnis = { Abschnitt = nummer, Art = "Pass", Name = "Pass: " .. naechste.Name }
			end
		elseif (nummer - MeilensteinConfig.EndlosAb) % MeilensteinConfig.EndlosAbstand == 0 then
			local schritt = (nummer - MeilensteinConfig.EndlosAb) // MeilensteinConfig.EndlosAbstand
			-- Jeder dritte Schritt fällt auf einen Pass (siehe oben), darum nur die anderen zählen
			local index = schritt - schritt // 3
			local muster = MeilensteinConfig.EndlosMuster
			local art = muster[(index - 1) % #muster + 1]
			local namen = MeilensteinConfig.Namen[art]
			local name = namen[index % #namen + 1]
			ergebnis = { Abschnitt = nummer, Art = art, Name = name }
		end
	end
	if ergebnis then
		ergebnis.Id = "M" .. nummer
	end
	cache[nummer] = ergebnis or false
	return ergebnis
end

-- Der nächste Meilenstein nach Abschnitt nummer (der erste mit Abschnitt > nummer)
function MeilensteinConfig.naechsterNach(nummer)
	for n = nummer + 1, nummer + 200 do
		local m = MeilensteinConfig.bei(n)
		if m then
			return m
		end
	end
	return nil
end

-- Wie viel Gold und wie viele Skillpunkte gibt es? ersteMal = noch nie erreicht
function MeilensteinConfig.belohnung(meilenstein, ersteMal)
	local art = MeilensteinConfig.Arten[meilenstein.Art] or MeilensteinConfig.Arten.Rastplatz
	local gold = MeilensteinConfig.GoldProAbschnitt * meilenstein.Abschnitt * art.GoldFaktor
	if not ersteMal then
		gold *= MeilensteinConfig.WiederholFaktor
	end
	return math.floor(gold), if ersteMal then art.Skillpunkte else 0
end

----------------------------------------------------------------------
-- Wo liegt die Mauer? (dieselbe Rechnung wie in MauerSlots.luau)
----------------------------------------------------------------------

local S = GameConfig.MauerStrecke
local ABSCHNITT_LAENGE = S.LaengeInZiegeln * GameConfig.ZiegelGroesse.Z

function MeilensteinConfig.abschnittStartX(nummer)
	local tuermeDavor = math.floor((nummer - 1) / S.TurmAlle)
	return S.StartX + (nummer - 1) * ABSCHNITT_LAENGE + tuermeDavor * S.TurmBreite
end

function MeilensteinConfig.abschnittEndeX(nummer)
	return MeilensteinConfig.abschnittStartX(nummer) + ABSCHNITT_LAENGE
end

-- In welchem Abschnitt liegt diese X-Stelle? (Türme zählen zum Abschnitt davor)
function MeilensteinConfig.abschnittBeiX(x)
	if x < S.StartX then
		return 1
	end
	local gruppe = S.TurmAlle * ABSCHNITT_LAENGE + S.TurmBreite -- 3 Abschnitte + 1 Turm
	local g = math.floor((x - S.StartX) / gruppe)
	local rest = x - S.StartX - g * gruppe
	local imGruppe = math.min(math.floor(rest / ABSCHNITT_LAENGE), S.TurmAlle - 1)
	return g * S.TurmAlle + imGruppe + 1
end

-- Die X-Stelle, an der der Meilenstein steht (Mitte der Lücke hinter dem Abschnitt bzw. Ende)
function MeilensteinConfig.ortX(meilenstein)
	return MeilensteinConfig.abschnittEndeX(meilenstein.Abschnitt)
end

return MeilensteinConfig
