-- WagenAnimation (Client): Räder drehen sich und Zugtiere laufen, wenn ein Wagen fährt.
--
-- Jeder Wagen und die Postkutsche haben den Tag GameConfig.Tags.WagenAnimation.
-- Darin gibt es zwei Arten von Gelenken (Motor6D, gebaut in src/server/FahrzeugModelle.luau):
--   "Radgelenk"   Attribut Radius: dreht sich passend zur gefahrenen Strecke
--   "Beingelenk"  Attribute Phase und Schritt: schwingt vor und zurück, je schneller, desto weiter
-- Das macht nur dieser Computer (sieht nur so aus), die Physik ändert sich dadurch nicht.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local TAG = GameConfig.Tags.WagenAnimation
local SICHTWEITE = 260 -- weiter weg sieht man die Beine eh nicht, das spart Rechenzeit
local BEIN_WINKEL = 0.55 -- so weit (Bogenmaß) schwingen die Beine beim schnellen Laufen

local wagen = {} -- [modell] = { Raeder = {...}, Beine = {...}, Weg = 0, Letzte = Vector3, Schwung = 0 }

local function hinzu(modell)
	if not modell:IsA("Model") then
		return
	end
	local eintrag = { Raeder = {}, Beine = {}, Weg = 0, Letzte = nil, Schwung = 0 }
	for _, g in modell:GetDescendants() do
		if g:IsA("Motor6D") then
			if g.Name == "Radgelenk" then
				table.insert(eintrag.Raeder, { Gelenk = g, Radius = g:GetAttribute("Radius") or 1.5 })
			elseif g.Name == "Beingelenk" then
				table.insert(eintrag.Beine, { Gelenk = g, Phase = g:GetAttribute("Phase") or 0, Schritt = g:GetAttribute("Schritt") or 5 })
			end
		end
	end
	wagen[modell] = eintrag
end

for _, modell in CollectionService:GetTagged(TAG) do
	hinzu(modell)
end
CollectionService:GetInstanceAddedSignal(TAG):Connect(function(modell)
	task.defer(hinzu, modell) -- erst warten, bis alle Teile da sind
end)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(modell)
	wagen[modell] = nil
end)

RunService.Stepped:Connect(function(_, dt)
	if dt <= 0 then
		return
	end
	local kamera = workspace.CurrentCamera
	local auge = if kamera then kamera.CFrame.Position else Vector3.zero
	for modell, e in wagen do
		local teil = modell.PrimaryPart
		if not teil or not modell:IsDescendantOf(workspace) then
			continue
		end
		local position = teil.Position
		local vorwaerts = 0
		if e.Letzte then
			local weg = position - e.Letzte
			-- Ein großer Sprung (Rufen, Teleport) zählt nicht als Fahren
			if weg.Magnitude < 25 then
				vorwaerts = weg:Dot(teil.CFrame.LookVector)
			end
		end
		e.Letzte = position
		if (position - auge).Magnitude > SICHTWEITE then
			continue
		end
		e.Weg += vorwaerts
		local tempo = math.abs(vorwaerts) / dt
		-- Schwung der Beine: wird weich größer und kleiner (bleibt der Wagen stehen, stehen die Beine still)
		local ziel = math.clamp(tempo / 25, 0, 1)
		e.Schwung += (ziel - e.Schwung) * math.min(1, dt * 6)

		for _, rad in e.Raeder do
			rad.Gelenk.Transform = CFrame.Angles(-e.Weg / rad.Radius, 0, 0)
		end
		for _, bein in e.Beine do
			local winkel = math.sin(e.Weg / bein.Schritt * 2 * math.pi + bein.Phase) * BEIN_WINKEL * e.Schwung
			bein.Gelenk.Transform = CFrame.Angles(winkel, 0, 0)
		end
	end
end)
