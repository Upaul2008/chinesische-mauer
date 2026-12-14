-- Grubenkamera: Wer tief in der Grube gräbt, steht in einem engen Schacht aus Terrain.
-- Die normale Roblox-Kamera rückt dann bis in den Kopf der Figur, und man sieht nichts mehr.
-- Darum schaut die Kamera in der Grube von schräg oben in das Loch hinein.
-- Drehen mit der rechten Maustaste geht weiter, nur die Höhe stellt dieses Skript ein.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local spieler = Players.LocalPlayer

local AB_TIEFE = 3 -- erst ab so vielen Studs unter dem Grubenrand greift die Grubenkamera
local HOEHE = 14 -- so hoch über dem Kopf sitzt die Kamera
local ABSTAND = 7 -- so weit hinter der Figur (waagerecht)
local MIN_ABSTAND = 4 -- näher als das an den Kopf soll die Kamera nie kommen

local strahl = RaycastParams.new()
strahl.FilterType = Enum.RaycastFilterType.Exclude

local warInGrube = false -- hat die Grubenkamera im letzten Bild übernommen?

-- Beim Rausklettern schaut die Kamera noch steil von oben. Einmal flacher stellen,
-- danach macht die normale Kamera wieder alles (sie übernimmt die Blickrichtung).
local function normalSchauen(kamera, kopf)
	local blick = kamera.CFrame.LookVector
	local waagerecht = Vector3.new(blick.X, 0, blick.Z)
	if waagerecht.Magnitude < 0.01 then
		return
	end
	local abstand = (kamera.CFrame.Position - kopf.Position).Magnitude
	local von = kopf.Position - waagerecht.Unit * abstand * 0.9 + Vector3.new(0, abstand * 0.4, 0)
	kamera.CFrame = CFrame.lookAt(von, kopf.Position)
end

RunService:BindToRenderStep("GrubenKamera", Enum.RenderPriority.Camera.Value + 1, function()
	local kamera = workspace.CurrentCamera
	local figur = spieler.Character
	local kopf = figur and figur:FindFirstChild("Head")
	if not kopf or kamera.CameraType ~= Enum.CameraType.Custom then
		warInGrube = false
		return
	end
	local bruch = GameConfig.steinbruchBei(kopf.Position)
	local tiefGenug = false
	if bruch then
		local _, oben = GameConfig.grubenEcken(bruch)
		tiefGenug = kopf.Position.Y < oben.Y - AB_TIEFE
	end
	if not tiefGenug then
		-- nicht (mehr) tief in einer Grube: Da kommt die normale Kamera gut zurecht
		if warInGrube then
			warInGrube = false
			normalSchauen(kamera, kopf)
		end
		return
	end
	warInGrube = true

	-- Blickrichtung waagerecht behalten (die bestimmt der Spieler mit der Maus)
	local blick = kamera.CFrame.LookVector
	local waagerecht = Vector3.new(blick.X, 0, blick.Z)
	if waagerecht.Magnitude < 0.01 then
		waagerecht = Vector3.new(0, 0, -1)
	else
		waagerecht = waagerecht.Unit
	end
	local ziel = kopf.Position + Vector3.new(0, HOEHE, 0) - waagerecht * ABSTAND

	-- Liegt Stein dazwischen (z. B. ein Überhang)? Dann direkt von oben, und notfalls bis zum Hindernis.
	strahl.FilterDescendantsInstances = { figur }
	local weg = ziel - kopf.Position
	local treffer = workspace:Raycast(kopf.Position, weg, strahl)
	if treffer then
		ziel = kopf.Position + Vector3.new(0, HOEHE, 0) - waagerecht -- ein klein wenig schräg, sonst kippt die Ansicht
		weg = ziel - kopf.Position
		treffer = workspace:Raycast(kopf.Position, weg, strahl)
		if treffer then
			local frei = (treffer.Position - kopf.Position).Magnitude - 0.5
			ziel = kopf.Position + weg.Unit * math.max(frei, 0.5)
		end
	end
	if (ziel - kopf.Position).Magnitude < MIN_ABSTAND and not treffer then
		return
	end

	kamera.CFrame = CFrame.lookAt(ziel, kopf.Position)
	kamera.Focus = CFrame.new(kopf.Position)
end)
