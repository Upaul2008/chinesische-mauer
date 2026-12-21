-- Rebirth und Prestige: Neu anfangen, wenn die Mauer lang genug ist, und dafür stärker werden.
--
-- REBIRTH
--   Die Mauer ist endlos. Für den Rebirth braucht man drei Dinge (alle werden mit jedem Rebirth mehr):
--     1. genug fertige Abschnitte an der Mauer (GameConfig.rebirthZiel),
--     2. genug Ziegel, die man seit dem letzten Rebirth SELBST gesetzt hat (GameConfig.rebirthZiegel),
--     3. genug Gold für die Opfergabe am Altar (GameConfig.rebirthPreis), die beim Rebirth bezahlt wird.
--   Dafür wirkt jeder Rebirth stärker als der davor und schaltet Neues frei
--   (GameConfig.rebirthFreischaltungen: Skilltree-Reiter, Fähigkeiten, Werkzeuge, Upgrades, Steinbrüche).
--   Zurückgesetzt: Gold, Steine, Ziegel, Funde, Werkstatt, Werkzeuge, Upgrades, Mitarbeiter, Mauer.
--   Es bleiben: Skilltree mit Skillpunkten, Fahrzeuge, Steinbrüche, Fabrik, Siegel-Boni.
--   Dafür gibt es: verzauberte Steine (mehr Gold pro Ziegel), Skillpunkte und Kaisersiegel.
--   Wer mehr Abschnitte baut als nötig, bekommt mehr Kaisersiegel.
--
-- SIEGEL-LADEN
--   Mit Kaisersiegeln kauft man am Altar Boni (GameConfig.SiegelBoni), die jeden Rebirth überleben.
--
-- PRESTIGE
--   Nach genug Rebirths (GameConfig.prestigeZiel) kann man Prestige machen. Das setzt zusätzlich
--   die Rebirths, die Kaisersiegel und die Siegel-Boni zurück. Dafür gibt es für immer einen großen
--   Gold-Bonus, mehr Siegel pro Rebirth, Skillpunkte, einen Titel über dem Kopf und eine Aura.
--
-- Ablauf:
--   1. Neben der Mauer steht ein Rebirth-Altar mit einer lila Kugel.
--   2. Drückst du dort E, schickt der Server alle Zahlen an den Client (infoFuer), und der zeigt
--      ein Fenster mit drei Reitern: Rebirth, Siegel-Laden, Prestige.
--   3. "Neu anfangen" schickt "RebirthBestaetigen", Käufe und Prestige gehen über "RebirthAktion".
--   4. Der Server prüft alles und startet die große Szene (verwandeln). Mitten im Blitz prüft er noch
--      einmal, setzt zurück und speichert sofort (DataStore hört auf
--      Fortschritt.RebirthPassiert).
--
-- Einstellungen: GameConfig.Rebirth, GameConfig.SiegelBoni, GameConfig.Prestige

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Pruefen = require(ReplicatedStorage.Shared.Pruefen)
local Bremse = require(script.Parent.Bremse)
local BauHelfer = require(script.Parent.BauHelfer)
local Fortschritt = require(script.Parent.Fortschritt)
local MauerSlots = require(script.Parent.MauerSlots)

local Einstellungen = GameConfig.Rebirth
local LILA = Color3.fromRGB(170, 90, 255)

----------------------------------------------------------------------
-- RemoteEvents
----------------------------------------------------------------------

local remotesOrdner = ReplicatedStorage:FindFirstChild("Remotes")
if not remotesOrdner then
	remotesOrdner = Instance.new("Folder")
	remotesOrdner.Name = "Remotes"
	remotesOrdner.Parent = ReplicatedStorage
end

local function neuesRemoteEvent(name)
	local event = remotesOrdner:FindFirstChild(name)
	if not event then
		event = Instance.new("RemoteEvent")
		event.Name = name
		event.Parent = remotesOrdner
	end
	return event
end

local fensterEvent = neuesRemoteEvent(GameConfig.Remotes.RebirthFenster)
local bestaetigenEvent = neuesRemoteEvent(GameConfig.Remotes.RebirthBestaetigen)
local aktionEvent = neuesRemoteEvent(GameConfig.Remotes.RebirthAktion)
local verwandlungEvent = neuesRemoteEvent(GameConfig.Remotes.Verwandlung)
local meldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung)

local function meldung(spieler, text)
	meldungEvent:FireClient(spieler, text)
end

----------------------------------------------------------------------
-- Der Altar
----------------------------------------------------------------------

local ordner = BauHelfer.neuerOrdner("RebirthAltar", workspace)
local p = Einstellungen.AltarPosition

BauHelfer.neuesTeil("Sockel", Vector3.new(10, 1, 10), p + Vector3.new(0, 0.5, 0), Color3.fromRGB(110, 105, 100), Enum.Material.Slate, ordner)
BauHelfer.neuesTeil("Stufe", Vector3.new(7, 1, 7), p + Vector3.new(0, 1.5, 0), Color3.fromRGB(130, 125, 118), Enum.Material.Slate, ordner)
local saeule = BauHelfer.neuesTeil("Saeule", Vector3.new(2.5, 4, 2.5), p + Vector3.new(0, 4, 0), Color3.fromRGB(150, 145, 135), Enum.Material.Marble, ordner)

local kugel = BauHelfer.neuesTeil("Kugel", Vector3.new(3, 3, 3), p + Vector3.new(0, 7.6, 0), LILA, Enum.Material.Neon, ordner)
kugel.Shape = Enum.PartType.Ball
kugel.CanCollide = false

local licht = Instance.new("PointLight")
licht.Color = LILA
licht.Range = 14
licht.Brightness = 2
licht.Parent = kugel

local funkeln = Instance.new("ParticleEmitter")
funkeln.Color = ColorSequence.new(LILA, Color3.new(1, 1, 1))
funkeln.LightEmission = 1
funkeln.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
funkeln.Lifetime = NumberRange.new(1, 2)
funkeln.Speed = NumberRange.new(1, 3)
funkeln.SpreadAngle = Vector2.new(180, 180)
funkeln.Rate = 8
funkeln.Parent = kugel

BauHelfer.neuesSchild("Rebirth", p + Vector3.new(0, 12, 0), ordner)

-- Die Kugel schwebt langsam auf und ab
task.spawn(function()
	local start = kugel.Position
	while kugel.Parent do
		kugel.Position = start + Vector3.new(0, math.sin(os.clock() * 1.5) * 0.4, 0)
		task.wait(0.05)
	end
end)

local prompt = Instance.new("ProximityPrompt")
prompt.Name = "Rebirth"
prompt.ActionText = "Rebirth ansehen"
prompt.ObjectText = "Rebirth-Altar"
prompt.KeyboardKeyCode = Enum.KeyCode.E
prompt.MaxActivationDistance = 10
prompt.RequiresLineOfSight = false
prompt.Parent = saeule

local function amAltar(spieler)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	return wurzel ~= nil and (wurzel.Position - saeule.Position).Magnitude <= 16
end

local function zielFuer(spieler)
	return GameConfig.rebirthZiel(spieler:GetAttribute("Rebirths") or 0)
end

local function testOhneBedingungen()
	return RunService:IsStudio() and GameConfig.Test.RebirthOhneMauer -- zum Testen in Studio (siehe GameConfig.Test)
end

local function goldVon(spieler)
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	return gold
end

-- Die drei Bedingungen einzeln: Mauer, eigene Ziegel, Gold
local function bedingungen(spieler)
	local rebirths = spieler:GetAttribute("Rebirths") or 0
	local gold = goldVon(spieler)
	local b = {
		Abschnitte = MauerSlots.fertigeAbschnitte(spieler),
		Ziel = zielFuer(spieler),
		Ziegel = Fortschritt.ziegelDurchgang(spieler),
		ZielZiegel = GameConfig.rebirthZiegel(rebirths),
		Gold = if gold then gold.Value else 0,
		Preis = GameConfig.rebirthPreis(rebirths),
	}
	if testOhneBedingungen() then
		b.Preis = 0
	end
	b.MauerOk = b.Abschnitte >= b.Ziel or testOhneBedingungen()
	b.ZiegelOk = b.Ziegel >= b.ZielZiegel or testOhneBedingungen()
	b.GoldOk = b.Gold >= b.Preis
	return b
end

local function mauerBereit(spieler)
	local b = bedingungen(spieler)
	return b.MauerOk and b.ZiegelOk and b.GoldOk
end

local function prestigeBereit(spieler)
	if RunService:IsStudio() and GameConfig.Test.PrestigeOhneRebirths then
		return true
	end
	local d = Fortschritt.holen(spieler)
	return d.Rebirths >= GameConfig.prestigeZiel(d.Prestige.Stufe)
end

local function siegelGewinn(spieler)
	local d = Fortschritt.holen(spieler)
	return GameConfig.siegelFuerRebirth(MauerSlots.fertigeAbschnitte(spieler), zielFuer(spieler), d.Prestige.Stufe)
end

-- Alle Zahlen, die das Fenster braucht (der Client rechnet nichts selbst aus)
local function infoFuer(spieler)
	local d = Fortschritt.holen(spieler)
	local p = d.Prestige
	local b = bedingungen(spieler)
	-- Was die nächsten Rebirths freischalten (für den Reiter "Rebirth-Weg")
	local weg = {}
	for nummer = 1, math.max(8, p.RebirthsGesamt + 3) do
		local neu = GameConfig.rebirthFreischaltungen(nummer)
		if #neu > 0 then
			table.insert(weg, { Nummer = nummer, Erreicht = p.RebirthsGesamt >= nummer, Liste = neu })
		end
	end
	return {
		Bereit = b.MauerOk and b.ZiegelOk and b.GoldOk,
		Abschnitte = b.Abschnitte,
		Ziel = b.Ziel,
		Ziegel = b.Ziegel,
		ZielZiegel = b.ZielZiegel,
		Gold = b.Gold,
		Preis = b.Preis,
		MauerOk = b.MauerOk,
		ZiegelOk = b.ZiegelOk,
		GoldOk = b.GoldOk,
		Punkte = Fortschritt.rebirthPunkte(spieler, d.Rebirths + 1),
		Freischaltungen = GameConfig.rebirthFreischaltungen(p.RebirthsGesamt + 1),
		Weg = weg,
		RebirthsGesamt = p.RebirthsGesamt,
		NaechstesZiel = GameConfig.rebirthZiel(d.Rebirths + 1),
		NaechstesZielZiegel = GameConfig.rebirthZiegel(d.Rebirths + 1),
		NaechsterPreis = GameConfig.rebirthPreis(d.Rebirths + 1),
		Rebirths = d.Rebirths,
		Prestige = p.Stufe,
		Siegel = p.Siegel,
		SiegelGewinn = siegelGewinn(spieler),
		VerzJetzt = GameConfig.verzauberungsFaktor(d.Rebirths, p.Stufe),
		VerzDanach = GameConfig.verzauberungsFaktor(d.Rebirths + 1, p.Stufe),
		StartGold = Fortschritt.startGold(spieler),
		Boni = table.clone(p.Boni),
		PrestigeBereit = prestigeBereit(spieler),
		PrestigeZiel = GameConfig.prestigeZiel(p.Stufe),
		PrestigeVerzDanach = GameConfig.verzauberungsFaktor(0, p.Stufe + 1),
		PrestigeSiegelBonus = (p.Stufe + 1) * GameConfig.Prestige.SiegelBonusProPrestige,
	}
end

prompt.Triggered:Connect(function(spieler)
	fensterEvent:FireClient(spieler, infoFuer(spieler))
end)

----------------------------------------------------------------------
-- Rebirth ausführen
----------------------------------------------------------------------

local laeuft = {} -- [spieler] = true, gegen Doppelklicks

local function zahlenAufNull(ordner)
	if not ordner then
		return
	end
	for _, wert in ordner:GetChildren() do
		if wert:IsA("IntValue") then
			wert.Value = 0
		end
	end
end

-- Gemeinsamer Teil von Rebirth und Prestige: Gold, Inventar und Mauer zurück, zum Start
local function allesZuruecksetzen(spieler)
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	if gold then
		gold.Value = 0
	end
	local inventar = spieler:FindFirstChild("Inventar")
	zahlenAufNull(inventar)
	zahlenAufNull(inventar and inventar:FindFirstChild("Ziegel"))
	zahlenAufNull(inventar and inventar:FindFirstChild("Funde"))

	-- Die eigene Mauer fängt wieder mit dem ersten Abschnitt an
	MauerSlots.zuruecksetzen(spieler)
end

local function startgoldGeben(spieler)
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	local start = Fortschritt.startGold(spieler)
	if gold and start > 0 then
		gold.Value += start
	end
	return start
end

local function zumStart(spieler)
	local figur = spieler.Character
	if figur then
		figur:PivotTo(CFrame.new(GameConfig.SpawnPosition + Vector3.new(0, 4, 0)))
	end
end

local function zahlText(wert)
	return (tostring(math.floor(wert * 10 + 0.5) / 10):gsub("%.", ","))
end

-- Die große Szene: Alle Clients spielen sie ab (src/client/Verwandlung.client.luau), so lange steht die
-- Figur fest vor dem Altar. Zurückgesetzt wird erst im Blitz.
--   daten        = was die Clients wissen müssen (Art, Blitz, Dauer, Titel, Untertitel)
--   nochErlaubt  = prüft kurz vor dem Blitz alles noch einmal (Gold könnte inzwischen weg sein)
--   ausfuehren   = setzt zurück und gibt den Text für den Hinweis danach zurück
-- Geht der Spieler vor dem Blitz, ist nichts passiert, und er kann es noch einmal machen.
local function verwandeln(spieler, daten, nochErlaubt, ausfuehren)
	local figur = spieler.Character
	local wurzel = figur and figur:FindFirstChild("HumanoidRootPart")
	local humanoid = figur and figur:FindFirstChildOfClass("Humanoid")
	if not wurzel or not humanoid or humanoid.Health <= 0 then
		return
	end
	laeuft[spieler] = true
	humanoid.Sit = false
	local buehne = p + Einstellungen.BuehneVersatz
	wurzel.Anchored = true
	figur:PivotTo(CFrame.lookAt(buehne, buehne + Vector3.new(0, 0, 1)))
	task.wait(0.15) -- die neue Stelle soll vor dem Start bei allen angekommen sein
	verwandlungEvent:FireAllClients(spieler, daten)
	task.wait(daten.Blitz)

	local text, geschafft = nil, false
	if spieler.Parent then
		if nochErlaubt() then
			local ok, ergebnis = pcall(ausfuehren)
			geschafft = ok
			if ok then
				text = ergebnis
			else
				warn("[Rebirth] Zurücksetzen ging schief für " .. spieler.Name .. ": " .. tostring(ergebnis))
			end
			-- etwas länger als die Szene: Der Client hat dann den Vorhang zu
			task.wait(daten.Dauer - daten.Blitz + 0.3)
		else
			verwandlungEvent:FireAllClients(spieler, { Abbruch = true })
			text = "Das hat nicht geklappt: Es fehlt inzwischen etwas. Schau noch einmal ins Fenster am Altar."
		end
	end
	if spieler.Parent then
		if spieler.Character == figur and wurzel.Parent then
			if geschafft then
				zumStart(spieler)
			end
			wurzel.Anchored = false
		end
		if text then
			meldung(spieler, text)
		end
	end
	laeuft[spieler] = nil
end

bestaetigenEvent.OnServerEvent:Connect(function(spieler)
	if laeuft[spieler] or not amAltar(spieler) or not Pruefen.spielstandBereit(spieler) then
		return
	end
	local b = bedingungen(spieler)
	if not b.MauerOk then
		meldung(spieler, "Deine Mauer braucht erst " .. b.Ziel .. " fertige Abschnitte!")
		return
	elseif not b.ZiegelOk then
		meldung(spieler, "Setz erst " .. b.ZielZiegel - b.Ziegel .. " Ziegel mehr selbst in die Mauer!")
		return
	elseif not b.GoldOk then
		meldung(spieler, "Die Opfergabe für den Rebirth kostet " .. b.Preis .. " Gold!")
		return
	end
	local rebirths = spieler:GetAttribute("Rebirths") or 0
	local punkte = Fortschritt.rebirthPunkte(spieler, rebirths + 1)
	local danach = GameConfig.verzauberungsFaktor(rebirths + 1, spieler:GetAttribute("Prestige") or 0)
	verwandeln(spieler, {
		Art = "Rebirth",
		Blitz = Einstellungen.Verwandlung.Blitz,
		Dauer = Einstellungen.Verwandlung.Dauer,
		Titel = "REBIRTH " .. rebirths + 1,
		Untertitel = GameConfig.verzauberungsstufe(rebirths + 1).Name .. "  ·  x" .. zahlText(danach) .. " Gold  ·  +" .. punkte .. " Skillpunkte",
	}, function()
		local bereit = bedingungen(spieler)
		return bereit.MauerOk and bereit.ZiegelOk and bereit.GoldOk
	end, function()
		local neu = GameConfig.rebirthFreischaltungen(Fortschritt.rebirthsGesamt(spieler) + 1)
		local siegel = siegelGewinn(spieler) -- vor dem Abreißen der Mauer ausrechnen
		allesZuruecksetzen(spieler)
		-- Werkzeuge und Upgrades zurück, Rebirth zählen, Skillpunkte und Siegel schenken.
		-- Danach leeren sich Werkstatt und Mitarbeiter, und der Spielstand wird gespeichert.
		Fortschritt.rebirth(spieler, siegel)
		local start = startgoldGeben(spieler)

		local stufe = GameConfig.verzauberungsstufe(spieler:GetAttribute("Rebirths"))
		return "Rebirth " .. (spieler:GetAttribute("Rebirths") or 1) .. "! " .. stufe.Name .. ": x"
			.. zahlText(spieler:GetAttribute("Verzauberung") or 1) .. " Gold pro Ziegel, +"
			.. punkte .. " Skillpunkte, +" .. siegel .. " Kaisersiegel"
			.. (if start > 0 then ", " .. start .. " Startgold." else ".")
			.. (if #neu > 0 then " Neu freigeschaltet: " .. #neu .. " Dinge (schau im Skilltree!)" else "")
	end)
end)

local darfAktion = Bremse.neu(5, 10)

aktionEvent.OnServerEvent:Connect(function(spieler, aktion, id)
	if laeuft[spieler] or not amAltar(spieler) or type(aktion) ~= "string" or not Pruefen.spielstandBereit(spieler) or not darfAktion(spieler) then
		return
	end

	if aktion == "SiegelKaufen" and type(id) == "string" then
		local _, text = Fortschritt.siegelKaufen(spieler, id)
		if text then
			meldung(spieler, text)
		end
		fensterEvent:FireClient(spieler, infoFuer(spieler)) -- Fenster mit neuen Zahlen
	elseif aktion == "Prestige" then
		if not prestigeBereit(spieler) then
			local d = Fortschritt.holen(spieler)
			meldung(spieler, "Für Prestige brauchst du " .. GameConfig.prestigeZiel(d.Prestige.Stufe) .. " Rebirths!")
			return
		end
		local neueStufe = (spieler:GetAttribute("Prestige") or 0) + 1
		local neuerTitel = GameConfig.prestigeTitel(neueStufe)
		local szene = GameConfig.Prestige.Verwandlung
		verwandeln(spieler, {
			Art = "Prestige",
			Blitz = szene.Blitz,
			Dauer = szene.Dauer,
			Titel = "PRESTIGE " .. neueStufe,
			Untertitel = (if neuerTitel then "★ " .. neuerTitel.Name .. "  ·  " else "") .. "x" .. zahlText(GameConfig.verzauberungsFaktor(0, neueStufe)) .. " Gold für immer",
		}, function()
			return prestigeBereit(spieler)
		end, function()
			allesZuruecksetzen(spieler)
			Fortschritt.prestige(spieler)
			local stufe = spieler:GetAttribute("Prestige") or 1
			local titel = GameConfig.prestigeTitel(stufe)
			return "PRESTIGE " .. stufe .. "! Du bist jetzt " .. (if titel then titel.Name else "") .. ": x"
				.. zahlText(spieler:GetAttribute("Verzauberung") or 1) .. " Gold für immer, +"
				.. GameConfig.Prestige.SkillpunkteProPrestige .. " Skillpunkte."
		end)
	end
end)

----------------------------------------------------------------------
-- Prestige-Titel über dem Kopf und Aura um die Spielfigur
----------------------------------------------------------------------

local function auraAnlegen(spieler)
	local figur = spieler.Character
	local kopf = figur and figur:FindFirstChild("Head")
	local wurzel = figur and figur:FindFirstChild("HumanoidRootPart")
	if not kopf or not wurzel then
		return
	end
	local alt = kopf:FindFirstChild("PrestigeTitel")
	if alt then
		alt:Destroy()
	end
	local altAura = wurzel:FindFirstChild("PrestigeAura")
	if altAura then
		altAura:Destroy()
	end

	local stufe = spieler:GetAttribute("Prestige") or 0
	local titel = GameConfig.prestigeTitel(stufe)
	if not titel then
		return
	end

	local schild = Instance.new("BillboardGui")
	schild.Name = "PrestigeTitel"
	schild.Size = UDim2.fromOffset(200, 30)
	schild.StudsOffset = Vector3.new(0, 2.6, 0)
	schild.AlwaysOnTop = false
	schild.MaxDistance = 80
	schild.Parent = kopf
	local textFeld = Instance.new("TextLabel")
	textFeld.BackgroundTransparency = 1
	textFeld.Size = UDim2.fromScale(1, 1)
	textFeld.Font = Enum.Font.GothamBlack
	textFeld.TextScaled = true
	textFeld.TextColor3 = titel.Farbe
	textFeld.TextStrokeTransparency = 0.3
	textFeld.Text = "★" .. stufe .. " " .. titel.Name
	textFeld.Parent = schild

	local aura = Instance.new("ParticleEmitter")
	aura.Name = "PrestigeAura"
	aura.Color = ColorSequence.new(titel.Farbe, Color3.new(1, 1, 1))
	aura.LightEmission = 0.8
	aura.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	aura.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	aura.Lifetime = NumberRange.new(0.8, 1.4)
	aura.Speed = NumberRange.new(0.5, 1.5)
	aura.SpreadAngle = Vector2.new(180, 180)
	aura.Acceleration = Vector3.new(0, 3, 0)
	aura.Rate = 4 + 3 * math.min(stufe, 5) -- je höher das Prestige, desto mehr funkelt es
	aura.Parent = wurzel
end

local function spielerKommt(spieler)
	spieler.CharacterAdded:Connect(function(figur)
		figur:WaitForChild("HumanoidRootPart", 10)
		figur:WaitForChild("Head", 10)
		auraAnlegen(spieler)
	end)
	spieler:GetAttributeChangedSignal("Prestige"):Connect(function()
		auraAnlegen(spieler)
	end)
	auraAnlegen(spieler)
end

Players.PlayerAdded:Connect(spielerKommt)
for _, spieler in Players:GetPlayers() do
	spielerKommt(spieler)
end

Players.PlayerRemoving:Connect(function(spieler)
	laeuft[spieler] = nil
end)

print("[Server] Rebirth bereit")
