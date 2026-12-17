-- Grabmaschine (Client): Fahren mit der Grabmaschine, Bohrkopf drehen, Hinweis unten.
--
-- Sitzt du in deiner Grabmaschine, rechnet dein Computer ihre Physik (der Server gibt sie dir).
-- Wie bei den Autos stellen wir jedes Bild "Vorwaerts" (Tempo) und "Lenkung" (Drehen) neu ein.
-- W/S und A/D liest der Fahrersitz selbst aus (ThrottleFloat/SteerFloat). Das klappt auch mit
-- dem Steuerkreuz auf dem Handy und mit einem Controller.
-- Anders als ein Auto hat die Maschine Ketten: Sie dreht sich auch im Stand.
--
-- Gebohrt wird wie immer mit der Maus (Handy: Knopf "Graben"), siehe Abbau.client.luau.
-- Das Modell und das Ein- und Aussteigen macht der Server (src/server/Grabmaschine.luau).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Einstellungen = require(ReplicatedStorage.Shared.GrabmaschineConfig)
local TouchSteuerung = require(script.Parent.TouchSteuerung)
local Untergrund = require(ReplicatedStorage.Shared.Untergrund)

local spieler = Players.LocalPlayer

local BOHR_NACHLAUF = 0.35 -- so lange dreht der Bohrer nach dem letzten Bohr-Stoß weiter

----------------------------------------------------------------------
-- Hinweis unten in der Mitte
----------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "Grabmaschine"
gui.ResetOnSpawn = false
gui.Parent = spieler:WaitForChild("PlayerGui")

local hinweis = Instance.new("TextLabel")
hinweis.Name = "Hinweis"
hinweis.AnchorPoint = Vector2.new(0.5, 1)
hinweis.Position = UDim2.new(0.5, 0, 1, -20)
hinweis.Size = UDim2.fromOffset(620, 40)
hinweis.BackgroundColor3 = Color3.fromRGB(40, 35, 30)
hinweis.BackgroundTransparency = 0.3
hinweis.Font = Enum.Font.GothamBold
hinweis.TextSize = 17
hinweis.TextColor3 = Color3.fromRGB(235, 230, 220)
hinweis.TextStrokeTransparency = 0.4
hinweis.TextWrapped = true
hinweis.Visible = false
hinweis.Parent = gui
do
	local ecke = Instance.new("UICorner")
	ecke.CornerRadius = UDim.new(0, 10)
	ecke.Parent = hinweis
end
TouchSteuerung.hudAnpassen(hinweis)

local function maschineAusgeruestet()
	local werkzeug = GameConfig.werkzeug(spieler:GetAttribute("Werkzeug") or "")
	return werkzeug ~= nil and werkzeug.Art == "Maschine" and not spieler:GetAttribute("WerkzeugWeg")
end

----------------------------------------------------------------------
-- Fahren
----------------------------------------------------------------------

local fahrt = nil -- Verbindung, solange man fährt

local function fahrtBeenden()
	if fahrt then
		fahrt:Disconnect()
		fahrt = nil
	end
end

local function fahrtStarten(sitz)
	fahrtBeenden()
	local modell = sitz.Parent
	local fahrgestell = modell and modell.PrimaryPart
	local vorwaerts = fahrgestell and fahrgestell:FindFirstChild("Vorwaerts")
	local lenkung = fahrgestell and fahrgestell:FindFirstChild("Lenkung")
	if not vorwaerts or not lenkung then
		return
	end
	local bohrer = modell:FindFirstChild("Bohrer")
	local drehWeld = bohrer and bohrer:FindFirstChild("BohrerDrehung")
	local grundC0 = drehWeld and drehWeld.C0
	local winkel = 0
	local tempo = 0

	-- Stufenhilfe wie bei den Autos: Kommt vorne (oder hinten) eine Kante, die nicht zu hoch ist,
	-- wird die Maschine darüber gehoben. So kommt man aus Kratern in der Grube wieder heraus.
	local _, groesse = modell:GetBoundingBox()
	local halbeLaenge = 3.6
	local strahl = RaycastParams.new()
	strahl.FilterType = Enum.RaycastFilterType.Exclude
	-- Büsche, Blumen und andere Deko, durch die man hindurchfährt, zählen nicht als Kante
	strahl.RespectCanCollide = true
	strahl.CollisionGroup = GameConfig.Kollision.Fahrzeuge
	local function kanteVorne(richtung)
		strahl.FilterDescendantsInstances = { modell, spieler.Character }
		local hoechste = nil
		for _, x in { -1, 0, 1 } do
			for _, abstand in { 0.5, 2 } do
				local punkt = fahrgestell.CFrame * Vector3.new(x * groesse.X * 0.35, Einstellungen.StufeMax + 1, richtung * -(halbeLaenge + abstand))
				local treffer = workspace:Raycast(punkt, Vector3.new(0, -(Einstellungen.StufeMax + 4), 0), strahl)
				if treffer and (not hoechste or treffer.Position.Y > hoechste) then
					hoechste = treffer.Position.Y
				end
			end
		end
		return hoechste
	end

	local bodenFaktor, bodenSeit = 1, 0
	fahrt = RunService.Heartbeat:Connect(function(dt)
		if not sitz.Parent or not fahrgestell.Parent then
			fahrtBeenden()
			return
		end
		local masse = fahrgestell.AssemblyMass
		vorwaerts.MaxAxesForce = Vector3.new(masse * 80, 0, masse * 80)

		local gas = sitz.ThrottleFloat -- 1 = W, -1 = S
		local lenken = sitz.SteerFloat -- 1 = D, -1 = A
		-- Auf Straßen schneller wie die Wagen. Im Gelände kein Abzug: die Ketten kommen überall durch.
		bodenSeit += dt
		if bodenSeit >= 0.1 then
			bodenSeit = 0
			local art, faktor = Untergrund.pruefen(fahrgestell, { modell, spieler.Character })
			bodenFaktor = if art == "Strasse" then faktor else 1
		end
		local hoechst = (modell:GetAttribute("Tempo") or Einstellungen.Tempo) * (spieler:GetAttribute("FahrTempoFaktor") or 1) * bodenFaktor

		local echt = fahrgestell.AssemblyLinearVelocity:Dot(fahrgestell.CFrame.LookVector)
		tempo = math.clamp(tempo, echt - 12, echt + 12)
		local ziel = 0
		if gas > 0 then
			ziel = hoechst * gas
		elseif gas < 0 then
			ziel = hoechst * Einstellungen.Rueckwaerts * gas
		end
		local rate = Einstellungen.Beschleunigung
		if ziel ~= 0 and math.sign(ziel) ~= math.sign(tempo) and math.abs(tempo) > 1 then
			rate = Einstellungen.Bremsen
		elseif ziel == 0 then
			rate = Einstellungen.Bremsen * 0.6 -- Ketten rollen kaum aus
		end
		if tempo < ziel then
			tempo = math.min(ziel, tempo + rate * dt)
		else
			tempo = math.max(ziel, tempo - rate * dt)
		end
		vorwaerts.VectorVelocity = Vector3.new(0, 0, -tempo)

		if math.abs(tempo) > 1 then
			local boden = fahrgestell.Position.Y - 1
			local kante = kanteVorne(if tempo > 0 then 1 else -1)
			local stufe = kante and kante - boden
			if stufe and stufe > 0.15 and stufe <= Einstellungen.StufeMax then
				local v = fahrgestell.AssemblyLinearVelocity
				local hoch = stufe * 10 + 6
				if v.Y < hoch then
					fahrgestell.AssemblyLinearVelocity = Vector3.new(v.X, hoch, v.Z)
				end
			end
		end

		-- Ketten: dreht auch im Stand. A = links, D = rechts.
		lenkung.AngularVelocity = Vector3.new(0, -lenken * Einstellungen.Drehen, 0)

		-- Bohrkopf dreht sich, solange gebohrt wird
		local letzter = spieler:GetAttribute("LetzterSchlag") or 0
		local bohrt = os.clock() - letzter < BOHR_NACHLAUF
		if drehWeld and grundC0 then
			winkel = (winkel + dt * (if bohrt then 25 else 1.5)) % (math.pi * 2)
			drehWeld.C0 = grundC0 * CFrame.Angles(winkel, 0, 0)
		end

		local aussteigen = if TouchSteuerung.istTouch() then "Springen = aussteigen" else "Leertaste = aussteigen"
		local bohren = if TouchSteuerung.istTouch() then "Graben = bohren" else "Klick = bohren"
		hinweis.Text = string.format("Grabmaschine   Tempo %d   ·   %s   ·   %s", math.floor(math.abs(echt) + 0.5), bohren, aussteigen)
	end)
end

local function figurVorbereiten(figur)
	local humanoid = figur:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	humanoid.Seated:Connect(function(sitzt, sitz)
		if sitzt and sitz and sitz:IsA("VehicleSeat") and sitz:GetAttribute("MaschinenBesitzer") == spieler.UserId then
			hinweis.Visible = true
			fahrtStarten(sitz)
		else
			fahrtBeenden()
		end
	end)
end

spieler.CharacterAdded:Connect(figurVorbereiten)
if spieler.Character then
	task.spawn(figurVorbereiten, spieler.Character)
end

-- Ausgerüstet, aber nicht drin: kurzer Hinweis, wie man einsteigt
task.spawn(function()
	while true do
		task.wait(0.5)
		local humanoid = spieler.Character and spieler.Character:FindFirstChildOfClass("Humanoid")
		local sitz = humanoid and humanoid.SeatPart
		local drin = sitz ~= nil and sitz:GetAttribute("MaschinenBesitzer") == spieler.UserId
		if drin then
			hinweis.Visible = true
		elseif maschineAusgeruestet() and not sitz then
			hinweis.Visible = true
			hinweis.Text = if TouchSteuerung.istTouch()
				then "Grabmaschine: Tipp auf \"Weg\" oder grab in der Grube, dann steigst du ein."
				else "Grabmaschine: Drück X oder klick in die Grube, dann steigst du ein."
		else
			hinweis.Visible = false
		end
	end
end)
