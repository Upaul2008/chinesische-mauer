-- Mauer (Server): Ziegel auf die Mauer setzen und dafür Gold bekommen.
--
-- Ablauf:
--   1. Der nächste freie Platz auf der Mauer leuchtet weiß. Dort steht "Ziegel setzen".
--   2. Drückt der Spieler E, nimmt der Server den wertvollsten Ziegel aus
--      Inventar.Ziegel, legt ihn auf den Platz und gibt Gold (Wert der Steinart).
--   3. Hält der Spieler R gedrückt ("Alle setzen"), werden alle Ziegel nacheinander gesetzt.
--   4. Danach springt das Leuchten zum nächsten freien Platz.
--
-- Die Plätze ("Slots") baut MapSetup.server.luau. Jeder hat den Tag "MauerSlot"
-- und die Attribute Lage, Reihe, Spalte und Belegt.
-- Reihenfolge: Lage 1 zuerst (ganz unten), in jeder Lage von einem Ende zum anderen,
-- quer über die ganze Dicke der Mauer.
--
-- Gold liegt in player.leaderstats.Gold. "leaderstats" ist ein besonderer Name:
-- Roblox zeigt alles darin automatisch in der Spielerliste.
--
-- Später (noch nicht gebaut): eigener Mauerabschnitt pro Spieler, Rebirth setzt die Mauer zurück.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local MauerConfig = GameConfig.Mauer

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

local ziegelGesetztEvent = neuesRemoteEvent(GameConfig.Remotes.ZiegelGesetzt)
local meldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung) -- kurze Hinweise oben rechts

local function meldung(spieler, text)
	meldungEvent:FireClient(spieler, text)
end

----------------------------------------------------------------------
-- Gold (leaderstats)
----------------------------------------------------------------------

local function spielerVorbereiten(spieler)
	if spieler:FindFirstChild("leaderstats") then
		return
	end
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats" -- genau so geschrieben, sonst zeigt Roblox es nicht an

	local gold = Instance.new("IntValue")
	gold.Name = "Gold"
	gold.Value = 0
	gold.Parent = leaderstats

	leaderstats.Parent = spieler
end

Players.PlayerAdded:Connect(spielerVorbereiten)
for _, spieler in Players:GetPlayers() do
	spielerVorbereiten(spieler)
end

----------------------------------------------------------------------
-- Die Plätze auf der Mauer in die richtige Reihenfolge bringen
----------------------------------------------------------------------

local slots = {} -- alle Plätze, sortiert: zuerst unten, dann von einem Ende zum anderen
local slotsVeraltet = true -- true = neu sortieren, weil neue Plätze dazugekommen sind

local function slotsSortieren()
	slots = CollectionService:GetTagged(GameConfig.Tags.MauerSlot)
	table.sort(slots, function(a, b)
		local lageA, lageB = a:GetAttribute("Lage") or 0, b:GetAttribute("Lage") or 0
		if lageA ~= lageB then
			return lageA < lageB
		end
		local spalteA, spalteB = a:GetAttribute("Spalte") or 0, b:GetAttribute("Spalte") or 0
		if spalteA ~= spalteB then
			return spalteA < spalteB
		end
		return (a:GetAttribute("Reihe") or 0) < (b:GetAttribute("Reihe") or 0)
	end)
	slotsVeraltet = false
end

local function naechsterFreierSlot()
	if slotsVeraltet then
		slotsSortieren()
	end
	for _, slot in slots do
		if not slot:GetAttribute("Belegt") then
			return slot
		end
	end
	return nil -- Mauer ist voll
end

----------------------------------------------------------------------
-- Das Ziel: ein unsichtbares Teil, das immer auf dem nächsten freien Platz sitzt
-- und die Knöpfe "Ziegel setzen" (E) und "Alle setzen" (R halten) trägt.
----------------------------------------------------------------------

local ziel = Instance.new("Part")
ziel.Name = "MauerZiel"
ziel.Size = Vector3.new(0.2, 0.2, 0.2)
ziel.Anchored = true
ziel.CanCollide = false
ziel.CanQuery = false
ziel.CanTouch = false
ziel.Transparency = 1
ziel.Parent = workspace

local setzenPrompt = Instance.new("ProximityPrompt")
setzenPrompt.Name = "ZiegelSetzen"
setzenPrompt.ActionText = "Ziegel setzen"
setzenPrompt.ObjectText = "Mauer"
setzenPrompt.KeyboardKeyCode = Enum.KeyCode.E
setzenPrompt.HoldDuration = 0
setzenPrompt.MaxActivationDistance = MauerConfig.Reichweite
setzenPrompt.RequiresLineOfSight = false
setzenPrompt.Enabled = false
setzenPrompt.Parent = ziel

local alleSetzenPrompt = Instance.new("ProximityPrompt")
alleSetzenPrompt.Name = "AlleSetzen"
alleSetzenPrompt.ActionText = "Alle setzen"
alleSetzenPrompt.ObjectText = "Mauer"
alleSetzenPrompt.KeyboardKeyCode = Enum.KeyCode.R
alleSetzenPrompt.HoldDuration = MauerConfig.AlleSetzenHalten
alleSetzenPrompt.MaxActivationDistance = MauerConfig.Reichweite
alleSetzenPrompt.RequiresLineOfSight = false
alleSetzenPrompt.UIOffset = Vector2.new(0, 70) -- unter dem ersten Knopf, nicht darüber
alleSetzenPrompt.Enabled = false
alleSetzenPrompt.Parent = ziel

local markierterSlot = nil -- der Platz, der gerade weiß leuchtet

-- Rahmen eines Platzes: weiß und dick für den nächsten Platz, sonst gelb wie in MapSetup
local function rahmenFaerben(slot, istNaechster)
	local rahmen = slot:FindFirstChildWhichIsA("SelectionBox")
	if not rahmen then
		return
	end
	if istNaechster then
		rahmen.Color3 = Color3.new(1, 1, 1)
		rahmen.LineThickness = 0.08
		rahmen.Transparency = 0
	else
		rahmen.Color3 = Color3.fromRGB(255, 220, 60)
		rahmen.LineThickness = 0.04
		-- Die aktuelle Lage leuchtet kräftig, höhere Lagen blass
		local aktuelleLage = if markierterSlot then markierterSlot:GetAttribute("Lage") else 1
		rahmen.Transparency = if slot:GetAttribute("Lage") == aktuelleLage then 0 else 0.7
	end
end

local function zielAktualisieren()
	local slot = naechsterFreierSlot()
	local alteLage = if markierterSlot then markierterSlot:GetAttribute("Lage") else nil

	if markierterSlot and markierterSlot ~= slot and not markierterSlot:GetAttribute("Belegt") then
		rahmenFaerben(markierterSlot, false)
	end
	markierterSlot = slot

	if not slot then
		setzenPrompt.Enabled = false
		alleSetzenPrompt.Enabled = false
		return
	end

	ziel.CFrame = slot.CFrame
	setzenPrompt.Enabled = true
	alleSetzenPrompt.Enabled = true
	rahmenFaerben(slot, true)

	-- Neue Lage angefangen: ihre Rahmen kräftig leuchten lassen
	local neueLage = slot:GetAttribute("Lage")
	if neueLage ~= alteLage then
		for _, andererSlot in slots do
			if andererSlot ~= slot and not andererSlot:GetAttribute("Belegt") then
				rahmenFaerben(andererSlot, false)
			end
		end
	end
end

-- MapSetup baut die Plätze vielleicht erst nach diesem Skript: dann neu sortieren.
CollectionService:GetInstanceAddedSignal(GameConfig.Tags.MauerSlot):Connect(function()
	if not slotsVeraltet then
		slotsVeraltet = true
		task.defer(zielAktualisieren) -- einmal, nachdem alle neuen Plätze da sind
	end
end)
zielAktualisieren()

----------------------------------------------------------------------
-- Einen Ziegel setzen
----------------------------------------------------------------------

-- Der wertvollste Ziegel, den der Spieler dabeihat (oder nil)
local function besterZiegel(spieler)
	local inventar = spieler:FindFirstChild("Inventar")
	local ziegel = inventar and inventar:FindFirstChild("Ziegel")
	if not ziegel then
		return nil, nil
	end
	local beste, besteAnzahl = nil, nil
	for _, art in GameConfig.Steinarten do
		local anzahl = ziegel:FindFirstChild(art.Id)
		if anzahl and anzahl.Value > 0 and (not beste or art.Wert > beste.Wert) then
			beste, besteAnzahl = art, anzahl
		end
	end
	return beste, besteAnzahl
end

local function ziegelAnzahl(spieler)
	local inventar = spieler:FindFirstChild("Inventar")
	local ziegel = inventar and inventar:FindFirstChild("Ziegel")
	local summe = 0
	for _, anzahl in if ziegel then ziegel:GetChildren() else {} do
		if anzahl:IsA("IntValue") then
			summe += anzahl.Value
		end
	end
	return summe
end

-- Den leeren Platz in einen echten Ziegel verwandeln, der von oben hineinfällt
local function ziegelZeigen(slot, art)
	local rahmen = slot:FindFirstChildWhichIsA("SelectionBox")
	if rahmen then
		rahmen:Destroy()
	end

	-- Jeder Ziegel ist ein kleines bisschen heller oder dunkler, damit die Mauer lebendig aussieht
	local helligkeit = (math.random() - 0.5) * 0.16
	local farbe = if helligkeit > 0
		then art.Farbe:Lerp(Color3.new(1, 1, 1), helligkeit)
		else art.Farbe:Lerp(Color3.new(0, 0, 0), -helligkeit)

	local endCFrame = slot.CFrame
	slot.Color = farbe
	slot.Material = Enum.Material.Concrete
	slot.Transparency = 0
	slot.CastShadow = true
	slot.CanCollide = true -- jetzt kann man darauf stehen
	slot.CFrame = endCFrame + Vector3.new(0, 3, 0)
	TweenService:Create(slot, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = endCFrame }):Play()
end

local function abstandZumZiel(spieler)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return math.huge
	end
	return (wurzel.Position - ziel.Position).Magnitude
end

-- Setzt einen Ziegel. Gibt true zurück, wenn es geklappt hat.
local function einenZiegelSetzen(spieler)
	local slot = naechsterFreierSlot()
	if not slot then
		meldung(spieler, "Die Mauer ist fertig! Bald kannst du weiterbauen.")
		return false
	end

	local art, anzahl = besterZiegel(spieler)
	if not art then
		meldung(spieler, "Du hast keine Ziegel. Bring Steine zur Werkbank!")
		return false
	end

	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	if not gold then
		return false
	end

	-- Erst abziehen und belegen, dann zeigen (so kann nichts doppelt passieren)
	anzahl.Value -= 1
	slot:SetAttribute("Belegt", true)
	slot:SetAttribute("Steinart", art.Id)
	gold.Value += art.Wert

	ziegelZeigen(slot, art)
	ziegelGesetztEvent:FireClient(spieler, slot.Position, art.Wert, art.Id)
	zielAktualisieren()
	return true
end

setzenPrompt.Triggered:Connect(function(spieler)
	einenZiegelSetzen(spieler)
end)

-- "Alle setzen": Ziegel nacheinander setzen, bis keine mehr da sind oder die Mauer voll ist
local setztGerade = {} -- [spieler] = true, solange "Alle setzen" läuft

alleSetzenPrompt.Triggered:Connect(function(spieler)
	if setztGerade[spieler] then
		return
	end
	setztGerade[spieler] = true

	local vorher = ziegelAnzahl(spieler)
	local gesetzt = 0
	local goldVorher = spieler.leaderstats.Gold.Value
	while spieler.Parent and einenZiegelSetzen(spieler) do
		gesetzt += 1
		task.wait(MauerConfig.ZeitProZiegel)
		-- Wer weggeht, hört auf zu bauen
		if abstandZumZiel(spieler) > MauerConfig.Reichweite + 15 then
			break
		end
	end

	if spieler.Parent and gesetzt > 0 then
		local verdient = spieler.leaderstats.Gold.Value - goldVorher
		local rest = vorher - gesetzt
		local text = gesetzt .. " Ziegel gesetzt, +" .. verdient .. " Gold!"
		if rest > 0 then
			text ..= " (" .. rest .. " übrig)"
		end
		meldung(spieler, text)
	end
	setztGerade[spieler] = nil
end)

Players.PlayerRemoving:Connect(function(spieler)
	setztGerade[spieler] = nil
end)

print("[Server] Mauer bereit")
