--!nocheck
-- Hilfsskript: schreibt alle sichtbaren Teile der Karte als JSON (für eine Draufsicht)
local fs = require("@lune/fs")
local process = require("@lune/process")
local M = require("./mock")
local Welt = require("./welt")
local game = Welt.serverStarten(8)
local liste = {}
for _, d in game.Workspace:GetDescendants() do
	if d:IsA("BasePart") and d.Transparency < 1 then
		local cf = d.CFrame
		local p = cf.Position
		if p.Y < 40 then
			local lv = cf.RightVector
			local c = d.Color
			table.insert(liste, string.format('[%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.3f,%.3f,%d,%d,%d,"%s"]', p.X, p.Y, p.Z, d.Size.X, d.Size.Y, d.Size.Z, lv.X, lv.Z, math.floor(c.R*255), math.floor(c.G*255), math.floor(c.B*255), d.Name))
		end
	end
end
fs.writeFile(process.args[1] or "/tmp/karte/teile.json", "[" .. table.concat(liste, ",\n") .. "]")
print("Teile:", #liste)
