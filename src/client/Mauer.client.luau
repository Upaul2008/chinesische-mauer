-- Mauer (Client): Goldanzeige oben in der Mitte und "+Gold"-Zahlen über gesetzten Ziegeln.
--
-- Was dieses Skript macht:
--   1. Oben in der Mitte steht dein Gold. Bekommst du Gold, hüpft die Zahl kurz.
--   2. Setzt du einen Ziegel, steigt über ihm eine kleine "+4" in der Farbe der Steinart auf.
--   3. Unter dem Gold steht, wie lang die Mauer schon ist, wie weit der aktuelle Abschnitt ist
--      und ab wie vielen Abschnitten der nächste Rebirth geht. Bist du weit weg vom Bauende,
--      steht dort auch, wie weit es noch ist.
--   4. Die Roblox-Spielerliste oben rechts wird ausgeblendet, damit sie das Inventar
--      nicht verdeckt (einstellbar in GameConfig.Mauer.SpielerlisteZeigen).
--
-- Was wirklich passiert, entscheidet der Server (siehe src/server/Mauer.server.luau).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local TouchSteuerung = require(script.Parent.TouchSteuerung)
local MeilensteinConfig = require(ReplicatedStorage.Shared.MeilensteinConfig)

local spieler = Players.LocalPlayer

local remotesOrdner = ReplicatedStorage:WaitForChild("Remotes")
local ziegelGesetztEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.ZiegelGesetzt)

local GOLDFARBE = Color3.fromRGB(255, 200, 60)

-- Spielerliste aus- oder einblenden. Das klappt manchmal erst nach einem Moment, darum ein paar Versuche.
task.spawn(function()
	for _ = 1, 10 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, GameConfig.Mauer.SpielerlisteZeigen)
		end)
		if ok then
			break
		end
		task.wait(0.5)
	end
end)

----------------------------------------------------------------------
-- Goldanzeige oben in der Mitte
----------------------------------------------------------------------

local anzeige = Instance.new("ScreenGui")
anzeige.Name = "GoldAnzeige"
anzeige.ResetOnSpawn = false
anzeige.Parent = spieler:WaitForChild("PlayerGui")

local kasten = Instance.new("Frame")
kasten.Name = "Kasten"
kasten.AnchorPoint = Vector2.new(0.5, 0)
kasten.Position = UDim2.new(0.5, 0, 0, 10)
kasten.Size = UDim2.fromOffset(0, 44)
kasten.AutomaticSize = Enum.AutomaticSize.X -- wird breiter, wenn die Zahl länger wird
kasten.BackgroundColor3 = Color3.fromRGB(40, 35, 30)
kasten.BackgroundTransparency = 0.2
kasten.Parent = anzeige

local ecken = Instance.new("UICorner")
ecken.CornerRadius = UDim.new(0, 10)
ecken.Parent = kasten

local innen = Instance.new("UIPadding")
innen.PaddingLeft = UDim.new(0, 10)
innen.PaddingRight = UDim.new(0, 14)
innen.Parent = kasten

local reihe = Instance.new("UIListLayout")
reihe.FillDirection = Enum.FillDirection.Horizontal
reihe.VerticalAlignment = Enum.VerticalAlignment.Center
reihe.SortOrder = Enum.SortOrder.LayoutOrder
reihe.Padding = UDim.new(0, 8)
reihe.Parent = kasten

-- Eine gezeichnete Goldmünze
local muenze = Instance.new("Frame")
muenze.Name = "Muenze"
muenze.Size = UDim2.fromOffset(26, 26)
muenze.BackgroundColor3 = GOLDFARBE
muenze.LayoutOrder = 1
muenze.Parent = kasten
local rund = Instance.new("UICorner")
rund.CornerRadius = UDim.new(1, 0)
rund.Parent = muenze
local muenzRand = Instance.new("UIStroke")
muenzRand.Color = Color3.fromRGB(190, 130, 30)
muenzRand.Thickness = 2
muenzRand.Parent = muenze
local muenzText = Instance.new("TextLabel")
muenzText.BackgroundTransparency = 1
muenzText.Size = UDim2.fromScale(1, 1)
muenzText.Font = Enum.Font.GothamBlack
muenzText.TextSize = 15
muenzText.TextColor3 = Color3.fromRGB(150, 100, 20)
muenzText.Text = "G"
muenzText.Parent = muenze

local goldText = Instance.new("TextLabel")
goldText.Name = "Gold"
goldText.BackgroundTransparency = 1
goldText.Size = UDim2.fromOffset(0, 44)
goldText.AutomaticSize = Enum.AutomaticSize.X
goldText.Font = Enum.Font.GothamBold
goldText.TextSize = 26
goldText.TextColor3 = GOLDFARBE
goldText.TextStrokeTransparency = 0.6
goldText.Text = "0"
goldText.LayoutOrder = 2
goldText.Parent = kasten

local schrift = Instance.new("UIScale")
schrift.Parent = kasten

-- Auf kleinen Handys ist die Goldanzeige etwas kleiner
local function grundGroesse()
	return if TouchSteuerung.istKlein() then 0.8 else 1
end
schrift.Scale = grundGroesse()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
	schrift.Scale = grundGroesse()
end)

-- 12345 -> "12.345" (mit Punkt, wie man es in Deutschland schreibt)
local function mitPunkten(zahl)
	local text = tostring(math.floor(zahl))
	local ergebnis = text:reverse():gsub("(%d%d%d)", "%1."):reverse()
	if ergebnis:sub(1, 1) == "." then
		ergebnis = ergebnis:sub(2)
	end
	return ergebnis
end

local leaderstats = spieler:WaitForChild("leaderstats")
local gold = leaderstats:WaitForChild("Gold")
local letzterWert = gold.Value

local function goldAktualisieren()
	goldText.Text = mitPunkten(gold.Value)
	if gold.Value > letzterWert then
		-- Kurz größer werden und zurückfedern
		schrift.Scale = grundGroesse() * 1.15
		TweenService:Create(schrift, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = grundGroesse() }):Play()
	end
	letzterWert = gold.Value
end

gold.Changed:Connect(goldAktualisieren)
goldAktualisieren()

----------------------------------------------------------------------
-- Mauer-Länge unter dem Gold
----------------------------------------------------------------------

local laengeText = Instance.new("TextLabel")
laengeText.Name = "MauerLaenge"
laengeText.AnchorPoint = Vector2.new(0.5, 0)
laengeText.Position = UDim2.new(0.5, 0, 0, 58)
laengeText.Size = UDim2.fromOffset(0, 24)
laengeText.AutomaticSize = Enum.AutomaticSize.X
laengeText.BackgroundColor3 = Color3.fromRGB(40, 35, 30)
laengeText.BackgroundTransparency = 0.35
laengeText.Font = Enum.Font.GothamMedium
laengeText.TextSize = 15
laengeText.TextColor3 = Color3.fromRGB(235, 230, 220)
laengeText.Text = ""
laengeText.Parent = anzeige
local laengeEcken = Instance.new("UICorner")
laengeEcken.CornerRadius = UDim.new(0, 8)
laengeEcken.Parent = laengeText
local laengeInnen = Instance.new("UIPadding")
laengeInnen.PaddingLeft = UDim.new(0, 10)
laengeInnen.PaddingRight = UDim.new(0, 10)
laengeInnen.Parent = laengeText
TouchSteuerung.hudAnpassen(laengeText)
-- Direkt unter der Goldanzeige, auch wenn die auf dem Handy kleiner ist
local function laengeVerschieben()
	laengeText.Position = UDim2.new(0.5, 0, 0, 10 + 44 * grundGroesse() + 4)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(laengeVerschieben)
laengeVerschieben()

local letzteAnzeige = 0
RunService.Heartbeat:Connect(function()
	if os.clock() - letzteAnzeige < 0.3 then
		return
	end
	letzteAnzeige = os.clock()

	local fertig = ReplicatedStorage:GetAttribute("MauerAbschnitte") or 0
	local gesetzt = ReplicatedStorage:GetAttribute("MauerGesetzt") or 0
	local proAbschnitt = ReplicatedStorage:GetAttribute("MauerProAbschnitt") or 1
	local meter = ReplicatedStorage:GetAttribute("MauerMeter") or 0
	local prozent = math.floor(gesetzt / proAbschnitt * 100)
	local ziel = GameConfig.rebirthZiel(spieler:GetAttribute("Rebirths") or 0)

	local text = "Mauer: " .. mitPunkten(meter) .. " m  ·  Abschnitt " .. (fertig + 1) .. " zu " .. prozent .. " %"
	-- Rebirth: Mauer lang genug, genug Ziegel selbst gesetzt und genug Gold? (siehe GameConfig.Rebirth)
	local rebirths = spieler:GetAttribute("Rebirths") or 0
	local zielZiegel = GameConfig.rebirthZiegel(rebirths)
	local eigene = spieler:GetAttribute("ZiegelDurchgang") or 0
	local leaderstats = spieler:FindFirstChild("leaderstats")
	local goldWert = leaderstats and leaderstats:FindFirstChild("Gold")
	local genugGold = goldWert ~= nil and goldWert.Value >= GameConfig.rebirthPreis(rebirths)
	if fertig >= ziel and eigene >= zielZiegel and genugGold then
		text ..= "  ·  Rebirth bereit!"
	elseif fertig >= ziel and eigene >= zielZiegel then
		text ..= "  ·  Rebirth: noch " .. mitPunkten(GameConfig.rebirthPreis(rebirths)) .. " Gold sammeln"
	else
		text ..= "  ·  Rebirth: " .. mitPunkten(math.min(eigene, zielZiegel)) .. "/" .. mitPunkten(zielZiegel) .. " Ziegel"
	end
	-- Das nächste besondere Ziel an der Mauer (Tor, Dorf, ...), siehe MeilensteinConfig
	local meilenstein = MeilensteinConfig.naechsterNach(fertig)
	if meilenstein then
		text ..= "  ·  Ziel: " .. meilenstein.Name .. " (Abschnitt " .. meilenstein.Abschnitt .. ")"
	end

	-- Weit weg vom Bauende? Dann zeigen, wie weit
	local endeX = ReplicatedStorage:GetAttribute("MauerEndeX")
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if endeX and wurzel then
		local abstand = math.abs(endeX - wurzel.Position.X)
		if abstand > 80 then
			text ..= "  ·  Bauende: " .. mitPunkten(abstand * GameConfig.MauerStrecke.MeterProStud) .. " m"
		end
	end
	laengeText.Text = text
end)

----------------------------------------------------------------------
-- "+4" über dem gesetzten Ziegel
----------------------------------------------------------------------

ziegelGesetztEvent.OnClientEvent:Connect(function(position, betrag, steinartId)
	local art = GameConfig.steinart(steinartId)

	-- Ein unsichtbarer Halter, an dem die Zahl hängt und nach oben schwebt
	local halter = Instance.new("Part")
	halter.Name = "GoldZahl"
	halter.Size = Vector3.new(0.1, 0.1, 0.1)
	halter.Anchored = true
	halter.CanCollide = false
	halter.CanQuery = false
	halter.CanTouch = false
	halter.Transparency = 1
	halter.Position = position + Vector3.new(0, 1, 0)
	halter.Parent = workspace

	local schild = Instance.new("BillboardGui")
	schild.Size = UDim2.fromOffset(120, 40)
	schild.AlwaysOnTop = true
	schild.LightInfluence = 0
	schild.Parent = halter

	local zahl = Instance.new("TextLabel")
	zahl.BackgroundTransparency = 1
	zahl.Size = UDim2.fromScale(1, 1)
	zahl.Font = Enum.Font.GothamBlack
	zahl.TextScaled = true
	zahl.TextColor3 = GOLDFARBE
	zahl.TextStrokeTransparency = 0
	zahl.TextStrokeColor3 = if art then art.Farbe:Lerp(Color3.new(0, 0, 0), 0.5) else Color3.new(0, 0, 0)
	zahl.Text = "+" .. betrag
	zahl.Parent = schild

	local dauer = 1
	TweenService:Create(halter, TweenInfo.new(dauer, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = halter.Position + Vector3.new(0, 4, 0),
	}):Play()
	TweenService:Create(zahl, TweenInfo.new(dauer, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(halter, dauer)
end)
