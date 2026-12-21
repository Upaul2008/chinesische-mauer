-- Abbau (Client): Klick in die Grube und Anzeige des Inventars.
--
-- Was dieses Skript macht:
--   1. Zeigst du mit der Maus auf Stein in der Grube, siehst du eine leuchtende Kugel:
--      So groß wird die Kuhle. Beim Klicken fliegen Splitter, und der Server bekommt
--      Bescheid ("SteinAbbauen") und gräbt die Kuhle.
--   2. Oben rechts steht, wie viele Steine du trägst, z. B. "Steine: 7 / 10",
--      darunter jede Steinart einzeln, deine Funde und deine fertigen Ziegel.
--   3. Kurze Hinweise vom Server (z. B. "Inventar voll!") erscheinen darunter.
--
-- Auf Handy und Tablet (siehe src/client/TouchSteuerung.luau):
--   - Tippen auf Stein in der Grube = ein Schlag an dieser Stelle.
--   - In der Mitte des Bildschirms ist ein Fadenkreuz. Der Knopf "Graben" schlägt dorthin;
--     Bohrer und Grabmaschine graben weiter, solange man den Knopf hält.
--   - Der Knopf "TNT" wirft Dynamit auf das Fadenkreuz.
--
-- Ob der Schlag wirklich zählt, entscheidet der Server (siehe src/server/Abbau.server.luau).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local TouchSteuerung = require(script.Parent.TouchSteuerung)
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
kasten.Size = UDim2.fromOffset(220, 0)
kasten.AutomaticSize = Enum.AutomaticSize.Y -- wächst mit, wenn mehr Zeilen dazukommen
kasten.BackgroundColor3 = Color3.fromRGB(40, 35, 30)
kasten.BackgroundTransparency = 0.2
kasten.Parent = anzeige
TouchSteuerung.hudAnpassen(kasten) -- auf kleinen Handys etwas kleiner

local ecken = Instance.new("UICorner")
ecken.CornerRadius = UDim.new(0, 10)
ecken.Parent = kasten

local abstand = Instance.new("UIPadding")
abstand.PaddingTop = UDim.new(0, 8)
abstand.PaddingBottom = UDim.new(0, 8)
abstand.PaddingLeft = UDim.new(0, 12)
abstand.PaddingRight = UDim.new(0, 12)
abstand.Parent = kasten

local liste = Instance.new("UIListLayout")
liste.SortOrder = Enum.SortOrder.LayoutOrder
liste.Padding = UDim.new(0, 2)
liste.Parent = kasten

local function neueZeile(reihenfolge, groesse)
	local zeile = Instance.new("TextLabel")
	zeile.BackgroundTransparency = 1
	zeile.Size = UDim2.new(1, 0, 0, groesse + 6)
	zeile.Font = if groesse >= 22 then Enum.Font.GothamBold else Enum.Font.GothamMedium
	zeile.TextSize = groesse
	zeile.TextXAlignment = Enum.TextXAlignment.Left
	zeile.TextColor3 = Color3.fromRGB(235, 230, 220)
	zeile.LayoutOrder = reihenfolge
	zeile.Parent = kasten
	return zeile
end

local summenZeile = neueZeile(0, 22)
local artZeilen = {} -- eine Zeile pro Steinart
for nummer, art in GameConfig.Steinarten do
	local zeile = neueZeile(nummer, 17)
	zeile.TextColor3 = art.Farbe:Lerp(Color3.new(1, 1, 1), 0.3)
	artZeilen[art.Id] = zeile
end
local fundZeile = neueZeile(100, 17)
fundZeile.TextColor3 = Color3.fromRGB(255, 215, 110)

-- Fertige Ziegel aus der Werkbank: eine Summe und darunter jede Steinart
local ziegelSummenZeile = neueZeile(200, 20)
ziegelSummenZeile.TextColor3 = Color3.fromRGB(230, 150, 110)
local ziegelZeilen = {}
for nummer, art in GameConfig.Steinarten do
	local zeile = neueZeile(200 + nummer, 17)
	zeile.TextColor3 = art.Farbe:Lerp(Color3.new(1, 1, 1), 0.3)
	ziegelZeilen[art.Id] = zeile
end

local meldungText = Instance.new("TextLabel")
meldungText.Name = "Meldung"
meldungText.AnchorPoint = Vector2.new(1, 0)
meldungText.Position = UDim2.new(1, -16, 0, 160) -- wird unten an die Höhe des Kastens angepasst
meldungText.Size = UDim2.fromOffset(420, 30)
meldungText.BackgroundTransparency = 1
meldungText.Font = Enum.Font.GothamMedium
meldungText.TextSize = 18
meldungText.TextXAlignment = Enum.TextXAlignment.Right
meldungText.TextColor3 = Color3.fromRGB(255, 210, 120)
meldungText.TextStrokeTransparency = 0.5
meldungText.Text = ""
meldungText.Parent = anzeige

-- Die Hinweise stehen immer direkt unter dem Kasten, egal wie viele Zeilen er hat
local function meldungVerschieben()
	meldungText.Position = UDim2.new(1, -16, 0, 16 + kasten.AbsoluteSize.Y + 6)
end
kasten:GetPropertyChangedSignal("AbsoluteSize"):Connect(meldungVerschieben)
meldungVerschieben()

-- Zahlen oben rechts aktuell halten: Wir beobachten die Zahlen im Inventar.
local inventar = spieler:WaitForChild("Inventar")
local fundeOrdner = inventar:WaitForChild("Funde")
local ziegelOrdner = inventar:WaitForChild("Ziegel")

local function anzeigeAktualisieren()
	local tragkraft = spieler:GetAttribute("Tragkraft") or Abbau.Tragkraft
	local summe = 0
	for _, art in GameConfig.Steinarten do
		local anzahl = inventar:FindFirstChild(art.Id)
		local wert = if anzahl then anzahl.Value else 0
		summe += wert
		-- Seltene Steine erst anzeigen, wenn man welche hat
		local mehr = if (art.ZiegelProStein or 1) > 1 then "  (x" .. art.ZiegelProStein .. " Ziegel)" else ""
		artZeilen[art.Id].Text = art.Name .. ": " .. wert .. mehr
		artZeilen[art.Id].Visible = wert > 0 or art.Id == "Rohstein"
	end
	local tragkraftText = if tragkraft >= 999999 then "∞" else tostring(tragkraft)
	summenZeile.Text = "Steine: " .. summe .. " / " .. tragkraftText
	-- Wenn das Inventar voll ist, wird die Zahl rot
	summenZeile.TextColor3 = if summe >= tragkraft then Color3.fromRGB(255, 120, 100) else Color3.fromRGB(235, 230, 220)

	local funde = 0
	for _, anzahl in fundeOrdner:GetChildren() do
		if anzahl:IsA("IntValue") then
			funde += anzahl.Value
		end
	end
	fundZeile.Text = "Funde: " .. funde
	fundZeile.Visible = funde > 0

	-- Pro Steinart: alle Ziegel zusammen, dahinter die veredelten, z. B. "Granit-Ziegel: 8 (3 poliert)"
	local ziegelSumme = 0
	for _, art in GameConfig.Steinarten do
		local function zahl(name)
			local anzahl = ziegelOrdner:FindFirstChild(name)
			return if anzahl then anzahl.Value else 0
		end
		local wert = zahl(art.Id)
		local extras = {}
		for _, veredelung in GameConfig.Verarbeitung.Veredelungen do
			local veredelt = zahl(GameConfig.ziegelName(art.Id, veredelung.Id))
			if veredelt > 0 then
				wert += veredelt
				table.insert(extras, veredelt .. " " .. string.lower(veredelung.Id))
			end
		end
		ziegelSumme += wert
		local zusatz = if #extras > 0 then " (" .. table.concat(extras, ", ") .. ")" else ""
		ziegelZeilen[art.Id].Text = art.Name .. "-Ziegel: " .. wert .. zusatz
		ziegelZeilen[art.Id].Visible = wert > 0
	end
	ziegelSummenZeile.Text = "Ziegel: " .. ziegelSumme
	ziegelSummenZeile.Visible = ziegelSumme > 0
end

for _, art in GameConfig.Steinarten do
	inventar:WaitForChild(art.Id).Changed:Connect(anzeigeAktualisieren)
	ziegelOrdner:WaitForChild(art.Id).Changed:Connect(anzeigeAktualisieren)
end
-- Veredelte Ziegel (z. B. "Granit_Poliert") kommen erst beim ersten Mal in den Ordner
ziegelOrdner.ChildAdded:Connect(function(anzahl)
	if anzahl:IsA("IntValue") then
		anzahl.Changed:Connect(anzeigeAktualisieren)
	end
	anzeigeAktualisieren()
end)
for _, anzahl in ziegelOrdner:GetChildren() do
	if anzahl:IsA("IntValue") and not GameConfig.steinart(anzahl.Name) then
		anzahl.Changed:Connect(anzeigeAktualisieren)
	end
end
-- Funde: neue Sorten kommen erst beim ersten Fund dazu, darum auch darauf achten
fundeOrdner.ChildAdded:Connect(function(anzahl)
	anzahl.Changed:Connect(anzeigeAktualisieren)
	anzeigeAktualisieren()
end)
for _, anzahl in fundeOrdner:GetChildren() do
	anzahl.Changed:Connect(anzeigeAktualisieren)
end
spieler:GetAttributeChangedSignal("Tragkraft"):Connect(anzeigeAktualisieren)
anzeigeAktualisieren()

-- Hinweise vom Server ein paar Sekunden lang zeigen
local meldungNummer = 0
local function zeigeMeldung(text)
	meldungNummer += 1
	local dieseMeldung = meldungNummer
	meldungText.Text = text
	task.delay(3, function()
		-- Nur löschen, wenn inzwischen keine neuere Meldung gekommen ist
		if meldungNummer == dieseMeldung then
			meldungText.Text = ""
		end
	end)
end
abbauMeldungEvent.OnClientEvent:Connect(zeigeMeldung)

----------------------------------------------------------------------
-- Klicken, Vorschau-Kugel und Splitter
----------------------------------------------------------------------

local maus = spieler:GetMouse()
local terrain = workspace.Terrain
local letzterKlick = 0

-- Liegt der Punkt in einer Grube, die man schon freigeschaltet hat? (gleiche Rechnung wie in
-- src/server/Grube.luau). Gibt als Zweites den gesperrten Steinbruch zurück, falls er zu ist.
local function inDerGrube(punkt)
	local bruch, parzelle = GameConfig.steinbruchBei(punkt)
	if not bruch or parzelle ~= GameConfig.parzelleVon(spieler) then
		return false, nil -- keine Grube, oder die Grube eines anderen Spielers
	end
	if not GameConfig.steinbruchFrei(spieler, bruch) then
		return false, bruch
	end
	return true, nil
end

-- Hinweis beim Klick in eine gesperrte Grube (höchstens alle 3 Sekunden)
local letzterSperrHinweis = 0
local function sperrHinweis(punkt)
	local _, gesperrt = inDerGrube(punkt)
	if gesperrt and os.clock() - letzterSperrHinweis > 3 then
		letzterSperrHinweis = os.clock()
		zeigeMeldung(gesperrt.Name .. " ist noch gesperrt. Freischalten am Zaun: " .. gesperrt.Preis .. " Gold.")
	end
end

local function aktuellerRadius()
	-- Den Radius rechnet der Server aus dem Werkzeug aus (siehe src/server/Fortschritt.luau)
	return spieler:GetAttribute("Radius") or Abbau.Radius
end

-- Halb durchsichtige Kugel: zeigt, wo und wie groß die Kuhle wird
local vorschau = Instance.new("Part")
vorschau.Name = "AbbauVorschau"
vorschau.Shape = Enum.PartType.Ball
vorschau.Anchored = true
vorschau.CanCollide = false
vorschau.CanQuery = false
vorschau.CanTouch = false
vorschau.CastShadow = false
vorschau.Material = Enum.Material.ForceField
vorschau.Color = Color3.fromRGB(255, 220, 120)
vorschau.Transparency = 1
vorschau.Parent = workspace
local kugelPulsiert = false -- true für einen kurzen Moment nach jedem Schlag
maus.TargetFilter = vorschau -- die Maus soll durch die Kugel hindurch auf den Stein zeigen

-- Am PC zielt die Maus. Auf dem Handy zielt das Fadenkreuz in der Bildschirmmitte,
-- oder für einen Moment die Stelle, auf die man getippt hat.
local tippPunkt = nil -- Bildschirmpunkt eines Fingertipps (nur während dieses Schlags)

local function fadenkreuzPunkt()
	local groesse = workspace.CurrentCamera.ViewportSize
	return Vector2.new(groesse.X / 2, groesse.Y / 2)
end

-- Liefert: getroffenes Teil, Treffer-Position, Strahl-Richtung, Strahl-Start
local function zielen()
	-- Am PC zielt die Maus. Wir schießen trotzdem selbst einen Strahl, damit die eigene Figur
	-- (und die Grabmaschine drumherum) nicht im Weg ist, z. B. wenn die Grubenkamera von oben schaut.
	-- Fingertipps zählen ab unter der Roblox-Leiste oben (ScreenPointToRay),
	-- die Bildschirmmitte zählt ab ganz oben (ViewportPointToRay)
	local kamera = workspace.CurrentCamera
	local strahl = if not TouchSteuerung.istTouch()
		then maus.UnitRay
		elseif tippPunkt
		then kamera:ScreenPointToRay(tippPunkt.X, tippPunkt.Y)
		else kamera:ViewportPointToRay(fadenkreuzPunkt().X, fadenkreuzPunkt().Y)
	local filter = RaycastParams.new()
	filter.FilterType = Enum.RaycastFilterType.Exclude
	filter.FilterDescendantsInstances = { vorschau, spieler.Character }
	local treffer = workspace:Raycast(strahl.Origin, strahl.Direction * 500, filter)
	if not treffer then
		return nil, strahl.Origin + strahl.Direction * 500, strahl.Direction, strahl.Origin
	end
	return treffer.Instance, treffer.Position, strahl.Direction, strahl.Origin
end

-- Zeigt die Maus (oder das Fadenkreuz) gerade auf Stein in der Grube, nah genug am Spieler?
local function zielInReichweite()
	local ziel, trefferPunkt, richtung = zielen()
	if ziel ~= terrain then
		return nil
	end
	-- Die Kugel sitzt etwas IM Stein, nicht genau auf der Oberfläche. Terrain besteht aus
	-- Würfeln mit 4 Studs Kante: Eine Kugel nur auf der Oberfläche würde kaum etwas wegnehmen.
	local punkt = trefferPunkt + richtung * aktuellerRadius() * 0.6
	if not inDerGrube(punkt) then
		return nil
	end
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel or (wurzel.Position - punkt).Magnitude > (spieler:GetAttribute("Reichweite") or Abbau.Reichweite) then
		return nil
	end
	return punkt
end

-- Jedes Bild: Vorschau-Kugel an die Mausposition setzen
RunService.RenderStepped:Connect(function()
	local punkt = zielInReichweite()
	if punkt then
		local d = aktuellerRadius() * 2 * (if kugelPulsiert then 1.3 else 1)
		vorschau.Size = Vector3.new(d, d, d)
		vorschau.Position = punkt
		vorschau.Transparency = 0.5
	else
		vorschau.Transparency = 1
	end
end)

-- Wucht beim Zuschlagen: Splitter, Staubwolke, Kamera-Wackeln und eine pulsierende Kugel

local function materialFarbe(material)
	-- GetMaterialColor klappt nur bei Terrain-Materialien, sonst nehmen wir Grau
	local ok, farbe = pcall(function()
		return terrain:GetMaterialColor(material)
	end)
	return if ok then farbe else Color3.fromRGB(140, 135, 130)
end

-- Steinsplitter fliegen in alle Richtungen und hüpfen über den Boden
local function splitter(punkt, material, farbe)
	for i = 1, 11 do
		-- Keile und Blöcke gemischt, jeder anders groß und etwas anders gefärbt
		local stueck = Instance.new(if i % 2 == 0 then "WedgePart" else "Part")
		local groesse = if i <= 3 then math.random(6, 10) / 10 else math.random(2, 5) / 10
		stueck.Size = Vector3.new(groesse, groesse * math.random(6, 10) / 10, groesse * math.random(7, 13) / 10)
		stueck.Color = farbe:Lerp(if i % 3 == 0 then Color3.new(1, 1, 1) else Color3.new(0, 0, 0), math.random() * 0.22)
		stueck.Material = if material == Enum.Material.Air then Enum.Material.Rock else material
		stueck.CanQuery = false
		stueck.CanTouch = false
		stueck.CFrame = CFrame.new(punkt + Vector3.new(0, 0.5, 0)) * CFrame.Angles(math.random(), math.random(), math.random())
		stueck.AssemblyLinearVelocity = Vector3.new(math.random(-14, 14), math.random(15, 28), math.random(-14, 14))
		stueck.AssemblyAngularVelocity = Vector3.new(math.random(-10, 10), math.random(-10, 10), math.random(-10, 10))
		stueck.Parent = workspace
		-- schrumpfen am Ende weg, statt plötzlich zu verschwinden
		TweenService:Create(stueck, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 1.1), { Size = Vector3.one * 0.05 }):Play()
		Debris:AddItem(stueck, 1.5)
	end
end

-- Eine kurze Staubwolke an der Klickstelle
local function staubwolke(punkt, farbe)
	local halter = Instance.new("Part")
	halter.Anchored = true
	halter.CanCollide = false
	halter.CanQuery = false
	halter.Transparency = 1
	halter.Size = Vector3.new(1, 1, 1)
	halter.Position = punkt
	halter.Parent = workspace

	local staub = Instance.new("ParticleEmitter")
	staub.Color = ColorSequence.new(farbe:Lerp(Color3.new(1, 1, 1), 0.3))
	staub.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 4) })
	staub.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	staub.Lifetime = NumberRange.new(0.6, 1.1)
	staub.Speed = NumberRange.new(6, 12)
	staub.SpreadAngle = Vector2.new(180, 180)
	staub.Drag = 4
	staub.Rate = 0 -- nur einmal auf Knopfdruck, nicht dauernd
	staub.Parent = halter
	staub:Emit(18)

	Debris:AddItem(halter, 2)
end

local stossNummer = 0

-- Kamera wackelt kurz, wie bei einem kräftigen Schlag
local function kameraWackeln()
	local menschlein = spieler.Character and spieler.Character:FindFirstChildOfClass("Humanoid")
	if not menschlein then
		return
	end
	-- Ein kurzer Stoß nach unten, der weich ausschwingt
	stossNummer += 1
	local nummer = stossNummer
	local seite = if math.random() < 0.5 then -1 else 1
	task.spawn(function()
		local start = os.clock()
		while nummer == stossNummer do
			local t = os.clock() - start
			if t > 0.32 then
				menschlein.CameraOffset = Vector3.zero
				break
			end
			local kraft = math.exp(-t * 13) * math.cos(t * 42)
			menschlein.CameraOffset = Vector3.new(seite * 0.12, -0.32, 0) * kraft
			RunService.RenderStepped:Wait()
		end
	end)
end

-- Die Vorschau-Kugel blitzt beim Schlag kurz größer und heller auf
local function kugelPulsieren()
	kugelPulsiert = true
	vorschau.Color = Color3.fromRGB(255, 255, 255)
	task.delay(0.12, function()
		vorschau.Color = Color3.fromRGB(255, 220, 120)
		kugelPulsiert = false
	end)
end

-- Ein Schlag (oder beim Bohrer: ein kurzer Bohr-Stoß)
local function schlagen()
	local punkt = zielInReichweite()
	if not punkt then
		if maus.Target == terrain then
			sperrHinweis(maus.Hit.Position)
		end
		return
	end
	-- Abklingzeit schon hier beachten, damit nur zählende Schläge Splitter machen
	local jetzt = os.clock()
	local abklingzeit = (spieler:GetAttribute("Abklingzeit") or Abbau.Abklingzeit) * (workspace:GetAttribute("WetterAbbauFaktor") or 1) -- Regen macht langsamer
	if jetzt - letzterKlick < abklingzeit then
		return
	end
	letzterKlick = jetzt

	-- Welches Material liegt an der Klickstelle? (für die Farbe der Splitter)
	local _, trefferPunkt, richtung, start = zielen()
	local strahl = workspace:Raycast(start, richtung * 500)
	local material = if strahl then strahl.Material else Enum.Material.Rock
	local farbe = materialFarbe(material)

	local oberflaeche = trefferPunkt -- Splitter und Staub kommen aus der Oberfläche
	if spieler:GetAttribute("Halten") then
		-- Bohrer und Grabmaschine schlagen sehr oft: weniger Splitter, kein Wackeln bei jedem Stoß
		if math.random() < 0.35 then
			splitter(oberflaeche, material, farbe)
			staubwolke(oberflaeche, farbe)
		end
	else
		splitter(oberflaeche, material, farbe)
		staubwolke(oberflaeche, farbe)
		kameraWackeln()
	end
	kugelPulsieren()
	-- Für die Werkzeug-Animation (src/client/WerkzeugAnimation.client.luau): "Gerade zugeschlagen, hier"
	spieler:SetAttribute("LetzterSchlag", os.clock())
	spieler:SetAttribute("SchlagPunkt", oberflaeche)
	steinAbbauenEvent:FireServer(punkt)
end

-- Gedrückt halten: Bohrer und Grabmaschine graben weiter, solange die Maustaste unten ist
local gedrueckt = false
local function grabenStart()
	if gedrueckt then
		return
	end
	gedrueckt = true
	schlagen()
	if spieler:GetAttribute("Halten") then
		task.spawn(function()
			while gedrueckt and spieler:GetAttribute("Halten") do
				task.wait(0.03)
				schlagen()
			end
		end)
	end
end
local function grabenEnde()
	gedrueckt = false
end

-- Am PC: Maustaste. (Auf dem Handy feuert die Maus beim Tippen auch, das übernimmt dort aber unten das Tippen.)
maus.Button1Down:Connect(function()
	if not TouchSteuerung.istTouch() then
		grabenStart()
	end
end)
maus.Button1Up:Connect(function()
	if not TouchSteuerung.istTouch() then
		grabenEnde()
	end
end)

-- Handy: Tippen auf eine Stelle in der Welt = ein Schlag genau dort
UserInputService.TouchTapInWorld:Connect(function(position, vonOberflaecheBenutzt)
	if vonOberflaecheBenutzt or not TouchSteuerung.istTouch() then
		return
	end
	tippPunkt = position
	schlagen()
	tippPunkt = nil
end)

-- Handy: Knopf "Graben" schlägt aufs Fadenkreuz (halten = weiter bohren)
local grabenKnopf = TouchSteuerung.knopf("Graben", {
	Text = "Graben",
	Farbe = Color3.fromRGB(150, 110, 60),
	Reihenfolge = 10,
	Druecken = grabenStart,
	Loslassen = grabenEnde,
	Sichtbar = false,
})

-- Fadenkreuz in der Bildschirmmitte (nur auf dem Handy und nur in der Nähe der Grube)
local fadenkreuz = Instance.new("Frame")
fadenkreuz.Name = "Fadenkreuz"
fadenkreuz.AnchorPoint = Vector2.new(0.5, 0.5)
fadenkreuz.Size = UDim2.fromOffset(14, 14)
fadenkreuz.BackgroundColor3 = Color3.new(1, 1, 1)
fadenkreuz.BackgroundTransparency = 0.2
fadenkreuz.Visible = false
fadenkreuz.Parent = anzeige
do
	local rund = Instance.new("UICorner")
	rund.CornerRadius = UDim.new(1, 0)
	rund.Parent = fadenkreuz
	local rand = Instance.new("UIStroke")
	rand.Color = Color3.new(0, 0, 0)
	rand.Thickness = 2
	rand.Parent = fadenkreuz
end
-- Das Fadenkreuz sitzt genau dort, wo der Strahl hinzeigt (die Leiste oben verschiebt die Oberfläche etwas)
local function fadenkreuzSetzen()
	local inset = game:GetService("GuiService"):GetGuiInset()
	local mitte = fadenkreuzPunkt()
	fadenkreuz.Position = UDim2.fromOffset(mitte.X, mitte.Y - inset.Y)
end

local warInDerNaehe = nil
local naeheGeaendert = nil -- wird unten beim Dynamit gesetzt
game:GetService("RunService").Heartbeat:Connect(function()
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	local nah = false
	if wurzel and TouchSteuerung.istTouch() then
		-- In der Nähe irgendeines Steinbruchs (alle Gruben, siehe GameConfig.Steinbrueche)
		local p = wurzel.Position
		for _, bruch in GameConfig.Steinbrueche do
			local mitte = GameConfig.bruchMitte(bruch, GameConfig.parzelleVon(spieler)) -- nur die eigenen Gruben
			if math.abs(p.X - mitte.X) <= bruch.Breite / 2 + 30
				and math.abs(p.Z - mitte.Z) <= bruch.Laenge / 2 + 30
				and p.Y <= 40
			then
				nah = true
				break
			end
		end
	end
	if nah then
		fadenkreuzSetzen()
	end
	if nah ~= warInDerNaehe then
		warInDerNaehe = nah
		fadenkreuz.Visible = nah
		grabenKnopf:sichtbar(nah)
		if not nah then
			grabenEnde()
		end
		if naeheGeaendert then
			naeheGeaendert()
		end
	end
end)

----------------------------------------------------------------------
-- Dynamit werfen (Taste T oder Knopf "TNT"): fliegt auf die Stelle in der Grube,
-- auf die die Maus zeigt (auf dem Handy: das Fadenkreuz)
----------------------------------------------------------------------

local dynamitEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.DynamitWerfen)
local Dynamit = GameConfig.Dynamit

local function dynamitWerfen()
	if (spieler:GetAttribute("Dynamit") or 0) <= 0 then
		zeigeMeldung("Du hast kein Dynamit. Kauf welches im Werkzeugladen!")
		return
	end
	local _, punkt = zielen()
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	local frei, gesperrt = inDerGrube(punkt)
	if gesperrt then
		sperrHinweis(punkt)
		return
	end
	if not frei then
		zeigeMeldung(if TouchSteuerung.istTouch()
			then "Richte das Fadenkreuz auf die Grube, um Dynamit zu werfen."
			else "Zeig mit der Maus in die Grube, um Dynamit zu werfen.")
		return
	end
	if wurzel and (wurzel.Position - punkt).Magnitude > Dynamit.Wurfweite then
		zeigeMeldung("Zu weit weg zum Werfen!")
		return
	end
	spieler:SetAttribute("DynamitWurf", punkt) -- die Wurf-Animation fliegt dorthin
	spieler:SetAttribute("LetzterWurf", os.clock())
	dynamitEvent:FireServer(punkt)
end

-- Taste T am PC und Knopf "TNT" auf dem Handy (nur sichtbar, wenn man Dynamit hat und an der Grube ist)
local dynamitKnopf = TouchSteuerung.knopf("Dynamit", {
	Text = "TNT",
	Taste = Dynamit.Taste,
	Farbe = Color3.fromRGB(190, 60, 45),
	Reihenfolge = 11,
	Druecken = dynamitWerfen,
	Sichtbar = false,
})
local function dynamitKnopfAktualisieren()
	local anzahl = spieler:GetAttribute("Dynamit") or 0
	dynamitKnopf:text("TNT " .. anzahl)
	dynamitKnopf:sichtbar(anzahl > 0 and warInDerNaehe == true)
end
spieler:GetAttributeChangedSignal("Dynamit"):Connect(dynamitKnopfAktualisieren)
naeheGeaendert = dynamitKnopfAktualisieren
dynamitKnopfAktualisieren()
