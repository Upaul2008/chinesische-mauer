-- FahrzeugModelle: baut die Wagen aus einfachen Bauteilen (wie die Karte).
-- Alles im Stil des alten China: Holzkarren, Leiterwagen, Gespanne und ein Streitwagen,
-- gezogen von Eseln, Ochsen oder Pferden. Dazu die Postkutsche (früher Linienbus).
--
-- Jedes Modell ist so aufgebaut:
--   Fahrgestell  unsichtbarer Block unten in der Mitte (PrimaryPart). Alles andere hängt daran.
--   Rad          4 unsichtbare Kugeln, die auf dem Boden rutschen (Reibung 0). Damit rollt der
--                Wagen auch über Bordsteine. Die sichtbaren Holzräder sind nur Deko.
--   Sitz         der Kutschbock (VehicleSeat). Wer darauf sitzt, lenkt mit W A S D.
--   Antrieb      ein Attachment am Fahrgestell mit
--                  "Vorwaerts" (LinearVelocity): schiebt den Wagen nach vorne oder hinten
--                  "Lenkung"   (AngularVelocity): dreht ihn nach links oder rechts und hält ihn gerade
--   Radgelenk    Motor6D an jedem Holzrad (Attribut Radius): der Client dreht die Räder beim Fahren
--   Beingelenk   Motor6D an jedem Bein der Zugtiere (Attribut Phase): der Client lässt sie laufen
--   Kopfgelenk, Schwanzgelenk   Motor6D: der Kopf nickt beim Laufen, der Schwanz schwingt
--                (siehe src/client/WagenAnimation.client.luau, Tag GameConfig.Tags.WagenAnimation)
--
-- Vorne ist immer -Z (wie bei allen Roblox-Teilen). Die Räder stehen bei Y = 0 auf dem Boden.
-- Wagen mit Ladefläche haben die Attribute LadeBoden und LadeFlaeche (siehe ladeflaeche unten).
-- Die fertigen Vorlagen liegen in ReplicatedStorage.FahrzeugVorlagen, damit der Laden sie als Bild zeigen kann.

local CollectionService = game:GetService("CollectionService")
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.GameConfig)

local FahrzeugModelle = {}

local HOLZ = Color3.fromRGB(125, 85, 48)
local HOLZ_DUNKEL = Color3.fromRGB(78, 50, 30)
local EISEN = Color3.fromRGB(55, 55, 60)
local GOLD = Color3.fromRGB(215, 170, 60)
local ROT = Color3.fromRGB(165, 30, 30)
local STOFF = Color3.fromRGB(150, 30, 30)
local DACH_GRUEN = Color3.fromRGB(45, 95, 80)
local HAUT = Color3.fromRGB(225, 185, 145)

local ANIMATION_TAG = GameConfig.Tags.WagenAnimation

-- Ein Bauteil anschweißen (an das Fahrgestell oder an "an", z. B. an ein Rad oder ein Tier)
local function teil(modell, name, groesse, cframe, farbe, material, form, an)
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
	t.Massless = true -- nur das Fahrgestell hat Gewicht, dann fährt sich jeder Wagen gleich
	t.Parent = modell
	local halter = an or modell.PrimaryPart
	if halter and halter ~= t then
		local schweiss = Instance.new("WeldConstraint")
		schweiss.Part0 = halter
		schweiss.Part1 = t
		schweiss.Parent = t
	end
	return t
end

-- Kleines Deko-Teil, durch das man durchfährt (kein Zusammenstoß mit Wänden)
local function deko(modell, name, groesse, cframe, farbe, material, form, an)
	local t = teil(modell, name, groesse, cframe, farbe, material, form, an)
	t.CanCollide = false
	t.CanQuery = false
	return t
end

-- Ein Gelenk (Motor6D), das der Client bewegen kann
local function gelenk(name, teil0, teil1, weltPunkt, versatz1)
	local g = Instance.new("Motor6D")
	g.Name = name
	g.Part0 = teil0
	g.Part1 = teil1
	g.C0 = teil0.CFrame:ToObjectSpace(CFrame.new(weltPunkt))
	g.C1 = versatz1 or CFrame.new()
	g.Parent = teil1
	return g
end

----------------------------------------------------------------------
-- Holzräder mit Speichen und Eisenreifen
----------------------------------------------------------------------

local function holzRad(modell, x, z, radius, breite)
	local mitte = CFrame.new(x, radius, z)
	local nabe = Instance.new("Part")
	nabe.Name = "Nabe"
	nabe.Shape = Enum.PartType.Cylinder -- liegt quer (Achse = X)
	nabe.Size = Vector3.new(breite + 0.35, radius * 0.42, radius * 0.42)
	nabe.CFrame = mitte
	nabe.Color = HOLZ_DUNKEL
	nabe.Material = Enum.Material.Wood
	nabe.Massless = true
	nabe.CanCollide = false
	nabe.CanQuery = false
	nabe.Parent = modell
	local g = gelenk("Radgelenk", modell.PrimaryPart, nabe, mitte.Position)
	g:SetAttribute("Radius", radius)

	-- Felge aus Holzstücken rundherum, außen ein Eisenreifen
	local stuecke = 10
	local laenge = 2 * radius * math.sin(math.pi / stuecke) * 1.1
	for i = 0, stuecke - 1 do
		local winkel = CFrame.Angles(i / stuecke * 2 * math.pi, 0, 0)
		deko(modell, "Felge", Vector3.new(breite, 0.45, laenge), mitte * winkel * CFrame.new(0, radius - 0.3, 0), HOLZ, Enum.Material.Wood, nil, nabe)
		deko(modell, "Eisenreifen", Vector3.new(breite + 0.06, 0.14, laenge), mitte * winkel * CFrame.new(0, radius - 0.04, 0), EISEN, Enum.Material.Metal, nil, nabe)
	end
	-- Speichen (je eine geht quer durch das ganze Rad)
	for i = 0, 2 do
		deko(modell, "Speiche", Vector3.new(breite * 0.45, radius * 2 - 0.5, 0.22), mitte * CFrame.Angles(i * math.pi / 3, 0, 0), HOLZ, Enum.Material.Wood, nil, nabe)
	end
	return nabe
end

-- Die vier unsichtbaren Kugeln, auf denen der Wagen rutscht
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

-- Kutschbock (Fahrersitz). sitzY = Oberkante, auf der man sitzt
local function sitz(modell, x, sitzY, z)
	local s = Instance.new("VehicleSeat")
	s.Name = "Sitz"
	s.Size = Vector3.new(2, 1, 2)
	s.CFrame = CFrame.new(x, sitzY - 0.5, z)
	s.Color = STOFF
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

-- Papierlaterne (leuchtet ein bisschen, auch nachts schön)
local function laterne(modell, position)
	deko(modell, "Laternenhaken", Vector3.new(0.12, 0.6, 0.12), CFrame.new(position + Vector3.new(0, 0.75, 0)), HOLZ_DUNKEL, Enum.Material.Wood)
	local l = deko(modell, "Laterne", Vector3.new(0.75, 0.9, 0.75), CFrame.new(position), Color3.fromRGB(235, 70, 40), Enum.Material.Neon, Enum.PartType.Ball)
	l.Transparency = 0.15
	deko(modell, "Laternenring", Vector3.new(0.5, 0.12, 0.5), CFrame.new(position + Vector3.new(0, 0.45, 0)), GOLD, Enum.Material.Metal, Enum.PartType.Cylinder).CFrame = CFrame.new(position + Vector3.new(0, 0.45, 0)) * CFrame.Angles(0, 0, math.pi / 2)
end

-- Die Ladefläche: Hier landen beim Beladen die Steine.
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
-- Zugtiere: Esel, Ochse, Pferd
----------------------------------------------------------------------

local TIERE = {
	Esel = {
		Bein = 2.2, Rumpf = Vector3.new(1.5, 1.5, 3.2), Farbe = Color3.fromRGB(140, 130, 120), Dunkel = Color3.fromRGB(70, 64, 58),
		Hals = 1.7, HalsWinkel = 40, Kopf = Vector3.new(0.85, 0.85, 1.6), Ohren = 1.1, Maehne = false, Schritt = 4,
	},
	Ochse = {
		Bein = 2.3, Rumpf = Vector3.new(2.5, 2.3, 4.8), Farbe = Color3.fromRGB(150, 108, 68), Dunkel = Color3.fromRGB(58, 42, 28),
		Hals = 1.3, HalsWinkel = 70, Kopf = Vector3.new(1.4, 1.3, 1.7), Ohren = 0.5, Hoerner = true, Maehne = false, Schritt = 4.5,
	},
	Pferd = {
		Bein = 3.1, Rumpf = Vector3.new(1.8, 1.9, 4.6), Farbe = Color3.fromRGB(115, 70, 38), Dunkel = Color3.fromRGB(35, 25, 18),
		Hals = 2.5, HalsWinkel = 35, Kopf = Vector3.new(0.95, 0.95, 2.1), Ohren = 0.55, Maehne = true, Schritt = 6,
	},
}

-- Baut ein Tier. hintenZ = wo sein Hinterteil ist, es schaut nach -Z. Gibt die Vorderkante (Z) zurück.
local function zugtier(modell, art, x, hintenZ, farbe)
	local t = TIERE[art] or TIERE.Pferd
	local r = t.Rumpf
	local fell = farbe or t.Farbe
	local mitteZ = hintenZ - r.Z / 2
	local rumpfY = t.Bein + r.Y / 2
	local rumpf = teil(modell, "Rumpf", r, CFrame.new(x, rumpfY, mitteZ), fell, Enum.Material.SmoothPlastic)
	rumpf.CanQuery = false
	-- runde Brust und runder Hintern
	deko(modell, "Brust", Vector3.new(r.X * 0.98, r.Y * 0.95, r.Y * 0.95), CFrame.new(x, rumpfY, mitteZ - r.Z / 2 + r.Y * 0.3), fell, Enum.Material.SmoothPlastic, Enum.PartType.Ball, rumpf)
	deko(modell, "Hinterteil", Vector3.new(r.X * 0.98, r.Y * 0.95, r.Y * 0.95), CFrame.new(x, rumpfY + 0.05, mitteZ + r.Z / 2 - r.Y * 0.3), fell, Enum.Material.SmoothPlastic, Enum.PartType.Ball, rumpf)

	-- Beine mit Hufen. Diagonal gegenüberliegende Beine laufen gleich (wie beim Trab).
	for _, seite in { -1, 1 } do
		for _, vorne in { true, false } do
			local bx = x + seite * (r.X / 2 - 0.4)
			local bz = mitteZ + (if vorne then -1 else 1) * (r.Z / 2 - 0.55)
			local bein = Instance.new("Part")
			bein.Name = "Bein"
			bein.Size = Vector3.new(0.5, t.Bein, 0.55)
			bein.CFrame = CFrame.new(bx, t.Bein / 2, bz)
			bein.Color = fell
			bein.Material = Enum.Material.SmoothPlastic
			bein.Massless = true
			bein.CanCollide = false
			bein.CanQuery = false
			bein.Parent = modell
			deko(modell, "Huf", Vector3.new(0.6, 0.4, 0.65), CFrame.new(bx, 0.2, bz), t.Dunkel, Enum.Material.SmoothPlastic, nil, bein)
			local g = gelenk("Beingelenk", rumpf, bein, Vector3.new(bx, t.Bein, bz), CFrame.new(0, t.Bein / 2, 0))
			local diagonal = (vorne and seite == 1) or (not vorne and seite == -1)
			g:SetAttribute("Phase", if diagonal then 0 else math.pi)
			g:SetAttribute("Schritt", t.Schritt)
		end
	end

	-- Hals nach vorne oben, dann der Kopf
	local w = math.rad(t.HalsWinkel)
	local richtung = Vector3.new(0, math.cos(w), -math.sin(w))
	local halsStart = Vector3.new(x, rumpfY + r.Y * 0.15, mitteZ - r.Z / 2 + 0.5)
	local halsEnde = halsStart + richtung * t.Hals
	local halsCF = CFrame.new(halsStart + richtung * t.Hals / 2) * CFrame.Angles(-w, 0, 0)
	deko(modell, "Hals", Vector3.new(r.X * 0.5, t.Hals + 0.4, r.Y * 0.55), halsCF, fell, Enum.Material.SmoothPlastic, nil, rumpf)
	if t.Maehne then
		deko(modell, "Maehne", Vector3.new(0.3, t.Hals + 0.4, 0.35), halsCF * CFrame.new(0, 0.1, r.Y * 0.28), t.Dunkel, Enum.Material.SmoothPlastic, nil, rumpf)
	end
	local k = t.Kopf
	local kopfCF = CFrame.new(halsEnde + Vector3.new(0, 0, -k.Z / 2 + 0.35)) * CFrame.Angles(math.rad(-25), 0, 0)
	-- Kopf und Schwanz hängen an Gelenken, damit sie sich beim Laufen bewegen
	local function beweglich(name, gelenkName, groesse, cf, farbeTeil, punkt)
		local b = Instance.new("Part")
		b.Name = name
		b.Size = groesse
		b.CFrame = cf
		b.Color = farbeTeil
		b.Material = Enum.Material.SmoothPlastic
		b.Massless = true
		b.CanCollide = false
		b.CanQuery = false
		b.Parent = modell
		gelenk(gelenkName, rumpf, b, punkt, cf:ToObjectSpace(CFrame.new(punkt))):SetAttribute("Schritt", t.Schritt)
		return b
	end
	local kopf = beweglich("Kopf", "Kopfgelenk", k, kopfCF, fell, halsEnde)
	deko(modell, "Maul", Vector3.new(k.X * 0.85, k.Y * 0.75, 0.6), kopfCF * CFrame.new(0, -0.08, -k.Z / 2 + 0.25), t.Dunkel, Enum.Material.SmoothPlastic, nil, kopf)
	for _, seite in { -1, 1 } do
		deko(modell, "Auge", Vector3.new(0.16, 0.16, 0.16), kopfCF * CFrame.new(seite * k.X / 2, k.Y * 0.2, -k.Z * 0.1), Color3.fromRGB(15, 12, 10), Enum.Material.SmoothPlastic, Enum.PartType.Ball, kopf)
		deko(modell, "Ohr", Vector3.new(0.22, t.Ohren, 0.3), kopfCF * CFrame.new(seite * k.X * 0.3, k.Y / 2 + t.Ohren / 2 - 0.1, k.Z * 0.35) * CFrame.Angles(0, 0, seite * -0.25), fell, Enum.Material.SmoothPlastic, nil, kopf)
		if t.Hoerner then
			deko(modell, "Horn", Vector3.new(1.1, 0.25, 0.25), kopfCF * CFrame.new(seite * (k.X / 2 + 0.4), k.Y / 2, k.Z * 0.3) * CFrame.Angles(0, 0, seite * 0.6), Color3.fromRGB(235, 225, 200), Enum.Material.SmoothPlastic, nil, kopf)
		end
	end
	-- Schwanz
	local schwanzLaenge = t.Bein * 0.8
	beweglich(
		"Schwanz",
		"Schwanzgelenk",
		Vector3.new(0.25, schwanzLaenge, 0.25),
		CFrame.new(x, rumpfY + r.Y * 0.35 - schwanzLaenge / 2, mitteZ + r.Z / 2 + 0.25) * CFrame.Angles(0.2, 0, 0),
		t.Dunkel,
		Vector3.new(x, rumpfY + r.Y * 0.35, mitteZ + r.Z / 2 + 0.1)
	)
	-- Geschirr: rote Decke auf dem Rücken, Kummet um den Hals
	deko(modell, "Decke", Vector3.new(r.X + 0.12, 0.15, math.min(2, r.Z * 0.45)), CFrame.new(x, t.Bein + r.Y + 0.05, mitteZ + 0.2), STOFF, Enum.Material.Fabric, nil, rumpf)
	deko(modell, "Deckenrand", Vector3.new(r.X + 0.16, 0.08, math.min(2, r.Z * 0.45) + 0.1), CFrame.new(x, t.Bein + r.Y - 0.02, mitteZ + 0.2), GOLD, Enum.Material.Fabric, nil, rumpf)
	deko(modell, "Kummet", Vector3.new(r.X * 0.75, r.Y * 0.75, 0.4), CFrame.new(halsStart + richtung * 0.4) * CFrame.Angles(-w, 0, 0), HOLZ_DUNKEL, Enum.Material.Wood, nil, rumpf)
	return math.min(kopfCF.Position.Z - k.Z / 2, mitteZ - r.Z / 2), rumpfY
end

-- Spannt "anzahl" Tiere (1 oder 2 nebeneinander) vor den Wagen. vorneZ = Vorderkante des Wagens.
-- Gibt die Vorderkante der Tiere zurück.
local function anspannen(modell, art, anzahl, vorneZ, deichselY)
	local t = TIERE[art] or TIERE.Pferd
	local hinten = vorneZ - 1.4
	local vorderkante
	local xListe = if anzahl >= 2 then { -(t.Rumpf.X / 2 + 0.5), t.Rumpf.X / 2 + 0.5 } else { 0 }
	local rumpfY = t.Bein + t.Rumpf.Y / 2
	for _, x in xListe do
		local kante = zugtier(modell, art, x, hinten)
		vorderkante = if vorderkante then math.min(vorderkante, kante) else kante
	end
	local bisZ = hinten - t.Rumpf.Z + 0.6 -- die Stangen gehen bis zur Brust der Tiere
	local y = math.min(deichselY, rumpfY - 0.3)
	local laenge = vorneZ - bisZ
	if anzahl >= 2 then
		-- eine Deichsel in der Mitte und ein Joch über beiden Nacken
		deko(modell, "Deichsel", Vector3.new(0.35, 0.35, laenge), CFrame.new(0, y, (vorneZ + bisZ) / 2), HOLZ_DUNKEL, Enum.Material.Wood)
		deko(modell, "Joch", Vector3.new(t.Rumpf.X * 2 + 1.6, 0.35, 0.4), CFrame.new(0, rumpfY + t.Rumpf.Y * 0.45, hinten - t.Rumpf.Z + 0.7), HOLZ_DUNKEL, Enum.Material.Wood)
	else
		-- zwei Gabelstangen links und rechts am Tier
		for _, seite in { -1, 1 } do
			deko(modell, "Gabelstange", Vector3.new(0.3, 0.3, laenge), CFrame.new(seite * (t.Rumpf.X / 2 + 0.35), y, (vorneZ + bisZ) / 2), HOLZ_DUNKEL, Enum.Material.Wood)
		end
	end
	return vorderkante
end

----------------------------------------------------------------------
-- Ein Kutscher (für die Postkutsche, sitzt vorne auf dem Bock)
----------------------------------------------------------------------

local function kutscher(modell, cf)
	local robe = Color3.fromRGB(40, 70, 120)
	deko(modell, "KutscherBeine", Vector3.new(1.6, 0.8, 1.8), cf * CFrame.new(0, 0.4, -0.5), robe, Enum.Material.Fabric)
	deko(modell, "KutscherKoerper", Vector3.new(1.8, 2, 1), cf * CFrame.new(0, 1.8, 0.2), robe, Enum.Material.Fabric)
	deko(modell, "KutscherGuertel", Vector3.new(1.85, 0.3, 1.05), cf * CFrame.new(0, 1.2, 0.2), Color3.fromRGB(150, 30, 30), Enum.Material.Fabric)
	deko(modell, "KutscherKopf", Vector3.new(1, 1, 1), cf * CFrame.new(0, 3.3, 0.2), HAUT, Enum.Material.SmoothPlastic)
	-- Strohhut: flach und breit
	deko(modell, "Strohhut", Vector3.new(0.3, 2.4, 2.4), cf * CFrame.new(0, 3.85, 0.2) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(215, 185, 110), Enum.Material.Fabric, Enum.PartType.Cylinder)
	deko(modell, "Hutspitze", Vector3.new(0.6, 1, 1), cf * CFrame.new(0, 4.1, 0.2) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(215, 185, 110), Enum.Material.Fabric, Enum.PartType.Cylinder)
	for _, seite in { -1, 1 } do
		deko(modell, "KutscherArm", Vector3.new(0.5, 0.5, 1.6), cf * CFrame.new(seite * 0.9, 1.9, -0.6), robe, Enum.Material.Fabric)
	end
	deko(modell, "Zuegel", Vector3.new(1.2, 0.1, 0.1), cf * CFrame.new(0, 1.9, -1.4), HOLZ_DUNKEL, Enum.Material.Fabric)
end

-- Kleines Sonnendach auf vier roten Pfosten über dem Kutschbock
local function sonnendach(modell, breite, vonZ, bisZ, untenY, hoehe, dachFarbe)
	local obenY = untenY + hoehe
	for _, x in { -1, 1 } do
		for _, z in { vonZ, bisZ } do
			deko(modell, "Dachpfosten", Vector3.new(0.3, hoehe, 0.3), CFrame.new(x * (breite / 2 - 0.2), untenY + hoehe / 2, z), ROT, Enum.Material.Wood)
		end
	end
	local tiefe = math.abs(bisZ - vonZ) + 1.2
	local mitteZ = (vonZ + bisZ) / 2
	deko(modell, "Sonnendach", Vector3.new(breite + 1.2, 0.3, tiefe), CFrame.new(0, obenY, mitteZ), dachFarbe, Enum.Material.SmoothPlastic)
	deko(modell, "Dachrand", Vector3.new(breite + 1.3, 0.15, tiefe + 0.1), CFrame.new(0, obenY - 0.2, mitteZ), GOLD, Enum.Material.Metal)
	-- hochgebogene Ecken wie bei chinesischen Dächern
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			deko(modell, "Dachecke", Vector3.new(0.3, 0.3, 1), CFrame.new(x * (breite / 2 + 0.5), obenY + 0.25, mitteZ + z * (tiefe / 2 - 0.3)) * CFrame.Angles(0, 0, x * -0.6), dachFarbe, Enum.Material.SmoothPlastic)
		end
	end
	deko(modell, "Dachperle", Vector3.new(0.5, 0.5, 0.5), CFrame.new(0, obenY + 0.4, mitteZ), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
	laterne(modell, Vector3.new(-(breite / 2 + 0.4), obenY - 1, vonZ))
	laterne(modell, Vector3.new(breite / 2 + 0.4, obenY - 1, vonZ))
end

-- Kleine dreieckige Fahne an einer Stange
local function fahne(modell, position, farbe)
	deko(modell, "Fahnenstange", Vector3.new(0.2, 5, 0.2), CFrame.new(position + Vector3.new(0, 2.5, 0)), HOLZ_DUNKEL, Enum.Material.Wood)
	deko(modell, "Fahne", Vector3.new(0.08, 1.6, 2.4), CFrame.new(position + Vector3.new(0, 4.1, 1.25)), farbe, Enum.Material.Fabric)
	deko(modell, "Fahnenrand", Vector3.new(0.1, 0.2, 2.4), CFrame.new(position + Vector3.new(0, 3.3, 1.25)), GOLD, Enum.Material.Fabric)
	deko(modell, "Fahnenspitze", Vector3.new(0.35, 0.35, 0.35), CFrame.new(position + Vector3.new(0, 5.1, 0)), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
end

----------------------------------------------------------------------
-- Die Wagen-Arten
-- Jede Funktion bekommt das leere Modell und den Eintrag aus GameConfig.Fahrzeuge
-- und gibt die ganze Länge (mit Tieren) zurück.
----------------------------------------------------------------------

-- Gemeinsamer Wagenkasten. p = { Laenge, Breite, Boden, Wand, Raeder (2 oder 4), RadRadius, Dach, Fahnen }
local function kasten(modell, info, p)
	local farbe = info.Farbe
	local L, B, boden = p.Laenge, p.Breite, p.Boden
	local vorne, hinten = -L / 2, L / 2
	local wand = p.Wand

	-- Boden aus Brettern auf zwei Längsbalken
	teil(modell, "Ladeboden", Vector3.new(B, 0.4, L), CFrame.new(0, boden, 0), farbe, Enum.Material.WoodPlanks)
	for _, x in { -1, 1 } do
		deko(modell, "Laengsbalken", Vector3.new(0.45, 0.5, L + 0.6), CFrame.new(x * (B / 2 - 0.7), boden - 0.45, 0), HOLZ_DUNKEL, Enum.Material.Wood)
	end
	-- Bordwände aus Brettern mit dunklen Pfosten und einer Leiste oben
	for _, x in { -1, 1 } do
		teil(modell, "Bordwand", Vector3.new(0.3, wand, L), CFrame.new(x * (B / 2 - 0.15), boden + 0.2 + wand / 2, 0), farbe, Enum.Material.WoodPlanks)
		deko(modell, "Leiste", Vector3.new(0.4, 0.25, L + 0.2), CFrame.new(x * (B / 2 - 0.15), boden + 0.3 + wand, 0), HOLZ_DUNKEL, Enum.Material.Wood)
		local pfosten = math.max(2, math.floor(L / 2.5) + 1)
		for i = 0, pfosten - 1 do
			local z = vorne + 0.2 + i * (L - 0.4) / (pfosten - 1)
			deko(modell, "Pfosten", Vector3.new(0.4, wand + 0.5, 0.35), CFrame.new(x * (B / 2 - 0.1), boden + 0.15 + wand / 2, z), HOLZ_DUNKEL, Enum.Material.Wood)
		end
	end
	teil(modell, "Rueckwand", Vector3.new(B, wand, 0.3), CFrame.new(0, boden + 0.2 + wand / 2, hinten - 0.15), farbe, Enum.Material.WoodPlanks)
	teil(modell, "Stirnwand", Vector3.new(B, wand + 0.6, 0.3), CFrame.new(0, boden + 0.5 + wand / 2, vorne + 0.15), farbe, Enum.Material.WoodPlanks)
	-- Glückszeichen auf der Rückwand
	deko(modell, "Zierscheibe", Vector3.new(0.12, 1.1, 1.1), CFrame.new(0, boden + 0.2 + wand / 2, hinten + 0.02) * CFrame.Angles(0, math.pi / 2, 0), ROT, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)

	-- Räder (außen neben dem Kasten)
	local R = p.RadRadius
	local radBreite = math.max(0.45, R * 0.28)
	local radX = B / 2 + radBreite / 2 + 0.15
	local radZ = if p.Raeder == 2 then { L * 0.08 } else { vorne + R + 0.4, hinten - R - 0.4 }
	for _, z in radZ do
		for _, x in { -1, 1 } do
			holzRad(modell, x * radX, z, R, radBreite)
		end
		deko(modell, "Achse", Vector3.new(radX * 2, 0.35, 0.35), CFrame.new(0, R, z), HOLZ_DUNKEL, Enum.Material.Wood)
	end

	-- Kutschbock vorne: Brett mit Fußstütze, darauf der Sitz
	local bockY = boden + math.max(1.4, wand * 0.6)
	local bockZ = vorne - 1.1
	teil(modell, "Kutschbock", Vector3.new(B * 0.8, 0.35, 2), CFrame.new(0, bockY, bockZ + 0.2), HOLZ_DUNKEL, Enum.Material.Wood)
	deko(modell, "Fussbrett", Vector3.new(B * 0.8, 0.25, 1), CFrame.new(0, boden - 0.1, bockZ - 1.2), HOLZ, Enum.Material.WoodPlanks)
	for _, x in { -1, 1 } do
		deko(modell, "Bockstuetze", Vector3.new(0.3, bockY - boden + 0.4, 0.3), CFrame.new(x * (B * 0.4 - 0.2), (bockY + boden) / 2, bockZ - 0.6), HOLZ_DUNKEL, Enum.Material.Wood)
	end
	local s = sitz(modell, 0, bockY + 0.7, bockZ + 0.3)
	s.Size = Vector3.new(2.2, 0.6, 1.6)
	s.CFrame = CFrame.new(0, bockY + 0.45, bockZ + 0.3)

	if p.Dach then
		sonnendach(modell, B * 0.85, bockZ - 0.8, bockZ + 1.2, bockY + 0.2, 5.6, DACH_GRUEN)
	else
		laterne(modell, Vector3.new(-(B * 0.4), bockY + 1.4, bockZ - 0.6))
	end
	if p.Fahnen then
		fahne(modell, Vector3.new(-(B / 2 - 0.2), boden + wand + 0.5, hinten - 0.3), Color3.fromRGB(220, 180, 40))
		fahne(modell, Vector3.new(B / 2 - 0.2, boden + wand + 0.5, hinten - 0.3), Color3.fromRGB(190, 30, 30))
	end

	ladeflaeche(modell, Vector3.new(0, boden + 0.2, 0), Vector2.new(B - 0.8, L - 0.8), hinten)

	-- Zugtiere
	local tierVorne = anspannen(modell, info.Zugtier or "Pferd", info.Tiere or 1, bockZ - 1.4, boden + 0.6)
	local t = TIERE[info.Zugtier or "Pferd"] or TIERE.Pferd
	-- Rutschkugeln: hinten unter dem Wagen, vorne unter den Tieren
	rutschKugeln(modell, math.max(B, 4.5), tierVorne + t.Rumpf.Z * 0.5, hinten - 1.2, 0.9)
	return hinten - tierVorne
end

local Arten = {}

-- Karren: zwei große Räder, ein Tier
function Arten.Karren(modell, info)
	return kasten(modell, info, { Laenge = info.Laenge or 6, Breite = info.Breite or 4.6, Boden = 2.2, Wand = 1.3, Raeder = 2, RadRadius = 2.1 })
end

-- Wagen: Leiterwagen mit vier Rädern
function Arten.Wagen(modell, info)
	return kasten(modell, info, { Laenge = info.Laenge or 9, Breite = info.Breite or 5.6, Boden = 2.4, Wand = 1.5, Raeder = 4, RadRadius = 1.7, Dach = info.Dach, Fahnen = info.Fahnen })
end

-- Gespann: großer schwerer Wagen mit hohen Bordwänden
function Arten.Gespann(modell, info)
	return kasten(modell, info, { Laenge = info.Laenge or 14, Breite = info.Breite or 7.2, Boden = 2.8, Wand = 2.2, Raeder = 4, RadRadius = 2.1, Dach = info.Dach, Fahnen = info.Fahnen })
end

-- Streitwagen: kleiner, offener Kasten aus rotem Lack mit Gold, zwei große Räder, zwei Pferde
function Arten.Streitwagen(modell, info)
	local farbe = info.Farbe
	local B, L, boden = 4.6, 4, 2.2
	local vorne, hinten = -L / 2, L / 2
	teil(modell, "Wagenboden", Vector3.new(B, 0.35, L), CFrame.new(0, boden, 0), HOLZ_DUNKEL, Enum.Material.WoodPlanks)
	teil(modell, "Bruestung", Vector3.new(B, 2.6, 0.3), CFrame.new(0, boden + 1.4, vorne + 0.15), farbe, Enum.Material.SmoothPlastic)
	for _, x in { -1, 1 } do
		teil(modell, "Seitenwand", Vector3.new(0.3, 1.8, L), CFrame.new(x * (B / 2 - 0.15), boden + 1, 0), farbe, Enum.Material.SmoothPlastic)
		deko(modell, "Goldkante", Vector3.new(0.4, 0.2, L + 0.1), CFrame.new(x * (B / 2 - 0.15), boden + 1.95, 0), GOLD, Enum.Material.Metal)
		holzRad(modell, x * (B / 2 + 0.45), 0.4, 2.3, 0.55)
	end
	deko(modell, "Goldkante", Vector3.new(B + 0.1, 0.2, 0.4), CFrame.new(0, boden + 2.75, vorne + 0.15), GOLD, Enum.Material.Metal)
	-- Drachenkopf vorne an der Brüstung
	deko(modell, "Drachenkopf", Vector3.new(1, 1, 1.4), CFrame.new(0, boden + 2.9, vorne - 0.4), GOLD, Enum.Material.Metal)
	deko(modell, "Drachenmaul", Vector3.new(0.7, 0.35, 0.6), CFrame.new(0, boden + 2.6, vorne - 1.2), ROT, Enum.Material.SmoothPlastic)
	deko(modell, "Achse", Vector3.new(B + 1.4, 0.35, 0.35), CFrame.new(0, 2.3, 0.4), HOLZ_DUNKEL, Enum.Material.Wood)
	-- Schirm über dem Fahrer
	deko(modell, "Schirmstange", Vector3.new(0.2, 4.2, 0.2), CFrame.new(1.4, boden + 2.1, hinten - 0.6), HOLZ_DUNKEL, Enum.Material.Wood)
	deko(modell, "Schirm", Vector3.new(0.3, 3.8, 3.8), CFrame.new(1.4, boden + 4.2, hinten - 0.6) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(220, 180, 40), Enum.Material.Fabric, Enum.PartType.Cylinder)
	local s = sitz(modell, 0, boden + 0.9, 0.4)
	s.Size = Vector3.new(2, 0.6, 1.6)
	s.CFrame = CFrame.new(0, boden + 0.6, 0.4)
	local tierVorne = anspannen(modell, info.Zugtier or "Pferd", info.Tiere or 2, vorne, boden + 0.4)
	rutschKugeln(modell, 5, tierVorne + 2.4, hinten - 0.6, 0.9)
	return hinten - tierVorne
end

----------------------------------------------------------------------
-- Einen Wagen bauen
----------------------------------------------------------------------

local function neuesFahrgestell(modell)
	-- Das Fahrgestell trägt das ganze Gewicht. Es liegt tief, damit nichts umkippt.
	local fahrgestell = Instance.new("Part")
	fahrgestell.Name = "Fahrgestell"
	fahrgestell.Size = Vector3.new(4, 1, 6)
	fahrgestell.CFrame = CFrame.new(0, 1, 0)
	fahrgestell.Transparency = 1
	fahrgestell.CanCollide = false
	fahrgestell.CanQuery = false
	fahrgestell.CanTouch = false
	-- feste Dichte: Jeder Wagen wiegt gleich viel und fährt sich gleich
	fahrgestell.CustomPhysicalProperties = PhysicalProperties.new(10, 0, 0)
	fahrgestell.Parent = modell
	modell.PrimaryPart = fahrgestell
	return fahrgestell
end

-- info = Eintrag aus GameConfig.Fahrzeuge. Gibt ein fertiges Modell zurück (noch ohne Eltern).
function FahrzeugModelle.bauen(info)
	local modell = Instance.new("Model")
	modell.Name = info.Id
	local fahrgestell = neuesFahrgestell(modell)

	local bauen = Arten[info.Art] or Arten.Wagen
	local laenge = bauen(modell, info)

	-- Antrieb
	local antrieb = Instance.new("Attachment")
	antrieb.Name = "Antrieb"
	antrieb.Parent = fahrgestell

	local masse = fahrgestell:GetMass()

	local vorwaerts = Instance.new("LinearVelocity")
	vorwaerts.Name = "Vorwaerts"
	vorwaerts.Attachment0 = antrieb
	vorwaerts.RelativeTo = Enum.ActuatorRelativeTo.Attachment0 -- "vorne" dreht sich mit dem Wagen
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
	-- Hält den Wagen auch gerade, damit er nicht umkippt
	lenkung.MaxTorque = masse * laenge * laenge * 20
	lenkung.AngularVelocity = Vector3.zero
	lenkung.Parent = fahrgestell

	modell:SetAttribute("FahrzeugId", info.Id)
	CollectionService:AddTag(modell, ANIMATION_TAG)
	return modell
end

-- Legt für jeden Wagen aus GameConfig eine Vorlage in ReplicatedStorage.FahrzeugVorlagen an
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
-- Die Postkutsche (gehört niemandem, fährt nach Fahrplan, siehe Bus.server.luau)
----------------------------------------------------------------------

-- Gibt ein Modell zurück: vorne ist -Z, Räder bei Y = 0. Alle Teile sind CanCollide = false,
-- damit die Kutsche niemanden wegschiebt. Die Sitze sind normale Seats (kein Lenkrad).
-- Wichtig für Bus.server.luau: Teil "Boden" (dort ist "Einsteigen") und die Seats direkt im Modell.
function FahrzeugModelle.busBauen()
	local einstellungen = GameConfig.Bus
	local lack = einstellungen.Farbe
	local modell = Instance.new("Model")
	modell.Name = "Postkutsche"
	neuesFahrgestell(modell)

	local breite, laenge, boden, hoehe = 7.5, 15, 2.8, 6
	local vorne, hinten = -laenge / 2, laenge / 2
	local dachY = boden + hoehe

	-- Kasten der Kutsche: unten roter Lack, oben offene Fenster mit Holzgitter, dunkle Eckbalken
	teil(modell, "Boden", Vector3.new(breite, 0.5, laenge), CFrame.new(0, boden, 0), HOLZ_DUNKEL, Enum.Material.WoodPlanks)
	for _, x in { -1, 1 } do
		local wx = x * (breite / 2 - 0.15)
		teil(modell, "Wand", Vector3.new(0.3, 2.6, laenge), CFrame.new(wx, boden + 1.5, 0), lack, Enum.Material.SmoothPlastic)
		deko(modell, "Goldleiste", Vector3.new(0.36, 0.25, laenge), CFrame.new(wx, boden + 2.8, 0), GOLD, Enum.Material.Metal)
		deko(modell, "Sockelleiste", Vector3.new(0.36, 0.3, laenge), CFrame.new(wx, boden + 0.35, 0), HOLZ_DUNKEL, Enum.Material.Wood)
		-- Fensterpfosten
		for z = vorne + 0.2, hinten - 0.1, (laenge - 0.4) / 5 do
			deko(modell, "Fensterpfosten", Vector3.new(0.35, hoehe - 2.6, 0.35), CFrame.new(wx, boden + 2.8 + (hoehe - 2.8) / 2, z), HOLZ_DUNKEL, Enum.Material.Wood)
		end
		-- Holzgitter oben in den Fenstern
		deko(modell, "Fenstergitter", Vector3.new(0.2, 0.25, laenge), CFrame.new(wx, dachY - 0.7, 0), HOLZ_DUNKEL, Enum.Material.Wood)
		-- Glückszeichen auf den Seiten
		for _, z in { -laenge / 4, laenge / 4 } do
			deko(modell, "Zierscheibe", Vector3.new(0.12, 1.3, 1.3), CFrame.new(wx + x * 0.12, boden + 1.5, z), GOLD, Enum.Material.Metal, Enum.PartType.Cylinder)
		end
	end
	teil(modell, "Front", Vector3.new(breite, hoehe, 0.3), CFrame.new(0, boden + hoehe / 2, vorne + 0.15), lack, Enum.Material.SmoothPlastic)
	teil(modell, "Heck", Vector3.new(breite, hoehe, 0.3), CFrame.new(0, boden + hoehe / 2, hinten - 0.15), lack, Enum.Material.SmoothPlastic)
	deko(modell, "Hecktuer", Vector3.new(2.2, 4, 0.15), CFrame.new(0, boden + 2.2, hinten + 0.05), HOLZ_DUNKEL, Enum.Material.Wood)
	for _, x in { -1, 1 } do
		for _, z in { vorne, hinten } do
			deko(modell, "Eckbalken", Vector3.new(0.5, hoehe + 0.2, 0.5), CFrame.new(x * (breite / 2 - 0.1), boden + hoehe / 2, z), HOLZ_DUNKEL, Enum.Material.Wood)
		end
	end

	-- Chinesisches Dach: zwei schräge Flächen (First in Längsrichtung), goldener First, hochgebogene Ecken
	local dachBreite = breite + 1.6
	local dachLaenge = laenge + 1.6
	local dachHoehe = 1.8
	deko(modell, "Dachplatte", Vector3.new(dachBreite, 0.3, dachLaenge), CFrame.new(0, dachY + 0.15, 0), HOLZ_DUNKEL, Enum.Material.Wood)
	for _, x in { -1, 1 } do
		local schraege = Instance.new("WedgePart")
		schraege.Name = "Dach"
		schraege.Size = Vector3.new(dachLaenge, dachHoehe, dachBreite / 2)
		-- Die hohe Seite eines Keils ist +Z: so gedreht, dass sie zur Mitte zeigt
		schraege.CFrame = CFrame.new(x * dachBreite / 4, dachY + 0.3 + dachHoehe / 2, 0) * CFrame.Angles(0, x * -math.pi / 2, 0)
		schraege.Color = DACH_GRUEN
		schraege.Material = Enum.Material.Slate
		schraege.Massless = true
		schraege.CanCollide = false
		schraege.CanQuery = false
		schraege.Parent = modell
		local schweiss = Instance.new("WeldConstraint")
		schweiss.Part0 = modell.PrimaryPart
		schweiss.Part1 = schraege
		schweiss.Parent = schraege
		for _, z in { -1, 1 } do
			deko(modell, "Dachecke", Vector3.new(0.4, 0.4, 1.4), CFrame.new(x * (dachBreite / 2 - 0.1), dachY + 0.6, z * (dachLaenge / 2 - 0.4)) * CFrame.Angles(0, 0, x * -0.7), DACH_GRUEN, Enum.Material.Slate)
		end
	end
	deko(modell, "First", Vector3.new(0.6, 0.5, dachLaenge + 0.4), CFrame.new(0, dachY + 0.3 + dachHoehe + 0.1, 0), GOLD, Enum.Material.Metal)
	for _, z in { -1, 1 } do
		deko(modell, "Firstfigur", Vector3.new(0.6, 1, 0.8), CFrame.new(0, dachY + dachHoehe + 0.9, z * (dachLaenge / 2 + 0.1)), GOLD, Enum.Material.Metal)
	end
	laterne(modell, Vector3.new(-(dachBreite / 2 - 0.2), dachY - 0.9, vorne - 0.4))
	laterne(modell, Vector3.new(dachBreite / 2 - 0.2, dachY - 0.9, vorne - 0.4))
	laterne(modell, Vector3.new(-(dachBreite / 2 - 0.2), dachY - 0.9, hinten + 0.4))
	laterne(modell, Vector3.new(dachBreite / 2 - 0.2, dachY - 0.9, hinten + 0.4))

	-- Schild vorne über dem Kutschbock: "Postkutsche  Grube - Stadt - Mauer"
	local anzeige = teil(modell, "Anzeige", Vector3.new(breite - 1, 1.2, 0.2), CFrame.new(0, dachY - 0.9, vorne - 0.05), ROT)
	anzeige.CanCollide = false
	deko(modell, "Schildrahmen", Vector3.new(breite - 0.7, 1.5, 0.15), CFrame.new(0, dachY - 0.9, vorne + 0.02), GOLD, Enum.Material.Metal)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(350, 60)
	gui.Parent = anzeige
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.Fantasy
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(255, 215, 90)
	text.Text = einstellungen.Anzeige
	text.Parent = gui

	-- Sitzbänke innen: zwei Reihen nebeneinander, Blick nach vorne
	local nummer = 0
	for z = vorne + 2.5, hinten - 2, 3.4 do
		for _, x in { -1, 1 } do
			nummer += 1
			local sitzplatz = Instance.new("Seat")
			sitzplatz.Name = "Sitz" .. nummer
			sitzplatz.Size = Vector3.new(2, 1, 2)
			sitzplatz.CFrame = CFrame.new(x * 1.8, boden + 0.75, z)
			sitzplatz.Color = STOFF
			sitzplatz.Material = Enum.Material.Fabric
			sitzplatz.Massless = true
			sitzplatz.CanTouch = false -- nur über "Einsteigen", nicht aus Versehen beim Vorbeilaufen
			sitzplatz.Parent = modell
			local schweiss = Instance.new("WeldConstraint")
			schweiss.Part0 = modell.PrimaryPart
			schweiss.Part1 = sitzplatz
			schweiss.Parent = sitzplatz
			deko(modell, "Lehne", Vector3.new(2, 2, 0.3), CFrame.new(x * 1.8, boden + 2, z + 1), HOLZ, Enum.Material.Wood)
		end
	end

	-- Räder: hinten groß, vorne etwas kleiner (wie bei echten Kutschen)
	for _, rad in { { z = vorne + 2, r = 1.9 }, { z = hinten - 2.2, r = 2.4 } } do
		for _, x in { -1, 1 } do
			holzRad(modell, x * (breite / 2 + 0.5), rad.z, rad.r, 0.6)
		end
		deko(modell, "Achse", Vector3.new(breite + 1.6, 0.35, 0.35), CFrame.new(0, rad.r, rad.z), HOLZ_DUNKEL, Enum.Material.Wood)
	end

	-- Kutschbock vorne mit Kutscher
	local bockY = boden + 2.2
	local bockZ = vorne - 1.2
	deko(modell, "Kutschbock", Vector3.new(breite * 0.8, 0.4, 2.2), CFrame.new(0, bockY, bockZ), HOLZ_DUNKEL, Enum.Material.Wood)
	deko(modell, "Fussbrett", Vector3.new(breite * 0.8, 0.25, 1.2), CFrame.new(0, boden, bockZ - 1.4), HOLZ, Enum.Material.WoodPlanks)
	for _, x in { -1, 1 } do
		deko(modell, "Bockstuetze", Vector3.new(0.3, 2.6, 0.3), CFrame.new(x * (breite * 0.4 - 0.2), boden + 1, bockZ - 0.9), HOLZ_DUNKEL, Enum.Material.Wood)
	end
	kutscher(modell, CFrame.new(-1.2, bockY + 0.2, bockZ))

	-- Zwei Pferde davor (Schimmel, wie es sich für die kaiserliche Post gehört)
	local pferdVorne = bockZ - 2.6
	local t = TIERE.Pferd
	for _, x in { -(t.Rumpf.X / 2 + 0.5), t.Rumpf.X / 2 + 0.5 } do
		zugtier(modell, "Pferd", x, pferdVorne, Color3.fromRGB(225, 220, 210))
	end
	local bisZ = pferdVorne - t.Rumpf.Z + 0.6
	deko(modell, "Deichsel", Vector3.new(0.35, 0.35, bockZ - bisZ), CFrame.new(0, boden + 0.6, (bockZ + bisZ) / 2), HOLZ_DUNKEL, Enum.Material.Wood)

	for _, t2 in modell:GetDescendants() do
		if t2:IsA("BasePart") then
			t2.CanCollide = false
		end
	end
	CollectionService:AddTag(modell, ANIMATION_TAG)
	return modell
end

return FahrzeugModelle
