-- BauHelfer: kleine Werkzeuge, mit denen die Karten-Skripte Teile bauen.
-- Wird von MapSetup und Stadt benutzt.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local BauHelfer = {}

-- Alles, was diesen Tag hat, zählt beim Fahren als Straße (dort fährt man schneller, siehe GameConfig.Fahren)
BauHelfer.STRASSEN_TAG = GameConfig.Tags.Strasse
function BauHelfer.alsStrasse(teil)
	CollectionService:AddTag(teil, BauHelfer.STRASSEN_TAG)
	return teil
end

-- Feste Zufallszahlen: Die Karte sieht bei jedem Start gleich aus.
-- Wenn du hier eine andere Zahl einträgst, wird alles anders verteilt.
BauHelfer.zufall = Random.new(42)

-- Erstellt ein festes (verankertes) Teil mit Größe, Position, Farbe und Material.
function BauHelfer.neuesTeil(name, groesse, position, farbe, material, eltern)
	local teil = Instance.new("Part")
	teil.Name = name
	teil.Size = groesse
	teil.Position = position
	teil.Color = farbe
	teil.Material = material
	teil.Anchored = true -- fällt nicht runter
	teil.TopSurface = Enum.SurfaceType.Smooth
	teil.BottomSurface = Enum.SurfaceType.Smooth
	teil.Parent = eltern
	return teil
end

-- Erstellt eine flache Platte mit einem rechteckigen Loch in der Mitte (z. B. Boden mit Grube).
-- Die Platte wird aus bis zu vier Teilen rund um das Loch zusammengesetzt.
-- mitte/groesse = die ganze Platte, lochMitte/lochGroesse = das Loch (nur X und Z zählen).
function BauHelfer.platteMitLoch(name, mitte, groesse, lochMitte, lochGroesse, farbe, material, eltern)
	local x0, x1 = mitte.X - groesse.X / 2, mitte.X + groesse.X / 2
	local z0, z1 = mitte.Z - groesse.Z / 2, mitte.Z + groesse.Z / 2
	local lx0, lx1 = lochMitte.X - lochGroesse.X / 2, lochMitte.X + lochGroesse.X / 2
	local lz0, lz1 = lochMitte.Z - lochGroesse.Z / 2, lochMitte.Z + lochGroesse.Z / 2

	local function stueck(vonX, bisX, vonZ, bisZ)
		if bisX - vonX <= 0 or bisZ - vonZ <= 0 then
			return -- dieses Stück wäre leer
		end
		BauHelfer.neuesTeil(
			name,
			Vector3.new(bisX - vonX, groesse.Y, bisZ - vonZ),
			Vector3.new((vonX + bisX) / 2, mitte.Y, (vonZ + bisZ) / 2),
			farbe,
			material,
			eltern
		)
	end

	stueck(x0, lx0, z0, z1) -- westlich vom Loch
	stueck(lx1, x1, z0, z1) -- östlich vom Loch
	stueck(lx0, lx1, z0, lz0) -- nördlich vom Loch
	stueck(lx0, lx1, lz1, z1) -- südlich vom Loch
end

-- Wie platteMitLoch, aber mit mehreren Löchern. loecher = Liste von { Mitte = Vector3, Groesse = Vector3 }.
-- Die Platte wird in Streifen (entlang X) zerschnitten, jeder Streifen in Stücke zwischen den Löchern.
-- Die Löcher dürfen sich nicht überlappen.
function BauHelfer.platteMitLoechern(name, mitte, groesse, loecher, farbe, material, eltern)
	local x0, x1 = mitte.X - groesse.X / 2, mitte.X + groesse.X / 2
	local z0, z1 = mitte.Z - groesse.Z / 2, mitte.Z + groesse.Z / 2

	-- Alle X-Kanten der Löcher sind Schnittstellen der Streifen
	local schnitte = { x0, x1 }
	for _, loch in loecher do
		table.insert(schnitte, math.clamp(loch.Mitte.X - loch.Groesse.X / 2, x0, x1))
		table.insert(schnitte, math.clamp(loch.Mitte.X + loch.Groesse.X / 2, x0, x1))
	end
	table.sort(schnitte)

	for i = 1, #schnitte - 1 do
		local vonX, bisX = schnitte[i], schnitte[i + 1]
		if bisX - vonX > 0.01 then
			-- Welche Löcher liegen in diesem Streifen? (nach Z sortiert)
			local imStreifen = {}
			local streifenMitte = (vonX + bisX) / 2
			for _, loch in loecher do
				if math.abs(streifenMitte - loch.Mitte.X) < loch.Groesse.X / 2 then
					table.insert(imStreifen, { loch.Mitte.Z - loch.Groesse.Z / 2, loch.Mitte.Z + loch.Groesse.Z / 2 })
				end
			end
			table.sort(imStreifen, function(a, b)
				return a[1] < b[1]
			end)
			local vonZ = z0
			for _, luecke in imStreifen do
				if luecke[1] - vonZ > 0.01 then
					BauHelfer.neuesTeil(
						name,
						Vector3.new(bisX - vonX, groesse.Y, luecke[1] - vonZ),
						Vector3.new(streifenMitte, mitte.Y, (vonZ + luecke[1]) / 2),
						farbe,
						material,
						eltern
					)
				end
				vonZ = math.max(vonZ, luecke[2])
			end
			if z1 - vonZ > 0.01 then
				BauHelfer.neuesTeil(
					name,
					Vector3.new(bisX - vonX, groesse.Y, z1 - vonZ),
					Vector3.new(streifenMitte, mitte.Y, (vonZ + z1) / 2),
					farbe,
					material,
					eltern
				)
			end
		end
	end
end

-- Erstellt einen Ordner, damit im Explorer alles ordentlich sortiert ist.
function BauHelfer.neuerOrdner(name, eltern)
	local ordner = Instance.new("Folder")
	ordner.Name = name
	ordner.Parent = eltern
	return ordner
end

-- Erstellt ein schwebendes Namensschild an einer Stelle.
function BauHelfer.neuesSchild(text, position, eltern)
	-- Unsichtbares Teil, an dem das Schild hängt
	local halter = BauHelfer.neuesTeil("Schild", Vector3.new(1, 1, 1), position, Color3.new(1, 1, 1), Enum.Material.Plastic, eltern)
	halter.Transparency = 1
	halter.CanCollide = false

	local schild = Instance.new("BillboardGui")
	schild.Size = UDim2.fromScale(16, 4) -- Größe in Studs
	schild.MaxDistance = 300
	schild.Parent = halter

	local beschriftung = Instance.new("TextLabel")
	beschriftung.Size = UDim2.fromScale(1, 1)
	beschriftung.BackgroundTransparency = 1
	beschriftung.Text = text
	beschriftung.TextScaled = true
	beschriftung.Font = Enum.Font.GothamBold
	beschriftung.TextColor3 = Color3.new(1, 1, 1)
	beschriftung.TextStrokeTransparency = 0 -- schwarzer Rand, damit man es gut lesen kann
	beschriftung.Parent = schild
end

-- Wählt einen zufälligen Eintrag aus einer Liste
function BauHelfer.zufallsAuswahl(liste)
	return liste[BauHelfer.zufall:NextInteger(1, #liste)]
end

-- Ein Stück Straße: gepflasterte Steinstraße wie im alten China (14. Jahrhundert),
-- mit etwas dunkleren Randsteinen links und rechts.
-- mitte = Mittelpunkt, laenge = wie lang, entlangX = true für Ost-West, false für Nord-Süd.
function BauHelfer.strasse(mitte, laenge, breite, entlangX, eltern)
	local groesse = if entlangX then Vector3.new(laenge, 0.2, breite) else Vector3.new(breite, 0.2, laenge)
	BauHelfer.alsStrasse(BauHelfer.neuesTeil("Pflaster", groesse, Vector3.new(mitte.X, 0.1, mitte.Z), Color3.fromRGB(150, 140, 125), Enum.Material.Cobblestone, eltern))

	-- Randsteine (man kann darüberlaufen und -fahren)
	for _, seite in { -1, 1 } do
		local versatz = seite * (breite / 2 - 0.5)
		local position = if entlangX
			then Vector3.new(mitte.X, 0.12, mitte.Z + versatz)
			else Vector3.new(mitte.X + versatz, 0.12, mitte.Z)
		local randGroesse = if entlangX then Vector3.new(laenge, 0.2, 1) else Vector3.new(1, 0.2, laenge)
		local rand = BauHelfer.neuesTeil("Randstein", randGroesse, position, Color3.fromRGB(115, 108, 98), Enum.Material.Slate, eltern)
		rand.CanCollide = false
		BauHelfer.alsStrasse(rand)
	end
end

-- Schräge Straße von "von" nach "bis" (nur X und Z zählen), z. B. für die Landstraßen.
-- hoehe = Oberkante des Pflasters (etwas unter 0.2, damit es dort, wo es auf einer anderen Straße
-- liegt, nicht flimmert). ohneRandVon/ohneRandBis = so viele Studs am Anfang/Ende ohne Randsteine
-- (an Kreuzungen sollen keine Randsteine quer über die andere Straße laufen).
function BauHelfer.schraegeStrasse(von, bis, breite, hoehe, eltern, ohneRandVon, ohneRandBis)
	von = Vector3.new(von.X, 0, von.Z)
	bis = Vector3.new(bis.X, 0, bis.Z)
	local laenge = (bis - von).Magnitude
	local richtung = CFrame.lookAt(von, bis) -- vorne (-Z) zeigt von "von" nach "bis"
	local pflaster = BauHelfer.neuesTeil("Pflaster", Vector3.new(breite, 0.2, laenge), Vector3.zero, Color3.fromRGB(150, 140, 125), Enum.Material.Cobblestone, eltern)
	pflaster.CFrame = richtung * CFrame.new(0, hoehe - 0.1, -laenge / 2)
	BauHelfer.alsStrasse(pflaster)
	local randVon, randBis = ohneRandVon or 0, ohneRandBis or 0
	local randLaenge = laenge - randVon - randBis
	if randLaenge > 1 then
		for _, seite in { -1, 1 } do
			local rand = BauHelfer.neuesTeil("Randstein", Vector3.new(1, 0.2, randLaenge), Vector3.zero, Color3.fromRGB(115, 108, 98), Enum.Material.Slate, eltern)
			rand.CFrame = richtung * CFrame.new(seite * (breite / 2 - 0.5), hoehe - 0.08, -(randVon + randLaenge / 2))
			rand.CanCollide = false
			BauHelfer.alsStrasse(rand)
		end
	end
	return pflaster
end

-- Runder gepflasterter Platz (an Knicken und Kreuzungen der Landstraßen, damit keine Lücken bleiben)
function BauHelfer.rundePflasterflaeche(mitte, durchmesser, hoehe, eltern)
	local platz = BauHelfer.neuesTeil("Pflaster", Vector3.new(0.2, durchmesser, durchmesser), Vector3.zero, Color3.fromRGB(150, 140, 125), Enum.Material.Cobblestone, eltern)
	platz.Shape = Enum.PartType.Cylinder
	platz.CFrame = CFrame.new(mitte.X, hoehe - 0.1, mitte.Z) * CFrame.Angles(0, 0, math.rad(90))
	BauHelfer.alsStrasse(platz)
	return platz
end

return BauHelfer
