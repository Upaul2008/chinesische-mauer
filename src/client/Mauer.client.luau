-- Mauer (Client): Goldanzeige oben in der Mitte und "+Gold"-Zahlen über gesetzten Ziegeln.
--
-- Was dieses Skript macht:
--   1. Oben in der Mitte steht dein Gold. Bekommst du Gold, hüpft die Zahl kurz.
--   2. Setzt du einen Ziegel, fliegt er aus deiner Hand an seinen Platz und staubt dort kurz. Dann steigt über ihm eine kleine "+4" in der Farbe der Steinart auf.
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
local FigurBewegung = require(script.Parent.FigurBewegung)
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

-- Die Zahl springt nicht, sie zählt schnell hoch oder runter
local gezeigt = gold.Value
RunService.RenderStepped:Connect(function(dt)
	if gezeigt ~= gold.Value then
		local rest = gold.Value - gezeigt
		gezeigt = if math.abs(rest) < 1 then gold.Value else gezeigt + rest * math.min(1, dt * 12)
		goldText.Text = mitPunkten(if rest > 0 then math.ceil(gezeigt) else gezeigt)
	end
end)

local function goldAktualisieren()
	if gold.Value > letzterWert then
		-- Kurz größer werden und zurückfedern
		schrift.Scale = grundGroesse() * 1.15
		TweenService:Create(schrift, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = grundGroesse() }):Play()
	end
	letzterWert = gold.Value
end

goldText.Text = mitPunkten(gold.Value)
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

	local fertig = spieler:GetAttribute("MauerAbschnitte") or 0
	local gesetzt = spieler:GetAttribute("MauerGesetzt") or 0
	local proAbschnitt = spieler:GetAttribute("MauerProAbschnitt") or 1
	local meter = spieler:GetAttribute("MauerMeter") or 0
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
	local endeX = spieler:GetAttribute("MauerEndeX")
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

-- Der Ziegel fliegt im Bogen von der Hand an seinen Platz. Bei "Alle setzen" kommen sehr viele auf
-- einmal, darum fliegen höchstens ein paar gleichzeitig.
local fliegen = 0
local letzterFlug = 0
local MAX_FLUEGE = 7

local function ziegelFliegen(position, farbe)
	local figur = spieler.Character
	local hand = figur and (figur:FindFirstChild("RightHand") or figur:FindFirstChild("Right Arm"))
	if not hand or fliegen >= MAX_FLUEGE or os.clock() - letzterFlug < 0.05 or (hand.Position - position).Magnitude > 70 then
		return
	end
	letzterFlug = os.clock()
	fliegen += 1
	FigurBewegung.abspielen(figur, "Setzen", 1.2)

	local g = GameConfig.ZiegelGroesse
	local ziegel = Instance.new("Part")
	ziegel.Name = "FliegenderZiegel"
	ziegel.Size = Vector3.new(g.Z, g.Y, g.X) * 0.98
	ziegel.Color = farbe
	ziegel.Material = Enum.Material.Brick
	ziegel.Anchored = true
	ziegel.CanCollide = false
	ziegel.CanQuery = false
	ziegel.CanTouch = false
	ziegel.Parent = workspace
	local staub = Instance.new("ParticleEmitter")
	staub.Color = ColorSequence.new(farbe:Lerp(Color3.new(1, 1, 1), 0.55))
	staub.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1.6) })
	staub.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	staub.Lifetime = NumberRange.new(0.3, 0.55)
	staub.Speed = NumberRange.new(2, 5)
	staub.SpreadAngle = Vector2.new(180, 180)
	staub.Drag = 5
	staub.Rate = 0
	staub.Parent = ziegel

	local start, beginn = hand.Position, os.clock()
	local hoehe = math.clamp((position - start).Magnitude * 0.25, 1.5, 7)
	local flug
	flug = RunService.RenderStepped:Connect(function()
		local t = math.min(1, (os.clock() - beginn) / 0.28)
		local p = start:Lerp(position, t) + Vector3.new(0, 4 * hoehe * t * (1 - t), 0)
		ziegel.CFrame = CFrame.new(p) * CFrame.Angles((1 - t) * 5, (1 - t) * 3, 0)
		if t >= 1 then
			flug:Disconnect()
			fliegen -= 1
			staub:Emit(7)
			ziegel.Transparency = 1 -- ab hier sieht man den echten Ziegel
			Debris:AddItem(ziegel, 0.7)
		end
	end)
end

-- "+4" steigt über dem Ziegel auf
local gesammelt = 0
local letzteZahl = 0
local sammelt = false
local letzterOrt = Vector3.zero

local function zahlZeigen(position, betrag, art)
	gesammelt = 0
	letzteZahl = os.clock()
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
end

ziegelGesetztEvent.OnClientEvent:Connect(function(position, betrag, steinartId)
	local art = GameConfig.steinart(steinartId)
	ziegelFliegen(position, if art then art.Farbe else Color3.fromRGB(150, 145, 135))
	-- Kommen sehr viele Ziegel auf einmal, zeigt eine Zahl gleich mehrere zusammen
	gesammelt += betrag
	if os.clock() - letzteZahl < 0.14 then
		if not sammelt then
			sammelt = true
			task.delay(0.16, function()
				sammelt = false
				if gesammelt > 0 then
					zahlZeigen(letzterOrt, gesammelt, art)
				end
			end)
		end
		letzterOrt = position
		return
	end
	zahlZeigen(position, gesammelt, art)
end)
