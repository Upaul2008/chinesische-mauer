-- Kräfte (Server): aktive Fähigkeiten aus dem Skilltree (Reiter "Kräfte").
--
-- Der Client schickt "KraftNutzen" mit der Id der Kraft (Taste 1-6 oder Knopf unten am Bildschirm).
-- Fortschritt.kraftNutzen prüft, ob die Kraft gelernt und bereit ist, und rechnet die Werte neu aus.
-- Dieses Skript zeigt dazu ein Leuchten um die Spielfigur, solange die Kraft wirkt.
-- Einstellungen: GameConfig.Kraefte (in src/shared/SkilltreeConfig.luau)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Fortschritt = require(script.Parent.Fortschritt)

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

local kraftEvent = neuesRemoteEvent(GameConfig.KraftRemote)
local meldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung)

local letzte = {} -- [spieler] = Zeit, gegen Dauerfeuer

-- Leuchten in der Farbe der Kraft um die Spielfigur
local function leuchten(spieler, kraft, dauer)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return
	end
	local funken = Instance.new("ParticleEmitter")
	funken.Name = "Kraft_" .. kraft.Id
	funken.Color = ColorSequence.new(kraft.Farbe, Color3.new(1, 1, 1))
	funken.LightEmission = 0.9
	funken.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	funken.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	funken.Lifetime = NumberRange.new(0.5, 1)
	funken.Speed = NumberRange.new(2, 4)
	funken.SpreadAngle = Vector2.new(180, 180)
	funken.Acceleration = Vector3.new(0, 4, 0)
	funken.Rate = 25
	funken.Parent = wurzel
	local licht = Instance.new("PointLight")
	licht.Name = "KraftLicht_" .. kraft.Id
	licht.Color = kraft.Farbe
	licht.Range = 10
	licht.Brightness = 1.5
	licht.Parent = wurzel
	task.delay(dauer, function()
		funken:Destroy()
		licht:Destroy()
	end)
end

kraftEvent.OnServerEvent:Connect(function(spieler, kraftId)
	if type(kraftId) ~= "string" then
		return
	end
	local zeit = os.clock()
	if letzte[spieler] and zeit - letzte[spieler] < 0.3 then
		return
	end
	letzte[spieler] = zeit
	local _, text = Fortschritt.kraftNutzen(spieler, kraftId)
	if text then
		meldungEvent:FireClient(spieler, text)
	end
end)

Fortschritt.KraftAusgeloest.Event:Connect(function(spieler, kraftId, dauer)
	local kraft = GameConfig.kraft(kraftId)
	if kraft then
		leuchten(spieler, kraft, dauer)
	end
end)

Players.PlayerRemoving:Connect(function(spieler)
	letzte[spieler] = nil
end)

print("[Server] Kräfte bereit")
