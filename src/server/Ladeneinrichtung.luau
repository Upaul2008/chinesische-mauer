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
local Deko = require(script.Parent.Deko)

local Ladeneinrichtung = {}

local HOLZ = Color3.fromRGB(110, 75, 45)
local HOLZ_DUNKEL = Color3.fromRGB(60, 40, 25)
local GOLD = Color3.fromRGB(230, 185, 60)
local GLAS = Color3.fromRGB(170, 210, 235)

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
-- Der hohle Laden im Stil des alten China
----------------------------------------------------------------------

local F = Deko.Farben

-- Ein Schriftzeichen oder Text auf einer Seite eines Teils
local function schrift(t, text, farbe, seite, schriftart)
	local oberflaeche = Instance.new("SurfaceGui")
	oberflaeche.Face = seite or Enum.NormalId.Front
	oberflaeche.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	oberflaeche.PixelsPerStud = 40
	oberflaeche.LightInfluence = 0.3
	oberflaeche.Parent = t
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextScaled = true
	l.Font = schriftart or Enum.Font.GothamBold
	l.TextColor3 = farbe
	l.Parent = oberflaeche
	return l
end
Ladeneinrichtung.schrift = schrift

-- Rote Säule mit Steinsockel und goldenem Kopf (unten = Fußpunkt, lokal)
local function rotePfeiler(modell, basis, x, z, hoehe)
	Deko.saeule("Saeulensockel", 1.6, 0.5, (basis * CFrame.new(x, 0, z)).Position, F.SteinDunkel, Enum.Material.Granite, modell)
	Deko.saeule("Saeule", 1.1, hoehe - 0.5, (basis * CFrame.new(x, 0.5, z)).Position, F.Rot, Enum.Material.Wood, modell)
	Deko.saeule("Saeulenkopf", 1.4, 0.4, (basis * CFrame.new(x, hoehe - 0.6, z)).Position, GOLD, Enum.Material.Metal, modell).CanCollide = false
end

-- Fenster mit Holzgitter vor Glas (man sieht hindurch). cf = Mitte, -Z = draußen.
local function gitterFenster(modell, cf, b, h, glasFarbe)
	local glas = teil("Schaufenster", Vector3.new(b, h, 0.2), cf, CFrame.new(), glasFarbe, Enum.Material.Glass, modell)
	glas.Transparency = 0.7
	glas.CastShadow = false
	teil("Fensterrahmen", Vector3.new(b + 0.5, 0.35, 0.45), cf, CFrame.new(0, h / 2, -0.1), F.Rot, Enum.Material.Wood, modell)
	teil("Fensterrahmen", Vector3.new(b + 0.5, 0.35, 0.45), cf, CFrame.new(0, -h / 2, -0.1), F.Rot, Enum.Material.Wood, modell)
	local spalten = math.max(2, math.floor(b / 1.3))
	for i = 1, spalten - 1 do
		local x = -b / 2 + i * b / spalten
		teil("Sprosse", Vector3.new(0.15, h, 0.15), cf, CFrame.new(x, 0, -0.2), F.HolzDunkel, Enum.Material.Wood, modell).CanCollide = false
	end
	for _, y in { -h / 6, h / 6, h / 2 - 0.9 } do
		teil("Sprosse", Vector3.new(b, 0.15, 0.15), cf, CFrame.new(0, y, -0.2), F.HolzDunkel, Enum.Material.Wood, modell).CanCollide = false
	end
end

-- Baut Wände, Tür, Fenster, Boden, Balkendecke und Lampions.
-- optionen (freiwillig): glas = Glasfarbe, innen = Farbe der Innenwände, schriftzeichen = { "福", ... }
function Ladeneinrichtung.huelle(modell, basis, breite, tiefe, hoehe, farbe, optionen)
	optionen = optionen or {}
	local glasFarbe = optionen.glas or GLAS
	local innen = optionen.innen or F.Putz
	local tuerHoehe = math.min(8, hoehe - 1.5)
	local halb = breite / 2

	-- Außenwände aus hellem Putz, unten ein Streifen aus Stein
	teil("Rueckwand", Vector3.new(breite, hoehe, WAND), basis, CFrame.new(0, hoehe / 2, tiefe - WAND / 2), F.Putz, Enum.Material.Plaster, modell)
	teil("Steinsockel", Vector3.new(breite + 0.3, 1.2, WAND + 0.3), basis, CFrame.new(0, 0.6, tiefe - WAND / 2), F.SteinDunkel, Enum.Material.Granite, modell)
	for _, seite in { -1, 1 } do
		teil("Seitenwand", Vector3.new(WAND, hoehe, tiefe), basis, CFrame.new(seite * (halb - WAND / 2), hoehe / 2, tiefe / 2), F.Putz, Enum.Material.Plaster, modell)
		teil("Steinsockel", Vector3.new(WAND + 0.3, 1.2, tiefe), basis, CFrame.new(seite * (halb - WAND / 2), 0.6, tiefe / 2), F.SteinDunkel, Enum.Material.Granite, modell)
		-- Holzbalken an den Ecken der Seitenwände
		teil("Eckbalken", Vector3.new(WAND + 0.2, hoehe, 0.8), basis, CFrame.new(seite * (halb - WAND / 2), hoehe / 2, tiefe - 0.4), F.HolzDunkel, Enum.Material.Wood, modell)
	end

	-- Innen: unten Holzvertäfelung, darüber Putz (oder Lack beim Kasino)
	local innenTiefe = tiefe - 2 * WAND
	teil("Innenwand", Vector3.new(breite - 2 * WAND, hoehe - 0.4, 0.1), basis, CFrame.new(0, hoehe / 2, tiefe - WAND - 0.05), innen, Enum.Material.Plaster, modell).CanCollide = false
	teil("Vertaefelung", Vector3.new(breite - 2 * WAND, 3, 0.2), basis, CFrame.new(0, 1.5, tiefe - WAND - 0.15), F.Holz, Enum.Material.WoodPlanks, modell).CanCollide = false
	teil("Leiste", Vector3.new(breite - 2 * WAND, 0.25, 0.3), basis, CFrame.new(0, 3.1, tiefe - WAND - 0.2), GOLD, Enum.Material.Metal, modell).CanCollide = false
	for _, seite in { -1, 1 } do
		local x = seite * (halb - WAND - 0.05)
		teil("Innenwand", Vector3.new(0.1, hoehe - 0.4, innenTiefe), basis, CFrame.new(x, hoehe / 2, tiefe / 2), innen, Enum.Material.Plaster, modell).CanCollide = false
		teil("Vertaefelung", Vector3.new(0.2, 3, innenTiefe), basis, CFrame.new(x - seite * 0.1, 1.5, tiefe / 2), F.Holz, Enum.Material.WoodPlanks, modell).CanCollide = false
		teil("Leiste", Vector3.new(0.3, 0.25, innenTiefe), basis, CFrame.new(x - seite * 0.15, 3.1, tiefe / 2), GOLD, Enum.Material.Metal, modell).CanCollide = false
	end

	-- Vorderseite: Putz über der Tür, bemalter Querbalken, rote Säulen, Gitterfenster
	teil("Sturz", Vector3.new(breite, hoehe - tuerHoehe, WAND), basis, CFrame.new(0, (hoehe + tuerHoehe) / 2, WAND / 2), F.Putz, Enum.Material.Plaster, modell)
	teil("Querbalken", Vector3.new(breite + 0.6, 0.9, 0.5), basis, CFrame.new(0, tuerHoehe + 0.45, -0.15), F.Gruenblau, Enum.Material.Wood, modell)
	teil("Goldstreifen", Vector3.new(breite + 0.6, 0.15, 0.55), basis, CFrame.new(0, tuerHoehe + 0.45, -0.17), GOLD, Enum.Material.Metal, modell).CanCollide = false
	local fensterBreite = halb - TUER_BREITE / 2 - 2
	for _, seite in { -1, 1 } do
		local fensterMitte = seite * (TUER_BREITE / 2 + 1 + fensterBreite / 2)
		teil("Fenstersockel", Vector3.new(fensterBreite, 1.5, WAND + 0.2), basis, CFrame.new(fensterMitte, 0.75, WAND / 2), F.SteinDunkel, Enum.Material.Granite, modell)
		gitterFenster(modell, basis * CFrame.new(fensterMitte, 0.75 + tuerHoehe / 2, WAND / 2), fensterBreite, tuerHoehe - 1.5, glasFarbe)
		rotePfeiler(modell, basis, seite * (TUER_BREITE / 2 + 0.5), WAND / 2, hoehe)
		rotePfeiler(modell, basis, seite * (halb - 0.5), WAND / 2, hoehe)
		-- Lampions neben der Tür
		Deko.lampion((basis * CFrame.new(seite * (TUER_BREITE / 2 + 2), tuerHoehe, -0.9)).Position, modell, false)
		-- Stoffbahn mit Schriftzeichen in der Ladenfarbe an der Ecksäule
		local bahn = teil("Stoffbahn", Vector3.new(1.4, 5, 0.1), basis, CFrame.new(seite * (halb - 0.5), tuerHoehe - 3, -0.75), farbe, Enum.Material.Fabric, modell)
		bahn.CanCollide = false
		schrift(bahn, if seite == -1 then "福" else "財", GOLD)
		-- Die offenen Türflügel (rot mit goldenen Nägeln), nach innen geklappt
		local fluegel = teil("Tuerfluegel", Vector3.new(0.25, tuerHoehe - 0.2, TUER_BREITE / 2), basis, CFrame.new(seite * (TUER_BREITE / 2 - 0.15), (tuerHoehe - 0.2) / 2, WAND + TUER_BREITE / 4), F.Rot, Enum.Material.Wood, modell)
		fluegel.CanCollide = false
		for reihe = 1, 4 do
			for spalte = 1, 3 do
				local nagel = teil("Nagel", Vector3.new(0.25, 0.25, 0.25), fluegel.CFrame, CFrame.new(-seite * 0.15, -tuerHoehe / 2 + reihe * tuerHoehe / 5, -TUER_BREITE / 4 + spalte * TUER_BREITE / 8), GOLD, Enum.Material.Metal, modell, Enum.PartType.Ball)
				nagel.CanCollide = false
			end
		end
	end
	-- Schwelle aus Stein und eine Stufe davor
	teil("Schwelle", Vector3.new(TUER_BREITE, 0.15, WAND + 0.4), basis, CFrame.new(0, 0.07, WAND / 2), F.SteinDunkel, Enum.Material.Granite, modell)
	teil("Stufe", Vector3.new(TUER_BREITE + 2, 0.2, 1.6), basis, CFrame.new(0, 0.1, -1), F.Stein, Enum.Material.Granite, modell)

	-- Boden und Balkendecke
	teil("Boden", Vector3.new(breite - 2 * WAND, 0.2, tiefe - WAND), basis, CFrame.new(0, 0.1, tiefe / 2), F.HolzHell, Enum.Material.WoodPlanks, modell)
	teil("Decke", Vector3.new(breite - 2 * WAND, 0.2, tiefe - WAND), basis, CFrame.new(0, hoehe - 0.45, tiefe / 2), F.HolzDunkel, Enum.Material.WoodPlanks, modell)
	local balken = math.max(2, math.floor(tiefe / 5))
	for i = 1, balken do
		local z = i * tiefe / (balken + 1)
		teil("Deckenbalken", Vector3.new(breite - 2 * WAND, 0.7, 0.7), basis, CFrame.new(0, hoehe - 0.9, z), F.Gruenblau, Enum.Material.Wood, modell).CanCollide = false
		teil("Balkengold", Vector3.new(breite - 2 * WAND, 0.12, 0.75), basis, CFrame.new(0, hoehe - 1.1, z), GOLD, Enum.Material.Metal, modell).CanCollide = false
	end

	-- Lampions an der Decke. Die Lampions leuchten nachts (Tag "Nachtlicht"),
	-- das warme Licht im Raum ist immer an.
	local reihen = math.max(1, math.floor(breite / 12))
	for i = 1, reihen do
		for _, anteil in { 0.3, 0.7 } do
			local x = (i - (reihen + 1) / 2) * (breite - 4) / reihen
			local oben = basis * CFrame.new(x, hoehe - 1.25, tiefe * anteil)
			Deko.lampion(oben.Position, modell, false)
			local licht = Instance.new("PointLight")
			licht.Color = Color3.fromRGB(255, 205, 150)
			licht.Range = 18
			licht.Brightness = 0.5
			licht.Shadows = false
			local halter = teil("Lampenhalter", Vector3.new(0.6, 0.3, 0.6), oben, CFrame.new(0, 0.1, 0), GOLD, Enum.Material.Metal, modell)
			halter.CanCollide = false
			licht.Parent = halter
		end
	end
	return hoehe
end

-- Das Obergeschoss eines Ladens (fester Block): Putz, Gitterfenster, Balkon mit Geländer
function Ladeneinrichtung.obergeschoss(modell, basis, breite, tiefe, unten, hoehe, farbe)
	teil("Obergeschoss", Vector3.new(breite, hoehe, tiefe), basis, CFrame.new(0, unten + hoehe / 2, tiefe / 2), F.Putz, Enum.Material.Plaster, modell)
	teil("Geschossbalken", Vector3.new(breite + 0.4, 0.6, tiefe + 0.4), basis, CFrame.new(0, unten + 0.3, tiefe / 2), F.HolzDunkel, Enum.Material.Wood, modell)
	-- Fenster vorne und an den Seiten
	local anzahl = math.max(2, math.floor(breite / 7))
	for i = 1, anzahl do
		local x = (i - (anzahl + 1) / 2) * (breite / anzahl)
		local cf = basis * CFrame.new(x, unten + hoehe * 0.55, -0.05)
		teil("Fensterrahmen", Vector3.new(3.4, 4.2, 0.2), cf, CFrame.new(), F.HolzDunkel, Enum.Material.Wood, modell)
		local papier = teil("Fenster", Vector3.new(3, 3.8, 0.1), cf, CFrame.new(0, 0, -0.12), F.Papier, Enum.Material.SmoothPlastic, modell)
		papier.CastShadow = false
		for _, sx in { -0.75, 0, 0.75 } do
			teil("Sprosse", Vector3.new(0.12, 3.8, 0.1), cf, CFrame.new(sx, 0, -0.2), F.HolzDunkel, Enum.Material.Wood, modell).CanCollide = false
		end
		for _, sy in { -0.95, 0.95 } do
			teil("Sprosse", Vector3.new(3, 0.12, 0.1), cf, CFrame.new(0, sy, -0.2), F.HolzDunkel, Enum.Material.Wood, modell).CanCollide = false
		end
	end
	-- Balkon mit rotem Geländer
	teil("Balkon", Vector3.new(breite - 1, 0.4, 1.6), basis, CFrame.new(0, unten + 0.2, -0.8), F.HolzDunkel, Enum.Material.WoodPlanks, modell)
	teil("Handlauf", Vector3.new(breite - 1, 0.25, 0.25), basis, CFrame.new(0, unten + 1.6, -1.5), F.Rot, Enum.Material.Wood, modell)
	for x = -breite / 2 + 0.6, breite / 2 - 0.6, 1.2 do
		teil("Gelaenderstab", Vector3.new(0.15, 1.2, 0.15), basis, CFrame.new(x, unten + 1, -1.5), F.Rot, Enum.Material.Wood, modell).CanCollide = false
	end
	-- Holzkonsolen unter dem Balkon
	for _, x in { -breite / 2 + 1.5, 0, breite / 2 - 1.5 } do
		Deko.keil("Konsole", Vector3.new(0.5, 0.9, 1.4), basis * CFrame.new(x, unten - 0.45, -0.75) * CFrame.Angles(0, math.pi, math.pi), F.HolzDunkel, Enum.Material.Wood, modell)
	end
	-- Lampions am Balkon
	for _, x in { -breite / 3, breite / 3 } do
		Deko.lampion((basis * CFrame.new(x, unten - 0.1, -1.5)).Position, modell, false, farbe:Lerp(Deko.LAMPION_ROT, 0.5))
	end
end

----------------------------------------------------------------------
-- Figur (Verkäufer)
----------------------------------------------------------------------

-- Eine Figur aus Klötzen in einem langen Gewand, die nach vorne (-Z von cf) schaut. cf = Füße.
function Ladeneinrichtung.figur(cf, gewandFarbe, eltern, kappenFarbe)
	local m = Instance.new("Model")
	m.Name = "Verkaeufer"
	local haut = Color3.fromRGB(235, 200, 165)
	teil("Schuhe", Vector3.new(2, 0.4, 1.2), cf, CFrame.new(0, 0.2, -0.1), Color3.fromRGB(30, 30, 30), Enum.Material.Fabric, m)
	teil("Gewand", Vector3.new(2.1, 3.6, 1.1), cf, CFrame.new(0, 2.2, 0), gewandFarbe, Enum.Material.Fabric, m)
	teil("Kragen", Vector3.new(0.8, 1.6, 0.1), cf, CFrame.new(0.2, 3.2, -0.56) * CFrame.Angles(0, 0, math.rad(-20)), GOLD, Enum.Material.Fabric, m)
	teil("Guertel", Vector3.new(2.15, 0.35, 1.15), cf, CFrame.new(0, 2.3, 0), GOLD, Enum.Material.Fabric, m)
	for _, seite in { -1, 1 } do
		teil("Aermel", Vector3.new(1, 2.2, 1.1), cf, CFrame.new(seite * 1.5, 2.9, 0), gewandFarbe, Enum.Material.Fabric, m)
		teil("Hand", Vector3.new(0.7, 0.5, 0.7), cf, CFrame.new(seite * 1.5, 1.6, 0), haut, Enum.Material.SmoothPlastic, m)
	end
	local kopf = teil("Kopf", Vector3.new(1.2, 1.2, 1.2), cf, CFrame.new(0, 4.6, 0), haut, Enum.Material.SmoothPlastic, m)
	local gesicht = Instance.new("Decal")
	gesicht.Texture = "rbxasset://textures/face.png"
	gesicht.Face = Enum.NormalId.Front
	gesicht.Parent = kopf
	-- runde Kappe mit Knopf
	local kappe = teil("Kappe", Vector3.new(0.5, 1.35, 1.35), cf, CFrame.new(0, 5.35, 0) * CFrame.Angles(0, 0, math.rad(90)), kappenFarbe or Color3.fromRGB(25, 25, 25), Enum.Material.Fabric, m, Enum.PartType.Cylinder)
	kappe.CanCollide = false
	teil("Knopf", Vector3.new(0.35, 0.35, 0.35), cf, CFrame.new(0, 5.7, 0), Color3.fromRGB(200, 30, 30), Enum.Material.SmoothPlastic, m, Enum.PartType.Ball)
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
	licht.Brightness = 0.8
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
		Preis = "Gibt es für jedes Level",
		Text = "Setz Ziegel in die Mauer, dann steigst du auf.\nBleibt auch beim Rebirth!",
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
		if (fahrzeug.Ladeplatz or 0) > 0 then
			text ..= ", Ladefläche " .. fahrzeug.Ladeplatz .. " Steine"
		end
		table.insert(liste, {
			Name = fahrzeug.Name,
			Preis = "Preis: " .. goldText(fahrzeug.Preis) .. " Gold",
			Text = text,
			Fahrzeug = true,
			bauen = function()
				local m = FahrzeugModelle.bauen(fahrzeug)
				m:SetAttribute("FahrzeugId", nil) -- nur zum Anschauen, kein echtes Fahrzeug
				CollectionService:RemoveTag(m, GameConfig.Tags.WagenAnimation) -- steht still, keine Animation
				return m
			end,
		})
	end
	return liste
end

----------------------------------------------------------------------
-- Sockel mit Schild
----------------------------------------------------------------------

-- Preisschild, das über (oder vor) dem Ausstellungsstück schwebt.
-- versatz = Abstand von der Sockelmitte (Welt-Richtungen), groesse = Breite/Höhe in Studs
local SCHILD_GROSS = Vector2.new(5.2, 2.4)
local SCHILD_KLEIN = Vector2.new(4.4, 2) -- vor dem Sockel ist weniger Platz
local function schild(sockel, eintrag, versatz, groesse)
	local tafel = Instance.new("BillboardGui")
	tafel.Name = "Preisschild"
	tafel.Size = UDim2.fromScale(groesse.X, groesse.Y)
	tafel.StudsOffsetWorldSpace = versatz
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
-- decke = Raumhöhe des Ladens (Studs über dem Boden), damit das Schild nicht in der Decke steckt.
local function ausstellen(modell, basis, ladenId, eintrag, ort, ordner, decke)
	local fahrzeug = eintrag.Fahrzeug
	local stueck = eintrag.bauen()
	local groesse = SOCKEL
	if fahrzeug then
		-- Das Podest ist so groß wie der Wagen (mit Zugtieren) plus etwas Rand
		local _, masse = stueck:GetBoundingBox()
		groesse = Vector3.new(masse.X + 2, 0.6, masse.Z + 2)
	end
	local sockel = teil("Sockel", groesse, basis, CFrame.new(ort.X, groesse.Y / 2 + 0.2, ort.Z), if fahrzeug then F.Stein else HOLZ_DUNKEL, if fahrzeug then Enum.Material.Granite else Enum.Material.Wood, ordner)
	if not fahrzeug then
		-- rotes Seidentuch mit goldener Quaste an den Ecken
		teil("Tuch", Vector3.new(groesse.X + 0.3, 0.12, groesse.Z + 0.3), basis, CFrame.new(ort.X, groesse.Y + 0.38, ort.Z), Color3.fromRGB(170, 25, 30), Enum.Material.Fabric, ordner).CanCollide = false
		for _, dx in { -1, 1 } do
			for _, dz in { -1, 1 } do
				teil("Quaste", Vector3.new(0.2, 0.6, 0.2), basis, CFrame.new(ort.X + dx * (groesse.X / 2 + 0.1), groesse.Y + 0.05, ort.Z + dz * (groesse.Z / 2 + 0.1)), GOLD, Enum.Material.Fabric, ordner).CanCollide = false
			end
		end
	end
	-- goldene Kante oben
	teil("Kante", Vector3.new(groesse.X + 0.2, 0.15, groesse.Z + 0.2), basis, CFrame.new(ort.X, groesse.Y + 0.25, ort.Z), GOLD, Enum.Material.Metal, ordner).CanCollide = false
	sockel:SetAttribute("LadenId", ladenId)
	sockel:SetAttribute("Anzeige", eintrag.Name)
	sockel:SetAttribute("Aktion", "Ansehen")
	sockel:SetAttribute("PromptWeite", if fahrzeug then 12 else 7)
	CollectionService:AddTag(sockel, GameConfig.Tags.Laden)

	stueck.Name = "Auslage"
	nurAnschauen(stueck)
	local oben = basis * CFrame.new(ort.X, groesse.Y + 0.35 + (if fahrzeug then 0 else 0.45), ort.Z)
	local masse = aufstellen(stueck, oben, eintrag.Groesse)
	stueck.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	stueck.Parent = ordner
	if not fahrzeug then
		CollectionService:AddTag(stueck, GameConfig.Tags.Auslage) -- dreht sich langsam
		-- ein bisschen Licht von unten, damit es schön aussieht
		local licht = Instance.new("SpotLight")
		licht.Face = Enum.NormalId.Top
		licht.Range = 6
		licht.Brightness = 1.1
		licht.Angle = 50
		licht.Parent = sockel
	end
	-- Wo kommt das Preisschild hin? Alle Höhen hier gemessen wie die Sockel (lokal im Laden).
	local sockelMitte = groesse.Y / 2 + 0.2
	local stueckOben = groesse.Y + 0.35 + (if fahrzeug then 0 else 0.45) + masse.Y
	-- Unter den Deckenbalken (die hängen bis ca. 1,25 Studs unter die Decke) muss es passen
	local hoechstens = (decke or math.huge) - 1.5
	local mitte = stueckOben + 0.4 + SCHILD_GROSS.Y / 2
	if mitte + SCHILD_GROSS.Y / 2 <= hoechstens then
		-- Genug Platz: wie immer über dem Ausstellungsstück
		schild(sockel, eintrag, Vector3.new(0, mitte - sockelMitte, 0), SCHILD_GROSS)
	else
		-- Zu niedrig (z. B. normale Läden mit 9 Studs Raumhöhe): Schild unten vor den Sockel,
		-- auf die Seite zum Gang hin. Dann verdeckt es auch nicht das Ausstellungsstück.
		local richtung
		if not fahrzeug and math.abs(ort.X) > 1 then
			richtung = Vector3.new(-math.sign(ort.X) * (groesse.X / 2 + 0.6), 0, 0)
		else
			richtung = Vector3.new(0, 0, -(groesse.Z / 2 + 0.6)) -- zur Tür hin
		end
		-- Oberkante etwas unter der Sockelkante, mindestens 0,4 über dem Boden
		local unten = math.max(SCHILD_KLEIN.Y / 2 + 0.4, math.min(groesse.Y - SCHILD_KLEIN.Y / 2 - 0.2, hoechstens - SCHILD_KLEIN.Y / 2))
		local seitlich = basis:VectorToWorldSpace(richtung)
		schild(sockel, eintrag, Vector3.new(seitlich.X, unten - sockelMitte, seitlich.Z), SCHILD_KLEIN)
		-- Die "Ansehen"-Taste etwas höher zeigen, damit sie nicht auf dem Schild liegt
		sockel:SetAttribute("PromptVersatz", Vector2.new(0, -70))
	end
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
	local rueckwandZ = tiefe - WAND - 0.2

	-- Roter Läufer von der Tür bis zur Theke, mit goldenem Rand
	local thekeZ = tiefe - 5
	local laeuferLaenge = thekeZ - 2
	teil("Laeufer", Vector3.new(4.2, 0.06, laeuferLaenge), basis, CFrame.new(0, 0.23, 1 + laeuferLaenge / 2), GOLD, Enum.Material.Fabric, ordner).CanCollide = false
	teil("Laeufer", Vector3.new(3.6, 0.07, laeuferLaenge - 0.6), basis, CFrame.new(0, 0.24, 1 + laeuferLaenge / 2), Color3.fromRGB(160, 25, 30), Enum.Material.Fabric, ordner).CanCollide = false

	-- Theke aus dunklem Holz mit roter Lackfront und goldenen Leisten
	local thekeBreite = math.min(14, breite * 0.45)
	teil("Theke", Vector3.new(thekeBreite, 3.4, 2), basis, CFrame.new(0, 1.9, thekeZ), F.HolzDunkel, Enum.Material.Wood, ordner)
	teil("Lackfront", Vector3.new(thekeBreite - 0.8, 2.4, 0.1), basis, CFrame.new(0, 1.9, thekeZ - 1.05), F.Rot, Enum.Material.SmoothPlastic, ordner).CanCollide = false
	for _, y in { 0.65, 3.15 } do
		teil("Goldleiste", Vector3.new(thekeBreite - 0.6, 0.15, 0.12), basis, CFrame.new(0, y, thekeZ - 1.1), GOLD, Enum.Material.Metal, ordner).CanCollide = false
	end
	local zeichen = teil("Thekenzeichen", Vector3.new(1.6, 1.6, 0.05), basis, CFrame.new(0, 1.9, thekeZ - 1.12), F.Rot, Enum.Material.SmoothPlastic, ordner)
	zeichen.CanCollide = false
	zeichen.Transparency = 1
	schrift(zeichen, "財", GOLD)
	teil("Thekenplatte", Vector3.new(thekeBreite + 0.4, 0.25, 2.4), basis, CFrame.new(0, 3.72, thekeZ), F.HolzDunkel, Enum.Material.Wood, ordner)
	local platte = basis * CFrame.new(0, 3.85, thekeZ)
	-- Abakus (Rechenbrett)
	local abakus = platte * CFrame.new(thekeBreite / 2 - 1.8, 0.06, -0.2)
	teil("Abakus", Vector3.new(2, 0.12, 1.2), abakus, CFrame.new(), F.HolzDunkel, Enum.Material.Wood, ordner)
	for stange = 0, 5 do
		local z = -0.45 + stange * 0.18
		teil("Stange", Vector3.new(1.8, 0.05, 0.05), abakus, CFrame.new(0, 0.12, z), GOLD, Enum.Material.Metal, ordner).CanCollide = false
		for perle = 0, 3 do
			teil("Perle", Vector3.new(0.18, 0.18, 0.18), abakus, CFrame.new(-0.7 + perle * 0.22 + (stange % 2) * 0.5, 0.14, z), Color3.fromRGB(130, 40, 30), Enum.Material.Wood, ordner, Enum.PartType.Ball).CanCollide = false
		end
	end
	-- Teekanne mit Schälchen
	local tee = platte * CFrame.new(-thekeBreite / 2 + 1.8, 0, -0.1)
	teil("Teekanne", Vector3.new(0.9, 0.8, 0.9), tee, CFrame.new(0, 0.4, 0), Color3.fromRGB(235, 240, 245), Enum.Material.SmoothPlastic, ordner, Enum.PartType.Ball).CanCollide = false
	teil("Ausguss", Vector3.new(0.12, 0.12, 0.55), tee, CFrame.new(0, 0.5, -0.5) * CFrame.Angles(math.rad(-35), 0, 0), Color3.fromRGB(235, 240, 245), Enum.Material.SmoothPlastic, ordner).CanCollide = false
	teil("Muster", Vector3.new(0.92, 0.12, 0.92), tee, CFrame.new(0, 0.45, 0), Color3.fromRGB(40, 80, 160), Enum.Material.SmoothPlastic, ordner, Enum.PartType.Cylinder).CanCollide = false
	for i = 0, 1 do
		teil("Schale", Vector3.new(0.25, 0.4, 0.4), tee, CFrame.new(0.9 + i * 0.5, 0.12, 0.2) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(235, 240, 245), Enum.Material.SmoothPlastic, ordner, Enum.PartType.Cylinder).CanCollide = false
	end
	-- Räuchergefäß mit feinem Rauch
	local rauch = teil("Raeuchergefaess", Vector3.new(0.6, 0.7, 0.7), platte, CFrame.new(1, 0.3, 0.3) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(150, 110, 50), Enum.Material.Metal, ordner, Enum.PartType.Cylinder)
	rauch.CanCollide = false
	local qualm = Instance.new("ParticleEmitter")
	qualm.Texture = "rbxasset://textures/particles/smoke_main.dds"
	qualm.Color = ColorSequence.new(Color3.fromRGB(220, 220, 220))
	qualm.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 1) })
	qualm.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 0.8) })
	qualm.Lifetime = NumberRange.new(2, 3)
	qualm.Rate = 3
	qualm.Speed = NumberRange.new(0.5, 0.9)
	qualm.SpreadAngle = Vector2.new(8, 8)
	qualm.EmissionDirection = Enum.NormalId.Right -- der Zylinder liegt gedreht: Right zeigt nach oben
	qualm.Parent = rauch

	-- Verkäufer hinter der Theke, schaut zur Tür
	Ladeneinrichtung.figur(basis * CFrame.new(0, 0.2, thekeZ + 1.6), info.Farbe, ordner, Color3.fromRGB(25, 25, 25))

	-- Großes Regal mit Fächern an der Rückwand (Vasen, Krüge, Schriftrollen, Kästchen)
	local regalBreite = math.min(16, breite - 8)
	local regalHoehe = math.min(6.5, hoehe - 2.5)
	local regal = basis * CFrame.new(0, 0.2, rueckwandZ - 0.7)
	local spalten, reihen = math.max(3, math.floor(regalBreite / 2.6)), 3
	teil("Regalrueckwand", Vector3.new(regalBreite, regalHoehe, 0.2), regal, CFrame.new(0, regalHoehe / 2, 0.6), F.HolzDunkel, Enum.Material.Wood, ordner)
	for r = 0, reihen do
		teil("Regalbrett", Vector3.new(regalBreite, 0.25, 1.4), regal, CFrame.new(0, 0.12 + r * regalHoehe / reihen, 0), F.HolzDunkel, Enum.Material.Wood, ordner)
	end
	for sp = 0, spalten do
		teil("Regalwand", Vector3.new(0.25, regalHoehe, 1.4), regal, CFrame.new(-regalBreite / 2 + sp * regalBreite / spalten, regalHoehe / 2, 0), F.HolzDunkel, Enum.Material.Wood, ordner)
	end
	local porzellan = Color3.fromRGB(235, 240, 245)
	local blau = Color3.fromRGB(40, 80, 160)
	for r = 0, reihen - 1 do
		for sp = 0, spalten - 1 do
			local fach = regal * CFrame.new(-regalBreite / 2 + (sp + 0.5) * regalBreite / spalten, 0.25 + r * regalHoehe / reihen, 0)
			local art = (r + sp) % 4
			if art == 0 then -- Vase aus blau-weißem Porzellan
				teil("Vase", Vector3.new(0.9, 1, 0.9), fach, CFrame.new(0, 0.5, 0), porzellan, Enum.Material.SmoothPlastic, ordner, Enum.PartType.Ball).CanCollide = false
				teil("Vasenhals", Vector3.new(0.6, 0.35, 0.35), fach, CFrame.new(0, 1.2, 0) * CFrame.Angles(0, 0, math.rad(90)), porzellan, Enum.Material.SmoothPlastic, ordner, Enum.PartType.Cylinder).CanCollide = false
				teil("Vasenmuster", Vector3.new(0.2, 0.95, 0.95), fach, CFrame.new(0, 0.55, 0) * CFrame.Angles(0, 0, math.rad(90)), blau, Enum.Material.SmoothPlastic, ordner, Enum.PartType.Cylinder).CanCollide = false
			elseif art == 1 then -- kleiner Tonkrug
				teil("Krug", Vector3.new(0.9, 0.9, 0.9), fach, CFrame.new(0, 0.45, 0), Color3.fromRGB(130, 80, 50), Enum.Material.Slate, ordner, Enum.PartType.Ball).CanCollide = false
				teil("Stoffdeckel", Vector3.new(0.6, 0.2, 0.6), fach, CFrame.new(0, 0.95, 0), F.Rot, Enum.Material.Fabric, ordner).CanCollide = false
			elseif art == 2 then -- Schriftrollen
				for i = 0, 2 do
					teil("Schriftrolle", Vector3.new(1.4, 0.3, 0.3), fach, CFrame.new(0, 0.15 + i * 0.28, -0.2 + (i % 2) * 0.3), F.Papier, Enum.Material.SmoothPlastic, ordner, Enum.PartType.Cylinder).CanCollide = false
				end
			else -- Kästchen in der Ladenfarbe mit goldenem Schloss
				teil("Kaestchen", Vector3.new(1.2, 0.7, 0.8), fach, CFrame.new(0, 0.35, 0), info.Farbe, Enum.Material.SmoothPlastic, ordner).CanCollide = false
				teil("Schloss", Vector3.new(0.2, 0.2, 0.05), fach, CFrame.new(0, 0.4, -0.42), GOLD, Enum.Material.Metal, ordner).CanCollide = false
			end
		end
	end

	-- Holztafel mit Gold über dem Regal
	local tafel = teil("Thekenschild", Vector3.new(9, 1.4, 0.25), basis, CFrame.new(0, math.min(hoehe - 1.3, regalHoehe + 1.2), rueckwandZ - 0.1), F.HolzDunkel, Enum.Material.Wood, ordner)
	teil("Tafelrahmen", Vector3.new(9.4, 1.8, 0.15), basis, CFrame.new(0, tafel.Position.Y - basis.Position.Y, rueckwandZ - 0.02), GOLD, Enum.Material.Metal, ordner)
	schrift(tafel, "Einkaufen an der Theke (E)", GOLD)

	-- Rollbilder mit Schriftzeichen links und rechts vom Regal
	for i, seite in { -1, 1 } do
		local x = seite * (regalBreite / 2 + 1.6)
		if math.abs(x) < breite / 2 - 2 then
			local bild = teil("Rollbild", Vector3.new(1.8, 4.2, 0.08), basis, CFrame.new(x, 5.8, rueckwandZ - 0.05), F.Papier, Enum.Material.SmoothPlastic, ordner)
			bild.CanCollide = false
			schrift(bild, if i == 1 then "福" else "壽", Color3.fromRGB(150, 30, 25), Enum.NormalId.Front, Enum.Font.GothamBlack)
			for _, y in { 3.6, 8 } do
				teil("Rollstab", Vector3.new(2.2, 0.2, 0.2), basis, CFrame.new(x, y, rueckwandZ - 0.12), F.HolzDunkel, Enum.Material.Wood, ordner, Enum.PartType.Cylinder).CanCollide = false
			end
		end
	end

	-- Vorne in den Ecken: Bambus im Topf und ein großer Tonkrug
	for i, seite in { -1, 1 } do
		local ecke = basis * CFrame.new(seite * (breite / 2 - 2.2), 0.2, 1.9)
		if i == 1 then
			Deko.saeule("Bambustopf", 1.8, 1.4, ecke.Position, Color3.fromRGB(40, 80, 160), Enum.Material.SmoothPlastic, ordner)
			for halm = 0, 3 do
				local h = math.min(hoehe - 2.5, 5 + halm * 0.4)
				local stand = ecke * CFrame.new(math.sin(halm * 1.7) * 0.4, 1.4 + h / 2, math.cos(halm * 1.7) * 0.4)
				teil("Halm", Vector3.new(0.25, h, 0.25), stand, CFrame.new(), Color3.fromRGB(120, 160, 70), Enum.Material.SmoothPlastic, ordner).CanCollide = false
				teil("Blaetter", Vector3.new(1.4, 1, 1.4), stand, CFrame.new(0, h / 2, 0) * CFrame.Angles(0, halm, 0), Color3.fromRGB(85, 140, 55), Enum.Material.LeafyGrass, ordner).CanCollide = false
			end
		else
			Deko.krug(ecke.Position, ordner, 0.8)
		end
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
		-- Wagen stehen in zwei Reihen auf flachen Podesten, in der Mitte bleibt der Weg zur Theke frei
		local proReihe = math.ceil(#eintraege / 2)
		local abstand = (breite - 8) / proReihe
		local reihenZ = { (thekeZ - 4) * 0.27, (thekeZ - 4) * 0.7 }
		for i, eintrag in eintraege do
			local reihe = if i <= proReihe then 1 else 2
			local spalte = if reihe == 1 then i else i - proReihe
			local x = (spalte - (proReihe + 1) / 2) * abstand
			ausstellen(modell, basis, info.Id, eintrag, Vector3.new(x, 0, reihenZ[reihe]), ordner, hoehe)
		end
	else
		for i, ort in plaetze(breite, tiefe, #eintraege) do
			ausstellen(modell, basis, info.Id, eintraege[i], ort, ordner, hoehe)
		end
	end
end

return Ladeneinrichtung
