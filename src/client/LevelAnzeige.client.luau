-- Level-Anzeige: zeigt unter Uhr und Wetter dein Level und wie viele Ziegel bis zum nächsten fehlen.
-- Das Level steigt mit jedem Ziegel, den du in die Mauer setzt (siehe GameConfig.Level).
-- Bei jedem Aufstieg gibt es Skillpunkte, und eine große Meldung erscheint.
--
-- Die Werte setzt der Server als Attribute am Spieler (src/server/Fortschritt.luau):
--   Level       = aktuelles Level
--   LevelZiegel = so viele Ziegel hat man insgesamt gesetzt

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local spieler = Players.LocalPlayer

local anzeige = Instance.new("ScreenGui")
anzeige.Name = "LevelAnzeige"
anzeige.ResetOnSpawn = false
anzeige.Parent = spieler:WaitForChild("PlayerGui")

local kasten = Instance.new("Frame")
kasten.AnchorPoint = Vector2.new(1, 0)
kasten.Position = UDim2.new(1, -12, 0, 60)
kasten.Size = UDim2.fromOffset(190, 40)
kasten.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
kasten.BackgroundTransparency = 0.3
kasten.Parent = anzeige
Instance.new("UICorner", kasten).CornerRadius = UDim.new(0, 8)

local titel = Instance.new("TextLabel")
titel.BackgroundTransparency = 1
titel.Position = UDim2.fromOffset(10, 3)
titel.Size = UDim2.new(1, -20, 0, 18)
titel.Font = Enum.Font.GothamBold
titel.TextSize = 15
titel.TextXAlignment = Enum.TextXAlignment.Left
titel.TextColor3 = Color3.fromRGB(200, 160, 240)
titel.Parent = kasten

local rest = Instance.new("TextLabel")
rest.BackgroundTransparency = 1
rest.Position = UDim2.fromOffset(10, 3)
rest.Size = UDim2.new(1, -20, 0, 18)
rest.Font = Enum.Font.Gotham
rest.TextSize = 12
rest.TextXAlignment = Enum.TextXAlignment.Right
rest.TextColor3 = Color3.fromRGB(190, 185, 180)
rest.Parent = kasten

local balken = Instance.new("Frame")
balken.Position = UDim2.fromOffset(10, 25)
balken.Size = UDim2.new(1, -20, 0, 8)
balken.BackgroundColor3 = Color3.fromRGB(60, 55, 65)
balken.Parent = kasten
Instance.new("UICorner", balken).CornerRadius = UDim.new(1, 0)

local fuellung = Instance.new("Frame")
fuellung.Size = UDim2.fromScale(0, 1)
fuellung.BackgroundColor3 = Color3.fromRGB(170, 110, 230)
fuellung.Parent = balken
Instance.new("UICorner", fuellung).CornerRadius = UDim.new(1, 0)

local function aktualisieren()
	local level = spieler:GetAttribute("Level") or 1
	local ziegel = spieler:GetAttribute("LevelZiegel") or 0
	local von = GameConfig.ziegelFuerLevel(level)
	local bis = GameConfig.ziegelFuerLevel(level + 1)
	titel.Text = "Level " .. level
	rest.Text = "noch " .. math.max(0, bis - ziegel) .. " Ziegel"
	fuellung.Size = UDim2.fromScale(math.clamp((ziegel - von) / math.max(1, bis - von), 0, 1), 1)
end

-- Unter den Uhr-und-Wetter-Kasten setzen (der steht neben den Steinen oben rechts)
task.spawn(function()
	local uhr = spieler.PlayerGui:WaitForChild("UhrWetter", 30)
	local uhrKasten = uhr and uhr:FindFirstChildOfClass("Frame")
	if not uhrKasten then
		return
	end
	local function darunter()
		local unten = uhrKasten.AbsolutePosition.Y + uhrKasten.AbsoluteSize.Y + 6
		local rechts = uhrKasten.AbsolutePosition.X + uhrKasten.AbsoluteSize.X
		kasten.AnchorPoint = Vector2.new(1, 0)
		kasten.Position = UDim2.fromOffset(rechts, unten)
		kasten.Size = UDim2.fromOffset(math.max(190, uhrKasten.AbsoluteSize.X), 40)
	end
	uhrKasten:GetPropertyChangedSignal("AbsolutePosition"):Connect(darunter)
	uhrKasten:GetPropertyChangedSignal("AbsoluteSize"):Connect(darunter)
	darunter()
end)

----------------------------------------------------------------------
-- Große Meldung beim Aufstieg
----------------------------------------------------------------------

local meldung = Instance.new("TextLabel")
meldung.AnchorPoint = Vector2.new(0.5, 0.5)
meldung.Position = UDim2.fromScale(0.5, 0.25)
meldung.Size = UDim2.fromOffset(460, 70)
meldung.BackgroundColor3 = Color3.fromRGB(60, 35, 90)
meldung.BackgroundTransparency = 0.15
meldung.TextColor3 = Color3.fromRGB(255, 230, 140)
meldung.Font = Enum.Font.GothamBlack
meldung.TextScaled = true
meldung.Visible = false
meldung.Parent = anzeige
Instance.new("UICorner", meldung).CornerRadius = UDim.new(0, 12)
local polster = Instance.new("UIPadding")
polster.PaddingLeft = UDim.new(0, 14)
polster.PaddingRight = UDim.new(0, 14)
polster.PaddingTop = UDim.new(0, 8)
polster.PaddingBottom = UDim.new(0, 8)
polster.Parent = meldung

local letztesLevel = nil
local startZeit = os.clock() -- beim Laden des Spielstands springt das Level hoch: das ist kein Aufstieg
local zaehler = 0
local function levelGeaendert()
	local level = spieler:GetAttribute("Level") or 1
	if letztesLevel and level > letztesLevel and os.clock() - startZeit > 20 then
		local punkte = 0
		for l = letztesLevel + 1, level do
			punkte += GameConfig.punkteFuerLevel(l)
		end
		meldung.Text = "LEVEL " .. level .. "!  +" .. punkte .. " Skillpunkt" .. (if punkte == 1 then "" else "e")
		meldung.Visible = true
		meldung.TextTransparency = 0
		meldung.BackgroundTransparency = 0.15
		zaehler += 1
		local meins = zaehler
		task.delay(3, function()
			if meins ~= zaehler then
				return
			end
			local info = TweenInfo.new(0.6)
			TweenService:Create(meldung, info, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
			task.wait(0.6)
			if meins == zaehler then
				meldung.Visible = false
			end
		end)
	end
	letztesLevel = level
	aktualisieren()
end

spieler:GetAttributeChangedSignal("Level"):Connect(levelGeaendert)
spieler:GetAttributeChangedSignal("LevelZiegel"):Connect(aktualisieren)
levelGeaendert()
