-- TestModus: Damit du beim Testen schnell über die Karte kommst.
-- Funktioniert NUR in Roblox Studio, nicht im veröffentlichten Spiel.
--
-- Tasten:
--   G = schnell laufen an/aus
--   F = fliegen an/aus
--   Beim Fliegen: W/A/S/D = Richtung (dahin, wo die Kamera schaut)
--                 Leertaste = hoch, Q = runter

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

-- Im echten Spiel soll niemand fliegen können: dann hört das Skript hier auf.
if not RunService:IsStudio() then
	return
end

local spieler = Players.LocalPlayer
local kamera = workspace.CurrentCamera

local NORMAL_LAUFEN = 16 -- Standard-Tempo in Roblox (mit "Flinke Füße" aus dem Skilltree etwas mehr)
local SCHNELL_LAUFEN = 120
local NORMAL_FLIEGEN = 60
local SCHNELL_FLIEGEN = 250

local schnell = false
local fliegt = false

-- Teile, die den Spieler beim Fliegen bewegen und gerade halten
local anker, schub, ausrichtung

----------------------------------------------------------------------
-- Kleiner Hinweis oben links auf dem Bildschirm
----------------------------------------------------------------------

local anzeige = Instance.new("ScreenGui")
anzeige.Name = "TestModusAnzeige"
anzeige.ResetOnSpawn = false
anzeige.Parent = spieler:WaitForChild("PlayerGui")

local hinweis = Instance.new("TextLabel")
hinweis.Size = UDim2.fromOffset(330, 50)
hinweis.Position = UDim2.fromOffset(10, 60)
hinweis.BackgroundColor3 = Color3.new(0, 0, 0)
hinweis.BackgroundTransparency = 0.4
hinweis.TextColor3 = Color3.new(1, 1, 1)
hinweis.Font = Enum.Font.GothamBold
hinweis.TextSize = 16
hinweis.Parent = anzeige

local function anzeigeAktualisieren()
	hinweis.Text = "Test-Modus  |  G: Schnell " .. (if schnell then "AN" else "aus")
		.. "\nF: Fliegen " .. (if fliegt then "AN (Leertaste/Q)" else "aus")
end

----------------------------------------------------------------------
-- Hilfsfunktionen
----------------------------------------------------------------------

local function holeFigur()
	local figur = spieler.Character
	if not figur then
		return nil, nil
	end
	return figur:FindFirstChildOfClass("Humanoid"), figur:FindFirstChild("HumanoidRootPart")
end

local function laufTempoSetzen()
	local humanoid = holeFigur()
	if humanoid then
		humanoid.WalkSpeed = if schnell then SCHNELL_LAUFEN else (spieler:GetAttribute("Laufen") or NORMAL_LAUFEN)
	end
end

local function fliegenStoppen()
	fliegt = false
	if anker then
		anker:Destroy() -- löscht auch Schub und Ausrichtung, weil sie im Anker liegen
		anker, schub, ausrichtung = nil, nil, nil
	end
	local humanoid = holeFigur()
	if humanoid then
		humanoid.PlatformStand = false -- wieder normal laufen
	end
	anzeigeAktualisieren()
end

local function fliegenStarten()
	local humanoid, wurzel = holeFigur()
	if not humanoid or not wurzel then
		return
	end
	fliegt = true
	humanoid.PlatformStand = true -- die Figur läuft nicht mehr selbst, wir steuern sie

	anker = Instance.new("Attachment")
	anker.Name = "FliegenAnker"
	anker.Parent = wurzel

	-- Schub: bewegt die Figur mit einer festen Geschwindigkeit
	schub = Instance.new("LinearVelocity")
	schub.Attachment0 = anker
	schub.MaxForce = math.huge
	schub.VectorVelocity = Vector3.zero
	schub.Parent = anker

	-- Ausrichtung: dreht die Figur in Blickrichtung der Kamera und hält sie aufrecht
	ausrichtung = Instance.new("AlignOrientation")
	ausrichtung.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ausrichtung.Attachment0 = anker
	ausrichtung.RigidityEnabled = true
	ausrichtung.Parent = anker

	anzeigeAktualisieren()
end

----------------------------------------------------------------------
-- Tasten abfragen
----------------------------------------------------------------------

UserInputService.InputBegan:Connect(function(eingabe, vomSpielBenutzt)
	-- Wenn gerade in ein Textfeld (z. B. Chat) getippt wird, nichts tun
	if vomSpielBenutzt then
		return
	end

	if eingabe.KeyCode == Enum.KeyCode.G then
		schnell = not schnell
		laufTempoSetzen()
		anzeigeAktualisieren()
	elseif eingabe.KeyCode == Enum.KeyCode.F then
		if fliegt then
			fliegenStoppen()
		else
			fliegenStarten()
		end
	end
end)

-- Jedes Bild: beim Fliegen die Richtung aus den gedrückten Tasten berechnen
RunService.RenderStepped:Connect(function()
	if not fliegt or not schub then
		return
	end

	local function gedrueckt(taste)
		return if UserInputService:IsKeyDown(taste) then 1 else 0
	end

	local blick = kamera.CFrame
	local richtung = blick.LookVector * (gedrueckt(Enum.KeyCode.W) - gedrueckt(Enum.KeyCode.S))
		+ blick.RightVector * (gedrueckt(Enum.KeyCode.D) - gedrueckt(Enum.KeyCode.A))
		+ Vector3.yAxis * (gedrueckt(Enum.KeyCode.Space) - gedrueckt(Enum.KeyCode.Q))

	local tempo = if schnell then SCHNELL_FLIEGEN else NORMAL_FLIEGEN
	if richtung.Magnitude > 0 then
		schub.VectorVelocity = richtung.Unit * tempo
	else
		schub.VectorVelocity = Vector3.zero -- in der Luft stehen bleiben
	end

	-- Figur aufrecht halten und in Blickrichtung drehen
	local flacherBlick = Vector3.new(blick.LookVector.X, 0, blick.LookVector.Z)
	if flacherBlick.Magnitude > 0.01 then
		ausrichtung.CFrame = CFrame.lookAt(Vector3.zero, flacherBlick)
	end
end)

-- Nach dem Wiederbeleben (z. B. ins Wasser gefallen): Tempo behalten, Fliegen aus
spieler.CharacterAdded:Connect(function(figur)
	figur:WaitForChild("Humanoid")
	fliegt = false
	anker, schub, ausrichtung = nil, nil, nil
	laufTempoSetzen()
	anzeigeAktualisieren()
end)

anzeigeAktualisieren()
