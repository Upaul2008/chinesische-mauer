-- Grube: ein Loch im Steinbruch, gefüllt mit Stein aus Roblox-Terrain.
-- Wird von MapSetup aufgerufen: Grube.bauen(steinbruchOrdner)
--
-- Warum Terrain und keine Parts? Terrain kann man "weich" weggraben: Ein Klick schneidet
-- eine runde Kuhle hinein (siehe src/server/Abbau.server.luau).
--
-- Wie die Grube aussieht, steht in GameConfig.Grube (Größe, Lagen, seltene Steine).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local BauHelfer = require(script.Parent.BauHelfer)

local Grube = {}

local VOXEL = 4 -- Terrain-Würfel sind immer 4 Studs groß
local WAND_DICKE = 0.5 -- so dick ist die Felswand rund um die Grube

-- Wie groß ist das Loch? (ohne Wand)
function Grube.lochGroesse()
	local g = GameConfig.Grube
	return Vector3.new(g.Breite, #g.Lagen * VOXEL, g.Laenge)
end

-- Wie groß muss das Loch im Boden sein? (mit Wand rundherum)
function Grube.lochMitWand()
	return Grube.lochGroesse() + Vector3.new(WAND_DICKE * 2, 0, WAND_DICKE * 2)
end

-- Der Bereich der Grube als Region3 (unten links bis oben rechts)
function Grube.bereich()
	local mitte = GameConfig.Zonen.Steinbruch.Position
	local loch = Grube.lochGroesse()
	local min = Vector3.new(mitte.X - loch.X / 2, -loch.Y, mitte.Z - loch.Z / 2)
	local max = Vector3.new(mitte.X + loch.X / 2, 0, mitte.Z + loch.Z / 2)
	return Region3.new(min, max)
end

-- Liegt ein Punkt in der Grube? (mit etwas Spielraum nach oben)
function Grube.enthaelt(punkt)
	local bereich = Grube.bereich()
	local min = bereich.CFrame.Position - bereich.Size / 2
	local max = bereich.CFrame.Position + bereich.Size / 2
	return punkt.X >= min.X and punkt.X <= max.X and punkt.Z >= min.Z and punkt.Z <= max.Z and punkt.Y >= min.Y - 1 and punkt.Y <= max.Y + 2
end

-- Der Originalzustand der Grube (welches Material wo liegt).
-- Damit lässt Abbau.server.luau abgegrabene Stellen wieder nachwachsen.
Grube.original = nil -- Material jedes Würfels, Indizes [x][y][z] (y = 1 ist ganz unten)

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
function Grube.fuellen()
	local g = GameConfig.Grube
	local loch = Grube.lochGroesse()
	local anzahlX = loch.X / VOXEL
	local anzahlY = #g.Lagen
	local anzahlZ = loch.Z / VOXEL
	local materialien = {}
	for x = 1, anzahlX do
		materialien[x] = {}
		for y = 1, anzahlY do
			materialien[x][y] = {}
			local lage = g.Lagen[anzahlY - y + 1] -- y = 1 ist ganz unten, Lage 1 ganz oben
			for z = 1, anzahlZ do
				-- In der Ecke (1, 1) bleibt ein Schacht frei, darin steht die Leiter
				if x == 1 and z == 1 then
					continue
				end
				local material = materialAuswuerfeln(lage)
				materialien[x][y][z] = material
				workspace.Terrain:FillBlock(CFrame.new(Grube.voxelMitte(x, y, z)), Vector3.new(VOXEL, VOXEL, VOXEL), material)
			end
		end
	end
	Grube.original = materialien
end

-- So viel Stein (in Kubik-Studs) passt in die volle Grube
function Grube.steinVolumen()
	local loch = Grube.lochGroesse()
	local spalten = (loch.X / VOXEL) * (loch.Z / VOXEL) - 1 -- ohne den Leiter-Schacht
	return spalten * #GameConfig.Grube.Lagen * VOXEL ^ 3
end

function Grube.bauen(eltern)
	local g = GameConfig.Grube
	local mitte = GameConfig.Zonen.Steinbruch.Position
	local loch = Grube.lochGroesse()
	local tiefe = loch.Y
	local ordner = BauHelfer.neuerOrdner("Grube", eltern)
	local wandFarbe = Color3.fromRGB(95, 90, 85)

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

	-- Die Grube mit Stein füllen
	Grube.fuellen()
	local anzahlX = loch.X / VOXEL
	local anzahlY = #g.Lagen
	local anzahlZ = loch.Z / VOXEL

	-- Leiter im freien Schacht in der Ecke: Damit kommt man aus der tiefen Grube wieder raus.
	-- (Ein TrussPart ist in Roblox automatisch kletterbar.)
	local schacht = Grube.voxelMitte(1, 1, 1)
	local leiter = Instance.new("TrussPart")
	leiter.Name = "Leiter"
	leiter.Size = Vector3.new(2, tiefe + 2, 2)
	leiter.Position = Vector3.new(schacht.X - 1, -tiefe + (tiefe + 2) / 2, schacht.Z - 1) -- an der Wand, ragt oben etwas raus
	leiter.Anchored = true
	leiter.Color = Color3.fromRGB(120, 80, 45)
	leiter.Material = Enum.Material.Wood
	leiter.Parent = ordner

	-- Kontrolle im Ausgabe-Fenster: Ist die Grube wirklich gefüllt?
	local _, fuellung = workspace.Terrain:ReadVoxels(Grube.bereich(), VOXEL)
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
	print("[Server] Grube gefüllt: " .. volle .. " von " .. anzahlX * anzahlY * anzahlZ - anzahlY .. " Stein-Würfeln")

	-- Schild über der Grube
	BauHelfer.neuesSchild("Grube", mitte + Vector3.new(0, 12, 0), ordner)
end

-- In welcher Lage (1 = oben) liegt diese Höhe?
function Grube.lageBei(y)
	local lage = math.floor(-y / VOXEL) + 1
	return math.clamp(lage, 1, #GameConfig.Grube.Lagen)
end

-- Mittelpunkt des Terrain-Würfels Nummer (x, y, z) in der Grube (x, y, z fangen bei 1 an)
function Grube.voxelMitte(x, y, z)
	local grube = Grube.bereich()
	local min = grube.CFrame.Position - grube.Size / 2
	return min + Vector3.new(x - 0.5, y - 0.5, z - 0.5) * VOXEL
end

-- Einen Teil der Grube wieder in den Originalzustand bringen (nachwachsen lassen).
-- bereich muss am 4er-Raster ausgerichtet sein und in der Grube liegen.
function Grube.wiederherstellen(bereich)
	if not Grube.original then
		return
	end
	local grube = Grube.bereich()
	local grubeMin = grube.CFrame.Position - grube.Size / 2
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
				local material = Grube.original[x] and Grube.original[x][y] and Grube.original[x][y][z]
				if material then
					workspace.Terrain:FillBlock(CFrame.new(Grube.voxelMitte(x, y, z)), Vector3.new(VOXEL, VOXEL, VOXEL), material)
				end
			end
		end
	end
end

-- Rechteck um eine Kugel, am 4er-Raster ausgerichtet und auf die Grube begrenzt.
function Grube.bereichUm(mitte, radius)
	local grube = Grube.bereich()
	local gMin = grube.CFrame.Position - grube.Size / 2
	local gMax = grube.CFrame.Position + grube.Size / 2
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
