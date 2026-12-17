-- Werkstatt: baut das Haus auf dem Stadtplatz, in dem Steine zu Ziegeln werden.
--
-- In jeder Ecke steht eine Station (siehe GameConfig.Werkstatt.Stationen):
--   1. Schmelzofen       (Nordwest) mit Blasebalg und Schornstein
--   2. Formpresse        (Nordost)  mit Pressplatte, die herunterfährt
--   3. Kühlbecken        (Südost)   ein Wasserbecken, aus dem Dampf steigt
--   4. Veredelungstisch  (Südwest)  mit Schleifrad (Polieren) und Zauberkreis (Verzaubern)
-- Die Tür ist in der Mitte der Südwand, zur Hauptstraße hin.
--
-- Jede Station ist ein Model mit dem Tag "Werkbank" und dem Attribut "Station" (z. B. "Ofen").
-- Ihr PrimaryPart heißt "Bedienung": ein unsichtbarer Block vor der Station, an dem
-- Verarbeitung.server.luau den Knopf "Benutzen" (E) anbringt.
--
-- Die Teile, die sich bewegen oder leuchten (Glut, Blasebalg, Pressplatte, Wasser, Schleifrad,
-- Zauberkreis ...), haben feste Namen. src/client/WerkstattEffekte.client.luau sucht sie
-- über diese Namen und lässt sie tanzen. Wer hier einen Namen ändert, muss ihn dort auch ändern.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local BauHelfer = require(script.Parent.BauHelfer)

local Werkstatt = {}

local BODEN = 0.3 -- Oberkante des Holzbodens

-- Ein festes Teil an einer bestimmten Stelle (mit Drehung)
local function teil(name, groesse, cframe, farbe, material, eltern)
	local t = Instance.new("Part")
	t.Name = name
	t.Size = groesse
	t.CFrame = cframe
	t.Color = farbe
	t.Material = material
	t.Anchored = true
	t.TopSurface = Enum.SurfaceType.Smooth
	t.BottomSurface = Enum.SurfaceType.Smooth
	t.Parent = eltern
	return t
end

-- Ein Teil, das nur zum Anschauen da ist (man läuft durch, die Maus zeigt durch)
local function deko(t)
	t.CanCollide = false
	t.CanQuery = false
	t.CanTouch = false
	return t
end

local function partikel(name, eltern, einstellungen)
	local p = Instance.new("ParticleEmitter")
	p.Name = name
	p.Rate = 0 -- der Client schaltet sie an und aus
	for eigenschaft, wert in einstellungen do
		p[eigenschaft] = wert
	end
	p.Parent = eltern
	return p
end

local function licht(eltern, farbe, reichweite, helligkeit)
	local l = Instance.new("PointLight")
	l.Name = "Licht"
	l.Color = farbe
	l.Range = reichweite
	l.Brightness = helligkeit * 0.55 -- gedämpft, innen war es zu grell
	l.Shadows = true
	l.Parent = eltern
	return l
end

-- Nummer und Name schweben über jeder Station, z. B. "1  Schmelzofen"
local function stationsSchild(station, position, eltern)
	local halter = deko(teil("Schild", Vector3.new(1, 1, 1), CFrame.new(position), Color3.new(1, 1, 1), Enum.Material.Plastic, eltern))
	halter.Transparency = 1
	local schild = Instance.new("BillboardGui")
	schild.Name = "Schild"
	schild.Size = UDim2.fromScale(9, 2)
	schild.MaxDistance = 70
	schild.Parent = halter
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Text = station.Nummer .. "  " .. station.Name
	text.TextScaled = true
	text.Font = Enum.Font.GothamBold
	text.TextColor3 = station.Farbe:Lerp(Color3.new(1, 1, 1), 0.5)
	text.TextStrokeTransparency = 0
	text.Parent = schild
end

----------------------------------------------------------------------
-- Die vier Stationen. "cf" steht in der Ecke und schaut zur Mitte des Raums:
-- Alles mit negativem Z liegt vorne (zum Spieler hin), positives Z hinten in der Ecke.
----------------------------------------------------------------------

local HOLZ = Color3.fromRGB(120, 80, 45)
local EISEN = Color3.fromRGB(70, 72, 78)
local GLUT = Color3.fromRGB(255, 120, 40)

local function ofenBauen(m, cf)
	local ziegelrot = Color3.fromRGB(140, 70, 50)
	teil("Sockel", Vector3.new(8, 1, 6), cf * CFrame.new(0, BODEN + 0.5, 1.5), Color3.fromRGB(90, 85, 80), Enum.Material.Cobblestone, m)
	teil("Koerper", Vector3.new(7, 6, 5), cf * CFrame.new(0, BODEN + 4, 1.5), ziegelrot, Enum.Material.Brick, m)
	teil("Kuppel", Vector3.new(5.5, 1.5, 4), cf * CFrame.new(0, BODEN + 7.75, 1.5), ziegelrot, Enum.Material.Brick, m)
	teil("Schornstein", Vector3.new(2, 12, 2), cf * CFrame.new(0, BODEN + 14, 2), ziegelrot, Enum.Material.Brick, m)

	-- Die Öffnung des Ofens: glüht, brennt und sprüht Funken
	local glut = deko(teil("Glut", Vector3.new(3.2, 2.6, 0.3), cf * CFrame.new(0, BODEN + 3.2, -1.1), GLUT, Enum.Material.Neon, m))
	licht(glut, GLUT, 14, 1)
	local feuer = Instance.new("Fire")
	feuer.Name = "Feuer"
	feuer.Size = 3
	feuer.Heat = 5
	feuer.Color = Color3.fromRGB(255, 140, 40)
	feuer.SecondaryColor = Color3.fromRGB(255, 60, 20)
	feuer.Enabled = false
	feuer.Parent = glut
	partikel("Funken", glut, {
		Color = ColorSequence.new(Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 80, 20)),
		LightEmission = 1,
		Size = NumberSequence.new(0.25, 0),
		Lifetime = NumberRange.new(0.6, 1.2),
		Speed = NumberRange.new(4, 9),
		SpreadAngle = Vector2.new(35, 35),
		Acceleration = Vector3.new(0, -8, 0),
		EmissionDirection = Enum.NormalId.Front,
	})

	-- Der Stein im Ofen (glüht immer mehr, je weiter er geschmolzen ist)
	local stein = deko(teil("Stein", Vector3.new(1.4, 1.4, 1.4), cf * CFrame.new(0, BODEN + 2.6, -1.4), Color3.fromRGB(150, 145, 135), Enum.Material.Slate, m))
	stein.Transparency = 1

	-- Rauch aus dem Schornstein (über dem Dach)
	local rauch = deko(teil("Rauchquelle", Vector3.new(1.5, 0.2, 1.5), cf * CFrame.new(0, BODEN + 20.2, 2), Color3.new(0, 0, 0), Enum.Material.Plastic, m))
	rauch.Transparency = 1
	partikel("Rauch", rauch, {
		Color = ColorSequence.new(Color3.fromRGB(90, 90, 90), Color3.fromRGB(200, 200, 200)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 5) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(3, 5),
		Speed = NumberRange.new(3, 5),
		SpreadAngle = Vector2.new(15, 15),
		Acceleration = Vector3.new(1.5, 1, 0),
		RotSpeed = NumberRange.new(-30, 30),
		EmissionDirection = Enum.NormalId.Top,
	})

	-- Der Blasebalg links neben dem Ofen: zwei Holzbretter mit Leder dazwischen
	local bx = -5.6
	teil("Bock", Vector3.new(2.4, 1.2, 3.4), cf * CFrame.new(bx, BODEN + 0.6, -0.5), HOLZ, Enum.Material.Wood, m)
	teil("BlasebalgUnten", Vector3.new(2.4, 0.3, 3.4), cf * CFrame.new(bx, BODEN + 1.35, -0.5), HOLZ, Enum.Material.WoodPlanks, m)
	deko(teil("BlasebalgLeder", Vector3.new(2.1, 1.4, 3), cf * CFrame.new(bx, BODEN + 2.2, -0.5), Color3.fromRGB(110, 70, 40), Enum.Material.Fabric, m))
	deko(teil("BlasebalgOben", Vector3.new(2.4, 0.3, 3.4), cf * CFrame.new(bx, BODEN + 3.05, -0.5), HOLZ, Enum.Material.WoodPlanks, m))
	deko(teil("BlasebalgGriff", Vector3.new(0.4, 0.4, 1.6), cf * CFrame.new(bx, BODEN + 3.05, -2.9), HOLZ, Enum.Material.Wood, m))
	local duese = teil("Duese", Vector3.new(0.6, 0.6, 2.6), cf * CFrame.new(bx + 1.9, BODEN + 2.2, 1.2) * CFrame.Angles(0, math.rad(-35), 0), EISEN, Enum.Material.Metal, m)
	partikel("Luft", duese, {
		Color = ColorSequence.new(Color3.fromRGB(255, 230, 200)),
		Transparency = NumberSequence.new(0.6, 1),
		Size = NumberSequence.new(0.3, 1.2),
		Lifetime = NumberRange.new(0.3, 0.5),
		Speed = NumberRange.new(8, 12),
		SpreadAngle = Vector2.new(10, 10),
		EmissionDirection = Enum.NormalId.Back,
	})

	-- Ein Kohlehaufen und Werkzeug an der Seite
	teil("Kohle", Vector3.new(2.5, 1, 2.5), cf * CFrame.new(5, BODEN + 0.5, 0), Color3.fromRGB(30, 30, 32), Enum.Material.Slate, m)
	teil("Zange", Vector3.new(0.3, 3, 0.3), cf * CFrame.new(4.4, BODEN + 2.5, 2.6) * CFrame.Angles(0, 0, math.rad(15)), EISEN, Enum.Material.Metal, m)
end

local function presseBauen(m, cf)
	teil("Tisch", Vector3.new(6, 3, 4.5), cf * CFrame.new(0, BODEN + 1.5, 0.5), EISEN, Enum.Material.DiamondPlate, m)
	teil("Form", Vector3.new(3, 0.8, 3.6), cf * CFrame.new(0, BODEN + 3.4, 0.5), Color3.fromRGB(45, 45, 50), Enum.Material.Metal, m)
	-- Der glühende Ziegel in der Form
	local ziegel = deko(teil("Ziegel", Vector3.new(1.4, 0.7, 2.6), cf * CFrame.new(0, BODEN + 4.15, 0.5), GLUT, Enum.Material.Neon, m))
	ziegel.Transparency = 1
	licht(ziegel, GLUT, 8, 0)
	partikel("Funken", ziegel, {
		Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 100, 30)),
		LightEmission = 1,
		Size = NumberSequence.new(0.2, 0),
		Lifetime = NumberRange.new(0.3, 0.7),
		Speed = NumberRange.new(6, 12),
		SpreadAngle = Vector2.new(80, 80),
		Acceleration = Vector3.new(0, -20, 0),
		EmissionDirection = Enum.NormalId.Top,
	})
	partikel("Dampf", ziegel, {
		Color = ColorSequence.new(Color3.fromRGB(230, 230, 230)),
		Transparency = NumberSequence.new(0.4, 1),
		Size = NumberSequence.new(0.8, 3),
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(2, 4),
		SpreadAngle = Vector2.new(40, 40),
		EmissionDirection = Enum.NormalId.Top,
	})

	-- Zwei Säulen, ein Querbalken und die Pressplatte, die herunterfährt
	for _, x in { -2.6, 2.6 } do
		teil("Saeule", Vector3.new(0.8, 11, 0.8), cf * CFrame.new(x, BODEN + 8.5, 0.5), EISEN, Enum.Material.Metal, m)
	end
	teil("Balken", Vector3.new(6.6, 1.2, 1.6), cf * CFrame.new(0, BODEN + 14.4, 0.5), EISEN, Enum.Material.Metal, m)
	deko(teil("Spindel", Vector3.new(0.6, 4.5, 0.6), cf * CFrame.new(0, BODEN + 11.6, 0.5), Color3.fromRGB(160, 160, 165), Enum.Material.Metal, m))
	deko(teil("Pressplatte", Vector3.new(3.4, 0.9, 3.8), cf * CFrame.new(0, BODEN + 9, 0.5), Color3.fromRGB(110, 110, 160), Enum.Material.Metal, m))
	-- Handrad oben: dreht sich beim Pressen
	deko(teil("Handrad", Vector3.new(0.3, 3, 3), cf * CFrame.new(0, BODEN + 15.5, 0.5) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(170, 60, 50), Enum.Material.Metal, m)).Shape = Enum.PartType.Cylinder

	-- Ein Stapel fertiger Formen als Deko
	teil("Formenstapel", Vector3.new(2, 1.6, 2.6), cf * CFrame.new(-5, BODEN + 0.8, 1), Color3.fromRGB(55, 55, 60), Enum.Material.Metal, m)
end

local function kuehlbeckenBauen(m, cf)
	local stein = Color3.fromRGB(130, 130, 125)
	-- Das Becken: Boden und vier Wände
	teil("BeckenBoden", Vector3.new(7, 0.5, 5.4), cf * CFrame.new(0, BODEN + 0.25, 0.5), stein, Enum.Material.Cobblestone, m)
	teil("Rand", Vector3.new(7, 2.6, 0.6), cf * CFrame.new(0, BODEN + 1.3, -1.9), stein, Enum.Material.Cobblestone, m)
	teil("Rand", Vector3.new(7, 2.6, 0.6), cf * CFrame.new(0, BODEN + 1.3, 2.9), stein, Enum.Material.Cobblestone, m)
	teil("Rand", Vector3.new(0.6, 2.6, 4.2), cf * CFrame.new(-3.2, BODEN + 1.3, 0.5), stein, Enum.Material.Cobblestone, m)
	teil("Rand", Vector3.new(0.6, 2.6, 4.2), cf * CFrame.new(3.2, BODEN + 1.3, 0.5), stein, Enum.Material.Cobblestone, m)

	local wasser = deko(teil("Wasser", Vector3.new(5.8, 1.8, 4.2), cf * CFrame.new(0, BODEN + 1.4, 0.5), Color3.fromRGB(60, 130, 190), Enum.Material.Glass, m))
	wasser.Transparency = 0.35
	wasser.Reflectance = 0.15
	partikel("Dampf", wasser, {
		Color = ColorSequence.new(Color3.fromRGB(245, 245, 250)),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 4) }),
		Lifetime = NumberRange.new(1.2, 2.2),
		Speed = NumberRange.new(2, 5),
		SpreadAngle = Vector2.new(25, 25),
		RotSpeed = NumberRange.new(-40, 40),
		EmissionDirection = Enum.NormalId.Top,
	})
	partikel("Blasen", wasser, {
		Color = ColorSequence.new(Color3.fromRGB(220, 240, 255)),
		Transparency = NumberSequence.new(0.2, 0.8),
		Size = NumberSequence.new(0.2, 0.35),
		Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(20, 20),
		EmissionDirection = Enum.NormalId.Top,
	})

	-- Drei Ziegel, die ins Wasser tauchen (zeigt der Client nur beim Abkühlen)
	for nummer, x in { -1.6, 0, 1.6 } do
		local ziegel = deko(teil("Ziegel" .. nummer, Vector3.new(1.1, 0.8, 2.2), cf * CFrame.new(x, BODEN + 1.2, 0.5), GLUT, Enum.Material.Neon, m))
		ziegel.Transparency = 1
	end

	-- Ein Rohr, aus dem frisches Wasser kommt, und ein Gestell darüber
	teil("Rohr", Vector3.new(0.6, 0.6, 3), cf * CFrame.new(-2.4, BODEN + 3.4, 3.4), EISEN, Enum.Material.Metal, m)
	teil("RohrSenkrecht", Vector3.new(0.6, 3.6, 0.6), cf * CFrame.new(-2.4, BODEN + 1.8, 4.6), EISEN, Enum.Material.Metal, m)
	for _, x in { -3.2, 3.2 } do
		teil("Pfosten", Vector3.new(0.4, 5, 0.4), cf * CFrame.new(x, BODEN + 5.1, 2.9), HOLZ, Enum.Material.Wood, m)
	end
	teil("Stange", Vector3.new(6.8, 0.4, 0.4), cf * CFrame.new(0, BODEN + 7.4, 2.9), HOLZ, Enum.Material.Wood, m)
	teil("Eimer", Vector3.new(1.2, 1.4, 1.2), cf * CFrame.new(4.6, BODEN + 0.7, -0.5), Color3.fromRGB(120, 90, 60), Enum.Material.Wood, m)
end

local function veredelungBauen(m, cf)
	teil("Tischplatte", Vector3.new(8, 0.6, 4.4), cf * CFrame.new(0, BODEN + 3.3, 0.5), HOLZ, Enum.Material.Wood, m)
	for _, ecke in { Vector3.new(-3.6, 0, -1.5), Vector3.new(3.6, 0, -1.5), Vector3.new(-3.6, 0, 2.5), Vector3.new(3.6, 0, 2.5) } do
		teil("Tischbein", Vector3.new(0.6, 3, 0.6), cf * CFrame.new(ecke + Vector3.new(0, BODEN + 1.5, 0)), HOLZ, Enum.Material.Wood, m)
	end

	-- Links: das Schleifrad zum Polieren
	teil("Radhalter", Vector3.new(0.4, 2.2, 2), cf * CFrame.new(-1.4, BODEN + 4.7, 0.8), EISEN, Enum.Material.Metal, m)
	local rad = deko(teil("Schleifrad", Vector3.new(0.7, 3.2, 3.2), cf * CFrame.new(-2.4, BODEN + 5.4, 0.8), Color3.fromRGB(150, 150, 155), Enum.Material.Slate, m))
	rad.Shape = Enum.PartType.Cylinder -- liegt quer, dreht sich um seine Achse
	partikel("Funken", rad, {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 220), Color3.fromRGB(150, 200, 255)),
		LightEmission = 1,
		Size = NumberSequence.new(0.15, 0),
		Lifetime = NumberRange.new(0.3, 0.6),
		Speed = NumberRange.new(8, 14),
		SpreadAngle = Vector2.new(20, 20),
		Acceleration = Vector3.new(0, -25, 0),
		EmissionDirection = Enum.NormalId.Front,
	})
	local polierZiegel = deko(teil("PolierZiegel", Vector3.new(1.1, 0.8, 2.2), cf * CFrame.new(-2.4, BODEN + 4, -1.2), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, m))
	polierZiegel.Transparency = 1

	-- Rechts: der Zauberkreis zum Verzaubern
	local kreis = deko(teil("Zauberkreis", Vector3.new(0.15, 3.4, 3.4), cf * CFrame.new(2.2, BODEN + 3.68, 0.5) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(180, 110, 230), Enum.Material.Neon, m))
	kreis.Shape = Enum.PartType.Cylinder
	kreis.Transparency = 0.7
	licht(kreis, Color3.fromRGB(190, 120, 255), 12, 0)
	partikel("Magie", kreis, {
		Color = ColorSequence.new(Color3.fromRGB(220, 160, 255), Color3.fromRGB(120, 200, 255)),
		LightEmission = 1,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(1, 2),
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(20, 20),
		RotSpeed = NumberRange.new(-90, 90),
		Acceleration = Vector3.new(0, 2, 0),
		EmissionDirection = Enum.NormalId.Right, -- beim gedrehten Zylinder zeigt "Right" nach oben
	})
	local schwebe = deko(teil("Schwebeziegel", Vector3.new(1.1, 0.8, 2.2), cf * CFrame.new(2.2, BODEN + 5.5, 0.5), Color3.new(1, 1, 1), Enum.Material.Slate, m))
	schwebe.Transparency = 1
	local funkeln = Instance.new("Sparkles")
	funkeln.Name = "Funkeln"
	funkeln.SparkleColor = Color3.fromRGB(220, 160, 255)
	funkeln.Enabled = false
	funkeln.Parent = schwebe
	for nummer = 1, 3 do
		local kristall = deko(teil("Kristall" .. nummer, Vector3.new(0.4, 1.1, 0.4), cf * CFrame.new(2.2, BODEN + 4.6, 0.5), Color3.fromRGB(200, 130, 255), Enum.Material.Neon, m))
		kristall.Transparency = 0.2
	end

	-- Ein Regal mit Zauberbüchern hinten in der Ecke
	teil("Regal", Vector3.new(4, 6, 1), cf * CFrame.new(4.5, BODEN + 3, 3.4), HOLZ, Enum.Material.Wood, m)
	local buchfarben = { Color3.fromRGB(150, 40, 40), Color3.fromRGB(40, 70, 150), Color3.fromRGB(60, 120, 60), Color3.fromRGB(130, 60, 150) }
	for reihe = 0, 1 do
		for nummer = 0, 4 do
			teil("Buch", Vector3.new(0.6, 1.2, 0.7), cf * CFrame.new(3.1 + nummer * 0.7, BODEN + 1.8 + reihe * 2.2, 3.1), buchfarben[(nummer + reihe) % 4 + 1], Enum.Material.SmoothPlastic, m)
		end
	end
end

local BAUER = {
	Ofen = ofenBauen,
	Presse = presseBauen,
	Kuehlbecken = kuehlbeckenBauen,
	Veredelung = veredelungBauen,
}

----------------------------------------------------------------------
-- Das Haus
----------------------------------------------------------------------

function Werkstatt.bauen(eltern)
	local einstellungen = GameConfig.Werkstatt
	local mitte = GameConfig.Zonen.Verarbeitung.Position
	local g = einstellungen.Groesse
	local h = einstellungen.WandHoehe
	local halb = g / 2

	local haus = Instance.new("Model")
	haus.Name = "Werkstatt"
	haus.Parent = eltern

	local wandFarbe = Color3.fromRGB(205, 190, 165)
	local balkenFarbe = Color3.fromRGB(95, 65, 40)
	local glasFarbe = Color3.fromRGB(170, 210, 230)

	-- Eine Wand mit einem Fensterband (unten Mauer, Mitte Fenster mit Pfosten, oben Mauer).
	-- start/ende = Ecken der Wand auf dem Boden, tuerBreite > 0 = Tür in der Mitte
	local function wand(start, ende, tuerBreite)
		local richtung = (ende - start).Unit
		local laenge = (ende - start).Magnitude
		local dreh = CFrame.lookAt(start, ende) -- schaut entlang der Wand
		local function stueck(name, von, bis, unten, oben, farbe, material)
			if bis - von <= 0 then
				return nil
			end
			local mittePunkt = start + richtung * ((von + bis) / 2)
			local cf = CFrame.new(mittePunkt + Vector3.new(0, (unten + oben) / 2, 0)) * dreh.Rotation
			return teil(name, Vector3.new(1, oben - unten, bis - von), cf, farbe, material, haus)
		end

		local tuerVon = (laenge - tuerBreite) / 2
		local tuerBis = (laenge + tuerBreite) / 2
		local tuerHoehe = 10
		-- unten und oben durchgehend, nur die Tür schneidet unten ein Stück heraus
		if tuerBreite > 0 then
			stueck("Wand", 0, tuerVon, 0, 4, wandFarbe, Enum.Material.Plaster)
			stueck("Wand", tuerBis, laenge, 0, 4, wandFarbe, Enum.Material.Plaster)
			stueck("Tuerbalken", tuerVon - 0.8, tuerVon, 0, tuerHoehe, balkenFarbe, Enum.Material.Wood)
			stueck("Tuerbalken", tuerBis, tuerBis + 0.8, 0, tuerHoehe, balkenFarbe, Enum.Material.Wood)
		else
			stueck("Wand", 0, laenge, 0, 4, wandFarbe, Enum.Material.Plaster)
		end
		stueck("Wand", 0, laenge, 10, h, wandFarbe, Enum.Material.Plaster)

		-- Fensterband zwischen 4 und 10, mit Holzpfosten alle 5 Studs
		local abschnitt = 5
		local x = 0
		while x < laenge - 0.01 do
			local bis = math.min(laenge, x + abschnitt)
			local inTuer = tuerBreite > 0 and bis > tuerVon - 0.8 and x < tuerBis + 0.8
			if inTuer then
				-- Neben und über der Tür: Mauer statt Fenster (die Tür selbst bleibt offen)
				stueck("Wand", x, math.max(x, tuerVon - 0.8), 4, 10, wandFarbe, Enum.Material.Plaster)
				stueck("Wand", math.min(bis, tuerBis + 0.8), bis, 4, 10, wandFarbe, Enum.Material.Plaster)
			else
				local glas = stueck("Fenster", x + 0.4, bis - 0.4, 4, 10, glasFarbe, Enum.Material.Glass)
				if glas then
					glas.Transparency = 0.5
				end
				stueck("Pfosten", x, x + 0.4, 4, 10, balkenFarbe, Enum.Material.Wood)
				stueck("Pfosten", bis - 0.4, bis, 4, 10, balkenFarbe, Enum.Material.Wood)
			end
			x = bis
		end
	end

	local y0 = BODEN
	local nw = mitte + Vector3.new(-halb, y0, -halb)
	local ne = mitte + Vector3.new(halb, y0, -halb)
	local se = mitte + Vector3.new(halb, y0, halb)
	local sw = mitte + Vector3.new(-halb, y0, halb)
	wand(nw, ne, 0) -- Nordwand
	wand(ne, se, 0) -- Ostwand
	wand(sw, nw, 0) -- Westwand
	wand(se, sw, 9) -- Südwand mit Tür zur Hauptstraße

	-- Eckbalken (Fachwerk-Look)
	for _, ecke in { nw, ne, se, sw } do
		teil("Eckbalken", Vector3.new(1.4, h, 1.4), CFrame.new(ecke + Vector3.new(0, h / 2, 0)), balkenFarbe, Enum.Material.Wood, haus)
	end

	-- Dach: flache Platte mit Rand, dazu Deckenbalken und Lampen
	teil("Dach", Vector3.new(g + 3, 1, g + 3), CFrame.new(mitte + Vector3.new(0, y0 + h + 0.5, 0)), Color3.fromRGB(120, 60, 50), Enum.Material.Slate, haus)
	teil("Dachrand", Vector3.new(g + 3.6, 0.6, g + 3.6), CFrame.new(mitte + Vector3.new(0, y0 + h + 1.2, 0)), balkenFarbe, Enum.Material.Wood, haus)
	for _, z in { -halb / 2, 0, halb / 2 } do
		teil("Deckenbalken", Vector3.new(g, 0.8, 0.8), CFrame.new(mitte + Vector3.new(0, y0 + h - 0.4, z)), balkenFarbe, Enum.Material.Wood, haus)
	end
	for _, versatz in { Vector3.new(-8, 0, -8), Vector3.new(8, 0, -8), Vector3.new(-8, 0, 8), Vector3.new(8, 0, 8), Vector3.new(0, 0, 0) } do
		local lampe = deko(teil("Lampe", Vector3.new(1.2, 0.6, 1.2), CFrame.new(mitte + versatz + Vector3.new(0, y0 + h - 1.2, 0)), Color3.fromRGB(255, 230, 180), Enum.Material.Neon, haus))
		licht(lampe, Color3.fromRGB(255, 225, 180), 22, 0.8).Shadows = false
	end

	-- Ein Teppich in der Mitte, der den Weg im Uhrzeigersinn zeigt
	deko(teil("Teppich", Vector3.new(14, 0.1, 14), CFrame.new(mitte + Vector3.new(0, y0 + 0.05, 0)), Color3.fromRGB(150, 50, 45), Enum.Material.Fabric, haus))

	-- Die vier Stationen in den Ecken
	local stationenOrdner = Instance.new("Folder")
	stationenOrdner.Name = "Stationen"
	stationenOrdner.Parent = haus
	local abstand = halb - 7 -- so weit von der Mitte weg stehen die Stationen
	for _, station in einstellungen.Stationen do
		local m = Instance.new("Model")
		m.Name = station.Id
		m:SetAttribute("Station", station.Id)
		m.Parent = stationenOrdner

		local ort = mitte + Vector3.new(station.Ecke[1] * abstand, 0, station.Ecke[2] * abstand)
		-- Die Station schaut zur Mitte des Raums: -Z ist vorne, +Z hinten in der Ecke
		local cf = CFrame.lookAt(ort, Vector3.new(mitte.X, ort.Y, mitte.Z))

		BAUER[station.Id](m, cf)

		-- Hier steht man zum Benutzen (unsichtbar, trägt den Knopf "Benutzen")
		local bedienung = deko(teil("Bedienung", Vector3.new(2, 2, 2), cf * CFrame.new(0, BODEN + 2.5, -5), Color3.new(1, 1, 1), Enum.Material.Plastic, m))
		bedienung.Transparency = 1
		m.PrimaryPart = bedienung

		stationsSchild(station, (cf * CFrame.new(0, BODEN + 11, -2)).Position, m)
		CollectionService:AddTag(m, GameConfig.Tags.Werkbank)
	end

	BauHelfer.neuesSchild("Werkstatt", mitte + Vector3.new(0, h + 5, halb + 1), eltern)
	return haus
end

return Werkstatt
