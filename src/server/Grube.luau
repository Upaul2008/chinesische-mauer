-- Grube: ein Loch im Steinbruch, gefüllt mit Steinblöcken zum Abbauen.
-- Wird von MapSetup aufgerufen: Grube.bauen(steinbruchOrdner)
--
-- Wie die Grube aussieht, steht in GameConfig.Grube (Größe, Tiefe, Blockgröße).
-- Was beim Abbauen passiert, steht in src/server/Abbau.server.luau.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local BauHelfer = require(script.Parent.BauHelfer)

local Grube = {}

local WAND_DICKE = 0.5 -- so dick ist die Felswand rund um die Grube

-- Wie groß ist das Loch? (ohne Wand) Die runde Grube sitzt in einem quadratischen Loch,
-- die Ecken außerhalb des Kreises werden mit festem Fels aufgefüllt.
function Grube.lochGroesse()
	local g = GameConfig.Grube
	local durchmesser = g.Radius * 2 * g.BlockGroesse
	return Vector3.new(durchmesser, #g.Lagen * g.BlockGroesse, durchmesser)
end

-- Wie groß muss das Loch im Boden sein? (mit Wand rundherum)
function Grube.lochMitWand()
	return Grube.lochGroesse() + Vector3.new(WAND_DICKE * 2, 0, WAND_DICKE * 2)
end

-- Würfelt aus, aus welcher Steinart ein Block in dieser Lage ist.
local function steinartAuswuerfeln(lage)
	local wurf = BauHelfer.zufall:NextNumber()
	local summe = 0
	for _, art in GameConfig.Steinarten do
		local chance = lage.Seltene[art.Id]
		if chance then
			summe += chance
			if wurf < summe then
				return art
			end
		end
	end
	return GameConfig.steinart("Rohstein")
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

	-- Ganz unten: Grundgestein, das man nicht abbauen kann
	BauHelfer.neuesTeil(
		"Grundgestein",
		Vector3.new(loch.X + WAND_DICKE * 2, 1, loch.Z + WAND_DICKE * 2),
		mitte + Vector3.new(0, -tiefe - 0.5, 0),
		Color3.fromRGB(50, 48, 50),
		Enum.Material.Basalt,
		ordner
	)

	local b = g.BlockGroesse

	-- Liegt der Platz (ix, iz) innerhalb des Kreises?
	local function imKreis(ix, iz)
		local dx = ix - 0.5 - g.Radius
		local dz = iz - 0.5 - g.Radius
		return dx * dx + dz * dz <= g.Radius * g.Radius
	end

	-- Fester Fels in den Ecken außerhalb des Kreises (kann man nicht abbauen).
	-- Er reicht bis zur Höhe des Felsbodens, so sieht die Grube von oben rund aus.
	local felsOrdner = BauHelfer.neuerOrdner("Fels", ordner)
	for ix = 1, g.Radius * 2 do
		for iz = 1, g.Radius * 2 do
			if not imKreis(ix, iz) then
				BauHelfer.neuesTeil(
					"Fels",
					Vector3.new(b, tiefe + 0.3, b),
					mitte + Vector3.new(-loch.X / 2 + (ix - 0.5) * b, 0.3 - (tiefe + 0.3) / 2, -loch.Z / 2 + (iz - 0.5) * b),
					Color3.fromRGB(110, 108, 104),
					Enum.Material.Slate,
					felsOrdner
				)
			end
		end
	end

	-- Die Steinblöcke, Lage für Lage
	local blockOrdner = BauHelfer.neuerOrdner("Bloecke", ordner)
	for ebene, lage in g.Lagen do
		for ix = 1, g.Radius * 2 do
			for iz = 1, g.Radius * 2 do
				if not imKreis(ix, iz) then
					continue -- außerhalb des Kreises: dort steht fester Fels (siehe unten)
				end
				local position = mitte
					+ Vector3.new(
						-loch.X / 2 + (ix - 0.5) * b,
						-(ebene - 0.5) * b, -- Lage 1 schließt oben mit dem Boden ab
						-loch.Z / 2 + (iz - 0.5) * b
					)
				local art = steinartAuswuerfeln(lage)

				-- Normaler Rohstein wird nach unten dunkler. Jeder Block bekommt außerdem
				-- eine leicht andere Farbe, damit es natürlicher aussieht.
				local helligkeit = BauHelfer.zufall:NextNumber(-0.05, 0.05)
				if art.Id == "Rohstein" then
					helligkeit -= lage.Abdunkeln
				end
				local farbe = Color3.new(
					math.clamp(art.Farbe.R + helligkeit, 0, 1),
					math.clamp(art.Farbe.G + helligkeit, 0, 1),
					math.clamp(art.Farbe.B + helligkeit, 0, 1)
				)
				local block = BauHelfer.neuesTeil(art.Name, Vector3.new(b, b, b), position, farbe, art.Material, blockOrdner)
				block:SetAttribute("Ebene", ebene)
				block:SetAttribute("Steinart", art.Id)

				-- Klick-Erkennung: Der Mauszeiger wird zur Hand, wenn man auf den Block zeigt.
				local klick = Instance.new("ClickDetector")
				klick.MaxActivationDistance = GameConfig.Abbau.Reichweite
				klick.Parent = block

				CollectionService:AddTag(block, GameConfig.Tags.Steinvorkommen)
			end
		end
	end

	-- Schild über der Grube
	BauHelfer.neuesSchild("Grube", mitte + Vector3.new(0, 12, 0), ordner)
end

return Grube
