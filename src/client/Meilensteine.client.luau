-- Meilensteine (Client): Banner beim Erreichen eines Meilensteins, Banner bei neuer Landschaft
-- und der Knopf "Zum Bauende".
--
--   - Der Server schickt "MeilensteinErreicht" mit Name, Text und Belohnung -> großes Banner
--     mit Fanfare in der Mitte oben.
--   - Läuft oder fährt man in eine neue Landschaft (Steppe, Berge ...), kommt ein kleines Banner.
--   - Knopf "Zum Bauende" oben links (Taste M). Auf Handy und Tablet ein runder Knopf
--     (über TouchSteuerung, falls es das Modul gibt). Das eigene Auto reist mit.
--
-- Einstellungen: src/shared/MeilensteinConfig.luau

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local MeilensteinConfig = require(ReplicatedStorage.Shared.MeilensteinConfig)
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local spieler = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local erreichtEvent = remotes:WaitForChild(MeilensteinConfig.Remote)
local reiseEvent = remotes:WaitForChild(MeilensteinConfig.ReiseRemote)

-- Handy-Knöpfe gibt es nur, wenn das Modul TouchSteuerung da ist
local TouchSteuerung = nil
local touchModul = script.Parent:FindFirstChild("TouchSteuerung")
if touchModul then
	local ok, modul = pcall(require, touchModul)
	if ok then
		TouchSteuerung = modul
	end
end

-- Fanfare: aus SoundConfig, falls es sie gibt, sonst dieselbe ID direkt
local FANFARE = "rbxassetid://1841827589"
local soundModul = ReplicatedStorage.Shared:FindFirstChild("SoundConfig")
if soundModul then
	local ok, SoundConfig = pcall(require, soundModul)
	if ok and type(SoundConfig) == "table" and SoundConfig.Effekte and SoundConfig.Effekte.Abschnitt then
		FANFARE = SoundConfig.Effekte.Abschnitt.Id
	end
end

local gui = Instance.new("ScreenGui")
gui.Name = "Meilensteine"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = spieler:WaitForChild("PlayerGui")

local GOLD = Color3.fromRGB(255, 210, 90)

----------------------------------------------------------------------
-- Banner
----------------------------------------------------------------------

local function ecken(objekt, radius)
	local e = Instance.new("UICorner")
	e.CornerRadius = UDim.new(0, radius)
	e.Parent = objekt
end

local function textFeld(eltern, groesse, schrift, farbe, y, hoehe)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Position = UDim2.new(0, 12, 0, y)
	t.Size = UDim2.new(1, -24, 0, hoehe)
	t.Font = schrift
	t.TextSize = groesse
	t.TextColor3 = farbe
	t.TextWrapped = true
	t.Text = ""
	t.Parent = eltern
	return t
end

local banner = Instance.new("Frame")
banner.Name = "Banner"
banner.AnchorPoint = Vector2.new(0.5, 0)
banner.Position = UDim2.new(0.5, 0, 0, -220)
banner.Size = UDim2.fromOffset(460, 176)
banner.BackgroundColor3 = Color3.fromRGB(110, 25, 25)
banner.BackgroundTransparency = 0.08
banner.Visible = false
banner.Parent = gui
ecken(banner, 14)
local rand = Instance.new("UIStroke")
rand.Color = GOLD
rand.Thickness = 3
rand.Parent = banner
local groessenGrenze = Instance.new("UISizeConstraint")
groessenGrenze.MaxSize = Vector2.new(460, 176)
groessenGrenze.Parent = banner

local kopfText = textFeld(banner, 15, Enum.Font.GothamBold, GOLD, 10, 18)
local nameText = textFeld(banner, 30, Enum.Font.Antique, Color3.new(1, 1, 1), 30, 38)
local beschreibung = textFeld(banner, 15, Enum.Font.Gotham, Color3.fromRGB(240, 225, 210), 70, 36)
local belohnungText = textFeld(banner, 20, Enum.Font.GothamBlack, GOLD, 108, 26)
local naechsterText = textFeld(banner, 13, Enum.Font.GothamMedium, Color3.fromRGB(220, 200, 190), 140, 20)

local bannerNummer = 0
local function bannerZeigen(dauer)
	bannerNummer += 1
	local meine = bannerNummer
	banner.Visible = true
	banner.Position = UDim2.new(0.5, 0, 0, -220)
	TweenService:Create(banner, TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0, 120) }):Play()
	task.delay(dauer, function()
		if meine ~= bannerNummer then
			return -- inzwischen kam ein neues Banner
		end
		local weg = TweenService:Create(banner, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.new(0.5, 0, 0, -220) })
		weg:Play()
		weg.Completed:Wait()
		if meine == bannerNummer then
			banner.Visible = false
		end
	end)
end

local function fanfare()
	local ton = Instance.new("Sound")
	ton.SoundId = FANFARE
	ton.Volume = 0.8
	-- In die Lautstärke-Gruppe "Effekte" (aus Sounds.client), damit der Lautsprecher-Knopf
	-- die Fanfare auch stumm schaltet. Ohne Gruppe lieber gar nicht abspielen.
	local SoundService = game:GetService("SoundService")
	local effekte = SoundService:FindFirstChild("Effekte")
	if not (effekte and effekte:IsA("SoundGroup")) then
		ton:Destroy()
		return
	end
	if effekte.Volume <= 0 then
		ton:Destroy()
		return
	end
	ton.SoundGroup = effekte
	ton.Parent = gui
	ton:Play()
	ton.Ended:Connect(function()
		ton:Destroy()
	end)
	task.delay(10, function()
		if ton.Parent then
			ton:Destroy()
		end
	end)
end

local function mitPunkten(zahl)
	local text = tostring(math.floor(zahl))
	local mitPunkt = text:reverse():gsub("(%d%d%d)", "%1."):reverse()
	return (mitPunkt:gsub("^%.", ""))
end

erreichtEvent.OnClientEvent:Connect(function(daten)
	if type(daten) ~= "table" then
		return
	end
	kopfText.Text = if daten.ErsteMal then "NEUER MEILENSTEIN ERREICHT!" else "MEILENSTEIN ERREICHT"
	nameText.Text = daten.Name or ""
	beschreibung.Text = daten.Text or ""
	local belohnung = "+" .. mitPunkten(daten.Gold or 0) .. " Gold"
	if (daten.Skillpunkte or 0) > 0 then
		belohnung ..= "   +" .. daten.Skillpunkte .. " Skillpunkt" .. (if daten.Skillpunkte > 1 then "e" else "")
	end
	belohnungText.Text = belohnung
	naechsterText.Text = if daten.Naechster then "Nächstes Ziel: " .. daten.Naechster .. " (Abschnitt " .. daten.NaechsterAbschnitt .. ")" else ""
	banner.BackgroundColor3 = Color3.fromRGB(110, 25, 25)
	banner.Size = UDim2.fromOffset(460, 176)
	bannerZeigen(7)
	fanfare()
end)

----------------------------------------------------------------------
-- Neue Landschaft
----------------------------------------------------------------------

local landBanner = Instance.new("TextLabel")
landBanner.Name = "Landschaft"
landBanner.AnchorPoint = Vector2.new(0.5, 0.5)
landBanner.Position = UDim2.fromScale(0.5, 0.32)
landBanner.Size = UDim2.fromOffset(420, 60)
landBanner.BackgroundTransparency = 1
landBanner.Font = Enum.Font.Antique
landBanner.TextSize = 40
landBanner.TextColor3 = Color3.new(1, 1, 1)
landBanner.TextStrokeTransparency = 0.3
landBanner.TextTransparency = 1
landBanner.TextStrokeColor3 = Color3.fromRGB(40, 25, 10)
landBanner.Parent = gui

local function landschaftZeigen(name)
	landBanner.Text = name
	TweenService:Create(landBanner, TweenInfo.new(1), { TextTransparency = 0, TextStrokeTransparency = 0.3 }):Play()
	task.delay(3.5, function()
		if landBanner.Text == name then
			TweenService:Create(landBanner, TweenInfo.new(1.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

local letzteLandschaft = nil
task.spawn(function()
	while true do
		task.wait(0.5)
		local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
		if wurzel then
			local x = wurzel.Position.X
			local id = nil
			local land = nil
			if x >= MeilensteinConfig.abschnittStartX(1) then
				land = MeilensteinConfig.landschaftFuerAbschnitt(MeilensteinConfig.abschnittBeiX(x))
				id = land.Id
			end
			-- Nur zeigen, wenn man von einer Landschaft in eine andere kommt (nicht beim Start)
			if id and letzteLandschaft and id ~= letzteLandschaft then
				landschaftZeigen(land.Name)
			end
			letzteLandschaft = id or "Start"
		end
	end
end)

----------------------------------------------------------------------
-- Knopf "Zum Bauende"
----------------------------------------------------------------------

local function reisen()
	reiseEvent:FireServer()
end

local knopf = Instance.new("TextButton")
knopf.Name = "ZumBauende"
knopf.Position = UDim2.fromOffset(12, 12)
knopf.Size = UDim2.fromOffset(0, 34)
knopf.AutomaticSize = Enum.AutomaticSize.X
knopf.BackgroundColor3 = Color3.fromRGB(150, 35, 30)
knopf.Font = Enum.Font.GothamBold
knopf.TextSize = 15
knopf.TextColor3 = Color3.new(1, 1, 1)
knopf.Text = "Zum Bauende (" .. MeilensteinConfig.ReiseTaste.Name .. ")"
knopf.Visible = false
knopf.Parent = gui
ecken(knopf, 8)
local innen = Instance.new("UIPadding")
innen.PaddingLeft = UDim.new(0, 12)
innen.PaddingRight = UDim.new(0, 12)
innen.Parent = knopf
local knopfRand = Instance.new("UIStroke")
knopfRand.Color = GOLD
knopfRand.Thickness = 1.5
knopfRand.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
knopfRand.Parent = knopf
knopf.Activated:Connect(reisen)

-- Taste M am PC und runder Knopf auf dem Handy (wenn es TouchSteuerung gibt)
local touchKnopf = nil
if TouchSteuerung then
	touchKnopf = TouchSteuerung.knopf("ZumBauende", {
		Text = "Ende",
		Taste = MeilensteinConfig.ReiseTaste,
		Farbe = Color3.fromRGB(150, 35, 30),
		Reihenfolge = 40,
		Druecken = reisen,
		Sichtbar = false,
	})
else
	UserInputService.InputBegan:Connect(function(eingabe, vomSpielBenutzt)
		if not vomSpielBenutzt and eingabe.KeyCode == MeilensteinConfig.ReiseTaste then
			reisen()
		end
	end)
end

-- Den Knopf nur zeigen, wenn man an der Mauer steht, die Mauer schon genug fertige Abschnitte
-- hat und das Bauende weiter als 60 Studs weg ist (die gleichen Regeln prüft der Server)
local mauerStartX = GameConfig.MauerStrecke.StartX - MeilensteinConfig.ReiseAbstandVorMauer
task.spawn(function()
	while true do
		task.wait(0.5)
		local endeX = spieler:GetAttribute("MauerEndeX")
		local fertig = spieler:GetAttribute("MauerAbschnitte") or 0
		local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
		local weit = endeX ~= nil
			and wurzel ~= nil
			and fertig >= MeilensteinConfig.ReiseAbAbschnitten
			and wurzel.Position.X >= mauerStartX
			and math.abs(endeX - wurzel.Position.X) > 60
		local handy = TouchSteuerung ~= nil and TouchSteuerung.istTouch()
		knopf.Visible = weit and not handy
		if touchKnopf then
			touchKnopf:sichtbar(weit)
		end
	end
end)
