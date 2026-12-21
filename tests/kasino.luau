--!nocheck
-- Test: Ist das Kasino fair? (Erwartungswert jedes Spiels und echte Auszahlungen vom Server)
--
--   1. Rechnet für jedes Spiel genau aus, wie viel Gold im Schnitt pro 1 Gold Einsatz zurückkommt
--      (Rückzahlquote). Jedes Spiel muss leicht unter 1 liegen: zwischen 0,97 und 0,995.
--      Blackjack: mit perfekter Spielweise (Strategie wird hier ausgerechnet), wie der Server spielt:
--      endloser Stapel, Bank zieht bis 17, Bank schaut bei Blackjack nach, Verdoppeln, kein Teilen.
--   2. Startet den echten Server und spielt viele Runden über das RemoteEvent. Bei jeder Runde
--      wird geprüft: stimmt der Gewinn mit dem Ergebnis (Walzen, Feld, Münze, Zahl, Karten)
--      und ist genau dieses Gold auf dem Konto angekommen? Dazu der freie Einsatz
--      (beliebige Zahl, Mindesteinsatz, nicht mehr als man hat) und die Kasino-Statistik.
--
-- Aufruf im Projektordner:  lune run tests/kasino [runden]
local process = require("@lune/process")
local M = require("./mock")
local Welt = require("./welt")
Welt.konfigAendern = function(G)
	G.Kasino.Spielbar = true -- im echten Spiel aus, hier wird die Spiellogik geprüft
end
local CFrame, Vector3 = M.CFrame, M.Vector3

M.laut = table.find(process.args, "-v") ~= nil
local RUNDEN = tonumber(process.args[1]) or 15

local ergebnisse = {}
local function pruefe(name, ok, info)
	table.insert(ergebnisse, { name = name, ok = ok and true or false })
	print((if ok then "\27[32m OK \27[0m " else "\27[31mFAIL\27[0m ") .. name .. (if info then "  (" .. tostring(info) .. ")" else ""))
end

local game, G = Welt.serverStarten(8)
local K = G.Kasino

----------------------------------------------------------------------
-- 1. Genau ausrechnen
----------------------------------------------------------------------
local quote = {}

quote.Muenze = K.Muenze.Gewinn / 2

quote.Rad = 0
for _, f in K.Rad.Felder do
	quote.Rad += f / #K.Rad.Felder
end

local function automatFaktor(a, b, c)
	local drachen = 0
	for _, bild in { a, b, c } do
		if bild.Id == "Drache" then
			drachen += 1
		end
	end
	if a == b and b == c then
		return a.Dreier
	elseif drachen == 2 then
		return K.Automat.ZweiDrachen
	elseif a == b or b == c or a == c then
		return K.Automat.ZweiGleiche
	end
	return 0
end
do
	local summe = 0
	for _, b in K.Automat.Bilder do
		summe += b.Gewicht
	end
	quote.Automat = 0
	for _, a in K.Automat.Bilder do
		for _, b in K.Automat.Bilder do
			for _, c in K.Automat.Bilder do
				quote.Automat += a.Gewicht * b.Gewicht * c.Gewicht / summe ^ 3 * automatFaktor(a, b, c)
			end
		end
	end
end

-- Roulette: jede Wette einzeln (alle müssen gleich fair sein)
local WETTEN = { "Z0", "Z17", "Rot", "Schwarz", "Gerade", "Ungerade", "Niedrig", "Hoch", "D1", "D2", "D3" }
local rouletteQuoten = {}
for _, w in WETTEN do
	local s = 0
	for zahl = 0, 36 do
		s += G.rouletteFaktor(w, zahl) / 37
	end
	rouletteQuoten[w] = s
end
quote.Roulette = rouletteQuoten.Rot

-- Blackjack (endloser Stapel: 1/13 je Rang, Zehnen 4/13)
local KARTEN = { { 1, 1 / 13 } }
for v = 2, 9 do
	table.insert(KARTEN, { v, 1 / 13 })
end
table.insert(KARTEN, { 10, 4 / 13 })

local function wert(t, weich)
	return if weich and t + 10 <= 21 then t + 10 else t
end
local bankCache = {}
local function bankVerteilung(t, weich) -- Endstand der Bank: 17..21 oder 22 = überkauft
	local key = t .. tostring(weich)
	if bankCache[key] then
		return bankCache[key]
	end
	local v = wert(t, weich)
	local out = {}
	if v >= K.Blackjack.BankZiehtBis then
		out[if v > 21 then 22 else v] = 1
	else
		for _, k in KARTEN do
			for e, q in bankVerteilung(t + k[1], weich or k[1] == 1) do
				out[e] = (out[e] or 0) + k[2] * q
			end
		end
	end
	bankCache[key] = out
	return out
end
-- Bank mit dieser offenen Karte, wenn sie KEINEN Blackjack hat (sonst wäre die Runde schon vorbei)
local ohneBjCache = {}
local function bankOhneBj(offen)
	if ohneBjCache[offen] then
		return table.unpack(ohneBjCache[offen])
	end
	local out, p = {}, 0
	for _, k in KARTEN do
		local t, w = offen + k[1], offen == 1 or k[1] == 1
		if wert(t, w) ~= 21 then
			p += k[2]
			for e, q in bankVerteilung(t, w) do
				out[e] = (out[e] or 0) + k[2] * q
			end
		end
	end
	for e, q in out do
		out[e] = q / p
	end
	ohneBjCache[offen] = { out, p }
	return out, p
end
local function haltenWert(v, bank)
	if v > 21 then
		return -1
	end
	local e = 0
	for b, q in bank do
		if b == 22 or v > b then
			e += q
		elseif v < b then
			e -= q
		end
	end
	return e
end
local zugCache = {}
-- bester Wert (Gewinn pro Einsatz, -1..1,5) mit Ziehen/Halten; gibt auch zurück, ob Ziehen besser ist
local function ziehenOderHalten(t, weich, offen)
	local key = t .. tostring(weich) .. offen
	if zugCache[key] then
		return table.unpack(zugCache[key])
	end
	local bank = bankOhneBj(offen)
	local v = wert(t, weich)
	local ergebnis
	if v > 21 then
		ergebnis = { -1, false }
	else
		local halten = haltenWert(v, bank)
		if v == 21 then
			ergebnis = { halten, false } -- bei 21 hält der Server von selbst
		else
			local ziehen = 0
			for _, k in KARTEN do
				ziehen += k[2] * (ziehenOderHalten(t + k[1], weich or k[1] == 1, offen))
			end
			ergebnis = { math.max(halten, ziehen), ziehen > halten }
		end
	end
	zugCache[key] = ergebnis
	return table.unpack(ergebnis)
end
local function verdoppelnWert(t, weich, offen)
	local bank = bankOhneBj(offen)
	local e = 0
	for _, k in KARTEN do
		e += k[2] * haltenWert(wert(t + k[1], weich or k[1] == 1), bank)
	end
	return 2 * e
end
-- Die beste Aktion für eine Hand (für die Runden gegen den echten Server)
local function besteAktion(t, weich, offen, karten)
	local ev, ziehen = ziehenOderHalten(t, weich, offen)
	if karten == 2 and verdoppelnWert(t, weich, offen) > ev then
		return "Verdoppeln"
	end
	return if ziehen then "Ziehen" else "Halten"
end
do
	local bjFaktor = K.Blackjack.BlackjackGewinn - 1
	local summe = 0
	for _, o in KARTEN do
		local _, ohneBj = bankOhneBj(o[1])
		for _, a in KARTEN do
			for _, b in KARTEN do
				local p = o[2] * a[2] * b[2]
				local t, w = a[1] + b[1], a[1] == 1 or b[1] == 1
				if wert(t, w) == 21 then
					summe += p * ohneBj * bjFaktor -- Blackjack gegen Bank-Blackjack = unentschieden
				else
					local ev = math.max((ziehenOderHalten(t, w, o[1])), verdoppelnWert(t, w, o[1]))
					summe += p * ((1 - ohneBj) * -1 + ohneBj * ev)
				end
			end
		end
	end
	quote.Blackjack = 1 + summe
end

print("\nRückzahlquote (so viel Gold kommt im Schnitt pro 1 Gold Einsatz zurück):")
for _, spiel in { "Muenze", "Rad", "Automat", "Roulette", "Blackjack" } do
	print(("  %-10s %.4f  (Kasino behält %.1f %%)"):format(spiel, quote[spiel], (1 - quote[spiel]) * 100))
	local ok = quote[spiel] >= 0.97 and quote[spiel] < (if spiel == "Blackjack" then 0.995 else 0.99)
	pruefe(spiel .. ": leicht negativ (0,97 bis 0,99)", ok, ("%.4f"):format(quote[spiel]))
end
do
	local min, max = math.huge, 0
	for _, q in rouletteQuoten do
		min, max = math.min(min, q), math.max(max, q)
	end
	pruefe("Roulette: alle Wetten gleich fair", max - min < 1e-9, ("%.4f bis %.4f"):format(min, max))
end

----------------------------------------------------------------------
-- 2. Gegen den echten Server spielen
----------------------------------------------------------------------
local spieler = Welt.spielerKommt("Zocker", 777, 10)
local Statistik = M.modul(game.ServerScriptService.Server.Statistik, "server")
local remotes = game.ReplicatedStorage.Remotes
local spielen = remotes:FindFirstChild(G.Remotes.KasinoSpielen)
local ergebnisEvent = remotes:FindFirstChild(G.Remotes.KasinoErgebnis)
local gold = spieler.leaderstats.Gold

-- Im Kasino passiert nichts, was jeden Frame zählt: größere Frames machen den Test viel schneller
M.FRAME = 1

local letztes = nil
M.ausfuehren("client", function()
	ergebnisEvent.OnClientEvent:Connect(function(d)
		letztes = d
	end)
end)

local CS = game:GetService("CollectionService")
local function hinZu(spiel)
	for _, platz in CS:GetTagged(G.Tags.Kasino) do
		if platz:GetAttribute("Spiel") == spiel then
			spieler.Character.HumanoidRootPart.CFrame = CFrame.new(platz.Position + Vector3.new(0, 0, 2))
			-- Fenster beim Spieler öffnen (wie "Spielen" mit E), damit auch die Oberfläche mitläuft
			M.ausfuehren("server", function()
				remotes:FindFirstChild(G.Remotes.KasinoOeffnen):FireClient(spieler, spiel)
			end)
			return true
		end
	end
	return false
end

local function senden(spiel, einsatz, wahl)
	letztes = nil
	M.ausfuehren("client", function()
		spielen:FireServer(spiel, einsatz, wahl)
	end)
	M.laufen(0.2)
	return letztes
end

local function nachgerechnet(d)
	if d.Spiel == "Muenze" then
		return if d.Seite == d.Wahl then K.Muenze.Gewinn else 0
	elseif d.Spiel == "Rad" then
		return K.Rad.Felder[d.Feld]
	elseif d.Spiel == "Automat" then
		local bilder = {}
		for i, id in d.Walzen do
			for _, b in K.Automat.Bilder do
				if b.Id == id then
					bilder[i] = b
				end
			end
		end
		return automatFaktor(bilder[1], bilder[2], bilder[3])
	elseif d.Spiel == "Roulette" then
		return G.rouletteFaktor(d.Wette, d.Zahl)
	end
end

gold.Value = 1000000000
local start = { Einsatz = Statistik.wert(spieler, "KasinoEinsatz"), Gewinn = Statistik.wert(spieler, "KasinoGewinn") }
local gesetztGesamt, zurueckGesamt = 0, 0

for _, spiel in { "Muenze", "Rad", "Automat", "Roulette" } do
	pruefe(spiel .. ": Spielplatz im Kasino gefunden", hinZu(spiel))
	M.laufen(0.5)
	local fehler, gesetzt, zurueck, runden = 0, 0, 0, 0
	for i = 1, RUNDEN do
		local einsatz = 100 + (i % 7) * 37 -- auch "krumme" Einsätze
		local wahl = if spiel == "Muenze" then (if i % 2 == 0 then "Kopf" else "Zahl") elseif spiel == "Roulette" then WETTEN[i % #WETTEN + 1] else nil
		local vorher = gold.Value
		local d = senden(spiel, einsatz, wahl)
		if not d or d.Abgelehnt then
			fehler += 1
			continue
		end
		M.laufen(K[spiel].Dauer + 0.2)
		local erwartet = math.floor(einsatz * nachgerechnet(d) + 0.5)
		if d.Faktor ~= nachgerechnet(d) or d.Gewinn ~= erwartet or gold.Value ~= vorher - einsatz + erwartet then
			fehler += 1
			if fehler <= 3 then
				print("   falsch:", spiel, einsatz, d.Faktor, d.Gewinn, erwartet, vorher, gold.Value)
			end
		end
		runden += 1
		gesetzt += einsatz
		zurueck += gold.Value - vorher + einsatz
	end
	gesetztGesamt += gesetzt
	zurueckGesamt += zurueck
	pruefe(spiel .. ": jede Auszahlung stimmt mit dem Ergebnis", fehler == 0 and runden == RUNDEN, runden .. " Runden, " .. fehler .. " Fehler, gespielt " .. ("%.3f"):format(zurueck / gesetzt))
end

-- Blackjack mit der besten Strategie
local function handWerte(karten)
	local t, w = 0, false
	for _, k in karten do
		local r = k.Rang
		local v = if r == "A" then 1 elseif r == "B" or r == "D" or r == "K" then 10 else tonumber(r)
		t += v
		w = w or v == 1
	end
	return t, w
end
local function bjPunkte(karten)
	return wert(handWerte(karten))
end
local function bjFaktorNachgerechnet(d)
	local sp, bp = bjPunkte(d.Spieler), bjPunkte(d.Bank)
	local sBj, bBj = #d.Spieler == 2 and sp == 21, #d.Bank == 2 and bp == 21
	if sp > 21 then
		return 0
	elseif sBj and not bBj then
		return K.Blackjack.BlackjackGewinn
	elseif bBj and not sBj then
		return 0
	elseif bp > 21 or sp > bp then
		return K.Blackjack.Gewinn
	elseif sp == bp then
		return 1
	end
	return 0
end
pruefe("Blackjack: Tisch im Kasino gefunden", hinZu("Blackjack"))
M.laufen(0.5)
do
	local fehler, runden, gesetzt, zurueck = 0, 0, 0, 0
	for i = 1, RUNDEN do
		local einsatz = 200 + (i % 5) * 11
		local vorher = gold.Value
		local d = senden("Blackjack", einsatz, "Austeilen")
		local schritte = 0
		while d and not d.Fertig and not d.Abgelehnt and schritte < 12 do
			local t, w = handWerte(d.Spieler)
			local offen = handWerte({ d.Bank[1] })
			M.laufen(0.4)
			d = senden("Blackjack", einsatz, besteAktion(t, w, offen, #d.Spieler))
			schritte += 1
		end
		if not d or not d.Fertig then
			fehler += 1
			continue
		end
		M.laufen(K.Blackjack.Dauer + #d.Bank * K.Blackjack.KartenZeit + 0.3)
		local erwartet = math.floor(d.Einsatz * bjFaktorNachgerechnet(d) + 0.5)
		if d.Gewinn ~= erwartet or gold.Value ~= vorher - d.Einsatz + erwartet then
			fehler += 1
			if fehler <= 3 then
				print("   falsch: Blackjack", d.Einsatz, d.Gewinn, erwartet, vorher, gold.Value)
			end
		end
		runden += 1
		gesetzt += d.Einsatz
		zurueck += gold.Value - vorher + d.Einsatz
	end
	gesetztGesamt += gesetzt
	zurueckGesamt += zurueck
	pruefe("Blackjack: jede Auszahlung stimmt mit den Karten", fehler == 0 and runden == RUNDEN, runden .. " Runden, " .. fehler .. " Fehler, gespielt " .. ("%.3f"):format(zurueck / gesetzt))
end

-- Statistik für Bestenlisten
local stEinsatz = Statistik.wert(spieler, "KasinoEinsatz") - start.Einsatz
local stGewinn = Statistik.wert(spieler, "KasinoGewinn") - start.Gewinn
pruefe("Statistik KasinoEinsatz zählt alle Einsätze", stEinsatz == gesetztGesamt, stEinsatz .. " / " .. gesetztGesamt)
pruefe("Statistik KasinoGewinn zählt alle Auszahlungen", stGewinn == zurueckGesamt, stGewinn .. " / " .. zurueckGesamt)

----------------------------------------------------------------------
-- 3. Freier Einsatz
----------------------------------------------------------------------
hinZu("Muenze")
M.laufen(3)
local function versuch(einsatz)
	local vorher = gold.Value
	local d = senden("Muenze", einsatz, "Kopf")
	M.laufen(K.Muenze.Dauer + 0.2)
	return d and not d.Abgelehnt and d.Einsatz == einsatz, vorher
end
gold.Value = 5000000
pruefe("Großer Einsatz (1.234.567) wird angenommen", (versuch(1234567)))
pruefe("Einsatz unter dem Minimum wird abgelehnt", not versuch(K.MinEinsatz - 1))
pruefe("Kommazahl wird abgelehnt", not versuch(150.5))
pruefe("NaN wird abgelehnt", not versuch(0 / 0))
gold.Value = 500
local ok, vorher = versuch(501)
pruefe("Mehr als man hat wird abgelehnt", not ok and gold.Value == vorher)
ok = versuch(500)
pruefe("Alles setzen geht", ok)

-- Eingabefeld im Fenster: getippter Betrag wird zum Einsatz
local feld
for _, d in spieler.PlayerGui.KasinoFenster:GetDescendants() do
	if d:IsA("TextBox") then
		feld = d
	end
end
gold.Value = 100000
if feld then
	M.ausfuehren("client", function()
		feld.Text = "12.345"
		feld.FocusLost:Fire(true)
	end)
	M.laufen(0.5)
end
pruefe("Eingabefeld: getippte 12.345 werden als 12.345 Gold Einsatz gezeigt", feld and feld.Text == "12.345", feld and feld.Text)

local fehlerZahl = 0
for _, e in ergebnisse do
	if not e.ok then
		fehlerZahl += 1
	end
end
local skriptFehler = #M.fehler
if skriptFehler > 0 then
	print("\nSkriptfehler:")
	for i = 1, math.min(5, skriptFehler) do
		print("  " .. tostring(M.fehler[i].text))
	end
end
print(("\n%d von %d Prüfungen OK, %d Skriptfehler"):format(#ergebnisse - fehlerZahl, #ergebnisse, skriptFehler))
process.exit(if fehlerZahl == 0 and skriptFehler == 0 then 0 else 1)
