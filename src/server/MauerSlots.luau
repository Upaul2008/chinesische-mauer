-- MauerSlots: Die (fast) endlose Mauer. Baut, merkt sich und speichert alle Abschnitte.
--
-- Benutzt von:
--   Mauer.server.luau     (Ziegel setzen, Reisen zum Bauende)
--   DataStore.server.luau (Mauer speichern und beim nächsten Besuch wieder aufbauen)
--   Rebirth.server.luau   (Länge prüfen, Mauer zurücksetzen)
--
-- So funktioniert die Mauer:
--   - Sie besteht aus Abschnitten (GameConfig.MauerStrecke). Nur im AKTUELLEN Abschnitt gibt es
--     leere Plätze ("Slots"). Ist er voll, wird sofort der nächste Abschnitt angebaut.
--   - Nach jedem dritten Abschnitt kommt ein Wachturm, wie bei der echten Chinesischen Mauer.
--   - Vor dem Bauende werden Wiese, Straße und ein paar Bäume immer weiter gebaut.
--   - Damit das Spiel nicht langsam wird: Die letzten fertigen Abschnitte behalten ihre
--     einzelnen Ziegel, ältere werden zu einem einzigen Block mit Ziegel-Muster zusammengefasst.
--     In der Farbe der Steinart, die in dem Abschnitt am meisten verbaut wurde.
--   - Gespeichert wird nur: wie viele Abschnitte fertig sind, die Steinart jedes Abschnitts
--     und die Ziegel im aktuellen Abschnitt (als "so viele Rohstein, dann so viele Granit").
--     Nicht jeder Ziegel einzeln, sonst würde der Spielstand irgendwann riesig.
--
-- Die Mauer läuft entlang der X-Achse nach Osten. Ziegel liegen der Länge nach in Mauerrichtung.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local BauHelfer = require(script.Parent.BauHelfer)
local Deko = require(script.Parent.Deko)

local S = GameConfig.MauerStrecke
local ZIEGEL_LANG = GameConfig.ZiegelGroesse.Z -- entlang der Mauer
local ZIEGEL_HOCH = GameConfig.ZiegelGroesse.Y
local ZIEGEL_BREIT = GameConfig.ZiegelGroesse.X -- quer zur Mauer
local ZIEGEL_GROESSE = Vector3.new(ZIEGEL_LANG, ZIEGEL_HOCH, ZIEGEL_BREIT) -- gedreht: lang in X-Richtung
local ABSCHNITT_LAENGE = S.LaengeInZiegeln * ZIEGEL_LANG -- Studs
local PRO_ABSCHNITT = S.LaengeInZiegeln * S.HoeheInZiegeln * S.DickeInZiegeln -- Ziegel pro Abschnitt
local MAUER_DICKE = S.DickeInZiegeln * ZIEGEL_BREIT
local MAUER_HOEHE = S.HoeheInZiegeln * ZIEGEL_HOCH

local SLOT_FARBE = Color3.fromRGB(255, 220, 60)
local STEIN_GRAU = Color3.fromRGB(150, 142, 128)

local MauerSlots = {}

-- Feuert, wenn die Mauer neu aufgebaut wurde (Spielstand geladen, Rebirth).
-- Mauer.server.luau hört darauf und sucht dann den nächsten freien Platz.
MauerSlots.Geladen = Instance.new("BindableEvent")

MauerSlots.ProAbschnitt = PRO_ABSCHNITT

----------------------------------------------------------------------
-- Zustand
----------------------------------------------------------------------

local fertig = 0 -- so viele Abschnitte sind ganz fertig
local arten = {} -- [Abschnitt] = Steinart-Id, die dort am meisten verbaut wurde
local aktuelleSlots = {} -- die Plätze des aktuellen Abschnitts, in Bau-Reihenfolge
local naechster = 1 -- Nummer des nächsten freien Platzes in aktuelleSlots
local detailListe = {} -- fertige Abschnitte, die noch einzelne Ziegel haben: { {nummer, ordner}, ... }

local hauptOrdner = BauHelfer.neuerOrdner("MauerStrecke", workspace)
local abschnittOrdner = BauHelfer.neuerOrdner("Abschnitte", hauptOrdner)
local turmOrdner = BauHelfer.neuerOrdner("Tuerme", hauptOrdner)
local landOrdner = BauHelfer.neuerOrdner("Landschaft", hauptOrdner)

----------------------------------------------------------------------
-- Hilfen
----------------------------------------------------------------------

-- Die Steinart mit dieser Id aus GameConfig.Steinarten (oder nil)
function MauerSlots.steinart(id)
	return GameConfig.steinart(id)
end

-- Wo beginnt Abschnitt nummer (X-Wert am westlichen Ende)?
-- Vor jedem Abschnitt, der auf einen Turm folgt, ist Platz für den Turm.
local function abschnittStartX(nummer)
	local tuermeDavor = math.floor((nummer - 1) / S.TurmAlle)
	return S.StartX + (nummer - 1) * ABSCHNITT_LAENGE + tuermeDavor * S.TurmBreite
end

local function abschnittEndeX(nummer)
	return abschnittStartX(nummer) + ABSCHNITT_LAENGE
end

-- Leicht hellere oder dunklere Farbe, damit die Mauer lebendig aussieht
local function zufallsFarbe(farbe)
	local helligkeit = (math.random() - 0.5) * 0.16
	return if helligkeit > 0
		then farbe:Lerp(Color3.new(1, 1, 1), helligkeit)
		else farbe:Lerp(Color3.new(0, 0, 0), -helligkeit)
end

-- Statistik für die Anzeige im Bild (der Client liest diese Werte an ReplicatedStorage)
local function statistikAktualisieren()
	local gesetzt = naechster - 1
	ReplicatedStorage:SetAttribute("MauerAbschnitte", fertig)
	ReplicatedStorage:SetAttribute("MauerGesetzt", gesetzt)
	ReplicatedStorage:SetAttribute("MauerProAbschnitt", PRO_ABSCHNITT)
	ReplicatedStorage:SetAttribute("MauerMeter", math.floor((fertig + gesetzt / PRO_ABSCHNITT) * ABSCHNITT_LAENGE * S.MeterProStud))
	ReplicatedStorage:SetAttribute("MauerEndeX", MauerSlots.bauEnde().X)
end

----------------------------------------------------------------------
-- Landschaft vor der Mauer: Wiese, Straße und Bäume
----------------------------------------------------------------------

local WIESE_STUECK = 200 -- so lang ist ein Stück Wiese (Studs)
local KARTEN_TIEFE = 600 -- wie in MapSetup (Nord-Süd)
local wieseBisX = GameConfig.Zonen.Mauer.Position.X + 100 -- bis hier reicht die Wiese von MapSetup
local strasseBisX = GameConfig.Zonen.Mauer.Position.X - 20 -- bis hier reicht die Straße von MapSetup
local landNummer = 0

local function baum(ort, zufall, eltern)
	local modell = Instance.new("Model")
	modell.Name = "Baum"
	modell.Parent = eltern
	local hoehe = zufall:NextNumber(6, 11)
	local stamm = BauHelfer.neuesTeil("Stamm", Vector3.new(hoehe, 1.4, 1.4), ort + Vector3.new(0, hoehe / 2, 0), Color3.fromRGB(100, 70, 45), Enum.Material.Wood, modell)
	stamm.Shape = Enum.PartType.Cylinder
	stamm.Orientation = Vector3.new(0, 0, 90)
	local groesse = zufall:NextNumber(7, 11)
	local gruen = ({ Color3.fromRGB(60, 120, 50), Color3.fromRGB(80, 140, 60), Color3.fromRGB(45, 100, 45) })[zufall:NextInteger(1, 3)]
	local krone = BauHelfer.neuesTeil("Krone", Vector3.new(groesse, groesse, groesse), ort + Vector3.new(0, hoehe + 1, 0), gruen, Enum.Material.Grass, modell)
	krone.Shape = Enum.PartType.Ball
end

local function landschaftBis(zielX)
	while wieseBisX < zielX do
		landNummer += 1
		local von, bis = wieseBisX, wieseBisX + WIESE_STUECK
		local stueck = BauHelfer.neuerOrdner("Land" .. landNummer, landOrdner)
		BauHelfer.neuesTeil("Wiese", Vector3.new(WIESE_STUECK, 10, KARTEN_TIEFE), Vector3.new((von + bis) / 2, -5, 0), Color3.fromRGB(106, 140, 72), Enum.Material.Grass, stueck)
		-- Ein paar Bäume links und rechts, aber nicht auf Straße oder Mauer
		local zufall = Random.new(1000 + landNummer)
		for _ = 1, 10 do
			local z = if zufall:NextNumber() < 0.5 then zufall:NextNumber(-280, -32) else zufall:NextNumber(16, 280)
			baum(Vector3.new(zufall:NextNumber(von + 4, bis - 4), 0, z), zufall, stueck)
		end
		-- Etwas Abwechslung: Felsen, Kiefern und Bambus wie in der übrigen Landschaft
		for i = 1, 6 do
			local z = if zufall:NextNumber() < 0.5 then zufall:NextNumber(-280, -40) else zufall:NextNumber(24, 280)
			local ort = Vector3.new(zufall:NextNumber(von + 4, bis - 4), 0, z)
			if i <= 3 then
				Deko.felsen(ort, zufall:NextNumber(2, 5), stueck)
			elseif i <= 5 then
				Deko.kiefer(ort, stueck)
			else
				Deko.bambus(ort, stueck)
			end
		end
		wieseBisX = bis
	end
	while strasseBisX < zielX do
		local von, bis = strasseBisX, strasseBisX + WIESE_STUECK
		BauHelfer.strasse(Vector3.new((von + bis) / 2, 0, 0), bis - von, GameConfig.StrassenBreite, true, landOrdner)
		strasseBisX = bis
	end
end

----------------------------------------------------------------------
-- Wachtürme
----------------------------------------------------------------------

-- Ein Wachturm zwischen zwei Abschnitten. vonX = westliche Kante.
local function turmBauen(vonX, name)
	local modell = Instance.new("Model")
	modell.Name = name
	modell.Parent = turmOrdner
	local mitteX = vonX + S.TurmBreite / 2
	local z = S.MitteZ
	local tiefe = MAUER_DICKE + 6
	-- 2 Studs breiter als der Platz, damit die versetzten Ziegel-Enden darin verschwinden
	local breite = S.TurmBreite + 2

	BauHelfer.neuesTeil("Sockel", Vector3.new(breite + 2, 1, tiefe + 2), Vector3.new(mitteX, 0.5, z), Color3.fromRGB(120, 115, 105), Enum.Material.Cobblestone, modell)
	BauHelfer.neuesTeil("Turm", Vector3.new(breite, S.TurmHoehe, tiefe), Vector3.new(mitteX, 1 + S.TurmHoehe / 2, z), STEIN_GRAU, Enum.Material.Brick, modell)
	local obenY = 1 + S.TurmHoehe
	BauHelfer.neuesTeil("Rand", Vector3.new(breite + 1, 1, tiefe + 1), Vector3.new(mitteX, obenY + 0.5, z), Color3.fromRGB(130, 122, 110), Enum.Material.Slate, modell)

	-- Zinnen: kleine Klötze rund um den Rand
	for i = 0, 3 do
		local x = mitteX - breite / 2 + 1 + i * (breite - 2) / 3
		BauHelfer.neuesTeil("Zinne", Vector3.new(1.5, 1.5, 1.5), Vector3.new(x, obenY + 1.75, z - tiefe / 2), STEIN_GRAU, Enum.Material.Brick, modell)
		BauHelfer.neuesTeil("Zinne", Vector3.new(1.5, 1.5, 1.5), Vector3.new(x, obenY + 1.75, z + tiefe / 2), STEIN_GRAU, Enum.Material.Brick, modell)
	end

	-- Kleines rotes Dach mit Laterne, wie bei chinesischen Türmen
	BauHelfer.neuesTeil("Dach", Vector3.new(breite - 3, 0.8, tiefe - 3), Vector3.new(mitteX, obenY + 4.5, z), Color3.fromRGB(170, 40, 35), Enum.Material.SmoothPlastic, modell)
	for _, ecke in { Vector3.new(-1, 0, -1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, 1) } do
		local p = Vector3.new(mitteX + ecke.X * (breite / 2 - 2.5), obenY + 2.5, z + ecke.Z * (tiefe / 2 - 2.5))
		BauHelfer.neuesTeil("Pfosten", Vector3.new(0.6, 3, 0.6), p, Color3.fromRGB(120, 30, 30), Enum.Material.Wood, modell)
	end
	local laterne = BauHelfer.neuesTeil("Laterne", Vector3.new(1, 1.4, 1), Vector3.new(mitteX, obenY + 3.2, z), Color3.fromRGB(255, 120, 50), Enum.Material.Neon, modell)
	laterne.CanCollide = false
	local licht = Instance.new("PointLight")
	licht.Color = Color3.fromRGB(255, 150, 80)
	licht.Range = 16
	licht.Parent = laterne
	return modell
end

-- Nach Abschnitt nummer kommt ein Turm, wenn nummer durch TurmAlle teilbar ist
local function turmNachAbschnitt(nummer)
	if nummer % S.TurmAlle == 0 and not turmOrdner:FindFirstChild("Turm" .. nummer) then
		turmBauen(abschnittEndeX(nummer), "Turm" .. nummer)
	end
end

----------------------------------------------------------------------
-- Abschnitte
----------------------------------------------------------------------

local function fundament(nummer, ordner)
	local von = abschnittStartX(nummer)
	BauHelfer.neuesTeil(
		"Fundament",
		Vector3.new(ABSCHNITT_LAENGE, S.FundamentHoehe, MAUER_DICKE + 4),
		Vector3.new(von + ABSCHNITT_LAENGE / 2, S.FundamentHoehe / 2, S.MitteZ),
		Color3.fromRGB(125, 118, 105),
		Enum.Material.Cobblestone,
		ordner
	)
end

-- Ein fertiger Abschnitt als ein einziger Block (statt 480 einzelner Ziegel)
local function alsBlock(nummer, ordner)
	local art = GameConfig.steinart(arten[nummer] or "Rohstein") or GameConfig.Steinarten[1]
	local von = abschnittStartX(nummer)
	local block = BauHelfer.neuesTeil(
		"Block",
		Vector3.new(ABSCHNITT_LAENGE, MAUER_HOEHE, MAUER_DICKE),
		Vector3.new(von + ABSCHNITT_LAENGE / 2, S.FundamentHoehe + MAUER_HOEHE / 2, S.MitteZ),
		art.Farbe,
		Enum.Material.Brick,
		ordner
	)
	block:SetAttribute("Steinart", art.Id)
end

-- Fertigen Abschnitt mit Block bauen (beim Laden)
local function fertigenAbschnittBauen(nummer)
	local ordner = BauHelfer.neuerOrdner("Abschnitt" .. nummer, abschnittOrdner)
	fundament(nummer, ordner)
	alsBlock(nummer, ordner)
	turmNachAbschnitt(nummer)
end

-- Einen Abschnitt mit einzelnen Ziegeln zum Block machen
local function zusammenfassen(nummer, ordner)
	local ziegelOrdner = ordner:FindFirstChild("Ziegel")
	if ziegelOrdner then
		ziegelOrdner:Destroy()
	end
	alsBlock(nummer, ordner)
end

-- Den neuen aktuellen Abschnitt mit leeren Plätzen bauen.
-- Reihenfolge: Lage 1 (unten) zuerst, in jeder Lage von West nach Ost, quer über die ganze Dicke.
-- Jede zweite Lage ist um einen halben Ziegel versetzt, wie bei einer echten Mauer.
local function neuerAbschnitt(nummer)
	local ordner = BauHelfer.neuerOrdner("Abschnitt" .. nummer, abschnittOrdner)
	fundament(nummer, ordner)
	local ziegelOrdner = BauHelfer.neuerOrdner("Ziegel", ordner)
	local von = abschnittStartX(nummer)

	aktuelleSlots = {}
	naechster = 1
	for lage = 1, S.HoeheInZiegeln do
		local versatz = if lage % 2 == 0 then ZIEGEL_LANG / 2 else 0
		for spalte = 1, S.LaengeInZiegeln do
			for reihe = 1, S.DickeInZiegeln do
				local position = Vector3.new(
					von + versatz + (spalte - 0.5) * ZIEGEL_LANG,
					S.FundamentHoehe + (lage - 0.5) * ZIEGEL_HOCH,
					S.MitteZ + (reihe - (S.DickeInZiegeln + 1) / 2) * ZIEGEL_BREIT
				)
				local slot = BauHelfer.neuesTeil("Slot", ZIEGEL_GROESSE, position, SLOT_FARBE, Enum.Material.Neon, ziegelOrdner)
				slot.Transparency = 0.9
				slot.CanCollide = false -- man kann durchlaufen, solange noch kein Ziegel drin ist
				slot.CastShadow = false
				slot:SetAttribute("Abschnitt", nummer)
				slot:SetAttribute("Lage", lage)
				slot:SetAttribute("Spalte", spalte)
				slot:SetAttribute("Reihe", reihe)
				slot:SetAttribute("Belegt", false)

				local rahmen = Instance.new("SelectionBox")
				rahmen.Adornee = slot
				rahmen.Color3 = SLOT_FARBE
				rahmen.LineThickness = 0.04
				rahmen.Transparency = if lage == 1 then 0 else 0.7
				rahmen.Parent = slot

				CollectionService:AddTag(slot, GameConfig.Tags.MauerSlot)
				table.insert(aktuelleSlots, slot)
			end
		end
	end

	landschaftBis(abschnittEndeX(nummer) + S.LandschaftVoraus)
	return ordner
end

local aktuellerOrdner = nil -- Ordner des aktuellen Abschnitts

----------------------------------------------------------------------
-- Ziegel zeigen
----------------------------------------------------------------------

-- Den leeren Platz in einen echten Ziegel verwandeln.
-- animiert = true: der Ziegel fällt von oben hinein (beim Setzen).
-- animiert = false: er liegt sofort da (beim Laden des Spielstands).
function MauerSlots.ziegelZeigen(slot, art, animiert)
	local rahmen = slot:FindFirstChildWhichIsA("SelectionBox")
	if rahmen then
		rahmen:Destroy()
	end
	slot.Color = zufallsFarbe(art.Farbe)
	slot.Material = Enum.Material.Concrete
	slot.Transparency = 0
	slot.CastShadow = true
	slot.CanCollide = true -- jetzt kann man darauf stehen

	if animiert then
		local endCFrame = slot.CFrame
		slot.CFrame = endCFrame + Vector3.new(0, 3, 0)
		TweenService:Create(slot, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = endCFrame }):Play()
	end
end

-- Die Steinart, die in diesem Abschnitt am meisten verbaut wurde
local function haeufigsteArt()
	local zaehler = {}
	local beste, besteZahl = "Rohstein", 0
	for _, slot in aktuelleSlots do
		local id = slot:GetAttribute("Steinart")
		if id then
			zaehler[id] = (zaehler[id] or 0) + 1
			if zaehler[id] > besteZahl then
				beste, besteZahl = id, zaehler[id]
			end
		end
	end
	return beste
end

-- Der aktuelle Abschnitt ist voll: merken, Turm bauen, ältere zusammenfassen, nächsten anbauen
local function abschnittAbschliessen()
	fertig += 1
	arten[fertig] = haeufigsteArt()
	for _, slot in aktuelleSlots do
		CollectionService:RemoveTag(slot, GameConfig.Tags.MauerSlot)
	end
	table.insert(detailListe, { fertig, aktuellerOrdner })
	while #detailListe > S.DetailAbschnitte do
		local alt = table.remove(detailListe, 1)
		zusammenfassen(alt[1], alt[2])
	end
	turmNachAbschnitt(fertig)
	aktuellerOrdner = neuerAbschnitt(fertig + 1)
end

----------------------------------------------------------------------
-- Was andere Skripte benutzen
----------------------------------------------------------------------

-- Der nächste freie Platz (es gibt immer einen, die Mauer ist nie fertig)
function MauerSlots.naechsterSlot()
	return aktuelleSlots[naechster]
end

-- Alle Plätze des aktuellen Abschnitts (für die Rahmenfarben)
function MauerSlots.aktuelleSlots()
	return aktuelleSlots
end

-- Einen Ziegel auf den nächsten freien Platz legen.
-- Gibt zurück: der Platz, und die Nummer des fertigen Abschnitts, falls dadurch einer fertig wurde.
function MauerSlots.setzen(art, animiert)
	local slot = aktuelleSlots[naechster]
	slot:SetAttribute("Belegt", true)
	slot:SetAttribute("Steinart", art.Id)
	MauerSlots.ziegelZeigen(slot, art, animiert)
	naechster += 1
	local abschnittFertig = nil
	if naechster > #aktuelleSlots then
		abschnittAbschliessen()
		abschnittFertig = fertig
	end
	statistikAktualisieren()
	return slot, abschnittFertig
end

function MauerSlots.fertigeAbschnitte()
	return fertig
end

-- Alle Ziegel der ganzen Mauer
function MauerSlots.gesamtZiegel()
	return fertig * PRO_ABSCHNITT + naechster - 1
end

function MauerSlots.istLeer()
	return MauerSlots.gesamtZiegel() == 0
end

-- Wo gerade gebaut wird (Position des nächsten freien Platzes)
function MauerSlots.bauEnde()
	local slot = aktuelleSlots[naechster]
	return if slot then slot.Position else Vector3.new(S.StartX, 0, S.MitteZ)
end

-- Spielstand: { Format = 2, Abschnitte = 5, Arten = {"Rohstein", ...}, Aktuell = { {"Rohstein", 120}, {"Granit", 8} } }
function MauerSlots.speichern()
	local laeufe = {}
	for i = 1, naechster - 1 do
		local id = aktuelleSlots[i]:GetAttribute("Steinart") or "Rohstein"
		local letzter = laeufe[#laeufe]
		if letzter and letzter[1] == id then
			letzter[2] += 1
		else
			table.insert(laeufe, { id, 1 })
		end
	end
	return {
		Format = 2,
		Abschnitte = fertig,
		Arten = table.clone(arten),
		Aktuell = laeufe,
	}
end

-- Alles abreißen und mit einem leeren ersten Abschnitt neu anfangen (Rebirth, Laden)
local function allesAbreissen()
	abschnittOrdner:ClearAllChildren()
	turmOrdner:ClearAllChildren()
	fertig = 0
	arten = {}
	detailListe = {}
	aktuelleSlots = {}
	naechster = 1
	turmBauen(S.StartX - S.TurmBreite, "StartTurm")
end

function MauerSlots.zuruecksetzen()
	allesAbreissen()
	aktuellerOrdner = neuerAbschnitt(1)
	statistikAktualisieren()
	MauerSlots.Geladen:Fire()
end

-- Spielstand laden. Versteht das neue Format (Format = 2) und das alte
-- ({ {Platznummer, Steinart}, ... } aus der Zeit, als die Mauer eine feste Länge hatte):
-- Alte Ziegel werden der Reihe nach auf die neue Mauer gelegt, es geht also nichts verloren.
function MauerSlots.laden(daten)
	if type(daten) ~= "table" then
		return 0
	end

	if daten.Format == 2 then
		allesAbreissen()
		local anzahl = if type(daten.Abschnitte) == "number" then math.max(0, math.floor(daten.Abschnitte)) else 0
		for nummer = 1, anzahl do
			local id = type(daten.Arten) == "table" and daten.Arten[nummer]
			arten[nummer] = if type(id) == "string" and GameConfig.steinart(id) then id else "Rohstein"
			fertigenAbschnittBauen(nummer)
		end
		fertig = anzahl
		aktuellerOrdner = neuerAbschnitt(fertig + 1)
		for _, lauf in if type(daten.Aktuell) == "table" then daten.Aktuell else {} do
			local art = type(lauf) == "table" and GameConfig.steinart(lauf[1])
			if art and type(lauf[2]) == "number" then
				for _ = 1, lauf[2] do
					MauerSlots.setzen(art, false)
				end
			end
		end
	else
		-- Altes Format: nach Platznummer sortieren und der Reihe nach setzen
		local eintraege = {}
		for _, eintrag in daten do
			if type(eintrag) == "table" and type(eintrag[1]) == "number" and GameConfig.steinart(eintrag[2]) then
				table.insert(eintraege, eintrag)
			end
		end
		if #eintraege == 0 then
			return 0
		end
		table.sort(eintraege, function(a, b)
			return a[1] < b[1]
		end)
		allesAbreissen()
		aktuellerOrdner = neuerAbschnitt(1)
		for _, eintrag in eintraege do
			MauerSlots.setzen(GameConfig.steinart(eintrag[2]), false)
		end
		print("[Mauer] Alter Spielstand umgewandelt: " .. #eintraege .. " Ziegel")
	end

	statistikAktualisieren()
	MauerSlots.Geladen:Fire()
	return MauerSlots.gesamtZiegel()
end

----------------------------------------------------------------------
-- Beim Start: Start-Turm und erster Abschnitt
----------------------------------------------------------------------

landschaftBis(S.StartX + S.LandschaftVoraus)
BauHelfer.neuesSchild("Große Mauer", Vector3.new(S.StartX - S.TurmBreite / 2, S.TurmHoehe + 10, S.MitteZ), hauptOrdner)
MauerSlots.zuruecksetzen()

return MauerSlots
