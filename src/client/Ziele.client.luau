-- Ziele (Client): Tutorial-Hinweis mit Leuchtstrahl, Aufträge links und das Erfolge-Fenster.
--
-- Was du siehst:
--   1. Tutorial (nur am Anfang): Oben unter dem Gold steht, was als Nächstes zu tun ist.
--      Ein Leuchtstrahl führt von dir zum Ziel, über dem Ziel schwebt ein Pfeil, und ein
--      kleiner Pfeil im Hinweis zeigt, in welche Richtung du laufen musst.
--   2. Aufträge: Links am Rand stehen 3 Aufträge mit Fortschrittsbalken.
--      Ist einer fertig, erscheint "Abholen" für die Belohnung.
--   3. Erfolge: Mit J (oder dem Knopf "Erfolge") geht ein Fenster mit allen Erfolgen auf.
--      Schaffst du einen, kommt oben eine Meldung mit Pokal.
--   4. Tägliche Belohnung: Kommst du an einem neuen Tag ins Spiel, geht ein Fenster mit den
--      7 Tagen deiner Serie auf. Später kommst du über den Knopf unter den Aufträgen hin.
--
-- Was wirklich passiert, entscheidet der Server (siehe src/server/Ziele.luau).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local ZieleConfig = require(ReplicatedStorage.Shared.ZieleConfig)

local spieler = Players.LocalPlayer
local kamera = workspace.CurrentCamera

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local datenEvent = remotes:WaitForChild(ZieleConfig.RemoteDaten)
local aktionEvent = remotes:WaitForChild(ZieleConfig.RemoteAktion)
local erfolgEvent = remotes:WaitForChild(ZieleConfig.RemoteErfolg)

local DUNKEL = Color3.fromRGB(40, 35, 30)
local DUNKLER = Color3.fromRGB(28, 24, 20)
local GOLD = Color3.fromRGB(255, 200, 60)
local GRUEN = Color3.fromRGB(90, 190, 90)
local STRAHL = Color3.fromRGB(255, 215, 90)

local daten = nil -- was der Server zuletzt geschickt hat

----------------------------------------------------------------------
-- Kleine Bausteine für die Oberfläche
----------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "Ziele"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = spieler:WaitForChild("PlayerGui")

local function ecken(objekt, radius)
	local ecke = Instance.new("UICorner")
	ecke.CornerRadius = UDim.new(0, radius or 8)
	ecke.Parent = objekt
end

local function rand(objekt, farbe, dicke)
	local strich = Instance.new("UIStroke")
	strich.Color = farbe or GOLD
	strich.Thickness = dicke or 2
	strich.Transparency = 0.3
	strich.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	strich.Parent = objekt
	return strich
end

local function text(eltern, inhalt, groesse, schrift, farbe)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Text = inhalt or ""
	t.TextSize = groesse or 16
	t.Font = schrift or Enum.Font.Gotham
	t.TextColor3 = farbe or Color3.new(1, 1, 1)
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextWrapped = true
	t.Parent = eltern
	return t
end

local function knopf(eltern, inhalt, farbe)
	local k = Instance.new("TextButton")
	k.Text = inhalt
	k.TextSize = 15
	k.Font = Enum.Font.GothamBold
	k.TextColor3 = Color3.new(1, 1, 1)
	k.BackgroundColor3 = farbe or GRUEN
	k.AutoButtonColor = true
	k.Parent = eltern
	ecken(k, 6)
	return k
end

local function balken(eltern)
	local hinten = Instance.new("Frame")
	hinten.BackgroundColor3 = DUNKLER
	hinten.BorderSizePixel = 0
	hinten.Parent = eltern
	ecken(hinten, 4)
	local vorne = Instance.new("Frame")
	vorne.Name = "Fuellung"
	vorne.BackgroundColor3 = GOLD
	vorne.BorderSizePixel = 0
	vorne.Size = UDim2.fromScale(0, 1)
	vorne.Parent = hinten
	ecken(vorne, 4)
	return hinten, vorne
end

----------------------------------------------------------------------
-- 1. Tutorial-Hinweis oben
----------------------------------------------------------------------

local hinweis = Instance.new("Frame")
hinweis.Name = "TutorialHinweis"
hinweis.AnchorPoint = Vector2.new(0.5, 0)
hinweis.Position = UDim2.new(0.5, 0, 0, 92)
hinweis.Size = UDim2.fromOffset(470, 0)
hinweis.AutomaticSize = Enum.AutomaticSize.Y
hinweis.BackgroundColor3 = DUNKEL
hinweis.BackgroundTransparency = 0.1
hinweis.Visible = false
hinweis.Parent = gui
ecken(hinweis, 10)
rand(hinweis, GOLD, 2)

local hinweisPolster = Instance.new("UIPadding")
hinweisPolster.PaddingLeft = UDim.new(0, 64)
hinweisPolster.PaddingRight = UDim.new(0, 12)
hinweisPolster.PaddingTop = UDim.new(0, 8)
hinweisPolster.PaddingBottom = UDim.new(0, 10)
hinweisPolster.Parent = hinweis

local hinweisListe = Instance.new("UIListLayout")
hinweisListe.SortOrder = Enum.SortOrder.LayoutOrder
hinweisListe.Padding = UDim.new(0, 3)
hinweisListe.Parent = hinweis

local schrittText = text(hinweis, "", 12, Enum.Font.GothamBold, Color3.fromRGB(220, 190, 120))
schrittText.Size = UDim2.new(1, 0, 0, 14)
schrittText.LayoutOrder = 1

local titelText = text(hinweis, "", 19, Enum.Font.GothamBold, GOLD)
titelText.Size = UDim2.new(1, 0, 0, 22)
titelText.LayoutOrder = 2

local hinweisText = text(hinweis, "", 15)
hinweisText.Size = UDim2.new(1, 0, 0, 0)
hinweisText.AutomaticSize = Enum.AutomaticSize.Y
hinweisText.LayoutOrder = 3

local extraText = text(hinweis, "", 15, Enum.Font.GothamBold, Color3.fromRGB(150, 220, 255))
extraText.Size = UDim2.new(1, 0, 0, 0)
extraText.AutomaticSize = Enum.AutomaticSize.Y
extraText.LayoutOrder = 4

local zeileUnten = Instance.new("Frame")
zeileUnten.BackgroundTransparency = 1
zeileUnten.Size = UDim2.new(1, 0, 0, 22)
zeileUnten.LayoutOrder = 5
zeileUnten.Parent = hinweis

local standText = text(zeileUnten, "", 15, Enum.Font.GothamBold, GOLD)
standText.Size = UDim2.new(1, -110, 1, 0)

local ueberspringen = Instance.new("TextButton")
ueberspringen.AnchorPoint = Vector2.new(1, 0)
ueberspringen.Position = UDim2.new(1, 0, 0, 0)
ueberspringen.Size = UDim2.fromOffset(104, 22)
ueberspringen.BackgroundTransparency = 1
ueberspringen.Text = "Überspringen"
ueberspringen.TextSize = 13
ueberspringen.Font = Enum.Font.Gotham
ueberspringen.TextColor3 = Color3.fromRGB(180, 170, 160)
ueberspringen.TextXAlignment = Enum.TextXAlignment.Right
ueberspringen.Parent = zeileUnten
ueberspringen.Activated:Connect(function()
	aktionEvent:FireServer("TutorialUeberspringen")
end)

-- Der Richtungspfeil links im Hinweis (dreht sich zum Ziel)
local pfeilKreis = Instance.new("Frame")
pfeilKreis.AnchorPoint = Vector2.new(0, 0.5)
pfeilKreis.Position = UDim2.new(0, -54, 0.5, 0)
pfeilKreis.Size = UDim2.fromOffset(44, 44)
pfeilKreis.BackgroundColor3 = DUNKLER
pfeilKreis.Parent = hinweis
ecken(pfeilKreis, 22)
rand(pfeilKreis, GOLD, 2)

local pfeil = text(pfeilKreis, "▲", 26, Enum.Font.GothamBold, GOLD)
pfeil.Size = UDim2.fromScale(1, 1)
pfeil.TextXAlignment = Enum.TextXAlignment.Center

local abstandText = text(pfeilKreis, "", 11, Enum.Font.GothamBold, Color3.new(1, 1, 1))
abstandText.AnchorPoint = Vector2.new(0.5, 0)
abstandText.Position = UDim2.new(0.5, 0, 1, 2)
abstandText.Size = UDim2.fromOffset(60, 14)
abstandText.TextXAlignment = Enum.TextXAlignment.Center
abstandText.TextStrokeTransparency = 0.4

----------------------------------------------------------------------
-- Leuchtstrahl und schwebender Pfeil über dem Ziel
----------------------------------------------------------------------

local zielAnker = Instance.new("Attachment")
zielAnker.Name = "TutorialZiel"
zielAnker.Parent = workspace.Terrain

local strahl = Instance.new("Beam")
strahl.Name = "TutorialStrahl"
strahl.Attachment1 = zielAnker
strahl.Color = ColorSequence.new(STRAHL)
strahl.LightEmission = 1
strahl.LightInfluence = 0
strahl.Width0 = 0.5
strahl.Width1 = 0.5
strahl.FaceCamera = true
strahl.Segments = 1
strahl.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.9),
	NumberSequenceKeypoint.new(0.15, 0.35),
	NumberSequenceKeypoint.new(1, 0.2),
})
strahl.Enabled = false
strahl.Parent = workspace.Terrain

-- Senkrechter Lichtstrahl am Ziel, damit man es auch von weitem sieht
local saeulenAnker = Instance.new("Attachment")
saeulenAnker.Name = "TutorialZielOben"
saeulenAnker.Parent = workspace.Terrain

local saeule = Instance.new("Beam")
saeule.Name = "TutorialSaeule"
saeule.Attachment0 = zielAnker
saeule.Attachment1 = saeulenAnker
saeule.Color = ColorSequence.new(STRAHL)
saeule.LightEmission = 1
saeule.LightInfluence = 0
saeule.Width0 = 3
saeule.Width1 = 3
saeule.FaceCamera = true
saeule.Transparency = NumberSequence.new(0.4, 1)
saeule.Enabled = false
saeule.Parent = workspace.Terrain

local markierung = Instance.new("BillboardGui")
markierung.Name = "TutorialMarkierung"
markierung.Adornee = zielAnker
markierung.AlwaysOnTop = true
markierung.Size = UDim2.fromOffset(60, 70)
markierung.StudsOffsetWorldSpace = Vector3.new(0, 7, 0)
markierung.LightInfluence = 0
markierung.Enabled = false
markierung.Parent = gui

local markierungPfeil = text(markierung, "▼", 46, Enum.Font.GothamBold, GOLD)
markierungPfeil.Size = UDim2.new(1, 0, 0, 50)
markierungPfeil.TextXAlignment = Enum.TextXAlignment.Center
markierungPfeil.TextStrokeTransparency = 0.2
markierungPfeil.TextStrokeColor3 = Color3.fromRGB(80, 50, 0)

local markierungText = text(markierung, "", 13, Enum.Font.GothamBold, Color3.new(1, 1, 1))
markierungText.Position = UDim2.fromOffset(-40, 50)
markierungText.Size = UDim2.new(1, 80, 0, 18)
markierungText.TextXAlignment = Enum.TextXAlignment.Center
markierungText.TextStrokeTransparency = 0.3

local spielerAnker = nil -- Attachment in deiner Figur (Anfang des Strahls)

local function spielerAnkerHolen()
	local figur = spieler.Character
	local wurzel = figur and figur:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return nil
	end
	if not spielerAnker or spielerAnker.Parent ~= wurzel then
		spielerAnker = Instance.new("Attachment")
		spielerAnker.Name = "TutorialStart"
		spielerAnker.Position = Vector3.new(0, -1.5, 0)
		spielerAnker.Parent = wurzel
		strahl.Attachment0 = spielerAnker
	end
	return spielerAnker
end

-- Wo ist das Ziel gerade? Gibt Position und Namen zurück (oder nil).
local function zielFinden(ziel)
	if ziel == "Grube" then
		-- der Alte Steinbruch auf der eigenen Parzelle
		return GameConfig.bruchMitte(GameConfig.Steinbrueche[1], GameConfig.parzelleVon(spieler)) + Vector3.new(0, 2, 0), "Grube"
	elseif ziel == "Werkstatt" then
		return GameConfig.Zonen.Verarbeitung.Position + Vector3.new(0, 2, 0), "Werkstatt"
	elseif ziel == "Station" then
		local phase = spieler:GetAttribute("WerkbankPhase")
		local station = phase and GameConfig.stationFuerSchritt(phase) or GameConfig.station("Ofen")
		if not station then
			return nil
		end
		for _, modell in CollectionService:GetTagged(GameConfig.Tags.Werkbank) do
			if modell:GetAttribute("Station") == station.Id and modell:IsA("Model") then
				local teil = modell.PrimaryPart
				if teil then
					return teil.Position, station.Name
				end
				return modell:GetPivot().Position, station.Name
			end
		end
		return GameConfig.Zonen.Verarbeitung.Position, station.Name
	elseif ziel == "Mauer" then
		-- das Ziel auf der eigenen Mauer (MauerSlots legt pro Spieler eine Mauer an)
		local mauern = workspace:FindFirstChild("MauerStrecke") and workspace.MauerStrecke:FindFirstChild("Mauern")
		local eigene = mauern and mauern:FindFirstChild("Mauer_" .. GameConfig.parzelleVon(spieler))
		local mauerZiel = eigene and eigene:FindFirstChild("MauerZiel")
		if mauerZiel and mauerZiel:IsA("BasePart") then
			return mauerZiel.Position, "Mauer"
		end
		return GameConfig.Zonen.Mauer.Position + Vector3.new(0, 0, GameConfig.parzelleZ(GameConfig.parzelleVon(spieler))), "Mauer"
	elseif type(ziel) == "string" and ziel:sub(1, 6) == "Laden:" then
		local ladenId = ziel:sub(7)
		for _, eingang in CollectionService:GetTagged(GameConfig.Tags.Laden) do
			if eingang:GetAttribute("LadenId") == ladenId and eingang:IsA("BasePart") then
				local laden = nil
				for _, eintrag in GameConfig.Laeden do
					if eintrag.Id == ladenId then
						laden = eintrag
					end
				end
				return eingang.Position, if laden then laden.Name else ladenId
			end
		end
	end
	return nil
end

-- Jeden Frame: Strahl, Markierung und Richtungspfeil nachführen
local zeit = 0
RunService.RenderStepped:Connect(function(dt)
	zeit += dt
	local tutorial = daten and daten.Tutorial
	local position, name = nil, nil
	if tutorial and tutorial.Ziel then
		position, name = zielFinden(tutorial.Ziel)
	end
	local anker = position and spielerAnkerHolen()

	if not position or not anker then
		strahl.Enabled = false
		saeule.Enabled = false
		markierung.Enabled = false
		pfeilKreis.Visible = false
		return
	end

	zielAnker.WorldPosition = position
	saeulenAnker.WorldPosition = position + Vector3.new(0, 60, 0)
	local abstand = (anker.WorldPosition - position).Magnitude
	local nah = abstand < 14

	strahl.Enabled = not nah
	saeule.Enabled = true
	markierung.Enabled = true
	pfeilKreis.Visible = true

	-- Strahl pulsiert leicht, der Pfeil über dem Ziel hüpft
	local puls = 0.5 + 0.5 * math.sin(zeit * 4)
	strahl.Width0 = 0.4 + 0.25 * puls
	strahl.Width1 = strahl.Width0
	markierungPfeil.Position = UDim2.fromOffset(0, math.sin(zeit * 3) * 6)
	markierungText.Text = name or ""
	abstandText.Text = math.floor(abstand) .. " m"

	-- Richtungspfeil: Winkel zwischen Blickrichtung der Kamera und Ziel (von oben gesehen)
	local richtung = kamera.CFrame:VectorToObjectSpace(position - kamera.CFrame.Position)
	local winkel = math.deg(math.atan2(richtung.X, -richtung.Z))
	pfeil.Rotation = winkel
end)

local function tutorialZeigen()
	local tutorial = daten and daten.Tutorial
	if not tutorial then
		hinweis.Visible = false
		return
	end
	hinweis.Visible = true
	schrittText.Text = "TUTORIAL  " .. tutorial.Nr .. " / " .. tutorial.Anzahl
	titelText.Text = tutorial.Titel or ""
	hinweisText.Text = tutorial.Text or ""
	if tutorial.Menge and tutorial.Stand then
		standText.Text = math.max(0, tutorial.Stand) .. " / " .. tutorial.Menge
	else
		standText.Text = ""
	end
	ueberspringen.Visible = tutorial.Nr < tutorial.Anzahl
end

-- Im Ziegel-Schritt: Hinweis je nach Werkstatt-Schritt
local function extraHinweis()
	local tutorial = daten and daten.Tutorial
	if tutorial and tutorial.Ziel == "Station" then
		local phase = spieler:GetAttribute("WerkbankPhase") or "Leer"
		extraText.Text = ZieleConfig.WerkstattHinweise[phase] or ""
		extraText.Visible = extraText.Text ~= ""
	else
		extraText.Text = ""
		extraText.Visible = false
	end
end
spieler:GetAttributeChangedSignal("WerkbankPhase"):Connect(extraHinweis)

-- Neuer Schritt: Hinweis kurz aufleuchten lassen
local letzterSchritt = nil
local function schrittWechsel()
	local nr = daten and daten.Tutorial and daten.Tutorial.Nr
	if nr and nr ~= letzterSchritt then
		hinweis.Position = UDim2.new(0.5, 0, 0, 70)
		TweenService:Create(hinweis, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Position = UDim2.new(0.5, 0, 0, 92) }):Play()
	end
	letzterSchritt = nr
end

----------------------------------------------------------------------
-- 2. Aufträge links am Rand
----------------------------------------------------------------------

local auftragsKasten = Instance.new("Frame")
auftragsKasten.Name = "Auftraege"
auftragsKasten.AnchorPoint = Vector2.new(0, 0.5)
auftragsKasten.Position = UDim2.new(0, 12, 0.5, 0)
auftragsKasten.Size = UDim2.fromOffset(250, 0)
auftragsKasten.AutomaticSize = Enum.AutomaticSize.Y
auftragsKasten.BackgroundColor3 = DUNKEL
auftragsKasten.BackgroundTransparency = 0.2
auftragsKasten.Parent = gui
ecken(auftragsKasten, 10)

local auftragsPolster = Instance.new("UIPadding")
auftragsPolster.PaddingLeft = UDim.new(0, 10)
auftragsPolster.PaddingRight = UDim.new(0, 10)
auftragsPolster.PaddingTop = UDim.new(0, 8)
auftragsPolster.PaddingBottom = UDim.new(0, 10)
auftragsPolster.Parent = auftragsKasten

local auftragsListe = Instance.new("UIListLayout")
auftragsListe.SortOrder = Enum.SortOrder.LayoutOrder
auftragsListe.Padding = UDim.new(0, 6)
auftragsListe.Parent = auftragsKasten

local kopf = Instance.new("TextButton")
kopf.BackgroundTransparency = 1
kopf.Size = UDim2.new(1, 0, 0, 22)
kopf.Text = ""
kopf.LayoutOrder = 0
kopf.Parent = auftragsKasten

local kopfText = text(kopf, "📜 Aufträge", 17, Enum.Font.GothamBold, GOLD)
kopfText.Size = UDim2.new(1, -30, 1, 0)

local zuklappText = text(kopf, "–", 18, Enum.Font.GothamBold, GOLD)
zuklappText.AnchorPoint = Vector2.new(1, 0)
zuklappText.Position = UDim2.new(1, 0, 0, 0)
zuklappText.Size = UDim2.fromOffset(24, 22)
zuklappText.TextXAlignment = Enum.TextXAlignment.Right

local eintraegeOrdner = Instance.new("Frame")
eintraegeOrdner.BackgroundTransparency = 1
eintraegeOrdner.Size = UDim2.new(1, 0, 0, 0)
eintraegeOrdner.AutomaticSize = Enum.AutomaticSize.Y
eintraegeOrdner.LayoutOrder = 1
eintraegeOrdner.Parent = auftragsKasten

local eintraegeListe = Instance.new("UIListLayout")
eintraegeListe.SortOrder = Enum.SortOrder.LayoutOrder
eintraegeListe.Padding = UDim.new(0, 8)
eintraegeListe.Parent = eintraegeOrdner

local erfolgeKnopf = knopf(auftragsKasten, "🏆 Erfolge (J)", Color3.fromRGB(150, 110, 40))
erfolgeKnopf.Size = UDim2.new(1, 0, 0, 28)
erfolgeKnopf.LayoutOrder = 2

local taeglichKnopf = knopf(auftragsKasten, "🎁 Tägliche Belohnung!", Color3.fromRGB(200, 120, 40))
taeglichKnopf.Size = UDim2.new(1, 0, 0, 30)
taeglichKnopf.LayoutOrder = 3
taeglichKnopf.Visible = false
TweenService:Create(taeglichKnopf, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
	BackgroundColor3 = Color3.fromRGB(240, 170, 60),
}):Play()

local zugeklappt = false
kopf.Activated:Connect(function()
	zugeklappt = not zugeklappt
	eintraegeOrdner.Visible = not zugeklappt
	erfolgeKnopf.Visible = not zugeklappt
	taeglichKnopf.Visible = not zugeklappt and daten ~= nil and daten.Taeglich ~= nil and daten.Taeglich.Verfuegbar
	zuklappText.Text = if zugeklappt then "+" else "–"
end)

local function auftragsEintrag(auftrag, reihenfolge)
	local rahmen = Instance.new("Frame")
	rahmen.BackgroundColor3 = if auftrag.Fertig then Color3.fromRGB(50, 75, 40) else DUNKLER
	rahmen.BackgroundTransparency = 0.2
	rahmen.Size = UDim2.new(1, 0, 0, 0)
	rahmen.AutomaticSize = Enum.AutomaticSize.Y
	rahmen.LayoutOrder = reihenfolge
	rahmen.Parent = eintraegeOrdner
	ecken(rahmen, 6)
	if auftrag.Fertig then
		rand(rahmen, GRUEN, 2)
	end

	local polster = Instance.new("UIPadding")
	polster.PaddingLeft = UDim.new(0, 8)
	polster.PaddingRight = UDim.new(0, 8)
	polster.PaddingTop = UDim.new(0, 6)
	polster.PaddingBottom = UDim.new(0, 8)
	polster.Parent = rahmen

	local liste = Instance.new("UIListLayout")
	liste.SortOrder = Enum.SortOrder.LayoutOrder
	liste.Padding = UDim.new(0, 4)
	liste.Parent = rahmen

	local name = text(rahmen, auftrag.Text, 14, Enum.Font.GothamBold)
	name.Size = UDim2.new(1, 0, 0, 0)
	name.AutomaticSize = Enum.AutomaticSize.Y
	name.LayoutOrder = 1

	local hinten, vorne = balken(rahmen)
	hinten.Size = UDim2.new(1, 0, 0, 14)
	hinten.LayoutOrder = 2
	vorne.Size = UDim2.fromScale(math.clamp(auftrag.Stand / auftrag.Menge, 0, 1), 1)
	vorne.BackgroundColor3 = if auftrag.Fertig then GRUEN else GOLD
	local zahl = text(hinten, ZieleConfig.zahl(auftrag.Stand) .. " / " .. ZieleConfig.zahl(auftrag.Menge), 11, Enum.Font.GothamBold)
	zahl.Size = UDim2.fromScale(1, 1)
	zahl.TextXAlignment = Enum.TextXAlignment.Center
	zahl.ZIndex = 2

	local belohnung = text(rahmen, "🎁 " .. auftrag.Belohnung, 12, Enum.Font.Gotham, Color3.fromRGB(230, 210, 150))
	belohnung.Size = UDim2.new(1, 0, 0, 14)
	belohnung.LayoutOrder = 3

	if auftrag.Fertig then
		local abholen = knopf(rahmen, "Abholen!", GRUEN)
		abholen.Size = UDim2.new(1, 0, 0, 26)
		abholen.LayoutOrder = 4
		abholen.Activated:Connect(function()
			abholen.Active = false
			abholen.Text = "..."
			aktionEvent:FireServer("Abholen", auftrag.Nr)
		end)
		-- Knopf pulsiert, damit man ihn bemerkt
		TweenService:Create(abholen, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
			BackgroundColor3 = Color3.fromRGB(130, 230, 110),
		}):Play()
	end
end

local function auftraegeZeigen()
	for _, kind in eintraegeOrdner:GetChildren() do
		if kind:IsA("Frame") then
			kind:Destroy()
		end
	end
	if not daten then
		return
	end
	local fertige = 0
	for i, auftrag in daten.Auftraege do
		auftragsEintrag(auftrag, i)
		if auftrag.Fertig then
			fertige += 1
		end
	end
	kopfText.Text = if fertige > 0 then "📜 Aufträge  (" .. fertige .. " fertig!)" else "📜 Aufträge"
end

----------------------------------------------------------------------
-- 3. Erfolge-Fenster
----------------------------------------------------------------------

local fenster = Instance.new("Frame")
fenster.Name = "ErfolgeFenster"
fenster.AnchorPoint = Vector2.new(0.5, 0.5)
fenster.Position = UDim2.fromScale(0.5, 0.5)
fenster.Size = UDim2.fromOffset(560, 470)
fenster.BackgroundColor3 = DUNKEL
fenster.Visible = false
fenster.Parent = gui
ecken(fenster, 12)
rand(fenster, GOLD, 2)

local fensterTitel = text(fenster, "🏆 Erfolge", 22, Enum.Font.GothamBold, GOLD)
fensterTitel.Position = UDim2.fromOffset(16, 10)
fensterTitel.Size = UDim2.new(1, -80, 0, 28)

local fensterInfo = text(fenster, "", 14, Enum.Font.Gotham, Color3.fromRGB(220, 210, 190))
fensterInfo.Position = UDim2.fromOffset(16, 40)
fensterInfo.Size = UDim2.new(1, -32, 0, 18)

local schliessen = knopf(fenster, "X", Color3.fromRGB(170, 60, 50))
schliessen.AnchorPoint = Vector2.new(1, 0)
schliessen.Position = UDim2.new(1, -12, 0, 12)
schliessen.Size = UDim2.fromOffset(32, 32)

local erfolgListe = Instance.new("ScrollingFrame")
erfolgListe.Position = UDim2.fromOffset(12, 66)
erfolgListe.Size = UDim2.new(1, -24, 1, -116)
erfolgListe.BackgroundTransparency = 1
erfolgListe.BorderSizePixel = 0
erfolgListe.ScrollBarThickness = 6
erfolgListe.CanvasSize = UDim2.new()
erfolgListe.AutomaticCanvasSize = Enum.AutomaticSize.Y
erfolgListe.Parent = fenster

local erfolgRaster = Instance.new("UIGridLayout")
erfolgRaster.CellSize = UDim2.new(0.5, -6, 0, 92)
erfolgRaster.CellPadding = UDim2.fromOffset(8, 8)
erfolgRaster.SortOrder = Enum.SortOrder.LayoutOrder
erfolgRaster.Parent = erfolgListe

local tutorialNeu = knopf(fenster, "Tutorial neu starten", Color3.fromRGB(80, 110, 160))
tutorialNeu.AnchorPoint = Vector2.new(0, 1)
tutorialNeu.Position = UDim2.new(0, 12, 1, -10)
tutorialNeu.Size = UDim2.fromOffset(190, 32)
tutorialNeu.Activated:Connect(function()
	aktionEvent:FireServer("TutorialNeu")
	fenster.Visible = false
end)

local erledigtText = text(fenster, "", 13, Enum.Font.Gotham, Color3.fromRGB(200, 190, 170))
erledigtText.AnchorPoint = Vector2.new(1, 1)
erledigtText.Position = UDim2.new(1, -14, 1, -14)
erledigtText.Size = UDim2.fromOffset(300, 20)
erledigtText.TextXAlignment = Enum.TextXAlignment.Right

local function erfolgeZeigen()
	for _, kind in erfolgListe:GetChildren() do
		if kind:IsA("Frame") then
			kind:Destroy()
		end
	end
	if not daten then
		return
	end

	-- Pro Reihe nur eine Karte: die nächste Stufe, die noch fehlt (oder die letzte)
	local reihen, reihenfolge = {}, {}
	local geschafft = 0
	for _, erfolg in daten.Erfolge do
		if erfolg.Geschafft then
			geschafft += 1
		end
		local r = reihen[erfolg.Reihe]
		if not r then
			r = { Stufen = {} }
			reihen[erfolg.Reihe] = r
			table.insert(reihenfolge, erfolg.Reihe)
		end
		table.insert(r.Stufen, erfolg)
	end
	fensterInfo.Text = geschafft .. " von " .. #daten.Erfolge .. " Erfolgen geschafft"
	erledigtText.Text = "Erledigte Aufträge: " .. (daten.Erledigt or 0)

	for nummer, reiheId in reihenfolge do
		local stufen = reihen[reiheId].Stufen
		local aktuell = stufen[#stufen]
		local sterne = ""
		for _, erfolg in stufen do
			sterne ..= if erfolg.Geschafft then "★" else "☆"
		end
		for _, erfolg in stufen do
			if not erfolg.Geschafft then
				aktuell = erfolg
				break
			end
		end
		local alleFertig = aktuell.Geschafft

		local karte = Instance.new("Frame")
		karte.BackgroundColor3 = if alleFertig then Color3.fromRGB(70, 60, 25) else DUNKLER
		karte.LayoutOrder = if alleFertig then 1000 + nummer else nummer
		karte.Parent = erfolgListe
		ecken(karte, 8)
		if alleFertig then
			rand(karte, GOLD, 2)
		end

		local name = text(karte, aktuell.Name, 15, Enum.Font.GothamBold, if alleFertig then GOLD else Color3.new(1, 1, 1))
		name.Position = UDim2.fromOffset(10, 6)
		name.Size = UDim2.new(1, -20, 0, 18)

		local sterneText = text(karte, sterne, 14, Enum.Font.GothamBold, GOLD)
		sterneText.AnchorPoint = Vector2.new(1, 0)
		sterneText.Position = UDim2.new(1, -10, 0, 6)
		sterneText.Size = UDim2.fromOffset(100, 18)
		sterneText.TextXAlignment = Enum.TextXAlignment.Right

		local beschreibung = text(karte, aktuell.Text, 13, Enum.Font.Gotham, Color3.fromRGB(220, 215, 205))
		beschreibung.Position = UDim2.fromOffset(10, 26)
		beschreibung.Size = UDim2.new(1, -20, 0, 16)

		local hinten, vorne = balken(karte)
		hinten.Position = UDim2.fromOffset(10, 48)
		hinten.Size = UDim2.new(1, -20, 0, 14)
		vorne.Size = UDim2.fromScale(math.clamp(aktuell.Stand / aktuell.Menge, 0, 1), 1)
		vorne.BackgroundColor3 = if alleFertig then GRUEN else GOLD
		local zahl = text(hinten, if alleFertig then "Alles geschafft!" else ZieleConfig.zahl(aktuell.Stand) .. " / " .. ZieleConfig.zahl(aktuell.Menge), 11, Enum.Font.GothamBold)
		zahl.Size = UDim2.fromScale(1, 1)
		zahl.TextXAlignment = Enum.TextXAlignment.Center
		zahl.ZIndex = 2

		local belohnung = text(karte, if alleFertig then "" else "🎁 " .. aktuell.Belohnung, 12, Enum.Font.Gotham, Color3.fromRGB(230, 210, 150))
		belohnung.Position = UDim2.fromOffset(10, 68)
		belohnung.Size = UDim2.new(1, -20, 0, 16)
	end
end

local function fensterUmschalten(offen)
	if offen == nil then
		offen = not fenster.Visible
	end
	fenster.Visible = offen
	if offen then
		erfolgeZeigen()
	end
end

schliessen.Activated:Connect(function()
	fensterUmschalten(false)
end)
erfolgeKnopf.Activated:Connect(function()
	fensterUmschalten()
end)

UserInputService.InputBegan:Connect(function(eingabe, vomSpielBenutzt)
	if not vomSpielBenutzt and eingabe.KeyCode == ZieleConfig.Taste then
		fensterUmschalten()
	end
end)

----------------------------------------------------------------------
-- 4. "Erfolg geschafft!"-Meldung oben
----------------------------------------------------------------------

local meldungsSchlange = {}
local zeigtMeldung = false

local function naechsteMeldung()
	if zeigtMeldung or #meldungsSchlange == 0 then
		return
	end
	zeigtMeldung = true
	local m = table.remove(meldungsSchlange, 1)

	local kasten = Instance.new("Frame")
	kasten.AnchorPoint = Vector2.new(0.5, 1)
	kasten.Position = UDim2.new(0.5, 0, 0, -10)
	kasten.Size = UDim2.fromOffset(380, 74)
	kasten.BackgroundColor3 = Color3.fromRGB(70, 55, 20)
	kasten.Parent = gui
	ecken(kasten, 12)
	rand(kasten, GOLD, 3)

	local pokal = text(kasten, "🏆", 40, Enum.Font.GothamBold)
	pokal.Position = UDim2.fromOffset(10, 0)
	pokal.Size = UDim2.fromOffset(56, 74)
	pokal.TextXAlignment = Enum.TextXAlignment.Center

	local oben = text(kasten, "Erfolg geschafft: " .. m.Name, 17, Enum.Font.GothamBold, GOLD)
	oben.Position = UDim2.fromOffset(72, 8)
	oben.Size = UDim2.new(1, -82, 0, 20)

	local mitte = text(kasten, m.Text, 13)
	mitte.Position = UDim2.fromOffset(72, 30)
	mitte.Size = UDim2.new(1, -82, 0, 16)

	local unten = text(kasten, "🎁 " .. m.Belohnung, 13, Enum.Font.GothamBold, Color3.fromRGB(150, 230, 120))
	unten.Position = UDim2.fromOffset(72, 50)
	unten.Size = UDim2.new(1, -82, 0, 16)

	local rein = TweenService:Create(kasten, TweenInfo.new(0.5, Enum.EasingStyle.Back), { Position = UDim2.new(0.5, 0, 0.38, 0) })
	rein:Play()
	task.delay(4, function()
		local raus = TweenService:Create(kasten, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.new(0.5, 0, 0, -10) })
		raus:Play()
		raus.Completed:Wait()
		kasten:Destroy()
		zeigtMeldung = false
		naechsteMeldung()
	end)
end

erfolgEvent.OnClientEvent:Connect(function(name, beschreibung, belohnung)
	table.insert(meldungsSchlange, { Name = name, Text = beschreibung, Belohnung = belohnung })
	naechsteMeldung()
end)

----------------------------------------------------------------------
-- 5. Tägliche Belohnung
----------------------------------------------------------------------

local taeglichFenster = Instance.new("Frame")
taeglichFenster.Name = "TaeglichFenster"
taeglichFenster.AnchorPoint = Vector2.new(0.5, 0.5)
taeglichFenster.Position = UDim2.fromScale(0.5, 0.5)
taeglichFenster.Size = UDim2.fromOffset(640, 270)
taeglichFenster.BackgroundColor3 = DUNKEL
taeglichFenster.Visible = false
taeglichFenster.Parent = gui
ecken(taeglichFenster, 12)
rand(taeglichFenster, GOLD, 2)

local taeglichTitel = text(taeglichFenster, "🎁 Tägliche Belohnung", 22, Enum.Font.GothamBold, GOLD)
taeglichTitel.Position = UDim2.fromOffset(16, 10)
taeglichTitel.Size = UDim2.new(1, -80, 0, 28)

local serieText = text(taeglichFenster, "", 14, Enum.Font.Gotham, Color3.fromRGB(220, 210, 190))
serieText.Position = UDim2.fromOffset(16, 40)
serieText.Size = UDim2.new(1, -32, 0, 18)

local taeglichZu = knopf(taeglichFenster, "X", Color3.fromRGB(170, 60, 50))
taeglichZu.AnchorPoint = Vector2.new(1, 0)
taeglichZu.Position = UDim2.new(1, -12, 0, 12)
taeglichZu.Size = UDim2.fromOffset(32, 32)
taeglichZu.Activated:Connect(function()
	taeglichFenster.Visible = false
end)

local tageReihe = Instance.new("Frame")
tageReihe.BackgroundTransparency = 1
tageReihe.Position = UDim2.fromOffset(16, 68)
tageReihe.Size = UDim2.new(1, -32, 0, 130)
tageReihe.Parent = taeglichFenster

local tageListe = Instance.new("UIListLayout")
tageListe.FillDirection = Enum.FillDirection.Horizontal
tageListe.HorizontalAlignment = Enum.HorizontalAlignment.Center
tageListe.Padding = UDim.new(0, 6)
tageListe.SortOrder = Enum.SortOrder.LayoutOrder
tageListe.Parent = tageReihe

local taeglichAbholen = knopf(taeglichFenster, "Abholen!", GRUEN)
taeglichAbholen.AnchorPoint = Vector2.new(0.5, 1)
taeglichAbholen.Position = UDim2.new(0.5, 0, 1, -14)
taeglichAbholen.Size = UDim2.fromOffset(220, 40)
taeglichAbholen.TextSize = 18
taeglichAbholen.Activated:Connect(function()
	aktionEvent:FireServer("Taeglich")
	-- Kurz den Haken zeigen, dann geht das Fenster von selbst zu
	task.delay(1.5, function()
		taeglichFenster.Visible = false
	end)
end)

local function taeglichZeigen()
	local t = daten and daten.Taeglich
	if not t then
		return
	end
	taeglichKnopf.Visible = t.Verfuegbar and not zugeklappt
	for _, kind in tageReihe:GetChildren() do
		if kind:IsA("Frame") then
			kind:Destroy()
		end
	end
	if t.Verfuegbar then
		serieText.Text = if t.Serie > 1
			then "Du kommst den " .. t.Serie .. ". Tag in Folge. Weiter so!"
			else "Komm jeden Tag wieder: Die Belohnung wird immer größer!"
	else
		serieText.Text = "Serie: " .. t.Serie .. (if t.Serie == 1 then " Tag" else " Tage") .. ". Morgen gibt es die nächste Belohnung!"
	end
	taeglichAbholen.Visible = t.Verfuegbar

	for i, belohnung in t.Belohnungen do
		local heute = i == t.Tag
		local erledigt = i < t.Tag or (heute and not t.Verfuegbar)
		local karte = Instance.new("Frame")
		karte.Size = UDim2.fromOffset(80, 130)
		karte.LayoutOrder = i
		karte.BackgroundColor3 = if erledigt then Color3.fromRGB(50, 75, 40) elseif heute then Color3.fromRGB(90, 70, 25) else DUNKLER
		karte.Parent = tageReihe
		ecken(karte, 8)
		if heute then
			rand(karte, GOLD, 3)
		end

		local tag = text(karte, "Tag " .. i, 15, Enum.Font.GothamBold, if heute then GOLD else Color3.new(1, 1, 1))
		tag.Position = UDim2.fromOffset(0, 6)
		tag.Size = UDim2.new(1, 0, 0, 18)
		tag.TextXAlignment = Enum.TextXAlignment.Center

		local bild = text(karte, if erledigt then "✅" elseif i == #t.Belohnungen then "👑" else "🎁", 30, Enum.Font.GothamBold)
		bild.Position = UDim2.fromOffset(0, 26)
		bild.Size = UDim2.new(1, 0, 0, 36)
		bild.TextXAlignment = Enum.TextXAlignment.Center

		local inhalt = text(karte, (belohnung:gsub(", ", "\n")), 11, Enum.Font.GothamBold, Color3.fromRGB(230, 210, 150))
		inhalt.Position = UDim2.fromOffset(4, 66)
		inhalt.Size = UDim2.new(1, -8, 0, 60)
		inhalt.TextXAlignment = Enum.TextXAlignment.Center
		inhalt.TextYAlignment = Enum.TextYAlignment.Top
	end
end

taeglichKnopf.Activated:Connect(function()
	taeglichFenster.Visible = true
	taeglichZeigen()
end)

local taeglichGezeigt = false -- das Fenster geht pro Besuch nur einmal von selbst auf

----------------------------------------------------------------------
-- Daten vom Server
----------------------------------------------------------------------

datenEvent.OnClientEvent:Connect(function(neueDaten)
	daten = neueDaten
	tutorialZeigen()
	extraHinweis()
	schrittWechsel()
	auftraegeZeigen()
	taeglichZeigen()
	if daten.Taeglich and daten.Taeglich.Verfuegbar and not taeglichGezeigt then
		taeglichGezeigt = true
		taeglichFenster.Visible = true
	end
	if fenster.Visible then
		erfolgeZeigen()
	end
end)

aktionEvent:FireServer("Daten")
