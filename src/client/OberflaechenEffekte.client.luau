-- OberflaechenEffekte (Client): Fenster gleiten beim Öffnen herein, Knöpfe leuchten unter der Maus
-- auf und werden beim Drücken kurz dunkler. Gilt von selbst für alle Fenster und Knöpfe im Spiel.
--
-- Farben und Größen der Knöpfe ändern wir nicht (das machen die einzelnen Fenster selbst). Darum
-- liegt über jedem Knopf nur eine fast durchsichtige Schicht.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local oberflaeche = Players.LocalPlayer:WaitForChild("PlayerGui")

local HEREIN = TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local SCHNELL = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function fensterEinrichten(fenster)
	local ziel = fenster.Position
	local laeuft = false
	fenster:GetPropertyChangedSignal("Position"):Connect(function()
		if not laeuft then
			ziel = fenster.Position -- jemand anderes hat das Fenster verschoben (z. B. auf dem Handy)
		end
	end)
	fenster:GetPropertyChangedSignal("Visible"):Connect(function()
		if not fenster.Visible or laeuft then
			return
		end
		laeuft = true
		fenster.Position = ziel + UDim2.fromOffset(0, 36)
		local tween = TweenService:Create(fenster, HEREIN, { Position = ziel })
		tween.Completed:Once(function()
			fenster.Position = ziel
			laeuft = false
		end)
		tween:Play()
	end)
end

local function knopfEinrichten(knopf)
	-- Knöpfe, die ihren Inhalt selbst anordnen, würden die Schicht mit einsortieren
	if knopf:FindFirstChildWhichIsA("UIGridStyleLayout") or knopf.BackgroundTransparency >= 0.95 or knopf:FindFirstChild("Glanz") then
		return
	end
	local glanz = Instance.new("Frame")
	glanz.Name = "Glanz"
	glanz.Size = UDim2.fromScale(1, 1)
	glanz.BackgroundColor3 = Color3.new(1, 1, 1)
	glanz.BackgroundTransparency = 1
	glanz.BorderSizePixel = 0
	glanz.ZIndex = knopf.ZIndex + 5
	glanz.Active = false
	local ecke = knopf:FindFirstChildOfClass("UICorner")
	if ecke then
		ecke:Clone().Parent = glanz
	end
	glanz.Parent = knopf
	local function zeigen(farbe, durchsichtig)
		glanz.BackgroundColor3 = farbe
		TweenService:Create(glanz, SCHNELL, { BackgroundTransparency = durchsichtig }):Play()
	end
	knopf.MouseEnter:Connect(function()
		zeigen(Color3.new(1, 1, 1), 0.84)
	end)
	knopf.MouseLeave:Connect(function()
		zeigen(Color3.new(1, 1, 1), 1)
	end)
	knopf.MouseButton1Down:Connect(function()
		zeigen(Color3.new(0, 0, 0), 0.7)
	end)
	knopf.MouseButton1Up:Connect(function()
		zeigen(Color3.new(1, 1, 1), 0.84)
	end)
end

local function pruefen(ding)
	if ding:IsA("GuiButton") then
		task.delay(0.2, function() -- erst wenn Ecken und Inhalt da sind
			if ding.Parent then
				knopfEinrichten(ding)
			end
		end)
	elseif ding:IsA("Frame") then
		task.defer(function()
			if ding.Parent and string.match(ding.Name, "Fenster$") then
				fensterEinrichten(ding)
			end
		end)
	end
end

oberflaeche.DescendantAdded:Connect(pruefen)
for _, ding in oberflaeche:GetDescendants() do
	pruefen(ding)
end
