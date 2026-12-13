-- Verarbeitung: An der Werkbank werden Rohsteine zu Ziegeln (1 Stein = 1 Ziegel).
--
-- Ablauf:
--   1. Steht der Spieler an der Werkbank, erscheint "Verarbeiten" (ein ProximityPrompt).
--      Drückt er E, schickt der Server "WerkbankOeffnen", und das Fenster geht auf
--      (siehe src/client/Verarbeitung.client.luau).
--   2. Klickt er im Fenster auf "Start", meldet der Client "VerarbeitungStarten".
--   3. Der Server nimmt ALLE Rohsteine aus dem Inventar und legt sie in die Werkbank.
--   4. Die Werkbank arbeitet die Steine nacheinander ab. Jeder Stein dauert
--      "ZeitProStein" Sekunden. Jeder fertige Ziegel landet sofort in
--      Inventar.Ziegel.<Steinart>. Man muss nicht danebenstehen bleiben.
--   5. Man kann jederzeit neue Steine nachlegen, sie kommen hinten dran.
--
-- Damit der Client den Fortschritt anzeigen kann, setzt der Server diese Attribute am Spieler:
--   ZeitProStein      = Sekunden pro Stein (Upgrades können das später senken)
--   WerkbankRest      = so viele Steine liegen noch in der Werkbank (der aktuelle mitgezählt)
--   WerkbankArt       = Steinart, an der gerade gearbeitet wird (z. B. "Granit")
--   WerkbankSteinEnde = Uhrzeit (Server-Zeit), wann der aktuelle Stein fertig ist
--   Werkbank_<Steinart> = so viele Steine dieser Art liegen noch in der Werkbank.
--                       Verlässt der Spieler das Spiel, legt DataStore.server.luau sie
--                       als Rohsteine zurück ins gespeicherte Inventar (nichts geht verloren).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Verarbeitung = GameConfig.Verarbeitung

----------------------------------------------------------------------
-- RemoteEvents anlegen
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

local werkbankOeffnenEvent = neuesRemoteEvent(GameConfig.Remotes.WerkbankOeffnen)
local verarbeitungStartenEvent = neuesRemoteEvent(GameConfig.Remotes.VerarbeitungStarten)
local meldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung) -- kurze Hinweise oben rechts

local function meldung(spieler, text)
	meldungEvent:FireClient(spieler, text)
end

----------------------------------------------------------------------
-- Die Werkbank finden und vorbereiten
----------------------------------------------------------------------

-- Die Werkbank wird von MapSetup gebaut und bekommt den Tag "Werkbank".
-- Das Teil, an dem "Verarbeiten" erscheint: die Tischplatte (PrimaryPart) oder das Teil selbst.
local function hauptteil(werkbank)
	if werkbank:IsA("Model") then
		return werkbank.PrimaryPart or werkbank:FindFirstChildWhichIsA("BasePart")
	end
	return werkbank
end

-- Wo ist die nächste Werkbank, und wie weit ist der Spieler davon weg?
local function abstandZurWerkbank(spieler)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return math.huge
	end
	local naechster = math.huge
	for _, werkbank in CollectionService:GetTagged(GameConfig.Tags.Werkbank) do
		local teil = hauptteil(werkbank)
		if teil then
			naechster = math.min(naechster, (teil.Position - wurzel.Position).Magnitude)
		end
	end
	return naechster
end

-- Zeigt auf der Werkbank den Stein, der gerade bearbeitet wird, und lässt Staub fliegen.
local anzeigeSteine = {} -- [Werkbank] = Teil auf der Tischplatte

local function werkbankVorbereiten(werkbank)
	local teil = hauptteil(werkbank)
	if not teil or teil:FindFirstChild("VerarbeitenPrompt") then
		return
	end

	-- "Verarbeiten" erscheint, wenn man nah genug dran ist
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "VerarbeitenPrompt"
	prompt.ActionText = "Verarbeiten"
	prompt.ObjectText = "Werkbank"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Verarbeitung.Reichweite
	prompt.RequiresLineOfSight = false
	prompt.Parent = teil

	prompt.Triggered:Connect(function(spieler)
		werkbankOeffnenEvent:FireClient(spieler)
	end)

	-- Ein Stein auf der Tischplatte, nur sichtbar, während gearbeitet wird
	local stein = Instance.new("Part")
	stein.Name = "SteinInArbeit"
	stein.Size = GameConfig.ZiegelGroesse * 1.2
	stein.Anchored = true
	stein.CanCollide = false
	stein.CanQuery = false
	stein.Material = Enum.Material.Slate
	stein.Transparency = 1
	stein.CFrame = teil.CFrame * CFrame.new(0, teil.Size.Y / 2 + stein.Size.Y / 2, 0)
	stein.Parent = werkbank

	local staub = Instance.new("ParticleEmitter")
	staub.Name = "Staub"
	staub.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.8) })
	staub.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	staub.Lifetime = NumberRange.new(0.5, 0.9)
	staub.Speed = NumberRange.new(3, 6)
	staub.SpreadAngle = Vector2.new(60, 60)
	staub.EmissionDirection = Enum.NormalId.Top
	staub.Rate = 0 -- nur auf Knopfdruck
	staub.Parent = stein

	anzeigeSteine[werkbank] = stein
end

for _, werkbank in CollectionService:GetTagged(GameConfig.Tags.Werkbank) do
	werkbankVorbereiten(werkbank)
end
CollectionService:GetInstanceAddedSignal(GameConfig.Tags.Werkbank):Connect(werkbankVorbereiten)

-- Den Stein auf allen Werkbänken zeigen (art = Steinart) oder verstecken (art = nil)
local function steinAnzeigen(art)
	for _, stein in anzeigeSteine do
		if art then
			stein.Color = art.Farbe
			stein.Transparency = 0
		else
			stein.Transparency = 1
		end
	end
end

local function staubPusten(art)
	for _, stein in anzeigeSteine do
		local staub = stein:FindFirstChild("Staub")
		if staub then
			staub.Color = ColorSequence.new(art.Farbe:Lerp(Color3.new(1, 1, 1), 0.4))
			staub:Emit(12)
		end
	end
end

----------------------------------------------------------------------
-- Spieler vorbereiten
----------------------------------------------------------------------

-- Was liegt bei welchem Spieler gerade in der Werkbank?
local warteschlange = {} -- [spieler] = { Rohstein = 5, Granit = 2, ... }
local laeuft = {} -- [spieler] = true, solange die Werkbank arbeitet

local function spielerVorbereiten(spieler)
	-- ZeitProStein setzt src/server/Fortschritt.luau (Fähigkeit "Geübte Hände" macht sie kürzer)
	spieler:SetAttribute("WerkbankRest", 0)
	spieler:SetAttribute("WerkbankArt", nil)
	spieler:SetAttribute("WerkbankSteinEnde", nil)
end

Players.PlayerAdded:Connect(spielerVorbereiten)
for _, spieler in Players:GetPlayers() do
	spielerVorbereiten(spieler)
end

Players.PlayerRemoving:Connect(function(spieler)
	warteschlange[spieler] = nil
	laeuft[spieler] = nil
end)

local function steineInWarteschlange(spieler)
	local summe = 0
	for _, anzahl in warteschlange[spieler] or {} do
		summe += anzahl
	end
	return summe
end

-- Schreibt, wie viele Steine jeder Art noch in der Werkbank liegen, als Attribute an den Spieler
local function werkbankInhaltMerken(spieler)
	local schlange = warteschlange[spieler] or {}
	for _, art in GameConfig.Steinarten do
		local anzahl = schlange[art.Id] or 0
		spieler:SetAttribute("Werkbank_" .. art.Id, if anzahl > 0 then anzahl else nil)
	end
end

----------------------------------------------------------------------
-- Die Werkbank arbeitet: ein Stein nach dem anderen
----------------------------------------------------------------------

-- Nimmt den nächsten Stein aus der Warteschlange (in der Reihenfolge von GameConfig.Steinarten)
local function naechsterStein(spieler)
	local schlange = warteschlange[spieler]
	if not schlange then
		return nil
	end
	for _, art in GameConfig.Steinarten do
		if (schlange[art.Id] or 0) > 0 then
			return art
		end
	end
	return nil
end

local durchlauf = {} -- [spieler] = Nummer; ändert sich beim Rebirth, dann hört die alte Werkbank auf

local function arbeiten(spieler)
	laeuft[spieler] = true
	durchlauf[spieler] = (durchlauf[spieler] or 0) + 1
	local meinDurchlauf = durchlauf[spieler]
	while spieler.Parent do
		local art = naechsterStein(spieler)
		if not art then
			break
		end

		-- Zeit pro Stein jedes Mal neu lesen: So wirkt ein Upgrade sofort.
		local zeit = spieler:GetAttribute("ZeitProStein") or Verarbeitung.ZeitProStein
		spieler:SetAttribute("WerkbankRest", steineInWarteschlange(spieler))
		spieler:SetAttribute("WerkbankArt", art.Id)
		spieler:SetAttribute("WerkbankSteinEnde", workspace:GetServerTimeNow() + zeit)
		steinAnzeigen(art)

		task.wait(zeit)
		if durchlauf[spieler] ~= meinDurchlauf then
			return -- Rebirth: Die Werkbank wurde schon geleert
		end
		if not spieler.Parent or not warteschlange[spieler] then
			break -- Spieler hat das Spiel verlassen
		end

		-- Stein fertig: aus der Werkbank raus, Ziegel ins Inventar
		warteschlange[spieler][art.Id] -= 1
		werkbankInhaltMerken(spieler)
		local ziegel = spieler:FindFirstChild("Inventar") and spieler.Inventar:FindFirstChild("Ziegel")
		if ziegel and ziegel:FindFirstChild(art.Id) then
			ziegel[art.Id].Value += 1
		end
		staubPusten(art)
	end

	laeuft[spieler] = nil
	steinAnzeigen(nil)
	if spieler.Parent then
		spieler:SetAttribute("WerkbankRest", 0)
		spieler:SetAttribute("WerkbankArt", nil)
		spieler:SetAttribute("WerkbankSteinEnde", nil)
		meldung(spieler, "Die Werkbank ist fertig! Deine Ziegel sind im Inventar.")
	end
end

----------------------------------------------------------------------
-- "Start" im Fenster gedrückt: alle Rohsteine in die Werkbank legen
----------------------------------------------------------------------

verarbeitungStartenEvent.OnServerEvent:Connect(function(spieler)
	-- Steht der Spieler wirklich an der Werkbank? (Der Client könnte schummeln.)
	if abstandZurWerkbank(spieler) > Verarbeitung.Reichweite + 5 then
		meldung(spieler, "Geh näher an die Werkbank.")
		return
	end

	local inventar = spieler:FindFirstChild("Inventar")
	if not inventar then
		return
	end

	warteschlange[spieler] = warteschlange[spieler] or {}
	local schlange = warteschlange[spieler]
	local eingelegt = 0
	for _, art in GameConfig.Steinarten do
		local anzahl = inventar:FindFirstChild(art.Id)
		if anzahl and anzahl.Value > 0 then
			schlange[art.Id] = (schlange[art.Id] or 0) + anzahl.Value
			eingelegt += anzahl.Value
			anzahl.Value = 0
		end
	end

	if eingelegt == 0 then
		meldung(spieler, "Du hast keine Steine dabei. Hol welche aus der Grube!")
		return
	end

	spieler:SetAttribute("WerkbankRest", steineInWarteschlange(spieler))
	werkbankInhaltMerken(spieler)
	meldung(spieler, eingelegt .. " Steine in die Werkbank gelegt.")

	if not laeuft[spieler] then
		task.spawn(arbeiten, spieler)
	end
end)

-- Rebirth: Die Werkbank wird geleert (die Steine darin sind weg)
local Fortschritt = require(script.Parent.Fortschritt)
Fortschritt.RebirthPassiert.Event:Connect(function(spieler)
	durchlauf[spieler] = (durchlauf[spieler] or 0) + 1
	warteschlange[spieler] = nil
	laeuft[spieler] = nil
	werkbankInhaltMerken(spieler)
	steinAnzeigen(nil)
	spieler:SetAttribute("WerkbankRest", 0)
	spieler:SetAttribute("WerkbankArt", nil)
	spieler:SetAttribute("WerkbankSteinEnde", nil)
end)

Players.PlayerRemoving:Connect(function(spieler)
	durchlauf[spieler] = nil
end)

print("[Server] Verarbeitung bereit")
