-- Linienbus: fährt nach Fahrplan über die Hauptstraße und kostet nichts.
--
-- Fahrplan (Einstellungen in GameConfig.Bus):
--   - Alle 3 Minuten fährt der Bus an der Grube los.
--   - Er hält an jeder Haltestelle (Stadt bei der Werkstatt), fährt bis zur Mauer,
--     wendet und fährt denselben Weg zurück zur Grube. Dort wartet er auf die nächste Abfahrt.
--   - An jeder Haltestelle zeigt ein Schild, wann der Bus kommt.
--
-- Mitfahren: Am Bus E drücken ("Einsteigen"), dann sitzt man auf einem freien Platz.
-- Aussteigen: Leertaste.
--
-- Wie er fährt: Die Position des Busses hängt nur von der Uhrzeit des Servers ab. So weiß jedes
-- Schild genau, wann er kommt. Der Bus wird mit AlignPosition/AlignOrientation an die richtige
-- Stelle gezogen (dadurch sieht die Fahrt auf allen Bildschirmen flüssig aus).
-- Alle Teile des Busses sind nicht fest (CanCollide = false): Er schiebt niemanden von der Straße.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local BauHelfer = require(script.Parent.BauHelfer)
local FahrzeugModelle = require(script.Parent.FahrzeugModelle)
local Kollision = require(script.Parent.Kollision)

local Bus = GameConfig.Bus
local HOEHE = 1.25 -- Höhe des Fahrgestells über null (Straße liegt bei 0.2)
local SPUR = 4 -- Richtung Mauer fährt er auf Z = +4, zurück auf Z = -4

----------------------------------------------------------------------
-- Der Fahrplan: eine Liste von Abschnitten, die nacheinander passieren
----------------------------------------------------------------------
-- Jeder Abschnitt: { Dauer = Sekunden, Ort = function(anteil 0..1) -> CFrame, Halt = Nummer oder nil, Ziel = Text }

local halte = Bus.Haltestellen
local abschnitte = {}

local OSTEN = CFrame.Angles(0, -math.pi / 2, 0) -- vorne (-Z) zeigt nach +X

local function stehen(x, nachOsten)
	if nachOsten then
		return CFrame.new(x, HOEHE, SPUR) * OSTEN
	end
	return CFrame.new(x, HOEHE, -SPUR) * OSTEN * CFrame.Angles(0, math.pi, 0)
end

local function fahrt(vonX, bisX, nachOsten)
	local dauer = math.abs(bisX - vonX) / Bus.Tempo * 1.4
	table.insert(abschnitte, {
		Dauer = dauer,
		Ort = function(anteil)
			-- sanft anfahren und bremsen
			local weich = (1 - math.cos(math.pi * anteil)) / 2
			return stehen(vonX + (bisX - vonX) * weich, nachOsten)
		end,
	})
end

local function halt(nummer, nachOsten, dauer)
	local x = halte[nummer].X
	-- Wohin fährt der Bus als Nächstes? An den Enden geht es zurück.
	local ziel = if nachOsten then halte[#halte].Name else halte[1].Name
	if nummer == #halte then
		ziel = halte[1].Name
	elseif nummer == 1 then
		ziel = halte[#halte].Name
	end
	table.insert(abschnitte, {
		Dauer = dauer,
		Halt = nummer,
		Ziel = ziel,
		Ort = function()
			return stehen(x, nachOsten)
		end,
	})
end

-- Wenden: um die Straßenmitte drehen, von einer Spur auf die andere
local function wenden(x, vonWinkel)
	table.insert(abschnitte, {
		Dauer = Bus.WendeZeit,
		Ort = function(anteil)
			local weich = (1 - math.cos(math.pi * anteil)) / 2
			local winkel = vonWinkel + math.pi * weich
			return CFrame.new(x, HOEHE, 0) * CFrame.Angles(0, winkel, 0) * CFrame.new(0, 0, SPUR) * OSTEN
		end,
	})
end

-- Hin: Grube -> ... -> Mauer
for nummer = 1, #halte - 1 do
	fahrt(halte[nummer].X, halte[nummer + 1].X, true)
	if nummer + 1 < #halte then
		halt(nummer + 1, true, Bus.HalteZeit)
	end
end
-- An der Mauer: alle aussteigen lassen, wenden, neue Fahrgäste einsteigen lassen
halt(#halte, true, Bus.HalteZeit / 2)
wenden(halte[#halte].X, 0)
halt(#halte, false, Bus.HalteZeit / 2)
-- Zurück: Mauer -> ... -> Grube
for nummer = #halte, 2, -1 do
	fahrt(halte[nummer].X, halte[nummer - 1].X, false)
	if nummer - 1 > 1 then
		halt(nummer - 1, false, Bus.HalteZeit)
	end
end
halt(1, false, 4)
wenden(halte[1].X, math.pi)

-- Der Rest des Takts: an der Grube warten
local gesamt = 0
for _, abschnitt in abschnitte do
	gesamt += abschnitt.Dauer
end
local takt = math.max(Bus.Takt, gesamt + 20)
halt(1, true, takt - gesamt)

-- Abschnitt und Anteil für einen Zeitpunkt im Takt
local function wo(zeit)
	local t = zeit % takt
	for _, abschnitt in abschnitte do
		if t < abschnitt.Dauer then
			return abschnitt, t / abschnitt.Dauer, abschnitt.Dauer - t
		end
		t -= abschnitt.Dauer
	end
	local letzter = abschnitte[#abschnitte]
	return letzter, 1, 0
end

-- Wann hält der Bus als Nächstes an dieser Haltestelle?
-- Ergebnis: istDa (true/false), Sekunden (bis er kommt oder bis er abfährt), Ziel
local function naechsterHalt(nummer, zeit)
	local t = zeit % takt
	local start = 0
	for runde = 0, 1 do
		for _, abschnitt in abschnitte do
			local von = start + runde * takt
			local bis = von + abschnitt.Dauer
			if abschnitt.Halt == nummer and bis > t then
				if von <= t then
					return true, bis - t, abschnitt.Ziel
				end
				return false, von - t, abschnitt.Ziel
			end
			start += abschnitt.Dauer
		end
		start = 0
	end
	return false, 0, ""
end

----------------------------------------------------------------------
-- Den Bus bauen
----------------------------------------------------------------------

local ordner = BauHelfer.neuerOrdner("Linienbus", workspace) -- heißt weiter so (die Postkutsche liegt darin)
local bus = FahrzeugModelle.busBauen()
local fahrgestell = bus.PrimaryPart

local punkt = Instance.new("Attachment")
punkt.Name = "Ziehen"
punkt.Parent = fahrgestell

local ziehen = Instance.new("AlignPosition")
ziehen.Mode = Enum.PositionAlignmentMode.OneAttachment
ziehen.Attachment0 = punkt
ziehen.RigidityEnabled = true -- fährt genau dahin, wo der Fahrplan sagt
ziehen.Parent = fahrgestell

local drehen = Instance.new("AlignOrientation")
drehen.Mode = Enum.OrientationAlignmentMode.OneAttachment
drehen.Attachment0 = punkt
drehen.RigidityEnabled = true
drehen.Parent = fahrgestell

local abschnitt, anteil = wo(workspace:GetServerTimeNow())
bus:PivotTo(abschnitt.Ort(anteil))
Kollision.einrichten()
Kollision.fahrzeug(bus) -- fährt durch Spieler und andere Wagen hindurch
bus.Parent = ordner

local function serverRechnet()
	pcall(function()
		fahrgestell:SetNetworkOwner(nil) -- der Server bewegt den Bus, nicht ein Fahrgast
	end)
end
serverRechnet()

local sitze = {}
for _, teil in bus:GetChildren() do
	if teil:IsA("Seat") then
		table.insert(sitze, teil)
		teil:GetPropertyChangedSignal("Occupant"):Connect(function()
			task.defer(serverRechnet)
		end)
	end
end

-- Einsteigen: ein Knopf in der Mitte des Busses setzt dich auf einen freien Platz
local tuer = bus:FindFirstChild("Boden")
local einsteigen = Instance.new("ProximityPrompt")
einsteigen.Name = "Einsteigen"
einsteigen.ActionText = "Einsteigen"
einsteigen.ObjectText = "Postkutsche"
einsteigen.KeyboardKeyCode = Enum.KeyCode.E
einsteigen.MaxActivationDistance = 16
einsteigen.RequiresLineOfSight = false
einsteigen.Parent = tuer

einsteigen.Triggered:Connect(function(spieler)
	local humanoid = spieler.Character and spieler.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or humanoid.SeatPart then
		return
	end
	for _, sitz in sitze do
		if not sitz.Occupant then
			sitz:Sit(humanoid)
			return
		end
	end
end)

----------------------------------------------------------------------
-- Haltestellen-Schilder
----------------------------------------------------------------------

local schilder = {}
local schilderOrdner = BauHelfer.neuerOrdner("Haltestellen", workspace:FindFirstChild("Karte") or workspace)

for nummer, halteInfo in halte do
	local x, z = halteInfo.X, -(GameConfig.StrassenBreite / 2 + 2.5)
	BauHelfer.neuesTeil("Mast", Vector3.new(0.5, 9, 0.5), Vector3.new(x, 4.5, z), Color3.fromRGB(60, 60, 65), Enum.Material.Metal, schilderOrdner)
	local tafel = BauHelfer.neuesTeil("Tafel", Vector3.new(2.4, 2.4, 0.3), Vector3.new(x, 8.2, z), Color3.fromRGB(250, 210, 40), Enum.Material.SmoothPlastic, schilderOrdner)
	for _, seite in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = seite
		gui.CanvasSize = Vector2.new(100, 100)
		gui.Parent = tafel
		local h = Instance.new("TextLabel")
		h.Size = UDim2.fromScale(1, 1)
		h.BackgroundTransparency = 1
		h.Font = Enum.Font.GothamBlack
		h.TextScaled = true
		h.TextColor3 = Color3.fromRGB(30, 120, 60)
		h.Text = "H"
		h.Parent = gui
	end

	-- Anzeige über dem Schild: Name und wann der Bus kommt
	local anzeige = Instance.new("BillboardGui")
	anzeige.Size = UDim2.fromOffset(260, 70)
	anzeige.StudsOffset = Vector3.new(0, 3.2, 0)
	anzeige.MaxDistance = 160
	anzeige.Parent = tafel
	local rahmen = Instance.new("Frame")
	rahmen.Size = UDim2.fromScale(1, 1)
	rahmen.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
	rahmen.BackgroundTransparency = 0.25
	rahmen.Parent = anzeige
	local ecke = Instance.new("UICorner")
	ecke.CornerRadius = UDim.new(0, 8)
	ecke.Parent = rahmen
	local titel = Instance.new("TextLabel")
	titel.Size = UDim2.new(1, -10, 0.45, 0)
	titel.Position = UDim2.fromOffset(5, 3)
	titel.BackgroundTransparency = 1
	titel.Font = Enum.Font.GothamBold
	titel.TextScaled = true
	titel.TextColor3 = Color3.fromRGB(250, 210, 40)
	titel.Text = "Haltestelle " .. halteInfo.Name
	titel.Parent = rahmen
	local zeit = Instance.new("TextLabel")
	zeit.Size = UDim2.new(1, -10, 0.45, 0)
	zeit.Position = UDim2.new(0, 5, 0.5, 0)
	zeit.BackgroundTransparency = 1
	zeit.Font = Enum.Font.GothamMedium
	zeit.TextScaled = true
	zeit.TextColor3 = Color3.new(1, 1, 1)
	zeit.Parent = rahmen
	schilder[nummer] = zeit
end

local function uhrzeit(sekunden)
	sekunden = math.max(0, math.ceil(sekunden))
	return string.format("%d:%02d", sekunden // 60, sekunden % 60)
end

local function schilderAktualisieren(jetzt)
	for nummer, text in schilder do
		local istDa, sekunden, ziel = naechsterHalt(nummer, jetzt)
		if istDa then
			text.Text = "Kutsche nach " .. ziel .. ": Abfahrt in " .. uhrzeit(sekunden)
			text.TextColor3 = Color3.fromRGB(120, 230, 120)
		else
			text.Text = "Kutsche nach " .. ziel .. " kommt in " .. uhrzeit(sekunden)
			text.TextColor3 = Color3.new(1, 1, 1)
		end
	end
end

----------------------------------------------------------------------
-- Fahren: jedes Bild an die Stelle aus dem Fahrplan
----------------------------------------------------------------------

local naechstesSchild = 0
RunService.Heartbeat:Connect(function()
	local jetzt = workspace:GetServerTimeNow()
	local a, wieWeit = wo(jetzt)
	local ziel = a.Ort(wieWeit)
	ziehen.Position = ziel.Position
	drehen.CFrame = ziel.Rotation
	-- Hängt der Bus irgendwo fest (sollte nicht passieren), springt er an die richtige Stelle
	if (fahrgestell.Position - ziel.Position).Magnitude > 25 then
		bus:PivotTo(ziel)
	end
	if jetzt >= naechstesSchild then
		naechstesSchild = jetzt + 0.5
		schilderAktualisieren(jetzt)
	end
end)

Players.PlayerRemoving:Connect(function()
	task.defer(serverRechnet)
end)

print("[Server] Linienbus fährt alle " .. math.floor(takt) .. " Sekunden (eine Runde dauert " .. math.floor(gesamt) .. " Sekunden)")
