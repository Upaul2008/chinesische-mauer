-- Baeume: Laubbäume und Tannen für die Wiese (MapSetup) und die Landschaft an der Mauer (Landschaften).
--
-- Eine Krone besteht aus mehreren Blätterwolken: unten dunkler, oben heller und kleiner. So wirkt der
-- Baum rund und plastisch, auch auf schwachen Geräten.
-- Jeder Baum würfelt mit eigenen Zufallszahlen aus seinem Ort, darum sieht er immer gleich aus.

local BauHelfer = require(script.Parent.BauHelfer)

local Baeume = {}

local STAMM = Color3.fromRGB(98, 68, 44)
local GRUEN = {
	Color3.fromRGB(66, 124, 52),
	Color3.fromRGB(88, 146, 62),
	Color3.fromRGB(50, 106, 48),
	Color3.fromRGB(116, 154, 62),
}
local TANNE = Color3.fromRGB(36, 80, 48)
local SONNE = Color3.fromRGB(196, 214, 110)
local SCHNEE = Color3.fromRGB(245, 248, 255)

local function wuerfel(ort)
	return Random.new(math.floor(math.abs(ort.X * 13.7 + ort.Z * 71.3)) + 1)
end

local function modell(name, eltern)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = eltern
	return m
end

local function stamm(ort, hoehe, dicke, eltern)
	local t = BauHelfer.neuesTeil("Stamm", Vector3.new(hoehe, dicke, dicke), ort + Vector3.new(0, hoehe / 2, 0), STAMM, Enum.Material.Wood, eltern)
	t.Shape = Enum.PartType.Cylinder
	t.Orientation = Vector3.new(0, 0, 90) -- Zylinder liegen in Roblox sonst quer
	return t
end

local function laub(name, groesse, mitte, farbe, eltern, schatten)
	local t = BauHelfer.neuesTeil(name, groesse, mitte, farbe, Enum.Material.Grass, eltern)
	t.CanCollide = false -- man bleibt nicht an Blättern hängen
	t.CastShadow = schatten
	return t
end

function Baeume.laubbaum(ort, eltern)
	local z = wuerfel(ort)
	local m = modell("Laubbaum", eltern)
	local hoehe = z:NextNumber(6, 10)
	stamm(ort, hoehe, z:NextNumber(1.2, 1.7), m)
	local farbe = GRUEN[z:NextInteger(1, #GRUEN)]
	local breite = z:NextNumber(5.4, 7.2)
	local start = z:NextNumber(0, 6)
	for i = 0, 4 do
		local hoch = i / 4
		local w = start + i * 2.4
		local g = breite * (1.05 - hoch * 0.3)
		local weit = breite * 0.42 * (1 - hoch)
		local p = ort + Vector3.new(math.cos(w) * weit, hoehe + hoch * breite * 0.6, math.sin(w) * weit)
		laub("Krone", Vector3.new(g, g * 0.88, g), p, farbe:Lerp(SONNE, hoch * 0.3), m, i ~= 1 and i ~= 3).Shape = Enum.PartType.Ball
	end
	return m
end

-- schnee = true: weiße Kappen
function Baeume.nadelbaum(ort, eltern, schnee)
	local z = wuerfel(ort)
	local m = modell("Nadelbaum", eltern)
	local hoehe = z:NextNumber(11, 16)
	stamm(ort, hoehe * 0.3, 1.2, m)
	local drehung = z:NextNumber(0, 90)
	local stufen = 5
	for i = 0, stufen - 1 do
		local hoch = i / (stufen - 1)
		local breite = hoehe * 0.5 * (1 - hoch * 0.82)
		local dicke = hoehe * 0.2
		local mitte = ort + Vector3.new(0, hoehe * (0.26 + hoch * 0.66), 0)
		-- jede Stufe ist gegen die vorige verdreht, so entstehen Zacken wie bei Ästen
		local lage = CFrame.new(mitte) * CFrame.Angles(0, math.rad(drehung + i * 38), 0)
		laub("Nadeln", Vector3.new(breite, dicke, breite), mitte, TANNE:Lerp(SONNE, hoch * 0.16), m, true).CFrame = lage
		if schnee then
			local kappe = laub("Schnee", Vector3.new(breite * 0.82, 0.5, breite * 0.82), mitte, SCHNEE, m, false)
			kappe.Material = Enum.Material.Snow
			kappe.CFrame = lage * CFrame.new(0, dicke / 2 + 0.15, 0)
		end
	end
	return m
end

return Baeume
