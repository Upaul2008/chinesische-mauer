-- Steinbrüche (Client): Zaun öffnen und Leiter aufstellen.
--
-- 1. Zaun: Gesperrte Steinbrüche haben einen Zaun um die Grube. Hast du einen freigeschaltet
--    (Knopf am Schild, siehe src/server/Steinbrueche.server.luau), wird sein Zaun FÜR DICH
--    unsichtbar und du kannst durchlaufen. Andere Spieler sehen ihn weiter, solange sie ihn
--    nicht selbst freigeschaltet haben.
-- 2. Leiter: Bist du unten in einer Grube, erscheint unten rechts der Knopf "Leiter aufstellen (L)".
--    Mit L oder dem Knopf stellt der Server dir eine Leiter vor die Nase, bis ganz nach oben.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local spieler = Players.LocalPlayer
local Leiter = GameConfig.Leiter
local leiterEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(Leiter.Remote)

----------------------------------------------------------------------
-- Zaun: freigeschaltet = durchsichtig und durchlässig (nur bei dir)
----------------------------------------------------------------------

local function zaunAktualisieren(teil)
	local bruch = GameConfig.steinbruch(teil:GetAttribute("SteinbruchId") or "")
	if not bruch then
		return
	end
	-- Nur die Zäune auf der eigenen Parzelle gehen auf (die anderen gehören anderen Spielern)
	local eigene = (teil:GetAttribute("Parzelle") or 1) == GameConfig.parzelleVon(spieler)
	local frei = eigene and GameConfig.steinbruchFrei(spieler, bruch)
	-- Was der Client an seiner eigenen Figur nicht anstoßen lässt, kann er durchlaufen
	teil.CanCollide = not frei
	teil.Transparency = if frei then 1 else 0.15
	local knopf = teil:FindFirstChild("Freischalten")
	if knopf then
		knopf.Enabled = eigene and not frei
	end
	local tafel = teil:FindFirstChild("Tafel")
	if tafel then
		tafel.Enabled = not frei
	end
end

local function alleZaeune()
	for _, teil in CollectionService:GetTagged("SteinbruchZaun") do
		zaunAktualisieren(teil)
	end
end

CollectionService:GetInstanceAddedSignal("SteinbruchZaun"):Connect(zaunAktualisieren)
spieler:GetAttributeChangedSignal("Steinbrueche"):Connect(alleZaeune)
spieler:GetAttributeChangedSignal("Parzelle"):Connect(alleZaeune)
alleZaeune()

----------------------------------------------------------------------
-- Leiter aufstellen: Taste L oder Knopf
----------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "Leiter"
gui.ResetOnSpawn = false
gui.Parent = spieler:WaitForChild("PlayerGui")

local knopf = Instance.new("TextButton")
knopf.Name = "LeiterKnopf"
knopf.AnchorPoint = Vector2.new(1, 1)
knopf.Position = UDim2.new(1, -16, 1, -64) -- über dem Fahrzeug-Knopf
knopf.Size = UDim2.fromOffset(190, 40)
knopf.BackgroundColor3 = Color3.fromRGB(150, 105, 55)
knopf.TextColor3 = Color3.new(1, 1, 1)
knopf.Font = Enum.Font.GothamBold
knopf.TextSize = 16
knopf.Text = "Leiter aufstellen (" .. Leiter.Taste.Name .. ")"
knopf.AutoButtonColor = true
knopf.Visible = false
knopf.Parent = gui
local ecke = Instance.new("UICorner")
ecke.CornerRadius = UDim.new(0, 8)
ecke.Parent = knopf

-- Ist der Spieler unten in einer Grube? (mindestens eine Lage tief)
local function untenInGrube()
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return false
	end
	local bruch, parzelle = GameConfig.steinbruchBei(wurzel.Position)
	return bruch ~= nil and parzelle == GameConfig.parzelleVon(spieler) and wurzel.Position.Y - 3 < -3
end

local function aufstellen()
	if untenInGrube() then
		leiterEvent:FireServer()
	end
end

knopf.Activated:Connect(aufstellen)
-- Taste L am PC und runder Knopf auf Handy/Tablet (siehe src/client/TouchSteuerung.luau).
-- Auf dem Handy wäre der breite Knopf unten rechts über dem Springen-Knopf im Weg.
local TouchSteuerung = require(script.Parent.TouchSteuerung)
local rundKnopf = TouchSteuerung.knopf("Leiter", {
	Text = "Leiter",
	Taste = Leiter.Taste,
	Farbe = Color3.fromRGB(150, 105, 55),
	Reihenfolge = 15,
	Druecken = aufstellen,
	Sichtbar = false,
})

-- Den Knopf nur zeigen, wenn man ihn brauchen kann (ein paar Mal pro Sekunde prüfen reicht)
local warten = 0
RunService.Heartbeat:Connect(function(schritt)
	warten -= schritt
	if warten > 0 then
		return
	end
	warten = 0.25
	local unten = untenInGrube()
	knopf.Visible = unten and not TouchSteuerung.istTouch()
	rundKnopf:sichtbar(unten)
end)
