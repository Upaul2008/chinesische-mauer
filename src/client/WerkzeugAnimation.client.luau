-- WerkzeugAnimation (Client): Jedes Werkzeug bewegt sich beim Graben anders.
--
--   Faust:           Faustschlag nach vorne
--   Schraubenzieher: Zustechen und Drehen
--   Schaufel:        Unten reinstechen, dann Erde nach oben werfen
--   Spitzhacke:      Weit ausholen über den Kopf und kräftig runterschlagen (Funken!)
--   Bohrer:          Solange du bohrst: Arm zittert, vorne sprühen Funken
--   Grabmaschine:    Solange du bohrst: Kabine wackelt, Funken am Bohrer, Rauch aus dem Auspuff
--   Dynamit:         Ausholen und werfen, die Stange fliegt im Bogen zur Stelle
--
-- Wie das geht: Wir drehen das Schultergelenk (Motor6D "RightShoulder") ein Stück weiter,
-- als die normale Roblox-Animation es tut. Dafür braucht man keine hochgeladenen
-- Animationen. Das sieht nur der Spieler selbst (das Spiel ist für einen Spieler).
--
-- Abbau.client.luau sagt uns Bescheid, indem es die Attribute "LetzterSchlag", "SchlagPunkt",
-- "LetzterWurf" und "DynamitWurf" am Spieler setzt.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local spieler = Players.LocalPlayer

----------------------------------------------------------------------
-- Die Bewegungen: Liste von { Zeit in Sekunden, Drehung/Verschiebung der Schulter }
-- Die Schulter dreht sich um X: positiv = Arm nach vorne/oben, negativ = nach hinten/unten.
----------------------------------------------------------------------

local rad = math.rad
local function dreh(x, y, z, vor)
	return CFrame.new(0, 0, -(vor or 0)) * CFrame.Angles(rad(x), rad(y or 0), rad(z or 0))
end
local RUHE = CFrame.identity

local BEWEGUNGEN = {
	-- Ohne Werkzeug hängt der Arm unten: der Schlag hebt ihn nach vorne und stößt zu
	Faust = {
		{ 0, RUHE },
		{ 0.07, dreh(95, 0, 0, 0.6) },
		{ 0.12, dreh(85, 0, 0, 0.3) },
		{ 0.3, RUHE },
	},
	Schraubenzieher = {
		{ 0, RUHE },
		{ 0.08, dreh(10, 0, 0, 0.5) },
		{ 0.16, dreh(10, 70, 0, 0.5) },
		{ 0.24, dreh(10, -30, 0, 0.4) },
		{ 0.36, RUHE },
	},
	Schaufel = {
		{ 0, RUHE },
		{ 0.1, dreh(-35, 0, 0, 0.3) }, -- unten reinstechen
		{ 0.18, dreh(-30, 0, 0, 0.1) },
		{ 0.3, dreh(55, 0, -10) }, -- Erde nach oben werfen
		{ 0.45, RUHE },
	},
	Spitzhacke = {
		{ 0, RUHE },
		{ 0.14, dreh(75, 0, 0) }, -- weit ausholen über den Kopf
		{ 0.2, dreh(80, 0, 0) },
		{ 0.27, dreh(-55, 0, 0, 0.3) }, -- runterschlagen
		{ 0.34, dreh(-50, 0, 0, 0.2) },
		{ 0.5, RUHE },
	},
	Wurf = {
		{ 0, RUHE },
		{ 0.15, dreh(150, 0, 0) }, -- ausholen
		{ 0.25, dreh(40, 0, 0, 0.4) }, -- werfen
		{ 0.5, RUHE },
	},
}

----------------------------------------------------------------------
-- Schultergelenk finden und bewegen
----------------------------------------------------------------------

local grundC0 = {} -- [Motor6D] = C0 ohne unsere Bewegung (für R15 und R6)
local schulter = nil
local aktuelleBewegung = nil -- { Liste, Startzeit }
local zittern = CFrame.identity -- kleines Zittern beim Bohren

local function schulterSuchen()
	local figur = spieler.Character
	if not figur then
		return nil
	end
	local motor = nil
	local oberarm = figur:FindFirstChild("RightUpperArm") -- R15
	if oberarm then
		motor = oberarm:FindFirstChild("RightShoulder")
	else
		local rumpf = figur:FindFirstChild("Torso") -- R6
		motor = rumpf and rumpf:FindFirstChild("Right Shoulder")
	end
	-- Manche Figuren haben statt Motor6D ein anderes Gelenk (z. B. AnimationConstraint).
	-- Dann bewegen wir den Arm nicht selbst, sonst gäbe es jedes Bild einen Fehler.
	if not (motor and motor:IsA("Motor6D")) then
		return nil
	end
	if not grundC0[motor] then
		grundC0[motor] = motor.C0
	end
	return motor
end

-- Zwischen zwei Schlüsselbildern weich überblenden
local function bewegungBei(liste, t)
	if t >= liste[#liste][1] then
		return nil -- fertig
	end
	for i = 1, #liste - 1 do
		local a, b = liste[i], liste[i + 1]
		if t >= a[1] and t < b[1] then
			local anteil = (t - a[1]) / (b[1] - a[1])
			anteil = anteil * anteil * (3 - 2 * anteil) -- weich anfangen und aufhören
			return a[2]:Lerp(b[2], anteil)
		end
	end
	return RUHE
end

local function abspielen(name)
	local liste = BEWEGUNGEN[name]
	if liste then
		aktuelleBewegung = { liste, os.clock() }
	end
end

RunService.RenderStepped:Connect(function()
	schulter = schulterSuchen()
	if not schulter then
		return
	end
	local versatz = RUHE
	if aktuelleBewegung then
		local teil = bewegungBei(aktuelleBewegung[1], os.clock() - aktuelleBewegung[2])
		if teil then
			versatz = teil
		else
			aktuelleBewegung = nil
		end
	end
	versatz = versatz * zittern
	if schulter.Name == "Right Shoulder" then
		-- R6-Figur: Das Gelenk dreht sich dort um eine andere Achse (Z statt X)
		local x, y = versatz:ToEulerAnglesXYZ()
		versatz = CFrame.Angles(0, y, x)
	end
	schulter.C0 = grundC0[schulter] * versatz
end)

spieler.CharacterAdded:Connect(function()
	aktuelleBewegung = nil
	zittern = CFrame.identity
	grundC0 = {} -- neue Figur, neue Gelenke
end)

----------------------------------------------------------------------
-- Effekte: Funken, Erdklumpen, Rauch
----------------------------------------------------------------------

local function werkzeugArt()
	local werkzeug = GameConfig.werkzeug(spieler:GetAttribute("Werkzeug") or "")
	return if werkzeug then werkzeug.Art else "Faust"
end

-- Ein unsichtbarer Halter an einer Stelle, damit Partikel dort erscheinen
local function halterBei(position, lebensdauer)
	local halter = Instance.new("Part")
	halter.Anchored = true
	halter.CanCollide = false
	halter.CanQuery = false
	halter.CanTouch = false
	halter.Transparency = 1
	halter.Size = Vector3.new(0.2, 0.2, 0.2)
	halter.Position = position
	halter.Parent = workspace
	Debris:AddItem(halter, lebensdauer)
	return halter
end

local function funkenEmitter(eltern)
	local funken = Instance.new("ParticleEmitter")
	funken.Name = "Funken"
	funken.Color = ColorSequence.new(Color3.fromRGB(255, 240, 180), Color3.fromRGB(255, 140, 40))
	funken.LightEmission = 1
	funken.Size = NumberSequence.new(0.18, 0)
	funken.Lifetime = NumberRange.new(0.2, 0.45)
	funken.Speed = NumberRange.new(10, 22)
	funken.SpreadAngle = Vector2.new(70, 70)
	funken.Acceleration = Vector3.new(0, -40, 0)
	funken.Rate = 0
	funken.Parent = eltern
	return funken
end

-- Funkenregen an einer Stelle (Spitzhacke)
local function funkenBei(position, anzahl)
	local halter = halterBei(position, 1)
	funkenEmitter(halter):Emit(anzahl)
end

-- Erdklumpen fliegen nach oben und hinten (Schaufel)
local function erdeWerfen(position)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	local hinten = if wurzel then -wurzel.CFrame.LookVector else Vector3.new(0, 0, 1)
	for _ = 1, 6 do
		local klumpen = Instance.new("Part")
		local g = math.random(3, 6) / 10
		klumpen.Size = Vector3.new(g, g, g)
		klumpen.Color = Color3.fromRGB(120, 95, 70):Lerp(Color3.fromRGB(150, 140, 130), math.random())
		klumpen.Material = Enum.Material.Ground
		klumpen.CanQuery = false
		klumpen.CanTouch = false
		klumpen.Position = position + Vector3.new(0, 1, 0)
		klumpen.AssemblyLinearVelocity = hinten * math.random(6, 12) + Vector3.new(math.random(-4, 4), math.random(22, 32), math.random(-4, 4))
		klumpen.Parent = workspace
		Debris:AddItem(klumpen, 1.6)
	end
end

----------------------------------------------------------------------
-- Bohrer und Grabmaschine: Effekte, solange gebohrt wird
----------------------------------------------------------------------

local BOHR_NACHLAUF = 0.25 -- so lange nach dem letzten Stoß gilt man noch als "bohrend"
local dauerEffekte = {} -- Funken- und Rauch-Emitter am aktuellen Werkzeug

local function dauerEffekteEinrichten()
	for _, e in dauerEffekte do
		e:Destroy()
	end
	dauerEffekte = {}
	local figur = spieler.Character
	if not figur then
		return
	end
	for _, kind in figur:GetChildren() do
		local spitze = nil
		local auspuff = nil
		if kind:IsA("Tool") then
			spitze = kind:FindFirstChild("Bohrkopf")
		elseif kind:GetAttribute("Grabmaschine") then
			spitze = kind:FindFirstChild("Bohrer")
			auspuff = kind:FindFirstChild("Auspuff")
		end
		if spitze then
			local funken = funkenEmitter(spitze)
			funken.Rate = 0
			table.insert(dauerEffekte, funken)
		end
		if auspuff then
			local rauch = Instance.new("ParticleEmitter")
			rauch.Name = "Rauch"
			rauch.Color = ColorSequence.new(Color3.fromRGB(70, 70, 70))
			rauch.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 2.5) })
			rauch.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
			rauch.Lifetime = NumberRange.new(1, 1.6)
			rauch.Speed = NumberRange.new(3, 5)
			rauch.EmissionDirection = Enum.NormalId.Right -- der Auspuff ist ein liegender Zylinder
			rauch.Rate = 2 -- im Leerlauf ein bisschen Rauch
			rauch.Parent = auspuff
			table.insert(dauerEffekte, rauch)
		end
	end
end

local function figurBeobachten(figur)
	figur.ChildAdded:Connect(function()
		task.defer(dauerEffekteEinrichten)
	end)
	figur.ChildRemoved:Connect(function()
		task.defer(dauerEffekteEinrichten)
	end)
	dauerEffekteEinrichten()
end
spieler.CharacterAdded:Connect(figurBeobachten)
if spieler.Character then
	figurBeobachten(spieler.Character)
end

RunService.RenderStepped:Connect(function()
	local letzter = spieler:GetAttribute("LetzterSchlag") or 0
	local bohrt = spieler:GetAttribute("Halten") == true and os.clock() - letzter < BOHR_NACHLAUF
	local art = werkzeugArt()

	-- Arm zittert beim Bohrer (bei der Maschine wackelt die Kamera)
	if bohrt and art == "Bohrer" then
		zittern = CFrame.new(math.random(-10, 10) / 250, math.random(-10, 10) / 250, 0) * CFrame.Angles(rad(math.random(-10, 10) / 4), 0, 0)
	else
		zittern = CFrame.identity
	end
	local humanoid = spieler.Character and spieler.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and art == "Maschine" then
		humanoid.CameraOffset = if bohrt then Vector3.new(math.random(-10, 10) / 120, math.random(-10, 10) / 120, 0) else Vector3.zero
	end

	for _, e in dauerEffekte do
		if e.Name == "Funken" then
			e.Rate = if bohrt then 45 else 0
		elseif e.Name == "Rauch" then
			e.Rate = if bohrt then 14 else 2
		end
	end
end)

----------------------------------------------------------------------
-- Ein Schlag: passende Bewegung und Effekt
----------------------------------------------------------------------

spieler:GetAttributeChangedSignal("LetzterSchlag"):Connect(function()
	local art = werkzeugArt()
	local punkt = spieler:GetAttribute("SchlagPunkt")
	if art == "Bohrer" or art == "Maschine" then
		return -- die laufen dauernd (siehe oben)
	end
	abspielen(art)
	if typeof(punkt) == "Vector3" then
		if art == "Spitzhacke" then
			-- Funken genau dann, wenn die Hacke unten ankommt
			task.delay(0.26, function()
				funkenBei(punkt, 14)
			end)
		elseif art == "Schaufel" then
			task.delay(0.25, function()
				erdeWerfen(punkt)
			end)
		elseif art == "Schraubenzieher" then
			task.delay(0.1, function()
				funkenBei(punkt, 4)
			end)
		end
	end
end)

----------------------------------------------------------------------
-- Dynamit werfen: Bewegung und eine Stange, die im Bogen zur Stelle fliegt
----------------------------------------------------------------------

spieler:GetAttributeChangedSignal("LetzterWurf"):Connect(function()
	local ziel = spieler:GetAttribute("DynamitWurf")
	local figur = spieler.Character
	local hand = figur and (figur:FindFirstChild("RightHand") or figur:FindFirstChild("Right Arm"))
	if typeof(ziel) ~= "Vector3" or not hand then
		return
	end
	abspielen("Wurf")

	-- Die echte Stange vom Server erscheint sofort am Ziel. Wir verstecken sie,
	-- bis unsere fliegende Stange dort angekommen ist.
	local versteckt = {}
	local beobachter = workspace.ChildAdded:Connect(function(kind)
		if kind.Name == "Dynamit" and kind:IsA("BasePart") and (kind.Position - ziel).Magnitude < 4 then
			kind.LocalTransparencyModifier = 1
			for _, effekt in kind:GetChildren() do
				if effekt:IsA("ParticleEmitter") or effekt:IsA("PointLight") then
					effekt.Enabled = false
				end
			end
			table.insert(versteckt, kind)
		end
	end)
	task.delay(0.7, function()
		beobachter:Disconnect()
		for _, kind in versteckt do
			if kind.Parent then
				kind.LocalTransparencyModifier = 0
				for _, effekt in kind:GetChildren() do
					if effekt:IsA("ParticleEmitter") or effekt:IsA("PointLight") then
						effekt.Enabled = true
					end
				end
			end
		end
	end)

	task.delay(0.22, function()
		local start = hand.Position
		local stange = Instance.new("Part")
		stange.Shape = Enum.PartType.Cylinder
		stange.Size = Vector3.new(1.2, 0.45, 0.45)
		stange.Color = Color3.fromRGB(200, 40, 35)
		stange.Anchored = true
		stange.CanCollide = false
		stange.CanQuery = false
		stange.CanTouch = false
		stange.Parent = workspace
		local funken = funkenEmitter(stange)
		funken.Rate = 30
		funken.Speed = NumberRange.new(2, 5)

		-- Flugbahn: ein Bogen, umso höher, je weiter das Ziel weg ist
		local dauer = 0.45
		local hoehe = math.clamp((ziel - start).Magnitude * 0.3, 3, 14)
		local beginn = os.clock()
		local verbindung
		verbindung = RunService.RenderStepped:Connect(function()
			local t = math.min(1, (os.clock() - beginn) / dauer)
			local position = start:Lerp(ziel, t) + Vector3.new(0, 4 * hoehe * t * (1 - t), 0)
			stange.CFrame = CFrame.new(position) * CFrame.Angles(t * 12, t * 5, 0) -- dreht sich im Flug
			if t >= 1 then
				verbindung:Disconnect()
				stange:Destroy() -- jetzt liegt dort die echte Stange vom Server
			end
		end)
	end)
end)
