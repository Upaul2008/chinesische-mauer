-- Rückkehr: Nach Reset oder neuem Beitritt dort weitermachen, wo man war.
--
--   1. Alle 2 Sekunden merkt sich der Server, wo der Spieler fest auf dem Boden steht
--      (oder im Fahrzeug sitzt). Das landet in Aufenthalt.luau und im Spielstand.
--   2. Wenn die Figur neu erscheint (Reset, Tod, neuer Beitritt), wird sie an diese Stelle
--      gesetzt. Damit sie nicht im Boden steckt (die Grube füllt sich z. B. wieder auf),
--      sucht ein Strahl von oben den Boden an dieser Stelle.

local Players = game:GetService("Players")

local Aufenthalt = require(script.Parent.Aufenthalt)
local Parzellen = require(script.Parent.Parzellen)

local MERKEN_ALLE = 2 -- Sekunden

-- Den Boden unter einer Stelle finden (von weit oben nach unten)
local function bodenUnter(position, figur)
	local parameter = RaycastParams.new()
	parameter.FilterType = Enum.RaycastFilterType.Exclude
	local ausschliessen = { figur }
	for _, anderer in Players:GetPlayers() do
		if anderer.Character then
			table.insert(ausschliessen, anderer.Character)
		end
	end
	parameter.FilterDescendantsInstances = ausschliessen
	local start = position + Vector3.new(0, 40, 0)
	local treffer = workspace:Raycast(start, Vector3.new(0, -120, 0), parameter)
	if treffer then
		return treffer.Position
	end
	return position
end

local function absetzen(spieler, figur)
	local ziel = Aufenthalt.holen(spieler)
	if not ziel then
		return
	end
	local wurzel = figur:WaitForChild("HumanoidRootPart", 10)
	if not wurzel or figur.Parent == nil then
		return
	end
	task.wait(0.2) -- Roblox setzt die Figur erst an den Spawn, danach versetzen wir sie
	if figur.Parent == nil then
		return
	end
	local boden = bodenUnter(ziel, figur)
	figur:PivotTo(CFrame.new(boden + Vector3.new(0, 3.5, 0)))
end

-- Noch kein gemerkter Ort (neuer Spieler, oder der Spielstand lädt noch):
-- an den Anfang der eigenen Parzelle, vor die eigenen Steinbrüche
local function zurParzelle(spieler, figur)
	local wurzel = figur:WaitForChild("HumanoidRootPart", 10)
	task.wait(0.2)
	if not wurzel or figur.Parent == nil or Aufenthalt.holen(spieler) then
		return
	end
	local nummer = Parzellen.von(spieler)
	if nummer then
		figur:PivotTo(CFrame.new(Parzellen.startPunkt(nummer) + Vector3.new(0, 3.5, 0)) * CFrame.Angles(0, math.rad(90), 0))
	end
end

local function figurDa(spieler, figur)
	if spieler:GetAttribute("AufenthaltGeladen") or Aufenthalt.holen(spieler) then
		task.spawn(absetzen, spieler, figur)
	else
		task.spawn(zurParzelle, spieler, figur)
	end
end

local function spielerKommt(spieler)
	spieler.CharacterAdded:Connect(function(figur)
		figurDa(spieler, figur)
	end)
	-- Der Spielstand wird oft erst nach der ersten Figur geladen: dann jetzt noch absetzen
	spieler:GetAttributeChangedSignal("AufenthaltGeladen"):Connect(function()
		if spieler:GetAttribute("AufenthaltGeladen") and spieler.Character then
			task.spawn(absetzen, spieler, spieler.Character)
		end
	end)
	if spieler.Character then
		figurDa(spieler, spieler.Character)
	end
end

Players.PlayerAdded:Connect(spielerKommt)
for _, spieler in Players:GetPlayers() do
	task.spawn(spielerKommt, spieler)
end
Players.PlayerRemoving:Connect(function(spieler)
	task.defer(Aufenthalt.vergessen, spieler) -- erst nach dem Speichern vergessen
end)

-- Regelmäßig merken, wo jeder steht
task.spawn(function()
	while true do
		task.wait(MERKEN_ALLE)
		for _, spieler in Players:GetPlayers() do
			local figur = spieler.Character
			local humanoid = figur and figur:FindFirstChildOfClass("Humanoid")
			local wurzel = figur and figur:FindFirstChild("HumanoidRootPart")
			if humanoid and wurzel and humanoid.Health > 0 then
				local steht = humanoid.FloorMaterial ~= Enum.Material.Air or humanoid.SeatPart ~= nil
				if steht and wurzel.Position.Y > -50 then
					Aufenthalt.merken(spieler, wurzel.Position)
				end
			end
		end
	end
end)
