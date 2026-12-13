-- Rebirth (Client): das Fenster am Rebirth-Altar und die Anzeige deiner Verzauberung.
--
-- Was dieses Skript macht:
--   1. Drückst du am Altar neben der Mauer E, geht ein Fenster auf. Es sagt, was beim
--      Rebirth zurückgesetzt wird, was bleibt und was du dafür bekommst.
--   2. Ist die Mauer lang genug (genug fertige Abschnitte), kannst du "Neu anfangen" klicken.
--      Sonst ist der Knopf grau.
--   3. Unten links (über der Hacke) steht, wie viele Rebirths du hast und wie viel mehr
--      Gold deine verzauberten Steine bringen.
--
-- Was wirklich passiert, entscheidet der Server (siehe src/server/Rebirth.server.luau).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local TouchSteuerung = require(script.Parent.TouchSteuerung)
local Einstellungen = GameConfig.Rebirth

local spieler = Players.LocalPlayer

local remotesOrdner = ReplicatedStorage:WaitForChild("Remotes")
local fensterEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.RebirthFenster)
local bestaetigenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.RebirthBestaetigen)

local DUNKEL = Color3.fromRGB(40, 35, 30)
local HELL = Color3.fromRGB(235, 230, 220)
local GRAU = Color3.fromRGB(170, 160, 150)
local LILA = Color3.fromRGB(150, 80, 230)
local AUS = Color3.fromRGB(90, 85, 80)

local function ecken(objekt, radius)
	local ecke = Instance.new("UICorner")
	ecke.CornerRadius = UDim.new(0, radius)
	ecke.Parent = objekt
end

local function zahl(wert)
	-- 1.5 -> "1,5"
	local text = tostring(math.floor(wert * 10 + 0.5) / 10)
	return (text:gsub("%.", ","))
end

----------------------------------------------------------------------
-- Das Fenster
----------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "RebirthFenster"
gui.ResetOnSpawn = false
gui.Parent = spieler:WaitForChild("PlayerGui")

local fenster = Instance.new("Frame")
fenster.AnchorPoint = Vector2.new(0.5, 0.5)
fenster.Position = UDim2.fromScale(0.5, 0.5)
fenster.Size = UDim2.fromOffset(440, 0)
fenster.AutomaticSize = Enum.AutomaticSize.Y
fenster.BackgroundColor3 = DUNKEL
fenster.BackgroundTransparency = 0.05
fenster.Visible = false
fenster.Parent = gui
ecken(fenster, 12)
TouchSteuerung.fensterAnpassen(fenster) -- passt auch auf kleine Handys

local rand = Instance.new("UIStroke")
rand.Color = LILA
rand.Thickness = 2
rand.Parent = fenster

local innen = Instance.new("UIPadding")
innen.PaddingTop = UDim.new(0, 12)
innen.PaddingBottom = UDim.new(0, 16)
innen.PaddingLeft = UDim.new(0, 16)
innen.PaddingRight = UDim.new(0, 16)
innen.Parent = fenster

local liste = Instance.new("UIListLayout")
liste.SortOrder = Enum.SortOrder.LayoutOrder
liste.Padding = UDim.new(0, 6)
liste.Parent = fenster

local function text(reihenfolge, groesse, farbe)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, 0)
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.Font = if groesse >= 20 then Enum.Font.GothamBold else Enum.Font.GothamMedium
	l.TextSize = groesse
	l.TextColor3 = farbe
	l.TextWrapped = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.LayoutOrder = reihenfolge
	l.Parent = fenster
	return l
end

local titel = text(1, 24, HELL)
titel.Text = "Rebirth"

local bekommst = text(2, 16, Color3.fromRGB(210, 170, 255))
local weg = text(3, 15, Color3.fromRGB(255, 150, 130))
weg.Text = "Wird zurückgesetzt: Gold, Steine, Ziegel, Funde, Werkbank, Hacken, Upgrades und die Mauer. Beim nächsten Mal brauchst du eine längere Mauer."
local bleibt = text(4, 15, Color3.fromRGB(150, 220, 150))
bleibt.Text = "Bleibt: dein Skilltree mit allen Skillpunkten und deine Fahrzeuge."
local hinweis = text(5, 15, GRAU)

local knoepfe = Instance.new("Frame")
knoepfe.BackgroundTransparency = 1
knoepfe.Size = UDim2.new(1, 0, 0, 44)
knoepfe.LayoutOrder = 10
knoepfe.Parent = fenster

local function knopf(textInhalt, x, breite, farbe)
	local k = Instance.new("TextButton")
	k.Position = UDim2.new(x, 0, 0, 0)
	k.Size = UDim2.new(breite, -4, 1, 0)
	k.BackgroundColor3 = farbe
	k.Font = Enum.Font.GothamBold
	k.TextSize = 18
	k.TextColor3 = Color3.new(1, 1, 1)
	k.Text = textInhalt
	k.Parent = knoepfe
	ecken(k, 8)
	return k
end

local neuAnfangen = knopf("Neu anfangen", 0, 0.6, LILA)
local abbrechen = knopf("Lieber nicht", 0.6, 0.4, Color3.fromRGB(80, 70, 60))
-- Modal = true: Solange das Fenster offen ist, ist die Maus frei
abbrechen.Modal = true

local bereit = false

fensterEvent.OnClientEvent:Connect(function(mauerBereit, abschnitte, ziel)
	bereit = mauerBereit == true
	abschnitte = abschnitte or 0
	ziel = ziel or 0
	local rebirths = spieler:GetAttribute("Rebirths") or 0
	local jetzt = 1 + rebirths * Einstellungen.GoldBonusProRebirth
	local danach = jetzt + Einstellungen.GoldBonusProRebirth
	bekommst.Text = "Du bekommst: verzauberte Steine (x" .. zahl(danach) .. " Gold pro Ziegel statt x" .. zahl(jetzt)
		.. ") und " .. Einstellungen.SkillpunkteProRebirth .. " Skillpunkte geschenkt."
	local stand = "Deine Mauer hat " .. abschnitte .. " von " .. ziel .. " Abschnitten."
	if bereit then
		hinweis.Text = stand .. " Bereit für einen Neuanfang?"
	else
		hinweis.Text = stand .. " Bau noch " .. (ziel - abschnitte) .. " Abschnitte, dann kannst du neu anfangen."
	end
	neuAnfangen.Active = bereit
	neuAnfangen.AutoButtonColor = bereit
	neuAnfangen.BackgroundColor3 = if bereit then LILA else AUS
	fenster.Visible = true
	UserInputService.MouseIconEnabled = true
end)

abbrechen.Activated:Connect(function()
	fenster.Visible = false
end)

neuAnfangen.Activated:Connect(function()
	if bereit then
		bestaetigenEvent:FireServer()
		fenster.Visible = false
	end
end)

RunService.RenderStepped:Connect(function()
	if fenster.Visible then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		-- Weggelaufen? Dann Fenster zu
		local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
		if wurzel and (wurzel.Position - Einstellungen.AltarPosition).Magnitude > 25 then
			fenster.Visible = false
		end
	end
end)

----------------------------------------------------------------------
-- Anzeige unten links: Rebirths und Verzauberung (erst nach dem ersten Rebirth)
----------------------------------------------------------------------

local anzeige = Instance.new("TextLabel")
anzeige.AnchorPoint = Vector2.new(0, 1)
anzeige.Position = UDim2.new(0, 16, 1, -72)
anzeige.Size = UDim2.fromOffset(200, 26)
anzeige.BackgroundColor3 = LILA
anzeige.BackgroundTransparency = 0.25
anzeige.Font = Enum.Font.GothamBold
anzeige.TextSize = 14
anzeige.TextColor3 = Color3.new(1, 1, 1)
anzeige.Visible = false
anzeige.Parent = gui
ecken(anzeige, 8)
TouchSteuerung.hudAnpassen(anzeige)
-- Auf dem Handy oben links unter der Werkzeug-Anzeige (unten links ist das Steuerkreuz)
TouchSteuerung.position(anzeige, UDim2.new(0, 16, 1, -72), function()
	return UDim2.fromOffset(12, if TouchSteuerung.istKlein() then 50 else 64)
end, Vector2.new(0, 0))

local function anzeigeAktualisieren()
	local rebirths = spieler:GetAttribute("Rebirths") or 0
	anzeige.Visible = rebirths > 0
	anzeige.Text = "Rebirth " .. rebirths .. "  ·  x" .. zahl(spieler:GetAttribute("Verzauberung") or 1) .. " Gold"
end

spieler:GetAttributeChangedSignal("Rebirths"):Connect(anzeigeAktualisieren)
spieler:GetAttributeChangedSignal("Verzauberung"):Connect(anzeigeAktualisieren)
anzeigeAktualisieren()
