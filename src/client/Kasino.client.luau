-- Kasino (Client): das Fenster für Spielautomat, Glücksrad und Münzwurf.
--
--   Spiele: Spielautomat, Glücksrad, Münzwurf, Roulette (Kessel und Kugel drehen sich am Tisch)
--   und Blackjack (Karten fliegen auf den Tisch, die Bank deckt auf).
--   1. Drückst du im Kasino an einem Automaten, Tisch oder am Glücksrad-Pult E ("Spielen"),
--      geht das Fenster für dieses Spiel auf.
--   2. Unten tippst du deinen Einsatz ein (oder nimmst einen Schnellknopf), beim Münzwurf
--      wählst du auch Kopf oder Zahl, und drückst "Spielen".
--   3. Der Server würfelt das Ergebnis aus. Hier drehen sich dann die Walzen, die Münze
--      oder das große Glücksrad an der Wand, und am Ende steht, was du gewonnen hast.
--   4. Außerdem blinken die Lämpchen am Kasino.
--
-- Was wirklich passiert (Gold abziehen, auswürfeln, auszahlen), entscheidet der Server
-- (siehe src/server/Kasino.server.luau). Die Regeln stehen in GameConfig.Kasino.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local K = GameConfig.Kasino
local spieler = Players.LocalPlayer

local remotesOrdner = ReplicatedStorage:WaitForChild("Remotes")
local oeffnenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.KasinoOeffnen)
local spielenEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.KasinoSpielen)
local ergebnisEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.KasinoErgebnis)

-- Farben wie in den Ladenfenstern, dazu Kasino-Rot
local DUNKEL = Color3.fromRGB(40, 25, 28)
local MITTEL = Color3.fromRGB(70, 40, 45)
local HELL = Color3.fromRGB(240, 230, 220)
local GRAU = Color3.fromRGB(190, 170, 165)
local GRUEN = Color3.fromRGB(90, 170, 90)
local GOLD = Color3.fromRGB(255, 200, 60)
local ROT = Color3.fromRGB(190, 40, 50)
local AUS = Color3.fromRGB(90, 80, 80)

local function goldWert()
	local leaderstats = spieler:FindFirstChild("leaderstats")
	local gold = leaderstats and leaderstats:FindFirstChild("Gold")
	return if gold then gold.Value else 0
end

-- 15000 -> "15.000"
local function goldText(betrag)
	local text = tostring(math.floor(betrag))
	local mitPunkten = text:reverse():gsub("(%d%d%d)", "%1."):reverse()
	return (mitPunkten:gsub("^%.", ""))
end

local function zahl(wert)
	local text = string.format("%.2f", wert):gsub("0+$", ""):gsub("%.$", "")
	return (text:gsub("%.", ","))
end

----------------------------------------------------------------------
-- Kleine Bau-Werkzeuge für die Oberfläche
----------------------------------------------------------------------

local function ecken(objekt, radius)
	local ecke = Instance.new("UICorner")
	ecke.CornerRadius = radius
	ecke.Parent = objekt
end

local function label(eltern, textGroesse, fett)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = if fett then Enum.Font.GothamBold else Enum.Font.GothamMedium
	l.TextSize = textGroesse
	l.TextColor3 = HELL
	l.Text = ""
	l.Parent = eltern
	return l
end

local function knopf(eltern, textGroesse, farbe)
	local k = Instance.new("TextButton")
	k.Font = Enum.Font.GothamBold
	k.TextSize = textGroesse
	k.TextColor3 = Color3.new(1, 1, 1)
	k.BackgroundColor3 = farbe or GRUEN
	k.AutoButtonColor = true
	k.Parent = eltern
	ecken(k, UDim.new(0, 8))
	return k
end

local function knopfAktiv(k, aktiv, farbe)
	k.Active = aktiv
	k.AutoButtonColor = aktiv
	k.BackgroundColor3 = if aktiv then farbe else AUS
	k.TextColor3 = if aktiv then Color3.new(1, 1, 1) else Color3.fromRGB(200, 190, 190)
end

----------------------------------------------------------------------
-- Das Fenster
----------------------------------------------------------------------

local BREITE = 480
local hoehe = 500 -- hängt vom Spiel ab (siehe anordnen)

local gui = Instance.new("ScreenGui")
gui.Name = "KasinoFenster"
gui.ResetOnSpawn = false
gui.Parent = spieler:WaitForChild("PlayerGui")

local fenster = Instance.new("Frame")
fenster.Name = "Fenster"
fenster.AnchorPoint = Vector2.new(0.5, 0.5)
fenster.Position = UDim2.fromScale(0.5, 0.5)
fenster.Size = UDim2.fromOffset(BREITE, hoehe)
fenster.BackgroundColor3 = DUNKEL
fenster.BackgroundTransparency = 0.05
fenster.Visible = false
fenster.Parent = gui
ecken(fenster, UDim.new(0, 12))
local rahmen = Instance.new("UIStroke")
rahmen.Color = GOLD
rahmen.Thickness = 2
rahmen.Parent = fenster

local skalierung = Instance.new("UIScale")
skalierung.Parent = fenster
local function anpassen()
	local bildschirm = workspace.CurrentCamera.ViewportSize
	skalierung.Scale = math.min(1, (bildschirm.X - 20) / BREITE, (bildschirm.Y - 60) / hoehe)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(anpassen)
anpassen()

local titel = label(fenster, 26, true)
titel.Position = UDim2.fromOffset(16, 10)
titel.Size = UDim2.new(1, -70, 0, 32)
titel.TextXAlignment = Enum.TextXAlignment.Left
titel.TextColor3 = GOLD
titel.Font = Enum.Font.Bangers

local schliessen = knopf(fenster, 18, Color3.fromRGB(90, 60, 60))
schliessen.AnchorPoint = Vector2.new(1, 0)
schliessen.Position = UDim2.new(1, -12, 0, 12)
schliessen.Size = UDim2.fromOffset(30, 30)
schliessen.Text = "X"
schliessen.Modal = true -- Maus frei, solange das Fenster offen ist

local info = label(fenster, 14, false)
info.Position = UDim2.fromOffset(16, 46)
info.Size = UDim2.new(1, -32, 0, 40)
info.TextWrapped = true
info.TextColor3 = GRAU
info.TextXAlignment = Enum.TextXAlignment.Left
info.TextYAlignment = Enum.TextYAlignment.Top

-- Spielfläche in der Mitte
local flaeche = Instance.new("Frame")
flaeche.Position = UDim2.fromOffset(16, 92)
flaeche.Size = UDim2.new(1, -32, 0, 190)
flaeche.BackgroundColor3 = MITTEL
flaeche.Parent = fenster
ecken(flaeche, UDim.new(0, 10))

-- Ergebnis-Zeile
local ergebnisText = label(fenster, 22, true)
ergebnisText.Position = UDim2.fromOffset(16, 288)
ergebnisText.Size = UDim2.new(1, -32, 0, 30)

-- Kopf oder Zahl (nur beim Münzwurf)
local wahlZeile = Instance.new("Frame")
wahlZeile.BackgroundTransparency = 1
wahlZeile.Position = UDim2.fromOffset(16, 322)
wahlZeile.Size = UDim2.new(1, -32, 0, 36)
wahlZeile.Parent = fenster

-- Einsatz-Knöpfe
local einsatzTitel = label(fenster, 14, true)
einsatzTitel.Position = UDim2.fromOffset(16, 364)
einsatzTitel.Size = UDim2.new(1, -32, 0, 18)
einsatzTitel.TextXAlignment = Enum.TextXAlignment.Left
einsatzTitel.Text = "Einsatz wählen (dein Gold: 0)"

local einsatzZeile = Instance.new("Frame")
einsatzZeile.BackgroundTransparency = 1
einsatzZeile.Position = UDim2.fromOffset(16, 386)
einsatzZeile.Size = UDim2.new(1, -32, 0, 34)
einsatzZeile.Parent = fenster
local einsatzLayout = Instance.new("UIListLayout")
einsatzLayout.FillDirection = Enum.FillDirection.Horizontal
einsatzLayout.Padding = UDim.new(0, 6)
einsatzLayout.Parent = einsatzZeile

local spielenKnopf = knopf(fenster, 22, ROT)
spielenKnopf.Position = UDim2.fromOffset(16, 432)
spielenKnopf.Size = UDim2.new(1, -32, 0, 52)
spielenKnopf.Text = "Spielen"

-- Blackjack: Ziehen, Halten, Verdoppeln (an der Stelle von Kopf/Zahl)
local bjZeile = Instance.new("Frame")
bjZeile.BackgroundTransparency = 1
bjZeile.Size = UDim2.new(1, -32, 0, 36)
bjZeile.Visible = false
bjZeile.Parent = fenster

-- Alles unter der Spielfläche rutscht nach unten, wenn die Spielfläche höher ist
local function anordnen(flaechenHoehe)
	flaeche.Size = UDim2.new(1, -32, 0, flaechenHoehe)
	local y = 92 + flaechenHoehe
	ergebnisText.Position = UDim2.fromOffset(16, y + 6)
	wahlZeile.Position = UDim2.fromOffset(16, y + 40)
	bjZeile.Position = UDim2.fromOffset(16, y + 40)
	einsatzTitel.Position = UDim2.fromOffset(16, y + 82)
	einsatzZeile.Position = UDim2.fromOffset(16, y + 104)
	spielenKnopf.Position = UDim2.fromOffset(16, y + 150)
	hoehe = y + 218
	fenster.Size = UDim2.fromOffset(BREITE, hoehe)
	anpassen()
end

----------------------------------------------------------------------
-- Zustand
----------------------------------------------------------------------

local aktuellesSpiel = nil -- "Automat", "Rad", "Muenze", "Roulette" oder "Blackjack"
local einsatz = K.MinEinsatz
local wahl = nil -- Münzwurf: "Kopf" oder "Zahl"
local wette = nil -- Roulette: z. B. "Rot", "D2" oder "Z17"
local bjAktiv = false -- läuft gerade eine Blackjack-Runde (man muss ziehen oder halten)?
local bjKarten = 0 -- so viele Karten hat man in der laufenden Blackjack-Runde
local laeuft = false
local laufNummer = 0
local aktualisieren -- kommt weiter unten

-- Einsatz: Eingabefeld (beliebige Zahl ab MinEinsatz bis zum eigenen Gold) und Schnellknöpfe
local einsatzFeld = Instance.new("TextBox")
einsatzFeld.Font = Enum.Font.GothamBold
einsatzFeld.TextSize = 16
einsatzFeld.TextColor3 = Color3.fromRGB(60, 30, 10)
einsatzFeld.BackgroundColor3 = GOLD
einsatzFeld.ClearTextOnFocus = false
einsatzFeld.PlaceholderText = "Einsatz"
einsatzFeld.PlaceholderColor3 = Color3.fromRGB(120, 80, 40)
einsatzFeld.Text = tostring(einsatz)
einsatzFeld.LayoutOrder = 0
einsatzFeld.Size = UDim2.new(0.3, -6, 1, 0)
einsatzFeld.Parent = einsatzZeile
ecken(einsatzFeld, UDim.new(0, 8))

local function einsatzSetzen(wert)
	if laeuft or bjAktiv then
		return
	end
	wert = math.floor(tonumber(wert) or 0)
	einsatz = math.max(K.MinEinsatz, wert)
	aktualisieren()
end

-- Was man tippt: nur Ziffern zählen ("1.000" oder "1 000" geht also auch)
einsatzFeld.FocusLost:Connect(function()
	local ziffern = string.gsub(einsatzFeld.Text, "%D", "")
	if ziffern == "" then
		einsatzSetzen(einsatz)
	else
		einsatzSetzen(tonumber(ziffern))
	end
end)

local schnellKnoepfe = {}
local function schnellKnopf(text, neuerEinsatz)
	local k = knopf(einsatzZeile, 13, MITTEL)
	k.LayoutOrder = #schnellKnoepfe + 1
	k.Text = text
	table.insert(schnellKnoepfe, k)
	k.Activated:Connect(function()
		einsatzSetzen(neuerEinsatz())
	end)
	return k
end
for _, betrag in K.Schnellwahl do
	schnellKnopf(goldText(betrag), function()
		return betrag
	end)
end
schnellKnopf("½", function()
	return einsatz / 2
end)
schnellKnopf("x2", function()
	return einsatz * 2
end)
schnellKnopf("Alles", function()
	return goldWert()
end)
for _, k in schnellKnoepfe do
	k.Size = UDim2.new(0.7 / #schnellKnoepfe, -6, 1, 0)
end

local wahlKnoepfe = {}
for i, seite in { "Kopf", "Zahl" } do
	local k = knopf(wahlZeile, 18, MITTEL)
	k.Position = UDim2.new((i - 1) * 0.5, if i == 2 then 4 else 0, 0, 0)
	k.Size = UDim2.new(0.5, -4, 1, 0)
	k.Text = seite
	wahlKnoepfe[seite] = k
	k.Activated:Connect(function()
		if not laeuft then
			wahl = seite
			aktualisieren()
		end
	end)
end

----------------------------------------------------------------------
-- Spielflächen: Münze, Walzen, Glücksrad-Hinweis
----------------------------------------------------------------------

-- Münze
local muenzFlaeche = Instance.new("Frame")
muenzFlaeche.BackgroundTransparency = 1
muenzFlaeche.Size = UDim2.fromScale(1, 1)
muenzFlaeche.Parent = flaeche

local muenze = Instance.new("TextLabel")
muenze.AnchorPoint = Vector2.new(0.5, 0.5)
muenze.Position = UDim2.fromScale(0.5, 0.5)
muenze.Size = UDim2.fromOffset(150, 150)
muenze.BackgroundColor3 = GOLD
muenze.Font = Enum.Font.Bangers
muenze.TextSize = 40
muenze.TextColor3 = Color3.fromRGB(120, 80, 20)
muenze.Text = "?"
muenze.Parent = muenzFlaeche
ecken(muenze, UDim.new(1, 0))
local muenzRand = Instance.new("UIStroke")
muenzRand.Color = Color3.fromRGB(180, 130, 30)
muenzRand.Thickness = 5
muenzRand.Parent = muenze

-- Spielautomat: drei Walzen
local automatFlaeche = Instance.new("Frame")
automatFlaeche.BackgroundTransparency = 1
automatFlaeche.Size = UDim2.fromScale(1, 1)
automatFlaeche.Parent = flaeche

local walzen = {}
for i = 1, 3 do
	local w = Instance.new("TextLabel")
	w.AnchorPoint = Vector2.new(0.5, 0)
	w.Position = UDim2.new(i * 0.25, 0, 0, 14)
	w.Size = UDim2.fromOffset(110, 110)
	w.BackgroundColor3 = K.Automat.Bilder[i].Farbe
	w.Font = Enum.Font.GothamBlack
	w.TextSize = 22
	w.TextColor3 = Color3.new(1, 1, 1)
	w.TextStrokeTransparency = 0.4
	w.Text = K.Automat.Bilder[i].Name
	w.Parent = automatFlaeche
	ecken(w, UDim.new(0, 10))
	walzen[i] = w
end

local gewinnTabelle = label(automatFlaeche, 12, false)
gewinnTabelle.Position = UDim2.fromOffset(10, 132)
gewinnTabelle.Size = UDim2.new(1, -20, 0, 52)
gewinnTabelle.TextWrapped = true
gewinnTabelle.TextColor3 = GRAU
do
	local teile = {}
	for _, bild in K.Automat.Bilder do
		table.insert(teile, bild.Name .. " x" .. bild.Dreier)
	end
	gewinnTabelle.Text = "3 gleiche: "
		.. table.concat(teile, ", ")
		.. "\n2 Drachen: x"
		.. K.Automat.ZweiDrachen
		.. "   2 gleiche: Einsatz zurück"
end

local function walzeZeigen(w, bild)
	w.Text = bild.Name
	w.BackgroundColor3 = bild.Farbe
end

local function bildVon(id)
	for _, bild in K.Automat.Bilder do
		if bild.Id == id then
			return bild
		end
	end
	return K.Automat.Bilder[1]
end

-- Glücksrad: Hinweis und Felder
local radFlaeche = Instance.new("Frame")
radFlaeche.BackgroundTransparency = 1
radFlaeche.Size = UDim2.fromScale(1, 1)
radFlaeche.Parent = flaeche

local radHinweis = label(radFlaeche, 18, true)
radHinweis.Position = UDim2.fromOffset(10, 20)
radHinweis.Size = UDim2.new(1, -20, 0, 60)
radHinweis.TextWrapped = true
radHinweis.Text = "Schau aufs große Glücksrad an der Wand!\nWo der rote Zeiger stehen bleibt, das gewinnst du."

local radFelder = label(radFlaeche, 14, false)
radFelder.Position = UDim2.fromOffset(10, 96)
radFelder.Size = UDim2.new(1, -20, 0, 80)
radFelder.TextWrapped = true
radFelder.TextColor3 = GRAU
do
	local anzahl = {}
	for _, wert in K.Rad.Felder do
		anzahl[wert] = (anzahl[wert] or 0) + 1
	end
	local werte = {}
	for wert in anzahl do
		table.insert(werte, wert)
	end
	table.sort(werte, function(a, b)
		return a > b
	end)
	local teile = {}
	for _, wert in werte do
		local name = if wert == 0 then "nichts" elseif wert == 1 then "Einsatz zurück" else "x" .. zahl(wert)
		table.insert(teile, anzahl[wert] .. " Feld" .. (if anzahl[wert] == 1 then "" else "er") .. ": " .. name)
	end
	radFelder.Text = table.concat(teile, "   ")
end

-- Roulette: das Wettfeld (0, die Zahlen 1 bis 36, Dutzende und einfache Chancen)
local rouletteFlaeche = Instance.new("Frame")
rouletteFlaeche.BackgroundTransparency = 1
rouletteFlaeche.Size = UDim2.fromScale(1, 1)
rouletteFlaeche.Parent = flaeche

local ROT_ZAHL = Color3.fromRGB(190, 30, 35)
local SCHWARZ_ZAHL = Color3.fromRGB(25, 25, 28)
local GRUEN_ZAHL = Color3.fromRGB(30, 140, 60)
local wettKnoepfe = {} -- [Wette] = Knopf

local function wettKnopf(name, text, farbe, x, y, b, h, groesse)
	local k = knopf(rouletteFlaeche, groesse or 13, farbe)
	k.Position = UDim2.fromOffset(x, y)
	k.Size = UDim2.fromOffset(b, h)
	k.Text = text
	ecken(k, UDim.new(0, 4))
	local strich = Instance.new("UIStroke")
	strich.Name = "Auswahl"
	strich.Color = GOLD
	strich.Thickness = 3
	strich.Enabled = false
	strich.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	strich.Parent = k
	wettKnoepfe[name] = k
	k.Activated:Connect(function()
		if not laeuft then
			wette = name
			aktualisieren()
		end
	end)
	return k
end

do
	local feld, abstand = 30, 2
	local links = 8 + feld + abstand
	wettKnopf("Z0", "0", GRUEN_ZAHL, 8, 8, feld, feld * 3 + abstand * 2)
	for spalte = 1, 12 do
		for reihe = 1, 3 do
			local z = (spalte - 1) * 3 + (4 - reihe)
			local farbe = if GameConfig.rouletteRot(z) then ROT_ZAHL else SCHWARZ_ZAHL
			wettKnopf("Z" .. z, tostring(z), farbe, links + (spalte - 1) * (feld + abstand), 8 + (reihe - 1) * (feld + abstand), feld, feld)
		end
	end
	local y = 8 + 3 * (feld + abstand) + 2
	local dutzendBreite = 4 * (feld + abstand) - abstand
	for d = 1, 3 do
		wettKnopf("D" .. d, (d - 1) * 12 + 1 .. "-" .. d * 12, MITTEL, links + (d - 1) * (dutzendBreite + abstand), y, dutzendBreite, 28)
	end
	y += 32
	local einfache = {
		{ "Niedrig", "1-18", MITTEL },
		{ "Gerade", "Gerade", MITTEL },
		{ "Rot", "Rot", ROT_ZAHL },
		{ "Schwarz", "Schwarz", SCHWARZ_ZAHL },
		{ "Ungerade", "Ungerade", MITTEL },
		{ "Hoch", "19-36", MITTEL },
	}
	local breite = (12 * (feld + abstand) - abstand - 5 * abstand) / 6
	for i, e in einfache do
		wettKnopf(e[1], e[2], e[3], links + (i - 1) * (breite + abstand), y, breite, 28, 12)
	end
	local hinweis = label(rouletteFlaeche, 12, false)
	hinweis.Position = UDim2.fromOffset(8, y + 32)
	hinweis.Size = UDim2.new(1, -16, 0, 16)
	hinweis.TextColor3 = GRAU
	hinweis.Text = "Zahl x" .. K.Roulette.Gewinne.Zahl .. "   Dutzend x" .. K.Roulette.Gewinne.Dutzend .. "   Rot, Schwarz, Gerade, Ungerade, 1-18, 19-36 x2"
end

local function wettName(w)
	if not w then
		return ""
	end
	local z = string.match(w, "^Z(%d+)$")
	if z then
		return "Zahl " .. z
	end
	local d = string.match(w, "^D(%d)$")
	if d then
		local n = tonumber(d)
		return (n - 1) * 12 + 1 .. "-" .. n * 12
	end
	if w == "Niedrig" then
		return "1-18"
	elseif w == "Hoch" then
		return "19-36"
	end
	return w
end

-- Blackjack: Karten der Bank oben, deine Karten unten
local bjFlaeche = Instance.new("Frame")
bjFlaeche.BackgroundColor3 = Color3.fromRGB(25, 95, 55)
bjFlaeche.Size = UDim2.fromScale(1, 1)
bjFlaeche.ClipsDescendants = true
bjFlaeche.Parent = flaeche
ecken(bjFlaeche, UDim.new(0, 10))

local bankText = label(bjFlaeche, 15, true)
bankText.Position = UDim2.fromOffset(12, 6)
bankText.Size = UDim2.fromOffset(300, 20)
bankText.TextXAlignment = Enum.TextXAlignment.Left
bankText.Text = "Bank"

local spielerText = label(bjFlaeche, 15, true)
spielerText.Position = UDim2.fromOffset(12, 124)
spielerText.Size = UDim2.fromOffset(300, 20)
spielerText.TextXAlignment = Enum.TextXAlignment.Left
spielerText.Text = "Du"

-- Der Kartenstapel oben rechts (von hier fliegen die Karten los)
local stapel = Instance.new("Frame")
stapel.AnchorPoint = Vector2.new(0.5, 0.5)
stapel.Position = UDim2.new(1, -40, 0, 60)
stapel.Size = UDim2.fromOffset(52, 74)
stapel.BackgroundColor3 = Color3.fromRGB(150, 25, 35)
stapel.Parent = bjFlaeche
ecken(stapel, UDim.new(0, 6))
local stapelRand = Instance.new("UIStroke")
stapelRand.Color = GOLD
stapelRand.Thickness = 2
stapelRand.Parent = stapel

local KARTE = Vector2.new(56, 80)
local FARBEN = { "♠", "♥", "♦", "♣" }
local bjKartenRahmen = { Bank = {}, Spieler = {} } -- die gezeigten Karten (Frames)

-- Eine Karte bauen: offen (mit Rang und Farbe) oder verdeckt (Rückseite)
local function karteBauen(k)
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = UDim2.fromOffset(KARTE.X, KARTE.Y)
	f.Position = stapel.Position
	f.Parent = bjFlaeche
	ecken(f, UDim.new(0, 6))
	local rand = Instance.new("UIStroke")
	rand.Thickness = 2
	rand.Parent = f
	local oben = label(f, 18, true)
	oben.Name = "Rang"
	oben.Position = UDim2.fromOffset(5, 2)
	oben.Size = UDim2.fromOffset(30, 20)
	oben.TextXAlignment = Enum.TextXAlignment.Left
	local mitte = label(f, 32, true)
	mitte.Name = "Farbe"
	mitte.Position = UDim2.fromOffset(0, 24)
	mitte.Size = UDim2.new(1, 0, 0, 40)
	local function zeigen(karte)
		if karte then
			f.BackgroundColor3 = Color3.new(1, 1, 1)
			rand.Color = Color3.fromRGB(180, 180, 180)
			local rot = karte.Farbe == 2 or karte.Farbe == 3
			local farbe = if rot then Color3.fromRGB(200, 30, 30) else Color3.fromRGB(20, 20, 20)
			oben.Text = karte.Rang
			oben.TextColor3 = farbe
			mitte.Text = FARBEN[karte.Farbe] or "?"
			mitte.TextColor3 = farbe
		else
			f.BackgroundColor3 = Color3.fromRGB(150, 25, 35)
			rand.Color = GOLD
			oben.Text = ""
			mitte.Text = "★"
			mitte.TextColor3 = GOLD
		end
	end
	zeigen(k)
	return f, zeigen
end

-- Wo liegt Karte Nummer i einer Reihe?
local function kartenPlatz(reihe, i)
	local y = if reihe == "Bank" then 72 else 190
	return UDim2.fromOffset(46 + (i - 1) * (KARTE.X * 0.75), y)
end

-- Eine Karte vom Stapel an ihren Platz fliegen lassen
local function karteAusteilen(reihe, karte)
	local liste = bjKartenRahmen[reihe]
	local f, zeigen = karteBauen(karte)
	f.ZIndex = #liste + 2
	for _, kind in f:GetChildren() do
		if kind:IsA("GuiObject") then
			kind.ZIndex = f.ZIndex
		end
	end
	f.Rotation = -25
	table.insert(liste, { Rahmen = f, Zeigen = zeigen })
	TweenService:Create(f, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = kartenPlatz(reihe, #liste),
		Rotation = math.random(-4, 4),
	}):Play()
	task.wait(0.32)
end

-- Eine verdeckte Karte umdrehen (schmal werden, Seite wechseln, wieder breit)
local function karteUmdrehen(eintrag, karte)
	local f = eintrag.Rahmen
	local zu = TweenService:Create(f, TweenInfo.new(0.15, Enum.EasingStyle.Sine), { Size = UDim2.fromOffset(2, KARTE.Y) })
	zu:Play()
	zu.Completed:Wait()
	eintrag.Zeigen(karte)
	local auf = TweenService:Create(f, TweenInfo.new(0.15, Enum.EasingStyle.Sine), { Size = UDim2.fromOffset(KARTE.X, KARTE.Y) })
	auf:Play()
	auf.Completed:Wait()
end

local function tischAbraeumen()
	for _, reihe in bjKartenRahmen do
		for _, eintrag in reihe do
			eintrag.Rahmen:Destroy()
		end
		table.clear(reihe)
	end
	bankText.Text = "Bank"
	spielerText.Text = "Du"
end

local function bjKnopf(i, text, farbe)
	local k = knopf(bjZeile, 16, farbe)
	k.Position = UDim2.new((i - 1) / 3, if i > 1 then 4 else 0, 0, 0)
	k.Size = UDim2.new(1 / 3, -4, 1, 0)
	k.Text = text
	return k
end
local ziehenKnopf = bjKnopf(1, "Karte ziehen", GRUEN)
local haltenKnopf = bjKnopf(2, "Halten", Color3.fromRGB(200, 140, 40))
local verdoppelnKnopf = bjKnopf(3, "Verdoppeln", Color3.fromRGB(120, 80, 190))

----------------------------------------------------------------------
-- Knöpfe aktualisieren
----------------------------------------------------------------------

function aktualisieren()
	if not aktuellesSpiel then
		return
	end
	local gold = goldWert()
	einsatzTitel.Text = "Einsatz eintippen, mindestens " .. K.MinEinsatz .. " (dein Gold: " .. goldText(gold) .. ")"
	local frei = not laeuft and not bjAktiv
	einsatzFeld.TextEditable = frei
	if not einsatzFeld:IsFocused() then
		einsatzFeld.Text = goldText(einsatz)
	end
	einsatzFeld.BackgroundColor3 = if gold >= einsatz then GOLD else Color3.fromRGB(230, 130, 110)
	for _, k in schnellKnoepfe do
		k.AutoButtonColor = frei
		k.BackgroundColor3 = if frei then MITTEL else AUS
	end
	for seite, k in wahlKnoepfe do
		k.BackgroundColor3 = if wahl == seite then GOLD else MITTEL
		k.TextColor3 = if wahl == seite then Color3.fromRGB(60, 30, 10) else Color3.new(1, 1, 1)
	end
	for name, k in wettKnoepfe do
		k.Auswahl.Enabled = name == wette
	end
	-- Blackjack-Knöpfe: nur während einer Runde
	local bjFrei = bjAktiv and not laeuft
	knopfAktiv(ziehenKnopf, bjFrei, GRUEN)
	knopfAktiv(haltenKnopf, bjFrei, Color3.fromRGB(200, 140, 40))
	knopfAktiv(verdoppelnKnopf, bjFrei and bjKarten == 2 and gold >= einsatz, Color3.fromRGB(120, 80, 190))

	local bereit = not laeuft
		and not bjAktiv
		and gold >= einsatz
		and (aktuellesSpiel ~= "Muenze" or wahl ~= nil)
		and (aktuellesSpiel ~= "Roulette" or wette ~= nil)
	knopfAktiv(spielenKnopf, bereit, ROT)
	if laeuft then
		spielenKnopf.Text = "..."
	elseif bjAktiv then
		spielenKnopf.Text = "Ziehen oder halten?"
	elseif aktuellesSpiel == "Muenze" and not wahl then
		spielenKnopf.Text = "Erst Kopf oder Zahl wählen"
	elseif aktuellesSpiel == "Roulette" and not wette then
		spielenKnopf.Text = "Erst auf ein Feld setzen"
	elseif gold < einsatz then
		spielenKnopf.Text = "Nicht genug Gold"
	else
		local wort = if aktuellesSpiel == "Rad"
			then "Drehen"
			elseif aktuellesSpiel == "Automat" then "Hebel ziehen"
			elseif aktuellesSpiel == "Roulette" then "Auf " .. wettName(wette) .. " setzen"
			elseif aktuellesSpiel == "Blackjack" then "Austeilen"
			else "Werfen"
		spielenKnopf.Text = wort .. " (" .. goldText(einsatz) .. " Gold)"
	end
end

task.spawn(function()
	local gold = spieler:WaitForChild("leaderstats"):WaitForChild("Gold")
	gold.Changed:Connect(aktualisieren)
end)

----------------------------------------------------------------------
-- Öffnen und Schließen
----------------------------------------------------------------------

local offenerPlatz = nil -- Automat, Tisch oder Pult, an dem das Fenster aufging

local function naechsterPlatz(spiel)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	local beste, bester = nil, math.huge
	for _, platz in CollectionService:GetTagged(GameConfig.Tags.Kasino) do
		if platz:GetAttribute("Spiel") == spiel then
			local abstand = if wurzel then (platz.Position - wurzel.Position).Magnitude else 0
			if abstand < bester then
				beste, bester = platz, abstand
			end
		end
	end
	return beste
end

local INFOS = {
	Automat = "Drei Walzen. Drei gleiche Bilder bringen viel Gold, drei Drachen sogar das Hundertfache!",
	Rad = "Das große Rad dreht sich. Bleibt der Zeiger auf einer Zahl stehen, bekommst du so viel mal deinen Einsatz.",
	Muenze = "Kopf oder Zahl? Richtig geraten gibt x" .. zahl(K.Muenze.Gewinn) .. " deines Einsatzes.",
	Roulette = "Klick ein Feld an und setz darauf. Dann rollt die Kugel im Kessel auf dem Tisch!",
	Blackjack = "Komm näher an 21 als die Bank, aber nicht drüber. Bilder zählen 10, das Ass 1 oder 11.",
}

local FLAECHEN_HOEHE = { Roulette = 200, Blackjack = 260 }

oeffnenEvent.OnClientEvent:Connect(function(spiel)
	if not K[spiel] then
		return
	end
	if aktuellesSpiel ~= spiel then
		ergebnisText.Text = ""
	end
	aktuellesSpiel = spiel
	titel.Text = K[spiel].Name
	info.Text = INFOS[spiel] .. "  Nur Spielgold, setz so viel du willst."
	muenzFlaeche.Visible = spiel == "Muenze"
	automatFlaeche.Visible = spiel == "Automat"
	radFlaeche.Visible = spiel == "Rad"
	rouletteFlaeche.Visible = spiel == "Roulette"
	bjFlaeche.Visible = spiel == "Blackjack"
	wahlZeile.Visible = spiel == "Muenze"
	bjZeile.Visible = spiel == "Blackjack"
	anordnen(FLAECHEN_HOEHE[spiel] or 190)
	if spiel == "Blackjack" then
		spielenEvent:FireServer("Blackjack", einsatz, "Zustand") -- läuft noch eine Runde?
	end
	offenerPlatz = naechsterPlatz(spiel)
	fenster.Visible = true
	UserInputService.MouseIconEnabled = true
	aktualisieren()
end)

schliessen.Activated:Connect(function()
	fenster.Visible = false
end)

RunService.RenderStepped:Connect(function()
	if not fenster.Visible then
		return
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	-- Wer weggeht, dem geht das Fenster von selbst zu
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if offenerPlatz and wurzel and (offenerPlatz.Position - wurzel.Position).Magnitude > 20 then
		fenster.Visible = false
	end
end)

----------------------------------------------------------------------
-- Animationen
----------------------------------------------------------------------

local function muenzeWerfen(ergebnis, dauer)
	local start = os.clock()
	local wuerfe = 7 -- so oft dreht sich die Münze pro Sekunde
	while os.clock() - start < dauer - 0.15 do
		local t = os.clock() - start
		local abbremsen = 1 - (t / dauer) * 0.6
		local phase = t * wuerfe * abbremsen
		muenze.Size = UDim2.fromOffset(math.max(6, 150 * math.abs(math.cos(phase * math.pi))), 150)
		muenze.Text = if math.floor(phase + 0.5) % 2 == 0 then "KOPF" else "ZAHL"
		task.wait()
	end
	muenze.Size = UDim2.fromOffset(150, 150)
	muenze.Text = string.upper(ergebnis.Seite)
end

local function automatDrehen(ergebnis, dauer)
	local start = os.clock()
	local stopp = { dauer * 0.45, dauer * 0.7, dauer * 0.95 }
	local bilder = K.Automat.Bilder
	local fertig = { false, false, false }
	while not fertig[3] do
		local t = os.clock() - start
		for i, w in walzen do
			if not fertig[i] then
				if t >= stopp[i] then
					fertig[i] = true
					walzeZeigen(w, bildVon(ergebnis.Walzen[i]))
				else
					walzeZeigen(w, bilder[math.random(1, #bilder)])
				end
			end
		end
		task.wait(0.06)
	end
end

-- Das große Rad an der Wand. Wir merken uns, wie es am Anfang stand und wie weit es schon gedreht ist.
local radStart = {} -- [Modell] = Drehpunkt am Anfang
local radWinkel = {} -- [Modell] = aktueller Winkel

local function naechstesRad()
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	local beste, bester = nil, math.huge
	for _, modell in CollectionService:GetTagged(GameConfig.Tags.KasinoRad) do
		if modell:IsA("Model") then
			if not radStart[modell] then
				radStart[modell] = modell:GetPivot()
				radWinkel[modell] = 0
			end
			local abstand = if wurzel then (modell:GetPivot().Position - wurzel.Position).Magnitude else 0
			if abstand < bester then
				beste, bester = modell, abstand
			end
		end
	end
	return beste
end

local function radDrehen(ergebnis, dauer)
	local rad = naechstesRad()
	if not rad then
		task.wait(dauer)
		return
	end
	local anzahl = #K.Rad.Felder
	local schritt = 2 * math.pi / anzahl
	-- Feld i liegt bei (i - 1) * schritt. Damit es oben beim Zeiger landet, muss das Rad
	-- um genau diesen Winkel gedreht sein (plus ein paar ganze Runden). Ein kleiner Zufall
	-- sorgt dafür, dass der Zeiger nicht immer genau in der Mitte des Felds steht.
	local zielFeld = (ergebnis.Feld - 1) * schritt + (math.random() - 0.5) * schritt * 0.6
	local vorher = radWinkel[rad]
	local bis = zielFeld - vorher
	bis = bis % (2 * math.pi)
	local ende = vorher + bis + 2 * math.pi * 4
	local start = os.clock()
	local zeit = dauer - 0.2
	while true do
		local u = math.min(1, (os.clock() - start) / zeit)
		local glatt = 1 - (1 - u) ^ 4 -- schnell anfangen, langsam ausrollen
		local winkel = vorher + (ende - vorher) * glatt
		rad:PivotTo(radStart[rad] * CFrame.Angles(0, 0, winkel))
		if u >= 1 then
			break
		end
		task.wait()
	end
	radWinkel[rad] = ende % (2 * math.pi)
end

-- Roulette: Der Kessel dreht sich, die Kugel rollt andersherum und fällt in ihr Fach
local rouletteStart = {} -- [Tisch] = Drehpunkt des Kessels am Anfang
local rouletteWinkel = {} -- [Tisch] = { Kessel = Winkel, Kugel = Winkel }

local function naechsterRouletteTisch()
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	local beste, bester = nil, math.huge
	for _, tisch in CollectionService:GetTagged(GameConfig.Tags.KasinoRoulette) do
		local kessel = tisch:FindFirstChild("Kessel")
		local kugel = tisch:FindFirstChild("Kugel")
		if kessel and kugel then
			if not rouletteStart[tisch] then
				local start = kessel:GetPivot()
				rouletteStart[tisch] = start
				local lokal = start:PointToObjectSpace(kugel.Position)
				rouletteWinkel[tisch] = { Kessel = 0, Kugel = math.atan2(lokal.X, lokal.Z) }
			end
			local abstand = if wurzel then (kessel:GetPivot().Position - wurzel.Position).Magnitude else 0
			if abstand < bester then
				beste, bester = tisch, abstand
			end
		end
	end
	return beste
end

local function rouletteDrehen(ergebnis, dauer)
	local tisch = naechsterRouletteTisch()
	if not tisch then
		task.wait(dauer)
		return
	end
	local kessel, kugel = tisch.Kessel, tisch.Kugel
	local start = rouletteStart[tisch]
	local w = rouletteWinkel[tisch]
	local radius = tisch:GetAttribute("KesselRadius") or 1.75
	local aussen = radius + 0.4 -- hier rollt die Kugel am Rand entlang
	local reihenfolge = K.Roulette.Kessel
	local fach = table.find(reihenfolge, ergebnis.Zahl) or 1
	local fachWinkel = (fach - 1) * 2 * math.pi / #reihenfolge

	local kesselVon = w.Kessel
	local kesselBis = kesselVon + 2 * math.pi * 2
	-- Wo das Fach am Ende steht; die Kugel läuft andersherum ein paar Runden dorthin
	local ziel = kesselBis + fachWinkel
	local kugelVon = w.Kugel
	local kugelBis = kugelVon - ((kugelVon - ziel) % (2 * math.pi)) - 2 * math.pi * 5

	local zeit = dauer - 0.3
	local anfang = os.clock()
	while true do
		local u = math.min(1, (os.clock() - anfang) / zeit)
		local kesselWinkel = kesselVon + (kesselBis - kesselVon) * (1 - (1 - u) ^ 3)
		local kugelWinkel = kugelVon + (kugelBis - kugelVon) * (1 - (1 - u) ^ 2.2)
		-- erst außen auf der Bahn, dann hüpft sie nach innen ins Fach
		local innen = math.clamp((u - 0.62) / 0.3, 0, 1)
		innen = innen * innen * (3 - 2 * innen)
		local r = aussen + (radius - aussen) * innen
		local huepfen = math.abs(math.sin(innen * math.pi * 3)) * 0.25 * (1 - innen)
		local hoehe = 0.15 + 0.12 * innen + huepfen
		kessel:PivotTo(start * CFrame.Angles(0, kesselWinkel, 0))
		kugel.CFrame = start * CFrame.new(r * math.sin(kugelWinkel), hoehe, r * math.cos(kugelWinkel))
		if u >= 1 then
			break
		end
		task.wait()
	end
	w.Kessel = kesselBis % (2 * math.pi)
	w.Kugel = kugelBis % (2 * math.pi)
	-- Kugel genau ins Fach legen
	local endWinkel = w.Kessel + fachWinkel
	kugel.CFrame = start * CFrame.new(radius * math.sin(endWinkel), 0.27, radius * math.cos(endWinkel))
	w.Kugel = endWinkel
end

-- Blackjack: Nachrichten vom Server nacheinander abspielen (Karten fliegen nacheinander)
local bjWarteschlange = {}
local bjLaeuftAb = false

local function punkteText(name, punkte, verdeckt)
	return name .. ": " .. punkte .. (if verdeckt then " + ?" else "")
end

local function bjAbspielen(d)
	-- Neue Runde? Dann den Tisch abräumen
	if #d.Spieler < #bjKartenRahmen.Spieler or (#d.Spieler == 2 and #bjKartenRahmen.Spieler == 2 and #bjKartenRahmen.Bank >= 2 and not bjAktiv) then
		tischAbraeumen()
	end
	if #bjKartenRahmen.Spieler == 0 then
		tischAbraeumen()
		ergebnisText.Text = ""
		-- Austeilen wie am echten Tisch: du, Bank, du, Bank (verdeckt)
		karteAusteilen("Spieler", d.Spieler[1])
		karteAusteilen("Bank", d.Bank[1])
		karteAusteilen("Spieler", d.Spieler[2])
		karteAusteilen("Bank", nil)
	end
	-- neue Karten für dich
	for i = #bjKartenRahmen.Spieler + 1, #d.Spieler do
		karteAusteilen("Spieler", d.Spieler[i])
	end
	spielerText.Text = punkteText("Du", d.SpielerPunkte)
	bankText.Text = punkteText("Bank", d.BankPunkte, d.Verdeckt)
	if d.Fertig then
		-- verdeckte Karte umdrehen, dann zieht die Bank
		local zweite = bjKartenRahmen.Bank[2]
		if zweite and d.Bank[2] then
			task.wait(0.25)
			karteUmdrehen(zweite, d.Bank[2])
		end
		for i = #bjKartenRahmen.Bank + 1, #d.Bank do
			task.wait(K.Blackjack.KartenZeit - 0.32)
			karteAusteilen("Bank", d.Bank[i])
		end
		bankText.Text = punkteText("Bank", d.BankPunkte)
		bjAktiv = false
		bjKarten = 0
		ergebnisText.TextColor3 = if d.Gewinn > d.Einsatz then GOLD elseif d.Gewinn > 0 then GRUEN else Color3.fromRGB(255, 120, 100)
		ergebnisText.Text = d.Text .. (if d.Gewinn > 0 then "  +" .. d.Gewinn .. " Gold" else "")
	else
		bjAktiv = true
		bjKarten = #d.Spieler
		einsatz = d.Einsatz
		ergebnisText.TextColor3 = GRAU
		ergebnisText.Text = "Einsatz " .. d.Einsatz .. " Gold. Ziehen oder halten?"
	end
end

local function bjEmpfangen(d)
	table.insert(bjWarteschlange, d)
	if bjLaeuftAb then
		return
	end
	bjLaeuftAb = true
	laeuft = true
	aktualisieren()
	while #bjWarteschlange > 0 do
		bjAbspielen(table.remove(bjWarteschlange, 1))
	end
	bjLaeuftAb = false
	laeuft = false
	aktualisieren()
end

local function bjAktion(aktion)
	if laeuft or not bjAktiv then
		return
	end
	laeuft = true
	aktualisieren()
	spielenEvent:FireServer("Blackjack", einsatz, aktion)
	task.delay(2, function()
		if laeuft and not bjLaeuftAb then
			laeuft = false
			aktualisieren()
		end
	end)
end
ziehenKnopf.Activated:Connect(function()
	bjAktion("Ziehen")
end)
haltenKnopf.Activated:Connect(function()
	bjAktion("Halten")
end)
verdoppelnKnopf.Activated:Connect(function()
	bjAktion("Verdoppeln")
end)

local function ergebnisZeigen(ergebnis)
	if ergebnis.Gewinn > ergebnis.Einsatz then
		ergebnisText.TextColor3 = GOLD
		ergebnisText.Text = "Gewonnen! +" .. ergebnis.Gewinn .. " Gold (x" .. zahl(ergebnis.Faktor) .. ")"
	elseif ergebnis.Gewinn == ergebnis.Einsatz then
		ergebnisText.TextColor3 = GRUEN
		ergebnisText.Text = "Einsatz zurück: " .. ergebnis.Gewinn .. " Gold"
	elseif ergebnis.Gewinn > 0 then
		ergebnisText.TextColor3 = GRAU
		ergebnisText.Text = "Etwas zurück: " .. ergebnis.Gewinn .. " Gold"
	else
		ergebnisText.TextColor3 = Color3.fromRGB(255, 120, 100)
		ergebnisText.Text = "Leider verloren."
	end
end

----------------------------------------------------------------------
-- Spielen
----------------------------------------------------------------------

spielenKnopf.Activated:Connect(function()
	if laeuft or not aktuellesSpiel or goldWert() < einsatz then
		return
	end
	if aktuellesSpiel == "Muenze" and not wahl then
		return
	end
	if aktuellesSpiel == "Roulette" and not wette then
		return
	end
	laeuft = true
	laufNummer += 1
	local meineNummer = laufNummer
	ergebnisText.Text = ""
	aktualisieren()
	local auswahl = if aktuellesSpiel == "Roulette" then wette elseif aktuellesSpiel == "Blackjack" then "Austeilen" else wahl
	spielenEvent:FireServer(aktuellesSpiel, einsatz, auswahl)
	-- Kommt keine Antwort (z. B. zu weit weg), wird der Knopf nach kurzer Zeit wieder frei
	task.delay(2, function()
		if laeuft and laufNummer == meineNummer and ergebnisText.Text == "" then
			laeuft = false
			aktualisieren()
		end
	end)
end)

ergebnisEvent.OnClientEvent:Connect(function(ergebnis)
	if type(ergebnis) ~= "table" then
		return
	end
	if ergebnis.Abgelehnt then
		laeuft = false
		aktualisieren()
		return
	end
	if ergebnis.Spiel == "Blackjack" then
		laufNummer += 1
		task.spawn(bjEmpfangen, ergebnis)
		return
	end
	laufNummer += 1 -- die Notbremse oben greift jetzt nicht mehr
	laeuft = true
	ergebnisText.TextColor3 = GRAU
	ergebnisText.Text = "..."
	aktualisieren()
	local dauer = K[ergebnis.Spiel].Dauer
	if ergebnis.Spiel == "Muenze" then
		muenzeWerfen(ergebnis, dauer)
	elseif ergebnis.Spiel == "Automat" then
		automatDrehen(ergebnis, dauer)
	elseif ergebnis.Spiel == "Rad" then
		radDrehen(ergebnis, dauer)
	elseif ergebnis.Spiel == "Roulette" then
		rouletteDrehen(ergebnis, dauer)
	end
	ergebnisZeigen(ergebnis)
	if ergebnis.Spiel == "Roulette" then
		local farbe = if ergebnis.Zahl == 0 then "Grün" elseif GameConfig.rouletteRot(ergebnis.Zahl) then "Rot" else "Schwarz"
		ergebnisText.Text = ergebnis.Zahl .. " " .. farbe .. "!  " .. ergebnisText.Text
	end
	laeuft = false
	aktualisieren()
end)

----------------------------------------------------------------------
-- Blinkende Lämpchen am Kasino
----------------------------------------------------------------------

local AN = Enum.Material.Neon
local AUS_MATERIAL = Enum.Material.SmoothPlastic

task.spawn(function()
	local phase = 0
	while true do
		task.wait(0.45)
		phase = 1 - phase
		local kamera = workspace.CurrentCamera
		local auge = kamera and kamera.CFrame.Position or Vector3.zero
		for _, lampe in CollectionService:GetTagged(GameConfig.Tags.KasinoLicht) do
			if lampe:IsA("BasePart") and (lampe.Position - auge).Magnitude < 250 then
				lampe.Material = if lampe:GetAttribute("Gruppe") == phase then AN else AUS_MATERIAL
			end
		end
	end
end)
