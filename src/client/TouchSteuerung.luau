-- TouchSteuerung: Knöpfe auf dem Bildschirm für Handy und Tablet, an einer Stelle für alle.
--
-- Am PC drückt man Tasten (T, V, ...). Auf Handy und Tablet gibt es keine Tastatur, darum
-- zeigt dieses Modul dort runde Knöpfe rechts über dem Springen-Knopf an.
-- Jedes Client-Skript meldet seine Aktion EINMAL hier an und bekommt beides:
-- die Taste am PC und den Knopf auf dem Handy.
--
-- So meldet man eine Aktion an (Beispiel aus src/client/Abbau.client.luau):
--
--   local TouchSteuerung = require(script.Parent.TouchSteuerung)
--   local dynamitKnopf = TouchSteuerung.knopf("Dynamit", {
--       Text = "TNT",                         -- kurz, passt auf einen runden Knopf
--       Taste = Enum.KeyCode.T,               -- am PC (darf fehlen, dann nur der Knopf)
--       Farbe = Color3.fromRGB(200, 70, 50),  -- darf fehlen
--       Reihenfolge = 20,                     -- kleinere Zahl = näher am Springen-Knopf
--       Druecken = function() ... end,        -- beim Drücken (Taste oder Finger)
--       Loslassen = function() ... end,       -- darf fehlen; zum Gedrückthalten
--       Sichtbar = false,                     -- darf fehlen (dann sichtbar)
--   })
--   dynamitKnopf:sichtbar(true)   -- Knopf ein- oder ausblenden (Taste bleibt immer an)
--   dynamitKnopf:text("TNT 3")    -- Beschriftung ändern
--
-- Weitere Helfer:
--   TouchSteuerung.istTouch()                    -> true auf Handy und Tablet
--   TouchSteuerung.Geaendert                     -> Signal, wenn zwischen Maus und Finger gewechselt wird
--   TouchSteuerung.fensterAnpassen(fenster)      -> Fenster wird kleiner, wenn es nicht auf den Bildschirm passt
--   TouchSteuerung.hudAnpassen(kasten)           -> Anzeigen werden auf kleinen Handys etwas kleiner
--   TouchSteuerung.position(objekt, amPC, amHandy) -> andere Position auf dem Handy (z. B. weg vom Steuerkreuz)
--   TouchSteuerung.tasteText(taste)              -> " (T)" am PC, "" auf dem Handy (für Beschriftungen)

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local spieler = Players.LocalPlayer
local kamera = workspace.CurrentCamera

local TouchSteuerung = {}

----------------------------------------------------------------------
-- Maus oder Finger?
----------------------------------------------------------------------

local geaendertEvent = Instance.new("BindableEvent")
TouchSteuerung.Geaendert = geaendertEvent.Event

-- Handy/Tablet: Touch ja, Tastatur nein. Studio-Geräte-Emulation zählt auch als Handy.
local touchModus = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

function TouchSteuerung.istTouch()
	return touchModus
end

local function modusSetzen(neu)
	if neu ~= touchModus then
		touchModus = neu
		geaendertEvent:Fire(neu)
	end
end

-- Laptop mit Touchscreen: Wer gerade tippt, bekommt Knöpfe; wer die Maus nimmt, nicht mehr.
UserInputService.LastInputTypeChanged:Connect(function(art)
	if art == Enum.UserInputType.Touch then
		modusSetzen(true)
	elseif art == Enum.UserInputType.Keyboard or art == Enum.UserInputType.MouseButton1 or art == Enum.UserInputType.MouseMovement then
		if UserInputService.KeyboardEnabled then
			modusSetzen(false)
		end
	end
end)

-- Kleiner Bildschirm (Handy quer ist etwa 400 hoch, Tablet etwa 750)
function TouchSteuerung.istKlein()
	local groesse = kamera.ViewportSize
	return math.min(groesse.X, groesse.Y) < 500
end

function TouchSteuerung.tasteText(taste)
	if touchModus or not taste then
		return ""
	end
	return " (" .. taste.Name .. ")"
end

----------------------------------------------------------------------
-- Die Knopf-Leiste rechts über dem Springen-Knopf
----------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "TouchKnoepfe"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = spieler:WaitForChild("PlayerGui")

local leiste = Instance.new("Frame")
leiste.Name = "Leiste"
leiste.AnchorPoint = Vector2.new(1, 1)
leiste.BackgroundTransparency = 1
leiste.Parent = gui

local raster = Instance.new("UIGridLayout")
raster.FillDirection = Enum.FillDirection.Vertical
raster.StartCorner = Enum.StartCorner.BottomRight
raster.HorizontalAlignment = Enum.HorizontalAlignment.Right
raster.VerticalAlignment = Enum.VerticalAlignment.Bottom
raster.SortOrder = Enum.SortOrder.LayoutOrder
raster.FillDirectionMaxCells = 3 -- höchstens 3 übereinander, dann die nächste Spalte links daneben
raster.Parent = leiste

-- Leiste so legen, dass sie genau über dem Springen-Knopf von Roblox sitzt
local function leisteAnordnen()
	local klein = TouchSteuerung.istKlein()
	local knopfGroesse = if klein then 58 else 78
	local abstand = if klein then 8 else 12
	raster.CellSize = UDim2.fromOffset(knopfGroesse, knopfGroesse)
	raster.CellPadding = UDim2.fromOffset(abstand, abstand)
	leiste.Size = UDim2.fromOffset(3 * (knopfGroesse + abstand), 3 * (knopfGroesse + abstand))

	-- Roblox legt den Springen-Knopf so: klein (70) unten rechts, groß (120) etwas höher
	local rechts, unten = if klein then 20 else 40, if klein then 100 else 220
	local springen = gui.Parent:FindFirstChild("TouchGui")
	springen = springen and springen:FindFirstChild("JumpButton", true)
	if springen and springen.AbsoluteSize.Y > 0 then
		local inset = GuiService:GetGuiInset()
		local bildschirm = kamera.ViewportSize
		local oben = springen.AbsolutePosition.Y + inset.Y
		unten = math.max(unten, bildschirm.Y - oben + abstand)
		rechts = math.max(8, bildschirm.X - (springen.AbsolutePosition.X + springen.AbsoluteSize.X))
	end
	leiste.Position = UDim2.new(1, -rechts, 1, -unten)
end
kamera:GetPropertyChangedSignal("ViewportSize"):Connect(leisteAnordnen)
leisteAnordnen()
-- Der Springen-Knopf entsteht erst kurz nach dem Start: dann noch einmal anordnen
task.delay(2, leisteAnordnen)
gui.Parent.ChildAdded:Connect(function(kind)
	if kind.Name == "TouchGui" then
		task.delay(0.5, leisteAnordnen)
	end
end)

local knoepfe = {} -- id -> Eintrag

local function sichtbarkeitAktualisieren(eintrag)
	eintrag.Knopf.Visible = touchModus and eintrag.Sichtbar
end

TouchSteuerung.Geaendert:Connect(function()
	for _, eintrag in knoepfe do
		sichtbarkeitAktualisieren(eintrag)
	end
	leisteAnordnen()
end)

local Eintrag = {}
Eintrag.__index = Eintrag

function Eintrag:sichtbar(ja)
	self.Sichtbar = ja and true or false
	if not self.Sichtbar and self.Gedrueckt then
		-- Knopf verschwindet, während der Finger drauf ist: als losgelassen zählen
		self.Gedrueckt = false
		if self.Loslassen then
			task.spawn(self.Loslassen)
		end
	end
	sichtbarkeitAktualisieren(self)
end

function Eintrag:text(neu)
	self.Knopf.Text = neu
end

function Eintrag:farbe(neu)
	self.Knopf.BackgroundColor3 = neu
end

function Eintrag:entfernen()
	ContextActionService:UnbindAction("Touch_" .. self.Id)
	self.Knopf:Destroy()
	knoepfe[self.Id] = nil
end

local function druecken(eintrag)
	if eintrag.Gedrueckt then
		return
	end
	eintrag.Gedrueckt = true
	eintrag.Knopf.BackgroundTransparency = 0.05
	task.spawn(eintrag.Druecken)
end

local function loslassen(eintrag)
	if not eintrag.Gedrueckt then
		return
	end
	eintrag.Gedrueckt = false
	eintrag.Knopf.BackgroundTransparency = 0.3
	if eintrag.Loslassen then
		task.spawn(eintrag.Loslassen)
	end
end

function TouchSteuerung.knopf(id, optionen)
	if knoepfe[id] then
		knoepfe[id]:entfernen()
	end

	local k = Instance.new("TextButton")
	k.Name = id
	k.LayoutOrder = optionen.Reihenfolge or 50
	k.BackgroundColor3 = optionen.Farbe or Color3.fromRGB(60, 52, 44)
	k.BackgroundTransparency = 0.3
	k.AutoButtonColor = false
	k.Font = Enum.Font.GothamBold
	k.TextScaled = true
	k.TextColor3 = Color3.new(1, 1, 1)
	k.TextStrokeTransparency = 0.5
	k.Text = optionen.Text or id
	k.Parent = leiste

	local rund = Instance.new("UICorner")
	rund.CornerRadius = UDim.new(1, 0)
	rund.Parent = k
	local rand = Instance.new("UIStroke")
	rand.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rand.Color = Color3.new(1, 1, 1)
	rand.Transparency = 0.4
	rand.Thickness = 2
	rand.Parent = k
	local innen = Instance.new("UIPadding")
	innen.PaddingLeft = UDim.new(0.14, 0)
	innen.PaddingRight = UDim.new(0.14, 0)
	innen.PaddingTop = UDim.new(0.28, 0)
	innen.PaddingBottom = UDim.new(0.28, 0)
	innen.Parent = k

	local eintrag = setmetatable({
		Id = id,
		Knopf = k,
		Druecken = optionen.Druecken,
		Loslassen = optionen.Loslassen,
		Sichtbar = optionen.Sichtbar ~= false,
		Gedrueckt = false,
	}, Eintrag)
	knoepfe[id] = eintrag
	sichtbarkeitAktualisieren(eintrag)

	-- Finger auf dem Knopf. Loslassen zählt auch, wenn der Finger inzwischen vom Knopf gerutscht ist.
	local finger = nil
	k.InputBegan:Connect(function(eingabe)
		local art = eingabe.UserInputType
		if art == Enum.UserInputType.Touch or art == Enum.UserInputType.MouseButton1 then
			finger = eingabe
			druecken(eintrag)
		end
	end)
	UserInputService.InputEnded:Connect(function(eingabe)
		if finger and (eingabe == finger or eingabe.UserInputType == Enum.UserInputType.MouseButton1 and finger.UserInputType == eingabe.UserInputType) then
			finger = nil
			loslassen(eintrag)
		end
	end)

	-- Die Taste am PC. ContextActionService feuert nicht, während man im Chat tippt.
	if optionen.Taste then
		ContextActionService:BindAction("Touch_" .. id, function(_, zustand)
			if zustand == Enum.UserInputState.Begin then
				druecken(eintrag)
			elseif zustand == Enum.UserInputState.End or zustand == Enum.UserInputState.Cancel then
				loslassen(eintrag)
			end
			return Enum.ContextActionResult.Pass -- andere Skripte dürfen die Taste auch noch sehen
		end, false, optionen.Taste)
	end

	return eintrag
end

----------------------------------------------------------------------
-- Fenster und Anzeigen an kleine Bildschirme anpassen
----------------------------------------------------------------------

-- Fenster in der Bildschirmmitte: wird verkleinert, bis es auf den Bildschirm passt.
-- Klappt auch mit AutomaticSize (dann zählt die echte Größe des Fensters).
function TouchSteuerung.fensterAnpassen(fenster, breite, hoehe)
	local skalierung = fenster:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	skalierung.Parent = fenster
	local function anpassen()
		local bildschirm = kamera.ViewportSize
		local inset = GuiService:GetGuiInset()
		local alt = math.max(skalierung.Scale, 0.01)
		-- AbsoluteSize ist schon skaliert: durch die alte Skalierung teilen = echte Größe
		local b = breite or fenster.AbsoluteSize.X / alt
		local h = hoehe or fenster.AbsoluteSize.Y / alt
		if b <= 0 or h <= 0 then
			return
		end
		local neu = math.min(1, (bildschirm.X - 20) / b, (bildschirm.Y - inset.Y - 20) / h)
		if math.abs(neu - skalierung.Scale) > 0.01 then
			skalierung.Scale = neu
		end
	end
	kamera:GetPropertyChangedSignal("ViewportSize"):Connect(anpassen)
	if not breite or not hoehe then
		fenster:GetPropertyChangedSignal("AbsoluteSize"):Connect(anpassen)
	end
	fenster:GetPropertyChangedSignal("Visible"):Connect(anpassen)
	anpassen()
	return skalierung
end

-- Anzeigen am Rand (Gold, Steine, Werkzeug): auf kleinen Handys auf 75 % verkleinern
function TouchSteuerung.hudAnpassen(objekt)
	local skalierung = Instance.new("UIScale")
	skalierung.Parent = objekt
	local function anpassen()
		skalierung.Scale = if TouchSteuerung.istKlein() then 0.75 else 1
	end
	kamera:GetPropertyChangedSignal("ViewportSize"):Connect(anpassen)
	anpassen()
	return skalierung
end

-- Andere Stelle auf dem Handy, z. B. damit unten links nichts unter dem Steuerkreuz liegt.
-- amHandy darf auch eine Funktion sein, die die Position liefert.
function TouchSteuerung.position(objekt, amPC, amHandy, ankerAmHandy)
	local ankerAmPC = objekt.AnchorPoint
	local function setzen()
		if touchModus then
			objekt.Position = if type(amHandy) == "function" then amHandy() else amHandy
			objekt.AnchorPoint = ankerAmHandy or ankerAmPC
		else
			objekt.Position = amPC
			objekt.AnchorPoint = ankerAmPC
		end
	end
	TouchSteuerung.Geaendert:Connect(setzen)
	kamera:GetPropertyChangedSignal("ViewportSize"):Connect(setzen)
	setzen()
end

return TouchSteuerung
