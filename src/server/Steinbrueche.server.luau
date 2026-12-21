-- Steinbrüche: freischalten am Zaun und eigene Leitern in der Grube.
--
-- Freischalten:
--   Gesperrte Steinbrüche haben einen Zaun um die Grube (baut MapSetup.server.luau).
--   Auf der Straßenseite hängt ein Schild mit einem Knopf (ProximityPrompt "Freischalten").
--   Wer genug Gold hat, zahlt einmal und darf dort für immer graben (bleibt auch nach Rebirth).
--   Gespeichert wird das in Fortschritt.luau (Steinbrueche) und DataStore.server.luau.
--   Den Zaun macht der Client für dich durchsichtig (src/client/Steinbrueche.client.luau).
--
-- Leitern:
--   Mit der Taste L (oder dem Knopf unten) stellt man in der Grube eine Leiter auf.
--   Sie steht direkt vor dir und reicht bis ganz nach oben. Der Stein, der im Weg ist,
--   wird dafür weggeräumt. Jeder Spieler hat höchstens eine eigene Leiter; nach
--   GameConfig.Leiter.Dauer Sekunden verschwindet sie wieder.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Pruefen = require(ReplicatedStorage.Shared.Pruefen)
local Fortschritt = require(script.Parent.Fortschritt)
local GrubeBau = require(script.Parent.Grube)

local Leiter = GameConfig.Leiter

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

local meldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung)
local leiterEvent = neuesRemoteEvent(Leiter.Remote)

local function meldung(spieler, text)
	meldungEvent:FireClient(spieler, text)
end

----------------------------------------------------------------------
-- Freischalten am Zaun
----------------------------------------------------------------------

local function zaunVorbereiten(teil)
	local knopf = teil:FindFirstChild("Freischalten")
	if not knopf then
		return
	end
	knopf.Triggered:Connect(function(spieler)
		-- Jeder schaltet nur die Steinbrüche auf seiner eigenen Parzelle frei
		if teil:GetAttribute("Parzelle") and teil:GetAttribute("Parzelle") ~= GameConfig.parzelleVon(spieler) then
			meldung(spieler, "Das ist nicht deine Parzelle. Deine Steinbrüche stehen hinter der Fahne mit deinem Namen.")
			return
		end
		if not Pruefen.spielstandBereit(spieler) then
			meldung(spieler, Pruefen.LAEDT_TEXT)
			return
		end
		local ok, text = Fortschritt.steinbruchKaufen(spieler, teil:GetAttribute("SteinbruchId"))
		if text then
			meldung(spieler, text)
		end
		if ok then
			-- Kleiner Jubel: Konfetti-Funken am Schild
			local funken = Instance.new("ParticleEmitter")
			funken.Color = ColorSequence.new(Color3.fromRGB(255, 220, 90), Color3.fromRGB(255, 140, 60))
			funken.LightEmission = 1
			funken.Size = NumberSequence.new(0.5, 0)
			funken.Lifetime = NumberRange.new(0.6, 1.2)
			funken.Speed = NumberRange.new(10, 20)
			funken.SpreadAngle = Vector2.new(180, 180)
			funken.Rate = 0
			funken.Parent = teil
			funken:Emit(120)
			task.delay(2, function()
				funken:Destroy()
			end)
		end
	end)
end

CollectionService:GetInstanceAddedSignal("SteinbruchZaun"):Connect(zaunVorbereiten)
for _, teil in CollectionService:GetTagged("SteinbruchZaun") do
	zaunVorbereiten(teil)
end

----------------------------------------------------------------------
-- Leiter aufstellen
----------------------------------------------------------------------

local eigeneLeiter = {} -- [spieler] = TrussPart
local letzteLeiter = {} -- [spieler] = Zeit

Players.PlayerRemoving:Connect(function(spieler)
	if eigeneLeiter[spieler] then
		eigeneLeiter[spieler]:Destroy()
	end
	eigeneLeiter[spieler] = nil
	letzteLeiter[spieler] = nil
end)

leiterEvent.OnServerEvent:Connect(function(spieler)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return
	end
	local grube = GrubeBau.finden(wurzel.Position)
	if not grube then
		meldung(spieler, "Leitern kannst du nur unten in einer Grube aufstellen.")
		return
	end
	-- Die Leiter räumt den Stein über sich weg. In fremden Gruben darf man das nicht.
	if grube.Parzelle ~= GameConfig.parzelleVon(spieler) then
		meldung(spieler, "Das ist nicht deine Grube. Nimm die festen Leitern an den Ecken.")
		return
	end
	-- Die Füße stehen etwa 3 Studs unter der Mitte der Figur
	local unten = wurzel.Position.Y - 3
	if unten > -3 then
		meldung(spieler, "Du bist doch schon oben!")
		return
	end
	local jetzt = os.clock()
	if letzteLeiter[spieler] and jetzt - letzteLeiter[spieler] < Leiter.Pause then
		return
	end
	letzteLeiter[spieler] = jetzt

	-- Direkt vor dem Spieler (in Blickrichtung), aber nicht außerhalb der Grube
	local blick = wurzel.CFrame.LookVector * Vector3.new(1, 0, 1)
	if blick.Magnitude < 0.1 then
		blick = Vector3.new(0, 0, -1)
	end
	local stelle = wurzel.Position + blick.Unit * 1.8
	local min, max = GameConfig.grubenEcken(grube.Bruch, grube.Parzelle)
	local x = math.clamp(stelle.X, min.X + 1, max.X - 1)
	local z = math.clamp(stelle.Z, min.Z + 1, max.Z - 1)
	local oben = 2 -- ragt oben 2 Studs über den Rand
	local hoehe = oben - unten

	-- Stein, der über dem Spieler im Weg ist, wegräumen (gibt keine Steine)
	local frei = hoehe - 1
	workspace.Terrain:FillBlock(CFrame.new(x, unten + 1 + frei / 2, z), Vector3.new(4, frei, 4), Enum.Material.Air)

	-- Alte Leiter weg, neue hin
	if eigeneLeiter[spieler] then
		eigeneLeiter[spieler]:Destroy()
	end
	local leiter = Instance.new("TrussPart")
	leiter.Name = "Leiter_" .. spieler.Name
	leiter.Size = Vector3.new(2, hoehe, 2)
	leiter.CFrame = CFrame.lookAt(Vector3.new(x, unten + hoehe / 2, z), Vector3.new(wurzel.Position.X, unten + hoehe / 2, wurzel.Position.Z))
	leiter.Anchored = true
	leiter.Color = Color3.fromRGB(190, 140, 70)
	leiter.Material = Enum.Material.Wood
	leiter:SetAttribute("Grube", grube.Id)
	leiter.Parent = GrubeBau.leiternOrdner()
	eigeneLeiter[spieler] = leiter

	-- Leiter "wächst" kurz nach oben (sieht besser aus als einfach da sein)
	local staub = Instance.new("ParticleEmitter")
	staub.Color = ColorSequence.new(Color3.fromRGB(160, 140, 110))
	staub.Size = NumberSequence.new(1.2, 0)
	staub.Lifetime = NumberRange.new(0.4, 0.8)
	staub.Speed = NumberRange.new(3, 6)
	staub.SpreadAngle = Vector2.new(90, 90)
	staub.Rate = 0
	staub.Parent = leiter
	staub:Emit(30)

	meldung(spieler, "Leiter steht! Lauf dagegen (W), um hochzuklettern.")

	task.delay(Leiter.Dauer, function()
		if leiter.Parent then
			leiter:Destroy()
		end
		if eigeneLeiter[spieler] == leiter then
			eigeneLeiter[spieler] = nil
		end
	end)
end)

print("[Server] Steinbrüche und Leitern bereit")
