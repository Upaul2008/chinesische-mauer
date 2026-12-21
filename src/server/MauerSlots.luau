-- MauerSlots: Die (fast) endlosen Mauern. Baut, merkt sich und speichert alle Abschnitte.
--
-- Jeder Spieler hat seine EIGENE Mauer auf der Mauerspur seiner Parzelle (GameConfig.Parzellen,
-- src/server/Parzellen.luau). Die Spuren liegen nebeneinander, jede mit eigener Straße bei
-- Z = GameConfig.parzelleZ(parzelle). Die Landschaft drumherum teilen sich alle.
--
-- Benutzt von:
--   Mauer.server.luau     (Ziegel setzen, Reisen zum Bauende)
--   DataStore.server.luau (Mauer speichern und beim nächsten Besuch wieder aufbauen)
--   Rebirth.server.luau   (Länge prüfen, Mauer zurücksetzen)
--   Meilensteine.luau     (Feiern, wenn ein Abschnitt fertig ist)
--
-- Alle Funktionen bekommen den Spieler als erstes Argument, z. B. MauerSlots.fertigeAbschnitte(spieler).
-- Am Spieler stehen zum Anzeigen die Attribute MauerAbschnitte, MauerGesetzt (im aktuellen
-- Abschnitt), MauerProAbschnitt, MauerZiegel (alle Ziegel der Mauer), MauerMeter, MauerEndeX, MauerSpurZ.
--
-- So funktioniert eine Mauer:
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
--   - Verlässt der Spieler das Spiel, wird seine Mauer gespeichert und abgerissen. Die Spur ist
--     dann frei für den nächsten Spieler. Kommt er wieder, wird sie aus dem Spielstand aufgebaut.
--
-- Die Mauer läuft entlang der X-Achse nach Osten. Ziegel liegen der Länge nach in Mauerrichtung.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local BauHelfer = require(script.Parent.BauHelfer)
local Landschaften = require(script.Parent.Landschaften)
local Parzellen = require(script.Parent.Parzellen)

local S = GameConfig.MauerStrecke
local ZIEGEL_LANG = GameConfig.ZiegelGroesse.Z -- entlang der Mauer
local ZIEGEL_HOCH = GameConfig.ZiegelGroesse.Y
local ZIEGEL_BREIT = GameConfig.ZiegelGroesse.X -- quer zur Mauer
local ZIEGEL_GROESSE = Vector3.new(ZIEGEL_LANG, ZIEGEL_HOCH, ZIEGEL_BREIT) -- gedreht: lang in X-Richtung
local ABSCHNITT_LAENGE = S.LaengeInZiegeln * ZIEGEL_LANG -- Studs
local PRO_ABSCHNITT = S.LaengeInZiegeln * S.HoeheInZiegeln * S.DickeInZiegeln -- Ziegel pro Abschnitt
local MAUER_DICKE = S.DickeInZiegeln * ZIEGEL_BREIT
local MAUER_HOEHE = S.HoeheInZiegeln * ZIEGEL_HOCH

local SLOT_FARBE = Color3.fromRGB(255, 226, 150)
local STEIN_GRAU = Color3.fromRGB(150, 142, 128)

local MauerSlots = {}

-- Feuert mit (spieler), wenn seine Mauer neu aufgebaut wurde (Spielstand geladen, Rebirth, neu angelegt).
-- Mauer.server.luau hört darauf und sucht dann den nächsten freien Platz.
MauerSlots.Geladen = Instance.new("BindableEvent")

-- Feuert mit (spieler, nummer), wenn ein Spieler einen Abschnitt fertig gebaut hat
-- (Mauer.server.luau feuert es). Meilensteine.luau feiert dann, falls dort einer steht.
MauerSlots.AbschnittFertig = Instance.new("BindableEvent")

-- Feuert mit (spieler, mauer), wenn ein Spieler seine Mauer bekommt (beim Betreten)
MauerSlots.Angelegt = Instance.new("BindableEvent")
-- Feuert mit (spieler, parzelle), nachdem die Mauer eines Spielers abgerissen wurde (Spieler ist weg)
MauerSlots.Entfernt = Instance.new("BindableEvent")

MauerSlots.ProAbschnitt = PRO_ABSCHNITT

local hauptOrdner = BauHelfer.neuerOrdner("MauerStrecke", workspace)
local mauernOrdner = BauHelfer.neuerOrdner("Mauern", hauptOrdner) -- eine Mauer pro Spieler
local startOrdner = BauHelfer.neuerOrdner("StartTuerme", hauptOrdner)
local landOrdner = BauHelfer.neuerOrdner("Landschaft", hauptOrdner)

local mauern = {} -- [spieler] = Mauer-Objekt

----------------------------------------------------------------------
-- Hilfen
----------------------------------------------------------------------

-- Die Steinart mit dieser Id aus GameConfig.Steinarten (oder nil)
function MauerSlots.steinart(id)
	return GameConfig.steinart(id)
end

-- Wo beginnt Abschnitt nummer (X-Wert am westlichen Ende)? Gleich für alle Spuren.
-- Vor jedem Abschnitt, der auf einen Turm folgt, ist Platz für den Turm.
local function abschnittStartX(nummer)
	local tuermeDavor = math.floor((nummer - 1) / S.TurmAlle)
	return S.StartX + (nummer - 1) * ABSCHNITT_LAENGE + tuermeDavor * S.TurmBreite
end

local function abschnittEndeX(nummer)
	return abschnittStartX(nummer) + ABSCHNITT_LAENGE
end

MauerSlots.abschnittStartX = abschnittStartX
MauerSlots.abschnittEndeX = abschnittEndeX

-- Straße der Mauerspur einer Parzelle (Z-Wert). Die Mauer steht nördlich davon (S.MitteZ).
function MauerSlots.spurZ(parzelle)
	return GameConfig.parzelleZ(parzelle)
end

-- Leicht hellere oder dunklere Farbe, damit die Mauer lebendig aussieht
local function zufallsFarbe(farbe)
	local helligkeit = (math.random() - 0.5) * 0.16
	return if helligkeit > 0
		then farbe:Lerp(Color3.new(1, 1, 1), helligkeit)
		else farbe:Lerp(Color3.new(0, 0, 0), -helligkeit)
end

----------------------------------------------------------------------
-- Landschaft vor den Mauern: Wiese, Straßen und Bäume (für alle Spuren gemeinsam)
----------------------------------------------------------------------

local WIESE_STUECK = 200 -- so lang ist ein Stück Landschaft (Studs)
local wieseBisX = GameConfig.Zonen.Mauer.Position.X + 100 -- bis hier reicht die Wiese von MapSetup
local strasseBisX = GameConfig.Parzellen.SammelStrasseOstX -- hier beginnen die Straßen der Spuren
local landNummer = 0

-- Feuert mit (von, bis), wenn ein neues Stück Landschaft gebaut wurde.
-- Meilensteine.luau baut dann Tore, Dörfer usw., die in diesem Stück stehen.
MauerSlots.LandschaftGebaut = Instance.new("BindableEvent")

-- Bis zu welcher X-Stelle die Landschaft schon gebaut ist
function MauerSlots.landschaftBisX()
	return wieseBisX
end

local function landschaftBis(zielX)
	while wieseBisX < zielX do
		landNummer += 1
		local von, bis = wieseBisX, wieseBisX + WIESE_STUECK
		local stueck = BauHelfer.neuerOrdner("Land" .. landNummer, landOrdner)
		-- Boden und Pflanzen je nach Landschaft (Wiese, Steppe, Berge ...), siehe Landschaften.luau
		Landschaften.stueck(von, bis, stueck, landNummer)
		wieseBisX = bis
		MauerSlots.LandschaftGebaut:Fire(von, bis)
	end
	while strasseBisX < zielX do
		local von, bis = strasseBisX, strasseBisX + WIESE_STUECK
		for parzelle = 1, GameConfig.Parzellen.Anzahl do
			BauHelfer.strasse(Vector3.new((von + bis) / 2, 0, MauerSlots.spurZ(parzelle)), bis - von, GameConfig.StrassenBreite, true, landOrdner)
		end
		strasseBisX = bis
	end
end

----------------------------------------------------------------------
-- Wachtürme
----------------------------------------------------------------------

-- Ein Wachturm zwischen zwei Abschnitten. vonX = westliche Kante, z = Mittellinie der Mauer.
local function turmBauen(vonX, z, name, eltern)
	local modell = Instance.new("Model")
	modell.Name = name
	modell.Parent = eltern
	local mitteX = vonX + S.TurmBreite / 2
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

----------------------------------------------------------------------
-- Eine Mauer (eine pro Spieler)
----------------------------------------------------------------------

local Mauer = {}
Mauer.__index = Mauer

local function mauerNeu(spieler, parzelle)
	local self = setmetatable({}, Mauer)
	self.Spieler = spieler
	self.Parzelle = parzelle
	self.SpurZ = MauerSlots.spurZ(parzelle)
	self.MitteZ = self.SpurZ + S.MitteZ -- Mittellinie dieser Mauer
	self.fertig = 0 -- so viele Abschnitte sind ganz fertig
	self.arten = {} -- [Abschnitt] = Steinart-Id, die dort am meisten verbaut wurde
	self.slots = {} -- die Plätze des aktuellen Abschnitts, in Bau-Reihenfolge
	self.naechster = 1 -- Nummer des nächsten freien Platzes in self.slots
	self.detailListe = {} -- fertige Abschnitte, die noch einzelne Ziegel haben: { {nummer, ordner}, ... }
	self.aktuellerOrdner = nil
	self.Ordner = BauHelfer.neuerOrdner("Mauer_" .. parzelle, mauernOrdner)
	self.Ordner:SetAttribute("Parzelle", parzelle)
	self.Ordner:SetAttribute("Besitzer", spieler.UserId)
	self.abschnittOrdner = BauHelfer.neuerOrdner("Abschnitte", self.Ordner)
	self.turmOrdner = BauHelfer.neuerOrdner("Tuerme", self.Ordner)
	return self
end

-- Statistik für die Anzeige im Bild (der Client liest diese Werte am eigenen Spieler)
function Mauer:statistik()
	local spieler = self.Spieler
	local gesetzt = self.naechster - 1
	spieler:SetAttribute("MauerAbschnitte", self.fertig)
	spieler:SetAttribute("MauerGesetzt", gesetzt)
	spieler:SetAttribute("MauerProAbschnitt", PRO_ABSCHNITT)
	spieler:SetAttribute("MauerZiegel", self.fertig * PRO_ABSCHNITT + gesetzt)
	spieler:SetAttribute("MauerMeter", math.floor((self.fertig + gesetzt / PRO_ABSCHNITT) * ABSCHNITT_LAENGE * S.MeterProStud))
	spieler:SetAttribute("MauerEndeX", self:bauEnde().X)
	spieler:SetAttribute("MauerSpurZ", self.SpurZ)
end

-- Nach Abschnitt nummer kommt ein Turm, wenn nummer durch TurmAlle teilbar ist
function Mauer:turmNach(nummer)
	if nummer % S.TurmAlle == 0 and not self.turmOrdner:FindFirstChild("Turm" .. nummer) then
		turmBauen(abschnittEndeX(nummer), self.MitteZ, "Turm" .. nummer, self.turmOrdner)
	end
end

function Mauer:fundament(nummer, ordner)
	local von = abschnittStartX(nummer)
	BauHelfer.neuesTeil(
		"Fundament",
		Vector3.new(ABSCHNITT_LAENGE, S.FundamentHoehe, MAUER_DICKE + 4),
		Vector3.new(von + ABSCHNITT_LAENGE / 2, S.FundamentHoehe / 2, self.MitteZ),
		Color3.fromRGB(125, 118, 105),
		Enum.Material.Cobblestone,
		ordner
	)
end

-- Ein fertiger Abschnitt als ein einziger Block (statt 480 einzelner Ziegel)
function Mauer:alsBlock(nummer, ordner)
	local art = GameConfig.steinart(self.arten[nummer] or "Rohstein") or GameConfig.Steinarten[1]
	local von = abschnittStartX(nummer)
	local block = BauHelfer.neuesTeil(
		"Block",
		Vector3.new(ABSCHNITT_LAENGE, MAUER_HOEHE, MAUER_DICKE),
		Vector3.new(von + ABSCHNITT_LAENGE / 2, S.FundamentHoehe + MAUER_HOEHE / 2, self.MitteZ),
		art.Farbe,
		Enum.Material.Brick,
		ordner
	)
	block:SetAttribute("Steinart", art.Id)
end

-- Fertigen Abschnitt mit Block bauen (beim Laden)
function Mauer:fertigenBauen(nummer)
	local ordner = BauHelfer.neuerOrdner("Abschnitt" .. nummer, self.abschnittOrdner)
	self:fundament(nummer, ordner)
	self:alsBlock(nummer, ordner)
	self:turmNach(nummer)
end

-- Einen Abschnitt mit einzelnen Ziegeln zum Block machen
function Mauer:zusammenfassen(nummer, ordner)
	local ziegelOrdner = ordner:FindFirstChild("Ziegel")
	if ziegelOrdner then
		ziegelOrdner:Destroy()
	end
	self:alsBlock(nummer, ordner)
end

-- Den neuen aktuellen Abschnitt mit leeren Plätzen bauen.
-- Reihenfolge: Lage 1 (unten) zuerst, in jeder Lage von West nach Ost, quer über die ganze Dicke.
-- Jede zweite Lage ist um einen halben Ziegel versetzt, wie bei einer echten Mauer.
function Mauer:neuerAbschnitt(nummer)
	local ordner = BauHelfer.neuerOrdner("Abschnitt" .. nummer, self.abschnittOrdner)
	self:fundament(nummer, ordner)
	local ziegelOrdner = BauHelfer.neuerOrdner("Ziegel", ordner)
	local von = abschnittStartX(nummer)

	self.slots = {}
	self.naechster = 1
	for lage = 1, S.HoeheInZiegeln do
		local versatz = if lage % 2 == 0 then ZIEGEL_LANG / 2 else 0
		for spalte = 1, S.LaengeInZiegeln do
			for reihe = 1, S.DickeInZiegeln do
				local position = Vector3.new(
					von + versatz + (spalte - 0.5) * ZIEGEL_LANG,
					S.FundamentHoehe + (lage - 0.5) * ZIEGEL_HOCH,
					self.MitteZ + (reihe - (S.DickeInZiegeln + 1) / 2) * ZIEGEL_BREIT
				)
				local slot = BauHelfer.neuesTeil("Slot", ZIEGEL_GROESSE, position, SLOT_FARBE, Enum.Material.SmoothPlastic, ziegelOrdner)
				slot.Transparency = 1 -- unsichtbar, nur der Rahmen der aktuellen Lage ist zu sehen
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
				rahmen.LineThickness = 0.03
				rahmen.Transparency = 0.45
				rahmen.Visible = lage == 1
				rahmen.Parent = slot

				CollectionService:AddTag(slot, GameConfig.Tags.MauerSlot)
				table.insert(self.slots, slot)
			end
		end
	end

	landschaftBis(abschnittEndeX(nummer) + S.LandschaftVoraus)
	self.aktuellerOrdner = ordner
	return ordner
end

-- Die Steinart, die in diesem Abschnitt am meisten verbaut wurde
function Mauer:haeufigsteArt()
	local zaehler = {}
	local beste, besteZahl = "Rohstein", 0
	for _, slot in self.slots do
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
function Mauer:abschliessen()
	self.fertig += 1
	self.arten[self.fertig] = self:haeufigsteArt()
	for _, slot in self.slots do
		CollectionService:RemoveTag(slot, GameConfig.Tags.MauerSlot)
	end
	table.insert(self.detailListe, { self.fertig, self.aktuellerOrdner })
	while #self.detailListe > S.DetailAbschnitte do
		local alt = table.remove(self.detailListe, 1)
		self:zusammenfassen(alt[1], alt[2])
	end
	self:turmNach(self.fertig)
	self:neuerAbschnitt(self.fertig + 1)
end

-- Wo gerade gebaut wird (Position des nächsten freien Platzes)
function Mauer:bauEnde()
	local slot = self.slots[self.naechster]
	return if slot then slot.Position else Vector3.new(S.StartX, 0, self.MitteZ)
end

function Mauer:setzen(art, animiert)
	local slot = self.slots[self.naechster]
	slot:SetAttribute("Belegt", true)
	slot:SetAttribute("Steinart", art.Id)
	MauerSlots.ziegelZeigen(slot, art, animiert)
	self.naechster += 1
	local abschnittFertig = nil
	if self.naechster > #self.slots then
		self:abschliessen()
		abschnittFertig = self.fertig
	end
	return slot, abschnittFertig
end

-- Alles abreißen (Rebirth, Laden)
function Mauer:abreissen()
	self.abschnittOrdner:ClearAllChildren()
	self.turmOrdner:ClearAllChildren()
	self.fertig = 0
	self.arten = {}
	self.detailListe = {}
	self.slots = {}
	self.naechster = 1
end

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

----------------------------------------------------------------------
-- Was andere Skripte benutzen (immer mit dem Spieler)
----------------------------------------------------------------------

-- Die Mauer des Spielers (wird beim ersten Mal auf seiner Parzelle angelegt). nil, wenn er keine hat.
function MauerSlots.von(spieler)
	local mauer = mauern[spieler]
	if mauer then
		return mauer
	end
	if not spieler or not spieler.Parent then
		return nil
	end
	local parzelle = Parzellen.von(spieler)
	if not parzelle then
		return nil
	end
	if mauern[spieler] then
		return mauern[spieler] -- beim Zuteilen der Parzelle gerade schon angelegt
	end
	mauer = mauerNeu(spieler, parzelle)
	mauern[spieler] = mauer
	mauer:neuerAbschnitt(1)
	mauer:statistik()
	MauerSlots.Angelegt:Fire(spieler, mauer)
	MauerSlots.Geladen:Fire(spieler)
	return mauer
end

-- Alle Mauern: { [spieler] = mauer }
function MauerSlots.alle()
	return mauern
end

-- Der nächste freie Platz (es gibt immer einen, die Mauer ist nie fertig)
function MauerSlots.naechsterSlot(spieler)
	local mauer = MauerSlots.von(spieler)
	return mauer and mauer.slots[mauer.naechster]
end

-- Alle Plätze des aktuellen Abschnitts (für die Rahmenfarben)
function MauerSlots.aktuelleSlots(spieler)
	local mauer = MauerSlots.von(spieler)
	return if mauer then mauer.slots else {}
end

-- Einen Ziegel auf den nächsten freien Platz legen.
-- Gibt zurück: der Platz, und die Nummer des fertigen Abschnitts, falls dadurch einer fertig wurde.
function MauerSlots.setzen(spieler, art, animiert)
	local mauer = MauerSlots.von(spieler)
	if not mauer then
		return nil, nil
	end
	local slot, abschnittFertig = mauer:setzen(art, animiert)
	mauer:statistik()
	return slot, abschnittFertig
end

function MauerSlots.fertigeAbschnitte(spieler)
	local mauer = MauerSlots.von(spieler)
	return if mauer then mauer.fertig else 0
end

-- Alle Ziegel der ganzen Mauer
function MauerSlots.gesamtZiegel(spieler)
	local mauer = MauerSlots.von(spieler)
	return if mauer then mauer.fertig * PRO_ABSCHNITT + mauer.naechster - 1 else 0
end

function MauerSlots.istLeer(spieler)
	return MauerSlots.gesamtZiegel(spieler) == 0
end

-- Wo gerade gebaut wird (Position des nächsten freien Platzes)
function MauerSlots.bauEnde(spieler)
	local mauer = MauerSlots.von(spieler)
	return if mauer then mauer:bauEnde() else Vector3.new(S.StartX, 0, S.MitteZ)
end

-- Spielstand: { Format = 2, Abschnitte = 5, Arten = {"Rohstein", ...}, Aktuell = { {"Rohstein", 120}, {"Granit", 8} } }
function MauerSlots.speichern(spieler)
	local mauer = mauern[spieler]
	if not mauer then
		return { Format = 2, Abschnitte = 0, Arten = {}, Aktuell = {} }
	end
	local laeufe = {}
	for i = 1, mauer.naechster - 1 do
		local id = mauer.slots[i]:GetAttribute("Steinart") or "Rohstein"
		local letzter = laeufe[#laeufe]
		if letzter and letzter[1] == id then
			letzter[2] += 1
		else
			table.insert(laeufe, { id, 1 })
		end
	end
	return {
		Format = 2,
		Abschnitte = mauer.fertig,
		Arten = table.clone(mauer.arten),
		Aktuell = laeufe,
	}
end

-- Mauer abreißen und mit einem leeren ersten Abschnitt neu anfangen (Rebirth)
function MauerSlots.zuruecksetzen(spieler)
	local mauer = MauerSlots.von(spieler)
	if not mauer then
		return
	end
	mauer:abreissen()
	mauer:neuerAbschnitt(1)
	mauer:statistik()
	MauerSlots.Geladen:Fire(spieler)
end

-- Spielstand laden. Versteht das neue Format (Format = 2) und das alte
-- ({ {Platznummer, Steinart}, ... } aus der Zeit, als die Mauer eine feste Länge hatte):
-- Alte Ziegel werden der Reihe nach auf die neue Mauer gelegt, es geht also nichts verloren.
-- Gibt die Zahl der Ziegel zurück.
function MauerSlots.laden(spieler, daten)
	local mauer = MauerSlots.von(spieler)
	if not mauer or type(daten) ~= "table" then
		return 0
	end

	if daten.Format == 2 then
		mauer:abreissen()
		local anzahl = if type(daten.Abschnitte) == "number" then math.max(0, math.floor(daten.Abschnitte)) else 0
		for nummer = 1, anzahl do
			local id = type(daten.Arten) == "table" and daten.Arten[nummer]
			mauer.arten[nummer] = if type(id) == "string" and GameConfig.steinart(id) then id else "Rohstein"
			mauer:fertigenBauen(nummer)
		end
		mauer.fertig = anzahl
		mauer:neuerAbschnitt(anzahl + 1)
		for _, lauf in if type(daten.Aktuell) == "table" then daten.Aktuell else {} do
			local art = type(lauf) == "table" and GameConfig.steinart(lauf[1])
			if art and type(lauf[2]) == "number" then
				for _ = 1, lauf[2] do
					mauer:setzen(art, false)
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
		mauer:abreissen()
		mauer:neuerAbschnitt(1)
		for _, eintrag in eintraege do
			mauer:setzen(GameConfig.steinart(eintrag[2]), false)
		end
		print("[Mauer] Alter Spielstand umgewandelt: " .. #eintraege .. " Ziegel")
	end

	mauer:statistik()
	MauerSlots.Geladen:Fire(spieler)
	return MauerSlots.gesamtZiegel(spieler)
end

----------------------------------------------------------------------
-- Beim Start: Start-Türme an allen Spuren, Mauern für die Spieler
----------------------------------------------------------------------

landschaftBis(S.StartX + S.LandschaftVoraus)
for parzelle = 1, GameConfig.Parzellen.Anzahl do
	local z = MauerSlots.spurZ(parzelle) + S.MitteZ
	turmBauen(S.StartX - S.TurmBreite, z, "StartTurm_" .. parzelle, startOrdner)
	BauHelfer.neuesSchild("Große Mauer", Vector3.new(S.StartX - S.TurmBreite / 2, S.TurmHoehe + 10, z), startOrdner)
end

-- Jeder Spieler bekommt seine Mauer, sobald er eine Parzelle hat
Parzellen.Zugewiesen.Event:Connect(function(spieler)
	MauerSlots.von(spieler)
end)
for _, spieler in Players:GetPlayers() do
	task.spawn(MauerSlots.von, spieler)
end

-- Spieler weg (der DataStore hat die Mauer schon eingesammelt): abreißen, Spur ist wieder frei
Parzellen.Freigegeben.Event:Connect(function(parzelle, spieler)
	local mauer = mauern[spieler]
	if mauer then
		mauern[spieler] = nil
		mauer.Ordner:Destroy()
		MauerSlots.Entfernt:Fire(spieler, parzelle)
	end
end)

return MauerSlots
