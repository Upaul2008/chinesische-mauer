--!nocheck
-- Test: Preisschilder in den Läden (src/server/Ladeneinrichtung.luau).
--   Kein Schild über einem Ausstellungsstück steckt in der Decke oder in den Deckenbalken,
--   und ein Schild steckt auch nicht im Sockel oder im Ausstellungsstück.
-- Aufruf im Projektordner:  lune run tests/laeden
local process = require("@lune/process")
local M = require("./mock")
local Welt = require("./welt")
local Vector3 = M.Vector3

M.laut = table.find(process.args, "-v") ~= nil

local fehler = 0
local function pruefe(name, ok, info)
	if not ok then
		fehler += 1
	end
	print((if ok then "\27[32m OK \27[0m " else "\27[31mFAIL\27[0m ") .. name .. (if info then "  (" .. tostring(info) .. ")" else ""))
end

local game = Welt.serverStarten(8)
Welt.spielerKommt("Anna", 1001, 10)
M.laufen(3)

local anzahl = 0
local laeden = {}
for _, tafel in game.Workspace:GetDescendants() do
	if tafel:IsA("BillboardGui") and tafel.Name == "Preisschild" then
		anzahl += 1
		local sockel = tafel.Parent
		local einrichtung = sockel.Parent
		local laden = einrichtung.Parent
		laeden[laden] = true
		-- tiefster Punkt der Decke über diesem Sockel (Decke und Deckenbalken)
		local decke = math.huge
		for _, t in laden:GetChildren() do
			if t:IsA("BasePart") and (t.Name == "Decke" or t.Name == "Deckenbalken" or t.Name == "Balkengold") then
				decke = math.min(decke, t.Position.Y - t.Size.Y / 2)
			end
		end
		local mitte = sockel.Position + tafel.StudsOffsetWorldSpace
		local hoehe = tafel.Size.Y.Scale
		local oben = mitte.Y + hoehe / 2
		local name = (sockel:GetAttribute("LadenId") or "?") .. ": " .. tostring(sockel:GetAttribute("Anzeige"))
		pruefe(name .. " unter der Decke", oben <= decke, string.format("oben %.2f, Decke %.2f", oben, decke))
		pruefe(name .. " über dem Boden", mitte.Y - hoehe / 2 >= sockel.Position.Y - sockel.Size.Y / 2, nil)
		-- Steht das Schild auf Höhe des Sockels oder Stücks, muss es seitlich davor stehen
		local stueckOben = sockel.Position.Y + sockel.Size.Y / 2
		for _, s in einrichtung:GetChildren() do
			if s.Name == "Auslage" and s:IsA("Model") then
				local cf, masse = s:GetBoundingBox()
				local flach = Vector3.new(cf.Position.X - sockel.Position.X, 0, cf.Position.Z - sockel.Position.Z)
				if flach.Magnitude < 0.5 then
					stueckOben = math.max(stueckOben, cf.Position.Y + masse.Y / 2)
				end
			end
		end
		if mitte.Y - hoehe / 2 < stueckOben then
			local seitlich = Vector3.new(tafel.StudsOffsetWorldSpace.X, 0, tafel.StudsOffsetWorldSpace.Z).Magnitude
			pruefe(name .. " vor dem Sockel", seitlich > math.min(sockel.Size.X, sockel.Size.Z) / 2, string.format("%.2f Studs zur Seite", seitlich))
		end
	end
end
local zahl = 0
for _ in laeden do
	zahl += 1
end
pruefe("Preisschilder gefunden", anzahl > 10, anzahl .. " Schilder in " .. zahl .. " Läden")

print()
if fehler > 0 then
	print(fehler .. " Prüfungen fehlgeschlagen")
	process.exit(1)
else
	print("Alle Prüfungen bestanden")
end
