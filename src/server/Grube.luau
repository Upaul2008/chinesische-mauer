-- Grube: ein Loch in einem Steinbruch, gefüllt mit Stein aus Roblox-Terrain.
-- Es gibt mehrere Steinbrüche (GameConfig.Steinbrueche). Jede Parzelle (GameConfig.Parzellen)
-- hat von jedem Steinbruch ihre eigene Grube: Jeder Spieler gräbt nur in seinen eigenen.
--
--   local Grube = require(script.Parent.Grube)
--   local grube = Grube.neu(GameConfig.Steinbrueche[1], 3)  -- einmal pro Steinbruch und Parzelle (macht MapSetup)
--   grube:bauen(ordner)
--   Grube.finden(punkt)  -> die Grube, in der dieser Punkt liegt (oder nil)
--   Grube.alle           -> Liste aller Gruben
--
-- Warum Terrain und keine Parts? Terrain kann man "weich" weggraben: Ein Klick schneidet
-- eine runde Kuhle hinein (siehe src/server/Abbau.server.luau).
--
-- Leitern: In jeder Ecke und in der Mitte jeder Wand bleibt ein Schacht frei, in dem eine
-- Leiter steht. So kommt man aus jeder Tiefe wieder raus. Dazu kann man mit L überall eine
-- eigene Leiter aufstellen (siehe src/server/Steinbrueche.server.luau).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local BauHelfer = require(script.Parent.BauHelfer)

local Grube = {}
Grube.__index = Grube
Grube.alle = {} -- alle Gruben (jede Parzelle hat eine pro Steinbruch)

local VOXEL = 4 -- Terrain-Würfel sind immer 4 Studs groß
local WAND_DICKE = 0.5 -- so dick ist die Felswand rund um die Grube

-- Neue Grube für einen Steinbruch aus GameConfig.Steinbrueche in einer Parzelle
function Grube.neu(bruch, parzelle)
	parzelle = parzelle or 1
	local grube = setmetatable({}, Grube)
	grube.Id = bruch.Id .. "_" .. parzelle -- z. B. "Canyon_3"
	grube.BruchId = bruch.Id
	grube.Parzelle = parzelle
	grube.Bruch = bruch
	grube.Lagen = bruch.Lagen
	grube.Mitte = GameConfig.bruchMitte(bruch, parzelle)
	grube.original = nil -- Material jedes Würfels, Indizes [x][y][z] (y = 1 ist ganz unten)
	table.insert(Grube.alle, grube)
	return grube
end

-- In welcher Grube liegt dieser Punkt? (mit etwas Spielraum nach oben)
function Grube.finden(punkt)
	for _, grube in Grube.alle do
		if grube:enthaelt(punkt) then
			return grube
		end
	end
	return nil
end

-- Die Grube eines Steinbruchs in einer Parzelle
function Grube.von(bruchId, parzelle)
	for _, grube in Grube.alle do
		if grube.BruchId == bruchId and grube.Parzelle == parzelle then
			return grube
		end
	end
	return nil
end

function Grube.nachId(id)
	for _, grube in Grube.alle do
		if grube.Id == id then
			return grube
		end
	end
	return nil
end

-- Ordner für Leitern, die Spieler selbst aufstellen
function Grube.leiternOrdner()
	local ordner = workspace:FindFirstChild("Leitern")
	if not ordner then
		ordner = Instance.new("Folder")
		ordner.Name = "Leitern"
		ordner.Parent = workspace
	end
	return ordner
end

-- Wie groß ist das Loch? (ohne Wand)
function Grube:lochGroesse()
	return Vector3.new(self.Bruch.Breite, #self.Lagen * VOXEL, self.Bruch.Laenge)
end

-- Wie groß muss das Loch im Boden sein? (mit Wand rundherum)
function Grube:lochMitWand()
	return self:lochGroesse() + Vector3.new(WAND_DICKE * 2, 0, WAND_DICKE * 2)
end

function Grube:tiefe()
	return #self.Lagen * VOXEL
end

-- Der Bereich der Grube als Region3 (unten links bis oben rechts)
function Grube:bereich()
	local min, max = GameConfig.grubenEcken(self.Bruch, self.Parzelle)
	return Region3.new(min, max)
end

-- Liegt ein Punkt in der Grube? (mit etwas Spielraum nach oben)
function Grube:enthaelt(punkt)
	local min, max = GameConfig.grubenEcken(self.Bruch, self.Parzelle)
	return punkt.X >= min.X and punkt.X <= max.X and punkt.Z >= min.Z and punkt.Z <= max.Z and punkt.Y >= min.Y - 1 and punkt.Y <= max.Y + 2
end

-- Anzahl Würfel in jede Richtung
function Grube:anzahl()
	local loch = self:lochGroesse()
	return loch.X / VOXEL, #self.Lagen, loch.Z / VOXEL
end

-- Die Leiter-Schächte: alle vier Ecken und die Mitte jeder Wand.
-- Gibt eine Liste { x, z, richtungX, richtungZ } zurück (Richtung = zu welcher Wand die Leiter rückt).
function Grube:schaechte()
	local nx, _, nz = self:anzahl()
	local mx, mz = math.ceil(nx / 2), math.ceil(nz / 2)
	return {
		{ 1, 1, -1, -1 },
		{ nx, 1, 1, -1 },
		{ 1, nz, -1, 1 },
		{ nx, nz, 1, 1 },
		{ mx, 1, 0, -1 },
		{ mx, nz, 0, 1 },
		{ 1, mz, -1, 0 },
		{ nx, mz, 1, 0 },
	}
end

function Grube:istSchacht(x, z)
	for _, schacht in self:schaechte() do
		if schacht[1] == x and schacht[2] == z then
			return true
		end
	end
	return false
end

-- Würfelt aus, welches Material ein Stück der Lage bekommt.
local function materialAuswuerfeln(lage)
	local wurf = BauHelfer.zufall:NextNumber()
	local summe = 0
	for _, art in GameConfig.Steinarten do
		local chance = lage.Seltene[art.Id]
		if chance then
			summe += chance
			if wurf < summe then
				return art.Materialien[1]
			end
		end
	end
	return lage.Material
end

-- Füllt die ganze Grube mit Stein: Lage für Lage, Würfel für Würfel.
-- Die seltenen Steine werden jedes Mal neu ausgewürfelt, liegen also immer woanders.
-- Alles auf einmal mit WriteVoxels (viel schneller als jeden Würfel einzeln zu füllen).
function Grube:fuellen()
	local anzahlX, anzahlY, anzahlZ = self:anzahl()
	local materialien = {}
	local schreibMat, schreibFuell = {}, {}
	for x = 1, anzahlX do
		materialien[x] = {}
		schreibMat[x] = {}
		schreibFuell[x] = {}
		for y = 1, anzahlY do
			materialien[x][y] = {}
			schreibMat[x][y] = {}
			schreibFuell[x][y] = {}
			local lage = self.Lagen[anzahlY - y + 1] -- y = 1 ist ganz unten, Lage 1 ganz oben
			for z = 1, anzahlZ do
				-- In den Leiter-Schächten bleibt alles frei
				if self:istSchacht(x, z) then
					schreibMat[x][y][z] = Enum.Material.Air
					schreibFuell[x][y][z] = 0
				else
					local material = materialAuswuerfeln(lage)
					materialien[x][y][z] = material
					schreibMat[x][y][z] = material
					schreibFuell[x][y][z] = 1
				end
			end
		end
	end
	workspace.Terrain:WriteVoxels(self:bereich(), VOXEL, schreibMat, schreibFuell)
	self.original = materialien
end

-- Macht die Grube ganz leer (Luft)
function Grube:leeren()
	workspace.Terrain:FillRegion(self:bereich(), VOXEL, Enum.Material.Air)
end

-- So viel Stein (in Kubik-Studs) passt in die volle Grube
function Grube:steinVolumen()
	local nx, ny, nz = self:anzahl()
	local spalten = nx * nz - #self:schaechte()
	return spalten * ny * VOXEL ^ 3
end

-- Eine feste Leiter in einem Schacht, an die Wand gerückt
local function leiterBauen(position, hoehe, eltern)
	local leiter = Instance.new("TrussPart")
	leiter.Name = "Leiter"
	leiter.Size = Vector3.new(2, hoehe, 2)
	leiter.Position = position
	leiter.Anchored = true
	leiter.Color = Color3.fromRGB(120, 80, 45)
	leiter.Material = Enum.Material.Wood
	leiter.Parent = eltern
	return leiter
end

function Grube:bauen(eltern)
	local bruch = self.Bruch
	local mitte = self.Mitte
	local loch = self:lochGroesse()
	local tiefe = loch.Y
	local ordner = BauHelfer.neuerOrdner("Grube", eltern)
	local wandFarbe = bruch.Fels:Lerp(Color3.fromRGB(60, 58, 55), 0.4)

	-- Vier Felswände rund um das Loch (reichen bis knapp über den Felsboden)
	local wandHoehe = tiefe + 0.3
	local wandY = 0.3 - wandHoehe / 2
	for _, seite in { -1, 1 } do
		BauHelfer.neuesTeil(
			"Wand",
			Vector3.new(WAND_DICKE, wandHoehe, loch.Z + WAND_DICKE * 2),
			mitte + Vector3.new(seite * (loch.X + WAND_DICKE) / 2, wandY, 0),
			wandFarbe,
			Enum.Material.Slate,
			ordner
		)
		BauHelfer.neuesTeil(
			"Wand",
			Vector3.new(loch.X, wandHoehe, WAND_DICKE),
			mitte + Vector3.new(0, wandY, seite * (loch.Z + WAND_DICKE) / 2),
			wandFarbe,
			Enum.Material.Slate,
			ordner
		)
	end

	-- Ganz unten: Grundgestein, das man nicht abbauen kann (ist ein Part, kein Terrain)
	BauHelfer.neuesTeil(
		"Grundgestein",
		Vector3.new(loch.X + WAND_DICKE * 2, 1, loch.Z + WAND_DICKE * 2),
		mitte + Vector3.new(0, -tiefe - 0.5, 0),
		Color3.fromRGB(50, 48, 50),
		Enum.Material.Basalt,
		ordner
	)

	-- Farben der seltenen Steine einstellen (gilt für das ganze Terrain)
	for _, art in GameConfig.Steinarten do
		if art.Id ~= "Rohstein" then
			for _, material in art.Materialien do
				workspace.Terrain:SetMaterialColor(material, art.Farbe)
			end
		end
	end

	-- Schild über der Grube
	BauHelfer.neuesSchild(bruch.Name, mitte + Vector3.new(0, 12, 0), ordner)

	-- Die Grube mit Stein füllen
	self:fuellen()

	-- Leitern in den freien Schächten: Damit kommt man aus jeder Tiefe wieder raus.
	-- (Ein TrussPart ist in Roblox automatisch kletterbar.) Sie ragen oben 2 Studs raus.
	local leitern = BauHelfer.neuerOrdner("Leitern", ordner)
	for _, schacht in self:schaechte() do
		local x, z, rx, rz = schacht[1], schacht[2], schacht[3], schacht[4]
		local unten = self:voxelMitte(x, 1, z)
		local hoehe = tiefe + 2
		leiterBauen(Vector3.new(unten.X + rx, -tiefe + hoehe / 2, unten.Z + rz), hoehe, leitern)
	end

	-- Kontrolle im Ausgabe-Fenster: Ist die Grube wirklich gefüllt? (nur bei der ersten Parzelle)
	if self.Parzelle ~= 1 then
		return
	end
	local anzahlX, anzahlY, anzahlZ = self:anzahl()
	local _, fuellung = workspace.Terrain:ReadVoxels(self:bereich(), VOXEL)
	local volle = 0
	for x = 1, #fuellung do
		for y = 1, #fuellung[x] do
			for z = 1, #fuellung[x][y] do
				if fuellung[x][y][z] > 0 then
					volle += 1
				end
			end
		end
	end
	print(
		"[Server] Grube "
			.. bruch.Name
			.. " gefüllt: "
			.. volle
			.. " von "
			.. (anzahlX * anzahlZ - #self:schaechte()) * anzahlY
			.. " Stein-Würfeln"
	)

end

-- In welcher Lage (1 = oben) liegt diese Höhe?
function Grube:lageBei(y)
	local lage = math.floor(-y / VOXEL) + 1
	return math.clamp(lage, 1, #self.Lagen)
end

-- Mittelpunkt des Terrain-Würfels Nummer (x, y, z) in der Grube (x, y, z fangen bei 1 an)
function Grube:voxelMitte(x, y, z)
	local min = GameConfig.grubenEcken(self.Bruch, self.Parzelle)
	return min + Vector3.new(x - 0.5, y - 0.5, z - 0.5) * VOXEL
end

-- Einen Teil der Grube wieder in den Originalzustand bringen (nachwachsen lassen).
-- bereich muss am 4er-Raster ausgerichtet sein und in der Grube liegen.
function Grube:wiederherstellen(bereich)
	if not self.original then
		return
	end
	local grubeMin = GameConfig.grubenEcken(self.Bruch, self.Parzelle)
	local min = bereich.CFrame.Position - bereich.Size / 2
	-- Wo fängt der Bereich in der Grube an? (Index-Verschiebung)
	local ox = math.round((min.X - grubeMin.X) / VOXEL)
	local oy = math.round((min.Y - grubeMin.Y) / VOXEL)
	local oz = math.round((min.Z - grubeMin.Z) / VOXEL)
	local nx = math.round(bereich.Size.X / VOXEL)
	local ny = math.round(bereich.Size.Y / VOXEL)
	local nz = math.round(bereich.Size.Z / VOXEL)

	for x = ox + 1, ox + nx do
		for y = oy + 1, oy + ny do
			for z = oz + 1, oz + nz do
				local material = self.original[x] and self.original[x][y] and self.original[x][y][z]
				if material then
					workspace.Terrain:FillBlock(CFrame.new(self:voxelMitte(x, y, z)), Vector3.new(VOXEL, VOXEL, VOXEL), material)
				end
			end
		end
	end
end

-- Rechteck um eine Kugel, am 4er-Raster ausgerichtet und auf die Grube begrenzt.
function Grube:bereichUm(mitte, radius)
	local gMin, gMax = GameConfig.grubenEcken(self.Bruch, self.Parzelle)
	local r = Vector3.new(radius, radius, radius) + Vector3.new(VOXEL, VOXEL, VOXEL) -- etwas Rand
	local function rasterAb(v)
		return Vector3.new(math.floor(v.X / VOXEL) * VOXEL, math.floor(v.Y / VOXEL) * VOXEL, math.floor(v.Z / VOXEL) * VOXEL)
	end
	local function rasterAuf(v)
		return Vector3.new(math.ceil(v.X / VOXEL) * VOXEL, math.ceil(v.Y / VOXEL) * VOXEL, math.ceil(v.Z / VOXEL) * VOXEL)
	end
	local min = rasterAb((mitte - r):Max(gMin))
	local max = rasterAuf((mitte + r):Min(gMax))
	return Region3.new(min, max)
end

return Grube
