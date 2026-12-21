-- FigurBewegung: bewegt den ganzen Körper einer Spielfigur (Arme, Ellbogen, Hüfte, Kopf).
--
-- Dafür braucht man keine hochgeladenen Animationen: Nachdem Roblox die normale Animation
-- (Stehen, Laufen) berechnet hat, drehen wir die Gelenke noch ein Stück weiter. Das geht bei der
-- eigenen Figur und bei allen Mitspielern.
--
--   FigurBewegung.abspielen(figur, "Spitzhacke", tempo, gespiegelt)   einmal abspielen (tempo 1 = normal)
--   FigurBewegung.dauernd(figur, funktion oder nil)   funktion() gibt jedes Bild eine Haltung zurück
--
-- Eine Haltung ist { [Gelenk] = CFrame }. Drehung um X: Arm positiv = nach vorne/oben,
-- Hüfte negativ = nach vorne beugen. Drehung um Y: Hüfte positiv = rechte Schulter nach vorne.

local RunService = game:GetService("RunService")

local FigurBewegung = {}

local rad = math.rad
local function dreh(x, y, z, vor)
	return CFrame.new(0, 0, -(vor or 0)) * CFrame.Angles(rad(x), rad(y or 0), rad(z or 0))
end
FigurBewegung.dreh = dreh

-- Gelenk = { Körperteil, Name des Gelenks darin }
local GELENKE = {
	SchulterR = { "RightUpperArm", "RightShoulder" },
	SchulterL = { "LeftUpperArm", "LeftShoulder" },
	EllbogenR = { "RightLowerArm", "RightElbow" },
	EllbogenL = { "LeftLowerArm", "LeftElbow" },
	HandR = { "RightHand", "RightWrist" },
	Huefte = { "UpperTorso", "Waist" },
	Kopf = { "Head", "Neck" },
}
local GEGENSTUECK = { SchulterR = "SchulterL", SchulterL = "SchulterR", EllbogenR = "EllbogenL", EllbogenL = "EllbogenR" }

----------------------------------------------------------------------
-- Die Bewegungen: { Zeit, Haltung, Art }. Art "hart" = wird immer schneller (Schlag),
-- "weich" (Standard) = sanft anfangen und aufhören.
-- Werkzeuge hält die Figur schon mit ausgestrecktem rechten Arm, der linke Arm hängt.
----------------------------------------------------------------------

local BEWEGUNGEN = {
	Faust = {
		{ 0, {} },
		{ 0.08, { SchulterR = dreh(-20, 0, 8), EllbogenR = dreh(85), SchulterL = dreh(45, 0, 20), EllbogenL = dreh(70), Huefte = dreh(4, -18) } },
		{ 0.14, { SchulterR = dreh(92, 0, -6), EllbogenR = dreh(6), SchulterL = dreh(20, 0, 10), EllbogenL = dreh(80), Huefte = dreh(-10, 26), Kopf = dreh(4, -14) }, "hart" },
		{ 0.18, { SchulterR = dreh(86, 0, -6), EllbogenR = dreh(12), SchulterL = dreh(20, 0, 10), EllbogenL = dreh(75), Huefte = dreh(-8, 22), Kopf = dreh(3, -12) } },
		{ 0.36, {} },
	},
	Schraubenzieher = {
		{ 0, {} },
		{ 0.07, { SchulterR = dreh(-12), EllbogenR = dreh(35), Huefte = dreh(3, -8) } },
		{ 0.13, { SchulterR = dreh(4, 0, 0, 0.35), Huefte = dreh(-12, 12), SchulterL = dreh(30, 0, 12), Kopf = dreh(-6) }, "hart" },
		{ 0.2, { SchulterR = dreh(4, 0, 0, 0.35), HandR = dreh(0, 0, 70), Huefte = dreh(-12, 12), SchulterL = dreh(30, 0, 12), Kopf = dreh(-6) } },
		{ 0.27, { SchulterR = dreh(4, 0, 0, 0.3), HandR = dreh(0, 0, -50), Huefte = dreh(-11, 11), SchulterL = dreh(28, 0, 12), Kopf = dreh(-6) } },
		{ 0.4, {} },
	},
	Schaufel = {
		{ 0, {} },
		{ 0.08, { SchulterR = dreh(8), EllbogenR = dreh(30), SchulterL = dreh(70, 0, 25), EllbogenL = dreh(35), Huefte = dreh(6, -8) } },
		{ 0.15, { SchulterR = dreh(-38, 0, 0, 0.25), SchulterL = dreh(48, 0, 28), Huefte = dreh(-28, 10), Kopf = dreh(8) }, "hart" }, -- reinstechen
		{ 0.21, { SchulterR = dreh(-34, 0, 0, 0.15), SchulterL = dreh(48, 0, 28), Huefte = dreh(-26, 10), Kopf = dreh(8) } },
		{ 0.34, { SchulterR = dreh(42, 0, -12), EllbogenR = dreh(20), SchulterL = dreh(105, 0, 18), EllbogenL = dreh(20), Huefte = dreh(10, -30), Kopf = dreh(-4, 16) } }, -- über die Schulter werfen
		{ 0.52, {} },
	},
	Spitzhacke = {
		{ 0, {} },
		{ 0.15, { SchulterR = dreh(68, 0, -8), EllbogenR = dreh(30), SchulterL = dreh(150, 0, 20), EllbogenL = dreh(40), Huefte = dreh(14, -14), Kopf = dreh(-8, 8) } }, -- weit ausholen
		{ 0.19, { SchulterR = dreh(74, 0, -8), EllbogenR = dreh(34), SchulterL = dreh(156, 0, 20), EllbogenL = dreh(44), Huefte = dreh(16, -16), Kopf = dreh(-8, 8) } },
		{ 0.27, { SchulterR = dreh(-46, 0, 2, 0.25), SchulterL = dreh(44, 0, 26), EllbogenL = dreh(8), Huefte = dreh(-32, 12), Kopf = dreh(12) }, "hart" }, -- Schlag
		{ 0.32, { SchulterR = dreh(-34, 0, 2, 0.15), SchulterL = dreh(54, 0, 26), EllbogenL = dreh(14), Huefte = dreh(-24, 10), Kopf = dreh(10) } }, -- federt zurück
		{ 0.52, {} },
	},
	Wurf = {
		{ 0, {} },
		{ 0.16, { SchulterR = dreh(150, 0, 10), EllbogenR = dreh(60), SchulterL = dreh(75), Huefte = dreh(14, -30), Kopf = dreh(-4, 14) } },
		{ 0.25, { SchulterR = dreh(45, 0, -10, 0.2), EllbogenR = dreh(5), SchulterL = dreh(-20, 0, -8), Huefte = dreh(-20, 26), Kopf = dreh(6, -10) }, "hart" },
		{ 0.55, {} },
	},
	Setzen = { -- Ziegel auf die Mauer legen und festklopfen
		{ 0, {} },
		{ 0.1, { SchulterR = dreh(70, 0, -12), EllbogenR = dreh(30), SchulterL = dreh(70, 0, 12), EllbogenL = dreh(30), Huefte = dreh(-8) } },
		{ 0.18, { SchulterR = dreh(58, 0, -10), EllbogenR = dreh(8), SchulterL = dreh(58, 0, 10), EllbogenL = dreh(8), Huefte = dreh(-20), Kopf = dreh(6) }, "hart" },
		{ 0.36, {} },
	},
}

----------------------------------------------------------------------
-- Gelenke einer Figur
----------------------------------------------------------------------

local figuren = setmetatable({}, { __mode = "k" }) -- [Figur] = { Gelenke, Liste, Start, Tempo, Spiegel, Dauernd, Gesetzt }

local function eintrag(figur)
	local e = figuren[figur]
	if not e then
		e = { Gelenke = {}, Gesetzt = {}, Basis = {} }
		figuren[figur] = e
	end
	return e
end

local function gelenk(figur, e, name)
	local g = e.Gelenke[name]
	if g and g.Parent then
		return g
	end
	local ort = GELENKE[name]
	local teil = figur:FindFirstChild(ort[1])
	g = teil and teil:FindFirstChild(ort[2])
	-- Je nach Figur ist das ein Motor6D oder ein AnimationConstraint, beide haben "Transform"
	if g and (g:IsA("Motor6D") or g:IsA("AnimationConstraint")) then
		e.Gelenke[name] = g
		return g
	end
	return nil
end

local RUHE = CFrame.identity

local function anteilWeich(t, art)
	if art == "hart" then
		return t * t * t
	end
	return t * t * (3 - 2 * t)
end

local function spiegeln(haltung)
	local neu = {}
	for name, cf in haltung do
		local x, y, z = cf:ToOrientation()
		neu[GEGENSTUECK[name] or name] = CFrame.new(cf.Position) * CFrame.fromOrientation(x, -y, -z)
	end
	return neu
end

local function haltungBei(liste, t)
	if t >= liste[#liste][1] then
		return nil
	end
	for i = 1, #liste - 1 do
		local a, b = liste[i], liste[i + 1]
		if t < b[1] then
			local s = anteilWeich(math.clamp((t - a[1]) / (b[1] - a[1]), 0, 1), b[3])
			local haltung = {}
			for name, cf in a[2] do
				haltung[name] = cf:Lerp(b[2][name] or RUHE, s)
			end
			for name, cf in b[2] do
				if not a[2][name] then
					haltung[name] = RUHE:Lerp(cf, s)
				end
			end
			return haltung
		end
	end
	return nil
end

function FigurBewegung.dauer(name)
	local liste = BEWEGUNGEN[name]
	return if liste then liste[#liste][1] else 0
end

function FigurBewegung.abspielen(figur, name, tempo, gespiegelt)
	local liste = BEWEGUNGEN[name]
	if not figur or not liste then
		return
	end
	local e = eintrag(figur)
	e.Liste, e.Start, e.Tempo, e.Spiegel = liste, os.clock(), tempo or 1, gespiegelt == true
end

function FigurBewegung.dauernd(figur, funktion)
	if figur and (funktion or figuren[figur]) then
		eintrag(figur).Dauernd = funktion
	end
end

-- Stepped kommt direkt nach den normalen Roblox-Animationen
RunService.Stepped:Connect(function()
	local jetzt = os.clock()
	for figur, e in figuren do
		if not figur.Parent then
			figuren[figur] = nil
			continue
		end
		local haltung = nil
		if e.Liste then
			haltung = haltungBei(e.Liste, (jetzt - e.Start) * e.Tempo)
			if not haltung then
				e.Liste = nil
			elseif e.Spiegel then
				haltung = spiegeln(haltung)
			end
		end
		if not haltung and e.Dauernd then
			haltung = e.Dauernd(jetzt)
		end
		-- Hat die normale Animation ein Gelenk nicht neu gesetzt, steht dort noch unser Wert:
		-- dann von der alten Grundhaltung aus rechnen, sonst dreht es sich immer weiter.
		for name, gesetzt in e.Gesetzt do
			local g = e.Gelenke[name]
			if g and g.Parent and g.Transform == gesetzt then
				g.Transform = e.Basis[name]
			end
			e.Gesetzt[name] = nil
		end
		for name, cf in haltung or {} do
			local g = gelenk(figur, e, name)
			if g then
				local basis = g.Transform
				local neu = cf * basis
				g.Transform = neu
				e.Basis[name] = basis
				e.Gesetzt[name] = g.Transform
			end
		end
	end
end)

return FigurBewegung
