-- Fabrik-Baumodus (Client): Maschinen, Fließbänder und Module auf das Raster in der Fabrik stellen.
--
-- Starten: im Fabrik-Fenster "Bauen" drücken oder in der Fabrik die Taste C (Handy: Knopf "Bauen").
-- (Nicht B: B ist schon "Beladen" am eigenen Fahrzeug.)
--   Leiste unten  alle Maschinen und Module: oben antippen = auswählen, unten "+" = gleich kaufen
--   1-9           die ersten Einträge der Leiste auswählen
--   Maus          zeigt, wo sie hinkommt: grün = frei, rot = geht nicht
--   Klick         merkt das Feld vor (gelb). Erst "Aufstellen" (oder Enter) stellt sie wirklich hin.
--                 Klick auf eine vorhandene Maschine = drehen; mit einem Modul ausgewählt = Modul einbauen
--   R             Richtung drehen (der Pfeil zeigt, wohin sie die Paletten schiebt)
--   Q             Maschine unter der Maus abbauen (sie und ihre Module kommen zurück in deinen Vorrat)
--   C             fertig
-- Auf Handy und Tablet: tippen = vormerken, runde Knöpfe "Drehen", "Weg" und "Fertig"
-- (über src/client/TouchSteuerung.luau, wie alle anderen Tasten im Spiel).
--
-- Jeder Spieler sieht nur seine eigenen Maschinen: workspace.Fabrik.Spieler.<UserId>.Maschinen.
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
local leisteNeu -- unten: Leiste neu aufbauen (wenn neue Daten kommen)
datenEvent.OnClientEvent:Connect(function(neu)
	daten = neu
	if leisteNeu then
		leisteNeu()
	end
end)

local aktiv = false
local gewaehlt = "Band" -- Id einer Maschine oder eines Moduls
local richtung = 0
local zelleX, zelleZ = nil, nil
local vorgemerkt = nil -- { X, Z, Art = "Maschine" / "Modul", Id } wartet auf "Aufstellen"
local zelleUnter -- unten: Rasterfeld unter einem Bildschirmpunkt

----------------------------------------------------------------------
-- Hilfen
----------------------------------------------------------------------

local hallenB = F.Breite * F.Zelle + 2 * F.Rand
local hallenT = F.Tiefe * F.Zelle + 2 * F.Rand

local function meineParzelle()
	return spieler:GetAttribute("Parzelle") or 1
end

-- Das Raster meiner Halle (workspace.Fabrik.Hallen.Halle_<Parzelle>.Raster)
local function meinRaster()
	local fabrik = workspace:FindFirstChild("Fabrik")
	local hallen = fabrik and fabrik:FindFirstChild("Hallen")
	local halle = hallen and hallen:FindFirstChild("Halle_" .. meineParzelle())
	return halle and halle:FindFirstChild("Raster")
end

local function inDerHalle()
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return false
	end
	-- nur in der eigenen Halle (jede Parzelle hat ihre eigene, GameConfig.fabrikMitte)
	local p = wurzel.Position - GameConfig.fabrikMitte(meineParzelle())
	return math.abs(p.X) < hallenB / 2 + 4 and math.abs(p.Z) < hallenT / 2 + 4
end

-- Mein eigener Ordner in der Fabrik (andere Spieler haben ihre eigenen)
local function meineMaschinen()
	local fabrik = workspace:FindFirstChild("Fabrik")
	local alle = fabrik and fabrik:FindFirstChild("Spieler")
	local meins = alle and alle:FindFirstChild(tostring(spieler.UserId))
	return meins and meins:FindFirstChild("Maschinen")
end

local function maschineAuf(x, z)
	local ordner = meineMaschinen()
	for _, m in if ordner then ordner:GetChildren() else {} do
		if m:GetAttribute("X") == x and m:GetAttribute("Z") == z then
			return m
		end
	end
	return nil
end

local function istModul(id)
	return GameConfig.fabrikModul(id) ~= nil
end

local function uebrig(id)
	if not daten then
		return 0
	end
	if istModul(id) then
		local m = daten.Module and daten.Module[id]
		return if m then m.Besitz - m.Benutzt else 0
	end
	return (daten.Fabrik.Besitz[id] or 0) - (daten.Fabrik.Platziert[id] or 0)
end

local function freieReihen()
	return if daten and daten.Werte and daten.Werte.Tiefe then daten.Werte.Tiefe else F.Ausbau.StartTiefe
end

local function gold()
	local stats = spieler:FindFirstChild("leaderstats")
	local g = stats and stats:FindFirstChild("Gold")
	return if g then g.Value else 0
end

-- 20000 -> "20k", 1500000 -> "1,5M"
local function kurz(n)
	if n >= 1000000 then
		return (string.gsub(string.format("%.1fM", n / 1000000), "%.0M", "M"):gsub("%.", ","))
	elseif n >= 1000 then
		return math.floor(n / 1000 + 0.5) .. "k"
	end
	return tostring(n)
end

-- Ist dieser Eintrag schon freigeschaltet (Level, Fähigkeit)? Gibt false und einen kurzen Grund zurück.
local function frei(eintrag)
	local level = daten and daten.Level or 1
	if eintrag.AbLevel and level < eintrag.AbLevel then
		return false, "ab Level " .. eintrag.AbLevel
	end
	if eintrag.BrauchtFaehigkeit and not (daten and daten.Gelernt[eintrag.BrauchtFaehigkeit]) then
		return false, "Fähigkeit fehlt"
	end
	return true, nil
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
-- Leiste unten (mit Kaufen-Knöpfen) und Bestätigen-Feld
----------------------------------------------------------------------

local oberflaeche = Instance.new("ScreenGui")
oberflaeche.Name = "FabrikBauen"
oberflaeche.ResetOnSpawn = false
oberflaeche.Enabled = false
oberflaeche.Parent = spieler:WaitForChild("PlayerGui")

-- Rahmen unten: links und rechts Pfeil-Knöpfe, dazwischen die Leiste zum Durchscrollen.
-- (Sind es mehr Kärtchen, als auf den Bildschirm passen, z. B. die Generatoren ganz hinten,
-- kommt man mit den Pfeilen, dem Mausrad über der Leiste oder durch Wischen hin.)
local LEISTE_HOEHE = 136
local leistenRahmen = Instance.new("Frame")
leistenRahmen.Name = "LeistenRahmen"
leistenRahmen.AnchorPoint = Vector2.new(0.5, 1)
leistenRahmen.Position = UDim2.new(0.5, 0, 1, -10)
leistenRahmen.Size = UDim2.new(1, -20, 0, LEISTE_HOEHE)
leistenRahmen.BackgroundColor3 = Color3.fromRGB(40, 35, 30)
leistenRahmen.BackgroundTransparency = 0.1
leistenRahmen.BorderSizePixel = 0
leistenRahmen.Parent = oberflaeche
Instance.new("UICorner", leistenRahmen).CornerRadius = UDim.new(0, 10)
local breiteGrenze = Instance.new("UISizeConstraint")
breiteGrenze.MaxSize = Vector2.new(1200, LEISTE_HOEHE)
breiteGrenze.Parent = leistenRahmen

local PFEIL_BREITE = 40
local leiste = Instance.new("ScrollingFrame")
leiste.Name = "Leiste"
leiste.Position = UDim2.fromOffset(PFEIL_BREITE + 4, 0)
leiste.Size = UDim2.new(1, -2 * (PFEIL_BREITE + 4), 1, 0)
leiste.BackgroundTransparency = 1
leiste.BorderSizePixel = 0
leiste.ScrollBarThickness = 10
leiste.ScrollBarImageColor3 = Color3.fromRGB(255, 215, 90)
leiste.ScrollingDirection = Enum.ScrollingDirection.X
leiste.ElasticBehavior = Enum.ElasticBehavior.Never
-- Die Breite rechnen wir selbst aus (siehe unten): AutomaticCanvasSize zählt das Padding nicht
-- immer mit, dann ist das letzte Kärtchen abgeschnitten und man kommt nicht ganz nach rechts.
leiste.CanvasSize = UDim2.new()
leiste.Parent = leistenRahmen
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

local function leistenBreite()
	leiste.CanvasSize = UDim2.fromOffset(reihe.AbsoluteContentSize.X + 16, 0)
end
reihe:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(leistenBreite)
leistenBreite()

-- Um so viele Pixel weiter (positiv = nach rechts), nicht über das Ende hinaus
local function leisteScrollen(pixel)
	local maxX = math.max(0, leiste.AbsoluteCanvasSize.X - leiste.AbsoluteWindowSize.X)
	leiste.CanvasPosition = Vector2.new(math.clamp(leiste.CanvasPosition.X + pixel, 0, maxX), 0)
end

local function pfeilKnopf(text, seite)
	local k = Instance.new("TextButton")
	k.Name = if seite < 0 then "PfeilLinks" else "PfeilRechts"
	k.AnchorPoint = Vector2.new(if seite < 0 then 0 else 1, 0.5)
	k.Position = UDim2.new(if seite < 0 then 0 else 1, seite * -4, 0.5, 0)
	k.Size = UDim2.new(0, PFEIL_BREITE, 1, -16)
	k.BackgroundColor3 = Color3.fromRGB(90, 75, 55)
	k.Font = Enum.Font.GothamBold
	k.TextSize = 24
	k.TextColor3 = Color3.fromRGB(255, 215, 90)
	k.Text = text
	k.Parent = leistenRahmen
	Instance.new("UICorner", k).CornerRadius = UDim.new(0, 8)
	k.Activated:Connect(function()
		leisteScrollen(seite * math.max(120, leiste.AbsoluteWindowSize.X * 0.6))
	end)
	return k
end
local pfeilLinks = pfeilKnopf("◀", -1)
local pfeilRechts = pfeilKnopf("▶", 1)

-- Pfeile nur, wenn es wirklich etwas zu scrollen gibt
local function pfeileZeigen()
	local maxX = leiste.AbsoluteCanvasSize.X - leiste.AbsoluteWindowSize.X
	pfeilLinks.Visible = maxX > 1 and leiste.CanvasPosition.X > 1
	pfeilRechts.Visible = maxX > 1 and leiste.CanvasPosition.X < maxX - 1
end
leiste:GetPropertyChangedSignal("CanvasPosition"):Connect(pfeileZeigen)
leiste:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(pfeileZeigen)
leiste:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(pfeileZeigen)

-- Mausrad über der Leiste: nach links und rechts scrollen (Roblox scrollt sonst nur hoch/runter)
leiste.InputChanged:Connect(function(eingabe)
	if eingabe.UserInputType == Enum.UserInputType.MouseWheel then
		leisteScrollen(-eingabe.Position.Z * 120)
	end
end)

local hilfe = Instance.new("TextLabel")
hilfe.AnchorPoint = Vector2.new(0.5, 1)
hilfe.Position = UDim2.new(0.5, 0, 1, -LEISTE_HOEHE - 16)
hilfe.Size = UDim2.fromOffset(760, 26)
hilfe.BackgroundTransparency = 1
hilfe.Font = Enum.Font.GothamBold
hilfe.TextSize = 16
hilfe.TextColor3 = Color3.new(1, 1, 1)
hilfe.TextStrokeTransparency = 0.3
local function hilfeText()
	hilfe.Text = if TouchSteuerung.istTouch()
		then "Tippen: Feld vormerken, dann \"Aufstellen\"   ·   Knöpfe rechts: Drehen, Weg, Fertig"
		else "Klick: Feld vormerken, dann \"Aufstellen\" (Enter)   ·   R: drehen   ·   Q: abbauen   ·   C: fertig"
end
hilfeText()
hilfe.Parent = oberflaeche

-- Bestätigen: "Schmelzofen hier aufstellen?"
local frage = Instance.new("Frame")
frage.Name = "Bestaetigen"
frage.AnchorPoint = Vector2.new(0.5, 1)
frage.Position = UDim2.new(0.5, 0, 1, -LEISTE_HOEHE - 48)
frage.Size = UDim2.fromOffset(420, 96)
frage.BackgroundColor3 = Color3.fromRGB(40, 35, 30)
frage.BackgroundTransparency = 0.05
frage.Visible = false
frage.Parent = oberflaeche
Instance.new("UICorner", frage).CornerRadius = UDim.new(0, 10)
local frageRand = Instance.new("UIStroke")
frageRand.Color = Color3.fromRGB(255, 210, 70)
frageRand.Thickness = 2
frageRand.Parent = frage
local frageText = Instance.new("TextLabel")
frageText.Size = UDim2.new(1, -20, 0, 40)
frageText.Position = UDim2.fromOffset(10, 4)
frageText.BackgroundTransparency = 1
frageText.Font = Enum.Font.GothamBold
frageText.TextSize = 17
frageText.TextWrapped = true
frageText.TextColor3 = Color3.new(1, 1, 1)
frageText.Parent = frage
local function frageKnopf(text, farbe, x)
	local k = Instance.new("TextButton")
	k.Size = UDim2.new(0.5, -15, 0, 40)
	k.Position = UDim2.new(x, if x == 0 then 10 else 5, 0, 48)
	k.BackgroundColor3 = farbe
	k.Font = Enum.Font.GothamBold
	k.TextSize = 17
	k.TextColor3 = Color3.new(1, 1, 1)
	k.Text = text
	k.Parent = frage
	Instance.new("UICorner", k).CornerRadius = UDim.new(0, 8)
	return k
end
local jaKnopf = frageKnopf("✓ Aufstellen", Color3.fromRGB(80, 160, 80), 0)
local neinKnopf = frageKnopf("✗ Abbrechen", Color3.fromRGB(150, 70, 60), 0.5)

local function vormerkenAus()
	vorgemerkt = nil
	frage.Visible = false
end

local function bestaetigen()
	local v = vorgemerkt
	if not v then
		return
	end
	if v.Art == "Modul" then
		aktionEvent:FireServer("ModulEinbauen", v.X, v.Z, v.Id)
	else
		aktionEvent:FireServer("Platzieren", v.Id, v.X, v.Z, richtung)
	end
	vormerkenAus()
end
jaKnopf.Activated:Connect(bestaetigen)
neinKnopf.Activated:Connect(vormerkenAus)

local function frageZeigen()
	local v = vorgemerkt
	if not v then
		frage.Visible = false
		return
	end
	local eintrag = if v.Art == "Modul" then GameConfig.fabrikModul(v.Id) else GameConfig.maschine(v.Id)
	frageText.Text = if v.Art == "Modul"
		then eintrag.Name .. " in diese Maschine einbauen?"
		else eintrag.Name .. " hier aufstellen?" .. (if TouchSteuerung.istTouch() then "" else "  (R dreht)")
	jaKnopf.Text = if v.Art == "Modul" then "✓ Einbauen" else "✓ Aufstellen" .. (if TouchSteuerung.istTouch() then "" else " (Enter)")
	frage.Visible = true
end

-- Die Leiste: ein Kärtchen pro Maschine und Modul
local knoepfe = {} -- [Id] = { Karte, Auswahl, Kaufen, Rand, Eintrag, Modul }
local reihenfolgeIds = {} -- für die Tasten 1-9

local function karteBauen(eintrag, modul, nummer)
	local karte = Instance.new("Frame")
	karte.Name = eintrag.Id
	karte.Size = UDim2.fromOffset(112, 110)
	karte.BackgroundColor3 = eintrag.Farbe
	karte.LayoutOrder = nummer
	karte.Parent = leiste
	Instance.new("UICorner", karte).CornerRadius = UDim.new(0, 8)
	local rand = Instance.new("UIStroke")
	rand.Thickness = 3
	rand.Color = Color3.new(1, 1, 1)
	rand.Parent = karte
	local auswahl = Instance.new("TextButton")
	auswahl.Name = "Auswahl"
	auswahl.Size = UDim2.new(1, 0, 0, 72)
	auswahl.BackgroundTransparency = 1
	auswahl.Font = Enum.Font.GothamBold
	-- Text wird kleiner, wenn er nicht passt (lange Namen, "gesperrt"-Gründe), statt in den
	-- Kaufen-Knopf zu laufen
	auswahl.TextScaled = true
	auswahl.TextColor3 = Color3.new(1, 1, 1)
	auswahl.TextWrapped = true
	local schrift = Instance.new("UITextSizeConstraint")
	schrift.MaxTextSize = 13
	schrift.MinTextSize = 8
	schrift.Parent = auswahl
	local innen = Instance.new("UIPadding")
	innen.PaddingLeft = UDim.new(0, 4)
	innen.PaddingRight = UDim.new(0, 4)
	innen.PaddingTop = UDim.new(0, 4)
	innen.Parent = auswahl
	auswahl.TextStrokeTransparency = 0.4
	auswahl.Parent = karte
	auswahl.Activated:Connect(function()
		gewaehlt = eintrag.Id
		vormerkenAus()
	end)
	local kaufen = Instance.new("TextButton")
	kaufen.Name = "Kaufen"
	kaufen.AnchorPoint = Vector2.new(0.5, 1)
	kaufen.Position = UDim2.new(0.5, 0, 1, -4)
	kaufen.Size = UDim2.new(1, -8, 0, 30)
	kaufen.BackgroundColor3 = Color3.fromRGB(40, 35, 30)
	kaufen.Font = Enum.Font.GothamBold
	kaufen.TextSize = 13
	kaufen.TextColor3 = Color3.fromRGB(255, 215, 90)
	kaufen.Parent = karte
	Instance.new("UICorner", kaufen).CornerRadius = UDim.new(0, 6)
	kaufen.Activated:Connect(function()
		local ok = frei(eintrag)
		if ok and gold() >= eintrag.Preis then
			aktionEvent:FireServer(if modul then "ModulKaufen" else "MaschineKaufen", eintrag.Id, 1)
		end
	end)
	knoepfe[eintrag.Id] = { Karte = karte, Auswahl = auswahl, Kaufen = kaufen, Rand = rand, Eintrag = eintrag, Modul = modul }
end

for nummer, maschine in F.Maschinen do
	karteBauen(maschine, false, nummer)
end
for nummer, modul in F.Module do
	karteBauen(modul, true, 50 + nummer)
end

local fertigKnopf = Instance.new("TextButton")
fertigKnopf.Size = UDim2.fromOffset(90, 110)
fertigKnopf.BackgroundColor3 = Color3.fromRGB(90, 160, 90)
fertigKnopf.Font = Enum.Font.GothamBold
fertigKnopf.TextSize = 16
fertigKnopf.TextColor3 = Color3.new(1, 1, 1)
fertigKnopf.Text = "Fertig" .. TouchSteuerung.tasteText(BAU_TASTE)
fertigKnopf.Modal = true
fertigKnopf.LayoutOrder = 100
fertigKnopf.Parent = leiste
Instance.new("UICorner", fertigKnopf).CornerRadius = UDim.new(0, 8)

-- Welche Kärtchen zeigen? Alles, was freigeschaltet ist oder was man schon hat.
-- Gesperrtes nur, wenn es das nächste in seiner Gruppe ist (damit man sieht, was noch kommt).
local function leisteAktualisieren()
	if not daten then
		return
	end
	table.clear(reihenfolgeIds)
	local naechsteGezeigt = {}
	local function sortiert(liste, basis)
		for nummer, eintrag in liste do
			local k = knoepfe[eintrag.Id]
			local ok, grund = frei(eintrag)
			local n = uebrig(eintrag.Id)
			local zeigen = ok or n > 0
			local gruppe = eintrag.Gruppe or (if basis > 0 then "Modul" else eintrag.Id)
			if not zeigen and not naechsteGezeigt[gruppe] and not eintrag.BrauchtFaehigkeit then
				zeigen = true
				naechsteGezeigt[gruppe] = true
			end
			k.Karte.Visible = zeigen
			if zeigen then
				table.insert(reihenfolgeIds, eintrag.Id)
				local nr = #reihenfolgeIds
				k.Karte.LayoutOrder = basis + nummer
				local name = (if nr <= 9 then nr .. "  " else "") .. eintrag.Name
				local zeile2 = n .. " übrig"
				if not ok then
					zeile2 = grund
				elseif k.Modul then
					zeile2 ..= "\n(Modul)"
				elseif eintrag.Kapazitaet then
					local kap = daten.Werte.Kapazitaet and daten.Werte.Kapazitaet[eintrag.Id] or eintrag.Kapazitaet
					zeile2 ..= "\n" .. kap .. " auf einmal"
				end
				k.Auswahl.Text = name .. "\n" .. zeile2
				k.Karte.BackgroundTransparency = if n > 0 then 0 else 0.55
				k.Rand.Enabled = eintrag.Id == gewaehlt
				local kannKaufen = ok and gold() >= eintrag.Preis
				k.Kaufen.Text = if ok then "+ " .. kurz(eintrag.Preis) else "gesperrt"
				k.Kaufen.TextColor3 = if kannKaufen then Color3.fromRGB(255, 215, 90) else Color3.fromRGB(150, 140, 130)
				k.Kaufen.AutoButtonColor = kannKaufen
			end
		end
	end
	sortiert(F.Maschinen, 0)
	sortiert(F.Module, 50)
end
leisteNeu = function()
	if aktiv then
		leisteAktualisieren()
	end
end

----------------------------------------------------------------------
-- An und aus
----------------------------------------------------------------------

local function beenden()
	aktiv = false
	vormerkenAus()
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
	leisteAktualisieren()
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
		vormerkenAus()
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
		if aktiv then
			leisteAktualisieren() -- Gold ändert sich, Kaufen-Knöpfe neu färben
		end
		task.wait(0.5)
	end
end)
TouchSteuerung.Geaendert:Connect(function()
	hilfeText()
	fertigKnopf.Text = "Fertig" .. TouchSteuerung.tasteText(BAU_TASTE)
	frageZeigen()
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
		local zx, zz = GameConfig.fabrikZelleBei(treffer.Position, meineParzelle())
		if zx >= 1 and zx <= F.Breite and zz >= 1 and zz <= F.Tiefe then
			return zx, zz
		end
	end
	return nil, nil
end

-- Geht das hier? (für die Farbe des Geists)
local function moeglich(x, z)
	if z > freieReihen() then
		return false
	end
	if istModul(gewaehlt) then
		return maschineAuf(x, z) ~= nil and uebrig(gewaehlt) > 0
	end
	return uebrig(gewaehlt) > 0
end

local zeit = 0
RunService.RenderStepped:Connect(function(dt)
	if not aktiv then
		return
	end
	zeit += dt
	if not inDerHalle() or (daten and not daten.Fabrik.Gekauft) then
		beenden()
		return
	end

	local raster = meinRaster()
	local maschinen = meineMaschinen()
	parameter.FilterDescendantsInstances = if raster and maschinen then { raster, maschinen } elseif raster then { raster } else {}
	zelleX, zelleZ = zelleUnter(maus.X, maus.Y)

	-- Ein vorgemerktes Feld bleibt stehen (gelb blinkend), bis man bestätigt oder abbricht
	local x, z = zelleX, zelleZ
	if vorgemerkt then
		x, z = vorgemerkt.X, vorgemerkt.Z
	end
	if not x then
		geist.Parent = nil
		markierung.Adornee = nil
		return
	end

	local besetzt = maschineAuf(x, z)
	local mitte = GameConfig.fabrikZellenMitte(x, z, meineParzelle())
	local cf = CFrame.new(mitte.X, 1.4, mitte.Z) * CFrame.Angles(0, -richtung * math.pi / 2, 0)
	if besetzt then
		-- Auf eine Maschine zeigen: umranden (Klick = drehen, mit Modul = einbauen, Q = abbauen)
		geist.Parent = nil
		markierung.Adornee = besetzt
		markierung.Color3 = if vorgemerkt then Color3.fromRGB(255, 210, 70) elseif istModul(gewaehlt) then Color3.fromRGB(80, 220, 100) else Color3.fromRGB(255, 80, 60)
	else
		markierung.Adornee = nil
		geist.Parent = workspace
		kasten.CFrame = cf
		if vorgemerkt then
			kasten.Color = Color3.fromRGB(255, 210, 70)
			kasten.Transparency = 0.15 + 0.2 * math.sin(zeit * 6)
		else
			kasten.Color = if moeglich(x, z) then Color3.fromRGB(80, 220, 100) else Color3.fromRGB(230, 70, 60)
			kasten.Transparency = 0.2
		end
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
	[Enum.KeyCode.Nine] = 9,
}

local function hinweis(text)
	frageText.Text = text
	jaKnopf.Visible = false
	neinKnopf.Visible = false
	frage.Visible = true
	task.delay(2, function()
		if not vorgemerkt then
			frage.Visible = false
		end
		jaKnopf.Visible = true
		neinKnopf.Visible = true
	end)
end

local function geklickt(x, z)
	if not x then
		return
	end
	if z > freieReihen() then
		vormerkenAus()
		hinweis("Dieser Teil der Halle ist noch gesperrt. Ausbauen im Fabrik-Fenster (Taste K).")
		return
	end
	local besetzt = maschineAuf(x, z)
	if istModul(gewaehlt) then
		if not besetzt then
			hinweis("Klick auf eine Maschine, um das Modul einzubauen.")
		elseif uebrig(gewaehlt) <= 0 then
			hinweis("Kein " .. GameConfig.fabrikModul(gewaehlt).Name .. " übrig. Kauf eins mit \"+\" in der Leiste.")
		else
			vorgemerkt = { X = x, Z = z, Art = "Modul", Id = gewaehlt }
			frageZeigen()
		end
		return
	end
	if besetzt then
		vormerkenAus()
		aktionEvent:FireServer("Drehen", x, z)
	elseif uebrig(gewaehlt) > 0 then
		vorgemerkt = { X = x, Z = z, Art = "Maschine", Id = gewaehlt }
		frageZeigen()
	else
		hinweis("Keine " .. GameConfig.maschine(gewaehlt).Name .. " übrig. Kauf eine mit \"+\" in der Leiste.")
	end
end

UserInputService.InputBegan:Connect(function(eingabe, vomSpielBenutzt)
	if vomSpielBenutzt or not aktiv then
		return
	end
	local nummer = TASTEN[eingabe.KeyCode]
	if nummer and reihenfolgeIds[nummer] then
		gewaehlt = reihenfolgeIds[nummer]
		vormerkenAus()
	elseif eingabe.KeyCode == Enum.KeyCode.Return or eingabe.KeyCode == Enum.KeyCode.KeypadEnter then
		bestaetigen()
	elseif eingabe.UserInputType == Enum.UserInputType.MouseButton1 or eingabe.UserInputType == Enum.UserInputType.Touch then
		if eingabe.UserInputType == Enum.UserInputType.Touch then
			-- Beim Tippen zählt die Stelle des Fingers, nicht die letzte Mausposition
			zelleX, zelleZ = zelleUnter(eingabe.Position.X, eingabe.Position.Y)
		end
		geklickt(zelleX, zelleZ)
	end
end)
