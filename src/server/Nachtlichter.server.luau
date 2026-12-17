-- Nachtlichter: stellt Fackeln an die Mauer und an die Grube und markiert alle Lampen und Fenster,
-- damit sie nachts leuchten.
--
-- Markieren heißt: Teil bekommt einen CollectionService-Tag (WetterConfig.Tags):
--   "Nachtlicht"   = leuchtet nur nachts (Straßenlaternen, Turm-Laternen, Fackeln)
--   "Nachtfenster" = Fenster, das nachts warm leuchtet
-- Ein- und ausgeschaltet werden sie von src/client/TagNacht.client.luau.
--
-- Andere Skripte müssen hier nichts ändern: Neue Teile, die "Lampe" oder "Laterne" heißen
-- (mit einem Licht darin) oder "Fenster", "Schaufenster" oder "Glasfront", werden automatisch markiert.
-- Man kann den Tag aber auch selbst setzen: CollectionService:AddTag(teil, "Nachtlicht")

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local WetterConfig = require(ReplicatedStorage.Shared.WetterConfig)

local TAG_LICHT = WetterConfig.Tags.Nachtlicht
local TAG_FENSTER = WetterConfig.Tags.Nachtfenster

local LAMPEN_NAMEN = { Lampe = true, Laterne = true }
local FENSTER_NAMEN = { Fenster = true, Schaufenster = true, Glasfront = true }

----------------------------------------------------------------------
-- Vorhandene Lampen und Fenster markieren
----------------------------------------------------------------------

local function hatLicht(teil)
	return teil:FindFirstChildWhichIsA("PointLight") or teil:FindFirstChildWhichIsA("SpotLight") or teil:FindFirstChildWhichIsA("SurfaceLight")
end

-- Lampen in Innenräumen (z. B. in der Werkstatt) sollen immer leuchten, nur draußen gibt es Tag und Nacht
local function istDraussen(teil)
	return teil:FindFirstAncestor("Laternen") ~= nil or teil:FindFirstAncestor("Tuerme") ~= nil or teil:FindFirstAncestor("Nachtlichter") ~= nil
end

local function pruefen(objekt)
	if objekt:IsA("Light") then
		objekt = objekt.Parent -- das Licht kommt oft erst kurz nach der Lampe dazu
	end
	if not objekt or not objekt:IsA("BasePart") then
		return
	end
	if LAMPEN_NAMEN[objekt.Name] and hatLicht(objekt) and istDraussen(objekt) then
		if not CollectionService:HasTag(objekt, TAG_LICHT) then
			CollectionService:AddTag(objekt, TAG_LICHT)
		end
	elseif FENSTER_NAMEN[objekt.Name] and (objekt:FindFirstAncestor("Stadt") or objekt:FindFirstAncestor("Werkstatt")) then
		if not CollectionService:HasTag(objekt, TAG_FENSTER) then
			CollectionService:AddTag(objekt, TAG_FENSTER)
		end
	end
end

workspace.DescendantAdded:Connect(pruefen)
for _, objekt in workspace:GetDescendants() do
	pruefen(objekt)
end

----------------------------------------------------------------------
-- Fackeln bauen
----------------------------------------------------------------------

local ordner = Instance.new("Folder")
ordner.Name = "Nachtlichter"
ordner.Parent = workspace

local HOLZ = Color3.fromRGB(85, 55, 35)
local EISEN = Color3.fromRGB(55, 50, 48)
local FLAMME = Color3.fromRGB(255, 140, 50)

local function teil(name, groesse, position, farbe, material, eltern)
	local t = Instance.new("Part")
	t.Name = name
	t.Size = groesse
	t.Position = position
	t.Color = farbe
	t.Material = material
	t.Anchored = true
	t.CanCollide = false -- damit Autos und Spieler nicht hängen bleiben
	t.TopSurface = Enum.SurfaceType.Smooth
	t.BottomSurface = Enum.SurfaceType.Smooth
	t.Parent = eltern
	return t
end

-- Eine Fackel auf einem Holzpfahl mit Eisenschale. boden = Punkt auf dem Boden.
local function fackel(boden, eltern)
	local modell = Instance.new("Model")
	modell.Name = "Fackel"
	teil("Pfahl", Vector3.new(0.5, 6, 0.5), boden + Vector3.new(0, 3, 0), HOLZ, Enum.Material.Wood, modell)
	teil("Schale", Vector3.new(1.4, 0.5, 1.4), boden + Vector3.new(0, 6.25, 0), EISEN, Enum.Material.Metal, modell)
	local flamme = teil("Flamme", Vector3.new(0.7, 0.9, 0.7), boden + Vector3.new(0, 6.9, 0), FLAMME, Enum.Material.Neon, modell)

	local licht = Instance.new("PointLight")
	licht.Color = Color3.fromRGB(255, 160, 80)
	licht.Range = 18
	licht.Brightness = 1
	licht.Shadows = false
	licht.Parent = flamme

	local feuer = Instance.new("Fire")
	feuer.Size = 2.5
	feuer.Heat = 6
	feuer.Color = Color3.fromRGB(255, 130, 40)
	feuer.SecondaryColor = Color3.fromRGB(255, 220, 80)
	feuer.Parent = flamme

	CollectionService:AddTag(flamme, TAG_LICHT)
	modell.PrimaryPart = flamme
	modell.Parent = eltern
	return modell
end

-- Fackeln rund um jede Grube (an jeder Ecke eine), für alle Steinbrüche aus GameConfig.Steinbrueche
local grubeOrdner = Instance.new("Folder")
grubeOrdner.Name = "Grube"
grubeOrdner.Parent = ordner
-- Jede Parzelle hat ihre eigene Reihe Gruben: an jeder Grube zwei Fackeln auf der Straßenseite (Süden)
for parzelle = 1, GameConfig.Parzellen.Anzahl do
	for _, bruch in GameConfig.Steinbrueche do
		local mitte = GameConfig.bruchMitte(bruch, parzelle)
		local abstand = WetterConfig.Fackeln.GrubeAbstand
		for _, ecke in { Vector3.new(-1, 0, 1), Vector3.new(1, 0, 1) } do
			local p = mitte + Vector3.new(ecke.X * (bruch.Breite / 2 + abstand), 0, ecke.Z * (bruch.Laenge / 2 + abstand))
			fackel(Vector3.new(p.X, mitte.Y, p.Z), grubeOrdner)
		end
	end
end

-- Fackeln an der Mauer: in der Mitte jedes Abschnitts eine vorne (Straßenseite) und eine hinten.
-- Die Fackeln kommen in den Ordner des Abschnitts, damit sie bei einem Rebirth mit verschwinden.
local S = GameConfig.MauerStrecke
local ABSCHNITT_LAENGE = S.LaengeInZiegeln * GameConfig.ZiegelGroesse.Z
local MAUER_DICKE = S.DickeInZiegeln * GameConfig.ZiegelGroesse.X

-- Gleiche Rechnung wie in MauerSlots.luau (abschnittStartX)
local function abschnittMitteX(nummer)
	local tuermeDavor = math.floor((nummer - 1) / S.TurmAlle)
	return S.StartX + (nummer - 1) * ABSCHNITT_LAENGE + tuermeDavor * S.TurmBreite + ABSCHNITT_LAENGE / 2
end

local function abschnittDazu(abschnittOrdner)
	local nummer = tonumber(string.match(abschnittOrdner.Name, "^Abschnitt(%d+)$"))
	if not nummer or abschnittOrdner:FindFirstChild("Fackeln") then
		return
	end
	local fackelOrdner = Instance.new("Folder")
	fackelOrdner.Name = "Fackeln"
	local x = abschnittMitteX(nummer)
	local abstand = MAUER_DICKE / 2 + WetterConfig.Fackeln.MauerAbstand
	-- Jede Parzelle hat ihre eigene Mauer: Ordner MauerStrecke.Mauern.Mauer_<Parzelle>.Abschnitte
	local mauer = abschnittOrdner.Parent and abschnittOrdner.Parent.Parent
	local parzelle = mauer and mauer:GetAttribute("Parzelle") or 1
	local mitteZ = GameConfig.parzelleZ(parzelle) + S.MitteZ
	fackel(Vector3.new(x, 0, mitteZ + abstand), fackelOrdner)
	fackel(Vector3.new(x, 0, mitteZ - abstand), fackelOrdner)
	fackelOrdner.Parent = abschnittOrdner
end

local function mauerDazu(mauer)
	local abschnitte = mauer:WaitForChild("Abschnitte", 10)
	if not abschnitte then
		return
	end
	abschnitte.ChildAdded:Connect(abschnittDazu)
	for _, kind in abschnitte:GetChildren() do
		abschnittDazu(kind)
	end
end

task.spawn(function()
	local mauern = workspace:WaitForChild("MauerStrecke"):WaitForChild("Mauern")
	mauern.ChildAdded:Connect(function(mauer)
		task.spawn(mauerDazu, mauer)
	end)
	for _, mauer in mauern:GetChildren() do
		task.spawn(mauerDazu, mauer)
	end
end)
