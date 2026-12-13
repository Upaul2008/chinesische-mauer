-- Verarbeitung (Client): das Werkbank-Fenster und der Fortschrittsbalken.
--
-- Was dieses Skript macht:
--   1. Drückst du an der Werkbank E ("Verarbeiten"), geht ein Fenster auf. Es zeigt,
--      welche Steine du dabeihast, wie lange ein Stein dauert und wie lange alle zusammen.
--   2. Ein Klick auf "Alle Steine verarbeiten" schickt "VerarbeitungStarten" an den Server.
--   3. Solange die Werkbank arbeitet, zeigt ein Balken den Fortschritt des aktuellen Steins
--      und darunter, wie viele Steine noch übrig sind.
--   4. Ist das Fenster zu, aber die Werkbank arbeitet noch, steht unten in der Mitte ein
--      kleiner Balken. So siehst du den Fortschritt auch in der Grube.
--
-- Was wirklich passiert, entscheidet der Server (siehe src/server/Verarbeitung.server.luau).
-- Dieses Skript liest nur die Attribute WerkbankRest, WerkbankArt, WerkbankSteinEnde
-- und ZeitProStein am Spieler.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Verarbeitung = GameConfig.Verarbeitung

local spieler = Players.LocalPlayer

local remotesOrdner = ReplicatedStorage:WaitForChild("Remotes")
local werkbankOeffnenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.WerkbankOeffnen)
local verarbeitungStartenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.VerarbeitungStarten)

local inventar = spieler:WaitForChild("Inventar")

-- Farben, damit alles zur Inventar-Anzeige oben rechts passt
local DUNKEL = Color3.fromRGB(40, 35, 30)
local HELL = Color3.fromRGB(235, 230, 220)
local GRAU = Color3.fromRGB(170, 160, 150)
local GRUEN = Color3.fromRGB(90, 160, 90)

----------------------------------------------------------------------
-- Kleine Bau-Werkzeuge für die Oberfläche
----------------------------------------------------------------------

local function ecken(objekt, radius)
	local ecke = Instance.new("UICorner")
	ecke.CornerRadius = UDim.new(0, radius)
	ecke.Parent = objekt
end

local function text(name, groesse, reihenfolge, eltern)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, groesse + 8)
	label.Font = if groesse >= 22 then Enum.Font.GothamBold else Enum.Font.GothamMedium
	label.TextSize = groesse
	label.TextColor3 = HELL
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.LayoutOrder = reihenfolge
	label.Text = ""
	label.Parent = eltern
	return label
end

-- Ein Balken: dunkler Hintergrund, darin ein farbiger Teil, der von links nach rechts wächst
local function balken(name, hoehe, reihenfolge, eltern)
	local hintergrund = Instance.new("Frame")
	hintergrund.Name = name
	hintergrund.Size = UDim2.new(1, 0, 0, hoehe)
	hintergrund.BackgroundColor3 = Color3.fromRGB(20, 18, 15)
	hintergrund.LayoutOrder = reihenfolge
	hintergrund.Parent = eltern
	ecken(hintergrund, hoehe // 2)

	local fuellung = Instance.new("Frame")
	fuellung.Name = "Fuellung"
	fuellung.Size = UDim2.new(0, 0, 1, 0)
	fuellung.BackgroundColor3 = GRUEN
	fuellung.Parent = hintergrund
	ecken(fuellung, hoehe // 2)

	return hintergrund, fuellung
end

-- Sekunden als "0:14" oder "2:05"
local function zeitText(sekunden)
	sekunden = math.max(0, math.ceil(sekunden))
	return string.format("%d:%02d", sekunden // 60, sekunden % 60)
end

----------------------------------------------------------------------
-- Das Werkbank-Fenster
----------------------------------------------------------------------

local oberflaeche = Instance.new("ScreenGui")
oberflaeche.Name = "WerkbankFenster"
oberflaeche.ResetOnSpawn = false
oberflaeche.Parent = spieler:WaitForChild("PlayerGui")

local fenster = Instance.new("Frame")
fenster.Name = "Fenster"
fenster.AnchorPoint = Vector2.new(0.5, 0.5)
fenster.Position = UDim2.fromScale(0.5, 0.5)
fenster.Size = UDim2.fromOffset(340, 0)
fenster.AutomaticSize = Enum.AutomaticSize.Y
fenster.BackgroundColor3 = DUNKEL
fenster.BackgroundTransparency = 0.1
fenster.Visible = false
fenster.Parent = oberflaeche
ecken(fenster, 12)

local innen = Instance.new("UIPadding")
innen.PaddingTop = UDim.new(0, 12)
innen.PaddingBottom = UDim.new(0, 16)
innen.PaddingLeft = UDim.new(0, 16)
innen.PaddingRight = UDim.new(0, 16)
innen.Parent = fenster

local liste = Instance.new("UIListLayout")
liste.SortOrder = Enum.SortOrder.LayoutOrder
liste.Padding = UDim.new(0, 4)
liste.Parent = fenster

local titel = text("Titel", 24, 0, fenster)
titel.Text = "Werkbank"

-- Schließen-Knopf oben rechts
local schliessen = Instance.new("TextButton")
schliessen.Name = "Schliessen"
schliessen.AnchorPoint = Vector2.new(1, 0)
schliessen.Position = UDim2.new(1, 0, 0, 0)
schliessen.Size = UDim2.fromOffset(30, 30)
schliessen.BackgroundColor3 = Color3.fromRGB(80, 70, 60)
schliessen.Font = Enum.Font.GothamBold
schliessen.TextSize = 18
schliessen.TextColor3 = HELL
schliessen.Text = "X"
schliessen.Parent = titel
ecken(schliessen, 6)

local unterTitel = text("Erklaerung", 15, 1, fenster)
unterTitel.TextColor3 = GRAU
unterTitel.TextWrapped = true
unterTitel.Size = UDim2.new(1, 0, 0, 40)
unterTitel.Text = "Aus jedem Stein wird ein Ziegel. Die Werkbank arbeitet weiter, auch wenn du weggehst."

local dabeiTitel = text("DabeiTitel", 17, 10, fenster)
dabeiTitel.Text = "Du hast dabei:"

local artZeilen = {} -- eine Zeile pro Steinart
for nummer, art in GameConfig.Steinarten do
	local zeile = text("Stein_" .. art.Id, 17, 10 + nummer, fenster)
	zeile.TextColor3 = art.Farbe:Lerp(Color3.new(1, 1, 1), 0.3)
	artZeilen[art.Id] = zeile
end

local zeitZeile = text("Zeit", 16, 30, fenster)
zeitZeile.TextColor3 = GRAU

local startKnopf = Instance.new("TextButton")
startKnopf.Name = "Start"
startKnopf.Size = UDim2.new(1, 0, 0, 44)
startKnopf.BackgroundColor3 = GRUEN
startKnopf.Font = Enum.Font.GothamBold
startKnopf.TextSize = 20
startKnopf.TextColor3 = Color3.new(1, 1, 1)
startKnopf.Text = "Alle Steine verarbeiten"
startKnopf.LayoutOrder = 40
-- Modal = true: Solange das Fenster offen ist, ist die Maus frei, auch in der Ich-Ansicht
-- (ganz reingezoomt) oder mit Shift-Lock. Sonst klebt der Cursor in der Mitte und dreht die Kamera.
startKnopf.Modal = true
startKnopf.Parent = fenster
ecken(startKnopf, 8)

-- Fortschritt (nur sichtbar, während die Werkbank arbeitet)
local inArbeitZeile = text("InArbeit", 17, 50, fenster)
local fensterBalken, fensterFuellung = balken("Fortschritt", 18, 51, fenster)
local restZeile = text("Rest", 16, 52, fenster)
restZeile.TextColor3 = GRAU

----------------------------------------------------------------------
-- Kleiner Balken unten in der Mitte (wenn das Fenster zu ist)
----------------------------------------------------------------------

local mini = Instance.new("Frame")
mini.Name = "MiniFortschritt"
mini.AnchorPoint = Vector2.new(0.5, 1)
mini.Position = UDim2.new(0.5, 0, 1, -90)
mini.Size = UDim2.fromOffset(260, 0)
mini.AutomaticSize = Enum.AutomaticSize.Y
mini.BackgroundColor3 = DUNKEL
mini.BackgroundTransparency = 0.2
mini.Visible = false
mini.Parent = oberflaeche
ecken(mini, 10)

local miniInnen = Instance.new("UIPadding")
miniInnen.PaddingTop = UDim.new(0, 6)
miniInnen.PaddingBottom = UDim.new(0, 8)
miniInnen.PaddingLeft = UDim.new(0, 10)
miniInnen.PaddingRight = UDim.new(0, 10)
miniInnen.Parent = mini

local miniListe = Instance.new("UIListLayout")
miniListe.SortOrder = Enum.SortOrder.LayoutOrder
miniListe.Padding = UDim.new(0, 3)
miniListe.Parent = mini

local miniText = text("Text", 15, 1, mini)
local _, miniFuellung = balken("Balken", 10, 2, mini)

----------------------------------------------------------------------
-- Anzeige aktualisieren
----------------------------------------------------------------------

local function zeitProStein()
	return spieler:GetAttribute("ZeitProStein") or Verarbeitung.ZeitProStein
end

local function steineDabei()
	local summe = 0
	for _, art in GameConfig.Steinarten do
		local anzahl = inventar:FindFirstChild(art.Id)
		local wert = if anzahl then anzahl.Value else 0
		summe += wert
		artZeilen[art.Id].Text = "   " .. art.Name .. ": " .. wert
		artZeilen[art.Id].Visible = wert > 0 or art.Id == "Rohstein"
	end
	return summe
end

-- Wird jedes Bild aufgerufen: Zahlen, Knopf und Balken auf den neuesten Stand bringen
local function aktualisieren()
	local zeit = zeitProStein()
	local rest = spieler:GetAttribute("WerkbankRest") or 0
	local artId = spieler:GetAttribute("WerkbankArt")
	local ende = spieler:GetAttribute("WerkbankSteinEnde")
	local arbeitet = rest > 0 and artId ~= nil and ende ~= nil

	-- Wie weit ist der aktuelle Stein? (0 = gerade angefangen, 1 = fertig)
	local anteil, restZeit = 0, 0
	if arbeitet then
		local uebrig = math.max(0, ende - workspace:GetServerTimeNow())
		anteil = if zeit > 0 then 1 - uebrig / zeit else 1
		restZeit = uebrig + (rest - 1) * zeit
	end
	local art = artId and GameConfig.steinart(artId)
	local farbe = if art then art.Farbe:Lerp(Color3.new(1, 1, 1), 0.2) else GRUEN

	if fenster.Visible then
		local dabei = steineDabei()
		local zeitAlle = dabei * zeit
		zeitZeile.Text = "Zeit pro Stein: " .. zeit .. " s     Für alle: " .. zeitText(zeitAlle)

		startKnopf.Active = dabei > 0
		startKnopf.AutoButtonColor = dabei > 0
		startKnopf.BackgroundColor3 = if dabei > 0 then GRUEN else Color3.fromRGB(90, 85, 80)
		if dabei == 0 then
			startKnopf.Text = "Keine Steine dabei"
		elseif arbeitet then
			startKnopf.Text = dabei .. " Steine nachlegen"
		else
			startKnopf.Text = "Alle " .. dabei .. " Steine verarbeiten"
		end

		inArbeitZeile.Visible = arbeitet
		fensterBalken.Visible = arbeitet
		restZeile.Visible = arbeitet
		if arbeitet then
			inArbeitZeile.Text = "In Arbeit: " .. (if art then art.Name else artId)
			fensterFuellung.Size = UDim2.new(anteil, 0, 1, 0)
			fensterFuellung.BackgroundColor3 = farbe
			restZeile.Text = "Noch " .. rest .. (if rest == 1 then " Stein" else " Steine") .. ", fertig in " .. zeitText(restZeit)
		end
	end

	mini.Visible = arbeitet and not fenster.Visible
	if mini.Visible then
		miniText.Text = "Werkbank: noch " .. rest .. ", fertig in " .. zeitText(restZeit)
		miniFuellung.Size = UDim2.new(anteil, 0, 1, 0)
		miniFuellung.BackgroundColor3 = farbe
	end
end

----------------------------------------------------------------------
-- Öffnen, Schließen, Start
----------------------------------------------------------------------

local function oeffnen()
	fenster.Visible = true
	UserInputService.MouseIconEnabled = true
	aktualisieren()
end

-- Beim Schließen bestimmt wieder die Kamera, was die Maus macht (z. B. Ich-Ansicht oder Shift-Lock)
local function schliessenFenster()
	fenster.Visible = false
end

werkbankOeffnenEvent.OnClientEvent:Connect(oeffnen)
schliessen.Activated:Connect(schliessenFenster)

local letzterStart = 0
startKnopf.Activated:Connect(function()
	if steineDabei() == 0 then
		return
	end
	-- Doppelklicks abfangen
	if os.clock() - letzterStart < 0.5 then
		return
	end
	letzterStart = os.clock()
	verarbeitungStartenEvent:FireServer()
end)

-- Wie weit ist der Spieler von der nächsten Werkbank weg?
local function abstandZurWerkbank()
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return math.huge
	end
	local naechster = math.huge
	for _, werkbank in CollectionService:GetTagged(GameConfig.Tags.Werkbank) do
		local position = if werkbank:IsA("Model") then werkbank:GetPivot().Position else werkbank.Position
		naechster = math.min(naechster, (position - wurzel.Position).Magnitude)
	end
	return naechster
end

RunService.RenderStepped:Connect(function()
	-- Fenster offen: Maus freigeben, damit man die Knöpfe anklicken kann
	if fenster.Visible then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	-- Wer von der Werkbank weggeht, dem geht das Fenster von selbst zu
	if fenster.Visible and abstandZurWerkbank() > Verarbeitung.Reichweite + 5 then
		schliessenFenster()
	end
	aktualisieren()
end)
