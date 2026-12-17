-- Automatik (Client): die Fenster vom Arbeiterlager und von der Fabrik.
--
--   Arbeiterlager (Hütte am Steinbruch, E): Steinhauer und Träger einstellen, Upgrades kaufen.
--   Fabrik (Steuerpult hinter dem Tor, E, oder überall mit der Taste K / Handy-Knopf "Fabrik"):
--     Fabrik kaufen, Maschinen kaufen, Upgrades, Hallenausbau. In der Halle zusätzlich Steine
--     abladen, Ziegel abholen und "Bauen" (startet den Baumodus in FabrikBauen.client.luau).
--
-- Die Daten (wie viele Mitarbeiter, was in den Lagern liegt ...) schickt der Server über
-- das RemoteEvent AutomatikDaten (siehe src/server/Automatik.luau). Was wirklich passiert,
-- entscheidet immer der Server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local TouchSteuerung = require(script.Parent.TouchSteuerung)
local FENSTER_TASTE = Enum.KeyCode.K

local spieler = Players.LocalPlayer
local remotesOrdner = ReplicatedStorage:WaitForChild("Remotes")
local oeffnenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.AutomatikOeffnen)
local aktionEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.AutomatikAktion)
local datenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.AutomatikDaten)

local DUNKEL = Color3.fromRGB(40, 35, 30)
local KARTE = Color3.fromRGB(58, 52, 46)
local HELL = Color3.fromRGB(235, 230, 220)
local GRAU = Color3.fromRGB(170, 160, 150)
local GRUEN = Color3.fromRGB(90, 160, 90)
local GESPERRT = Color3.fromRGB(90, 85, 80)

local daten = nil -- die letzten Daten vom Server
local offen = nil -- "Arbeiterlager", "Fabrik" oder nil
local offenBei = nil -- wo der Spieler stand, als das Fenster aufging

----------------------------------------------------------------------
-- Fenster
----------------------------------------------------------------------

local oberflaeche = Instance.new("ScreenGui")
oberflaeche.Name = "AutomatikFenster"
oberflaeche.ResetOnSpawn = false
oberflaeche.Parent = spieler:WaitForChild("PlayerGui")

local function ecken(objekt, radius)
	local ecke = Instance.new("UICorner")
	ecke.CornerRadius = UDim.new(0, radius)
	ecke.Parent = objekt
end

local fenster = Instance.new("Frame")
fenster.Name = "Fenster"
fenster.AnchorPoint = Vector2.new(0.5, 0.5)
fenster.Position = UDim2.fromScale(0.5, 0.5)
fenster.Size = UDim2.new(0, 480, 0.8, 0)
fenster.BackgroundColor3 = DUNKEL
fenster.BackgroundTransparency = 0.05
fenster.Visible = false
fenster.Parent = oberflaeche
ecken(fenster, 12)

local titel = Instance.new("TextLabel")
titel.Size = UDim2.new(1, -60, 0, 44)
titel.Position = UDim2.fromOffset(16, 6)
titel.BackgroundTransparency = 1
titel.Font = Enum.Font.GothamBold
titel.TextSize = 24
titel.TextColor3 = HELL
titel.TextXAlignment = Enum.TextXAlignment.Left
titel.Parent = fenster

local schliessen = Instance.new("TextButton")
schliessen.AnchorPoint = Vector2.new(1, 0)
schliessen.Position = UDim2.new(1, -10, 0, 10)
schliessen.Size = UDim2.fromOffset(32, 32)
schliessen.BackgroundColor3 = Color3.fromRGB(80, 70, 60)
schliessen.Font = Enum.Font.GothamBold
schliessen.TextSize = 18
schliessen.TextColor3 = HELL
schliessen.Text = "X"
schliessen.Modal = true -- Maus frei, solange das Fenster offen ist
schliessen.Parent = fenster
ecken(schliessen, 6)

local inhalt = Instance.new("ScrollingFrame")
inhalt.Name = "Inhalt"
inhalt.Position = UDim2.fromOffset(16, 52)
inhalt.Size = UDim2.new(1, -24, 1, -64)
inhalt.BackgroundTransparency = 1
inhalt.BorderSizePixel = 0
inhalt.ScrollBarThickness = 6
inhalt.CanvasSize = UDim2.new()
inhalt.AutomaticCanvasSize = Enum.AutomaticSize.Y
inhalt.Parent = fenster

local function neueListe(eltern, abstand)
	local liste = Instance.new("UIListLayout")
	liste.SortOrder = Enum.SortOrder.LayoutOrder
	liste.Padding = UDim.new(0, abstand or 8)
	liste.Parent = eltern
	return liste
end
neueListe(inhalt)

local reihenfolge = 0
local function naechste()
	reihenfolge += 1
	return reihenfolge
end

local function text(eltern, inhaltText, groesse, farbe)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, -8, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.Font = if (groesse or 16) >= 19 then Enum.Font.GothamBold else Enum.Font.GothamMedium
	label.TextSize = groesse or 16
	label.TextColor3 = farbe or HELL
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.RichText = true
	label.Text = inhaltText
	label.LayoutOrder = naechste()
	label.Parent = eltern
	return label
end

local function knopf(eltern, beschriftung, farbe, aktiv, beiKlick, breite)
	local k = Instance.new("TextButton")
	k.Size = breite or UDim2.new(1, -8, 0, 38)
	k.BackgroundColor3 = if aktiv then farbe or GRUEN else GESPERRT
	k.AutoButtonColor = aktiv
	k.Font = Enum.Font.GothamBold
	k.TextSize = 16
	k.TextColor3 = Color3.new(1, 1, 1)
	k.TextWrapped = true
	k.Text = beschriftung
	k.LayoutOrder = naechste()
	k.Parent = eltern
	ecken(k, 8)
	if beiKlick then
		k.Activated:Connect(function()
			if aktiv then
				beiKlick()
			end
		end)
	end
	return k
end

-- Eine Karte: dunklerer Kasten mit eigener Liste darin
local function karte(farbe)
	local k = Instance.new("Frame")
	k.BackgroundColor3 = KARTE
	k.Size = UDim2.new(1, -8, 0, 0)
	k.AutomaticSize = Enum.AutomaticSize.Y
	k.LayoutOrder = naechste()
	k.Parent = inhalt
	ecken(k, 10)
	local rand = Instance.new("UIStroke")
	rand.Color = farbe or GRAU
	rand.Thickness = 1.5
	rand.Transparency = 0.4
	rand.Parent = k
	local abstand = Instance.new("UIPadding")
	abstand.PaddingTop = UDim.new(0, 8)
	abstand.PaddingBottom = UDim.new(0, 10)
	abstand.PaddingLeft = UDim.new(0, 10)
	abstand.PaddingRight = UDim.new(0, 6)
	abstand.Parent = k
	neueListe(k, 6)
	return k
end

-- Eine Zeile: Text links, Knopf rechts. Die Zeile wird so hoch wie ihr Text (mindestens 40),
-- sonst laufen lange Texte (Maschinen mit Beschreibung und Kapazität) in die nächste Zeile hinein.
local function zeile(eltern, links, knopfText, aktiv, beiKlick, farbe)
	local z = Instance.new("Frame")
	z.BackgroundTransparency = 1
	z.Size = UDim2.new(1, -8, 0, 0)
	z.AutomaticSize = Enum.AutomaticSize.Y
	z.LayoutOrder = naechste()
	z.Parent = eltern
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, -150, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	local mindestens = Instance.new("UISizeConstraint")
	mindestens.MinSize = Vector2.new(0, 40)
	mindestens.Parent = label
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 15
	label.TextColor3 = HELL
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.RichText = true
	label.Text = links
	label.Parent = z
	local k = knopf(z, knopfText, farbe, aktiv, beiKlick, UDim2.fromOffset(140, 36))
	k.AnchorPoint = Vector2.new(1, 0.5)
	k.Position = UDim2.new(1, 0, 0.5, 0)
	k.TextSize = 14
	return z
end

local function gold()
	local stats = spieler:FindFirstChild("leaderstats")
	local g = stats and stats:FindFirstChild("Gold")
	return if g then g.Value else 0
end

local function grau(s)
	return '<font color="#AAA096">' .. s .. "</font>"
end

local function lagerText(lager)
	local teile = {}
	for _, art in GameConfig.Steinarten do
		local n = lager[art.Id] or 0
		if n > 0 then
			table.insert(teile, n .. " " .. art.Name)
		end
	end
	return if #teile > 0 then table.concat(teile, ", ") else "leer"
end

local function summe(lager)
	local s = 0
	for _, n in lager do
		s += n
	end
	return s
end

local function aktion(...)
	aktionEvent:FireServer(...)
end

----------------------------------------------------------------------
-- Upgrades einer Station (Arbeiterlager oder Fabrik)
----------------------------------------------------------------------

local function upgradesZeigen(station, aktionName)
	local k = karte(Color3.fromRGB(220, 170, 50))
	text(k, "Verbessern", 18)
	for _, upgrade in GameConfig.Upgrades do
		if upgrade.Station == station then
			local stufe = daten.Stufen[upgrade.Id] or 0
			local voll = stufe >= upgrade.MaxStufe
			local preis = GameConfig.upgradePreis(upgrade, stufe)
			local zuFrueh = upgrade.AbLevel and (daten.Level or 1) < upgrade.AbLevel
			local info = "<b>" .. upgrade.Name .. "</b>  " .. stufe .. "/" .. upgrade.MaxStufe .. "\n" .. grau(upgrade.Text or "")
			if zuFrueh then
				info ..= '\n<font color="#FFC878">Ab Level ' .. upgrade.AbLevel .. "</font>"
			end
			zeile(
				k,
				info,
				if voll then "Ganz ausgebaut" else preis .. " Gold",
				not voll and not zuFrueh and gold() >= preis,
				function()
					aktion(aktionName, upgrade.Id)
				end
			)
		end
	end
end

----------------------------------------------------------------------
-- Arbeiterlager
----------------------------------------------------------------------

local function arbeiterlagerZeigen()
	titel.Text = "Arbeiterlager"
	local m = GameConfig.Mitarbeiter
	local w = daten.Werte

	if not daten.Gelernt[m.BrauchtFaehigkeit] then
		text(inhalt, "Hier kannst du Mitarbeiter einstellen, die für dich Steine hauen und zur Fabrik tragen.", 16)
		text(inhalt, "Lerne zuerst die Fähigkeit <b>Vorarbeiter</b> im Laden \"Fähigkeiten\" in der Stadt (Zweig Betrieb).", 16, Color3.fromRGB(255, 200, 120))
		return
	end

	local lager = karte(Color3.fromRGB(150, 145, 135))
	text(lager, "Steinlager:  <b>" .. summe(daten.Steinlager) .. " / " .. w.LagerGroesse .. "</b>", 17)
	text(lager, grau(lagerText(daten.Steinlager)), 14)
	text(lager, grau("Nimm Steine an der großen Kiste mit E. Träger bringen sie von selbst zur Fabrik."), 14)

	for _, art in m.Arten do
		local anzahl = daten.Mitarbeiter[art.Id] or 0
		local k = karte(art.Farbe)
		text(k, art.Name .. "  <b>" .. anzahl .. " / " .. art.Max .. "</b>", 19)
		text(k, grau(art.Text), 14)
		if art.Id == "Steinhauer" then
			text(k, string.format("Jeder haut %.0f Steine pro Minute, aus Lage %d der Grube.", w.SteineProMinute, w.HauerLage), 14)
			if anzahl > 0 then
				text(k, string.format("Zusammen: <b>%.0f Steine pro Minute</b>", w.SteineProMinute * anzahl), 14)
			end
		else
			text(k, string.format("Jeder trägt %d Steine pro Fahrt und läuft %.0f schnell.", w.TraegerLadung, w.TraegerTempo), 14)
			if not daten.Fabrik.Gekauft then
				text(k, "Die Träger bringen die Steine ins Fabriklager, auch wenn die Fabrik noch nicht gekauft ist. Dort kannst du sie am Pult nehmen.", 13, GRAU)
			end
		end
		local voll = anzahl >= art.Max
		local preis = GameConfig.mitarbeiterPreis(art, anzahl)
		knopf(k, if voll then "Mehr geht nicht" else "Einstellen  (" .. preis .. " Gold)", art.Farbe, not voll and gold() >= preis, function()
			aktion("Einstellen", art.Id)
		end)
	end

	upgradesZeigen("Arbeiterlager", "LagerUpgrade")
end

----------------------------------------------------------------------
-- Fabrik
----------------------------------------------------------------------

local function inDerHalle()
	local F = GameConfig.Fabrik
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return false
	end
	-- nur die eigene Halle zählt (jede Parzelle hat ihre eigene, GameConfig.fabrikMitte)
	local p = wurzel.Position - GameConfig.fabrikMitte(spieler:GetAttribute("Parzelle"))
	return math.abs(p.X) < (F.Breite * F.Zelle) / 2 + F.Rand + 4 and math.abs(p.Z) < (F.Tiefe * F.Zelle) / 2 + F.Rand + 10
end

local function fabrikZeigen()
	titel.Text = "Ziegelfabrik"
	local F = GameConfig.Fabrik
	local w = daten.Werte
	local halle = inDerHalle()

	if not daten.Fabrik.Gekauft then
		text(inhalt, "In der Fabrik baust du dir eine Fertigungsstraße aus Fließbändern und Maschinen. Sie macht aus Rohsteinen Ziegel, ganz ohne Minispiele.", 16)
		text(inhalt, "Die Steine bringen dir Träger aus dem Arbeiterlager, oder du lädst sie selbst ab.", 15, GRAU)
		-- Ob man die Fabrik kaufen darf, entscheidet der Server (Automatik.fabrikErlaubt)
		local gelernt = daten.FabrikErlaubt
		if not gelernt then
			text(inhalt, daten.FabrikErlaubtText or "Die Fabrik ist noch nicht freigeschaltet.", 16, Color3.fromRGB(255, 200, 120))
		end
		knopf(inhalt, "Fabrik kaufen  (" .. F.Preis .. " Gold)", Color3.fromRGB(200, 150, 40), gelernt and gold() >= F.Preis, function()
			aktion("FabrikKaufen")
		end)
		if summe(daten.Fabriklager) > 0 then
			text(inhalt, "Im Fabriklager liegen schon " .. summe(daten.Fabriklager) .. " Steine von deinen Trägern.", 15)
			knopf(inhalt, if halle then "Rohsteine nehmen" else "Rohsteine nehmen (in der Fabrik)", Color3.fromRGB(120, 110, 100), halle, function()
				aktion("RohsteineNehmen")
			end)
		end
		return
	end

	-- Lager
	local lager = karte(Color3.fromRGB(150, 145, 135))
	text(lager, "Fabriklager:  <b>" .. summe(daten.Fabriklager) .. " / " .. w.FabrikLager .. "</b> Rohsteine", 17)
	text(lager, grau(lagerText(daten.Fabriklager)), 14)
	text(lager, "Ziegelkiste:  <b>" .. summe(daten.Ziegellager) .. "</b> fertige Ziegel", 17)
	if halle then
		knopf(lager, "Ziegel abholen", GRUEN, summe(daten.Ziegellager) > 0, function()
			aktion("ZiegelAbholen")
		end)
		knopf(lager, "Meine Steine abladen", Color3.fromRGB(150, 120, 80), true, function()
			aktion("SteineAbladen")
		end)

		-- Bauen
		knopf(inhalt, "Bauen  (Taste C)", Color3.fromRGB(230, 170, 40), true, function()
			offen = nil
			fenster.Visible = false
			spieler:SetAttribute("FabrikBaumodus", true)
		end).TextSize = 20
	else
		text(lager, grau("Ziegel abholen, Steine abladen und Maschinen aufstellen geht nur in der Fabrik. Kaufen und verbessern kannst du hier überall."), 14)
	end
	text(
		inhalt,
		grau("Die Steine kommen links aus der Steinannahme und müssen rechts in die Ziegelkiste. Reihenfolge: Schmelzofen, Formpresse, Kühler. Bänder dazwischen, Pfeile zeigen die Richtung."),
		14
	)
	text(inhalt, string.format("Band: %.1f s pro Feld   ·   %d Steine pro Palette   ·   Maschinen-Tempo x%.2f", w.BandZeit, w.Stapel, 1 / w.MaschinenFaktor), 14)
	local stromOk = (w.StromErzeugt or 0) >= (w.StromBedarf or 0)
	text(inhalt, string.format('<font color="%s">Strom: %d erzeugt / %d gebraucht%s</font>', if stromOk then "#8CE08C" else "#FF8C6E", w.StromErzeugt or 0, w.StromBedarf or 0,
		if stromOk then "" elseif (w.StromErzeugt or 0) == 0 then "  ·  Maschinen stehen still! Stell einen Dampfgenerator auf." else string.format("  ·  Maschinen laufen nur mit %d %%", math.floor((w.Strom or 0) * 100))), 14)

	-- Maschinen kaufen
	local k = karte(Color3.fromRGB(110, 170, 180))
	text(k, "Maschinen", 18)
	text(k, grau("Jede Maschine schafft nur so viele Steine auf einmal, wie dasteht. Mehr Steine auf der Palette = mehrere Durchgänge."), 13)
	for _, maschine in F.Maschinen do
		local besitz = daten.Fabrik.Besitz[maschine.Id] or 0
		local aufgestellt = daten.Fabrik.Platziert[maschine.Id] or 0
		local gesperrt = maschine.BrauchtFaehigkeit and not daten.Gelernt[maschine.BrauchtFaehigkeit]
		local zuFrueh = maschine.AbLevel and (daten.Level or 1) < maschine.AbLevel
		local info = "<b>" .. maschine.Name .. "</b>  (" .. aufgestellt .. " aufgestellt, " .. (besitz - aufgestellt) .. " übrig)\n" .. grau(maschine.Text)
		if maschine.Zeit then
			local kapazitaet = w.Kapazitaet and w.Kapazitaet[maschine.Id] or maschine.Kapazitaet or 1
			info ..= "\n" .. string.format("<b>%d</b> auf einmal  ·  %.1f s pro Durchgang", kapazitaet, maschine.Zeit * w.MaschinenFaktor)
			if maschine.Strom then
				info ..= grau("  ·  Strom " .. maschine.Strom)
			end
		end
		if gesperrt then
			info ..= '\n<font color="#FFC878">Braucht die Fähigkeit ' .. GameConfig.faehigkeit(maschine.BrauchtFaehigkeit).Name .. "</font>"
		end
		if zuFrueh then
			info ..= '\n<font color="#FFC878">Ab Level ' .. maschine.AbLevel .. " (du bist Level " .. (daten.Level or 1) .. ")</font>"
			gesperrt = true
		end
		local menge = if maschine.Id == "Band" then 5 else 1
		zeile(k, info, (if menge > 1 then menge .. "x  " else "") .. maschine.Preis * menge .. " Gold", not gesperrt and gold() >= maschine.Preis * menge, function()
			aktion("MaschineKaufen", maschine.Id, menge)
		end, maschine.Farbe)
	end

	-- Module für einzelne Maschinen
	local mk = karte(Color3.fromRGB(240, 200, 50))
	text(mk, "Module", 18)
	text(mk, grau("Zusatzteile für eine einzelne Maschine, bis zu " .. F.MaxModule .. " pro Maschine. Einbauen im Baumodus: Modul wählen, auf die Maschine klicken, bestätigen."), 13)
	for _, modul in F.Module do
		local m = daten.Module and daten.Module[modul.Id] or { Besitz = 0, Benutzt = 0 }
		local zuFrueh = modul.AbLevel and (daten.Level or 1) < modul.AbLevel
		local info = "<b>" .. modul.Name .. "</b>  (" .. m.Benutzt .. " eingebaut, " .. (m.Besitz - m.Benutzt) .. " übrig)\n" .. grau(modul.Text)
		if zuFrueh then
			info ..= '\n<font color="#FFC878">Ab Level ' .. modul.AbLevel .. "</font>"
		end
		zeile(mk, info, modul.Preis .. " Gold", not zuFrueh and gold() >= modul.Preis, function()
			aktion("ModulKaufen", modul.Id, 1)
		end, modul.Farbe)
	end

	-- Hallenausbau: mehr Reihen zum Bauen
	local a = F.Ausbau
	local stufe = daten.Fabrik.Ausbau or 0
	local ausbau = karte(Color3.fromRGB(200, 120, 80))
	text(ausbau, "Halle ausbauen", 18)
	text(ausbau, "Freie Reihen:  <b>" .. GameConfig.fabrikTiefe(stufe) .. " / " .. F.Tiefe .. "</b>  (je " .. F.Breite .. " Felder)", 15)
	if stufe >= #a.Preise then
		text(ausbau, grau("Die ganze Halle gehört dir."), 14)
	else
		local preis = a.Preise[stufe + 1]
		local abLevel = a.AbLevel and a.AbLevel[stufe + 1]
		local zuFrueh = abLevel and (daten.Level or 1) < abLevel
		local info = "Ausbau " .. stufe + 1 .. "/" .. #a.Preise .. ":  +" .. a.ProStufe .. " Reihen im Süden der Halle"
		if zuFrueh then
			info ..= '\n<font color="#FFC878">Ab Level ' .. abLevel .. "</font>"
		end
		zeile(ausbau, info, preis .. " Gold", not zuFrueh and gold() >= preis, function()
			aktion("Ausbauen")
		end, Color3.fromRGB(200, 120, 80))
	end

	upgradesZeigen("Fabrik", "FabrikUpgrade")
end

----------------------------------------------------------------------
-- Anzeigen, öffnen, schließen
----------------------------------------------------------------------

local function zeigen()
	for _, kind in inhalt:GetChildren() do
		if not kind:IsA("UIListLayout") then
			kind:Destroy()
		end
	end
	reihenfolge = 0
	if not offen or not daten then
		return
	end
	if offen == "Arbeiterlager" then
		arbeiterlagerZeigen()
	else
		fabrikZeigen()
	end
end

local function schliessenJetzt()
	offen = nil
	fenster.Visible = false
end

schliessen.Activated:Connect(schliessenJetzt)

----------------------------------------------------------------------
-- Fenster "Während du weg warst..."
----------------------------------------------------------------------

local function zeitText(sekunden)
	local stunden = sekunden // 3600
	local minuten = (sekunden % 3600) // 60
	if stunden > 0 then
		return stunden .. " Std. " .. minuten .. " Min."
	end
	return math.max(1, minuten) .. " Minuten"
end

local function offlineZeigen(bericht)
	local rahmen = Instance.new("Frame")
	rahmen.Name = "WegGewesen"
	rahmen.AnchorPoint = Vector2.new(0.5, 0.5)
	rahmen.Position = UDim2.fromScale(0.5, 0.45)
	rahmen.Size = UDim2.fromOffset(400, 0)
	rahmen.AutomaticSize = Enum.AutomaticSize.Y
	rahmen.BackgroundColor3 = DUNKEL
	rahmen.Parent = oberflaeche
	ecken(rahmen, 14)
	local rand = Instance.new("UIStroke")
	rand.Color = Color3.fromRGB(240, 190, 40)
	rand.Thickness = 2
	rand.Parent = rahmen
	local abstand = Instance.new("UIPadding")
	abstand.PaddingTop = UDim.new(0, 14)
	abstand.PaddingBottom = UDim.new(0, 16)
	abstand.PaddingLeft = UDim.new(0, 18)
	abstand.PaddingRight = UDim.new(0, 18)
	abstand.Parent = rahmen
	neueListe(rahmen, 8)
	reihenfolge = 0

	text(rahmen, "Während du weg warst …", 24, Color3.fromRGB(255, 215, 90))
	text(rahmen, grau("haben deine Leute " .. zeitText(bericht.Sekunden) .. " lang gearbeitet."), 15)
	if bericht.Gehauen > 0 then
		text(rahmen, "⛏  <b>" .. bericht.Gehauen .. "</b> Steine gehauen (liegen im Steinlager)", 17)
	end
	if bericht.Getragen > 0 then
		text(rahmen, "🛒  <b>" .. bericht.Getragen .. "</b> Steine zur Fabrik gebracht", 17)
	end
	local ziegel = 0
	for _, n in bericht.Ziegel do
		ziegel += n
	end
	if ziegel > 0 then
		text(rahmen, "🧱  <b>" .. ziegel .. "</b> Ziegel in der Fabrik gemacht (hol sie an der Ziegelkiste ab)", 17)
	end
	if bericht.Gekappt then
		text(rahmen, grau("Mehr als " .. zeitText(GameConfig.Mitarbeiter.OfflineMaxSekunden) .. " arbeiten sie ohne dich nicht."), 14)
	end
	local ok = knopf(rahmen, "Super!", GRUEN, true, function()
		rahmen:Destroy()
	end)
	ok.Modal = true
end

oeffnenEvent.OnClientEvent:Connect(function(welches, bericht)
	if welches == "Offline" then
		if type(bericht) == "table" then
			offlineZeigen(bericht)
		end
		return
	end
	offen = welches
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	offenBei = wurzel and wurzel.Position
	fenster.Visible = true
	inhalt.CanvasPosition = Vector2.zero
	zeigen()
end)

datenEvent.OnClientEvent:Connect(function(neu)
	daten = neu
	if offen then
		local scroll = inhalt.CanvasPosition
		zeigen()
		inhalt.CanvasPosition = scroll
	end
end)

-- Gold ändert sich: Knöpfe neu färben
task.spawn(function()
	local stats = spieler:WaitForChild("leaderstats", 30)
	local g = stats and stats:WaitForChild("Gold", 30)
	if g then
		g.Changed:Connect(function()
			if offen then
				local scroll = inhalt.CanvasPosition
				zeigen()
				inhalt.CanvasPosition = scroll
			end
		end)
	end
end)

-- Weggehen oder Escape schließt das Fenster
task.spawn(function()
	while true do
		task.wait(0.5)
		if offen and offenBei then
			local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
			if not wurzel or (wurzel.Position - offenBei).Magnitude > 25 then
				schliessenJetzt()
			end
		end
	end
end)

UserInputService.InputBegan:Connect(function(eingabe, vomSpielBenutzt)
	if not vomSpielBenutzt and offen and eingabe.KeyCode == Enum.KeyCode.Escape then
		schliessenJetzt()
	end
end)

-- Taste K (Handy: Knopf "Fabrik"): Fabrik-Fenster überall öffnen und schließen.
-- Es bleibt offen, auch wenn man weiterläuft (offenBei = nil).
local function fensterUmschalten()
	if offen == "Fabrik" then
		schliessenJetzt()
		return
	end
	aktionEvent:FireServer("Daten")
	offen = "Fabrik"
	offenBei = nil
	fenster.Visible = true
	inhalt.CanvasPosition = Vector2.zero
	zeigen()
end

TouchSteuerung.knopf("FabrikFenster", {
	Text = "Fabrik",
	Taste = FENSTER_TASTE,
	Farbe = Color3.fromRGB(200, 120, 80),
	Reihenfolge = 45,
	Druecken = fensterUmschalten,
})

aktionEvent:FireServer("Daten")
