-- FahrzeugModelle: baut die Fahrzeuge aus einfachen Bauteilen (wie die Karte).
--
-- Jedes Modell ist so aufgebaut:
--   Fahrgestell  unsichtbarer Block unten in der Mitte (PrimaryPart). Alles andere ist daran festgeschweißt.
--   Rad          4 unsichtbare Kugeln, die auf dem Boden rutschen (Reibung 0). Damit rollt das
--                Fahrzeug auch über Bordsteine. Die sichtbaren Räder sind nur Deko.
--   Sitz         der Fahrersitz (VehicleSeat). Wer darauf sitzt, steuert mit W A S D.
--   Antrieb      ein Attachment am Fahrgestell mit
--                  "Vorwaerts" (LinearVelocity): schiebt das Fahrzeug nach vorne oder hinten
--                  "Lenkung"   (AngularVelocity): dreht es nach links oder rechts und hält es gerade
--
-- Vorne ist immer -Z (wie bei allen Roblox-Teilen). Die Räder stehen bei Y = 0 auf dem Boden.
-- Fahrzeuge mit Ladefläche haben die Attribute LadeBoden und LadeFlaeche (siehe ladeflaeche unten).
-- Die fertigen Vorlagen liegen in ReplicatedStorage.FahrzeugVorlagen, damit der Laden sie als Bild zeigen kann.

local GameConfig = require(game:GetService("ReplicatedStorage").Shared.GameConfig)

local FahrzeugModelle = {}

local REIFEN = Color3.fromRGB(30, 30, 32)
local FELGE = Color3.fromRGB(170, 170, 175)
local GLAS = Color3.fromRGB(150, 190, 220)
local DUNKELGRAU = Color3.fromRGB(45, 45, 50)
local HOLZ = Color3.fromRGB(120, 80, 45)

-- Ein Bauteil an das Fahrgestell schweißen
local function teil(modell, name, groesse, cframe, farbe, material, form)
	local t = Instance.new("Part")
	t.Name = name
	t.Size = groesse
	t.CFrame = cframe
	t.Color = farbe
	t.Material = material or Enum.Material.SmoothPlastic
	t.Shape = form or Enum.PartType.Block
	t.TopSurface = Enum.SurfaceType.Smooth
	t.BottomSurface = Enum.SurfaceType.Smooth
	t.Anchored = false
	t.Massless = true -- nur das Fahrgestell hat Gewicht, dann fährt sich jedes Fahrzeug gleich
	t.Parent = modell
	local fahrgestell = modell.PrimaryPart
	if fahrgestell and fahrgestell ~= t then
		local schweiss = Instance.new("WeldConstraint")
		schweiss.Part0 = fahrgestell
		schweiss.Part1 = t
		schweiss.Parent = t
	end
	return t
end

-- Ein sichtbares Rad (Zylinder liegt quer) mit Felge
local function rad(modell, x, y, z, radius, breite)
	local reifen = teil(modell, "Reifen", Vector3.new(breite, radius * 2, radius * 2), CFrame.new(x, y, z) * CFrame.Angles(0, 0, 0), REIFEN, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	reifen.CanCollide = false
	local seite = if x > 0 then 1 else -1
	local felge = teil(modell, "Felge", Vector3.new(0.2, radius * 1.1, radius * 1.1), CFrame.new(x + seite * breite / 2, y, z), FELGE, Enum.Material.Metal, Enum.PartType.Cylinder)
	felge.CanCollide = false
end

-- Die vier unsichtbaren Kugeln, auf denen das Fahrzeug rutscht
local function rutschKugeln(modell, breite, vorneZ, hintenZ, radius)
	radius *= 1.4 -- etwas größere Kugeln: rutschen leichter über Kanten
	for _, x in { -1, 1 } do
		for _, z in { vorneZ, hintenZ } do
			local kugel = teil(modell, "Rad", Vector3.one * radius * 2, CFrame.new(x * (breite / 2 - radius), radius, z), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			kugel.Transparency = 1
			kugel.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 100, 100)
		end
	end
end

-- Fahrersitz. sitzY = Oberkante, auf der man sitzt
local function sitz(modell, x, sitzY, z)
	local s = Instance.new("VehicleSeat")
	s.Name = "Sitz"
	s.Size = Vector3.new(2, 1, 2)
	s.CFrame = CFrame.new(x, sitzY - 0.5, z)
	s.Color = DUNKELGRAU
	s.Material = Enum.Material.Fabric
	s.TopSurface = Enum.SurfaceType.Smooth
	s.BottomSurface = Enum.SurfaceType.Smooth
	s.HeadsUpDisplay = false -- die Roblox-Tachoanzeige brauchen wir nicht, wir haben eine eigene
	s.MaxSpeed = 0 -- gefahren wird mit "Vorwaerts" und "Lenkung", nicht mit dem Sitz selbst
	s.Torque = 0
	s.Massless = true
	s.Parent = modell
	local schweiss = Instance.new("WeldConstraint")
	schweiss.Part0 = modell.PrimaryPart
	schweiss.Part1 = s
	schweiss.Parent = s
	return s
end

-- Scheinwerfer vorne und Rücklichter hinten
local function lichter(modell, breite, hoehe, vorneZ, hintenZ)
	for _, x in { -1, 1 } do
		local vorne = teil(modell, "Scheinwerfer", Vector3.new(1.2, 0.6, 0.2), CFrame.new(x * (breite / 2 - 1), hoehe, vorneZ - 0.05), Color3.fromRGB(255, 250, 210), Enum.Material.Neon)
		vorne.CanCollide = false
		local hinten = teil(modell, "Ruecklicht", Vector3.new(1, 0.5, 0.2), CFrame.new(x * (breite / 2 - 0.8), hoehe, hintenZ + 0.05), Color3.fromRGB(220, 30, 30), Enum.Material.Neon)
		hinten.CanCollide = false
	end
end

-- Die Ladefläche: Hier landen beim Beladen die Steine (siehe FahrzeugLadung.luau).
-- boden = Mitte der Fläche, auf der die Steine liegen, flaeche = Breite (X) und Länge (Z).
-- Hinten an der Ladefläche kommt ein unsichtbarer "Ladekante"-Block, an dem "Beladen" erscheint.
local function ladeflaeche(modell, boden, flaeche, hintenZ)
	local fahrgestell = modell.PrimaryPart
	-- Gespeichert relativ zum Fahrgestell, damit es überall auf der Karte stimmt
	modell:SetAttribute("LadeBoden", boden - fahrgestell.Position)
	modell:SetAttribute("LadeFlaeche", flaeche)
	local kante = teil(modell, "Ladekante", Vector3.new(flaeche.X, 2, 1), CFrame.new(boden.X, boden.Y + 1, hintenZ + 0.8), Color3.new(1, 1, 1))
	kante.Transparency = 1
	kante.CanCollide = false
	kante.CanQuery = false
end

----------------------------------------------------------------------
-- Die einzelnen Fahrzeug-Arten
-- Jede Funktion bekommt das leere Modell und die Lackfarbe und gibt die Länge zurück.
----------------------------------------------------------------------

local Arten = {}

-- Handkarren: offener Holzkarren mit zwei großen Rädern und Deichsel vorne
function Arten.Karren(modell, farbe)
	local breite, laenge, boden = 5, 7, 2.2
	rutschKugeln(modell, breite, -2.6, 2.6, 0.9)
	teil(modell, "Ladeflaeche", Vector3.new(breite, 0.4, laenge), CFrame.new(0, boden, 0), farbe, Enum.Material.WoodPlanks)
	for _, x in { -1, 1 } do
		teil(modell, "Seitenwand", Vector3.new(0.3, 1.2, laenge), CFrame.new(x * (breite / 2 - 0.15), boden + 0.8, 0), farbe, Enum.Material.WoodPlanks)
		rad(modell, x * (breite / 2 + 0.3), 1.7, 0.8, 1.7, 0.4)
		-- Deichsel vorne
		local stange = teil(modell, "Deichsel", Vector3.new(0.3, 0.3, 4), CFrame.new(x * 1.2, boden - 0.2, -laenge / 2 - 2), HOLZ, Enum.Material.Wood)
		stange.CanCollide = false
	end
	teil(modell, "Rueckwand", Vector3.new(breite, 1.2, 0.3), CFrame.new(0, boden + 0.8, laenge / 2 - 0.15), farbe, Enum.Material.WoodPlanks)
	teil(modell, "Vorderwand", Vector3.new(breite, 1.2, 0.3), CFrame.new(0, boden + 0.8, -laenge / 2 + 0.15), farbe, Enum.Material.WoodPlanks)
	-- kleine Stützen vorne, damit der Karren gerade steht
	for _, x in { -1, 1 } do
		local stuetze = teil(modell, "Stuetze", Vector3.new(0.3, 1.6, 0.3), CFrame.new(x * 1.8, boden - 0.9, -laenge / 2 + 0.6), HOLZ, Enum.Material.Wood)
		stuetze.CanCollide = false
	end
	ladeflaeche(modell, Vector3.new(0, boden + 0.2, 0), Vector2.new(breite - 0.8, laenge - 0.8), laenge / 2)
	sitz(modell, 0, boden + 0.8, -1)
	return laenge
end

-- Kleiner Transporter: Pritschenwagen mit Fahrerhaus und offener Ladefläche
function Arten.Transporter(modell, farbe)
	local breite, laenge, boden = 6.5, 13, 1.8
	local vorne, hinten = -laenge / 2, laenge / 2
	rutschKugeln(modell, breite, vorne + 2.5, hinten - 2.5, 1.1)
	teil(modell, "Unterbau", Vector3.new(breite, 1, laenge), CFrame.new(0, boden, 0), DUNKELGRAU)
	-- Motorhaube
	teil(modell, "Motorhaube", Vector3.new(breite, 1.6, 3), CFrame.new(0, boden + 1.3, vorne + 1.5), farbe)
	-- Fahrerhaus: Rückwand, Dach auf Säulen, Frontscheibe
	local hausVorne, hausHinten = vorne + 3, vorne + 7
	local dachY = boden + 5.2
	teil(modell, "Rueckwand", Vector3.new(breite, 4.7, 0.4), CFrame.new(0, boden + 2.85, hausHinten), farbe)
	teil(modell, "Dach", Vector3.new(breite, 0.4, hausHinten - hausVorne + 0.4), CFrame.new(0, dachY, (hausVorne + hausHinten) / 2), farbe)
	for _, x in { -1, 1 } do
		teil(modell, "Saeule", Vector3.new(0.4, dachY - boden - 0.5, 0.4), CFrame.new(x * (breite / 2 - 0.2), (dachY + boden + 0.5) / 2, hausVorne + 0.2), farbe)
		teil(modell, "Tuer", Vector3.new(0.3, 1.6, hausHinten - hausVorne), CFrame.new(x * (breite / 2 - 0.15), boden + 1.3, (hausVorne + hausHinten) / 2), farbe)
	end
	local scheibe = teil(modell, "Frontscheibe", Vector3.new(breite - 0.8, dachY - boden - 2.3, 0.2), CFrame.new(0, (dachY + boden + 2.1) / 2, hausVorne + 0.2), GLAS, Enum.Material.Glass)
	scheibe.Transparency = 0.6
	-- Ladefläche mit niedrigen Wänden
	local ladeLaenge = hinten - hausHinten
	local ladeMitte = (hausHinten + hinten) / 2
	for _, x in { -1, 1 } do
		teil(modell, "Bordwand", Vector3.new(0.3, 1.4, ladeLaenge), CFrame.new(x * (breite / 2 - 0.15), boden + 1.2, ladeMitte), farbe)
	end
	teil(modell, "Heckklappe", Vector3.new(breite, 1.4, 0.3), CFrame.new(0, boden + 1.2, hinten - 0.15), farbe)
	ladeflaeche(modell, Vector3.new(0, boden + 0.5, ladeMitte), Vector2.new(breite - 0.8, ladeLaenge - 0.8), hinten)
	for _, z in { vorne + 2.5, hinten - 2.5 } do
		for _, x in { -1, 1 } do
			rad(modell, x * (breite / 2 - 0.3), 1.3, z, 1.3, 0.8)
		end
	end
	lichter(modell, breite, boden + 1.2, vorne, hinten)
	sitz(modell, -1.2, boden + 1, (hausVorne + hausHinten) / 2 + 0.5)
	return laenge
end

-- Lastwagen: hohes Fahrerhaus und lange Ladefläche voller Steine
function Arten.Lastwagen(modell, farbe)
	local breite, laenge, boden = 8, 20, 2.6
	local vorne, hinten = -laenge / 2, laenge / 2
	rutschKugeln(modell, breite, vorne + 3, hinten - 3, 1.4)
	teil(modell, "Unterbau", Vector3.new(breite - 1, 1.2, laenge), CFrame.new(0, boden, 0), DUNKELGRAU)
	-- Fahrerhaus
	local hausHinten = vorne + 6
	local dachY = boden + 7
	teil(modell, "Kuehler", Vector3.new(breite, 3, 1), CFrame.new(0, boden + 2, vorne + 0.5), farbe)
	teil(modell, "Rueckwand", Vector3.new(breite, dachY - boden, 0.5), CFrame.new(0, (dachY + boden) / 2, hausHinten), farbe)
	teil(modell, "Dach", Vector3.new(breite, 0.5, 6), CFrame.new(0, dachY, vorne + 3), farbe)
	for _, x in { -1, 1 } do
		teil(modell, "Saeule", Vector3.new(0.5, dachY - boden - 3.5, 0.5), CFrame.new(x * (breite / 2 - 0.25), (dachY + boden + 3.5) / 2, vorne + 0.25), farbe)
		teil(modell, "Tuer", Vector3.new(0.4, 3, 5), CFrame.new(x * (breite / 2 - 0.2), boden + 2, vorne + 3.5), farbe)
		local seitenScheibe = teil(modell, "Seitenscheibe", Vector3.new(0.2, dachY - boden - 3.5, 5), CFrame.new(x * (breite / 2 - 0.2), (dachY + boden + 3.5) / 2, vorne + 3.5), GLAS, Enum.Material.Glass)
		seitenScheibe.Transparency = 0.6
	end
	local scheibe = teil(modell, "Frontscheibe", Vector3.new(breite - 1, dachY - boden - 3.5, 0.2), CFrame.new(0, (dachY + boden + 3.5) / 2, vorne + 0.2), GLAS, Enum.Material.Glass)
	scheibe.Transparency = 0.6
	-- Ladefläche
	local ladeVorne = hausHinten + 0.5
	local ladeLaenge = hinten - ladeVorne
	local ladeMitte = (ladeVorne + hinten) / 2
	teil(modell, "Ladeflaeche", Vector3.new(breite, 0.4, ladeLaenge), CFrame.new(0, boden + 0.8, ladeMitte), HOLZ, Enum.Material.WoodPlanks)
	for _, x in { -1, 1 } do
		teil(modell, "Bordwand", Vector3.new(0.3, 2, ladeLaenge), CFrame.new(x * (breite / 2 - 0.15), boden + 2, ladeMitte), farbe)
	end
	teil(modell, "Stirnwand", Vector3.new(breite, 2, 0.3), CFrame.new(0, boden + 2, ladeVorne), farbe)
	teil(modell, "Heckklappe", Vector3.new(breite, 2, 0.3), CFrame.new(0, boden + 2, hinten - 0.15), farbe)
	ladeflaeche(modell, Vector3.new(0, boden + 1, ladeMitte), Vector2.new(breite - 0.8, ladeLaenge - 0.8), hinten)
	-- Räder: vorne einzeln, hinten doppelt
	for _, z in { vorne + 3, hinten - 3, hinten - 6 } do
		for _, x in { -1, 1 } do
			rad(modell, x * (breite / 2 - 0.4), 1.8, z, 1.8, 1)
		end
	end
	lichter(modell, breite, boden + 1.5, vorne, hinten)
	sitz(modell, -1.8, boden + 1.4, vorne + 3.5)
	return laenge
end

-- Sportwagen: flach, offen (Cabrio) und mit Heckflügel
function Arten.Sportwagen(modell, farbe)
	local breite, laenge, boden = 6.5, 12, 1.1
	local vorne, hinten = -laenge / 2, laenge / 2
	rutschKugeln(modell, breite, vorne + 2.3, hinten - 2.3, 0.9)
	teil(modell, "Unterbau", Vector3.new(breite, 0.8, laenge), CFrame.new(0, boden + 0.2, 0), farbe)
	teil(modell, "Front", Vector3.new(breite, 0.8, 4), CFrame.new(0, boden + 0.9, vorne + 2), farbe)
	teil(modell, "Heck", Vector3.new(breite, 1, 3.5), CFrame.new(0, boden + 1, hinten - 1.75), farbe)
	for _, x in { -1, 1 } do
		teil(modell, "Seite", Vector3.new(0.4, 1, laenge - 7.5), CFrame.new(x * (breite / 2 - 0.2), boden + 1, (vorne + 4 + hinten - 3.5) / 2), farbe)
	end
	local scheibe = teil(modell, "Frontscheibe", Vector3.new(breite - 1, 1.2, 0.2), CFrame.new(0, boden + 1.8, vorne + 4.1) * CFrame.Angles(math.rad(-30), 0, 0), GLAS, Enum.Material.Glass)
	scheibe.Transparency = 0.5
	-- Heckflügel
	for _, x in { -1, 1 } do
		teil(modell, "Fluegelstuetze", Vector3.new(0.3, 1, 0.3), CFrame.new(x * 2, boden + 2, hinten - 0.8), DUNKELGRAU)
	end
	teil(modell, "Heckfluegel", Vector3.new(breite - 0.5, 0.2, 1.2), CFrame.new(0, boden + 2.6, hinten - 0.8), DUNKELGRAU)
	-- weiße Rennstreifen
	local streifen = teil(modell, "Rennstreifen", Vector3.new(1.2, 0.05, 4), CFrame.new(0, boden + 1.32, vorne + 2), Color3.new(1, 1, 1))
	streifen.CanCollide = false
	for _, z in { vorne + 2.3, hinten - 2.3 } do
		for _, x in { -1, 1 } do
			rad(modell, x * (breite / 2 - 0.3), 1.1, z, 1.1, 0.9)
		end
	end
	lichter(modell, breite, boden + 0.9, vorne, hinten)
	sitz(modell, -1.2, boden + 0.6, 0.6)
	return laenge
end

----------------------------------------------------------------------
-- Ein Fahrzeug bauen
----------------------------------------------------------------------

-- info = Eintrag aus GameConfig.Fahrzeuge. Gibt ein fertiges Modell zurück (noch ohne Eltern).
function FahrzeugModelle.bauen(info)
	local modell = Instance.new("Model")
	modell.Name = info.Id

	-- Das Fahrgestell trägt das ganze Gewicht. Es liegt tief, damit nichts umkippt.
	local fahrgestell = Instance.new("Part")
	fahrgestell.Name = "Fahrgestell"
	fahrgestell.Size = Vector3.new(4, 1, 6)
	fahrgestell.CFrame = CFrame.new(0, 1, 0)
	fahrgestell.Transparency = 1
	fahrgestell.CanCollide = false
	fahrgestell.CanQuery = false
	fahrgestell.CanTouch = false
	-- feste Dichte: Jedes Fahrzeug wiegt gleich viel und fährt sich gleich
	fahrgestell.CustomPhysicalProperties = PhysicalProperties.new(10, 0, 0)
	fahrgestell.Parent = modell
	modell.PrimaryPart = fahrgestell

	local bauen = Arten[info.Art] or Arten.Transporter
	local laenge = bauen(modell, info.Farbe)

	-- Antrieb
	local antrieb = Instance.new("Attachment")
	antrieb.Name = "Antrieb"
	antrieb.Parent = fahrgestell

	local masse = fahrgestell:GetMass()

	local vorwaerts = Instance.new("LinearVelocity")
	vorwaerts.Name = "Vorwaerts"
	vorwaerts.Attachment0 = antrieb
	vorwaerts.RelativeTo = Enum.ActuatorRelativeTo.Attachment0 -- "vorne" dreht sich mit dem Fahrzeug
	vorwaerts.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	vorwaerts.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	-- Nur nach vorne/hinten und zur Seite schieben. Nach oben/unten wirkt die Schwerkraft ganz normal.
	vorwaerts.MaxAxesForce = Vector3.new(masse * 60, 0, masse * 60)
	vorwaerts.VectorVelocity = Vector3.zero -- steht still, bis jemand fährt
	vorwaerts.Parent = fahrgestell

	local lenkung = Instance.new("AngularVelocity")
	lenkung.Name = "Lenkung"
	lenkung.Attachment0 = antrieb
	lenkung.RelativeTo = Enum.ActuatorRelativeTo.World
	-- Hält das Fahrzeug auch gerade, damit es nicht umkippt
	lenkung.MaxTorque = masse * laenge * laenge * 20
	lenkung.AngularVelocity = Vector3.zero
	lenkung.Parent = fahrgestell

	modell:SetAttribute("FahrzeugId", info.Id)
	return modell
end

-- Legt für jedes Fahrzeug aus GameConfig eine Vorlage in ReplicatedStorage.FahrzeugVorlagen an
function FahrzeugModelle.vorlagenAnlegen()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ordner = ReplicatedStorage:FindFirstChild("FahrzeugVorlagen")
	if ordner then
		ordner:Destroy()
	end
	ordner = Instance.new("Folder")
	ordner.Name = "FahrzeugVorlagen"
	for _, info in GameConfig.Fahrzeuge do
		FahrzeugModelle.bauen(info).Parent = ordner
	end
	ordner.Parent = ReplicatedStorage
	return ordner
end

----------------------------------------------------------------------
-- Der Linienbus (gehört niemandem, fährt nach Fahrplan, siehe Bus.server.luau)
----------------------------------------------------------------------

-- Gibt ein Modell zurück: vorne ist -Z, Räder bei Y = 0. Alle Teile sind CanCollide = false,
-- damit der Bus niemanden wegschiebt. Die Sitze sind normale Seats (kein Lenkrad).
function FahrzeugModelle.busBauen()
	local einstellungen = GameConfig.Bus
	local farbe = einstellungen.Farbe
	local modell = Instance.new("Model")
	modell.Name = "Linienbus"

	local fahrgestell = Instance.new("Part")
	fahrgestell.Name = "Fahrgestell"
	fahrgestell.Size = Vector3.new(4, 1, 6)
	fahrgestell.CFrame = CFrame.new(0, 1, 0)
	fahrgestell.Transparency = 1
	fahrgestell.CanCollide = false
	fahrgestell.CanQuery = false
	fahrgestell.CanTouch = false
	fahrgestell.Parent = modell
	modell.PrimaryPart = fahrgestell

	local breite, laenge, boden, hoehe = 8, 26, 2, 7.5
	local vorne, hinten = -laenge / 2, laenge / 2
	local dachY = boden + hoehe

	teil(modell, "Boden", Vector3.new(breite, 0.6, laenge), CFrame.new(0, boden, 0), DUNKELGRAU)
	teil(modell, "Dach", Vector3.new(breite, 0.5, laenge), CFrame.new(0, dachY, 0), farbe)
	-- Seitenwände: unten Blech, oben ein Fensterband
	for _, x in { -1, 1 } do
		teil(modell, "Wand", Vector3.new(0.3, 2.8, laenge), CFrame.new(x * (breite / 2 - 0.15), boden + 1.7, 0), farbe)
		local fenster = teil(modell, "Fenster", Vector3.new(0.2, hoehe - 3.4, laenge - 1), CFrame.new(x * (breite / 2 - 0.15), boden + 3.1 + (hoehe - 3.4) / 2, 0), GLAS, Enum.Material.Glass)
		fenster.Transparency = 0.5
		teil(modell, "Streifen", Vector3.new(0.35, 0.5, laenge), CFrame.new(x * (breite / 2 - 0.15), boden + 2.8, 0), Color3.new(1, 1, 1))
	end
	teil(modell, "Front", Vector3.new(breite, 3, 0.3), CFrame.new(0, boden + 1.8, vorne + 0.15), farbe)
	local scheibe = teil(modell, "Frontscheibe", Vector3.new(breite - 0.4, hoehe - 3.3, 0.2), CFrame.new(0, boden + 3.3 + (hoehe - 3.3) / 2 - 0.2, vorne + 0.15), GLAS, Enum.Material.Glass)
	scheibe.Transparency = 0.5
	teil(modell, "Heck", Vector3.new(breite, hoehe, 0.3), CFrame.new(0, boden + hoehe / 2, hinten - 0.15), farbe)

	-- Anzeige über der Frontscheibe: "Linie 1"
	local anzeige = teil(modell, "Anzeige", Vector3.new(breite - 1, 1, 0.2), CFrame.new(0, dachY - 0.7, vorne - 0.05), Color3.fromRGB(20, 20, 20))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(350, 50)
	gui.Parent = anzeige
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.Arcade
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(255, 180, 40)
	text.Text = einstellungen.Anzeige
	text.Parent = gui

	-- Sitzbänke: zwei Reihen hintereinander, Blick nach vorne
	local nummer = 0
	for z = vorne + 6, hinten - 3, 4 do
		for _, x in { -1, 1 } do
			nummer += 1
			local sitz = Instance.new("Seat")
			sitz.Name = "Sitz" .. nummer
			sitz.Size = Vector3.new(2, 1, 2)
			sitz.CFrame = CFrame.new(x * 2, boden + 0.8, z)
			sitz.Color = Color3.fromRGB(60, 90, 160)
			sitz.Material = Enum.Material.Fabric
			sitz.Massless = true
			sitz.CanTouch = false -- nur über "Einsteigen", nicht aus Versehen beim Vorbeilaufen
			sitz.Parent = modell
			local schweiss = Instance.new("WeldConstraint")
			schweiss.Part0 = fahrgestell
			schweiss.Part1 = sitz
			schweiss.Parent = sitz
			teil(modell, "Lehne", Vector3.new(2, 2, 0.3), CFrame.new(x * 2, boden + 2, z + 1), Color3.fromRGB(60, 90, 160))
		end
	end

	for _, z in { vorne + 4, hinten - 5 } do
		for _, x in { -1, 1 } do
			rad(modell, x * (breite / 2 - 0.4), 1.6, z, 1.6, 1)
		end
	end
	lichter(modell, breite, boden + 1, vorne, hinten)

	for _, t in modell:GetDescendants() do
		if t:IsA("BasePart") then
			t.CanCollide = false
		end
	end
	return modell
end

return FahrzeugModelle
