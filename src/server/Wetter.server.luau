-- Wetter: lässt die Uhr laufen und würfelt immer wieder neues Wetter aus.
--
-- Der Server rechnet nur aus, WELCHES Wetter gerade ist, und schreibt es als Attribute an workspace:
--   TagStart          = Serverzeit, zu der der aktuelle Tag um 6 Uhr begonnen hat
--                       (daraus rechnet jeder Client die Uhrzeit aus, siehe WetterConfig.uhrzeit)
--   Wetter            = Id des Wetters, z. B. "Regen"
--   WetterAbbauFaktor = so viel langsamer ist der Abbau gerade (1 = normal), liest Abbau.server.luau
-- Wie es aussieht (Licht, Wolken, Regentropfen) macht src/client/TagNacht.client.luau.
-- Einstellungen: src/shared/WetterConfig.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WetterConfig = require(ReplicatedStorage.Shared.WetterConfig)

local zufall = Random.new()

----------------------------------------------------------------------
-- Uhrzeit
----------------------------------------------------------------------

workspace:SetAttribute("TagStart", WetterConfig.tagStartFuer(workspace:GetServerTimeNow(), WetterConfig.Startzeit))

----------------------------------------------------------------------
-- Wetter
----------------------------------------------------------------------

local wetterEnde = 0

local function wetterSetzen(art)
	workspace:SetAttribute("Wetter", art.Id)
	workspace:SetAttribute("WetterAbbauFaktor", art.AbbauFaktor or 1)
	wetterEnde = os.clock() + zufall:NextNumber(art.Minuten[1], art.Minuten[2]) * 60
	print("[Wetter] Jetzt: " .. art.Name)
end

local function zufallsWetter(bisher)
	if bisher == "Gewitter" and WetterConfig.NachGewitter then
		return WetterConfig.art(WetterConfig.NachGewitter)
	end
	-- Nicht zweimal hintereinander dasselbe Wetter
	local summe = 0
	for _, art in WetterConfig.Arten do
		if art.Id ~= bisher then
			summe += art.Gewicht
		end
	end
	local wurf = zufall:NextNumber(0, summe)
	for _, art in WetterConfig.Arten do
		if art.Id ~= bisher then
			wurf -= art.Gewicht
			if wurf <= 0 then
				return art
			end
		end
	end
	return WetterConfig.Arten[1]
end

-- Zum Start scheint die Sonne
wetterSetzen(WetterConfig.Arten[1])

task.spawn(function()
	while true do
		task.wait(1)
		if os.clock() >= wetterEnde then
			wetterSetzen(zufallsWetter(workspace:GetAttribute("Wetter")))
		end
	end
end)

----------------------------------------------------------------------
-- Test in Roblox Studio: U = Uhr 3 Stunden vor, O = nächstes Wetter
----------------------------------------------------------------------

local remotesOrdner = ReplicatedStorage:FindFirstChild("Remotes")
if not remotesOrdner then
	remotesOrdner = Instance.new("Folder")
	remotesOrdner.Name = "Remotes"
	remotesOrdner.Parent = ReplicatedStorage
end
local testEvent = Instance.new("RemoteEvent")
testEvent.Name = WetterConfig.TestRemote
testEvent.Parent = remotesOrdner

testEvent.OnServerEvent:Connect(function(_spieler, was)
	if not RunService:IsStudio() then
		return -- im echten Spiel darf niemand am Wetter drehen
	end
	if was == "Uhr" then
		local jetzt = workspace:GetServerTimeNow()
		local uhr = WetterConfig.uhrzeit(jetzt, workspace:GetAttribute("TagStart"))
		workspace:SetAttribute("TagStart", WetterConfig.tagStartFuer(jetzt, (uhr + 3) % 24))
	elseif was == "Wetter" then
		local liste = WetterConfig.Arten
		local bisher = workspace:GetAttribute("Wetter")
		local naechstes = liste[1]
		for i, art in liste do
			if art.Id == bisher then
				naechstes = liste[i % #liste + 1]
			end
		end
		wetterSetzen(naechstes)
	end
end)
