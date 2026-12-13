-- Abbau (Client): Klick auf einen Block in der Grube und Anzeige des Inventars.
--
-- Was dieses Skript macht:
--   1. Wenn du auf einen Block klickst, blitzt er kurz hell auf, ein paar Steinsplitter
--      fliegen weg, und der Server bekommt Bescheid ("SteinAbbauen").
--   2. Oben rechts steht, wie viele Steine du trägst, z. B. "Steine: 7 / 10",
--      darunter jede Steinart einzeln und deine Funde.
--   3. Kurze Hinweise vom Server (z. B. "Inventar voll!") erscheinen darunter.
--
-- Ob der Schlag wirklich zählt, entscheidet der Server (siehe src/server/Abbau.server.luau).

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Abbau = GameConfig.Abbau

local spieler = Players.LocalPlayer

local remotesOrdner = ReplicatedStorage:WaitForChild("Remotes")
local steinAbbauenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.SteinAbbauen)
local abbauMeldungEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.AbbauMeldung)

----------------------------------------------------------------------
-- Anzeige oben rechts
----------------------------------------------------------------------

local anzeige = Instance.new("ScreenGui")
anzeige.Name = "InventarAnzeige"
anzeige.ResetOnSpawn = false
anzeige.Parent = spieler:WaitForChild("PlayerGui")

local kasten = Instance.new("Frame")
kasten.Name = "Kasten"
kasten.AnchorPoint = Vector2.new(1, 0)
kasten.Position = UDim2.new(1, -16, 0, 16)
kasten.Size = UDim2.fromOffset(220, 0)
kasten.AutomaticSize = Enum.AutomaticSize.Y -- wächst mit, wenn mehr Zeilen dazukommen
kasten.BackgroundColor3 = Color3.fromRGB(40, 35, 30)
kasten.BackgroundTransparency = 0.2
kasten.Parent = anzeige

local ecken = Instance.new("UICorner")
ecken.CornerRadius = UDim.new(0, 10)
ecken.Parent = kasten

local abstand = Instance.new("UIPadding")
abstand.PaddingTop = UDim.new(0, 8)
abstand.PaddingBottom = UDim.new(0, 8)
abstand.PaddingLeft = UDim.new(0, 12)
abstand.PaddingRight = UDim.new(0, 12)
abstand.Parent = kasten

local liste = Instance.new("UIListLayout")
liste.SortOrder = Enum.SortOrder.LayoutOrder
liste.Padding = UDim.new(0, 2)
liste.Parent = kasten

local function neueZeile(reihenfolge, groesse)
	local zeile = Instance.new("TextLabel")
	zeile.BackgroundTransparency = 1
	zeile.Size = UDim2.new(1, 0, 0, groesse + 6)
	zeile.Font = if groesse >= 22 then Enum.Font.GothamBold else Enum.Font.GothamMedium
	zeile.TextSize = groesse
	zeile.TextXAlignment = Enum.TextXAlignment.Left
	zeile.TextColor3 = Color3.fromRGB(235, 230, 220)
	zeile.LayoutOrder = reihenfolge
	zeile.Parent = kasten
	return zeile
end

local summenZeile = neueZeile(0, 22)
local artZeilen = {} -- eine Zeile pro Steinart
for nummer, art in GameConfig.Steinarten do
	local zeile = neueZeile(nummer, 17)
	zeile.TextColor3 = art.Farbe:Lerp(Color3.new(1, 1, 1), 0.3)
	artZeilen[art.Id] = zeile
end
local fundZeile = neueZeile(100, 17)
fundZeile.TextColor3 = Color3.fromRGB(255, 215, 110)

local meldungText = Instance.new("TextLabel")
meldungText.Name = "Meldung"
meldungText.AnchorPoint = Vector2.new(1, 0)
meldungText.Position = UDim2.new(1, -16, 0, 160)
meldungText.Size = UDim2.fromOffset(420, 30)
meldungText.BackgroundTransparency = 1
meldungText.Font = Enum.Font.GothamMedium
meldungText.TextSize = 18
meldungText.TextXAlignment = Enum.TextXAlignment.Right
meldungText.TextColor3 = Color3.fromRGB(255, 210, 120)
meldungText.TextStrokeTransparency = 0.5
meldungText.Text = ""
meldungText.Parent = anzeige

-- Zahlen oben rechts aktuell halten: Wir beobachten die Zahlen im Inventar.
local inventar = spieler:WaitForChild("Inventar")
local fundeOrdner = inventar:WaitForChild("Funde")

local function anzeigeAktualisieren()
	local tragkraft = spieler:GetAttribute("Tragkraft") or Abbau.Tragkraft
	local summe = 0
	for _, art in GameConfig.Steinarten do
		local anzahl = inventar:FindFirstChild(art.Id)
		local wert = if anzahl then anzahl.Value else 0
		summe += wert
		-- Seltene Steine erst anzeigen, wenn man welche hat
		artZeilen[art.Id].Text = art.Name .. ": " .. wert
		artZeilen[art.Id].Visible = wert > 0 or art.Id == "Rohstein"
	end
	local tragkraftText = if tragkraft >= 999999 then "∞" else tostring(tragkraft)
	summenZeile.Text = "Steine: " .. summe .. " / " .. tragkraftText
	-- Wenn das Inventar voll ist, wird die Zahl rot
	summenZeile.TextColor3 = if summe >= tragkraft then Color3.fromRGB(255, 120, 100) else Color3.fromRGB(235, 230, 220)

	local funde = 0
	for _, anzahl in fundeOrdner:GetChildren() do
		if anzahl:IsA("IntValue") then
			funde += anzahl.Value
		end
	end
	fundZeile.Text = "Funde: " .. funde
	fundZeile.Visible = funde > 0
end

for _, art in GameConfig.Steinarten do
	inventar:WaitForChild(art.Id).Changed:Connect(anzeigeAktualisieren)
end
-- Funde: neue Sorten kommen erst beim ersten Fund dazu, darum auch darauf achten
fundeOrdner.ChildAdded:Connect(function(anzahl)
	anzahl.Changed:Connect(anzeigeAktualisieren)
	anzeigeAktualisieren()
end)
for _, anzahl in fundeOrdner:GetChildren() do
	anzahl.Changed:Connect(anzeigeAktualisieren)
end
spieler:GetAttributeChangedSignal("Tragkraft"):Connect(anzeigeAktualisieren)
anzeigeAktualisieren()

-- Hinweise vom Server ein paar Sekunden lang zeigen
local meldungNummer = 0
abbauMeldungEvent.OnClientEvent:Connect(function(text)
	meldungNummer += 1
	local dieseMeldung = meldungNummer
	meldungText.Text = text
	task.delay(3, function()
		-- Nur löschen, wenn inzwischen keine neuere Meldung gekommen ist
		if meldungNummer == dieseMeldung then
			meldungText.Text = ""
		end
	end)
end)

----------------------------------------------------------------------
-- Klicken, Aufblitzen und Splitter
----------------------------------------------------------------------

local normaleFarben = {} -- merkt sich die echte Farbe jedes Blocks
local letzterKlick = 0

local function aufblitzen(block)
	if not normaleFarben[block] then
		normaleFarben[block] = block.Color
	end
	local normal = normaleFarben[block]
	-- Kurz fast weiß, dann zurück zur normalen Farbe
	block.Color = normal:Lerp(Color3.new(1, 1, 1), 0.6)
	TweenService:Create(block, TweenInfo.new(0.3), { Color = normal }):Play()
end

-- Ein paar kleine Steinsplitter fliegen von der Oberseite des Blocks weg
local function splitter(block)
	local oben = block.Position + Vector3.new(0, block.Size.Y / 2, 0)
	for _ = 1, 4 do
		local stueck = Instance.new("Part")
		stueck.Size = Vector3.new(0.4, 0.4, 0.4)
		stueck.Color = normaleFarben[block] or block.Color
		stueck.Material = block.Material
		stueck.CanCollide = false
		stueck.CanQuery = false
		stueck.CFrame = CFrame.new(oben) * CFrame.Angles(math.random(), math.random(), math.random())
		stueck.AssemblyLinearVelocity = Vector3.new(math.random(-8, 8), math.random(12, 20), math.random(-8, 8))
		stueck.Parent = workspace
		Debris:AddItem(stueck, 1) -- nach 1 Sekunde wieder weg
	end
end

local function aufKlick(block)
	if block:GetAttribute("Abgebaut") then
		return
	end
	-- Abklingzeit schon hier beachten, damit der Block nur bei zählenden Schlägen blitzt
	local jetzt = os.clock()
	if jetzt - letzterKlick < Abbau.Abklingzeit then
		return
	end
	letzterKlick = jetzt

	aufblitzen(block)
	splitter(block)
	steinAbbauenEvent:FireServer(block)
end

local function blockAnmelden(block)
	-- Der Klick-Melder (ClickDetector) wird von Grube.luau an jeden Block gehängt
	local klick = block:FindFirstChildOfClass("ClickDetector") or block:WaitForChild("ClickDetector", 10)
	if not klick then
		return
	end
	klick.MouseClick:Connect(function()
		aufKlick(block)
	end)
end

for _, block in CollectionService:GetTagged(GameConfig.Tags.Steinvorkommen) do
	task.spawn(blockAnmelden, block)
end
CollectionService:GetInstanceAddedSignal(GameConfig.Tags.Steinvorkommen):Connect(blockAnmelden)
