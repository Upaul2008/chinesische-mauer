-- Sounds (Client): Geräusche und Hintergrundmusik.
--
-- Welche Sounds es gibt und wie laut sie sind, steht in src/shared/SoundConfig.luau.
-- Dieses Skript hört nur zu, was im Spiel passiert, und spielt dann den passenden Sound.
-- Dafür muss kein anderes Skript etwas wissen, wir lauschen auf:
--   Attribute am Spieler   LetzterSchlag, LetzterWurf, Halten, Werkzeug (aus Abbau.client)
--                          WerkbankPhase (aus Verarbeitung.server), Rebirths
--   WerkstattZustand       LetzterTipp und Gehalten (die Minispiele in der Werkstatt)
--   Inventar               neue Steine, Funde, fertige Ziegel
--   leaderstats.Gold       mehr Gold = "kling", weniger Gold = du hast etwas gekauft
--   RemoteEvents           ZiegelGesetzt, LadenOeffnen, AbbauMeldung
--   Sitz                   sitzt du in einem Fahrzeug, brummt der Motor
--   Knöpfe                 jeder Knopf in jedem Fenster macht "klick"
--
-- Musik: je nach Gebiet (Steinbruch, Stadt, Mauer) eine eigene Liste, weich übergeblendet.
-- Rechts am Rand ist ein Lautsprecher-Knopf: Musik und Geräusche lauter, leiser oder aus.
--
-- Alles läuft nur auf deinem Computer (das Spiel ist für einen Spieler).

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local SoundConfig = require(ReplicatedStorage.Shared.SoundConfig)
local werkstatt = require(script.Parent.WerkstattZustand)

local spieler = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")

----------------------------------------------------------------------
-- Lautstärke-Gruppen: alle Musik in "Musik", alle Geräusche in "Effekte"
----------------------------------------------------------------------

local function gruppe(name, lautstaerke)
	local g = Instance.new("SoundGroup")
	g.Name = name
	g.Volume = lautstaerke
	g.Parent = SoundService
	return g
end
local musikGruppe = gruppe("Musik", SoundConfig.Start.Musik)
local effektGruppe = gruppe("Effekte", SoundConfig.Start.Effekte)

local einstellung = {
	Musik = { Lautstaerke = SoundConfig.Start.Musik, An = true, Gruppe = musikGruppe },
	Effekte = { Lautstaerke = SoundConfig.Start.Effekte, An = true, Gruppe = effektGruppe },
}

----------------------------------------------------------------------
-- Beim Start prüfen, welche Sounds laden. Was nicht lädt, wird durch "Ersatz" ersetzt
-- oder stumm geschaltet. In Studio steht das Ergebnis im Ausgabefenster.
----------------------------------------------------------------------

local kaputt = {} -- [Sound-Adresse] = true

local function idsVon(eintrag)
	return if type(eintrag.Id) == "table" then eintrag.Id else { eintrag.Id }
end

task.spawn(function()
	local pruefen = {}
	local namen = {} -- [Adresse] = Name in der Config
	local function merken(id, name)
		if id and id ~= "" and not namen[id] then
			namen[id] = name
			local s = Instance.new("Sound")
			s.SoundId = id
			table.insert(pruefen, s)
		end
	end
	for name, eintrag in SoundConfig.Effekte do
		for _, id in idsVon(eintrag) do
			merken(id, name)
		end
	end
	for gebiet, liste in SoundConfig.Musik do
		for _, lied in liste do
			merken(lied.Id, "Musik " .. gebiet .. ": " .. (lied.Name or ""))
		end
	end

	local gut, schlecht = 0, {}
	ContentProvider:PreloadAsync(pruefen, function(id, status)
		if status == Enum.AssetFetchStatus.Success then
			gut += 1
		else
			kaputt[id] = true
			table.insert(schlecht, (namen[id] or "?") .. " (" .. id .. ")")
		end
	end)
	if #schlecht == 0 then
		print(("[Sounds] Alle %d Sounds geladen."):format(gut))
	else
		warn(("[Sounds] %d Sounds geladen, %d NICHT: %s. Bitte in src/shared/SoundConfig.luau austauschen."):format(
			gut,
			#schlecht,
			table.concat(schlecht, ", ")
		))
	end
	for _, s in pruefen do
		s:Destroy()
	end
end)

----------------------------------------------------------------------
-- Einen Sound abspielen (2D, oder an einer Stelle in der Welt, dann klingt er von dort)
----------------------------------------------------------------------

local zuletzt = {} -- [Name] = os.clock(), damit derselbe Sound nicht 50-mal gleichzeitig klingt

local function adresseFuer(eintrag)
	local liste = {}
	for _, id in idsVon(eintrag) do
		if not kaputt[id] then
			table.insert(liste, id)
		end
	end
	if #liste > 0 then
		return liste[math.random(1, #liste)]
	end
	return eintrag.Ersatz
end

local function einzeln(eintrag, position, tonhoehe)
	local adresse = adresseFuer(eintrag)
	if not adresse then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = adresse
	s.Volume = eintrag.Lautstaerke or 0.5
	s.PlaybackSpeed = tonhoehe
	s.SoundGroup = effektGruppe

	local traeger
	if position then
		traeger = Instance.new("Part")
		traeger.Name = "SoundQuelle"
		traeger.Anchored = true
		traeger.CanCollide = false
		traeger.CanQuery = false
		traeger.CanTouch = false
		traeger.Transparency = 1
		traeger.Size = Vector3.new(0.2, 0.2, 0.2)
		traeger.Position = position
		traeger.Parent = workspace
		s.RollOffMinDistance = 10
		s.RollOffMaxDistance = 150
		s.Parent = traeger
	else
		s.Parent = SoundService
	end
	local aufraeumen = traeger or s
	s.Ended:Connect(function()
		aufraeumen:Destroy()
	end)
	s:Play()
	task.delay(15, function() -- falls "Ended" nie kommt (Sound lädt nicht)
		if aufraeumen.Parent then
			aufraeumen:Destroy()
		end
	end)
end

-- name = Eintrag aus SoundConfig.Effekte, position = Vector3 oder nil, extra = Tonhöhen-Faktor
local function spielen(name, position, extra)
	local eintrag = SoundConfig.Effekte[name]
	if not eintrag or not einstellung.Effekte.An then
		return
	end
	local jetzt = os.clock()
	if zuletzt[name] and jetzt - zuletzt[name] < 0.04 then
		return
	end
	zuletzt[name] = jetzt

	local streuung = eintrag.Streuung or 0
	local tonhoehe = (eintrag.Tonhoehe or 1) * (extra or 1) * (1 + (math.random() * 2 - 1) * streuung)
	if eintrag.Melodie then
		-- Mehrere Töne nacheinander, wie eine kleine Fanfare
		task.spawn(function()
			for _, ton in eintrag.Melodie do
				einzeln(eintrag, position, tonhoehe * ton)
				task.wait(0.08)
			end
		end)
	else
		einzeln(eintrag, position, tonhoehe)
	end
end

-- Dauer-Geräusch: wird jedes Bild aufgerufen und spielt den Sound alle "Wiederholen" Sekunden
local naechstesMal = {} -- [Name] = os.clock()
local function dauernd(name, position, extra, tempo)
	local eintrag = SoundConfig.Effekte[name]
	if not eintrag then
		return
	end
	local jetzt = os.clock()
	if jetzt < (naechstesMal[name] or 0) then
		return
	end
	naechstesMal[name] = jetzt + (eintrag.Wiederholen or 0.2) / (tempo or 1)
	spielen(name, position, extra)
end

-- Kurz nach dem Start (Spielstand wird geladen) und nach einem Rebirth (alles wird
-- zurückgesetzt) springen viele Zahlen auf einmal. Dafür wollen wir keine Sounds.
local ruhigBis = os.clock() + 5
local function ruhig()
	return os.clock() < ruhigBis
end

----------------------------------------------------------------------
-- Graben
----------------------------------------------------------------------

local function werkzeugArt()
	local werkzeug = GameConfig.werkzeug(spieler:GetAttribute("Werkzeug") or "")
	return if werkzeug then werkzeug.Art else "Faust"
end

-- Wann trifft das Werkzeug in der Animation auf den Stein? (siehe WerkzeugAnimation.client.luau)
local TREFFER_NACH = {
	Faust = 0.07,
	Schraubenzieher = 0.1,
	Schaufel = 0.1,
	Spitzhacke = 0.26,
}

spieler:GetAttributeChangedSignal("LetzterSchlag"):Connect(function()
	local art = werkzeugArt()
	if art == "Bohrer" or art == "Maschine" then
		return -- die rattern dauernd (siehe unten bei "Jedes Bild")
	end
	local punkt = spieler:GetAttribute("SchlagPunkt")
	task.delay(TREFFER_NACH[art] or 0.1, function()
		spielen(if SoundConfig.Effekte[art] then art else "Spitzhacke", if typeof(punkt) == "Vector3" then punkt else nil)
	end)
end)

spieler:GetAttributeChangedSignal("LetzterWurf"):Connect(function()
	spielen("DynamitWurf")
end)

remotes:WaitForChild(GameConfig.Remotes.AbbauMeldung).OnClientEvent:Connect(function(text)
	if type(text) == "string" and string.find(string.lower(text), "voll") then
		spielen("InventarVoll")
	end
end)

----------------------------------------------------------------------
-- Inventar: neue Steine, Funde, fertige Ziegel
----------------------------------------------------------------------

local function zahlBeobachten(wert, name)
	if not wert:IsA("IntValue") and not wert:IsA("NumberValue") then
		return
	end
	local vorher = wert.Value
	wert.Changed:Connect(function()
		local neu = wert.Value
		if neu > vorher and not ruhig() then
			spielen(name)
		end
		vorher = neu
	end)
end

local function ordnerBeobachten(ordner, name)
	for _, kind in ordner:GetChildren() do
		zahlBeobachten(kind, name)
	end
	ordner.ChildAdded:Connect(function(kind)
		zahlBeobachten(kind, name)
		if not ruhig() and (kind:IsA("IntValue") or kind:IsA("NumberValue")) and kind.Value > 0 then
			spielen(name) -- erster Stein / erster Fund dieser Art
		end
	end)
end

task.spawn(function()
	local inventar = spieler:WaitForChild("Inventar")
	for _, art in GameConfig.Steinarten do
		local wert = inventar:FindFirstChild(art.Id)
		if wert then
			zahlBeobachten(wert, "SteinAufgehoben")
		end
	end
	inventar.ChildAdded:Connect(function(kind)
		if GameConfig.steinart(kind.Name) then
			zahlBeobachten(kind, "SteinAufgehoben")
		end
	end)
	ordnerBeobachten(inventar:WaitForChild("Funde"), "Fund")
	ordnerBeobachten(inventar:WaitForChild("Ziegel"), "ZiegelAbholen")
end)

----------------------------------------------------------------------
-- Werkstatt
----------------------------------------------------------------------

local stationOrte = {} -- [Station-Id] = Position (die Werkstatt bewegt sich nicht)
local function stationPosition(id)
	if stationOrte[id] then
		return stationOrte[id]
	end
	for _, werkbank in game:GetService("CollectionService"):GetTagged(GameConfig.Tags.Werkbank) do
		if werkbank:GetAttribute("Station") == id then
			if werkbank:IsA("PVInstance") then
				stationOrte[id] = werkbank:GetPivot().Position
				return stationOrte[id]
			end
		end
	end
	return nil
end

local letztePhase = spieler:GetAttribute("WerkbankPhase")
spieler:GetAttributeChangedSignal("WerkbankPhase"):Connect(function()
	local alt, neu = letztePhase, spieler:GetAttribute("WerkbankPhase")
	letztePhase = neu
	if ruhig() then
		return
	end
	if alt == "Schmelzen" and neu == "Formen" then
		spielen("OfenFertig", stationPosition("Ofen"))
	elseif alt == "Formen" and neu == "Abkuehlen" then
		spielen("PresseFertig", stationPosition("Presse"))
		-- Der glühende Ziegel fliegt ins Becken (dauert ca. 0,9 s), dann platscht und zischt es
		task.delay(0.9, function()
			local becken = stationPosition("Kuehlbecken")
			spielen("Eintauchen", becken)
			spielen("Zischen", becken)
		end)
	elseif neu == "Verzaubert" or alt == "Verzaubert" then
		spielen("Verzaubern", stationPosition("Veredelung"))
	end
end)

----------------------------------------------------------------------
-- Mauer, Gold, Läden, Rebirth
----------------------------------------------------------------------

remotes:WaitForChild(GameConfig.Remotes.ZiegelGesetzt).OnClientEvent:Connect(function(position)
	spielen("ZiegelSetzen", if typeof(position) == "Vector3" then position else nil)
end)

remotes:WaitForChild(GameConfig.Remotes.LadenOeffnen).OnClientEvent:Connect(function()
	spielen("LadenTuer")
end)

-- Fahrzeug beladen und abladen: jeder fliegende Stein macht ein leises Klacken (siehe Fahrzeuge.server.luau)
task.spawn(function()
	local flug = remotes:WaitForChild(GameConfig.Fahren.RemoteFlug, 30)
	if flug then
		flug.OnClientEvent:Connect(function(start)
			spielen("SteinAufgehoben", if typeof(start) == "Vector3" then start else nil)
		end)
	end
end)

local abschnitteVorher = spieler:GetAttribute("MauerAbschnitte") or 0
spieler:GetAttributeChangedSignal("MauerAbschnitte"):Connect(function()
	local neu = spieler:GetAttribute("MauerAbschnitte") or 0
	if neu == abschnitteVorher + 1 and not ruhig() then -- (beim Laden springt die Zahl, das ist kein neuer Abschnitt)
		spielen("Abschnitt")
	end
	abschnitteVorher = neu
end)

-- Die große Szene bei Rebirth und Prestige (setzt Verwandlung.client.luau)
spieler:GetAttributeChangedSignal("VerwandlungTon"):Connect(function()
	local phase = spieler:GetAttribute("VerwandlungTon")
	ruhigBis = math.max(ruhigBis, os.clock() + 3) -- beim Zurücksetzen nicht "Gekauft!" klingeln lassen
	if phase == "Laden" then
		-- tiefes Rauschen, das immer höher und lauter wird
		for i = 0, 3 do
			task.delay(i * 1.15, function()
				if spieler:GetAttribute("VerwandlungTon") == "Laden" then
					spielen("VerwandlungLaden", nil, 1 + i * 0.35)
				end
			end)
		end
	elseif phase == "Blitz" then
		spielen("VerwandlungKnall")
		spielen("VerwandlungZischen")
		spielen("Rebirth")
	end
end)

local rebirthsVorher = spieler:GetAttribute("Rebirths") or 0
spieler:GetAttributeChangedSignal("Rebirths"):Connect(function()
	local neu = spieler:GetAttribute("Rebirths") or 0
	if neu > rebirthsVorher and not ruhig() and not spieler:GetAttribute("VerwandlungTon") then
		spielen("Rebirth")
		ruhigBis = os.clock() + 3 -- beim Zurücksetzen nicht "Gekauft!" klingeln lassen
	end
	rebirthsVorher = neu
end)

task.spawn(function()
	local gold = spieler:WaitForChild("leaderstats"):WaitForChild("Gold")
	local vorher = gold.Value
	local letztesGold = 0
	gold.Changed:Connect(function()
		local neu = gold.Value
		if not ruhig() then
			if neu > vorher then
				-- Bei "Alle setzen" kommt viel Gold auf einmal: höchstens 8-mal pro Sekunde klingeln
				if os.clock() - letztesGold > 0.12 then
					letztesGold = os.clock()
					spielen("Gold")
				end
			elseif neu < vorher then
				spielen("Kaufen")
			end
		end
		vorher = neu
	end)
end)

----------------------------------------------------------------------
-- Knöpfe: jeder Knopf in jedem Fenster macht "klick"
----------------------------------------------------------------------

local spielerGui = spieler:WaitForChild("PlayerGui")
local function knopf(objekt)
	if objekt:IsA("GuiButton") then
		objekt.Activated:Connect(function()
			spielen("Klick")
		end)
	end
end
for _, objekt in spielerGui:GetDescendants() do
	knopf(objekt)
end
spielerGui.DescendantAdded:Connect(knopf)

----------------------------------------------------------------------
-- Musik
----------------------------------------------------------------------

local MAUER_AB = GameConfig.Zonen.Mauer.Position.X - 150 -- ab hier hört man die Mauer-Musik
local STEINBRUCH_BIS = GameConfig.FlussX -- hinter dem Fluss beginnt der Steinbruch

local function gebietBei(position)
	if position.X < STEINBRUCH_BIS then
		return "Steinbruch"
	elseif position.X > MAUER_AB then
		return "Mauer"
	end
	return "Stadt"
end

local aktuellesGebiet = nil
local aktuellesLied = nil -- Sound
local liedNummer = {} -- [Gebiet] = welches Lied der Liste als Nächstes dran ist

local function ausblenden(s)
	if not s then
		return
	end
	local tween = TweenService:Create(s, TweenInfo.new(SoundConfig.UeberblendZeit), { Volume = 0 })
	tween.Completed:Connect(function()
		s:Destroy()
	end)
	tween:Play()
end

local liedStarten -- wird unten festgelegt (das nächste Lied startet, wenn eins zu Ende ist)

function liedStarten(gebiet)
	local liste = SoundConfig.Musik[gebiet]
	if not liste or #liste == 0 then
		return
	end
	-- Das nächste Lied in der Liste, kaputte überspringen
	local lied
	for _ = 1, #liste do
		local nummer = (liedNummer[gebiet] or 0) % #liste + 1
		liedNummer[gebiet] = nummer
		if not kaputt[liste[nummer].Id] then
			lied = liste[nummer]
			break
		end
	end
	if not lied then
		return
	end

	local s = Instance.new("Sound")
	s.Name = "Musik_" .. gebiet
	s.SoundId = lied.Id
	s.Volume = 0
	s.SoundGroup = musikGruppe
	s.Parent = SoundService
	s:Play()
	TweenService:Create(s, TweenInfo.new(SoundConfig.UeberblendZeit), { Volume = lied.Lautstaerke or 0.5 }):Play()
	aktuellesLied = s
	s.Ended:Connect(function()
		if aktuellesLied == s and aktuellesGebiet == gebiet then
			s:Destroy()
			task.wait(1.5) -- kurze Pause zwischen zwei Liedern
			if aktuellesGebiet == gebiet and aktuellesLied == s then
				liedStarten(gebiet)
			end
		end
	end)
end

local function gebietPruefen()
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return
	end
	local gebiet = gebietBei(wurzel.Position)
	if gebiet ~= aktuellesGebiet then
		aktuellesGebiet = gebiet
		ausblenden(aktuellesLied)
		aktuellesLied = nil
		liedStarten(gebiet)
	end
end

task.spawn(function()
	task.wait(2) -- erst kurz laden lassen
	while true do
		gebietPruefen()
		task.wait(1)
	end
end)

----------------------------------------------------------------------
-- Jedes Bild: Dauer-Geräusche (Bohrer, Maschine, Presse, Schleifrad, Motor, Blasebalg)
----------------------------------------------------------------------

local BOHR_NACHLAUF = 0.25 -- wie in WerkzeugAnimation.client.luau
local letzterTipp = werkstatt.LetzterTipp
local sitzVorher = nil
local werkstattMitte = GameConfig.Zonen.Verarbeitung.Position

RunService.Heartbeat:Connect(function()
	-- Bohrer und Grabmaschine rattern, solange du gedrückt hältst
	local art = werkzeugArt()
	if art == "Bohrer" or art == "Maschine" then
		local letzter = spieler:GetAttribute("LetzterSchlag") or 0
		if spieler:GetAttribute("Halten") == true and os.clock() - letzter < BOHR_NACHLAUF then
			local punkt = spieler:GetAttribute("SchlagPunkt")
			dauernd(art, if typeof(punkt) == "Vector3" then punkt else nil)
		end
	end

	-- Werkstatt: Blasebalg bei jedem Tipp, Presse solange gedrückt, Schleifrad beim Polieren
	if werkstatt.LetzterTipp ~= letzterTipp then
		letzterTipp = werkstatt.LetzterTipp
		spielen("Blasebalg", stationPosition("Ofen"))
	end
	local phase = spieler:GetAttribute("WerkbankPhase")
	if phase == "Formen" and werkstatt.Gehalten then
		dauernd("PresseDruecken", stationPosition("Presse"))
	end
	if phase == "Poliert" then
		local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
		if wurzel and (wurzel.Position - werkstattMitte).Magnitude < 120 then
			dauernd("Polieren", stationPosition("Veredelung"))
		end
	end

	-- Fahrzeug: Einsteigen und Motor (schneller und höher, je schneller du fährst)
	local humanoid = spieler.Character and spieler.Character:FindFirstChildOfClass("Humanoid")
	local sitz = humanoid and humanoid.SeatPart
	if sitz and not sitz:IsA("VehicleSeat") then
		sitz = nil
	end
	if sitz ~= sitzVorher then
		sitzVorher = sitz
		if sitz then
			spielen("Einsteigen")
		end
	end
	if sitz then
		local tempo = sitz.AssemblyLinearVelocity.Magnitude
		local anteil = math.clamp(tempo / 60, 0, 1)
		dauernd("Motor", nil, 1 + anteil, 1 + anteil * 1.5)
	end
end)

----------------------------------------------------------------------
-- Lautsprecher-Knopf rechts: Musik und Geräusche einstellen
----------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "SoundEinstellungen"
gui.ResetOnSpawn = false
gui.Parent = spielerGui

local DUNKEL = Color3.fromRGB(35, 30, 25)
local HELL = Color3.fromRGB(245, 235, 215)

local function ecken(objekt, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = objekt
end

local lautsprecher = Instance.new("TextButton")
lautsprecher.Name = "Lautsprecher"
lautsprecher.AnchorPoint = Vector2.new(1, 0.5)
lautsprecher.Position = UDim2.new(1, -10, 0.5, 0)
lautsprecher.Size = UDim2.fromOffset(44, 44)
lautsprecher.BackgroundColor3 = DUNKEL
lautsprecher.BackgroundTransparency = 0.2
lautsprecher.Text = "🔊"
lautsprecher.TextScaled = true
lautsprecher.Font = Enum.Font.GothamBold
lautsprecher.TextColor3 = HELL
lautsprecher.Parent = gui
ecken(lautsprecher, 22)

local fenster = Instance.new("Frame")
fenster.Name = "Fenster"
fenster.AnchorPoint = Vector2.new(1, 0.5)
fenster.Position = UDim2.new(1, -62, 0.5, 0)
fenster.Size = UDim2.fromOffset(250, 104)
fenster.BackgroundColor3 = DUNKEL
fenster.BackgroundTransparency = 0.1
fenster.Visible = false
fenster.Parent = gui
ecken(fenster, 10)

local function aktualisieren()
	for _, e in einstellung do
		e.Gruppe.Volume = if e.An then e.Lautstaerke else 0
	end
	local allesAus = not einstellung.Musik.An and not einstellung.Effekte.An
	lautsprecher.Text = if allesAus then "🔇" else "🔊"
end

local function zeile(art, beschriftung, y)
	local e = einstellung[art]

	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Position = UDim2.fromOffset(12, y)
	name.Size = UDim2.fromOffset(70, 36)
	name.Font = Enum.Font.GothamBold
	name.TextSize = 16
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextColor3 = HELL
	name.Text = beschriftung
	name.Parent = fenster

	local function kleinerKnopf(text, x, breite)
		local k = Instance.new("TextButton")
		k.Position = UDim2.fromOffset(x, y + 3)
		k.Size = UDim2.fromOffset(breite or 30, 30)
		k.BackgroundColor3 = Color3.fromRGB(90, 70, 50)
		k.Font = Enum.Font.GothamBold
		k.TextSize = 18
		k.TextColor3 = HELL
		k.Text = text
		k.Parent = fenster
		ecken(k, 6)
		return k
	end

	local leiser = kleinerKnopf("–", 82)
	local wert = Instance.new("TextLabel")
	wert.BackgroundTransparency = 1
	wert.Position = UDim2.fromOffset(112, y)
	wert.Size = UDim2.fromOffset(46, 36)
	wert.Font = Enum.Font.GothamBold
	wert.TextSize = 16
	wert.TextColor3 = HELL
	wert.Parent = fenster
	local lauter = kleinerKnopf("+", 158)
	local anAus = kleinerKnopf("", 194, 46)

	local function zeigen()
		wert.Text = math.floor(e.Lautstaerke * 100 + 0.5) .. " %"
		anAus.Text = if e.An then "An" else "Aus"
		anAus.BackgroundColor3 = if e.An then Color3.fromRGB(70, 140, 60) else Color3.fromRGB(140, 60, 50)
		aktualisieren()
	end
	leiser.Activated:Connect(function()
		e.Lautstaerke = math.max(0, e.Lautstaerke - 0.1)
		zeigen()
	end)
	lauter.Activated:Connect(function()
		e.Lautstaerke = math.min(1, e.Lautstaerke + 0.1)
		zeigen()
	end)
	anAus.Activated:Connect(function()
		e.An = not e.An
		zeigen()
	end)
	zeigen()
end

zeile("Musik", "Musik", 12)
zeile("Effekte", "Geräusche", 56)

lautsprecher.Activated:Connect(function()
	fenster.Visible = not fenster.Visible
end)
