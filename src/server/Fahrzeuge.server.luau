-- Fahrzeuge (Server): Fahrzeughändler, Fahrzeuge rufen, einsteigen.
--
-- Ablauf:
--   1. Vor dem Fahrzeughändler erscheint "Einkaufen" (E). Dann geht beim Spieler das Händler-Fenster auf.
--   2. Der Client schickt über "FahrzeugAktion":
--        "Kaufen", Id     -> Fahrzeug kaufen (nur direkt am Händler)
--        "Rufen", Id      -> Fahrzeug neben dir hinstellen (überall auf der Karte; ohne Id: das ausgewählte)
--        "Wegschicken"    -> dein Fahrzeug verschwindet wieder
--        "Daten"          -> "Schick mir bitte meine Fahrzeug-Daten"
--   3. Jeder Spieler hat höchstens ein Fahrzeug auf der Karte (Ordner workspace.Fahrzeuge).
--   4. Steigt der Besitzer ein, übernimmt sein Computer die Physik des Fahrzeugs.
--      Gefahren wird dann vom Client (src/client/Fahrzeuge.client.luau), damit es ohne Verzögerung lenkt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local FahrzeugModelle = require(script.Parent.FahrzeugModelle)
local FahrzeugBesitz = require(script.Parent.FahrzeugBesitz)

local Fahren = GameConfig.Fahren
local REICHWEITE = 14 -- so nah (in Studs) muss man zum Kaufen an der Ladentür stehen

----------------------------------------------------------------------
-- RemoteEvents und Vorlagen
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

local aktionEvent = neuesRemoteEvent(Fahren.RemoteAktion)
local datenEvent = neuesRemoteEvent(Fahren.RemoteDaten)
local meldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung)

local function meldung(spieler, text)
	if text then
		meldungEvent:FireClient(spieler, text)
	end
end

local vorlagen = FahrzeugModelle.vorlagenAnlegen()

local fahrzeugOrdner = workspace:FindFirstChild("Fahrzeuge")
if not fahrzeugOrdner then
	fahrzeugOrdner = Instance.new("Folder")
	fahrzeugOrdner.Name = "Fahrzeuge"
	fahrzeugOrdner.Parent = workspace
end

local unterwegs = {} -- [spieler] = Modell des Fahrzeugs, das gerade auf der Karte steht

local function datenSenden(spieler, oeffnen)
	local d = FahrzeugBesitz.datenFuerClient(spieler)
	local modell = unterwegs[spieler]
	d.Unterwegs = if modell and modell.Parent then modell:GetAttribute("FahrzeugId") else nil
	d.Oeffnen = oeffnen == true
	datenEvent:FireClient(spieler, d)
end

FahrzeugBesitz.beiAenderung = function(spieler)
	if spieler.Parent then
		datenSenden(spieler, false)
	end
end

----------------------------------------------------------------------
-- "Einkaufen" am Fahrzeughändler
----------------------------------------------------------------------

local function eingangVorbereiten(eingang)
	if eingang:GetAttribute("LadenId") ~= "Fahrzeuge" or not eingang:IsA("BasePart") or eingang:FindFirstChild("Einkaufen") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Einkaufen"
	prompt.ActionText = eingang:GetAttribute("Aktion") or "Einkaufen"
	prompt.ObjectText = eingang:GetAttribute("Anzeige") or "Fahrzeughändler"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = eingang:GetAttribute("PromptWeite") or 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = eingang
	prompt.Triggered:Connect(function(spieler)
		datenSenden(spieler, true)
	end)
end

for _, eingang in CollectionService:GetTagged(GameConfig.Tags.Laden) do
	eingangVorbereiten(eingang)
end
CollectionService:GetInstanceAddedSignal(GameConfig.Tags.Laden):Connect(eingangVorbereiten)

local function amHaendler(spieler)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return false
	end
	for _, eingang in CollectionService:GetTagged(GameConfig.Tags.Laden) do
		if eingang:GetAttribute("LadenId") == "Fahrzeuge" and (eingang.Position - wurzel.Position).Magnitude <= REICHWEITE then
			return true
		end
	end
	return false
end

----------------------------------------------------------------------
-- Fahrzeug wegschicken und rufen
----------------------------------------------------------------------

local function wegschicken(spieler)
	local modell = unterwegs[spieler]
	unterwegs[spieler] = nil
	if modell then
		modell:Destroy() -- wer drin sitzt, steht danach einfach auf dem Boden
	end
end

-- Die Hauptstraße geht von hier bis hier (siehe MapSetup.server.luau)
local Zonen = GameConfig.Zonen
local STRASSE_VON_X = Zonen.Steinbruch.Position.X + Zonen.Steinbruch.Groesse.X / 2 + 10
local STRASSE_BIS_X = Zonen.Mauer.Position.X - 30

-- Ist an dieser Stelle Platz für das Fahrzeug? (nichts Festes im Weg)
local function istFrei(modell, bodenCFrame, ausnahmen)
	local _, groesse = modell:GetBoundingBox()
	local parameter = OverlapParams.new()
	parameter.FilterType = Enum.RaycastFilterType.Exclude
	parameter.FilterDescendantsInstances = ausnahmen
	parameter.RespectCanCollide = true
	-- Kasten etwas über dem Boden, damit Straße und Bordstein nicht zählen
	local kasten = bodenCFrame * CFrame.new(0, groesse.Y / 2 + 0.8, 0)
	return #workspace:GetPartBoundsInBox(kasten, groesse - Vector3.new(0, 1, 0), parameter) == 0
end

-- Sucht eine gute Stelle für das Fahrzeug: vor dem Spieler, sonst auf der Hauptstraße
local function stelleFinden(spieler, modell)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return nil
	end
	local ausnahmen = { spieler.Character, fahrzeugOrdner }

	-- Blickrichtung des Spielers, nur flach (ohne nach oben/unten)
	local blick = wurzel.CFrame.LookVector * Vector3.new(1, 0, 1)
	if blick.Magnitude < 0.1 then
		blick = Vector3.new(1, 0, 0)
	end
	blick = blick.Unit
	local seite = blick:Cross(Vector3.yAxis) -- nach rechts

	-- 1. Versuch: neben dem Spieler (rechts, dann links, dann vorne)
	local strahl = RaycastParams.new()
	strahl.FilterType = Enum.RaycastFilterType.Exclude
	strahl.FilterDescendantsInstances = ausnahmen
	for _, versatz in { seite * 9, -seite * 9, blick * 12 } do
		local start = wurzel.Position + versatz + Vector3.new(0, 6, 0)
		local treffer = workspace:Raycast(start, Vector3.new(0, -20, 0), strahl)
		-- Nur auf ebenem Boden in normaler Höhe (nicht in der Grube, nicht auf einem Dach, nicht im Wasser)
		if treffer and treffer.Position.Y > -1 and treffer.Position.Y < 1.5 and treffer.Material ~= Enum.Material.Water and treffer.Normal.Y > 0.9 then
			local boden = CFrame.lookAt(treffer.Position, treffer.Position + blick)
			if istFrei(modell, boden, ausnahmen) then
				return boden
			end
		end
	end

	-- 2. Versuch: auf der Hauptstraße, auf der Höhe des Spielers, Richtung Mauer
	local x = math.clamp(wurzel.Position.X, STRASSE_VON_X, STRASSE_BIS_X)
	-- Auf der Brücke nicht, da ist es zu eng zum Hinstellen
	if math.abs(x - GameConfig.FlussX) < GameConfig.FlussBreite / 2 + 20 then
		x = GameConfig.FlussX + GameConfig.FlussBreite / 2 + 25
	end
	for _, z in { 4, -4 } do
		local boden = CFrame.lookAt(Vector3.new(x, 0.2, z), Vector3.new(x + 1, 0.2, z))
		if istFrei(modell, boden, ausnahmen) then
			return boden
		end
	end
	return CFrame.lookAt(Vector3.new(x, 0.2, 4), Vector3.new(x + 1, 0.2, 4))
end

local function einsteigenVorbereiten(spieler, modell)
	local sitz = modell:FindFirstChild("Sitz")
	local fahrgestell = modell.PrimaryPart
	sitz:SetAttribute("Besitzer", spieler.UserId)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Einsteigen"
	prompt.ActionText = "Einsteigen"
	prompt.ObjectText = GameConfig.fahrzeug(modell:GetAttribute("FahrzeugId")).Name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = sitz

	prompt.Triggered:Connect(function(wer)
		local humanoid = wer.Character and wer.Character:FindFirstChildOfClass("Humanoid")
		if wer == spieler and humanoid and humanoid.Health > 0 and not sitz.Occupant then
			sitz:Sit(humanoid)
		end
	end)

	sitz:GetPropertyChangedSignal("Occupant"):Connect(function()
		local humanoid = sitz.Occupant
		prompt.Enabled = humanoid == nil
		if humanoid then
			local wer = Players:GetPlayerFromCharacter(humanoid.Parent)
			if wer ~= spieler then
				-- Nur der Besitzer darf fahren
				task.defer(function()
					local schweiss = sitz:FindFirstChild("SeatWeld")
					if schweiss then
						schweiss:Destroy()
					end
					humanoid.Sit = false
				end)
				return
			end
			-- Der Computer des Fahrers rechnet jetzt die Physik: Lenken ohne Verzögerung
			pcall(function()
				fahrgestell:SetNetworkOwner(spieler)
			end)
		else
			-- Ausgestiegen: Der Server übernimmt wieder, das Fahrzeug bleibt stehen
			pcall(function()
				fahrgestell:SetNetworkOwner(nil)
			end)
		end
	end)
end

local letztesRufen = {} -- [spieler] = Zeit

local function rufen(spieler, fahrzeugId)
	fahrzeugId = fahrzeugId or FahrzeugBesitz.ausgewaehlt(spieler)
	if not fahrzeugId then
		return false, "Du hast noch kein Fahrzeug. Kauf eins beim Fahrzeughändler in der Stadt!"
	end
	if not FahrzeugBesitz.besitzt(spieler, fahrzeugId) then
		return false, nil
	end
	local jetzt = os.clock()
	if letztesRufen[spieler] and jetzt - letztesRufen[spieler] < Fahren.RufenPause then
		return false, "Moment, dein Fahrzeug ist schon unterwegs."
	end
	local humanoid = spieler.Character and spieler.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false, nil
	end
	local vorlage = vorlagen:FindFirstChild(fahrzeugId)
	if not vorlage then
		return false, nil
	end
	letztesRufen[spieler] = jetzt

	-- Wer gerade fährt, steigt erst aus
	if humanoid.SeatPart then
		humanoid.Sit = false
		local schweiss = humanoid.SeatPart:FindFirstChild("SeatWeld")
		if schweiss then
			schweiss:Destroy()
		end
	end

	wegschicken(spieler)
	local modell = vorlage:Clone()
	modell.Name = fahrzeugId .. "_" .. spieler.Name
	modell:SetAttribute("Besitzer", spieler.UserId)

	local boden = stelleFinden(spieler, modell)
	if not boden then
		modell:Destroy()
		return false, nil
	end
	-- Das Fahrgestell liegt 1 Stud über dem Boden des Modells, dazu ein kleines bisschen Luft
	modell:PivotTo(boden * CFrame.new(0, 1.3, 0))
	modell.Parent = fahrzeugOrdner
	unterwegs[spieler] = modell
	einsteigenVorbereiten(spieler, modell)

	FahrzeugBesitz.auswaehlen(spieler, fahrzeugId)
	return true, GameConfig.fahrzeug(fahrzeugId).Name .. " ist da! Geh hin und drück E zum Einsteigen."
end

----------------------------------------------------------------------
-- Knöpfe und Tasten vom Client
----------------------------------------------------------------------

local letzteAktion = {}

aktionEvent.OnServerEvent:Connect(function(spieler, aktion, id)
	if type(aktion) ~= "string" or (id ~= nil and type(id) ~= "string") then
		return
	end
	if aktion == "Daten" then
		datenSenden(spieler, false)
		return
	end
	local jetzt = os.clock()
	if letzteAktion[spieler] and jetzt - letzteAktion[spieler] < 0.25 then
		return
	end
	letzteAktion[spieler] = jetzt

	local ok, text
	if aktion == "Kaufen" then
		if not amHaendler(spieler) then
			meldung(spieler, "Geh näher an den Fahrzeughändler.")
			return
		end
		ok, text = FahrzeugBesitz.kaufen(spieler, id)
	elseif aktion == "Rufen" then
		ok, text = rufen(spieler, id)
	elseif aktion == "Wegschicken" then
		wegschicken(spieler)
		ok, text = true, "Fahrzeug weggeschickt. Mit V kommt es wieder."
	else
		return
	end
	meldung(spieler, text)
	datenSenden(spieler, false)
end)

----------------------------------------------------------------------
-- Aufräumen
----------------------------------------------------------------------

Players.PlayerAdded:Connect(function(spieler)
	FahrzeugBesitz.holen(spieler)
end)

Players.PlayerRemoving:Connect(function(spieler)
	wegschicken(spieler)
	letzteAktion[spieler] = nil
	letztesRufen[spieler] = nil
end)

-- Ein Fahrzeug, das ins Wasser oder in die Tiefe gefallen ist, verschwindet nach einer Weile.
-- Man kann es einfach mit V neu rufen.
task.spawn(function()
	while true do
		task.wait(5)
		for spieler, modell in unterwegs do
			if not modell.Parent or not modell.PrimaryPart or modell.PrimaryPart.Position.Y < -40 then
				wegschicken(spieler)
				if spieler.Parent then
					datenSenden(spieler, false)
				end
			end
		end
	end
end)

print("[Server] Fahrzeughändler bereit")
