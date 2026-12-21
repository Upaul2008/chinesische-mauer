-- Rebirth (Client): das Fenster am Rebirth-Altar und die Anzeige deiner Verzauberung.
--
-- Was dieses Skript macht:
--   1. Drückst du am Altar neben der Mauer E, geht ein Fenster mit vier Reitern auf:
--        Rebirth      was du dafür brauchst (Mauer, eigene Ziegel, Gold), was zurückgesetzt wird,
--                     was bleibt, was du bekommst (vorher -> nachher) und was neu freigeschaltet wird
--        Rebirth-Weg  was jeder Rebirth freischaltet (Fähigkeiten, Werkzeuge, Upgrades, Steinbrüche)
--        Siegel-Laden Boni für Kaisersiegel, die jeden Rebirth überleben
--        Prestige     die große Stufe über dem Rebirth
--   2. Ist die Mauer lang genug, kannst du "Neu anfangen" klicken. Sonst ist der Knopf grau.
--      Vor Rebirth und Prestige kommt eine Sicherheitsabfrage ("Wirklich?"). Erst danach geht es los,
--      mit der großen Szene aus Verwandlung.client.luau.
--   3. Unten links steht, wie viele Rebirths du hast, wie viel mehr Gold deine verzauberten
--      Steine bringen, dein Prestige und deine Kaisersiegel.
--
-- Alle Zahlen schickt der Server (siehe src/server/Rebirth.server.luau). Er entscheidet auch,
-- was wirklich passiert.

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
local aktionEvent = remotesOrdner:WaitForChild(GameConfig.Remotes.RebirthAktion)

local DUNKEL = Color3.fromRGB(40, 35, 30)
local KARTE = Color3.fromRGB(58, 52, 46)
local HELL = Color3.fromRGB(235, 230, 220)
local GRAU = Color3.fromRGB(170, 160, 150)
local LILA = Color3.fromRGB(150, 80, 230)
local GOLD = Color3.fromRGB(255, 200, 60)
local ROT = Color3.fromRGB(255, 150, 130)
local GRUEN = Color3.fromRGB(150, 220, 150)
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
fenster.Name = "Fenster"
fenster.AnchorPoint = Vector2.new(0.5, 0.5)
fenster.Position = UDim2.fromScale(0.5, 0.5)
fenster.Size = UDim2.fromOffset(480, 0)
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
liste.Padding = UDim.new(0, 8)
liste.Parent = fenster

local function text(eltern, reihenfolge, groesse, farbe)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, 0)
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.Font = if groesse >= 20 then Enum.Font.GothamBold else Enum.Font.GothamMedium
	l.TextSize = groesse
	l.TextColor3 = farbe
	l.TextWrapped = true
	l.RichText = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.LayoutOrder = reihenfolge
	l.Parent = eltern
	return l
end

local function knopf(eltern, textInhalt, farbe)
	local k = Instance.new("TextButton")
	k.BackgroundColor3 = farbe
	k.Font = Enum.Font.GothamBold
	k.TextSize = 16
	k.TextColor3 = Color3.new(1, 1, 1)
	k.Text = textInhalt
	k.Parent = eltern
	ecken(k, 8)
	return k
end

local function knopfAn(k, an, farbe)
	k.Active = an
	k.AutoButtonColor = an
	k.BackgroundColor3 = if an then farbe else AUS
end

-- Kopfzeile: Titel und Siegel-Stand
local titel = text(fenster, 1, 24, HELL)
titel.Text = "Rebirth-Altar"
local stand = text(fenster, 2, 14, GRAU)

-- Reiter
local reiterLeiste = Instance.new("Frame")
reiterLeiste.BackgroundTransparency = 1
reiterLeiste.Size = UDim2.new(1, 0, 0, 34)
reiterLeiste.LayoutOrder = 3
reiterLeiste.Parent = fenster
local reiterListe = Instance.new("UIListLayout")
reiterListe.FillDirection = Enum.FillDirection.Horizontal
reiterListe.Padding = UDim.new(0, 6)
reiterListe.Parent = reiterLeiste

local seiten = {}
local reiterKnoepfe = {}
local aktiverReiter = "Rebirth"

local function neueSeite(name, beschriftung)
	local seite = Instance.new("Frame")
	seite.BackgroundTransparency = 1
	seite.Size = UDim2.new(1, 0, 0, 0)
	seite.AutomaticSize = Enum.AutomaticSize.Y
	seite.LayoutOrder = 4
	seite.Visible = false
	seite.Parent = fenster
	local l = Instance.new("UIListLayout")
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Padding = UDim.new(0, 6)
	l.Parent = seite
	seiten[name] = seite

	local k = knopf(reiterLeiste, beschriftung, KARTE)
	k.Size = UDim2.new(1 / 4, -5, 1, 0)
	k.TextSize = 15
	reiterKnoepfe[name] = k
	return seite
end

local function reiterZeigen(name)
	aktiverReiter = name
	for n, seite in seiten do
		seite.Visible = n == name
		reiterKnoepfe[n].BackgroundColor3 = if n == name then LILA else KARTE
	end
end

----------------------------------------------------------------------
-- Seite 1: Rebirth
----------------------------------------------------------------------

local rebirthSeite = neueSeite("Rebirth", "Rebirth")
local brauchst = text(rebirthSeite, 0, 15, HELL)
local bekommst = text(rebirthSeite, 1, 15, Color3.fromRGB(210, 170, 255))
local weg = text(rebirthSeite, 2, 14, ROT)
weg.Text = "<b>Wird zurückgesetzt:</b> Gold (die Opfergabe), Steine, Ziegel, Funde, Werkstatt, Werkzeuge, Upgrades, Mitarbeiter und die Mauer. Mit dem Skilltree-Reiter \"Erbe\" behältst du später einen Teil."
local bleibt = text(rebirthSeite, 3, 14, GRUEN)
bleibt.Text = "<b>Bleibt:</b> Skilltree mit allen Skillpunkten, Fahrzeuge, Steinbrüche, Fabrik und deine Siegel-Boni."
local hinweis = text(rebirthSeite, 4, 14, GRAU)

local rebirthKnoepfe = Instance.new("Frame")
rebirthKnoepfe.BackgroundTransparency = 1
rebirthKnoepfe.Size = UDim2.new(1, 0, 0, 44)
rebirthKnoepfe.LayoutOrder = 10
rebirthKnoepfe.Parent = rebirthSeite

local neuAnfangen = knopf(rebirthKnoepfe, "Neu anfangen", LILA)
neuAnfangen.Size = UDim2.new(0.6, -4, 1, 0)
neuAnfangen.TextSize = 18
local abbrechen = knopf(rebirthKnoepfe, "Lieber nicht", Color3.fromRGB(80, 70, 60))
abbrechen.Position = UDim2.fromScale(0.6, 0)
abbrechen.Size = UDim2.new(0.4, 0, 1, 0)
abbrechen.TextSize = 18
-- Modal = true: Solange das Fenster offen ist, ist die Maus frei
abbrechen.Modal = true

----------------------------------------------------------------------
-- Seite 1b: Rebirth-Weg (was jeder Rebirth freischaltet)
----------------------------------------------------------------------

local wegSeite = neueSeite("Weg", "Rebirth-Weg")
local wegInfo = text(wegSeite, 0, 14, GRAU)
wegInfo.Text = "Jeder Rebirth schaltet Neues frei. Damit bist du nach dem Neuanfang schneller wieder da, wo du vorher warst."
local wegListe = Instance.new("ScrollingFrame")
wegListe.BackgroundTransparency = 1
wegListe.BorderSizePixel = 0
wegListe.Size = UDim2.new(1, 0, 0, 300)
wegListe.CanvasSize = UDim2.new()
wegListe.AutomaticCanvasSize = Enum.AutomaticSize.Y
wegListe.ScrollBarThickness = 6
wegListe.LayoutOrder = 1
wegListe.Parent = wegSeite
local wegLayout = Instance.new("UIListLayout")
wegLayout.SortOrder = Enum.SortOrder.LayoutOrder
wegLayout.Padding = UDim.new(0, 6)
wegLayout.Parent = wegListe
local wegText = text(wegListe, 1, 14, HELL)
wegText.Size = UDim2.new(1, -10, 0, 0)

----------------------------------------------------------------------
-- Seite 2: Siegel-Laden
----------------------------------------------------------------------

local siegelSeite = neueSeite("Siegel", "Siegel-Laden")
local siegelInfo = text(siegelSeite, 0, 14, GRAU)
siegelInfo.Text = "Kaisersiegel bekommst du bei jedem Rebirth. Die Boni hier bleiben bei jedem Rebirth, nur ein Prestige setzt sie zurück."

local bonusZeilen = {} -- [BonusId] = { stufe = TextLabel, knopf = TextButton }
for nummer, bonus in GameConfig.SiegelBoni do
	local zeile = Instance.new("Frame")
	zeile.BackgroundColor3 = KARTE
	zeile.Size = UDim2.new(1, 0, 0, 46)
	zeile.LayoutOrder = nummer
	zeile.Parent = siegelSeite
	ecken(zeile, 8)

	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Position = UDim2.fromOffset(10, 4)
	name.Size = UDim2.new(1, -130, 0, 20)
	name.Font = Enum.Font.GothamBold
	name.TextSize = 15
	name.TextColor3 = HELL
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Text = bonus.Name
	name.Parent = zeile

	local beschreibung = Instance.new("TextLabel")
	beschreibung.BackgroundTransparency = 1
	beschreibung.Position = UDim2.fromOffset(10, 23)
	beschreibung.Size = UDim2.new(1, -130, 0, 18)
	beschreibung.Font = Enum.Font.GothamMedium
	beschreibung.TextSize = 12
	beschreibung.TextColor3 = GRAU
	beschreibung.TextXAlignment = Enum.TextXAlignment.Left
	beschreibung.TextTruncate = Enum.TextTruncate.AtEnd
	beschreibung.Parent = zeile

	local k = knopf(zeile, "", GOLD)
	k.AnchorPoint = Vector2.new(1, 0.5)
	k.Position = UDim2.new(1, -8, 0.5, 0)
	k.Size = UDim2.fromOffset(110, 32)
	k.TextSize = 14
	k.TextColor3 = DUNKEL
	k.Activated:Connect(function()
		if k.Active then
			aktionEvent:FireServer("SiegelKaufen", bonus.Id)
		end
	end)

	bonusZeilen[bonus.Id] = { beschreibung = beschreibung, knopf = k }
end

----------------------------------------------------------------------
-- Seite 3: Prestige
----------------------------------------------------------------------

local prestigeSeite = neueSeite("Prestige", "Prestige")
local prestigeBekommst = text(prestigeSeite, 1, 15, GOLD)
local prestigeWeg = text(prestigeSeite, 2, 14, ROT)
prestigeWeg.Text = "<b>Wird zurückgesetzt:</b> alles wie beim Rebirth, <b>dazu</b> deine Rebirths (die Verzauberung fängt neu an), Kaisersiegel und Siegel-Boni."
local prestigeBleibt = text(prestigeSeite, 3, 14, GRUEN)
prestigeBleibt.Text = "<b>Bleibt:</b> Skilltree mit allen Skillpunkten, Fahrzeuge, Steinbrüche und Fabrik."
local prestigeHinweis = text(prestigeSeite, 4, 14, GRAU)

local prestigeKnopf = knopf(prestigeSeite, "Prestige machen", GOLD)
prestigeKnopf.Size = UDim2.new(1, 0, 0, 44)
prestigeKnopf.LayoutOrder = 10
prestigeKnopf.TextSize = 18
prestigeKnopf.TextColor3 = DUNKEL

for name, k in reiterKnoepfe do
	k.Activated:Connect(function()
		reiterZeigen(name)
	end)
end

----------------------------------------------------------------------
-- Zahlen vom Server eintragen
----------------------------------------------------------------------

local info = nil

local function anzeigen(neu)
	info = neu
	local stufe = GameConfig.verzauberungsstufe(info.Rebirths)
	local stufeDanach = GameConfig.verzauberungsstufe(info.Rebirths + 1)
	local titelJetzt = GameConfig.prestigeTitel(info.Prestige)

	stand.Text = "Rebirths: " .. info.Rebirths .. "  ·  " .. stufe.Name
		.. (if titelJetzt then "  ·  ★" .. info.Prestige .. " " .. titelJetzt.Name else "")
		.. "  ·  Kaisersiegel: " .. info.Siegel

	-- Rebirth
	local gewinn = "<b>Du bekommst:</b>\n• Gold pro Ziegel: x" .. zahl(info.VerzJetzt) .. "  →  <b>x" .. zahl(info.VerzDanach) .. "</b>"
	if stufeDanach ~= stufe then
		gewinn ..= "  (" .. stufeDanach.Name .. "!)"
	end
	-- Kaiserlicher Segen: jeder Rebirth macht dich stärker (GameConfig.rebirthWirkung)
	local segen = GameConfig.rebirthWirkung(info.Rebirths + 1)
	gewinn ..= "\n• Kaiserlicher Segen: +" .. math.floor(segen.Tragkraft or 0) .. " Tragkraft, Werkstatt "
		.. math.floor(-(segen.ZeitProStein or 0) * 100 + 0.5) .. " % schneller, +" .. (segen.Laufen or 0) .. " Lauftempo"
	gewinn ..= "\n• " .. info.Punkte .. " Skillpunkte geschenkt"
	gewinn ..= "\n• " .. info.SiegelGewinn .. " Kaisersiegel"
	if info.StartGold > 0 then
		gewinn ..= "\n• " .. info.StartGold .. " Startgold (Siegel-Bonus)"
	end
	if #info.Freischaltungen > 0 then
		gewinn ..= "\n<b>Neu freigeschaltet:</b>"
		for _, eintrag in info.Freischaltungen do
			gewinn ..= "\n• " .. eintrag
		end
	end
	bekommst.Text = gewinn

	-- Was du für den Rebirth brauchst (grün = geschafft)
	local function zeile(ok, textInhalt)
		local f = if ok then "#96DC96" else "#FF9682"
		return '\n<font color="' .. f .. '">' .. (if ok then "✓ " else "✗ ") .. textInhalt .. "</font>"
	end
	brauchst.Text = "<b>Für Rebirth " .. (info.Rebirths + 1) .. " brauchst du:</b>"
		.. zeile(info.MauerOk, "Mauer: " .. info.Abschnitte .. " von " .. info.Ziel .. " Abschnitten fertig")
		.. zeile(info.ZiegelOk, "Selbst gesetzt: " .. math.min(info.Ziegel, info.ZielZiegel) .. " von " .. info.ZielZiegel .. " Ziegeln (seit dem letzten Rebirth)")
		.. zeile(info.GoldOk, "Opfergabe: " .. info.Preis .. " Gold (du hast " .. info.Gold .. ")")

	if info.Bereit then
		hinweis.Text = "Bereit für einen Neuanfang? Jeder Abschnitt mehr gibt " .. Einstellungen.SiegelProExtraAbschnitt
			.. " Siegel extra. Danach brauchst du: " .. info.NaechstesZiel .. " Abschnitte, " .. info.NaechstesZielZiegel
			.. " Ziegel und " .. info.NaechsterPreis .. " Gold."
	else
		hinweis.Text = "Jeder Rebirth braucht mehr, wirkt aber auch stärker."
	end

	-- Rebirth-Weg
	local weg = ""
	for _, stufe in info.Weg do
		local farbe = if stufe.Erreicht then "#96DC96" else (if stufe.Nummer == info.RebirthsGesamt + 1 then "#D2AAFF" else "#AAA096")
		weg ..= '<font color="' .. farbe .. '"><b>' .. stufe.Nummer .. ". Rebirth" .. (if stufe.Erreicht then " ✓" else "") .. "</b></font>"
		for _, eintrag in stufe.Liste do
			weg ..= "\n   • " .. eintrag
		end
		weg ..= "\n"
	end
	wegText.Text = weg
	knopfAn(neuAnfangen, info.Bereit, LILA)

	-- Siegel-Laden
	for _, bonus in GameConfig.SiegelBoni do
		local zeile = bonusZeilen[bonus.Id]
		local stufeBonus = info.Boni[bonus.Id] or 0
		zeile.beschreibung.Text = bonus.Text .. "  ·  Stufe " .. stufeBonus .. "/" .. bonus.MaxStufe
		if stufeBonus >= bonus.MaxStufe then
			zeile.knopf.Text = "Fertig"
			knopfAn(zeile.knopf, false, GOLD)
		else
			local preis = GameConfig.siegelPreis(bonus, stufeBonus)
			zeile.knopf.Text = preis .. " Siegel"
			knopfAn(zeile.knopf, info.Siegel >= preis, GOLD)
		end
	end

	-- Prestige
	local naechsterTitel = GameConfig.prestigeTitel(info.Prestige + 1)
	prestigeBekommst.Text = "<b>Prestige " .. (info.Prestige + 1) .. " gibt dir für immer:</b>"
		.. "\n• Titel <b>" .. naechsterTitel.Name .. "</b> über deinem Kopf und eine leuchtende Aura"
		.. "\n• Gold pro Ziegel startet bei <b>x" .. zahl(info.PrestigeVerzDanach) .. "</b> (jetzt x" .. zahl(info.VerzJetzt) .. "), jeder Rebirth legt wieder drauf"
		.. "\n• +" .. math.floor(info.PrestigeSiegelBonus * 100 + 0.5) .. " % Kaisersiegel bei jedem Rebirth"
		.. "\n• " .. GameConfig.Prestige.SkillpunkteProPrestige .. " Skillpunkte geschenkt"
	if info.PrestigeBereit then
		prestigeHinweis.Text = "Du hast " .. info.Rebirths .. " von " .. info.PrestigeZiel .. " Rebirths. Prestige ist bereit!"
	else
		prestigeHinweis.Text = "Du hast " .. info.Rebirths .. " von " .. info.PrestigeZiel .. " Rebirths. Noch "
			.. (info.PrestigeZiel - info.Rebirths) .. " Rebirths bis zum Prestige."
	end
	prestigeKnopf.Text = "Prestige machen"
	knopfAn(prestigeKnopf, info.PrestigeBereit, GOLD)
end

fensterEvent.OnClientEvent:Connect(function(neu)
	if type(neu) ~= "table" then
		return
	end
	local warZu = not fenster.Visible
	anzeigen(neu)
	if warZu then
		reiterZeigen("Rebirth")
	else
		reiterZeigen(aktiverReiter) -- nach einem Kauf auf derselben Seite bleiben
	end
	fenster.Visible = true
	UserInputService.MouseIconEnabled = true
end)

abbrechen.Activated:Connect(function()
	fenster.Visible = false
end)

----------------------------------------------------------------------
-- Sicherheitsabfrage vor Rebirth und Prestige
----------------------------------------------------------------------

local frageGui = Instance.new("ScreenGui")
frageGui.Name = "RebirthFrage"
frageGui.ResetOnSpawn = false
frageGui.IgnoreGuiInset = true
frageGui.DisplayOrder = 20
frageGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
frageGui.Enabled = false
frageGui.Parent = spieler.PlayerGui

-- Dunkler Hintergrund, der alle Klicks auf die Fenster dahinter abfängt
local abdunkeln = Instance.new("TextButton")
abdunkeln.Name = "Abdunkeln"
abdunkeln.Text = ""
abdunkeln.AutoButtonColor = false
abdunkeln.Modal = true
abdunkeln.BackgroundColor3 = Color3.fromRGB(20, 5, 35)
abdunkeln.BackgroundTransparency = 0.35
abdunkeln.Size = UDim2.fromScale(1, 1)
abdunkeln.Parent = frageGui

local frage = Instance.new("Frame")
frage.Name = "Frage"
frage.AnchorPoint = Vector2.new(0.5, 0.5)
frage.Position = UDim2.fromScale(0.5, 0.5)
frage.Size = UDim2.fromOffset(400, 0)
frage.AutomaticSize = Enum.AutomaticSize.Y
frage.BackgroundColor3 = DUNKEL
frage.Active = true
frage.ZIndex = 2
frage.Parent = frageGui
ecken(frage, 14)
TouchSteuerung.fensterAnpassen(frage)
local frageRand = Instance.new("UIStroke")
frageRand.Thickness = 3
frageRand.Color = LILA
frageRand.Parent = frage
innen:Clone().Parent = frage
local frageListe = Instance.new("UIListLayout")
frageListe.SortOrder = Enum.SortOrder.LayoutOrder
frageListe.Padding = UDim.new(0, 10)
frageListe.Parent = frage
local frageTitel = text(frage, 1, 24, HELL)
frageTitel.TextXAlignment = Enum.TextXAlignment.Center
local frageText = text(frage, 2, 15, HELL)
local frageKnoepfe = Instance.new("Frame")
frageKnoepfe.BackgroundTransparency = 1
frageKnoepfe.Size = UDim2.new(1, 0, 0, 48)
frageKnoepfe.LayoutOrder = 3
frageKnoepfe.Parent = frage
local neinKnopf = knopf(frageKnoepfe, "Nein, zurück", Color3.fromRGB(80, 70, 60))
neinKnopf.Size = UDim2.new(0.45, -4, 1, 0)
neinKnopf.TextSize = 17
local jaKnopf = knopf(frageKnoepfe, "Ja!", LILA)
jaKnopf.AnchorPoint = Vector2.new(1, 0)
jaKnopf.Position = UDim2.fromScale(1, 0)
jaKnopf.Size = UDim2.new(0.55, -4, 1, 0)
jaKnopf.TextSize = 17

local WARTEN = 1.5 -- so lange ist "Ja" noch gesperrt, damit ein Doppelklick nicht aus Versehen durchrutscht
local frageNummer = 0
local wennJa = nil

local function frageSchliessen()
	frageNummer += 1
	wennJa = nil
	frageGui.Enabled = false
end

local function fragen(ueberschrift, erklaerung, jaText, farbe, funktion)
	frageNummer += 1
	local nummer = frageNummer
	frageTitel.Text = ueberschrift
	frageText.Text = erklaerung
	frageRand.Color = farbe
	jaKnopf.TextColor3 = if farbe == GOLD then DUNKEL else Color3.new(1, 1, 1)
	wennJa = nil
	knopfAn(jaKnopf, false, farbe)
	frageGui.Enabled = true
	task.spawn(function()
		local bis = os.clock() + WARTEN
		while nummer == frageNummer and os.clock() < bis do
			jaKnopf.Text = jaText .. " (" .. math.ceil(bis - os.clock()) .. ")"
			task.wait(0.1)
		end
		if nummer == frageNummer then
			jaKnopf.Text = jaText
			knopfAn(jaKnopf, true, farbe)
			wennJa = funktion
		end
	end)
end

neinKnopf.Activated:Connect(frageSchliessen)
jaKnopf.Activated:Connect(function()
	local funktion = wennJa
	if funktion then
		frageSchliessen()
		fenster.Visible = false
		funktion()
	end
end)
fenster:GetPropertyChangedSignal("Visible"):Connect(function()
	if not fenster.Visible then
		frageSchliessen() -- weggelaufen: die Frage geht mit zu
	end
end)

neuAnfangen.Activated:Connect(function()
	if not (info and info.Bereit) then
		return
	end
	fragen(
		"Wirklich Rebirth " .. info.Rebirths + 1 .. "?",
		'<font color="#FF9682"><b>Weg sind dann:</b> dein ganzes Gold, Steine, Ziegel, Werkzeuge, Upgrades, Mitarbeiter und die Mauer.</font>'
			.. '\n\n<font color="#D2AAFF"><b>Dafür für immer stärker:</b> x' .. zahl(info.VerzDanach) .. " Gold pro Ziegel, +"
			.. info.Punkte .. " Skillpunkte, +" .. info.SiegelGewinn .. " Kaisersiegel.</font>"
			.. "\n\nDas kann man nicht rückgängig machen.",
		"Ja, Rebirth!",
		LILA,
		function()
			bestaetigenEvent:FireServer()
		end
	)
end)

prestigeKnopf.Activated:Connect(function()
	if not (info and info.PrestigeBereit) then
		return
	end
	local naechster = GameConfig.prestigeTitel(info.Prestige + 1)
	fragen(
		"Wirklich Prestige " .. info.Prestige + 1 .. "?",
		'<font color="#FF9682"><b>Weg ist dann:</b> alles wie beim Rebirth, dazu alle deine Rebirths, Kaisersiegel und Siegel-Boni.</font>'
			.. '\n\n<font color="#FFC83C"><b>Dafür für immer:</b> Titel „' .. naechster.Name .. "“, Aura, x" .. zahl(info.PrestigeVerzDanach)
			.. " Gold pro Ziegel und mehr Siegel bei jedem Rebirth.</font>"
			.. "\n\nDas kann man nicht rückgängig machen.",
		"Ja, Prestige!",
		GOLD,
		function()
			aktionEvent:FireServer("Prestige")
		end
	)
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
-- Anzeige unten links: Rebirths, Verzauberung, Prestige, Siegel (erst nach dem ersten Rebirth)
----------------------------------------------------------------------

local anzeige = Instance.new("TextLabel")
anzeige.AnchorPoint = Vector2.new(0, 1)
anzeige.Position = UDim2.new(0, 16, 1, -72)
anzeige.Size = UDim2.fromOffset(0, 26)
anzeige.AutomaticSize = Enum.AutomaticSize.X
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

local abstand = Instance.new("UIPadding")
abstand.PaddingLeft = UDim.new(0, 10)
abstand.PaddingRight = UDim.new(0, 10)
abstand.Parent = anzeige

local function anzeigeAktualisieren()
	local rebirths = spieler:GetAttribute("Rebirths") or 0
	local prestige = spieler:GetAttribute("Prestige") or 0
	local siegel = spieler:GetAttribute("Kaisersiegel") or 0
	anzeige.Visible = rebirths > 0 or prestige > 0 or siegel > 0
	local teile = {}
	local titelJetzt = GameConfig.prestigeTitel(prestige)
	if titelJetzt then
		table.insert(teile, "★" .. prestige .. " " .. titelJetzt.Name)
	end
	table.insert(teile, "Rebirth " .. rebirths)
	table.insert(teile, "x" .. zahl(spieler:GetAttribute("Verzauberung") or 1) .. " Gold")
	table.insert(teile, siegel .. " Siegel")
	anzeige.Text = table.concat(teile, "  ·  ")
	anzeige.BackgroundColor3 = if titelJetzt then titelJetzt.Farbe:Lerp(LILA, 0.5) else LILA
end

for _, name in { "Rebirths", "Verzauberung", "Prestige", "Kaisersiegel" } do
	spieler:GetAttributeChangedSignal(name):Connect(anzeigeAktualisieren)
end
anzeigeAktualisieren()
