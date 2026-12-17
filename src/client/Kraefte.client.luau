-- Kräfte (Client): die Leiste mit den aktiven Kräften unten in der Mitte des Bildschirms.
--
-- Kräfte schaltet man im Skilltree frei (Reiter "Kräfte"). Jede Kraft hat einen runden Knopf,
-- am PC zusätzlich Taste 1 bis 6 (nicht im Fabrik-Baumodus, der braucht die Zahlen selbst).
-- Läuft die Kraft, leuchtet der Knopf und zeigt die Restzeit. Danach zeigt er, wann sie wieder bereit ist.
-- Der Server entscheidet alles (Kraefte.server.luau und Fortschritt.kraftNutzen).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local TouchSteuerung = require(script.Parent.TouchSteuerung)

local spieler = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local kraftEvent = remotes:WaitForChild(GameConfig.KraftRemote)
local datenEvent = remotes:WaitForChild(GameConfig.Remotes.FortschrittDaten)

local TASTEN = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six }

local gelernt = {} -- [FaehigkeitId] = true
local zustaende = {} -- [KraftId] = { Ende, Bereit } (Serverzeit)

local gui = Instance.new("ScreenGui")
gui.Name = "KraefteLeiste"
gui.ResetOnSpawn = false
gui.Parent = spieler:WaitForChild("PlayerGui")

local leiste = Instance.new("Frame")
leiste.Name = "Leiste"
leiste.AnchorPoint = Vector2.new(0.5, 1)
leiste.Position = UDim2.new(0.5, 0, 1, -12)
leiste.Size = UDim2.fromOffset(0, 62)
leiste.AutomaticSize = Enum.AutomaticSize.X
leiste.BackgroundTransparency = 1
leiste.Visible = false
leiste.Parent = gui
TouchSteuerung.hudAnpassen(leiste)
-- Auf dem Handy etwas höher (unten sind Steuerkreuz und Springen-Knopf)
TouchSteuerung.position(leiste, UDim2.new(0.5, 0, 1, -12), function()
	return UDim2.new(0.5, 0, 1, -150)
end, Vector2.new(0.5, 1))

local liste = Instance.new("UIListLayout")
liste.FillDirection = Enum.FillDirection.Horizontal
liste.Padding = UDim.new(0, 8)
liste.SortOrder = Enum.SortOrder.LayoutOrder
liste.Parent = leiste

-- Welche Kraft hängt an welcher Fähigkeit?
local function kraftGelernt(kraftId)
	for _, faehigkeit in GameConfig.Skilltree.Faehigkeiten do
		if faehigkeit.Kraft == kraftId and gelernt[faehigkeit.Id] then
			return true
		end
	end
	return false
end

local knoepfe = {} -- [KraftId] = { Knopf, Zeit, Rand }
local reihenfolge = {} -- gelernte Kräfte in Reihenfolge (für Taste 1-6)

local function ausloesen(kraftId)
	kraftEvent:FireServer(kraftId)
end

for nummer, kraft in GameConfig.Kraefte do
	local k = Instance.new("TextButton")
	k.Name = kraft.Id
	k.LayoutOrder = nummer
	k.Size = UDim2.fromOffset(58, 58)
	k.BackgroundColor3 = kraft.Farbe:Lerp(Color3.new(0, 0, 0), 0.35)
	k.AutoButtonColor = true
	k.Font = Enum.Font.GothamBold
	k.TextSize = 13
	k.TextColor3 = Color3.new(1, 1, 1)
	k.TextWrapped = true
	k.Text = kraft.Kurz
	k.Visible = false
	k.Parent = leiste
	local ecke = Instance.new("UICorner")
	ecke.CornerRadius = UDim.new(0.5, 0)
	ecke.Parent = k
	local rand = Instance.new("UIStroke")
	rand.Thickness = 2
	rand.Color = kraft.Farbe
	rand.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rand.Parent = k
	local zeit = Instance.new("TextLabel")
	zeit.BackgroundTransparency = 1
	zeit.AnchorPoint = Vector2.new(0.5, 0)
	zeit.Position = UDim2.new(0.5, 0, 1, -16)
	zeit.Size = UDim2.new(1, 0, 0, 14)
	zeit.Font = Enum.Font.GothamBold
	zeit.TextSize = 11
	zeit.TextColor3 = Color3.fromRGB(255, 240, 200)
	zeit.TextStrokeTransparency = 0.4
	zeit.Text = ""
	zeit.Parent = k
	k.Activated:Connect(function()
		ausloesen(kraft.Id)
	end)
	knoepfe[kraft.Id] = { Knopf = k, Zeit = zeit, Rand = rand }
end

local function neuOrdnen()
	reihenfolge = {}
	for _, kraft in GameConfig.Kraefte do
		local an = kraftGelernt(kraft.Id)
		knoepfe[kraft.Id].Knopf.Visible = an
		if an then
			table.insert(reihenfolge, kraft.Id)
			local taste = if #reihenfolge <= #TASTEN and not TouchSteuerung.istTouch() then "\n(" .. #reihenfolge .. ")" else ""
			knoepfe[kraft.Id].Knopf.Text = kraft.Kurz .. taste
		end
	end
	leiste.Visible = #reihenfolge > 0
end

datenEvent.OnClientEvent:Connect(function(daten)
	if type(daten) ~= "table" then
		return
	end
	gelernt = (daten.Skilltree and daten.Skilltree.Gelernt) or {}
	zustaende = daten.Kraefte or {}
	neuOrdnen()
end)
TouchSteuerung.Geaendert:Connect(neuOrdnen)

UserInputService.InputBegan:Connect(function(eingabe, vomSpielBenutzt)
	if vomSpielBenutzt or spieler:GetAttribute("FabrikBaumodus") then
		return
	end
	local index = table.find(TASTEN, eingabe.KeyCode)
	if index and reihenfolge[index] then
		ausloesen(reihenfolge[index])
	end
end)

-- Restzeit und Abklingzeit anzeigen
local letzte = 0
RunService.Heartbeat:Connect(function()
	if not leiste.Visible or os.clock() - letzte < 0.2 then
		return
	end
	letzte = os.clock()
	local jetzt = workspace:GetServerTimeNow()
	for id, k in knoepfe do
		local z = zustaende[id]
		local kraft = GameConfig.kraft(id)
		if z and z.Ende > jetzt then
			k.Zeit.Text = math.ceil(z.Ende - jetzt) .. " s"
			k.Rand.Thickness = 4
			k.Knopf.BackgroundColor3 = kraft.Farbe
		elseif z and z.Bereit > jetzt then
			k.Zeit.Text = "in " .. math.ceil(z.Bereit - jetzt) .. " s"
			k.Rand.Thickness = 1
			k.Knopf.BackgroundColor3 = Color3.fromRGB(60, 55, 50)
		else
			k.Zeit.Text = "bereit"
			k.Rand.Thickness = 2
			k.Knopf.BackgroundColor3 = kraft.Farbe:Lerp(Color3.new(0, 0, 0), 0.35)
		end
	end
end)
