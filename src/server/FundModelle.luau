-- FundModelle: baut die kleinen Modelle für Funde in der Grube
-- (Stiefel, Münze, Vase, Schatztruhe) aus einfachen Teilen.
-- Wird von Abbau.server.luau benutzt: FundModelle.erstellen("Stiefel", position, eltern)
--
-- Später kann man diese Platzhalter durch schöne Modelle aus der Toolbox ersetzen.

local FundModelle = {}

local function teil(modell, name, form, groesse, versatz, farbe, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = form
	p.Size = groesse
	p.Color = farbe
	p.Material = material
	p.Anchored = true
	p.CanCollide = false -- man läuft durch Funde hindurch, sie halten nicht auf
	p.CFrame = modell:GetAttribute("Mitte") * versatz
	p.Parent = modell
	return p
end

local Block = Enum.PartType.Block
local Zylinder = Enum.PartType.Cylinder
local Kugel = Enum.PartType.Ball

-- Für jeden Fund: Welche Teile gehören dazu? (Mitte = Boden des Fundes)
local bauplaene = {
	Stiefel = function(m)
		local leder = Color3.fromRGB(85, 55, 35)
		teil(m, "Schaft", Block, Vector3.new(0.7, 1.2, 0.7), CFrame.new(0, 0.9, -0.3), leder, Enum.Material.Fabric)
		teil(m, "Fuss", Block, Vector3.new(0.7, 0.5, 1.4), CFrame.new(0, 0.25, 0), leder, Enum.Material.Fabric)
	end,
	Muenze = function(m)
		teil(m, "Muenze", Zylinder, Vector3.new(0.2, 1.2, 1.2), CFrame.new(0, 0.6, 0), Color3.fromRGB(230, 185, 60), Enum.Material.Metal)
	end,
	Vase = function(m)
		local ton = Color3.fromRGB(190, 105, 65)
		teil(m, "Bauch", Kugel, Vector3.new(1.4, 1.4, 1.4), CFrame.new(0, 0.7, 0), ton, Enum.Material.Sand)
		teil(m, "Hals", Zylinder, Vector3.new(0.8, 0.6, 0.6), CFrame.new(0, 1.6, 0) * CFrame.Angles(0, 0, math.rad(90)), ton, Enum.Material.Sand)
	end,
	Schatztruhe = function(m)
		local holz = Color3.fromRGB(120, 75, 40)
		local gold = Color3.fromRGB(230, 185, 60)
		teil(m, "Kiste", Block, Vector3.new(2, 1, 1.3), CFrame.new(0, 0.5, 0), holz, Enum.Material.WoodPlanks)
		teil(m, "Deckel", Block, Vector3.new(2, 0.4, 1.3), CFrame.new(0, 1.2, 0), holz, Enum.Material.WoodPlanks)
		teil(m, "Beschlag", Block, Vector3.new(0.25, 1.45, 1.35), CFrame.new(0, 0.73, 0), gold, Enum.Material.Metal)
		teil(m, "Schloss", Block, Vector3.new(0.35, 0.35, 0.1), CFrame.new(0, 0.95, -0.7), gold, Enum.Material.Metal)
	end,
}

function FundModelle.erstellen(fundId, position, eltern)
	local modell = Instance.new("Model")
	modell.Name = fundId
	modell:SetAttribute("Mitte", CFrame.new(position) * CFrame.Angles(0, math.rad(math.random(0, 359)), 0))

	local bauplan = bauplaene[fundId] or bauplaene.Stiefel
	bauplan(modell)
	modell.PrimaryPart = modell:FindFirstChildWhichIsA("BasePart")

	-- Leichtes Glitzern, damit man den Fund in der Grube sieht (nur ein paar kleine Funken)
	local glitzer = Instance.new("ParticleEmitter")
	glitzer.Color = ColorSequence.new(Color3.fromRGB(255, 230, 120))
	glitzer.LightEmission = 1
	glitzer.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
	glitzer.Lifetime = NumberRange.new(0.6, 1)
	glitzer.Rate = 3 -- Funken pro Sekunde
	glitzer.Speed = NumberRange.new(0.5, 1.5)
	glitzer.SpreadAngle = Vector2.new(180, 180)
	glitzer.Parent = modell.PrimaryPart

	-- Anklicken zum Aufheben
	local klick = Instance.new("ClickDetector")
	klick.MaxActivationDistance = 20
	klick.Parent = modell

	modell.Parent = eltern
	return modell
end

return FundModelle
