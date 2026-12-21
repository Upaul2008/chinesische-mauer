-- WagenAnimation (Client): Räder drehen sich und Zugtiere laufen, wenn ein Wagen fährt.
--
-- Jeder Wagen und die Postkutsche haben den Tag GameConfig.Tags.WagenAnimation.
-- Darin gibt es zwei Arten von Gelenken (Motor6D, gebaut in src/server/FahrzeugModelle.luau):
--   "Radgelenk"   Attribut Radius: dreht sich passend zur gefahrenen Strecke
--   "Beingelenk"  Attribute Phase und Schritt: schwingt vor und zurück, je schneller, desto weiter
--   "Kopfgelenk", "Schwanzgelenk"  der Kopf nickt im Takt der Schritte, der Schwanz schwingt
-- Fährt der Wagen schnell, staubt es hinter ihm.
-- Das macht nur dieser Computer (sieht nur so aus), die Physik ändert sich dadurch nicht.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local TAG = GameConfig.Tags.WagenAnimation
local SICHTWEITE = 260 -- weiter weg sieht man die Beine eh nicht, das spart Rechenzeit
local BEIN_WINKEL = 0.55 -- so weit (Bogenmaß) schwingen die Beine beim schnellen Laufen

local wagen = {} -- [modell] = { Raeder = {...}, Beine = {...}, Weg = 0, Letzte = Vector3, Schwung = 0 }

local function staubBauen(fahrgestell)
	local halter = Instance.new("Attachment")
	halter.Name = "Fahrstaub"
	halter.Position = Vector3.new(0, -fahrgestell.Size.Y / 2, fahrgestell.Size.Z / 2)
	halter.Parent = fahrgestell
	local staub = Instance.new("ParticleEmitter")
	staub.Color = ColorSequence.new(Color3.fromRGB(190, 172, 142))
	staub.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 3.4) })
	staub.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.65), NumberSequenceKeypoint.new(1, 1) })
	staub.Lifetime = NumberRange.new(0.7, 1.3)
	staub.Speed = NumberRange.new(1, 3)
	staub.SpreadAngle = Vector2.new(60, 60)
	staub.Rotation = NumberRange.new(0, 360)
	staub.RotSpeed = NumberRange.new(-40, 40)
	staub.LightInfluence = 1
	staub.Rate = 0
	staub.Parent = halter
	return staub
end

local function hinzu(modell)
	if not modell:IsA("Model") then
		return
	end
	local eintrag = { Raeder = {}, Beine = {}, Koepfe = {}, Schwaenze = {}, Weg = 0, Letzte = nil, Schwung = 0 }
	for _, g in modell:GetDescendants() do
		if g:IsA("Motor6D") then
			if g.Name == "Radgelenk" then
				table.insert(eintrag.Raeder, { Gelenk = g, Radius = g:GetAttribute("Radius") or 1.5 })
			elseif g.Name == "Beingelenk" then
				table.insert(eintrag.Beine, { Gelenk = g, Phase = g:GetAttribute("Phase") or 0, Schritt = g:GetAttribute("Schritt") or 5 })
			elseif g.Name == "Kopfgelenk" then
				table.insert(eintrag.Koepfe, { Gelenk = g, Schritt = g:GetAttribute("Schritt") or 5, Phase = #eintrag.Koepfe * 0.9 })
			elseif g.Name == "Schwanzgelenk" then
				table.insert(eintrag.Schwaenze, { Gelenk = g, Phase = #eintrag.Schwaenze * 1.7 })
			end
		end
	end
	if modell.PrimaryPart and modell:IsDescendantOf(workspace) then
		eintrag.Staub = staubBauen(modell.PrimaryPart)
	end
	wagen[modell] = eintrag
end

for _, modell in CollectionService:GetTagged(TAG) do
	hinzu(modell)
end
CollectionService:GetInstanceAddedSignal(TAG):Connect(function(modell)
	task.defer(hinzu, modell) -- erst warten, bis alle Teile da sind
end)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(modell)
	wagen[modell] = nil
end)

RunService.Stepped:Connect(function(_, dt)
	if dt <= 0 then
		return
	end
	local kamera = workspace.CurrentCamera
	local auge = if kamera then kamera.CFrame.Position else Vector3.zero
	for modell, e in wagen do
		local teil = modell.PrimaryPart
		if not teil or not modell:IsDescendantOf(workspace) then
			continue
		end
		local position = teil.Position
		local vorwaerts = 0
		if e.Letzte then
			local weg = position - e.Letzte
			-- Ein großer Sprung (Rufen, Teleport) zählt nicht als Fahren
			if weg.Magnitude < 25 then
				vorwaerts = weg:Dot(teil.CFrame.LookVector)
			end
		end
		e.Letzte = position
		if (position - auge).Magnitude > SICHTWEITE then
			if e.Staub then
				e.Staub.Rate = 0
			end
			continue
		end
		e.Weg += vorwaerts
		local tempo = math.abs(vorwaerts) / dt
		-- Schwung der Beine: wird weich größer und kleiner (bleibt der Wagen stehen, stehen die Beine still)
		local ziel = math.clamp(tempo / 25, 0, 1)
		e.Schwung += (ziel - e.Schwung) * math.min(1, dt * 6)

		for _, rad in e.Raeder do
			rad.Gelenk.Transform = CFrame.Angles(-e.Weg / rad.Radius, 0, 0)
		end
		for _, bein in e.Beine do
			local winkel = math.sin(e.Weg / bein.Schritt * 2 * math.pi + bein.Phase) * BEIN_WINKEL * e.Schwung
			bein.Gelenk.Transform = CFrame.Angles(winkel, 0, 0)
		end
		-- Im Stehen schaut das Tier sich langsam um, beim Laufen nickt es zweimal pro Schrittfolge
		local zeit = os.clock()
		for _, kopf in e.Koepfe do
			local nicken = math.sin(e.Weg / kopf.Schritt * 4 * math.pi + kopf.Phase) * 0.13 * e.Schwung
			local ruhe = (1 - e.Schwung) * math.noise(zeit * 0.25, kopf.Phase * 7) * 0.5
			kopf.Gelenk.Transform = CFrame.Angles(nicken + ruhe * 0.4, ruhe, 0)
		end
		for _, schwanz in e.Schwaenze do
			schwanz.Gelenk.Transform = CFrame.Angles(-0.35 * e.Schwung, 0, math.sin(zeit * (1.8 + e.Schwung * 2) + schwanz.Phase) * 0.28)
		end
		if e.Staub then
			e.Staub.Rate = if tempo > 9 then math.min(16, tempo * 0.5) else 0
		end
	end
end)
