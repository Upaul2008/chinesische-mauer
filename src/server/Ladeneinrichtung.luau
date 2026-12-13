-- Ladeneinrichtung: macht die Läden begehbar und stellt die Sachen zum Anschauen hinein.
-- Wird von Stadt.luau (und KasinoBau.luau) benutzt.
--
--   Ladeneinrichtung.huelle(...)      Erdgeschoss als hohler Raum: Wände, Tür zum Durchgehen,
--                                     große Schaufenster, Boden, Decke mit Lampen
--   Ladeneinrichtung.einrichten(...)  Theke mit Verkäufer hinten, Ausstellungsstücke auf Sockeln
--   Ladeneinrichtung.figur(...)       eine einfache Figur aus Klötzen (Verkäufer, Croupier)
--
-- Wie bei den Häusern in Stadt.luau wird alles im "lokalen" Koordinatensystem des Ladens gebaut:
--   x = quer (links/rechts), y = hoch, z = von der Vorderseite (0, an der Straße) nach hinten (tiefe).
--
-- Jeder Sockel ist wie die Theke ein Teil mit dem Tag "Laden" und dem Attribut LadenId.
-- Darum geht auch an jedem Ausstellungsstück mit E das Ladenfenster auf
-- (die Knöpfe dafür bauen Laeden.server.luau und Fahrzeuge.server.luau).
-- Die Sachen auf den Sockeln drehen sich langsam (src/client/Auslage.client.luau).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local WerkzeugModelle = require(script.Parent.WerkzeugModelle)
local FundModelle = require(script.Parent.FundModelle)
local FahrzeugModelle = require(script.Parent.FahrzeugModelle)

local Ladeneinrichtung = {}

local HOLZ = Color3.fromRGB(110, 75, 45)
local HOLZ_DUNKEL = Color3.fromRGB(60, 40, 25)
local GOLD = Color3.fromRGB(230, 185, 60)
local GLAS = Color3.fromRGB(170, 210, 235)
local WAND_INNEN = Color3.fromRGB(240, 232, 215)
local DECKE = Color3.fromRGB(245, 242, 235)

local WAND = 1 -- Wanddicke
local TUER_BREITE = 6
local SOCKEL = Vector3.new(2.6, 3, 2.6)

----------------------------------------------------------------------
-- Bau-Helfer
----------------------------------------------------------------------

-- Ein festes Teil an einer Stelle relativ zum Laden
local function teil(name, groesse, basis, lokal, farbe, material, eltern, form)
	local t = Instance.new("Part")
	t.Name = name
	t.Size = groesse
	t.CFrame = basis * lokal
	t.Color = farbe
	t.Material = material or Enum.Material.SmoothPlastic
	if form then
		t.Shape = form
	end
	t.Anchored = true
	t.TopSurface = Enum.SurfaceType.Smooth
	t.BottomSurface = Enum.SurfaceType.Smooth
	t.Parent = eltern
	return t
end
Ladeneinrichtung.teil = teil

-- Ein Teil nur zum Anschauen: man läuft hindurch, die Maus trifft es nicht
local function zier(name, groesse, cframe, farbe, material, eltern, form)
	local t = teil(name, groesse, CFrame.new(), cframe, farbe, material, eltern, form)
	t.CanCollide = false
	t.CanQuery = false
	t.CanTouch = false
	t.CastShadow = false
	return t
end

-- Alle Teile eines Modells festmachen und "nur zum Anschauen" machen
local function nurAnschauen(modell)
	for _, kind in modell:GetDescendants() do
		if kind:IsA("BasePart") then
			kind.Anchored = true
			kind.CanCollide = false
			kind.CanQuery = false
			kind.CanTouch = false
			kind.Massless = true
		elseif kind:IsA("ClickDetector") or kind:IsA("Constraint") or kind:IsA("Attachment") then
			kind:Destroy()
		elseif kind:IsA("Seat") or kind:IsA("VehicleSeat") then
			kind.Disabled = true
		end
	end
end

-- Stellt ein Modell (gebaut um den Nullpunkt) auf einen Platz.
-- groesse = so groß (längste Seite in Studs) wird es höchstens; nil = Größe bleibt.
-- Der Drehpunkt landet unten in der Mitte, damit es sich auf dem Sockel um sich selbst dreht.
local function aufstellen(modell, ziel, groesse)
	modell.PrimaryPart = nil
	modell.WorldPivot = CFrame.new()
	if groesse then
		local _, masse = modell:GetBoundingBox()
		local laengste = math.max(masse.X, masse.Y, masse.Z)
		if laengste > 0 then
			modell:ScaleTo(math.clamp(groesse / laengste, 0.3, 2.5))
		end
	end
	local mitte, masse = modell:GetBoundingBox()
	modell.WorldPivot = CFrame.new(mitte.X, mitte.Y - masse.Y / 2, mitte.Z)
	modell:PivotTo(ziel)
	return masse
end

----------------------------------------------------------------------
-- Der hohle Laden (Erdgeschoss)
----------------------------------------------------------------------

-- Baut Wände, Tür, Schaufenster, Boden und Decke. hoehe = Höhe des Raums.
-- Gibt die Raumhöhe zurück.
function Ladeneinrichtung.huelle(modell, basis, breite, tiefe, hoehe, farbe, glasFarbe)
	glasFarbe = glasFarbe or GLAS
	local tuerHoehe = math.min(8, hoehe - 1.5)
	local halb = breite / 2

	-- Rückwand und Seitenwände
	teil("Rueckwand", Vector3.new(breite, hoehe, WAND), basis, CFrame.new(0, hoehe / 2, tiefe - WAND / 2), farbe, Enum.Material.Concrete, modell)
	for _, seite in { -1, 1 } do
		teil("Seitenwand", Vector3.new(WAND, hoehe, tiefe), basis, CFrame.new(seite * (halb - WAND / 2), hoehe / 2, tiefe / 2), farbe, Enum.Material.Concrete, modell)
	end
	-- Innen etwas hellere Wände (dünne Verkleidung), damit der Raum freundlich aussieht
	teil("Innenwand", Vector3.new(breite - 2 * WAND, hoehe - 0.4, 0.1), basis, CFrame.new(0, hoehe / 2, tiefe - WAND - 0.05), WAND_INNEN, Enum.Material.SmoothPlastic, modell).CanCollide = false
	for _, seite in { -1, 1 } do
		teil("Innenwand", Vector3.new(0.1, hoehe - 0.4, tiefe - 2 * WAND), basis, CFrame.new(seite * (halb - WAND - 0.05), hoehe / 2, tiefe / 2), WAND_INNEN, Enum.Material.SmoothPlastic, modell).CanCollide = false
	end

	-- Vorderseite: Sturz über Tür und Fenstern, Sockel unter den Fenstern, Pfeiler und Glas
	teil("Sturz", Vector3.new(breite, hoehe - tuerHoehe, WAND), basis, CFrame.new(0, (hoehe + tuerHoehe) / 2, WAND / 2), farbe, Enum.Material.Concrete, modell)
	local fensterBreite = halb - TUER_BREITE / 2 - 2
	for _, seite in { -1, 1 } do
		local fensterMitte = seite * (TUER_BREITE / 2 + 1 + fensterBreite / 2)
		teil("Fenstersockel", Vector3.new(fensterBreite, 1.5, WAND), basis, CFrame.new(fensterMitte, 0.75, WAND / 2), farbe, Enum.Material.Concrete, modell)
		-- Türrahmen aus dunklem Holz und Eckpfeiler
		teil("Tuerrahmen", Vector3.new(1, tuerHoehe, WAND + 0.2), basis, CFrame.new(seite * (TUER_BREITE / 2 + 0.5), tuerHoehe / 2, WAND / 2), HOLZ_DUNKEL, Enum.Material.Wood, modell)
		teil("Eckpfeiler", Vector3.new(1, tuerHoehe, WAND), basis, CFrame.new(seite * (halb - 0.5), tuerHoehe / 2, WAND / 2), farbe, Enum.Material.Concrete, modell)
		local glas = teil("Schaufenster", Vector3.new(fensterBreite, tuerHoehe - 1.5, 0.3), basis, CFrame.new(fensterMitte, 0.75 + tuerHoehe / 2, WAND / 2), glasFarbe, Enum.Material.Glass, modell)
		glas.Transparency = 0.6
		glas.Reflectance = 0.1
		glas.CastShadow = false
	end
	teil("Tuerrahmen", Vector3.new(TUER_BREITE + 2, 0.6, WAND + 0.2), basis, CFrame.new(0, tuerHoehe - 0.3, WAND / 2), HOLZ_DUNKEL, Enum.Material.Wood, modell)
	-- Fußmatte vor der Tür
	teil("Fussmatte", Vector3.new(4, 0.1, 2), basis, CFrame.new(0, 0.05, -1.2), Color3.fromRGB(120, 60, 40), Enum.Material.Fabric, modell).CanCollide = false

	-- Boden und Decke
	teil("Boden", Vector3.new(breite - 2 * WAND, 0.2, tiefe - WAND), basis, CFrame.new(0, 0.1, tiefe / 2), Color3.fromRGB(170, 125, 80), Enum.Material.WoodPlanks, modell)
	teil("Decke", Vector3.new(breite - 2 * WAND, 0.2, tiefe - WAND), basis, CFrame.new(0, hoehe - 0.45, tiefe / 2), DECKE, Enum.Material.SmoothPlastic, modell)

	-- Lampen an der Decke
	local reihen = math.max(1, math.floor(breite / 12))
	for i = 1, reihen do
		for _, anteil in { 0.3, 0.7 } do
			local x = (i - (reihen + 1) / 2) * (breite - 4) / reihen
			local lampe = teil("Lampe", Vector3.new(2.5, 0.3, 2.5), basis, CFrame.new(x, hoehe - 0.7, tiefe * anteil), Color3.fromRGB(255, 240, 200), Enum.Material.Neon, modell)
			lampe.CanCollide = false
			local licht = Instance.new("PointLight")
			licht.Range = 18
			licht.Brightness = 1.2
			licht.Shadows = false
			licht.Parent = lampe
		end
	end
	return hoehe
end

----------------------------------------------------------------------
-- Figur (Verkäufer)
----------------------------------------------------------------------

-- Eine Figur aus Klötzen, die zur Straße schaut. cf = Stelle der Füße.
function Ladeneinrichtung.figur(cf, hemdFarbe, eltern, hutFarbe)
	local m = Instance.new("Model")
	m.Name = "Verkaeufer"
	local haut = Color3.fromRGB(235, 195, 160)
	local hose = Color3.fromRGB(50, 55, 70)
	for _, seite in { -0.5, 0.5 } do
		teil("Bein", Vector3.new(1, 2, 1), cf, CFrame.new(seite, 1, 0), hose, Enum.Material.SmoothPlastic, m)
		teil("Arm", Vector3.new(1, 2, 1), cf, CFrame.new(seite * 3, 3, 0), hemdFarbe, Enum.Material.SmoothPlastic, m)
	end
	teil("Koerper", Vector3.new(2, 2, 1), cf, CFrame.new(0, 3, 0), hemdFarbe, Enum.Material.SmoothPlastic, m)
	teil("Schuerze", Vector3.new(1.6, 1.8, 0.1), cf, CFrame.new(0, 2.6, -0.55), Color3.fromRGB(245, 240, 230), Enum.Material.Fabric, m)
	local kopf = teil("Kopf", Vector3.new(1.2, 1.2, 1.2), cf, CFrame.new(0, 4.6, 0), haut, Enum.Material.SmoothPlastic, m)
	local gesicht = Instance.new("Decal")
	gesicht.Texture = "rbxasset://textures/face.png"
	gesicht.Face = Enum.NormalId.Front
	gesicht.Parent = kopf
	if hutFarbe then
		teil("Hut", Vector3.new(1.4, 0.4, 1.4), cf, CFrame.new(0, 5.4, 0), hutFarbe, Enum.Material.Fabric, m)
	end
	for _, t in m:GetChildren() do
		t.CanCollide = false
	end
	m.Parent = eltern
	return m
end

----------------------------------------------------------------------
-- Ausstellungsstücke: kleine Modelle für Upgrades, Fähigkeiten, Dynamit, Faust
-- (Werkzeuge, Fahrzeuge und Funde haben schon eigene Modelle)
----------------------------------------------------------------------

local Kleinmodelle = {}

function Kleinmodelle.Faust(m)
	local haut = Color3.fromRGB(230, 180, 140)
	zier("Hand", Vector3.new(1.2, 1, 0.9), CFrame.new(0, 0.5, 0), haut, Enum.Material.SmoothPlastic, m)
	for i = 0, 3 do
		zier("Finger", Vector3.new(0.28, 0.35, 0.5), CFrame.new(-0.45 + i * 0.3, 1.05, -0.2), haut, Enum.Material.SmoothPlastic, m)
	end
	zier("Daumen", Vector3.new(0.3, 0.6, 0.3), CFrame.new(0.7, 0.6, -0.2), haut, Enum.Material.SmoothPlastic, m)
	zier("Arm", Vector3.new(0.9, 1, 0.8), CFrame.new(0, -0.5, 0), Color3.fromRGB(70, 110, 180), Enum.Material.Fabric, m)
end

function Kleinmodelle.Dynamit(m)
	for i, x in { -0.35, 0, 0.35 } do
		local stange = zier("Stange", Vector3.new(1.8, 0.35, 0.35), CFrame.new(x, 0.9, if i == 2 then -0.25 else 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(200, 40, 35), Enum.Material.SmoothPlastic, m, Enum.PartType.Cylinder)
		stange.Name = "Stange"
	end
	zier("Band", Vector3.new(1.2, 0.2, 0.6), CFrame.new(0, 0.9, -0.1), Color3.fromRGB(60, 50, 40), Enum.Material.Fabric, m)
	zier("Lunte", Vector3.new(0.08, 0.8, 0.08), CFrame.new(0, 2.1, -0.05) * CFrame.Angles(0, 0, math.rad(20)), Color3.fromRGB(240, 230, 200), Enum.Material.Fabric, m)
end

function Kleinmodelle.Rucksack(m)
	local stoff = Color3.fromRGB(140, 95, 55)
	zier("Tasche", Vector3.new(1.6, 2, 1), CFrame.new(0, 1, 0), stoff, Enum.Material.Fabric, m)
	zier("Klappe", Vector3.new(1.7, 0.7, 1.1), CFrame.new(0, 1.85, -0.02), stoff:Lerp(Color3.new(0, 0, 0), 0.25), Enum.Material.Fabric, m)
	zier("Vordertasche", Vector3.new(1.1, 0.8, 0.3), CFrame.new(0, 0.6, -0.6), stoff:Lerp(Color3.new(0, 0, 0), 0.15), Enum.Material.Fabric, m)
	for _, x in { -0.45, 0.45 } do
		zier("Gurt", Vector3.new(0.25, 1.8, 0.15), CFrame.new(x, 1, 0.55), Color3.fromRGB(40, 35, 30), Enum.Material.Fabric, m)
	end
	zier("Schnalle", Vector3.new(0.3, 0.25, 0.1), CFrame.new(0, 1.5, -0.6), GOLD, Enum.Material.Metal, m)
end

function Kleinmodelle.Griff(m)
	local leder = Color3.fromRGB(150, 100, 60)
	zier("Handflaeche", Vector3.new(1.3, 1.4, 0.6), CFrame.new(0, 1.2, 0), leder, Enum.Material.Fabric, m)
	for i = 0, 3 do
		zier("Finger", Vector3.new(0.28, 0.9, 0.5), CFrame.new(-0.48 + i * 0.32, 2.3, 0), leder, Enum.Material.Fabric, m)
	end
	zier("Daumen", Vector3.new(0.3, 0.8, 0.45), CFrame.new(0.85, 1.4, 0) * CFrame.Angles(0, 0, math.rad(-30)), leder, Enum.Material.Fabric, m)
	zier("Stulpe", Vector3.new(1.5, 0.7, 0.75), CFrame.new(0, 0.35, 0), leder:Lerp(Color3.new(0, 0, 0), 0.3), Enum.Material.Fabric, m)
end

function Kleinmodelle.Schuhe(m)
	local farbe = Color3.fromRGB(60, 120, 200)
	for _, x in { -0.55, 0.55 } do
		zier("Sohle", Vector3.new(0.8, 0.25, 1.8), CFrame.new(x, 0.12, 0), Color3.fromRGB(245, 245, 245), Enum.Material.SmoothPlastic, m)
		zier("Schuh", Vector3.new(0.75, 0.6, 1.6), CFrame.new(x, 0.55, 0.05), farbe, Enum.Material.Fabric, m)
		zier("Schaft", Vector3.new(0.75, 0.6, 0.8), CFrame.new(x, 1.1, 0.4), farbe, Enum.Material.Fabric, m)
		zier("Streifen", Vector3.new(0.78, 0.15, 1), CFrame.new(x, 0.6, 0), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, m)
	end
end

function Kleinmodelle.Werkbank(m)
	zier("Platte", Vector3.new(2.4, 0.3, 1.4), CFrame.new(0, 1.35, 0), HOLZ, Enum.Material.WoodPlanks, m)
	for _, x in { -1, 1 } do
		for _, z in { -0.55, 0.55 } do
			zier("Bein", Vector3.new(0.25, 1.2, 0.25), CFrame.new(x, 0.6, z), HOLZ_DUNKEL, Enum.Material.Wood, m)
		end
	end
	zier("Hammerstiel", Vector3.new(0.15, 0.15, 1), CFrame.new(-0.4, 1.6, 0) * CFrame.Angles(0, math.rad(30), 0), HOLZ_DUNKEL, Enum.Material.Wood, m)
	zier("Hammerkopf", Vector3.new(0.5, 0.3, 0.3), CFrame.new(-0.65, 1.65, -0.4) * CFrame.Angles(0, math.rad(30), 0), Color3.fromRGB(120, 120, 125), Enum.Material.Metal, m)
	zier("Ziegel", Vector3.new(0.5, 0.4, 0.9), CFrame.new(0.6, 1.7, 0), Color3.fromRGB(190, 95, 60), Enum.Material.Brick, m)
end

function Kleinmodelle.Kelle(m)
	zier("Blatt", Vector3.new(1.2, 0.08, 1.6), CFrame.new(0, 0.6, -0.4) * CFrame.Angles(math.rad(-20), 0, 0), Color3.fromRGB(190, 190, 195), Enum.Material.Metal, m)
	zier("Hals", Vector3.new(0.1, 0.6, 0.1), CFrame.new(0, 1, 0.5), Color3.fromRGB(120, 120, 125), Enum.Material.Metal, m)
	zier("Griff", Vector3.new(1.2, 0.35, 0.35), CFrame.new(0, 1.3, 1) * CFrame.Angles(0, math.rad(90), 0), HOLZ, Enum.Material.Wood, m, Enum.PartType.Cylinder)
end

-- Ein schwebender Kristall in einer Farbe (für die Zweige im Skilltree)
local function kristall(m, farbe)
	local k = zier("Kristall", Vector3.new(1.3, 1.3, 1.3), CFrame.new(0, 1.3, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)), farbe, Enum.Material.Neon, m)
	k.Transparency = 0.15
	local licht = Instance.new("PointLight")
	licht.Color = farbe
	licht.Range = 8
	licht.Brightness = 1.5
	licht.Parent = k
	zier("Ring", Vector3.new(0.15, 2.4, 2.4), CFrame.new(0, 1.3, 0) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Metal, m, Enum.PartType.Cylinder).Transparency = 0.3
end

-- Zeichen für ein Upgrade ohne eigenes Modell: ein Pfeil nach oben
local function pfeil(m, farbe)
	zier("Schaft", Vector3.new(0.6, 1.4, 0.6), CFrame.new(0, 0.7, 0), farbe, Enum.Material.Neon, m)
	local spitze = Instance.new("WedgePart")
	spitze.Size = Vector3.new(0.6, 0.9, 0.7)
	spitze.Color = farbe
	spitze.Material = Enum.Material.Neon
	spitze.Anchored = true
	spitze.CanCollide = false
	spitze.CanQuery = false
	spitze.CFrame = CFrame.new(0, 1.85, -0.35)
	spitze.Parent = m
	local spitze2 = spitze:Clone()
	spitze2.CFrame = CFrame.new(0, 1.85, 0.35) * CFrame.Angles(0, math.pi, 0)
	spitze2.Parent = m
end

----------------------------------------------------------------------
-- Was steht in welchem Laden?
-- Jeder Eintrag: Name (groß auf dem Schild), Preis (Zeile darunter), Text (klein),
-- bauen = function() -> Modell, Groesse = längste Seite auf dem Sockel
----------------------------------------------------------------------

local function zahl(wert)
	local text = string.format("%.2f", wert):gsub("0+$", ""):gsub("%.$", "")
	return (text:gsub("%.", ","))
end

local function goldText(betrag)
	-- 15000 -> "15.000"
	local text = tostring(math.floor(betrag))
	local mitPunkten = text:reverse():gsub("(%d%d%d)", "%1."):reverse()
	return (mitPunkten:gsub("^%.", ""))
end
Ladeneinrichtung.goldText = goldText

-- Was ein Upgrade pro Stufe bringt, in Worten
local WIRKUNG = {
	Tragkraft = function(w) return "+" .. zahl(w) .. " Steine tragen" end,
	Kraft = function(w) return "+" .. zahl(w * 100) .. " % Kraft" end,
	Laufen = function(w) return "+" .. zahl(w) .. " Lauftempo" end,
	ZeitProStein = function(w) return zahl(-w * 100) .. " % schneller verarbeiten" end,
	ZeitProZiegel = function(w) return zahl(-w * 100) .. " % schneller mauern" end,
	Abklingzeit = function(w) return zahl(-w * 100) .. " % kürzere Pause" end,
	Gold = function(w) return "+" .. zahl(w * 100) .. " % Gold" end,
}

local function wirkungText(wirkung)
	local teile = {}
	for name, wert in wirkung do
		local f = WIRKUNG[name]
		if f then
			table.insert(teile, f(wert))
		end
	end
	return table.concat(teile, ", ")
end

local function modellAus(bauplan, ...)
	local m = Instance.new("Model")
	bauplan(m, ...)
	return m
end

-- Ein Roblox-Tool (aus WerkzeugModelle) in ein Modell zum Hinstellen verwandeln
local function toolAlsModell(werkzeug)
	if werkzeug.Art == "Faust" then
		return modellAus(Kleinmodelle.Faust)
	end
	if werkzeug.Art == "Maschine" then
		local halter = Instance.new("Folder")
		local wurzel = Instance.new("Part")
		wurzel.Anchored = true
		wurzel.CFrame = CFrame.new(0, 3, 0)
		wurzel.Parent = halter
		local maschine = WerkzeugModelle.maschineBauen(werkzeug, wurzel)
		wurzel:Destroy()
		maschine.Parent = nil
		halter:Destroy()
		return maschine
	end
	local tool = WerkzeugModelle.toolBauen(werkzeug)
	local m = Instance.new("Model")
	m.Name = werkzeug.Id
	if tool then
		for _, kind in tool:GetChildren() do
			if kind:IsA("BasePart") then
				kind.Parent = m
			end
		end
		tool:Destroy()
	end
	m.WorldPivot = CFrame.new()
	-- Aufrecht hinstellen, Kopf nach oben, leicht schräg
	m:PivotTo(CFrame.Angles(math.rad(90), 0, math.rad(20)))
	return m
end

local Auslagen = {}

function Auslagen.Werkzeuge()
	local liste = {}
	for _, werkzeug in GameConfig.Werkzeuge do
		local preis = if werkzeug.Preis > 0 then "Preis: " .. goldText(werkzeug.Preis) .. " Gold" else "Hast du schon"
		local text = "Kuhle " .. zahl(werkzeug.Radius) .. " Studs, Pause " .. zahl(werkzeug.Abklingzeit) .. " s"
		if werkzeug.BrauchtFaehigkeit then
			local f = GameConfig.faehigkeit(werkzeug.BrauchtFaehigkeit)
			text ..= "\nBraucht Fähigkeit: " .. (if f then f.Name else werkzeug.BrauchtFaehigkeit)
		end
		table.insert(liste, {
			Name = werkzeug.Name,
			Preis = preis,
			Text = text,
			Groesse = if werkzeug.Art == "Maschine" then 3.4 else 3.2,
			bauen = function()
				return toolAlsModell(werkzeug)
			end,
		})
	end
	table.insert(liste, {
		Name = "Dynamit",
		Preis = goldText(GameConfig.Dynamit.Preis) .. " Gold pro Stange",
		Text = "In der Grube mit T werfen. Großes Loch!",
		Groesse = 2.2,
		bauen = function()
			return modellAus(Kleinmodelle.Dynamit)
		end,
	})
	return liste
end

function Auslagen.Upgrades()
	local liste = {}
	for _, upgrade in GameConfig.Upgrades do
		if not upgrade.Station then -- Werkstatt-Upgrades gibt es direkt an den Stationen
			table.insert(liste, {
				Name = upgrade.Name,
				Preis = "Stufe 1: " .. goldText(GameConfig.upgradePreis(upgrade, 0)) .. " Gold",
				Text = wirkungText(upgrade.ProStufe) .. " pro Stufe\n(bis Stufe " .. upgrade.MaxStufe .. ")",
				Groesse = 2.4,
				bauen = function()
					local bauplan = Kleinmodelle[upgrade.Id]
					return if bauplan then modellAus(bauplan) else modellAus(pfeil, Color3.fromRGB(90, 200, 90))
				end,
			})
		end
	end
	return liste
end

function Auslagen.Faehigkeiten()
	local liste = {}
	for _, zweig in GameConfig.Skilltree.Zweige do
		local namen = {}
		for _, f in GameConfig.Skilltree.Faehigkeiten do
			if f.Zweig == zweig.Id and #namen < 3 then
				table.insert(namen, f.Name)
			end
		end
		table.insert(liste, {
			Name = "Zweig: " .. zweig.Name,
			Preis = "Kostet Skillpunkte",
			Text = table.concat(namen, ", ") .. " ...",
			Groesse = 2.6,
			bauen = function()
				return modellAus(kristall, zweig.Farbe)
			end,
		})
	end
	table.insert(liste, {
		Name = "Skillpunkt",
		Preis = "Erster Punkt: " .. goldText(GameConfig.skillpunktPreis(0)) .. " Gold",
		Text = "Jeder weitere Punkt kostet mehr.\nBleibt auch beim Rebirth!",
		Groesse = 2.4,
		bauen = function()
			local m = Instance.new("Model")
			local kugel = zier("Kugel", Vector3.new(1.6, 1.6, 1.6), CFrame.new(0, 1.2, 0), GOLD, Enum.Material.Neon, m, Enum.PartType.Ball)
			local licht = Instance.new("PointLight")
			licht.Color = GOLD
			licht.Range = 8
			licht.Parent = kugel
			return m
		end,
	})
	return liste
end

function Auslagen.Antiquitaeten()
	local liste = {}
	for _, fund in GameConfig.Funde do
		table.insert(liste, {
			Name = fund.Name,
			Preis = "Wir zahlen: " .. goldText(fund.Wert) .. " Gold",
			Text = "Findest du beim Graben in der Grube",
			Groesse = if fund.Id == "Muenze" then 1.6 else 2.2,
			bauen = function()
				local m = FundModelle.erstellen(fund.Id, Vector3.zero, nil)
				m.Parent = nil
				return m
			end,
		})
	end
	return liste
end

function Auslagen.Fahrzeuge()
	local liste = {}
	for _, fahrzeug in GameConfig.Fahrzeuge do
		local text = "Tempo " .. fahrzeug.Tempo
		if fahrzeug.Tragkraft > 0 then
			text ..= ", Ladefläche +" .. fahrzeug.Tragkraft .. " Steine"
		end
		table.insert(liste, {
			Name = fahrzeug.Name,
			Preis = "Preis: " .. goldText(fahrzeug.Preis) .. " Gold",
			Text = text,
			Fahrzeug = true,
			bauen = function()
				local m = FahrzeugModelle.bauen(fahrzeug)
				m:SetAttribute("FahrzeugId", nil) -- nur zum Anschauen, kein echtes Fahrzeug
				return m
			end,
		})
	end
	return liste
end

----------------------------------------------------------------------
-- Sockel mit Schild
----------------------------------------------------------------------

-- Preisschild, das über dem Ausstellungsstück schwebt
local function schild(sockel, eintrag, hoehe)
	local tafel = Instance.new("BillboardGui")
	tafel.Name = "Preisschild"
	tafel.Size = UDim2.fromScale(5.2, 2.4)
	tafel.StudsOffsetWorldSpace = Vector3.new(0, hoehe, 0)
	tafel.MaxDistance = GameConfig.LadenInnen.SchildSichtweite
	tafel.LightInfluence = 0
	tafel.Adornee = sockel
	tafel.Parent = sockel

	local hintergrund = Instance.new("Frame")
	hintergrund.Size = UDim2.fromScale(1, 1)
	hintergrund.BackgroundColor3 = Color3.fromRGB(40, 35, 30)
	hintergrund.BackgroundTransparency = 0.2
	hintergrund.Parent = tafel
	local ecke = Instance.new("UICorner")
	ecke.CornerRadius = UDim.new(0.12, 0)
	ecke.Parent = hintergrund

	local function zeile(text, y, h, farbe, fett)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromScale(0.04, y)
		l.Size = UDim2.fromScale(0.92, h)
		l.Text = text
		l.TextScaled = true
		l.TextWrapped = true
		l.Font = if fett then Enum.Font.GothamBold else Enum.Font.GothamMedium
		l.TextColor3 = farbe
		l.Parent = hintergrund
	end
	zeile(eintrag.Name, 0.04, 0.32, Color3.fromRGB(255, 250, 235), true)
	zeile(eintrag.Preis, 0.36, 0.24, Color3.fromRGB(255, 200, 60), true)
	zeile(eintrag.Text or "", 0.62, 0.34, Color3.fromRGB(200, 190, 175), false)
end

-- Ein Sockel mit Ausstellungsstück. ort = Stelle auf dem Boden (lokal im Laden).
local function ausstellen(modell, basis, ladenId, eintrag, ort, ordner)
	local fahrzeug = eintrag.Fahrzeug
	local groesse = if fahrzeug then Vector3.new(11, 0.6, 15) else SOCKEL
	local sockel = teil("Sockel", groesse, basis, CFrame.new(ort.X, groesse.Y / 2 + 0.2, ort.Z), if fahrzeug then Color3.fromRGB(200, 200, 205) else HOLZ_DUNKEL, if fahrzeug then Enum.Material.Marble else Enum.Material.Wood, ordner)
	-- goldene Kante oben
	teil("Kante", Vector3.new(groesse.X + 0.2, 0.15, groesse.Z + 0.2), basis, CFrame.new(ort.X, groesse.Y + 0.25, ort.Z), GOLD, Enum.Material.Metal, ordner).CanCollide = false
	sockel:SetAttribute("LadenId", ladenId)
	sockel:SetAttribute("Anzeige", eintrag.Name)
	sockel:SetAttribute("Aktion", "Ansehen")
	sockel:SetAttribute("PromptWeite", if fahrzeug then 12 else 7)
	CollectionService:AddTag(sockel, GameConfig.Tags.Laden)

	local stueck = eintrag.bauen()
	stueck.Name = "Auslage"
	nurAnschauen(stueck)
	local oben = basis * CFrame.new(ort.X, groesse.Y + 0.35 + (if fahrzeug then 0 else 0.3), ort.Z)
	local masse = aufstellen(stueck, oben, eintrag.Groesse)
	stueck.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	stueck.Parent = ordner
	if not fahrzeug then
		CollectionService:AddTag(stueck, GameConfig.Tags.Auslage) -- dreht sich langsam
		-- ein bisschen Licht von unten, damit es schön aussieht
		local licht = Instance.new("SpotLight")
		licht.Face = Enum.NormalId.Top
		licht.Range = 6
		licht.Brightness = 2
		licht.Angle = 50
		licht.Parent = sockel
	end
	schild(sockel, eintrag, groesse.Y / 2 + masse.Y + 2.2)
end

-- Wo stehen die Sockel? Erst an den Wänden (vorne nach hinten), dann in der Mitte.
local function plaetze(breite, tiefe, anzahl)
	local liste = {}
	local x = breite / 2 - 3.5
	local hinten = tiefe - 9 -- vor der Theke bleibt Platz
	local reihen = math.max(1, math.floor((hinten - 4) / 5) + 1)
	for r = 0, reihen - 1 do
		local z = 4.5 + r * (hinten - 4.5) / math.max(1, reihen - 1)
		table.insert(liste, Vector3.new(-x, 0, z))
		table.insert(liste, Vector3.new(x, 0, z))
	end
	-- in der Mitte (der Weg zur Theke bleibt frei)
	table.insert(liste, Vector3.new(-4, 0, tiefe * 0.45))
	table.insert(liste, Vector3.new(4, 0, tiefe * 0.45))
	while #liste > anzahl do
		table.remove(liste)
	end
	return liste
end

----------------------------------------------------------------------
-- Den ganzen Laden einrichten
----------------------------------------------------------------------

-- Theke, Verkäufer, Regal und alle Ausstellungsstücke. breite/tiefe = Außenmaße des Ladens.
function Ladeneinrichtung.einrichten(modell, basis, info, breite, tiefe, hoehe)
	local ordner = Instance.new("Folder")
	ordner.Name = "Einrichtung"
	ordner.Parent = modell

	-- Theke hinten mit Kasse
	local thekeZ = tiefe - 5
	local thekeBreite = math.min(14, breite * 0.45)
	teil("Theke", Vector3.new(thekeBreite, 3.4, 2), basis, CFrame.new(0, 1.9, thekeZ), HOLZ, Enum.Material.Wood, ordner)
	teil("Thekenplatte", Vector3.new(thekeBreite + 0.4, 0.2, 2.4), basis, CFrame.new(0, 3.7, thekeZ), info.Farbe, Enum.Material.SmoothPlastic, ordner)
	teil("Kasse", Vector3.new(1.4, 0.8, 1), basis, CFrame.new(thekeBreite / 2 - 1.5, 4.2, thekeZ), Color3.fromRGB(60, 60, 65), Enum.Material.Metal, ordner)
	-- Verkäufer hinter der Theke, schaut zur Tür
	Ladeneinrichtung.figur(basis * CFrame.new(0, 0.2, thekeZ + 2), info.Farbe, ordner, info.Farbe:Lerp(Color3.new(0, 0, 0), 0.3))
	-- Regal an der Rückwand mit Kisten
	teil("Regal", Vector3.new(math.min(16, breite - 6), 0.3, 1.4), basis, CFrame.new(0, 5.5, tiefe - WAND - 0.8), HOLZ_DUNKEL, Enum.Material.Wood, ordner)
	for i = -2, 2 do
		teil("Kiste", Vector3.new(1.2, 1, 1), basis, CFrame.new(i * 2.6, 6.15, tiefe - WAND - 0.8), info.Farbe:Lerp(Color3.new(1, 1, 1), 0.3), Enum.Material.WoodPlanks, ordner)
	end
	-- Schild über der Theke
	local tafel = teil("Thekenschild", Vector3.new(8, 1.6, 0.2), basis, CFrame.new(0, math.min(hoehe - 1.5, 7.8), tiefe - WAND - 0.2), Color3.fromRGB(240, 230, 200), Enum.Material.SmoothPlastic, ordner)
	local oberflaeche = Instance.new("SurfaceGui")
	oberflaeche.Face = Enum.NormalId.Front
	oberflaeche.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	oberflaeche.PixelsPerStud = 40
	oberflaeche.Parent = tafel
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Text = "Einkaufen an der Theke (E)"
	text.TextScaled = true
	text.Font = Enum.Font.GothamBold
	text.TextColor3 = Color3.fromRGB(40, 30, 20)
	text.Parent = oberflaeche
	-- Pflanzen in den vorderen Ecken
	for _, seite in { -1, 1 } do
		local x = seite * (breite / 2 - 2)
		teil("Topf", Vector3.new(1.4, 1.2, 1.4), basis, CFrame.new(x, 0.8, 2), Color3.fromRGB(160, 90, 60), Enum.Material.Slate, ordner)
		local busch = teil("Pflanze", Vector3.new(2, 2, 2), basis, CFrame.new(x, 2.3, 2), Color3.fromRGB(70, 140, 60), Enum.Material.Grass, ordner, Enum.PartType.Ball)
		busch.CanCollide = false
	end

	-- Unsichtbarer Bereich vor der Theke: Hier geht das Ladenfenster auf ("Einkaufen", Taste E)
	local eingang = teil("Eingang", Vector3.new(6, 6, 3), basis, CFrame.new(0, 3, thekeZ - 2.5), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, modell)
	eingang.Transparency = 1
	eingang.CanCollide = false
	eingang.CanQuery = false
	eingang:SetAttribute("LadenId", info.Id)
	CollectionService:AddTag(eingang, GameConfig.Tags.Laden)

	-- Ausstellungsstücke
	local auslage = Auslagen[info.Id]
	if not auslage then
		return
	end
	local eintraege = auslage()
	if info.Id == "Fahrzeuge" then
		-- Fahrzeuge stehen nebeneinander auf flachen Podesten
		local abstand = (breite - 8) / #eintraege
		for i, eintrag in eintraege do
			local x = (i - (#eintraege + 1) / 2) * abstand
			ausstellen(modell, basis, info.Id, eintrag, Vector3.new(x, 0, tiefe * 0.42), ordner)
		end
	else
		for i, ort in plaetze(breite, tiefe, #eintraege) do
			ausstellen(modell, basis, info.Id, eintraege[i], ort, ordner)
		end
	end
end

return Ladeneinrichtung
