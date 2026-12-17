-- Fahrzeuge (Client): Händler-Fenster, Rufen-Knopf und das Fahren selbst.
--
-- Was dieses Skript macht:
--   1. Vor dem Fahrzeughändler E drücken -> Fenster mit allen Fahrzeugen. Kaufen, Rufen, Wegschicken.
--   2. Unten rechts gibt es den Knopf "Fahrzeug rufen (V)", sobald du ein Fahrzeug hast.
--   3. Sitzt du in deinem Fahrzeug, steuerst du es: W = Gas, S = Bremse/Rückwärts, A/D = Lenken,
--      Leertaste = Aussteigen. Unten in der Mitte stehen dein Tempo und die Ladung.
--   4. Beim Beladen und Abladen fliegen die Steine im Bogen (die Animation macht dieses Skript,
--      der Server sagt nur, von wo nach wo).
--
-- Was gekauft wird und wo ein Fahrzeug erscheint, entscheidet der Server
-- (siehe src/server/Fahrzeuge.server.luau).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local TouchSteuerung = require(script.Parent.TouchSteuerung)
local Untergrund = require(ReplicatedStorage.Shared.Untergrund)
local Fahren = GameConfig.Fahren

local spieler = Players.LocalPlayer
local remotesOrdner = ReplicatedStorage:WaitForChild("Remotes")
local aktionEvent = remotesOrdner:WaitForChild(Fahren.RemoteAktion)
local datenEvent = remotesOrdner:WaitForChild(Fahren.RemoteDaten)
local flugEvent = remotesOrdner:WaitForChild(Fahren.RemoteFlug)
local vorlagen = ReplicatedStorage:WaitForChild("FahrzeugVorlagen")

-- Farben wie in den anderen Läden
local DUNKEL = Color3.fromRGB(40, 35, 30)
local MITTEL = Color3.fromRGB(60, 54, 47)
local HELL = Color3.fromRGB(235, 230, 220)
local GRAU = Color3.fromRGB(170, 160, 150)
local GRUEN = Color3.fromRGB(90, 160, 90)
local GOLD = Color3.fromRGB(230, 170, 40)
local AUS = Color3.fromRGB(90, 85, 80)
local ROT = Color3.fromRGB(180, 80, 70)

local daten = { Besitz = {}, Ausgewaehlt = nil, Unterwegs = nil }

local function goldWert()
	local leaderstats = spieler:FindFirstChild("leaderstats")
	local gold = leaderstats and leaderstats:FindFirstChild("Gold")
	return if gold then gold.Value else 0
end

local function zahlText(zahl)
	local text = tostring(math.floor(zahl))
	while true do
		local neu, anzahl = text:gsub("^(%d+)(%d%d%d)", "%1.%2")
		text = neu
		if anzahl == 0 then
			break
		end
	end
	return text
end

local function hatFahrzeug()
	return next(daten.Besitz) ~= nil
end

local eigenesNah -- weiter unten (Rufen-Knopf)

----------------------------------------------------------------------
-- Bau-Werkzeuge für die Oberfläche
----------------------------------------------------------------------

local function ecken(objekt, radius)
	local ecke = Instance.new("UICorner")
	ecke.CornerRadius = UDim.new(0, radius)
	ecke.Parent = objekt
end

local function label(eltern, textGroesse, fett)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = if fett then Enum.Font.GothamBold else Enum.Font.GothamMedium
	l.TextSize = textGroesse
	l.TextColor3 = HELL
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = ""
	l.Parent = eltern
	return l
end

local function knopf(eltern, textGroesse)
	local k = Instance.new("TextButton")
	k.Font = Enum.Font.GothamBold
	k.TextSize = textGroesse
	k.TextColor3 = Color3.new(1, 1, 1)
	k.BackgroundColor3 = GRUEN
	k.AutoButtonColor = true
	k.Parent = eltern
	ecken(k, 8)
	return k
end

local function knopfAktiv(k, aktiv, farbe)
	k.Active = aktiv
	k.AutoButtonColor = aktiv
	k.BackgroundColor3 = if aktiv then farbe else AUS
	k.TextColor3 = if aktiv then Color3.new(1, 1, 1) else Color3.fromRGB(200, 195, 190)
end

local gui = Instance.new("ScreenGui")
gui.Name = "Fahrzeuge"
gui.ResetOnSpawn = false
gui.Parent = spieler:WaitForChild("PlayerGui")

----------------------------------------------------------------------
-- Händler-Fenster
----------------------------------------------------------------------

local BREITE, HOEHE = 620, 500

local fenster = Instance.new("Frame")
fenster.Name = "Fenster"
fenster.AnchorPoint = Vector2.new(0.5, 0.5)
fenster.Position = UDim2.fromScale(0.5, 0.5)
fenster.Size = UDim2.fromOffset(BREITE, HOEHE)
fenster.BackgroundColor3 = DUNKEL
fenster.BackgroundTransparency = 0.05
fenster.Visible = false
fenster.Parent = gui
ecken(fenster, 12)

local skalierung = Instance.new("UIScale")
skalierung.Parent = fenster
local function anpassen()
	local bildschirm = workspace.CurrentCamera.ViewportSize
	skalierung.Scale = math.min(1, (bildschirm.X - 20) / BREITE, (bildschirm.Y - 60) / HOEHE)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(anpassen)
anpassen()

local titel = label(fenster, 24, true)
titel.Position = UDim2.fromOffset(16, 10)
titel.Size = UDim2.new(1, -70, 0, 32)
titel.Text = "Wagenhändler"

local schliessen = knopf(fenster, 18)
schliessen.AnchorPoint = Vector2.new(1, 0)
schliessen.Position = UDim2.new(1, -12, 0, 12)
schliessen.Size = UDim2.fromOffset(30, 30)
schliessen.BackgroundColor3 = Color3.fromRGB(80, 70, 60)
schliessen.Text = "X"
-- Modal = true: Solange das Fenster offen ist, ist die Maus frei
schliessen.Modal = true
schliessen.Activated:Connect(function()
	fenster.Visible = false
end)

local info = label(fenster, 15, false)
info.Position = UDim2.fromOffset(16, 44)
info.Size = UDim2.new(1, -32, 0, 36)
info.TextColor3 = GRAU
info.TextWrapped = true
info.TextYAlignment = Enum.TextYAlignment.Top
info.Text = "Einmal kaufen, für immer behalten. Mit V rufst du deinen Wagen. Hinten mit B beladen, an der Werkstatt mit B abladen. Unten: Wagen verbessern."

local liste = Instance.new("ScrollingFrame")
liste.Position = UDim2.fromOffset(12, 86)
liste.Size = UDim2.new(1, -24, 1, -98)
liste.BackgroundTransparency = 1
liste.BorderSizePixel = 0
liste.ScrollBarThickness = 6
liste.AutomaticCanvasSize = Enum.AutomaticSize.Y
liste.CanvasSize = UDim2.new()
liste.Parent = fenster

local layout = Instance.new("UIListLayout")
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 6)
layout.Parent = liste

-- Kleines 3D-Bild des Fahrzeugs (dreht sich langsam)
local bilder = {}
local function fahrzeugBild(eltern, fahrzeugId)
	local bild = Instance.new("ViewportFrame")
	bild.Size = UDim2.fromOffset(120, 84)
	bild.Position = UDim2.fromOffset(8, 8)
	bild.BackgroundColor3 = Color3.fromRGB(85, 105, 120)
	bild.Ambient = Color3.fromRGB(170, 170, 170)
	bild.LightColor = Color3.fromRGB(255, 255, 255)
	bild.LightDirection = Vector3.new(-1, -2, -1)
	bild.Parent = eltern
	ecken(bild, 8)

	local vorlage = vorlagen:FindFirstChild(fahrzeugId)
	if not vorlage then
		return
	end
	local welt = Instance.new("WorldModel")
	welt.Parent = bild
	local modell = vorlage:Clone()
	for _, teil in modell:GetDescendants() do
		if teil:IsA("BasePart") then
			teil.Anchored = true
		elseif teil:IsA("Constraint") or teil:IsA("ProximityPrompt") then
			teil:Destroy()
		end
	end
	modell:PivotTo(CFrame.new())
	modell.Parent = welt

	local _, groesse = modell:GetBoundingBox()
	local abstand = math.max(groesse.X, groesse.Z) * 1.25 + 4
	local kamera = Instance.new("Camera")
	kamera.FieldOfView = 40
	kamera.Parent = bild
	bild.CurrentCamera = kamera
	table.insert(bilder, { Kamera = kamera, Abstand = abstand, Hoehe = groesse.Y / 2 })
end

local karten = {}

for nummer, fahrzeug in GameConfig.Fahrzeuge do
	local karte = Instance.new("Frame")
	karte.Name = fahrzeug.Id
	karte.LayoutOrder = nummer
	karte.Size = UDim2.new(1, -8, 0, 100)
	karte.BackgroundColor3 = MITTEL
	karte.Parent = liste
	ecken(karte, 10)

	fahrzeugBild(karte, fahrzeug.Id)

	local name = label(karte, 19, true)
	name.Position = UDim2.fromOffset(140, 8)
	name.Size = UDim2.new(1, -290, 0, 22)
	name.Text = fahrzeug.Name

	local werte = label(karte, 14, true)
	werte.Position = UDim2.fromOffset(140, 32)
	werte.Size = UDim2.new(1, -290, 0, 18)
	werte.TextColor3 = Color3.fromRGB(150, 200, 255)
	local ladeText = if fahrzeug.Ladeplatz > 0 then "Ladefläche: " .. fahrzeug.Ladeplatz .. " Steine" else "keine Ladefläche"
	werte.Text = "Tempo " .. fahrzeug.Tempo .. "  ·  " .. ladeText

	local beschreibung = label(karte, 13, false)
	beschreibung.Position = UDim2.fromOffset(140, 54)
	beschreibung.Size = UDim2.new(1, -290, 0, 40)
	beschreibung.TextColor3 = GRAU
	beschreibung.TextWrapped = true
	beschreibung.TextYAlignment = Enum.TextYAlignment.Top
	beschreibung.Text = fahrzeug.Text or ""

	local hauptKnopf = knopf(karte, 15)
	hauptKnopf.AnchorPoint = Vector2.new(1, 0)
	hauptKnopf.Position = UDim2.new(1, -10, 0, 12)
	hauptKnopf.Size = UDim2.fromOffset(135, 36)

	local zweiterKnopf = knopf(karte, 14)
	zweiterKnopf.AnchorPoint = Vector2.new(1, 0)
	zweiterKnopf.Position = UDim2.new(1, -10, 0, 54)
	zweiterKnopf.Size = UDim2.fromOffset(135, 32)
	zweiterKnopf.Text = "Wegschicken"
	zweiterKnopf.BackgroundColor3 = ROT

	hauptKnopf.Activated:Connect(function()
		if not hauptKnopf.Active then
			return
		end
		if daten.Besitz[fahrzeug.Id] then
			aktionEvent:FireServer("Rufen", fahrzeug.Id)
			fenster.Visible = false -- Fenster zu, damit man gleich einsteigen kann
		else
			aktionEvent:FireServer("Kaufen", fahrzeug.Id)
		end
	end)
	zweiterKnopf.Activated:Connect(function()
		aktionEvent:FireServer("Wegschicken")
	end)

	karten[fahrzeug.Id] = { Haupt = hauptKnopf, Zweiter = zweiterKnopf, Info = fahrzeug }
end

----------------------------------------------------------------------
-- Wagen verbessern (Upgrades gibt es NUR hier beim Wagenhändler)
----------------------------------------------------------------------

local kopf = label(liste, 20, true)
kopf.LayoutOrder = 100
kopf.Size = UDim2.new(1, -8, 0, 34)
kopf.Text = "Wagen verbessern (gilt für alle deine Wagen)"
kopf.TextColor3 = GOLD

local upgradeKarten = {}
for nummer, upgrade in GameConfig.Upgrades do
	if upgrade.Station ~= "Wagenhaendler" then
		continue
	end
	local karte = Instance.new("Frame")
	karte.Name = "Upgrade_" .. upgrade.Id
	karte.LayoutOrder = 100 + nummer
	karte.Size = UDim2.new(1, -8, 0, 64)
	karte.BackgroundColor3 = MITTEL
	karte.Parent = liste
	ecken(karte, 10)

	local name = label(karte, 18, true)
	name.Position = UDim2.fromOffset(14, 6)
	name.Size = UDim2.new(1, -180, 0, 24)
	name.Text = upgrade.Name

	local text = label(karte, 13, false)
	text.Position = UDim2.fromOffset(14, 32)
	text.Size = UDim2.new(1, -180, 0, 26)
	text.TextColor3 = GRAU
	text.TextWrapped = true
	text.TextYAlignment = Enum.TextYAlignment.Top

	local kaufen = knopf(karte, 15)
	kaufen.AnchorPoint = Vector2.new(1, 0.5)
	kaufen.Position = UDim2.new(1, -10, 0.5, 0)
	kaufen.Size = UDim2.fromOffset(150, 40)
	kaufen.Activated:Connect(function()
		if kaufen.Active then
			aktionEvent:FireServer("Upgrade", upgrade.Id)
		end
	end)
	upgradeKarten[upgrade.Id] = { Info = upgrade, Text = text, Knopf = kaufen }
end

local function upgradesAktualisieren(gold)
	local stand = {}
	for _, u in daten.Upgrades or {} do
		stand[u.Id] = u
	end
	for id, karte in upgradeKarten do
		local upgrade = karte.Info
		local u = stand[id] or { Stufe = 0, Preis = GameConfig.upgradePreis(upgrade, 0) }
		karte.Text.Text = (upgrade.Text or "") .. "   ·   Stufe " .. u.Stufe .. "/" .. upgrade.MaxStufe
		if u.Stufe >= upgrade.MaxStufe then
			karte.Knopf.Text = "Ganz ausgebaut"
			knopfAktiv(karte.Knopf, false, GOLD)
		elseif u.Gesperrt then
			karte.Knopf.Text = "Ab Level " .. upgrade.AbLevel
			knopfAktiv(karte.Knopf, false, GOLD)
		else
			karte.Knopf.Text = zahlText(u.Preis) .. " Gold"
			knopfAktiv(karte.Knopf, gold >= u.Preis, GOLD)
		end
	end
end

local function fensterAktualisieren()
	local gold = goldWert()
	upgradesAktualisieren(gold)
	for id, karte in karten do
		local fahrzeug = karte.Info
		if daten.Besitz[id] then
			karte.Haupt.Text = if daten.Unterwegs == id then "Herholen" else "Rufen"
			knopfAktiv(karte.Haupt, true, GRUEN)
			karte.Zweiter.Visible = daten.Unterwegs == id
		elseif (fahrzeug.AbLevel or 1) > (spieler:GetAttribute("Level") or 1) then
			karte.Haupt.Text = "Ab Level " .. fahrzeug.AbLevel
			knopfAktiv(karte.Haupt, false, GOLD)
			karte.Zweiter.Visible = false
		else
			karte.Haupt.Text = zahlText(fahrzeug.Preis) .. " Gold"
			knopfAktiv(karte.Haupt, gold >= fahrzeug.Preis, GOLD)
			karte.Zweiter.Visible = false
		end
	end
end

----------------------------------------------------------------------
-- Rufen-Knopf unten rechts und Tempo-Anzeige
----------------------------------------------------------------------

local rufenKnopf = knopf(gui, 16)
rufenKnopf.Name = "Rufen"
rufenKnopf.AnchorPoint = Vector2.new(1, 1)
rufenKnopf.Position = UDim2.new(1, -16, 1, -16)
rufenKnopf.Size = UDim2.fromOffset(190, 40)
rufenKnopf.BackgroundColor3 = Color3.fromRGB(70, 110, 180)
rufenKnopf.Text = "Wagen rufen (" .. Fahren.RufenTaste.Name .. ")"
rufenKnopf.Visible = false

local touchRufen -- runder Knopf auf dem Handy (unten angelegt)

-- Steht dein Fahrzeug gerade nah bei dir, und du sitzt nicht drin?
eigenesNah = function()
	if not daten.Unterwegs then
		return false
	end
	local figur = spieler.Character
	local wurzel = figur and figur:FindFirstChild("HumanoidRootPart")
	local humanoid = figur and figur:FindFirstChildOfClass("Humanoid")
	local ordner = workspace:FindFirstChild("Fahrzeuge")
	local modell = ordner and ordner:FindFirstChild(daten.Unterwegs .. "_" .. spieler.Name)
	if not wurzel or not modell or not modell.PrimaryPart or (humanoid and humanoid.SeatPart) then
		return false
	end
	return (modell.PrimaryPart.Position - wurzel.Position).Magnitude < 40
end

local function rufenKnopfAktualisieren()
	-- Auf dem Handy sitzt unten rechts der Springen-Knopf: dort gibt es stattdessen den runden Knopf "Auto"
	rufenKnopf.Visible = hatFahrzeug() and not TouchSteuerung.istTouch()
	if touchRufen then
		touchRufen:sichtbar(hatFahrzeug())
	end
	local id = daten.Ausgewaehlt
	local fahrzeug = id and GameConfig.fahrzeug(id)
	local name = if fahrzeug then fahrzeug.Name else "Wagen"
	rufenKnopf.Text = if eigenesNah() then name .. " wegpacken (" .. Fahren.RufenTaste.Name .. ")"
		else name .. " rufen (" .. Fahren.RufenTaste.Name .. ")"
end

local function rufen()
	-- Steht das eigene Fahrzeug schon neben dir (und du sitzt nicht drin)? Dann wird es weggepackt.
	if eigenesNah() then
		aktionEvent:FireServer("Wegschicken")
	elseif hatFahrzeug() then
		aktionEvent:FireServer("Rufen", daten.Ausgewaehlt)
	else
		aktionEvent:FireServer("Rufen") -- der Server sagt dann, wo es Fahrzeuge gibt
	end
end
rufenKnopf.Activated:Connect(rufen)

-- Taste V am PC, runder Knopf "Auto" auf Handy und Tablet
touchRufen = TouchSteuerung.knopf("FahrzeugRufen", {
	Text = "Wagen",
	Taste = Fahren.RufenTaste,
	Farbe = Color3.fromRGB(70, 110, 180),
	Reihenfolge = 30,
	Druecken = rufen,
	Sichtbar = false,
})
TouchSteuerung.Geaendert:Connect(rufenKnopfAktualisieren)
task.spawn(function()
	while true do
		task.wait(0.5)
		rufenKnopfAktualisieren() -- "rufen" oder "wegpacken", je nachdem, wie nah das Fahrzeug ist
	end
end)

local tacho = label(gui, 18, true)
tacho.AnchorPoint = Vector2.new(0.5, 1)
tacho.Position = UDim2.new(0.5, 0, 1, -20)
tacho.Size = UDim2.fromOffset(520, 40)
tacho.TextXAlignment = Enum.TextXAlignment.Center
tacho.TextStrokeTransparency = 0.4
tacho.BackgroundColor3 = DUNKEL
tacho.BackgroundTransparency = 0.3
tacho.Visible = false
ecken(tacho, 10)
TouchSteuerung.hudAnpassen(tacho)

----------------------------------------------------------------------
-- Daten vom Server, Öffnen und Schließen
----------------------------------------------------------------------

local function allesAktualisieren()
	fensterAktualisieren()
	rufenKnopfAktualisieren()
end

local tuer = nil -- Tür des Händlers, wenn das Fenster offen ist

local function haendlerTuer()
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	local beste, bester = nil, math.huge
	for _, eingang in CollectionService:GetTagged(GameConfig.Tags.Laden) do
		if eingang:GetAttribute("LadenId") == "Fahrzeuge" then
			local abstand = if wurzel then (eingang.Position - wurzel.Position).Magnitude else 0
			if abstand < bester then
				beste, bester = eingang, abstand
			end
		end
	end
	return beste
end

datenEvent.OnClientEvent:Connect(function(neu)
	daten = neu
	daten.Besitz = daten.Besitz or {}
	if neu.Oeffnen then
		fenster.Visible = true
		tuer = haendlerTuer()
		UserInputService.MouseIconEnabled = true
	end
	allesAktualisieren()
end)
aktionEvent:FireServer("Daten")

task.spawn(function()
	local gold = spieler:WaitForChild("leaderstats"):WaitForChild("Gold")
	gold.Changed:Connect(fensterAktualisieren)
end)

local drehung = 0
RunService.RenderStepped:Connect(function(dt)
	if not fenster.Visible then
		return
	end
	-- Fenster offen: Maus freigeben, damit man die Knöpfe anklicken kann
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	-- Die Fahrzeuge im Fenster drehen sich langsam
	drehung += dt * 0.6
	for _, b in bilder do
		local position = Vector3.new(math.sin(drehung) * b.Abstand, b.Abstand * 0.45, math.cos(drehung) * b.Abstand)
		b.Kamera.CFrame = CFrame.lookAt(position, Vector3.new(0, b.Hoehe, 0))
	end
	-- Wer vom Händler weggeht, dem geht das Fenster von selbst zu
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if tuer and wurzel and (tuer.Position - wurzel.Position).Magnitude > 34 then
		fenster.Visible = false
	end
end)

----------------------------------------------------------------------
-- Fahren
----------------------------------------------------------------------
-- Sitzt man in seinem eigenen Fahrzeug, rechnet dieser Computer die Physik (der Server hat sie uns gegeben).
-- Jedes Bild stellen wir "Vorwaerts" (Tempo) und "Lenkung" (Drehen) neu ein.
-- W/S und A/D liest der Fahrersitz selbst aus (ThrottleFloat/SteerFloat), das klappt auch mit Controller und Handy
-- (auf dem Handy: mit dem Steuerkreuz links fahren und lenken, Springen-Knopf = aussteigen).

local fahrtVerbindung = nil

local function fahrtBeenden()
	if fahrtVerbindung then
		fahrtVerbindung:Disconnect()
		fahrtVerbindung = nil
	end
	tacho.Visible = false
end

local function fahrtStarten(sitz)
	fahrtBeenden()
	local modell = sitz.Parent
	local fahrgestell = modell and modell.PrimaryPart
	local vorwaerts = fahrgestell and fahrgestell:FindFirstChild("Vorwaerts")
	local lenkung = fahrgestell and fahrgestell:FindFirstChild("Lenkung")
	local fahrzeug = GameConfig.fahrzeug(modell:GetAttribute("FahrzeugId") or "")
	if not vorwaerts or not lenkung or not fahrzeug then
		return
	end
	tacho.Visible = true
	-- Kamera hinter den Wagen drehen, damit man nach vorne schaut (nicht irgendwohin)
	task.delay(Fahren.EinsteigenPause or 0.2, function()
		local kamera = workspace.CurrentCamera
		if not kamera or not sitz.Parent or not fahrgestell.Parent or kamera.CameraType ~= Enum.CameraType.Custom then
			return
		end
		local blick = fahrgestell.CFrame.LookVector * Vector3.new(1, 0, 1)
		if blick.Magnitude < 0.1 then
			return
		end
		blick = blick.Unit
		local fokus = sitz.Position + Vector3.new(0, 2, 0)
		local abstand = math.clamp((kamera.CFrame.Position - fokus).Magnitude, 14, 40)
		kamera.CFrame = CFrame.lookAt(fokus - blick * abstand + Vector3.new(0, abstand * 0.35, 0), fokus)
	end)
	local tempo = 0 -- Soll-Tempo in Studs pro Sekunde (minus = rückwärts)
	-- Straße oder Gelände? (wird alle 0.1 Sekunden neu geprüft, siehe Untergrund.luau)
	local boden, bodenFaktor, bodenSeit = "Fest", 1, 0

	-- Stufenhilfe: Kommt vorne (oder beim Rückwärtsfahren hinten) eine Kante, die höher ist als der
	-- Boden unter den Rädern, wird das Fahrzeug darüber gehoben. So bleibt man an Bordsteinen,
	-- Brückenrampen und kleinen Absätzen nicht hängen.
	local _, groesse = modell:GetBoundingBox()
	local halbeLaenge = groesse.Z / 2
	local strahl = RaycastParams.new()
	strahl.FilterType = Enum.RaycastFilterType.Exclude
	-- Nur was den Wagen wirklich aufhält: keine Büsche, Blumen, Randsteine oder andere Deko,
	-- durch die man hindurchfährt (sonst wird der Wagen auf einen Busch gehoben und bleibt hängen)
	strahl.RespectCanCollide = true
	strahl.CollisionGroup = GameConfig.Kollision.Fahrzeuge
	-- Höchster Boden unter dem Wagen selbst (Mitte und beide Seiten): steckt er im Pflaster?
	local function bodenDarunter()
		strahl.FilterDescendantsInstances = { modell, spieler.Character }
		local hoechste = nil
		for _, x in { -1, 0, 1 } do
			local punkt = fahrgestell.CFrame * Vector3.new(x * groesse.X * 0.35, Fahren.StufeMax + 1, 0)
			local treffer = workspace:Raycast(punkt, Vector3.new(0, -(Fahren.StufeMax + 4), 0), strahl)
			if treffer and (not hoechste or treffer.Position.Y > hoechste) then
				hoechste = treffer.Position.Y
			end
		end
		return hoechste
	end
	local function kanteVorne(richtung)
		strahl.FilterDescendantsInstances = { modell, spieler.Character }
		local hoechste = nil
		for _, x in { -1, 0, 1 } do
			for _, abstand in { 0.5, 2 } do
				local punkt = fahrgestell.CFrame * Vector3.new(x * groesse.X * 0.35, Fahren.StufeMax + 1, richtung * -(halbeLaenge + abstand))
				local treffer = workspace:Raycast(punkt, Vector3.new(0, -(Fahren.StufeMax + 4), 0), strahl)
				if treffer and (not hoechste or treffer.Position.Y > hoechste) then
					hoechste = treffer.Position.Y
				end
			end
		end
		return hoechste
	end

	fahrtVerbindung = RunService.Heartbeat:Connect(function(dt)
		if not sitz.Parent or not fahrgestell.Parent then
			fahrtBeenden()
			return
		end
		-- Kraft passend zum Gewicht (mit Fahrer)
		local masse = fahrgestell.AssemblyMass
		vorwaerts.MaxAxesForce = Vector3.new(masse * 80, 0, masse * 80)

		local gas = sitz.ThrottleFloat -- 1 = W, -1 = S
		local lenken = sitz.SteerFloat -- 1 = D, -1 = A
		bodenSeit += dt
		if bodenSeit >= 0.1 then
			bodenSeit = 0
			boden, bodenFaktor = Untergrund.pruefen(fahrgestell, { modell, spieler.Character })
		end
		local hoechst = math.floor(fahrzeug.Tempo * (spieler:GetAttribute("FahrTempoFaktor") or 1) * bodenFaktor + 0.5)
		-- Upgrade "Eisenbeschlagene Räder": schneller anfahren und bremsen, etwas enger lenken
		local anzug = spieler:GetAttribute("FahrAnzugFaktor") or 1

		-- Echtes Tempo nach vorne (falls man gegen eine Wand fährt, soll das Soll-Tempo nicht weiter steigen)
		local echt = fahrgestell.AssemblyLinearVelocity:Dot(fahrgestell.CFrame.LookVector)
		tempo = math.clamp(tempo, echt - 15, echt + 15)

		local ziel = 0
		if gas > 0 then
			ziel = hoechst * gas
		elseif gas < 0 then
			ziel = -hoechst * Fahren.Rueckwaerts * -gas
		end
		local rate
		if ziel ~= 0 and math.sign(ziel) ~= math.sign(tempo) and math.abs(tempo) > 1 then
			rate = Fahren.Bremsen -- Gegenrichtung gedrückt: bremsen
		elseif ziel == 0 then
			rate = Fahren.Beschleunigung * 0.8 -- Gas los: ausrollen
		else
			rate = Fahren.Beschleunigung * (0.6 + hoechst / 100) -- schnelle Autos ziehen auch stärker an
		end
		rate *= anzug
		if tempo < ziel then
			tempo = math.min(ziel, tempo + rate * dt)
		else
			tempo = math.max(ziel, tempo - rate * dt)
		end
		vorwaerts.VectorVelocity = Vector3.new(0, 0, -tempo) -- vorne ist -Z

		-- Stufenhilfe (siehe oben). Auch im Stand: Steckt der Wagen im Boden (z. B. nach dem
		-- Einsteigen), wird er wieder hochgehoben.
		local unterkante = fahrgestell.Position.Y - 1 -- Unterkante der Räder
		local kante = if math.abs(tempo) > 1 then kanteVorne(if tempo > 0 then 1 else -1) else nil
		local darunter = bodenDarunter()
		if darunter and darunter - unterkante > 0.15 and (not kante or darunter > kante) then
			kante = darunter
		end
		local stufe = kante and kante - unterkante
		if stufe and stufe > 0.15 and stufe <= Fahren.StufeMax then
			local v = fahrgestell.AssemblyLinearVelocity
			local hoch = stufe * 10 + 6
			if v.Y < hoch then
				fahrgestell.AssemblyLinearVelocity = Vector3.new(v.X, hoch, v.Z)
			end
		end

		-- Lenken: im Stand dreht man sich nicht, rückwärts ist die Lenkung umgekehrt (wie bei echten Autos)
		local lenkFaktor = math.clamp(math.abs(tempo) / 10, 0, 1)
		local richtung = if tempo < 0 then -1 else 1
		-- Aufrichten: Ist der Wagen schief, dreht "Lenkung" ihn zurück, bis er wieder gerade steht
		-- (sonst würde er die Schräglage für immer festhalten)
		local zurueck = fahrgestell.CFrame.UpVector:Cross(Vector3.yAxis) * (Fahren.Aufrichten or 0)
		lenkung.AngularVelocity = Vector3.new(zurueck.X, -lenken * Fahren.Lenken * (1 + (anzug - 1) * 0.4) * lenkFaktor * richtung, zurueck.Z)

		local ladung = daten.Ladung and daten.Ladung[fahrzeug.Id] or 0
		local platz = math.floor(fahrzeug.Ladeplatz * (spieler:GetAttribute("LadeplatzFaktor") or 1))
		local ladeText = if fahrzeug.Ladeplatz > 0 then "   Ladung " .. ladung .. "/" .. platz else ""
		local aussteigen = if TouchSteuerung.istTouch() then "(Springen = Aussteigen)" else "(Leertaste = Aussteigen)"
		local bodenText = Untergrund.text(boden, bodenFaktor)
		bodenText = if bodenText ~= "" then " (" .. bodenText .. ")" else ""
		tacho.Text = "Tempo " .. math.floor(math.abs(echt) + 0.5) .. " / " .. hoechst .. bodenText .. ladeText .. "   " .. aussteigen
	end)
end

local function figurVorbereiten(figur)
	local humanoid = figur:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	humanoid.Seated:Connect(function(sitzt, sitz)
		if sitzt and sitz and sitz:IsA("VehicleSeat") and sitz:GetAttribute("Besitzer") == spieler.UserId then
			fahrtStarten(sitz)
		else
			fahrtBeenden()
		end
	end)
end

spieler.CharacterAdded:Connect(figurVorbereiten)
if spieler.Character then
	task.spawn(figurVorbereiten, spieler.Character)
end

----------------------------------------------------------------------
-- Fliegende Steine beim Beladen und Abladen
----------------------------------------------------------------------
-- start = Vector3, zielTeil = Teil, an dem das Ziel hängt (Ladefläche oder Spieler),
-- zielVersatz = CFrame relativ zu diesem Teil. So trifft der Stein auch, wenn sich das Ziel bewegt.

local flugOrdner = Instance.new("Folder")
flugOrdner.Name = "FliegendeSteine"
flugOrdner.Parent = workspace

flugEvent.OnClientEvent:Connect(function(start, zielTeil, zielVersatz, farbe, dauer)
	if typeof(start) ~= "Vector3" or typeof(zielTeil) ~= "Instance" then
		return
	end
	local stein = Instance.new("Part")
	stein.Size = Vector3.new(0.9, 0.7, 1)
	stein.Color = farbe
	stein.Material = Enum.Material.Slate
	stein.Anchored = true
	stein.CanCollide = false
	stein.CanQuery = false
	stein.CanTouch = false
	stein.CFrame = CFrame.new(start)
	stein.Parent = flugOrdner

	local zeit = 0
	local verbindung
	verbindung = RunService.RenderStepped:Connect(function(dt)
		zeit += dt
		local anteil = math.min(1, zeit / dauer)
		local ziel = if zielTeil.Parent then (zielTeil.CFrame * zielVersatz).Position else start
		-- Bogen: in der Mitte 4 Studs höher als die gerade Linie
		local position = start:Lerp(ziel, anteil) + Vector3.new(0, math.sin(anteil * math.pi) * 4, 0)
		stein.CFrame = CFrame.new(position) * CFrame.Angles(anteil * 6, anteil * 4, 0)
		if anteil >= 1 then
			verbindung:Disconnect()
			stein:Destroy()
		end
	end)
end)
