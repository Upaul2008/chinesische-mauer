-- Mitarbeiter-Animation (Client): Steinhauer schwingen die Spitzhacke, Träger laufen mit
-- Schulterstange und schaukelnden Körben die Straße entlang.
--
-- Die Figuren baut der Server (src/server/Mitarbeiter.server.luau) in workspace.Mitarbeiter.
-- Jedes Teil weiß über seine Attribute, zu welchem Glied es gehört (Glied) und wo es in der
-- Grundhaltung sitzt (Versatz). Hier wird jedes Bild (60-mal pro Sekunde) jedes Glied um
-- seinen Drehpunkt gedreht und die ganze Figur an ihren Platz gestellt. Das läuft nur auf
-- deinem Computer, darum ist es ganz flüssig.
--
-- Steinhauer:  Attribute Wurzel (Platz), Takt (Sekunden pro Schlag), Versetzt
-- Träger:      Attribute Phase ("Warten", "Hin", "Abladen", "Zurueck"), Start (Server-Zeit), Dauer

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TraegerWeg = require(ReplicatedStorage.Shared.TraegerWeg)

local ordner = workspace:WaitForChild("Mitarbeiter", 60)
if not ordner then
	return
end

local SICHTWEITE = 450 -- weiter weg wird nicht animiert (spart Rechenzeit)

----------------------------------------------------------------------
-- Der Weg der Träger (wie auf dem Server)
----------------------------------------------------------------------

-- Jede Parzelle hat ihren eigenen Weg (der Träger trägt das Attribut "Parzelle")
local pfade = {} -- [parzelle] = Weg
local karteDa = false
task.spawn(function()
	workspace:WaitForChild("Karte", 60)
	task.wait(2)
	karteDa = true
end)
local function pfadFuer(modell)
	if not karteDa then
		return nil
	end
	local parzelle = modell:GetAttribute("Parzelle") or 1
	if not pfade[parzelle] then
		pfade[parzelle] = TraegerWeg.berechnen(parzelle)
	end
	return pfade[parzelle]
end

----------------------------------------------------------------------
-- Welche Teile gehören zu welchem Glied? (einmal pro Figur nachschlagen)
----------------------------------------------------------------------

local figuren = {} -- [Modell] = { Teile = {...}, Glied = {...}, Versatz = {...}, Drehpunkte = {...}, Anzahl }

local function figurLesen(modell)
	local eintrag = figuren[modell]
	local kinder = modell:GetChildren()
	if eintrag and eintrag.Anzahl == #kinder then
		return eintrag
	end
	eintrag = { Teile = {}, Glied = {}, Versatz = {}, Drehpunkte = {}, Anzahl = #kinder, Funken = {} }
	for _, t in kinder do
		if t:IsA("BasePart") then
			local glied, versatz = t:GetAttribute("Glied"), t:GetAttribute("Versatz")
			if glied and versatz then
				table.insert(eintrag.Teile, t)
				table.insert(eintrag.Glied, glied)
				table.insert(eintrag.Versatz, versatz)
				for _, e in t:GetChildren() do
					if e:IsA("ParticleEmitter") then
						table.insert(eintrag.Funken, e)
					end
				end
			end
		end
	end
	for name, wert in modell:GetAttributes() do
		local glied = string.match(name, "^Drehpunkt_(.+)$")
		if glied then
			eintrag.Drehpunkte[glied] = wert
		end
	end
	figuren[modell] = eintrag
	return eintrag
end

ordner.ChildRemoved:Connect(function(modell)
	figuren[modell] = nil
end)

-- Stellt alle Teile hin. haltung[Glied] = Drehung um den Drehpunkt (CFrame),
-- basis[Glied] = von welchem CFrame aus (Standard: wurzel)
local teileListe, cframeListe = {}, {}
local function stellen(eintrag, wurzel, haltung, basis)
	local n = 0
	for i, t in eintrag.Teile do
		local glied = eintrag.Glied[i]
		local von = basis[glied] or wurzel
		local drehung = haltung[glied]
		local cf
		if drehung then
			local punkt = eintrag.Drehpunkte[glied] or CFrame.new()
			cf = von * punkt * drehung * punkt:Inverse() * eintrag.Versatz[i]
		else
			cf = von * eintrag.Versatz[i]
		end
		n += 1
		teileListe[n] = t
		cframeListe[n] = cf
	end
	for i = n + 1, #teileListe do
		teileListe[i] = nil
		cframeListe[i] = nil
	end
	workspace:BulkMoveTo(teileListe, cframeListe, Enum.BulkMoveMode.FireCFrameChanged)
end

local function winkel(grad)
	return CFrame.Angles(math.rad(grad), 0, 0)
end

-- weiche Kurve von 0 nach 1
local function weich(x)
	return 0.5 - 0.5 * math.cos(math.clamp(x, 0, 1) * math.pi)
end

----------------------------------------------------------------------
-- Steinhauer
----------------------------------------------------------------------

local letzterTakt = {} -- [Modell] = Anteil im letzten Bild (um den Schlag zu erkennen)

local function steinhauer(modell, eintrag, jetzt)
	local wurzel = modell:GetAttribute("Wurzel")
	if not wurzel then
		return
	end
	local takt = modell:GetAttribute("Takt") or 1.3
	local u = ((jetzt + (modell:GetAttribute("Versetzt") or 0)) % takt) / takt

	-- Arm: ausholen (langsam hoch), zuschlagen (schnell runter), kurz verschnaufen
	local arm, lehnen, nicken
	if u < 0.55 then
		local x = weich(u / 0.55)
		arm = 35 + 135 * x
		lehnen = 8 * x -- beim Ausholen etwas nach hinten
		nicken = -6 * x
	elseif u < 0.66 then
		local x = ((u - 0.55) / 0.11) ^ 2
		arm = 170 - 135 * x
		lehnen = 8 - 22 * x -- beim Schlag nach vorne
		nicken = -6 + 14 * x
	else
		local x = (u - 0.66) / 0.34
		arm = 35 + math.sin(x * math.pi) * 4
		lehnen = -14 + 14 * weich(x)
		nicken = 8 - 8 * weich(x)
	end

	-- Schlag: Splitter und Staub sprühen lassen
	local vorher = letzterTakt[modell] or 0
	if vorher < 0.66 and u >= 0.66 then
		for _, e in eintrag.Funken do
			e:Emit(if e.Name == "Splitter" then 10 else 3)
		end
	end
	letzterTakt[modell] = u

	-- Oberkörper dreht sich um die Hüfte (Beine bleiben stehen)
	local oben = wurzel * CFrame.new(0, -1, 0) * winkel(lehnen) * CFrame.new(0, 1, 0)
	local atmen = math.sin(jetzt * 2) * 0.03
	oben *= CFrame.new(0, atmen, 0)
	stellen(eintrag, wurzel, {
		ArmR = winkel(arm),
		ArmL = winkel(arm * 0.8) * CFrame.Angles(0, 0, math.rad(-10)),
		Kopf = winkel(nicken),
	}, {
		Koerper = oben,
		Kopf = oben,
		ArmL = oben,
		ArmR = oben,
	})
end

----------------------------------------------------------------------
-- Träger
----------------------------------------------------------------------

local function traeger(modell, eintrag, jetzt)
	local pfad = pfadFuer(modell)
	if not pfad then
		return
	end
	local phase = modell:GetAttribute("Phase") or "Warten"
	local start = modell:GetAttribute("Start") or 0
	local dauer = modell:GetAttribute("Dauer") or 0
	local anteil = if dauer > 0 then math.clamp((jetzt - start) / dauer, 0, 1) else 1

	local s, laeuft, rueckwaerts = 0, false, false
	if phase == "Hin" then
		s, laeuft = anteil * pfad.Laenge, anteil < 1
	elseif phase == "Zurueck" then
		s, laeuft, rueckwaerts = (1 - anteil) * pfad.Laenge, anteil < 1, true
	elseif phase == "Abladen" then
		s = pfad.Laenge
	end

	local position, richtung = TraegerWeg.punkt(pfad, s)
	if rueckwaerts then
		richtung = -richtung
	end
	richtung = Vector3.new(richtung.X, 0, richtung.Z)
	if richtung.Magnitude < 0.01 then
		richtung = Vector3.new(1, 0, 0)
	end

	-- Schrittzyklus nach der gelaufenen Strecke (so rutschen die Füße nicht)
	local schritt = s / 2.2 * math.pi
	local bein = if laeuft then math.sin(schritt) * 32 else 0
	local wippen = if laeuft then math.abs(math.sin(schritt)) * 0.22 else math.sin(jetzt * 1.8) * 0.04
	local schaukeln = if laeuft then math.sin(schritt * 0.5) * 10 else math.sin(jetzt * 1.5) * 2

	-- Absetzen und Aufnehmen der Körbe: nach vorne beugen und in die Knie gehen
	local beugen, knie = 0, 0
	if not laeuft and jetzt < start then
		local x = 1 - math.clamp((start - jetzt) / 1.5, 0, 1)
		local b = math.sin(x * math.pi)
		beugen, knie = -25 * b, 0.6 * b
	end

	local boden = position + Vector3.new(0, 3 - knie + wippen, 0)
	local wurzel = CFrame.lookAt(boden, boden + richtung)
	local oben = wurzel * CFrame.new(0, -1, 0) * winkel(beugen + (if laeuft then -4 else 0)) * CFrame.new(0, 1, 0)
	stellen(eintrag, wurzel, {
		BeinL = winkel(bein + knie * 30),
		BeinR = winkel(-bein + knie * 30),
		ArmL = winkel(-bein * 0.8),
		ArmR = winkel(160) * CFrame.Angles(0, 0, math.rad(12)),
		KorbV = winkel(schaukeln - beugen),
		KorbH = winkel(schaukeln * 0.8 - beugen),
		Kopf = winkel(if laeuft then math.sin(schritt * 2) * 2 else 0),
	}, {
		Koerper = oben,
		Kopf = oben,
		ArmL = oben,
		ArmR = oben,
		KorbV = oben,
		KorbH = oben,
	})
end

----------------------------------------------------------------------
-- Jedes Bild
----------------------------------------------------------------------

RunService.RenderStepped:Connect(function()
	local jetzt = workspace:GetServerTimeNow()
	local kamera = workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position
	-- Jede Parzelle hat einen eigenen Ordner mit ihren Mitarbeitern (Mitarbeiter_<Parzelle>)
	for _, parzellenOrdner in ordner:GetChildren() do
		for _, modell in parzellenOrdner:GetChildren() do
			local art = modell:IsA("Model") and modell:GetAttribute("Art")
			local wurzelTeil = art and modell.PrimaryPart
			if art and wurzelTeil then
				local eintrag = figurLesen(modell)
				if art == "Steinhauer" then
					-- Steinhauer bleiben an ihrem Platz: weit weg reicht ein Bild
					local weit = kamera and (wurzelTeil.Position - kamera).Magnitude > SICHTWEITE
					if not weit or not eintrag.Gestellt then
						eintrag.Gestellt = true
						steinhauer(modell, eintrag, jetzt)
					end
				elseif art == "Traeger" then
					-- Träger sind unterwegs: immer bewegen (es sind höchstens ein paar)
					traeger(modell, eintrag, jetzt)
				end
			end
		end
	end
end)
