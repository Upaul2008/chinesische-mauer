--!nocheck
-- Fasst Fehler, Warnungen und nicht nachgebaute Roblox-Methoden zusammen.
local M = require("./mock")

local Bericht = {}

function Bericht.ausgeben()
	local gesehen = {}
	local anzahl = 0
	for _, f in M.fehler do
		local kurz = f.wo .. ": " .. string.split(f.text, "\n")[1]
		if not gesehen[kurz] then
			gesehen[kurz] = true
			anzahl += 1
			print("\27[31mFEHLER\27[0m " .. f.wo .. "\n  " .. f.text:gsub("\n", "\n  "))
		end
	end
	for _, w in M.warnungen do
		print("\27[33mWARNUNG\27[0m " .. w)
	end
	local stubs = {}
	for k, n in M.stubs do
		table.insert(stubs, k .. " x" .. n)
	end
	table.sort(stubs)
	if #stubs > 0 then
		print("Nicht nachgebaut (gibt nil zurück): " .. table.concat(stubs, ", "))
	end
	print(("Ergebnis: %d Fehler, %d Warnungen"):format(anzahl, #M.warnungen))
	return if anzahl > 0 then 1 else 0
end

return Bericht
