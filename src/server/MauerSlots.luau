-- MauerSlots: Die Plätze auf der Mauer, an einer Stelle für alle Skripte.
--
-- Benutzt von:
--   Mauer.server.luau     (Ziegel setzen)
--   DataStore.server.luau (Mauer speichern und beim nächsten Besuch wieder aufbauen)
--
-- Wichtig: Beide Skripte müssen die Plätze in GENAU derselben Reihenfolge sehen,
-- sonst landet ein gespeicherter Ziegel beim Laden auf dem falschen Platz.
-- Darum steht die Reihenfolge nur hier.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local MauerSlots = {}

-- Feuert, wenn der Spielstand die Mauer neu aufgebaut hat.
-- Mauer.server.luau hört darauf und sucht dann den nächsten freien Platz.
MauerSlots.Geladen = Instance.new("BindableEvent")

-- So viele Plätze baut MapSetup (versetzte Lagen haben einen Ziegel weniger pro Reihe)
function MauerSlots.erwarteteAnzahl()
	local summe = 0
	for lage = 1, GameConfig.MauerHoeheInZiegeln do
		local anzahlInReihe = GameConfig.MauerLaengeInZiegeln
		if lage % 2 == 0 then
			anzahlInReihe -= 1
		end
		summe += anzahlInReihe * GameConfig.MauerBreiteInZiegeln
	end
	return summe
end

-- Alle Plätze, sortiert: zuerst Lage 1 (unten), in jeder Lage von einem Ende zum anderen,
-- quer über die ganze Dicke der Mauer.
function MauerSlots.sortiert()
	local slots = CollectionService:GetTagged(GameConfig.Tags.MauerSlot)
	table.sort(slots, function(a, b)
		local lageA, lageB = a:GetAttribute("Lage") or 0, b:GetAttribute("Lage") or 0
		if lageA ~= lageB then
			return lageA < lageB
		end
		local spalteA, spalteB = a:GetAttribute("Spalte") or 0, b:GetAttribute("Spalte") or 0
		if spalteA ~= spalteB then
			return spalteA < spalteB
		end
		return (a:GetAttribute("Reihe") or 0) < (b:GetAttribute("Reihe") or 0)
	end)
	return slots
end

-- Wartet, bis MapSetup alle Plätze gebaut hat. Gibt false zurück, wenn es zu lange dauert.
function MauerSlots.warten(maxSekunden)
	local erwartet = MauerSlots.erwarteteAnzahl()
	local start = os.clock()
	while #CollectionService:GetTagged(GameConfig.Tags.MauerSlot) < erwartet do
		if os.clock() - start > maxSekunden then
			return false
		end
		task.wait(0.2)
	end
	return true
end

-- Die Steinart mit dieser Id aus GameConfig.Steinarten (oder nil)
function MauerSlots.steinart(id)
	for _, art in GameConfig.Steinarten do
		if art.Id == id then
			return art
		end
	end
	return nil
end

-- Den leeren Platz in einen echten Ziegel verwandeln.
-- animiert = true: der Ziegel fällt von oben hinein (beim Setzen).
-- animiert = false: er liegt sofort da (beim Laden des Spielstands).
function MauerSlots.ziegelZeigen(slot, art, animiert)
	local rahmen = slot:FindFirstChildWhichIsA("SelectionBox")
	if rahmen then
		rahmen:Destroy()
	end

	-- Jeder Ziegel ist ein kleines bisschen heller oder dunkler, damit die Mauer lebendig aussieht
	local helligkeit = (math.random() - 0.5) * 0.16
	local farbe = if helligkeit > 0
		then art.Farbe:Lerp(Color3.new(1, 1, 1), helligkeit)
		else art.Farbe:Lerp(Color3.new(0, 0, 0), -helligkeit)

	slot.Color = farbe
	slot.Material = Enum.Material.Concrete
	slot.Transparency = 0
	slot.CastShadow = true
	slot.CanCollide = true -- jetzt kann man darauf stehen

	if animiert then
		local endCFrame = slot.CFrame
		slot.CFrame = endCFrame + Vector3.new(0, 3, 0)
		TweenService:Create(slot, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = endCFrame }):Play()
	end
end

-- Einen Ziegel wieder entfernen: Der Platz sieht danach aus wie frisch von MapSetup gebaut
-- (gelb, fast durchsichtig, mit Rahmen). Gebraucht beim Rebirth.
function MauerSlots.leeren(slot)
	slot:SetAttribute("Belegt", false)
	slot:SetAttribute("Steinart", nil)
	slot.Color = Color3.fromRGB(255, 220, 60)
	slot.Material = Enum.Material.Neon
	slot.Transparency = 0.9
	slot.CanCollide = false
	slot.CastShadow = false
	if not slot:FindFirstChildWhichIsA("SelectionBox") then
		local rahmen = Instance.new("SelectionBox")
		rahmen.Adornee = slot
		rahmen.Color3 = Color3.fromRGB(255, 220, 60)
		rahmen.LineThickness = 0.04
		rahmen.Transparency = if slot:GetAttribute("Lage") == 1 then 0 else 0.7
		rahmen.Parent = slot
	end
end

-- Ist die Mauer komplett voll?
function MauerSlots.voll()
	local slots = MauerSlots.sortiert()
	if #slots == 0 then
		return false
	end
	for _, slot in slots do
		if not slot:GetAttribute("Belegt") then
			return false
		end
	end
	return true
end

return MauerSlots
