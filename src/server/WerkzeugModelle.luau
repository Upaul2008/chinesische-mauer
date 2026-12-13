-- WerkzeugModelle: So sehen die Werkzeuge in der Hand aus.
-- Nur zum Anschauen: Gegraben wird mit der Maus (siehe Abbau.server.luau).
--
-- Fast alle Werkzeuge sind ein Roblox-"Tool". Liegt ein Tool direkt in der Spielfigur,
-- hält die Figur es in der rechten Hand. Der Stiel liegt entlang der Z-Achse:
-- Die Hand hält das hintere Ende (+Z), der Kopf sitzt vorne (-Z).
--
-- Die Grabmaschine ist kein Tool: Sie ist eine Kabine mit Raupen und großem Bohrer,
-- die an der Spielfigur festgemacht ist. So sitzt man drin und fährt mit ihr herum.
-- Alle Teile sind "Massless" und ohne Kollision, damit die Figur ganz normal läuft.

local WerkzeugModelle = {}

local HOLZ = Color3.fromRGB(110, 75, 45)
local GRAU = Color3.fromRGB(120, 120, 125)

-- Ein Teil, das nur zum Anschauen da ist (kein Anstoßen, keine Maus-Treffer, kein Gewicht)
local function zierTeil(name, groesse, farbe, material, eltern, form)
	local teil = Instance.new("Part")
	teil.Name = name
	teil.Size = groesse
	teil.Color = farbe
	teil.Material = material
	teil.CanCollide = false
	teil.CanQuery = false
	teil.CanTouch = false
	teil.Massless = true
	teil.CastShadow = false
	if form then
		teil.Shape = form
	end
	teil.Parent = eltern
	return teil
end

-- Teil an ein anderes schweißen, an einer Stelle relativ zu ihm
local function anschweissen(teil, an, versatz)
	teil.CFrame = an.CFrame * versatz
	local halt = Instance.new("WeldConstraint")
	halt.Part0 = an
	halt.Part1 = teil
	halt.Parent = teil
end

-- Ein leeres Tool mit Stiel (Handle). laenge = Länge des Stiels, griff = wo die Hand ist
local function neuesTool(werkzeug, stielGroesse, stielFarbe, stielMaterial, griff)
	local tool = Instance.new("Tool")
	tool.Name = werkzeug.Name
	tool.CanBeDropped = false -- mit Rücktaste nicht fallen lassen
	tool.RequiresHandle = true
	tool.ManualActivationOnly = true
	tool:SetAttribute("Spitzhacke", werkzeug.Id) -- Abbau.client.luau sucht danach (zum Schwingen)
	tool.Grip = CFrame.new(0, 0, griff)
	local stiel = zierTeil("Handle", stielGroesse, stielFarbe, stielMaterial, tool)
	return tool, stiel
end

local Bauplaene = {}

function Bauplaene.Schraubenzieher(werkzeug)
	-- roter Griff hinten, dünner Metallschaft vorne
	local tool, griff = neuesTool(werkzeug, Vector3.new(0.4, 0.4, 1.2), werkzeug.Farbe, Enum.Material.SmoothPlastic, 0)
	local schaft = zierTeil("Schaft", Vector3.new(0.12, 0.12, 1.4), GRAU, Enum.Material.Metal, tool)
	anschweissen(schaft, griff, CFrame.new(0, 0, -1.3))
	local spitze = zierTeil("Spitze", Vector3.new(0.25, 0.05, 0.2), GRAU, Enum.Material.Metal, tool)
	anschweissen(spitze, schaft, CFrame.new(0, 0, -0.75))
	return tool
end

function Bauplaene.Schaufel(werkzeug)
	-- langer Holzstiel, vorne ein breites Metallblatt
	local tool, stiel = neuesTool(werkzeug, Vector3.new(0.25, 0.25, 3.6), HOLZ, Enum.Material.Wood, 1.4)
	local griff = zierTeil("Griff", Vector3.new(0.8, 0.2, 0.2), HOLZ, Enum.Material.Wood, tool)
	anschweissen(griff, stiel, CFrame.new(0, 0, 1.8))
	local blatt = zierTeil("Blatt", Vector3.new(1.3, 0.1, 1.5), werkzeug.Farbe, Enum.Material.Metal, tool)
	anschweissen(blatt, stiel, CFrame.new(0, 0, -2.4) * CFrame.Angles(math.rad(15), 0, 0))
	return tool
end

function Bauplaene.Spitzhacke(werkzeug)
	-- Holzstiel, oben ein Querkopf mit zwei Spitzen
	local tool, stiel = neuesTool(werkzeug, Vector3.new(0.3, 0.3, 3.4), HOLZ, Enum.Material.Wood, 1.2)
	local kopf = zierTeil("Kopf", Vector3.new(0.35, 2.6, 0.45), werkzeug.Farbe, Enum.Material.Metal, tool)
	anschweissen(kopf, stiel, CFrame.new(0, 0, -1.5))
	for _, seite in { 1, -1 } do
		local spitze = Instance.new("WedgePart")
		spitze.Name = "Spitze"
		spitze.Size = Vector3.new(0.3, 0.5, 0.4)
		spitze.Color = werkzeug.Farbe
		spitze.Material = Enum.Material.Metal
		spitze.CanCollide = false
		spitze.CanQuery = false
		spitze.CanTouch = false
		spitze.Massless = true
		spitze.Parent = tool
		anschweissen(spitze, kopf, CFrame.new(0, seite * 1.55, 0) * CFrame.Angles(if seite == 1 then 0 else math.pi, 0, 0))
	end
	return tool
end

function Bauplaene.Bohrer(werkzeug)
	-- gelber Akkubohrer: Gehäuse mit Griff, vorne ein langer Bohrkopf
	local tool, gehaeuse = neuesTool(werkzeug, Vector3.new(0.7, 0.8, 1.6), werkzeug.Farbe, Enum.Material.SmoothPlastic, 0.2)
	local griff = zierTeil("Griff", Vector3.new(0.5, 1.1, 0.5), Color3.fromRGB(40, 40, 40), Enum.Material.SmoothPlastic, tool)
	anschweissen(griff, gehaeuse, CFrame.new(0, -0.8, 0.4))
	local akku = zierTeil("Akku", Vector3.new(0.7, 0.35, 0.8), Color3.fromRGB(40, 40, 40), Enum.Material.SmoothPlastic, tool)
	anschweissen(akku, griff, CFrame.new(0, -0.7, 0))
	local bohrkopf = zierTeil("Bohrkopf", Vector3.new(1.6, 0.25, 0.25), GRAU, Enum.Material.DiamondPlate, tool, Enum.PartType.Cylinder)
	anschweissen(bohrkopf, gehaeuse, CFrame.new(0, 0.1, -1.6) * CFrame.Angles(0, math.rad(90), 0))
	return tool
end

-- Baut das Tool für dieses Werkzeug (oder nil für Faust und Grabmaschine)
function WerkzeugModelle.toolBauen(werkzeug)
	local bauplan = Bauplaene[werkzeug.Art]
	return if bauplan then bauplan(werkzeug) else nil
end

-- Die Grabmaschine: eine Kabine rund um die Spielfigur, festgemacht am HumanoidRootPart
function WerkzeugModelle.maschineBauen(werkzeug, wurzel)
	local modell = Instance.new("Model")
	modell.Name = "Grabmaschine"
	modell:SetAttribute("Grabmaschine", werkzeug.Id)

	local farbe = werkzeug.Farbe
	local dunkel = Color3.fromRGB(45, 45, 48)

	-- Boden der Kabine unter den Füßen (HumanoidRootPart sitzt ca. 3 Studs über dem Boden)
	local boden = zierTeil("Boden", Vector3.new(5, 0.4, 5), farbe, Enum.Material.Metal, modell)
	anschweissen(boden, wurzel, CFrame.new(0, -2.6, 0))
	-- Raupen links und rechts
	for _, seite in { -1, 1 } do
		local raupe = zierTeil("Raupe", Vector3.new(1.2, 1.2, 6), dunkel, Enum.Material.DiamondPlate, modell)
		anschweissen(raupe, wurzel, CFrame.new(seite * 3.1, -2.4, 0))
	end
	-- Vier Pfosten und ein Dach
	for _, x in { -2.2, 2.2 } do
		for _, z in { -2.2, 2.2 } do
			local pfosten = zierTeil("Pfosten", Vector3.new(0.3, 5, 0.3), dunkel, Enum.Material.Metal, modell)
			anschweissen(pfosten, wurzel, CFrame.new(x, 0, z))
		end
	end
	local dach = zierTeil("Dach", Vector3.new(5, 0.4, 5), farbe, Enum.Material.Metal, modell)
	anschweissen(dach, wurzel, CFrame.new(0, 2.6, 0))
	-- Rückwand mit Motor
	local motor = zierTeil("Motor", Vector3.new(4.4, 2.2, 1.2), farbe, Enum.Material.Metal, modell)
	anschweissen(motor, wurzel, CFrame.new(0, -1.3, 2.8))
	local auspuff = zierTeil("Auspuff", Vector3.new(0.4, 2, 0.4), dunkel, Enum.Material.Metal, modell, Enum.PartType.Cylinder)
	anschweissen(auspuff, motor, CFrame.new(1.6, 1.8, 0) * CFrame.Angles(0, 0, math.rad(90)))
	-- Großer Bohrer vorne, leicht nach unten geneigt
	local arm = zierTeil("Arm", Vector3.new(0.8, 0.8, 3), dunkel, Enum.Material.Metal, modell)
	anschweissen(arm, wurzel, CFrame.new(0, -1, -3.6) * CFrame.Angles(math.rad(-15), 0, 0))
	local bohrer = zierTeil("Bohrer", Vector3.new(2.6, 1.6, 1.6), GRAU, Enum.Material.DiamondPlate, modell, Enum.PartType.Cylinder)
	anschweissen(bohrer, arm, CFrame.new(0, 0, -2.4) * CFrame.Angles(0, math.rad(90), 0))

	modell.PrimaryPart = boden
	modell.Parent = wurzel.Parent
	return modell
end

-- Entfernt alle Werkzeug-Modelle von der Spielfigur
function WerkzeugModelle.entfernen(figur)
	for _, kind in figur:GetChildren() do
		if (kind:IsA("Tool") and kind:GetAttribute("Spitzhacke")) or kind:GetAttribute("Grabmaschine") then
			kind:Destroy()
		end
	end
end

-- Hat die Figur schon das richtige Modell für dieses Werkzeug?
function WerkzeugModelle.hatSchon(figur, werkzeugId)
	for _, kind in figur:GetChildren() do
		if kind:GetAttribute("Spitzhacke") == werkzeugId or kind:GetAttribute("Grabmaschine") == werkzeugId then
			return true
		end
	end
	return false
end

return WerkzeugModelle
