-- Fabrik-Effekte (Client): Alles in der Fabrik bewegt sich, auch wenn gerade nichts zu tun ist.
--
-- Die Maschinen baut der Server (src/server/Fabrik.server.luau). Teile, die sich bewegen sollen,
-- haben dort das Attribut "Anim". Hier wird jedes Bild jedes dieser Teile bewegt:
--   Pfeil     wandert über das Fließband (zeigt, wohin es läuft)
--   Rolle     Rollen unter dem Band drehen sich
--   Rad       Schleifrad und Handrad drehen sich (schnell, wenn die Maschine arbeitet)
--   Presse    die Pressplatte stampft beim Arbeiten, sonst hebt sie sich nur leicht
--   Balg      der Blasebalg am Ofen pumpt
--   Glut      glüht ruhig vor sich hin, beim Arbeiten flackert sie hell
--   Wasser    das Wasser im Kühler schwappt
--   Schweben  der Kristall der Zaubermaschine schwebt und dreht sich
--   Ring      die acht Zeichen kreisen um den Kristall
--   Zeiger    der Zeiger der Anzeige zittert beim Arbeiten
--   Pendel    Laternen schaukeln
-- Ob eine Maschine gerade arbeitet, steht im Attribut "Arbeitet" an ihrem Model.

local RunService = game:GetService("RunService")

local fabrik = workspace:WaitForChild("Fabrik", 60)
if not fabrik then
	return
end
-- Jeder Spieler hat seine eigenen Maschinen in seiner eigenen Halle
-- (workspace.Fabrik.Spieler.<UserId>.Maschinen). Bewegt wird alles, was nah genug ist,
-- auch die Fabrik eines Freundes, wenn man ihn besucht.
local alleSpieler = fabrik:WaitForChild("Spieler")
local function alleMaschinen()
	local liste = {}
	for _, ordner in alleSpieler:GetChildren() do
		local maschinen = ordner:FindFirstChild("Maschinen")
		if maschinen then
			for _, m in maschinen:GetChildren() do
				table.insert(liste, m)
			end
		end
	end
	return liste
end

local GRUND = setmetatable({}, { __mode = "k" }) -- [Teil] = CFrame, wie der Server es hingestellt hat

local teile, cframes = {}, {}

RunService.RenderStepped:Connect(function()
	local jetzt = os.clock()
	local kamera = workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position
	local n = 0

	for _, modell in alleMaschinen() do
		local nah = true
		local erstes = modell:FindFirstChildWhichIsA("BasePart")
		if kamera and erstes and (erstes.Position - kamera).Magnitude > 200 then
			nah = false -- weit weg: nicht bewegen (spart Rechenzeit)
		end
		if nah then
			local arbeitet = modell:GetAttribute("Arbeitet") == true
			-- jede Maschine etwas versetzt, damit nicht alles im Gleichtakt wackelt
			local versatz = ((modell:GetAttribute("X") or 0) * 0.37 + (modell:GetAttribute("Z") or 0) * 0.61)
			for _, t in modell:GetChildren() do
				local art = t:IsA("BasePart") and t:GetAttribute("Anim")
				if art then
					local grund = GRUND[t]
					if not grund then
						grund = t.CFrame
						GRUND[t] = grund
					end
					local cf = nil

					if art == "Pfeil" then
						-- wandert von hinten nach vorne über das Band, dann wieder von vorne
						local weg = ((jetzt * 1.6 + versatz) % 3) - 1.5
						local richtung = modell:GetAttribute("Richtung") or 0
						local vorne = ({ [0] = Vector3.new(1, 0, 0), [1] = Vector3.new(0, 0, 1), [2] = Vector3.new(-1, 0, 0), [3] = Vector3.new(0, 0, -1) })[richtung]
						cf = grund + vorne * (weg - 0.6)
					elseif art == "Rolle" then
						cf = grund * CFrame.Angles(-jetzt * 6, 0, 0)
					elseif art == "Rad" then
						local tempo = if arbeitet then (t:GetAttribute("Schnell") or 8) else 1
						local w = jetzt * tempo
						cf = if t:GetAttribute("Achse") == "Y" then grund * CFrame.Angles(0, w, 0) else grund * CFrame.Angles(w, 0, 0)
					elseif art == "Presse" then
						local oben, unten = t:GetAttribute("Oben"), t:GetAttribute("Unten")
						if oben and unten then
							local x = if arbeitet then math.abs(math.sin(jetzt * 4.5)) ^ 3 else (math.sin(jetzt * 1.2 + versatz) * 0.5 + 0.5) * 0.08
							cf = oben:Lerp(unten, x)
						end
					elseif art == "Balg" then
						local x = math.sin(jetzt * (if arbeitet then 7 else 1.5) + versatz)
						t.Size = Vector3.new(0.9, 1.2, 1.8 + x * (if arbeitet then 0.5 else 0.15))
					elseif art == "Glut" then
						local farbe = t:GetAttribute("Farbe") or Color3.fromRGB(255, 130, 40)
						local dunkel = farbe:Lerp(Color3.new(0, 0, 0), 0.55)
						local x
						if arbeitet then
							x = 0.75 + math.noise(jetzt * 6, versatz) * 0.5
						else
							x = 0.25 + math.sin(jetzt * 1.3 + versatz) * 0.12
						end
						t.Color = dunkel:Lerp(farbe, math.clamp(x, 0, 1))
					elseif art == "Wasser" then
						local h = math.sin(jetzt * (if arbeitet then 5 else 1.5) + versatz) * (if arbeitet then 0.15 else 0.05)
						cf = grund * CFrame.new(0, h, 0) * CFrame.Angles(h * 0.3, 0, h * 0.2)
					elseif art == "Schweben" then
						local tempo = if arbeitet then 3 else 0.8
						cf = grund * CFrame.new(0, math.sin(jetzt * 1.5 + versatz) * 0.35, 0)
						cf = CFrame.new(cf.Position) * CFrame.Angles(0, jetzt * tempo, 0) * (grund - grund.Position)
					elseif art == "Ring" then
						local mitte = t:GetAttribute("Mitte")
						if mitte then
							local tempo = if arbeitet then 2.5 else 0.5
							cf = mitte * CFrame.Angles(0, jetzt * tempo, 0) * mitte:Inverse() * grund
						end
					elseif art == "Zeiger" then
						local mitte = t:GetAttribute("Mitte")
						if mitte then
							local w = if arbeitet then 0.9 + math.noise(jetzt * 8, versatz) * 0.6 else math.sin(jetzt * 0.7 + versatz) * 0.1
							cf = mitte * CFrame.Angles(0, 0, -w) * mitte:Inverse() * grund
						end
					elseif art == "Pendel" then
						local punkt = t:GetAttribute("Pendel")
						if punkt then
							local w = math.sin(jetzt * 1.4 + versatz) * math.rad(6)
							cf = punkt * CFrame.Angles(w, 0, w * 0.5) * punkt:Inverse() * grund
						end
					end

					if cf then
						n += 1
						teile[n] = t
						cframes[n] = cf
					end
				end
			end
		end
	end

	for i = n + 1, #teile do
		teile[i] = nil
		cframes[i] = nil
	end
	if n > 0 then
		workspace:BulkMoveTo(teile, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
