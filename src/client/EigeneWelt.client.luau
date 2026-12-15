-- EigeneWelt: blendet Dinge aus, die einem anderen Spieler gehören (siehe src/server/Privat.luau).
--
-- Alles mit dem Tag "Privat", dessen Attribut "Besitzer" nicht deine UserId ist, wird bei dir
-- unsichtbar (LocalTransparencyModifier), nicht anfassbar (CanCollide/CanQuery/CanTouch aus)
-- und seine Knöpfe (ProximityPrompts) verschwinden. Das gilt nur auf deinem Bildschirm.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local ich = Players.LocalPlayer
local TAG = "Privat"

local verbindungen = {} -- [instanz] = { RBXScriptConnection }

local function fremd(instanz)
	local besitzer = instanz:GetAttribute("Besitzer")
	return besitzer ~= nil and besitzer ~= ich.UserId
end

local function teilAusblenden(teil)
	if teil:IsA("BasePart") then
		teil.LocalTransparencyModifier = 1
		teil.CanCollide = false
		teil.CanQuery = false
		teil.CanTouch = false
	elseif teil:IsA("ProximityPrompt") then
		teil.Enabled = false
	elseif teil:IsA("BillboardGui") or teil:IsA("SurfaceGui") then
		teil.Enabled = false
	elseif teil:IsA("ParticleEmitter") or teil:IsA("Light") or teil:IsA("Beam") or teil:IsA("Trail") or teil:IsA("Sparkles") or teil:IsA("Fire") or teil:IsA("Smoke") then
		teil.Enabled = false
	end
end

local function aufraeumen(instanz)
	for _, v in verbindungen[instanz] or {} do
		v:Disconnect()
	end
	verbindungen[instanz] = nil
end

local function pruefen(instanz)
	aufraeumen(instanz)
	if not fremd(instanz) then
		return
	end
	local liste = {}
	teilAusblenden(instanz)
	for _, kind in instanz:GetDescendants() do
		teilAusblenden(kind)
	end
	table.insert(liste, instanz.DescendantAdded:Connect(teilAusblenden))
	-- Der Server ändert manchmal Eigenschaften (z. B. CanCollide beim Aufstellen): wieder ausblenden
	table.insert(liste, instanz.DescendantAdded:Connect(function(kind)
		if kind:IsA("BasePart") then
			kind:GetPropertyChangedSignal("CanCollide"):Connect(function()
				if kind.CanCollide and instanz.Parent and fremd(instanz) then
					kind.CanCollide = false
				end
			end)
		end
	end))
	verbindungen[instanz] = liste
end

local function neu(instanz)
	pruefen(instanz)
	instanz:GetAttributeChangedSignal("Besitzer"):Connect(function()
		pruefen(instanz)
	end)
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(neu)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(aufraeumen)
for _, instanz in CollectionService:GetTagged(TAG) do
	neu(instanz)
end
