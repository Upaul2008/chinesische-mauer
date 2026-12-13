-- Rebirth: Neu anfangen, wenn die Mauer lang genug ist, und dafür verzauberte Steine bekommen.
-- Die Mauer ist endlos. Für den Rebirth braucht man eine bestimmte Zahl fertiger Abschnitte,
-- und dieses Ziel wird mit jedem Rebirth größer (GameConfig.rebirthZiel).
--
-- Ablauf:
--   1. Neben der Mauer steht ein Rebirth-Altar mit einer lila Kugel.
--   2. Drückst du dort E, zeigt der Client ein Fenster: was zurückgesetzt wird, was bleibt
--      und wie viele Abschnitte die Mauer schon hat.
--   3. Klickst du auf "Neu anfangen", schickt der Client "RebirthBestaetigen".
--   4. Der Server prüft, ob die Mauer wirklich lang genug ist, und setzt dann zurück:
--      Gold, Steine, Ziegel, Funde, Werkbank, Hacken, Upgrades und die Mauer.
--      Es bleiben: Skilltree, Skillpunkte, Fahrzeuge.
--   5. Dafür gibt es: mehr Gold pro Ziegel (verzauberte Steine) und ein paar Skillpunkte.
--      Danach wird sofort gespeichert und du stehst wieder am Start beim Steinbruch.
--
-- Einstellungen: GameConfig.Rebirth

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local BauHelfer = require(script.Parent.BauHelfer)
local Fortschritt = require(script.Parent.Fortschritt)
local MauerSlots = require(script.Parent.MauerSlots)

local Einstellungen = GameConfig.Rebirth
local LILA = Color3.fromRGB(170, 90, 255)

----------------------------------------------------------------------
-- RemoteEvents
----------------------------------------------------------------------

local remotesOrdner = ReplicatedStorage:FindFirstChild("Remotes")
if not remotesOrdner then
	remotesOrdner = Instance.new("Folder")
	remotesOrdner.Name = "Remotes"
	remotesOrdner.Parent = ReplicatedStorage
end

local function neuesRemoteEvent(name)
	local event = remotesOrdner:FindFirstChild(name)
	if not event then
		event = Instance.new("RemoteEvent")
		event.Name = name
		event.Parent = remotesOrdner
	end
	return event
end

local fensterEvent = neuesRemoteEvent(GameConfig.Remotes.RebirthFenster)
local bestaetigenEvent = neuesRemoteEvent(GameConfig.Remotes.RebirthBestaetigen)
local meldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung)

local function meldung(spieler, text)
	meldungEvent:FireClient(spieler, text)
end

----------------------------------------------------------------------
-- Der Altar
----------------------------------------------------------------------

local ordner = BauHelfer.neuerOrdner("RebirthAltar", workspace)
local p = Einstellungen.AltarPosition

BauHelfer.neuesTeil("Sockel", Vector3.new(10, 1, 10), p + Vector3.new(0, 0.5, 0), Color3.fromRGB(110, 105, 100), Enum.Material.Slate, ordner)
BauHelfer.neuesTeil("Stufe", Vector3.new(7, 1, 7), p + Vector3.new(0, 1.5, 0), Color3.fromRGB(130, 125, 118), Enum.Material.Slate, ordner)
local saeule = BauHelfer.neuesTeil("Saeule", Vector3.new(2.5, 4, 2.5), p + Vector3.new(0, 4, 0), Color3.fromRGB(150, 145, 135), Enum.Material.Marble, ordner)

local kugel = BauHelfer.neuesTeil("Kugel", Vector3.new(3, 3, 3), p + Vector3.new(0, 7.6, 0), LILA, Enum.Material.Neon, ordner)
kugel.Shape = Enum.PartType.Ball
kugel.CanCollide = false

local licht = Instance.new("PointLight")
licht.Color = LILA
licht.Range = 14
licht.Brightness = 2
licht.Parent = kugel

local funkeln = Instance.new("ParticleEmitter")
funkeln.Color = ColorSequence.new(LILA, Color3.new(1, 1, 1))
funkeln.LightEmission = 1
funkeln.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
funkeln.Lifetime = NumberRange.new(1, 2)
funkeln.Speed = NumberRange.new(1, 3)
funkeln.SpreadAngle = Vector2.new(180, 180)
funkeln.Rate = 8
funkeln.Parent = kugel

BauHelfer.neuesSchild("Rebirth", p + Vector3.new(0, 12, 0), ordner)

-- Die Kugel schwebt langsam auf und ab
task.spawn(function()
	local start = kugel.Position
	while kugel.Parent do
		kugel.Position = start + Vector3.new(0, math.sin(os.clock() * 1.5) * 0.4, 0)
		task.wait(0.05)
	end
end)

local prompt = Instance.new("ProximityPrompt")
prompt.Name = "Rebirth"
prompt.ActionText = "Rebirth ansehen"
prompt.ObjectText = "Rebirth-Altar"
prompt.KeyboardKeyCode = Enum.KeyCode.E
prompt.MaxActivationDistance = 10
prompt.RequiresLineOfSight = false
prompt.Parent = saeule

local function amAltar(spieler)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	return wurzel ~= nil and (wurzel.Position - saeule.Position).Magnitude <= 16
end

local function zielFuer(spieler)
	return GameConfig.rebirthZiel(spieler:GetAttribute("Rebirths") or 0)
end

local function mauerBereit(spieler)
	if RunService:IsStudio() and GameConfig.Test.RebirthOhneMauer then
		return true -- zum Testen in Studio (siehe GameConfig.Test)
	end
	return MauerSlots.fertigeAbschnitte() >= zielFuer(spieler)
end

prompt.Triggered:Connect(function(spieler)
	fensterEvent:FireClient(spieler, mauerBereit(spieler), MauerSlots.fertigeAbschnitte(), zielFuer(spieler))
end)

----------------------------------------------------------------------
-- Rebirth ausführen
----------------------------------------------------------------------

local laeuft = {} -- [spieler] = true, gegen Doppelklicks

local function zahlenAufNull(ordner)
	if not ordner then
		return
	end
	for _, wert in ordner:GetChildren() do
		if wert:IsA("IntValue") then
			wert.Value = 0
		end
	end
end

bestaetigenEvent.OnServerEvent:Connect(function(spieler)
	if laeuft[spieler] or not amAltar(spieler) then
		return
	end
	if not mauerBereit(spieler) then
		meldung(spieler, "Deine Mauer braucht erst " .. zielFuer(spieler) .. " fertige Abschnitte!")
		return
	end
	laeuft[spieler] = true

	-- Gold, Steine, Ziegel und Funde auf 0
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	if gold then
		gold.Value = 0
	end
	local inventar = spieler:FindFirstChild("Inventar")
	zahlenAufNull(inventar)
	zahlenAufNull(inventar and inventar:FindFirstChild("Ziegel"))
	zahlenAufNull(inventar and inventar:FindFirstChild("Funde"))

	-- Die Mauer fängt wieder mit dem ersten Abschnitt an (das Spiel ist für einen Spieler gedacht)
	MauerSlots.zuruecksetzen()

	-- Hacken und Upgrades zurück, Rebirth zählen, Skillpunkte schenken.
	-- Danach leert die Werkbank sich und der Spielstand wird gespeichert.
	Fortschritt.rebirth(spieler)

	-- Zurück zum Start beim Steinbruch
	local figur = spieler.Character
	if figur then
		figur:PivotTo(CFrame.new(GameConfig.SpawnPosition + Vector3.new(0, 4, 0)))
	end

	local bonus = spieler:GetAttribute("Verzauberung") or 1
	meldung(spieler, "Rebirth " .. (spieler:GetAttribute("Rebirths") or 1) .. "! Deine Steine sind verzaubert: x"
		.. (math.floor(bonus * 10 + 0.5) / 10) .. " Gold pro Ziegel, +" .. Einstellungen.SkillpunkteProRebirth .. " Skillpunkte.")
	laeuft[spieler] = nil
end)

Players.PlayerRemoving:Connect(function(spieler)
	laeuft[spieler] = nil
end)

print("[Server] Rebirth bereit")
