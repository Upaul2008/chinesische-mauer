-- Abbau (Client): Klick auf einen Stein im Steinbruch und Anzeige der Rohsteine.
--
-- Was dieses Skript macht:
--   1. Wenn du auf ein Steinvorkommen klickst, blitzt der Stein kurz hell auf
--      und der Server bekommt Bescheid ("SteinAbbauen").
--   2. Oben rechts steht, wie viele Rohsteine du trägst, z. B. "Rohsteine: 3 / 10".
--   3. Kurze Hinweise vom Server (z. B. "Inventar voll!") erscheinen darunter.
--
-- Ob der Schlag wirklich zählt, entscheidet der Server (siehe src/server/Abbau.server.luau).

local CollectionService = game:GetService("CollectionService")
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
kasten.Size = UDim2.fromOffset(220, 48)
kasten.BackgroundColor3 = Color3.fromRGB(40, 35, 30)
kasten.BackgroundTransparency = 0.2
kasten.Parent = anzeige

local ecken = Instance.new("UICorner")
ecken.CornerRadius = UDim.new(0, 10)
ecken.Parent = kasten

local rohsteinText = Instance.new("TextLabel")
rohsteinText.Name = "Rohsteine"
rohsteinText.BackgroundTransparency = 1
rohsteinText.Size = UDim2.fromScale(1, 1)
rohsteinText.Font = Enum.Font.GothamBold
rohsteinText.TextSize = 22
rohsteinText.TextColor3 = Color3.fromRGB(235, 230, 220)
rohsteinText.Text = "Rohsteine: 0"
rohsteinText.Parent = kasten

local meldungText = Instance.new("TextLabel")
meldungText.Name = "Meldung"
meldungText.AnchorPoint = Vector2.new(1, 0)
meldungText.Position = UDim2.new(1, -16, 0, 72)
meldungText.Size = UDim2.fromOffset(320, 30)
meldungText.BackgroundTransparency = 1
meldungText.Font = Enum.Font.GothamMedium
meldungText.TextSize = 18
meldungText.TextXAlignment = Enum.TextXAlignment.Right
meldungText.TextColor3 = Color3.fromRGB(255, 210, 120)
meldungText.TextStrokeTransparency = 0.5
meldungText.Text = ""
meldungText.Parent = anzeige

-- Zahl oben rechts aktuell halten: Wir beobachten den Zahlenwert im Inventar.
local rohsteine = spieler:WaitForChild("Inventar"):WaitForChild("Rohsteine")

local function anzeigeAktualisieren()
	local tragkraft = spieler:GetAttribute("Tragkraft") or Abbau.Tragkraft
	rohsteinText.Text = "Rohsteine: " .. rohsteine.Value .. " / " .. tragkraft
	-- Wenn das Inventar voll ist, wird die Zahl rot
	if rohsteine.Value >= tragkraft then
		rohsteinText.TextColor3 = Color3.fromRGB(255, 120, 100)
	else
		rohsteinText.TextColor3 = Color3.fromRGB(235, 230, 220)
	end
end

rohsteine.Changed:Connect(anzeigeAktualisieren)
spieler:GetAttributeChangedSignal("Tragkraft"):Connect(anzeigeAktualisieren)
anzeigeAktualisieren()

-- Hinweise vom Server ein paar Sekunden lang zeigen
local meldungNummer = 0
abbauMeldungEvent.OnClientEvent:Connect(function(text)
	meldungNummer += 1
	local dieseMeldung = meldungNummer
	meldungText.Text = text
	task.delay(2.5, function()
		-- Nur löschen, wenn inzwischen keine neuere Meldung gekommen ist
		if meldungNummer == dieseMeldung then
			meldungText.Text = ""
		end
	end)
end)

----------------------------------------------------------------------
-- Klicken und Aufblitzen
----------------------------------------------------------------------

local normaleFarben = {} -- merkt sich die echte Farbe jedes Stein-Teils
local letzterKlick = 0

local function aufblitzen(stein)
	for _, teil in stein:GetDescendants() do
		if teil:IsA("BasePart") then
			if not normaleFarben[teil] then
				normaleFarben[teil] = teil.Color
			end
			local normal = normaleFarben[teil]
			-- Kurz fast weiß, dann zurück zur normalen Farbe
			teil.Color = normal:Lerp(Color3.new(1, 1, 1), 0.7)
			TweenService:Create(teil, TweenInfo.new(0.35), { Color = normal }):Play()
		end
	end
end

local function aufKlick(stein)
	if stein:GetAttribute("Abgebaut") then
		return
	end
	-- Schon auf dem Client die Pause beachten, damit der Stein nicht bei jedem Klick blitzt
	local cooldown = spieler:GetAttribute("AbbauCooldown") or Abbau.Cooldown
	local jetzt = os.clock()
	if jetzt - letzterKlick < cooldown then
		return
	end
	letzterKlick = jetzt

	aufblitzen(stein)
	steinAbbauenEvent:FireServer(stein)
end

local function steinAnmelden(stein)
	-- Der Klick-Melder (ClickDetector) wird von MapSetup an jeden Stein gehängt
	local klick = stein:FindFirstChildOfClass("ClickDetector") or stein:WaitForChild("ClickDetector", 10)
	if not klick then
		return
	end
	klick.MouseClick:Connect(function()
		aufKlick(stein)
	end)
end

for _, stein in CollectionService:GetTagged(GameConfig.Tags.Steinvorkommen) do
	task.spawn(steinAnmelden, stein)
end
CollectionService:GetInstanceAddedSignal(GameConfig.Tags.Steinvorkommen):Connect(steinAnmelden)
