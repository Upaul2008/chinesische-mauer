-- Verarbeitung: An der Werkbank werden Rohsteine zu Ziegeln (1 Stein = 1 Ziegel).
--
-- Ablauf (die Einstellungen stehen in GameConfig.Verarbeitung):
--   1. An der Werkbank erscheint "Verarbeiten" (E). Der Server schickt "WerkbankOeffnen",
--      das Fenster geht auf (siehe src/client/Verarbeitung.client.luau).
--   2. "Einlegen": Alle Rohsteine kommen als eine Ladung in die Werkbank.
--   3. Schmelzen: Der Spieler tippt schnell (Blasebalg). Ist der Balken voll, meldet der Client "Schmelzen".
--   4. Formen: Der Spieler hält gedrückt. Ist der Balken voll, meldet der Client "Formen".
--   5. Abkühlen: Der Server wartet von selbst. Der Spieler darf weggehen.
--   6. Fertig: "Abholen" gibt normale Ziegel. Wer Polieren oder Verzaubern im Skilltree
--      gelernt hat, kann stattdessen veredeln (dauert länger, bringt mehr Gold).
--
-- Schummeln: Der Server merkt sich, wann ein Schritt angefangen hat. Meldet der Client
-- "fertig" zu früh (schneller, als der Schritt mindestens dauert), zählt das nicht.
--
-- Diese Attribute am Spieler liest das Fenster:
--   WerkbankPhase      = "Schmelzen", "Formen", "Abkuehlen", "Fertig", "Poliert", "Verzaubert" (nil = leer)
--   WerkbankAnzahl     = so viele Steine sind in der Ladung
--   WerkbankArt        = wertvollste Steinart in der Ladung (für die Farbe)
--   WerkbankPhaseStart = Server-Zeit, wann der Schritt angefangen hat
--   WerkbankPhaseDauer = so viele Sekunden dauert der Schritt (mit Upgrades)
--   Kann_Poliert, Kann_Verzaubert = true, wenn die Veredelung freigeschaltet ist
--   Werkbank_<Steinart> = so viele Steine dieser Art liegen in der Werkbank.
--                       Verlässt der Spieler das Spiel, legt DataStore.server.luau sie
--                       als Rohsteine zurück ins gespeicherte Inventar (nichts geht verloren).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Fortschritt = require(script.Parent.Fortschritt)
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
local werkbankAktionEvent = neuesRemoteEvent(GameConfig.Remotes.WerkbankAktion)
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

-- Wie weit ist der Spieler von der nächsten Werkbank weg?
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

-- Hat der Spieler Polieren / Verzaubern im Skilltree gelernt? Steht danach als Attribut am Spieler.
local function freischaltenPruefen(spieler)
	if not spieler.Parent then
		return -- schon weg
	end
	for _, veredelung in Verarbeitung.Veredelungen do
		spieler:SetAttribute("Kann_" .. veredelung.Id, Fortschritt.hatGelernt(spieler, veredelung.Faehigkeit) or nil)
	end
end

-- Auf der Werkbank liegt der Stein, an dem gerade gearbeitet wird. Er sieht je nach Schritt
-- anders aus: glühend beim Schmelzen, glänzend nach dem Polieren, funkelnd beim Verzaubern.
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
		freischaltenPruefen(spieler) -- vielleicht hat er gerade im Skilltree etwas gelernt
		werkbankOeffnenEvent:FireClient(spieler)
	end)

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

	-- Staubwolke, wenn ein Schritt fertig ist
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

	-- Feuer beim Schmelzen
	local feuer = Instance.new("Fire")
	feuer.Name = "Feuer"
	feuer.Size = 4
	feuer.Heat = 6
	feuer.Enabled = false
	feuer.Parent = stein

	-- Funkeln beim Verzaubern
	local funkeln = Instance.new("Sparkles")
	funkeln.Name = "Funkeln"
	funkeln.Enabled = false
	funkeln.Parent = stein

	anzeigeSteine[werkbank] = stein
end

for _, werkbank in CollectionService:GetTagged(GameConfig.Tags.Werkbank) do
	werkbankVorbereiten(werkbank)
end
CollectionService:GetInstanceAddedSignal(GameConfig.Tags.Werkbank):Connect(werkbankVorbereiten)

-- Den Stein auf der Werkbank passend zum Schritt zeigen (phase = nil: verstecken)
local function steinAnzeigen(phase, art)
	for _, stein in anzeigeSteine do
		stein.Transparency = if phase then 0 else 1
		stein.Feuer.Enabled = phase == "Schmelzen"
		stein.Funkeln.Enabled = phase == "Verzaubert"
		stein.Reflectance = if phase == "Poliert" then 0.4 else 0
		if phase == "Schmelzen" or phase == "Formen" then
			stein.Material = Enum.Material.Neon -- glühend heiß
			stein.Color = Color3.fromRGB(255, 120, 40)
		elseif phase == "Abkuehlen" then
			stein.Material = Enum.Material.Slate
			stein.Color = Color3.fromRGB(200, 90, 50)
		elseif phase == "Poliert" then
			stein.Material = Enum.Material.SmoothPlastic
			stein.Color = if art then art.Farbe else stein.Color
		elseif phase then
			stein.Material = Enum.Material.Slate
			stein.Color = if art then art.Farbe else stein.Color
		end
	end
end

local function staubPusten(farbe)
	for _, stein in anzeigeSteine do
		local staub = stein:FindFirstChild("Staub")
		if staub then
			staub.Color = ColorSequence.new(farbe:Lerp(Color3.new(1, 1, 1), 0.4))
			staub:Emit(15)
		end
	end
end

----------------------------------------------------------------------
-- Die Ladung in der Werkbank
----------------------------------------------------------------------

-- [spieler] = { Steine = { Granit = 3, ... }, Anzahl = 5, Phase = "Schmelzen", Start = ..., Dauer = ..., Nummer = ... }
local ladungen = {}
local naechsteNummer = 0

-- Wie schnell ist die Werkbank dieses Spielers? (1 = normal, 0.5 = doppelt so schnell)
local function tempo(spieler)
	local zeit = spieler:GetAttribute("ZeitProStein") or Verarbeitung.ZeitProStein
	return zeit / Verarbeitung.ZeitProStein
end

-- Die wertvollste Steinart in der Ladung (für die Farbe auf der Werkbank)
local function besteArt(steine)
	local beste = nil
	for _, art in GameConfig.Steinarten do
		if (steine[art.Id] or 0) > 0 and (not beste or art.Wert > beste.Wert) then
			beste = art
		end
	end
	return beste
end

-- Schreibt alles, was das Fenster wissen muss, als Attribute an den Spieler
local function attributeSetzen(spieler)
	local ladung = ladungen[spieler]
	for _, art in GameConfig.Steinarten do
		local anzahl = ladung and ladung.Steine[art.Id] or 0
		spieler:SetAttribute("Werkbank_" .. art.Id, if anzahl > 0 then anzahl else nil)
	end
	local art = ladung and besteArt(ladung.Steine)
	spieler:SetAttribute("WerkbankPhase", ladung and ladung.Phase)
	spieler:SetAttribute("WerkbankAnzahl", ladung and ladung.Anzahl)
	spieler:SetAttribute("WerkbankArt", art and art.Id)
	spieler:SetAttribute("WerkbankPhaseStart", ladung and ladung.Start)
	spieler:SetAttribute("WerkbankPhaseDauer", ladung and ladung.Dauer)
	steinAnzeigen(ladung and ladung.Phase, art)
end

-- Nächsten Schritt beginnen. schritt = Einstellungen aus GameConfig (für die Dauer) oder nil
local function phaseStarten(spieler, phase, schritt)
	local ladung = ladungen[spieler]
	ladung.Phase = phase
	ladung.Start = workspace:GetServerTimeNow()
	ladung.Dauer = if schritt then GameConfig.schrittDauer(schritt, ladung.Anzahl) * tempo(spieler) else 0
	attributeSetzen(spieler)
end

-- Ist der aktuelle Schritt lange genug gelaufen? (etwas Spielraum für die Verzögerung im Netz)
local function schrittLangGenug(ladung)
	return workspace:GetServerTimeNow() - ladung.Start >= ladung.Dauer - 0.5
end

-- Ziegel ins Inventar legen. veredelungId = nil (normale Ziegel), "Poliert" oder "Verzaubert"
local function ziegelAusgeben(spieler, veredelungId)
	local ladung = ladungen[spieler]
	local ziegelOrdner = spieler:FindFirstChild("Inventar") and spieler.Inventar:FindFirstChild("Ziegel")
	if not ladung or not ziegelOrdner then
		return
	end
	for artId, anzahl in ladung.Steine do
		local name = GameConfig.ziegelName(artId, veredelungId)
		local wert = ziegelOrdner:FindFirstChild(name)
		if not wert then
			wert = Instance.new("IntValue")
			wert.Name = name
			wert.Parent = ziegelOrdner
		end
		wert.Value += anzahl
	end

	local veredelung = veredelungId and GameConfig.veredelung(veredelungId)
	local art = besteArt(ladung.Steine)
	staubPusten(if veredelung then veredelung.Farbe elseif art then art.Farbe else Color3.new(1, 1, 1))
	local wie = if veredelung then string.lower(veredelung.Id) .. "e " else ""
	meldung(spieler, ladung.Anzahl .. " " .. wie .. "Ziegel ins Inventar gelegt!")

	ladungen[spieler] = nil
	attributeSetzen(spieler)
end

-- Abkühlen oder Veredeln: Der Server wartet und macht dann von selbst weiter
local function abwarten(spieler, danach)
	local ladung = ladungen[spieler]
	local nummer = ladung.Nummer
	task.delay(ladung.Dauer, function()
		local jetzt = ladungen[spieler]
		-- Nur weitermachen, wenn es noch dieselbe Ladung ist (nicht nach Rebirth oder Verlassen)
		if spieler.Parent and jetzt and jetzt.Nummer == nummer then
			danach()
		end
	end)
end

local function abkuehlenStarten(spieler)
	phaseStarten(spieler, "Abkuehlen", Verarbeitung.Abkuehlen)
	abwarten(spieler, function()
		freischaltenPruefen(spieler)
		local kannVeredeln = false
		for _, veredelung in Verarbeitung.Veredelungen do
			if spieler:GetAttribute("Kann_" .. veredelung.Id) then
				kannVeredeln = true
			end
		end
		if kannVeredeln then
			phaseStarten(spieler, "Fertig", nil)
			staubPusten(Color3.fromRGB(200, 200, 200))
			meldung(spieler, "Die Ziegel sind abgekühlt! Hol sie an der Werkbank ab oder veredle sie.")
		else
			-- Noch nichts zum Veredeln freigeschaltet: Die Ziegel kommen direkt ins Inventar
			ziegelAusgeben(spieler, nil)
		end
	end)
end

----------------------------------------------------------------------
-- Was der Spieler im Fenster drückt
----------------------------------------------------------------------

local function einlegen(spieler)
	if ladungen[spieler] then
		meldung(spieler, "In der Werkbank liegt schon eine Ladung.")
		return
	end
	local inventar = spieler:FindFirstChild("Inventar")
	if not inventar then
		return
	end

	local steine, anzahl = {}, 0
	for _, art in GameConfig.Steinarten do
		local wert = inventar:FindFirstChild(art.Id)
		if wert and wert.Value > 0 then
			steine[art.Id] = wert.Value
			anzahl += wert.Value
			wert.Value = 0
		end
	end
	if anzahl == 0 then
		meldung(spieler, "Du hast keine Steine dabei. Hol welche aus der Grube!")
		return
	end

	naechsteNummer += 1
	ladungen[spieler] = { Steine = steine, Anzahl = anzahl, Nummer = naechsteNummer }
	phaseStarten(spieler, "Schmelzen", Verarbeitung.Schmelzen)
end

werkbankAktionEvent.OnServerEvent:Connect(function(spieler, aktion)
	if type(aktion) ~= "string" then
		return
	end
	-- Steht der Spieler wirklich an der Werkbank? (Der Client könnte schummeln.)
	if abstandZurWerkbank(spieler) > Verarbeitung.Reichweite + 5 then
		meldung(spieler, "Geh näher an die Werkbank.")
		return
	end

	if aktion == "Einlegen" then
		einlegen(spieler)
		return
	end

	local ladung = ladungen[spieler]
	if not ladung then
		return
	end

	if aktion == "Schmelzen" and ladung.Phase == "Schmelzen" then
		if schrittLangGenug(ladung) then
			staubPusten(Color3.fromRGB(255, 140, 60))
			phaseStarten(spieler, "Formen", Verarbeitung.Formen)
		end
	elseif aktion == "Formen" and ladung.Phase == "Formen" then
		if schrittLangGenug(ladung) then
			staubPusten(Color3.fromRGB(255, 140, 60))
			abkuehlenStarten(spieler)
		end
	elseif aktion == "Abholen" and ladung.Phase == "Fertig" then
		ziegelAusgeben(spieler, nil)
	elseif ladung.Phase == "Fertig" and GameConfig.veredelung(aktion) then
		-- Polieren oder Verzaubern: erst prüfen, ob es freigeschaltet ist
		local veredelung = GameConfig.veredelung(aktion)
		if not Fortschritt.hatGelernt(spieler, veredelung.Faehigkeit) then
			meldung(spieler, veredelung.Name .. " musst du erst im Skilltree (Handwerk) lernen.")
			return
		end
		phaseStarten(spieler, veredelung.Id, veredelung)
		abwarten(spieler, function()
			ziegelAusgeben(spieler, veredelung.Id)
		end)
	end
end)

----------------------------------------------------------------------
-- Spieler kommt, geht oder macht Rebirth
----------------------------------------------------------------------

local function spielerVorbereiten(spieler)
	-- ZeitProStein setzt src/server/Fortschritt.luau (Upgrades und "Geübte Hände" machen sie kürzer)
	attributeSetzen(spieler)
	task.delay(3, freischaltenPruefen, spieler) -- nachdem der Spielstand geladen ist
end

Players.PlayerAdded:Connect(spielerVorbereiten)
for _, spieler in Players:GetPlayers() do
	spielerVorbereiten(spieler)
end

Players.PlayerRemoving:Connect(function(spieler)
	-- Die Attribute Werkbank_<Steinart> bleiben stehen: DataStore legt die Steine zurück ins Inventar.
	ladungen[spieler] = nil
end)

-- Rebirth: Die Werkbank wird geleert (die Steine darin sind weg)
Fortschritt.RebirthPassiert.Event:Connect(function(spieler)
	ladungen[spieler] = nil
	attributeSetzen(spieler)
	freischaltenPruefen(spieler)
end)

print("[Server] Verarbeitung bereit")
