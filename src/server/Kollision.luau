-- Kollision: Wer stößt mit wem zusammen? (Roblox "Collision Groups")
--
-- Zwei Gruppen (Namen in GameConfig.Kollision):
--   "Fahrzeuge"  alle Teile aller Fahrzeuge (eigene Fahrzeuge, Kutsche, Grabmaschine)
--   "Spieler"    alle Teile jeder Spielfigur
--   "Deko"       kleine Deko wie Büsche, Blumenkübel und Töpfe
-- Regeln:
--   Fahrzeuge  <-> Fahrzeuge  stoßen NICHT zusammen (man fährt durch fremde Wagen hindurch)
--   Fahrzeuge  <-> Spieler    stoßen NICHT zusammen (niemand wird umgefahren oder schiebt Wagen weg)
--   Fahrzeuge  <-> Deko       stoßen NICHT zusammen (kein Hängenbleiben an Büschen und Kübeln)
--   alles andere (Straße, Häuser, Bäume) bleibt fest wie immer.
--
-- Benutzen:
--   local Kollision = require(script.Parent.Kollision)
--   Kollision.einrichten()        -- einmal, darf auch mehrmals aufgerufen werden
--   Kollision.fahrzeug(modell)    -- alle Teile des Modells (auch später dazukommende) in "Fahrzeuge"
--   Kollision.deko(modellOderTeil) -- kleine Deko in "Deko" (richtet die Gruppen selbst ein)

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local FAHRZEUGE = GameConfig.Kollision.Fahrzeuge
local SPIELER = GameConfig.Kollision.Spieler
local DEKO = GameConfig.Kollision.Deko

local Kollision = {}

local eingerichtet = false

local function gruppeAnlegen(name)
	local ok, schon = pcall(function()
		return PhysicsService:IsCollisionGroupRegistered(name)
	end)
	if not (ok and schon) then
		pcall(function()
			PhysicsService:RegisterCollisionGroup(name)
		end)
	end
end

-- Alle Teile von "wurzel" (und alle, die später dazukommen) in die Gruppe stecken
local function inGruppe(wurzel, gruppe)
	local function setzen(teil)
		if teil:IsA("BasePart") then
			teil.CollisionGroup = gruppe
		end
	end
	setzen(wurzel)
	for _, teil in wurzel:GetDescendants() do
		setzen(teil)
	end
	return wurzel.DescendantAdded:Connect(setzen)
end

function Kollision.fahrzeug(modell)
	return inGruppe(modell, FAHRZEUGE)
end

-- Kleine Deko: Fahrzeuge fahren hindurch (Spieler nicht). Gibt das Modell/Teil zurück.
function Kollision.deko(wurzel)
	Kollision.einrichten()
	local function setzen(teil)
		if teil:IsA("BasePart") then
			teil.CollisionGroup = DEKO
		end
	end
	setzen(wurzel)
	for _, teil in wurzel:GetDescendants() do
		setzen(teil)
	end
	return wurzel
end

function Kollision.figur(figur)
	return inGruppe(figur, SPIELER)
end

function Kollision.einrichten()
	if eingerichtet then
		return
	end
	eingerichtet = true
	gruppeAnlegen(FAHRZEUGE)
	gruppeAnlegen(SPIELER)
	gruppeAnlegen(DEKO)
	pcall(function()
		PhysicsService:CollisionGroupSetCollidable(FAHRZEUGE, FAHRZEUGE, false)
		PhysicsService:CollisionGroupSetCollidable(FAHRZEUGE, SPIELER, false)
		PhysicsService:CollisionGroupSetCollidable(FAHRZEUGE, DEKO, false)
	end)

	local function spielerDa(spieler)
		spieler.CharacterAdded:Connect(Kollision.figur)
		if spieler.Character then
			Kollision.figur(spieler.Character)
		end
	end
	Players.PlayerAdded:Connect(spielerDa)
	for _, spieler in Players:GetPlayers() do
		spielerDa(spieler)
	end
end

return Kollision
