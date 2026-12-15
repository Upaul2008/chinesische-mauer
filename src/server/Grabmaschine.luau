-- Grabmaschine (Server): Die Grabmaschine ist ein kleines Kettenfahrzeug, in dem man sitzt.
--
-- So läuft es ab:
--   1. Wer die Grabmaschine ausgerüstet hat, läuft ganz normal (ohne etwas in der Hand).
--   2. Taste X (Handy: Knopf "Weg") oder ein Klick in die Grube: Die Maschine erscheint dort,
--      wo du stehst, und du sitzt sofort drin. Steht deine Maschine schon in der Nähe, steigst
--      du einfach wieder ein.
--   3. Drin sitzt du am Fahrersitz (VehicleSeat). Gefahren wird vom Computer des Fahrers
--      (src/client/Grabmaschine.client.luau), genau wie bei den Autos. Gegraben wird wie
--      immer über das Remote "SteinAbbauen" (Abbau.server.luau), nur eben aus der Kabine.
--   4. Aussteigen (Leertaste / Springen): Die Maschine bleibt stehen und wird festgemacht
--      (Anchored). Sonst würde sie auf dem Server durch den Boden der Grube fallen, weil die
--      Grube je nach Version nur auf dem Computer des Spielers existiert.
--      Mit E ("Einsteigen") oder X kommst du wieder rein.
--   5. Andere Werkzeuge in die Hand nehmen, wegpacken (X in der Maschine), sterben oder das
--      Spiel verlassen: Die Maschine verschwindet.
--
-- Kollision: Alle Teile sind in der Collision Group "Fahrzeuge". Fahrzeuge stoßen nicht gegen
-- andere Fahrzeuge und nicht gegen Spieler (Gruppe "Spieler"). Der Boden (Default) bleibt fest.

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Einstellungen = require(ReplicatedStorage.Shared.GrabmaschineConfig)

local Grabmaschine = {}

local DUNKEL = Color3.fromRGB(45, 45, 48)
local STAHL = Color3.fromRGB(120, 120, 125)
local GLAS = Color3.fromRGB(150, 190, 220)

local maschinen = {} -- [spieler] = Modell
local letztesRufen = {} -- [spieler] = os.clock()

local ordner = workspace:FindFirstChild("Grabmaschinen")
if not ordner then
	ordner = Instance.new("Folder")
	ordner.Name = "Grabmaschinen"
	ordner.Parent = workspace
end

----------------------------------------------------------------------
-- Collision Groups (idempotent: macht nichts kaputt, wenn ein anderes Skript sie schon angelegt hat)
----------------------------------------------------------------------

local FAHRZEUGE = Einstellungen.KollisionFahrzeuge
local SPIELER = Einstellungen.KollisionSpieler

local function gruppenEinrichten()
	local ok = pcall(function()
		for _, name in { FAHRZEUGE, SPIELER } do
			if not PhysicsService:IsCollisionGroupRegistered(name) then
				PhysicsService:RegisterCollisionGroup(name)
			end
		end
		PhysicsService:CollisionGroupSetCollidable(FAHRZEUGE, FAHRZEUGE, false)
		PhysicsService:CollisionGroupSetCollidable(FAHRZEUGE, SPIELER, false)
	end)
	return ok
end
local gruppenOk = gruppenEinrichten()

local function figurInGruppe(figur)
	if not gruppenOk then
		return
	end
	local function setzen(teil)
		if teil:IsA("BasePart") then
			teil.CollisionGroup = SPIELER
		end
	end
	for _, teil in figur:GetDescendants() do
		setzen(teil)
	end
	figur.DescendantAdded:Connect(setzen)
end

----------------------------------------------------------------------
-- Das Modell: Vorne ist -Z, die Ketten stehen bei Y = 0 auf dem Boden
----------------------------------------------------------------------

-- Ein Bauteil, am Fahrgestell festgeschweißt
local function teil(modell, name, groesse, cframe, farbe, material, form)
	local t = Instance.new("Part")
	t.Name = name
	t.Size = groesse
	t.CFrame = cframe
	t.Color = farbe
	t.Material = material or Enum.Material.Metal
	t.Shape = form or Enum.PartType.Block
	t.TopSurface = Enum.SurfaceType.Smooth
	t.BottomSurface = Enum.SurfaceType.Smooth
	t.CanCollide = false -- nur die Gleitkugeln berühren den Boden
	t.CanTouch = false
	t.CanQuery = false -- Mausklicks gehen durch die Maschine hindurch in den Stein
	t.Massless = true
	t.CastShadow = false
	t.Parent = modell
	local schweiss = Instance.new("WeldConstraint")
	schweiss.Part0 = modell.PrimaryPart
	schweiss.Part1 = t
	schweiss.Parent = t
	return t
end

function Grabmaschine.bauen(werkzeug)
	local modell = Instance.new("Model")
	modell.Name = "Grabmaschine"
	modell:SetAttribute("Grabmaschine", werkzeug.Id)
	modell:SetAttribute("Tempo", Einstellungen.Tempo)
	local farbe = werkzeug.Farbe or Color3.fromRGB(245, 200, 40)

	-- Fahrgestell: unsichtbar, trägt das ganze Gewicht, liegt tief (kippt nicht um)
	local fahrgestell = Instance.new("Part")
	fahrgestell.Name = "Fahrgestell"
	fahrgestell.Size = Vector3.new(4, 1, 6)
	fahrgestell.CFrame = CFrame.new(0, 1, 0)
	fahrgestell.Transparency = 1
	fahrgestell.CanCollide = false
	fahrgestell.CanQuery = false
	fahrgestell.CanTouch = false
	fahrgestell.CustomPhysicalProperties = PhysicalProperties.new(10, 0, 0)
	fahrgestell.Parent = modell
	modell.PrimaryPart = fahrgestell

	-- Vier unsichtbare Gleitkugeln (Reibung 0): rutschen über Kraterränder und Kanten
	local radius = 1.3
	for _, x in { -1, 1 } do
		for _, z in { -2.4, 2.4 } do
			local kugel = teil(modell, "Rad", Vector3.one * radius * 2, CFrame.new(x * (2.9 - radius), radius, z), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			kugel.Transparency = 1
			kugel.CanCollide = true
			kugel.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 100, 100)
		end
	end

	-- Ketten links und rechts, mit Laufrollen
	for _, x in { -1, 1 } do
		teil(modell, "Kette", Vector3.new(1.3, 1.6, 7), CFrame.new(x * 2.9, 0.8, 0), DUNKEL, Enum.Material.DiamondPlate)
		for _, z in { -2.6, -0.9, 0.9, 2.6 } do
			teil(modell, "Laufrolle", Vector3.new(1.4, 1.1, 1.1), CFrame.new(x * 2.9, 0.8, z), STAHL, Enum.Material.Metal, Enum.PartType.Cylinder)
		end
	end
	-- Wanne (Unterbau) und Kabinenboden
	teil(modell, "Wanne", Vector3.new(4.4, 1.2, 6.4), CFrame.new(0, 1.6, 0), farbe)
	teil(modell, "Boden", Vector3.new(5, 0.3, 5), CFrame.new(0, 2.35, 0.4), DUNKEL, Enum.Material.DiamondPlate)
	-- Kabine: vier Pfosten, Dach, Scheibe vorne
	local dachY = 7.6
	for _, x in { -2.3, 2.3 } do
		for _, z in { -2, 2.8 } do
			teil(modell, "Pfosten", Vector3.new(0.3, dachY - 2.5, 0.3), CFrame.new(x, (dachY + 2.5) / 2, z), DUNKEL)
		end
	end
	teil(modell, "Dach", Vector3.new(5.2, 0.4, 5.4), CFrame.new(0, dachY, 0.4), farbe)
	teil(modell, "Warnlicht", Vector3.new(0.6, 0.5, 0.6), CFrame.new(1.6, dachY + 0.45, 2), Color3.fromRGB(255, 150, 30), Enum.Material.Neon)
	local scheibe = teil(modell, "Scheibe", Vector3.new(4.4, 3, 0.15), CFrame.new(0, 5.6, -2), GLAS, Enum.Material.Glass)
	scheibe.Transparency = 0.7
	teil(modell, "Bruestung", Vector3.new(4.6, 1.4, 0.3), CFrame.new(0, 3.2, -2), farbe)
	-- Motor hinten mit Auspuff
	local motor = teil(modell, "Motor", Vector3.new(4.4, 2.4, 1.6), CFrame.new(0, 3.5, 3.6), farbe)
	teil(modell, "Gitter", Vector3.new(3.6, 1.6, 0.1), motor.CFrame * CFrame.new(0, 0, 0.82), DUNKEL, Enum.Material.DiamondPlate)
	local auspuff = teil(modell, "Auspuff", Vector3.new(2.4, 0.45, 0.45), CFrame.new(1.6, 5.6, 3.6) * CFrame.Angles(0, 0, math.rad(90)), DUNKEL, Enum.Material.Metal, Enum.PartType.Cylinder)
	local rauch = Instance.new("ParticleEmitter")
	rauch.Name = "Rauch"
	rauch.Color = ColorSequence.new(Color3.fromRGB(90, 90, 90))
	rauch.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1.6) })
	rauch.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
	rauch.Lifetime = NumberRange.new(0.8, 1.4)
	rauch.Speed = NumberRange.new(3, 5)
	rauch.EmissionDirection = Enum.NormalId.Right -- der Zylinder liegt auf der Seite: "rechts" ist oben
	rauch.Rate = 3
	rauch.Parent = auspuff

	-- Bohrarm vorne, leicht nach unten geneigt, mit drehendem Bohrkopf
	local arm = teil(modell, "Arm", Vector3.new(0.9, 0.9, 3.4), CFrame.new(0, 2.6, -4) * CFrame.Angles(math.rad(-18), 0, 0), DUNKEL)
	local armEnde = arm.CFrame * CFrame.new(0, 0, -1.7)
	-- Der Bohrkopf hängt an einem Weld (nicht WeldConstraint), damit der Client ihn drehen kann
	local bohrer = Instance.new("Part")
	bohrer.Name = "Bohrer"
	bohrer.Size = Vector3.new(2.4, 1.7, 1.7)
	bohrer.Shape = Enum.PartType.Cylinder
	bohrer.Color = STAHL
	bohrer.Material = Enum.Material.DiamondPlate
	bohrer.CanCollide = false
	bohrer.CanTouch = false
	bohrer.CanQuery = false
	bohrer.Massless = true
	bohrer.CFrame = armEnde * CFrame.new(0, 0, -1.2) * CFrame.Angles(0, math.rad(90), 0)
	bohrer.Parent = modell
	local drehWeld = Instance.new("Weld")
	drehWeld.Name = "BohrerDrehung"
	drehWeld.Part0 = arm
	drehWeld.Part1 = bohrer
	drehWeld.C0 = arm.CFrame:ToObjectSpace(bohrer.CFrame)
	drehWeld.Parent = bohrer
	-- Spitze und Windungen sitzen am Bohrkopf und drehen sich mit
	local spitze = Instance.new("Part")
	spitze.Name = "Spitze"
	spitze.Size = Vector3.new(1.2, 0.8, 0.8)
	spitze.Shape = Enum.PartType.Cylinder
	spitze.Color = Color3.fromRGB(200, 200, 205)
	spitze.Material = Enum.Material.Metal
	spitze.CanCollide = false
	spitze.CanTouch = false
	spitze.CanQuery = false
	spitze.Massless = true
	spitze.CFrame = bohrer.CFrame * CFrame.new(1.7, 0, 0)
	spitze.Parent = modell
	local spitzeWeld = Instance.new("WeldConstraint")
	spitzeWeld.Part0 = bohrer
	spitzeWeld.Part1 = spitze
	spitzeWeld.Parent = spitze
	for i = 0, 2 do
		local windung = Instance.new("Part")
		windung.Name = "Windung"
		windung.Size = Vector3.new(0.25, 2, 0.35)
		windung.Color = DUNKEL
		windung.Material = Enum.Material.Metal
		windung.CanCollide = false
		windung.CanTouch = false
		windung.CanQuery = false
		windung.Massless = true
		windung.CFrame = bohrer.CFrame * CFrame.new(-0.8 + i * 0.8, 0, 0) * CFrame.Angles(math.rad(i * 60), 0, math.rad(20))
		windung.Parent = modell
		local w = Instance.new("WeldConstraint")
		w.Part0 = bohrer
		w.Part1 = windung
		w.Parent = windung
	end

	-- Fahrersitz (VehicleSeat liest W/A/S/D, Steuerkreuz und Controller selbst aus)
	local sitz = Instance.new("VehicleSeat")
	sitz.Name = "Sitz"
	sitz.Size = Vector3.new(2, 1, 2)
	sitz.CFrame = CFrame.new(0, 2.9, 0.8)
	sitz.Color = DUNKEL
	sitz.Material = Enum.Material.Fabric
	sitz.HeadsUpDisplay = false
	sitz.MaxSpeed = 0 -- gefahren wird mit "Vorwaerts" und "Lenkung"
	sitz.Torque = 0
	sitz.Massless = true
	sitz.CanCollide = false
	sitz.Disabled = true -- nur über "Einsteigen", nicht aus Versehen beim Vorbeilaufen
	sitz.Parent = modell
	local sitzWeld = Instance.new("WeldConstraint")
	sitzWeld.Part0 = fahrgestell
	sitzWeld.Part1 = sitz
	sitzWeld.Parent = sitz
	teil(modell, "Lehne", Vector3.new(2, 2.2, 0.3), CFrame.new(0, 4.4, 1.9), DUNKEL, Enum.Material.Fabric)

	-- Antrieb wie bei den Autos: "Vorwaerts" schiebt, "Lenkung" dreht und hält gerade
	local antrieb = Instance.new("Attachment")
	antrieb.Name = "Antrieb"
	antrieb.Parent = fahrgestell
	local masse = fahrgestell:GetMass()
	local vorwaerts = Instance.new("LinearVelocity")
	vorwaerts.Name = "Vorwaerts"
	vorwaerts.Attachment0 = antrieb
	vorwaerts.RelativeTo = Enum.ActuatorRelativeTo.Attachment0
	vorwaerts.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	vorwaerts.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	vorwaerts.MaxAxesForce = Vector3.new(masse * 60, 0, masse * 60) -- nach oben/unten wirkt die Schwerkraft
	vorwaerts.VectorVelocity = Vector3.zero
	vorwaerts.Parent = fahrgestell
	local lenkung = Instance.new("AngularVelocity")
	lenkung.Name = "Lenkung"
	lenkung.Attachment0 = antrieb
	lenkung.RelativeTo = Enum.ActuatorRelativeTo.World
	lenkung.MaxTorque = masse * 7 * 7 * 20
	lenkung.AngularVelocity = Vector3.zero
	lenkung.Parent = fahrgestell

	for _, t in modell:GetDescendants() do
		if t:IsA("BasePart") and gruppenOk then
			t.CollisionGroup = FAHRZEUGE
		end
	end
	return modell
end

----------------------------------------------------------------------
-- Festmachen und Lösen
----------------------------------------------------------------------

local function festmachen(modell, fest)
	for _, t in modell:GetDescendants() do
		if t:IsA("BasePart") then
			t.Anchored = false
		end
	end
	modell.PrimaryPart.Anchored = fest -- es reicht, das Fahrgestell festzumachen (alles ist daran geschweißt)
	if fest then
		modell.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
		modell.PrimaryPart.AssemblyAngularVelocity = Vector3.zero
	end
end

----------------------------------------------------------------------
-- Abfragen
----------------------------------------------------------------------

function Grabmaschine.modell(spieler)
	local modell = maschinen[spieler]
	if modell and not modell.Parent then
		maschinen[spieler] = nil
		return nil
	end
	return modell
end

-- Sitzt der Spieler gerade in seiner eigenen Grabmaschine?
function Grabmaschine.sitztDrin(spieler)
	local modell = Grabmaschine.modell(spieler)
	local sitz = modell and modell:FindFirstChild("Sitz")
	local humanoid = spieler.Character and spieler.Character:FindFirstChildOfClass("Humanoid")
	return sitz ~= nil and humanoid ~= nil and sitz.Occupant == humanoid
end

----------------------------------------------------------------------
-- Entfernen, Einsteigen, Rufen
----------------------------------------------------------------------

function Grabmaschine.entfernen(spieler)
	local modell = maschinen[spieler]
	maschinen[spieler] = nil
	if modell then
		modell:Destroy() -- wer drin sitzt, steht danach einfach auf dem Boden
	end
end

local function einsteigen(spieler, modell)
	local sitz = modell:FindFirstChild("Sitz")
	local humanoid = spieler.Character and spieler.Character:FindFirstChildOfClass("Humanoid")
	if not sitz or not humanoid or humanoid.Health <= 0 or sitz.Occupant then
		return false
	end
	if humanoid.SeatPart then
		return false -- sitzt schon woanders (Auto, Bus)
	end
	sitz.Disabled = false
	sitz:Sit(humanoid)
	return true
end

local function sitzVorbereiten(spieler, modell)
	local sitz = modell:FindFirstChild("Sitz")
	local fahrgestell = modell.PrimaryPart
	sitz:SetAttribute("MaschinenBesitzer", spieler.UserId)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Einsteigen"
	prompt.ActionText = "Einsteigen"
	prompt.ObjectText = "Grabmaschine"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = sitz
	prompt.Triggered:Connect(function(wer)
		if wer == spieler then
			einsteigen(spieler, modell)
		end
	end)

	local letzterFahrer = nil
	sitz:GetPropertyChangedSignal("Occupant"):Connect(function()
		local humanoid = sitz.Occupant
		if humanoid then
			local wer = Players:GetPlayerFromCharacter(humanoid.Parent)
			if wer ~= spieler then
				-- Nur der Besitzer darf rein
				task.defer(function()
					local schweiss = sitz:FindFirstChild("SeatWeld")
					if schweiss then
						schweiss:Destroy()
					end
					humanoid.Sit = false
				end)
				return
			end
			letzterFahrer = humanoid
			prompt.Enabled = false
			-- Der Computer des Fahrers rechnet die Physik: Lenken ohne Verzögerung,
			-- und er kennt den Boden der Grube.
			festmachen(modell, false)
			pcall(function()
				fahrgestell:SetNetworkOwner(spieler)
			end)
			return
		end
		-- Ausgestiegen: festmachen, damit sie nicht wegrutscht oder durch den Boden fällt
		festmachen(modell, true)
		sitz.Disabled = true
		prompt.Enabled = true
		local figur = letzterFahrer and letzterFahrer.Parent
		letzterFahrer = nil
		task.defer(function()
			-- Neben die Kette stellen, nicht oben aufs Dach
			if figur and figur.Parent and modell.Parent then
				figur:PivotTo(fahrgestell.CFrame * CFrame.new(-4.8, 3, 0.5))
			end
		end)
	end)
end

-- Wo stehen die Füße des Spielers? (Mitte unten, flach in Blickrichtung)
local function fussPunkt(figur)
	local wurzel = figur:FindFirstChild("HumanoidRootPart")
	local humanoid = figur:FindFirstChildOfClass("Humanoid")
	if not wurzel or not humanoid then
		return nil
	end
	local blick = wurzel.CFrame.LookVector * Vector3.new(1, 0, 1)
	if blick.Magnitude < 0.1 then
		blick = Vector3.new(0, 0, -1)
	end
	local fuss = wurzel.Position - Vector3.new(0, wurzel.Size.Y / 2 + humanoid.HipHeight, 0)
	return CFrame.lookAt(fuss, fuss + blick.Unit), wurzel
end

-- Ist über dem Spieler genug Platz? (In Läden, Häusern und unter Brücken passt die Maschine nicht hin.)
local function platzNachOben(figur, wurzel)
	local strahl = RaycastParams.new()
	strahl.FilterType = Enum.RaycastFilterType.Exclude
	strahl.FilterDescendantsInstances = { figur, ordner }
	local treffer = workspace:Raycast(wurzel.Position, Vector3.new(0, Einstellungen.PlatzNachOben, 0), strahl)
	return treffer == nil
end

-- Maschine holen und einsteigen. Gibt ok und einen Hinweis-Text zurück.
function Grabmaschine.rufen(spieler, werkzeug)
	local figur = spieler.Character
	local humanoid = figur and figur:FindFirstChildOfClass("Humanoid")
	if not figur or not humanoid or humanoid.Health <= 0 then
		return false, nil
	end
	if Grabmaschine.sitztDrin(spieler) then
		return true, nil
	end
	if humanoid.SeatPart then
		return false, "Steig erst aus deinem Fahrzeug aus."
	end
	local boden, wurzel = fussPunkt(figur)
	if not boden then
		return false, nil
	end

	-- Steht die eigene Maschine noch in der Nähe? Dann einfach wieder einsteigen.
	local alt = Grabmaschine.modell(spieler)
	if alt and alt:GetAttribute("Grabmaschine") == werkzeug.Id and alt.PrimaryPart
		and (alt.PrimaryPart.Position - wurzel.Position).Magnitude <= Einstellungen.EinsteigenWeite then
		if einsteigen(spieler, alt) then
			return true, nil
		end
	end

	local jetzt = os.clock()
	if letztesRufen[spieler] and jetzt - letztesRufen[spieler] < Einstellungen.Pause then
		return false, nil
	end
	if not platzNachOben(figur, wurzel) then
		return false, "Hier ist kein Platz für die Grabmaschine. Geh nach draußen (am besten an die Grube)."
	end
	letztesRufen[spieler] = jetzt

	Grabmaschine.entfernen(spieler)
	local modell = Grabmaschine.bauen(werkzeug)
	modell.Name = "Grabmaschine_" .. spieler.Name
	modell:SetAttribute("Besitzer", spieler.UserId)
	-- Etwas über dem Boden hinstellen, dann setzt sie sich sanft ab
	modell:PivotTo(boden * CFrame.new(0, 0.3, 0))
	festmachen(modell, true)
	modell.Parent = ordner
	maschinen[spieler] = modell
	sitzVorbereiten(spieler, modell)
	einsteigen(spieler, modell)
	return true, nil
end

----------------------------------------------------------------------
-- Spieler kommen und gehen
----------------------------------------------------------------------

local function spielerKommt(spieler)
	-- Nach dem Sterben oder Neu-Spawnen ist die alte Maschine weg
	spieler.CharacterAdded:Connect(function(figur)
		Grabmaschine.entfernen(spieler)
		figurInGruppe(figur)
	end)
	if spieler.Character then
		figurInGruppe(spieler.Character)
	end
	spieler.CharacterRemoving:Connect(function()
		Grabmaschine.entfernen(spieler)
	end)
end

Players.PlayerAdded:Connect(spielerKommt)
for _, spieler in Players:GetPlayers() do
	spielerKommt(spieler)
end
Players.PlayerRemoving:Connect(function(spieler)
	Grabmaschine.entfernen(spieler)
	letztesRufen[spieler] = nil
end)

-- Damit GameConfig nicht als unbenutzt gilt (die Werkzeug-Daten kommen von dort)
Grabmaschine.werkzeug = function()
	for _, werkzeug in GameConfig.Werkzeuge do
		if werkzeug.Art == "Maschine" then
			return werkzeug
		end
	end
	return nil
end

return Grabmaschine
