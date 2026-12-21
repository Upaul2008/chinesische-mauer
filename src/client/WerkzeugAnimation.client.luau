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
-- Die Körperbewegungen selbst stehen in FigurBewegung.luau. Auch die Figuren der Mitspieler bewegen
-- sich: Der Server zählt bei jedem Schlag das Attribut "SchlagZahl" am Spieler hoch.
--
-- Abbau.client.luau sagt uns Bescheid, indem es die Attribute "LetzterSchlag", "SchlagPunkt",
-- "LetzterWurf" und "DynamitWurf" am Spieler setzt.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local FigurBewegung = require(script.Parent.FigurBewegung)

local spieler = Players.LocalPlayer

local rad = math.rad
local dreh = FigurBewegung.dreh

local seitenwechsel = false -- die Faust schlägt abwechselnd rechts und links

-- Mit Upgrades schlägt man schneller: Dann läuft auch die Bewegung schneller
local function schlagAbspielen(figur, art, abklingzeit)
	local dauer = FigurBewegung.dauer(art)
	if dauer <= 0 then
		return 1
	end
	local tempo = math.clamp(dauer / math.max(0.05, (abklingzeit or dauer) * 0.95), 1, 3)
	seitenwechsel = not seitenwechsel
	FigurBewegung.abspielen(figur, art, tempo, art == "Faust" and seitenwechsel)
	return tempo
end

-- Die Figur schaut dorthin, wo sie zuschlägt (nur im Stehen, beim Laufen lenkt der Spieler selbst)
local function zumPunktDrehen(punkt)
	local figur = spieler.Character
	local wurzel = figur and figur:FindFirstChild("HumanoidRootPart")
	local humanoid = figur and figur:FindFirstChildOfClass("Humanoid")
	if typeof(punkt) ~= "Vector3" or not wurzel or not humanoid or humanoid.SeatPart or humanoid.MoveDirection.Magnitude > 0.1 then
		return
	end
	local ort = wurzel.Position
	local ziel = Vector3.new(punkt.X, ort.Y, punkt.Z)
	if (ziel - ort).Magnitude < 1 then
		return
	end
	local start, ende = wurzel.CFrame.Rotation, CFrame.lookAt(ort, ziel).Rotation
	local beginn = os.clock()
	task.spawn(function()
		while wurzel.Parent and humanoid.MoveDirection.Magnitude < 0.1 do
			local t = math.min(1, (os.clock() - beginn) / 0.12)
			wurzel.CFrame = CFrame.new(wurzel.Position) * start:Lerp(ende, t)
			if t >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
	end)
end

-- Haltung beim Bohren: beide Hände am Gerät, leicht vorgebeugt, alles zittert weich
local function bohrHaltung(jetzt)
	local a, b = math.noise(jetzt * 22, 0) * 2, math.noise(0, jetzt * 26) * 2
	return {
		SchulterR = CFrame.new(a * 0.04, b * 0.04, 0) * dreh(-6 + a * 3, b * 2, 0),
		SchulterL = dreh(78 + b * 3, 0, 32),
		EllbogenL = dreh(14 + a * 3),
		Huefte = dreh(-12 + a * 1.2, 6 + b),
		Kopf = dreh(5 + b),
	}
end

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

	FigurBewegung.dauernd(spieler.Character, if bohrt and art == "Bohrer" then bohrHaltung else nil)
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
	zumPunktDrehen(punkt)
	local tempo = schlagAbspielen(spieler.Character, art, spieler:GetAttribute("Abklingzeit"))
	if typeof(punkt) == "Vector3" then
		if art == "Spitzhacke" then
			-- Funken genau dann, wenn die Hacke unten ankommt
			task.delay(0.26 / tempo, function()
				funkenBei(punkt, 14)
			end)
		elseif art == "Schaufel" then
			task.delay(0.25 / tempo, function()
				erdeWerfen(punkt)
			end)
		elseif art == "Schraubenzieher" then
			task.delay(0.1 / tempo, function()
				funkenBei(punkt, 4)
			end)
		end
	end
end)

----------------------------------------------------------------------
-- Mitspieler: Ihre Schläge sieht man auch (der Server zählt "SchlagZahl" hoch)
----------------------------------------------------------------------

local function mitspielerBeobachten(anderer)
	if anderer == spieler then
		return
	end
	local bohrtBis = 0
	anderer:GetAttributeChangedSignal("SchlagZahl"):Connect(function()
		local figur = anderer.Character
		local kopf = figur and figur:FindFirstChild("Head")
		local kamera = workspace.CurrentCamera
		if not kopf or (kopf.Position - kamera.CFrame.Position).Magnitude > 150 then
			return
		end
		local werkzeug = GameConfig.werkzeug(anderer:GetAttribute("Werkzeug") or "")
		local art = if werkzeug then werkzeug.Art else "Faust"
		if art == "Bohrer" then
			bohrtBis = os.clock() + 0.5
			FigurBewegung.dauernd(figur, function(jetzt)
				return if jetzt < bohrtBis then bohrHaltung(jetzt) else nil
			end)
		elseif art ~= "Maschine" then
			schlagAbspielen(figur, art, anderer:GetAttribute("Abklingzeit"))
		end
	end)
end
Players.PlayerAdded:Connect(mitspielerBeobachten)
for _, anderer in Players:GetPlayers() do
	mitspielerBeobachten(anderer)
end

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
	FigurBewegung.abspielen(figur, "Wurf", 1)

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
