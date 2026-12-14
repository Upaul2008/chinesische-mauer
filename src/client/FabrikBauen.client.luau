-- Fabrik-Baumodus (Client): Maschinen und Fließbänder auf das Raster in der Fabrik stellen.
--
-- Starten: im Fabrik-Fenster "Bauen" drücken oder in der Fabrik die Taste C (Handy: Knopf "Bauen").
-- (Nicht B: B ist schon "Beladen" am eigenen Fahrzeug.)
--   1-6       Maschine auswählen (unten in der Leiste steht, wie viele du noch übrig hast)
--   Maus      zeigt, wo sie hinkommt: grün = frei, rot = besetzt
--   Klick     aufstellen (auf eine vorhandene Maschine klicken = drehen)
--   R         Richtung drehen (der Pfeil zeigt, wohin sie die Paletten schiebt)
--   Q         Maschine unter der Maus abbauen (sie kommt zurück in deinen Vorrat)
--   C         fertig
-- Auf Handy und Tablet: tippen = aufstellen/drehen, runde Knöpfe "Drehen", "Weg" und "Fertig"
-- (über src/client/TouchSteuerung.luau, wie alle anderen Tasten im Spiel).
--
-- Der Server prüft alles noch einmal (src/server/Fabrik.server.luau).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local TouchSteuerung = require(script.Parent.TouchSteuerung)
local F = GameConfig.Fabrik
local BAU_TASTE = Enum.KeyCode.C

local spieler = Players.LocalPlayer
local maus = spieler:GetMouse()
local remotesOrdner = ReplicatedStorage:WaitForChild("Remotes")
local aktionEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.AutomatikAktion)
local datenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.AutomatikDaten)

local daten = nil
datenEvent.OnClientEvent:Connect(function(neu)
	daten = neu
end)

local aktiv = false
local gewaehlt = "Band"
local richtung = 0
local zelleX, zelleZ = nil, nil
local zelleUnter -- unten: Rasterfeld unter einem Bildschirmpunkt

----------------------------------------------------------------------
-- Wo ist die Halle?
----------------------------------------------------------------------

local hallenB = F.Breite * F.Zelle + 2 * F.Rand
local hallenT = F.Tiefe * F.Zelle + 2 * F.Rand

local function inDerHalle()
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return false
	end
	local p = wurzel.Position - F.Position
	return math.abs(p.X) < hallenB / 2 + 4 and math.abs(p.Z) < hallenT / 2 + 4
end

local function maschineAuf(x, z)
	local fabrik = workspace:FindFirstChild("Fabrik")
	local ordner = fabrik and fabrik:FindFirstChild("Maschinen")
	for _, m in if ordner then ordner:GetChildren() else {} do
		if m:GetAttribute("X") == x and m:GetAttribute("Z") == z then
			return m
		end
	end
	return nil
end

local function uebrig(typ)
	if not daten then
		return 0
	end
	return (daten.Fabrik.Besitz[typ] or 0) - (daten.Fabrik.Platziert[typ] or 0)
end

----------------------------------------------------------------------
-- Geist: zeigt, wo die Maschine hinkommt
----------------------------------------------------------------------

local geist = Instance.new("Model")
geist.Name = "BauGeist"
local kasten = Instance.new("Part")
kasten.Name = "Kasten"
kasten.Size = Vector3.new(F.Zelle - 0.4, 2, F.Zelle - 0.4)
kasten.Anchored = true
kasten.CanCollide = false
kasten.CanQuery = false
kasten.CanTouch = false
kasten.Material = Enum.Material.ForceField
kasten.Transparency = 0.2
kasten.Parent = geist
local pfeil = Instance.new("Part")
pfeil.Name = "Pfeil"
pfeil.Size = Vector3.new(3, 0.3, 0.8)
pfeil.Anchored = true
pfeil.CanCollide = false
pfeil.CanQuery = false
pfeil.CanTouch = false
pfeil.Material = Enum.Material.Neon
pfeil.Color = Color3.fromRGB(255, 220, 60)
pfeil.Parent = geist
local spitze = pfeil:Clone()
spitze.Name = "Spitze"
spitze.Size = Vector3.new(1.4, 0.3, 1.4)
spitze.Parent = geist

local markierung = Instance.new("SelectionBox")
markierung.LineThickness = 0.08
markierung.Color3 = Color3.fromRGB(255, 80, 60)

----------------------------------------------------------------------
-- Leiste unten
----------------------------------------------------------------------

local oberflaeche = Instance.new("ScreenGui")
oberflaeche.Name = "FabrikBauen"
oberflaeche.ResetOnSpawn = false
oberflaeche.Enabled = false
oberflaeche.Parent = spieler:WaitForChild("PlayerGui")

local leiste = Instance.new("Frame")
leiste.AnchorPoint = Vector2.new(0.5, 1)
leiste.Position = UDim2.new(0.5, 0, 1, -20)
leiste.Size = UDim2.fromOffset(0, 96)
leiste.AutomaticSize = Enum.AutomaticSize.X
leiste.BackgroundColor3 = Color3.fromRGB(40, 35, 30)
leiste.BackgroundTransparency = 0.1
leiste.Parent = oberflaeche
Instance.new("UICorner", leiste).CornerRadius = UDim.new(0, 10)
local abstand = Instance.new("UIPadding")
abstand.PaddingLeft = UDim.new(0, 8)
abstand.PaddingRight = UDim.new(0, 8)
abstand.PaddingTop = UDim.new(0, 8)
abstand.Parent = leiste
local reihe = Instance.new("UIListLayout")
reihe.FillDirection = Enum.FillDirection.Horizontal
reihe.Padding = UDim.new(0, 6)
reihe.SortOrder = Enum.SortOrder.LayoutOrder
reihe.Parent = leiste

local hilfe = Instance.new("TextLabel")
hilfe.AnchorPoint = Vector2.new(0.5, 1)
hilfe.Position = UDim2.new(0.5, 0, 1, -122)
hilfe.Size = UDim2.fromOffset(700, 26)
hilfe.BackgroundTransparency = 1
hilfe.Font = Enum.Font.GothamBold
hilfe.TextSize = 16
hilfe.TextColor3 = Color3.new(1, 1, 1)
hilfe.TextStrokeTransparency = 0.3
local function hilfeText()
	hilfe.Text = if TouchSteuerung.istTouch()
		then "Tippen: aufstellen / drehen   ·   Knöpfe rechts: Drehen, Weg, Fertig"
		else "Klick: aufstellen / drehen   ·   R: drehen   ·   Q: abbauen   ·   C: fertig"
end
hilfeText()
hilfe.Parent = oberflaeche

local knoepfe = {}
for nummer, maschine in F.Maschinen do
	local k = Instance.new("TextButton")
	k.Name = maschine.Id
	k.Size = UDim2.fromOffset(100, 80)
	k.BackgroundColor3 = maschine.Farbe
	k.Font = Enum.Font.GothamBold
	k.TextSize = 13
	k.TextColor3 = Color3.new(1, 1, 1)
	k.TextWrapped = true
	k.TextStrokeTransparency = 0.5
	k.LayoutOrder = nummer
	k.Parent = leiste
	Instance.new("UICorner", k).CornerRadius = UDim.new(0, 8)
	local rand = Instance.new("UIStroke")
	rand.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rand.Thickness = 3
	rand.Color = Color3.new(1, 1, 1)
	rand.Parent = k
	k.Activated:Connect(function()
		gewaehlt = maschine.Id
	end)
	knoepfe[maschine.Id] = { Knopf = k, Rand = rand, Maschine = maschine }
end

local fertigKnopf = Instance.new("TextButton")
fertigKnopf.Size = UDim2.fromOffset(90, 80)
fertigKnopf.BackgroundColor3 = Color3.fromRGB(90, 160, 90)
fertigKnopf.Font = Enum.Font.GothamBold
fertigKnopf.TextSize = 16
fertigKnopf.TextColor3 = Color3.new(1, 1, 1)
fertigKnopf.Text = "Fertig" .. TouchSteuerung.tasteText(BAU_TASTE)
fertigKnopf.Modal = true
fertigKnopf.LayoutOrder = 100
fertigKnopf.Parent = leiste
Instance.new("UICorner", fertigKnopf).CornerRadius = UDim.new(0, 8)

local function leisteAktualisieren()
	for id, eintrag in knoepfe do
		local n = uebrig(id)
		eintrag.Knopf.Text = eintrag.Maschine.Taste .. "  " .. eintrag.Maschine.Name .. "\n" .. n .. " übrig"
		eintrag.Knopf.BackgroundTransparency = if n > 0 then 0 else 0.6
		eintrag.Rand.Enabled = id == gewaehlt
	end
end

----------------------------------------------------------------------
-- An und aus
----------------------------------------------------------------------

local function beenden()
	aktiv = false
	spieler:SetAttribute("FabrikBaumodus", nil)
	oberflaeche.Enabled = false
	geist.Parent = nil
	markierung.Adornee = nil
	markierung.Parent = nil
end

local function starten()
	if not inDerHalle() then
		spieler:SetAttribute("FabrikBaumodus", nil)
		return
	end
	aktiv = true
	oberflaeche.Enabled = true
	geist.Parent = workspace
	markierung.Parent = workspace
	aktionEvent:FireServer("Daten")
end

spieler:GetAttributeChangedSignal("FabrikBaumodus"):Connect(function()
	if spieler:GetAttribute("FabrikBaumodus") and not aktiv then
		starten()
	elseif not spieler:GetAttribute("FabrikBaumodus") and aktiv then
		beenden()
	end
end)

fertigKnopf.Activated:Connect(beenden)

-- Taste C / Knopf "Bauen": Baumodus an und aus (nur in der Halle, wenn die Fabrik gekauft ist)
local function bauenUmschalten()
	if aktiv then
		beenden()
	elseif inDerHalle() and daten and daten.Fabrik.Gekauft then
		spieler:SetAttribute("FabrikBaumodus", true)
	end
end

-- Maschine unter dem Zeiger abbauen (Taste Q / Knopf "Weg")
local function abbauen()
	if aktiv and zelleX and maschineAuf(zelleX, zelleZ) then
		aktionEvent:FireServer("Entfernen", zelleX, zelleZ)
	end
end

local bauKnopf = TouchSteuerung.knopf("FabrikBauen", {
	Text = "Bauen",
	Taste = BAU_TASTE,
	Farbe = Color3.fromRGB(230, 170, 40),
	Reihenfolge = 40,
	Druecken = bauenUmschalten,
	Sichtbar = false,
})
local drehKnopf = TouchSteuerung.knopf("FabrikDrehen", {
	Text = "Drehen",
	Taste = Enum.KeyCode.R,
	Farbe = Color3.fromRGB(70, 130, 190),
	Reihenfolge = 41,
	Druecken = function()
		if aktiv then
			richtung = (richtung + 1) % 4
		end
	end,
	Sichtbar = false,
})
local wegKnopf = TouchSteuerung.knopf("FabrikAbbauen", {
	Text = "Weg",
	Taste = Enum.KeyCode.Q,
	Farbe = Color3.fromRGB(190, 70, 60),
	Reihenfolge = 42,
	Druecken = abbauen,
	Sichtbar = false,
})

-- Knöpfe nur zeigen, wo sie Sinn ergeben
task.spawn(function()
	while true do
		local halle = inDerHalle() and daten ~= nil and daten.Fabrik.Gekauft
		bauKnopf:sichtbar(halle)
		bauKnopf:text(if aktiv then "Fertig" else "Bauen")
		drehKnopf:sichtbar(aktiv)
		wegKnopf:sichtbar(aktiv)
		task.wait(0.5)
	end
end)
TouchSteuerung.Geaendert:Connect(function()
	hilfeText()
	fertigKnopf.Text = "Fertig" .. TouchSteuerung.tasteText(BAU_TASTE)
end)

----------------------------------------------------------------------
-- Jeden Frame: Feld unter der Maus suchen und den Geist dorthin stellen
----------------------------------------------------------------------

local parameter = RaycastParams.new()
parameter.FilterType = Enum.RaycastFilterType.Include

-- Welches Rasterfeld liegt unter diesem Bildschirmpunkt? (Maus oder Finger)
zelleUnter = function(x, y)
	local strahl = workspace.CurrentCamera:ScreenPointToRay(x, y)
	local treffer = workspace:Raycast(strahl.Origin, strahl.Direction * 200, parameter)
	if treffer then
		local zx, zz = GameConfig.fabrikZelleBei(treffer.Position)
		if zx >= 1 and zx <= F.Breite and zz >= 1 and zz <= F.Tiefe then
			return zx, zz
		end
	end
	return nil, nil
end

RunService.RenderStepped:Connect(function()
	if not aktiv then
		return
	end
	if not inDerHalle() or (daten and not daten.Fabrik.Gekauft) then
		beenden()
		return
	end
	leisteAktualisieren()

	local fabrik = workspace:FindFirstChild("Fabrik")
	local raster = fabrik and fabrik:FindFirstChild("Raster")
	local maschinen = fabrik and fabrik:FindFirstChild("Maschinen")
	parameter.FilterDescendantsInstances = if raster and maschinen then { raster, maschinen } else {}
	zelleX, zelleZ = zelleUnter(maus.X, maus.Y)
	if not zelleX then
		geist.Parent = nil
		markierung.Adornee = nil
		return
	end

	local besetzt = maschineAuf(zelleX, zelleZ)
	local mitte = GameConfig.fabrikZellenMitte(zelleX, zelleZ)
	local cf = CFrame.new(mitte.X, 1.4, mitte.Z) * CFrame.Angles(0, -richtung * math.pi / 2, 0)
	if besetzt then
		-- Auf eine Maschine zeigen: rot umranden (Klick = drehen, Q = abbauen)
		geist.Parent = nil
		markierung.Adornee = besetzt
	else
		markierung.Adornee = nil
		geist.Parent = workspace
		kasten.CFrame = cf
		kasten.Color = if uebrig(gewaehlt) > 0 then Color3.fromRGB(80, 220, 100) else Color3.fromRGB(230, 70, 60)
		pfeil.CFrame = cf * CFrame.new(0.3, 1.2, 0)
		spitze.CFrame = cf * CFrame.new(1.9, 1.2, 0) * CFrame.Angles(0, math.rad(45), 0)
	end
end)

----------------------------------------------------------------------
-- Tasten und Klicks
----------------------------------------------------------------------

local TASTEN = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
}

UserInputService.InputBegan:Connect(function(eingabe, vomSpielBenutzt)
	if vomSpielBenutzt then
		return
	end
	if not aktiv then
		return
	end
	if TASTEN[eingabe.KeyCode] and F.Maschinen[TASTEN[eingabe.KeyCode]] then
		gewaehlt = F.Maschinen[TASTEN[eingabe.KeyCode]].Id
	elseif eingabe.UserInputType == Enum.UserInputType.MouseButton1 or eingabe.UserInputType == Enum.UserInputType.Touch then
		if eingabe.UserInputType == Enum.UserInputType.Touch then
			-- Beim Tippen zählt die Stelle des Fingers, nicht die letzte Mausposition
			zelleX, zelleZ = zelleUnter(eingabe.Position.X, eingabe.Position.Y)
		end
		if not zelleX then
			return
		end
		if maschineAuf(zelleX, zelleZ) then
			aktionEvent:FireServer("Drehen", zelleX, zelleZ)
		elseif uebrig(gewaehlt) > 0 then
			aktionEvent:FireServer("Platzieren", gewaehlt, zelleX, zelleZ, richtung)
		end
	end
end)
