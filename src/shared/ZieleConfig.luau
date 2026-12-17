-- ZieleConfig: Tutorial, Aufträge (Quests) und Erfolge.
--
-- Alles hier zählt mit "Statistiken": Zahlen, die der Server für jeden Spieler mitzählt
-- und im Spielstand speichert (siehe src/server/Statistik.luau). Diese gibt es:
--   Steine          abgebaute Steine (alle Arten)
--   Stein_<Art>     abgebaute Steine einer Art, z. B. Stein_Granit
--   Funde           aufgehobene Funde aus der Grube
--   FundeVerkauft   im Antiquitätenladen verkaufte Funde
--   Ziegel          in der Werkstatt gemachte Ziegel
--   Poliert         polierte Ziegel        Verzaubert  verzauberte Ziegel
--   Gesetzt         auf die Mauer gesetzte Ziegel
--   GoldVerdient    Gold von der Mauer und aus Verkäufen (Belohnungen zählen nicht)
--   Abschnitte      fertig gebaute Mauerabschnitte
--   Werkzeuge       neu freigeschaltete Werkzeuge     WerkzeugUpgrades  Werkzeug-Stufen gekauft
--   Dynamit         geworfene Stangen Dynamit
--   Upgrades        gekaufte Upgrade-Stufen (Laden und Werkstatt)
--   Skillpunkte     gekaufte Skillpunkte              Faehigkeiten      gelernte Fähigkeiten
--   Fahrzeuge       gekaufte Fahrzeuge                Rebirths          Neuanfänge
--   Minuten         gespielte Minuten
--   Tage            abgeholte tägliche Belohnungen
--   KasinoEinsatz   im Kasino gesetztes Gold     KasinoGewinn  im Kasino ausgezahltes Gold (Einsatz inklusive)
--
-- Belohnungen: { Gold = 50, Skillpunkte = 1, Dynamit = 3 } (alles darf fehlen)

local ZieleConfig = {}

-- Taste für das Aufträge-Fenster
ZieleConfig.Taste = Enum.KeyCode.J

-- Namen der RemoteEvents (liegen wie die anderen in ReplicatedStorage.Remotes)
ZieleConfig.RemoteDaten = "ZieleDaten" -- Server -> Client: Tutorial-Schritt, Aufträge, Erfolge
ZieleConfig.RemoteAktion = "ZieleAktion" -- Client -> Server: "Abholen", "Taeglich", "TutorialUeberspringen", "TutorialNeu", "Daten"
ZieleConfig.RemoteErfolg = "ZieleErfolg" -- Server -> Client: "Du hast einen Erfolg geschafft!"

----------------------------------------------------------------------
-- Tutorial: führt neue Spieler einmal durch das ganze Spiel
----------------------------------------------------------------------
-- Ziel  = wohin der Leuchtpfeil zeigt:
--   "Grube", "Werkstatt", "Station" (die Werkstatt-Station, an der es gerade weitergeht),
--   "Mauer" (nächster freier Platz), "Laden:<LadenId>" (z. B. "Laden:Werkzeuge")
-- Ort    = true: Der Schritt ist fertig, sobald man nah genug dran ist (Radius in Studs)
-- Stat   = der Schritt ist fertig, wenn diese Statistik um Menge gestiegen ist
-- Dauer  = der Schritt geht nach so vielen Sekunden von selbst weiter
ZieleConfig.Tutorial = {
	{
		Id = "Grube",
		Titel = "Willkommen in Mauerstadt!",
		Text = "Du baust die Chinesische Mauer, Ziegel für Ziegel. Geh zuerst zur Grube im Steinbruch.",
		Ziel = "Grube",
		Ort = true,
		Radius = 34,
	},
	{
		Id = "Abbauen",
		Titel = "Stein abbauen",
		Text = "Klick in der Grube auf den Stein, um ihn abzubauen.",
		Ziel = "Grube",
		Stat = "Steine",
		Menge = 8,
	},
	{
		Id = "ZurWerkstatt",
		Titel = "Ab in die Werkstatt",
		Text = "Bring die Steine in die Werkstatt in der Stadt. Folge dem Leuchtstrahl über die Brücke nach Osten.",
		Ziel = "Werkstatt",
		Ort = true,
		Radius = 26,
	},
	{
		Id = "Ziegel",
		Titel = "Ziegel machen",
		Text = "Aus Stein werden Ziegel: schmelzen, formen, abkühlen.",
		Ziel = "Station",
		Stat = "Ziegel",
		Menge = 1,
	},
	{
		Id = "Mauer",
		Titel = "Die Mauer bauen",
		Text = "Bring die Ziegel zur Mauer im Osten und setz sie mit E. Jeder Ziegel bringt Gold!",
		Ziel = "Mauer",
		Stat = "Gesetzt",
		Menge = 5,
		Belohnung = { Gold = 30 },
	},
	{
		Id = "Werkzeug",
		Titel = "Ein besseres Werkzeug",
		Text = "Mit deinem Gold kaufst du bessere Werkzeuge. Hol dir im Werkzeugladen den Schraubenzieher!",
		Ziel = "Laden:Werkzeuge",
		Stat = "Werkzeuge",
		Menge = 1,
	},
	{
		Id = "Fertig",
		Titel = "Super, jetzt kennst du alles!",
		Text = "Links stehen deine Aufträge (Taste J). Erledige sie für Belohnungen. Viel Spaß beim Bauen!",
		Dauer = 12,
		Belohnung = { Gold = 50 },
	},
}

-- Zusätzliche Hinweise im Ziegel-Schritt, je nachdem, wo man in der Werkstatt gerade steht
-- (Schlüssel = Attribut WerkbankPhase des Spielers, "Leer" = noch nichts eingelegt)
ZieleConfig.WerkstattHinweise = {
	Leer = "Geh zum Schmelzofen und leg deine Steine ein (E).",
	Schmelzen = "Tippe schnell auf den Blasebalg, bis der Ofen heiß ist!",
	Formen = "Geh zur Formpresse und halte gedrückt, bis die Ziegel geformt sind.",
	Abkuehlen = "Die Ziegel kühlen im Kühlbecken ab. Kurz warten!",
	Fertig = "Hol deine Ziegel am Kühlbecken ab.",
}

----------------------------------------------------------------------
-- Aufträge: Es gibt immer 3 gleichzeitig. Ist einer erledigt, holt man die Belohnung ab,
-- und der nächste rückt nach. Gezählt wird ab dem Moment, in dem der Auftrag erscheint.
----------------------------------------------------------------------
ZieleConfig.Gleichzeitig = 3

ZieleConfig.Auftraege = {
	{ Text = "Baue 30 Steine ab", Stat = "Steine", Menge = 30, Belohnung = { Gold = 20 } },
	{ Text = "Mach 20 Ziegel", Stat = "Ziegel", Menge = 20, Belohnung = { Gold = 25 } },
	{ Text = "Setze 25 Ziegel auf die Mauer", Stat = "Gesetzt", Menge = 25, Belohnung = { Gold = 40 } },
	{ Text = "Kauf 2 Upgrades", Stat = "Upgrades", Menge = 2, Belohnung = { Skillpunkte = 1 } },
	{ Text = "Finde etwas in der Grube", Stat = "Funde", Menge = 1, Belohnung = { Gold = 30 } },
	{ Text = "Baue 10 Sandstein ab", Stat = "Stein_Sandstein", Menge = 10, Belohnung = { Gold = 40 } },
	{ Text = "Setze 100 Ziegel auf die Mauer", Stat = "Gesetzt", Menge = 100, Belohnung = { Gold = 100 } },
	{ Text = "Verkaufe 3 Funde im Antiquitätenladen", Stat = "FundeVerkauft", Menge = 3, Belohnung = { Gold = 50 } },
	{ Text = "Schalte ein neues Werkzeug frei", Stat = "Werkzeuge", Menge = 1, Belohnung = { Gold = 60 } },
	{ Text = "Verbessere Werkzeuge um 3 Stufen", Stat = "WerkzeugUpgrades", Menge = 3, Belohnung = { Dynamit = 3 } },
	{ Text = "Baue 20 Granit ab", Stat = "Stein_Granit", Menge = 20, Belohnung = { Gold = 120 } },
	{ Text = "Lerne 2 Fähigkeiten", Stat = "Faehigkeiten", Menge = 2, Belohnung = { Skillpunkte = 1 } },
	{ Text = "Kauf dir ein Fahrzeug", Stat = "Fahrzeuge", Menge = 1, Belohnung = { Gold = 150 } },
	{ Text = "Mach 100 Ziegel", Stat = "Ziegel", Menge = 100, Belohnung = { Gold = 150 } },
	{ Text = "Wirf 5 Stangen Dynamit", Stat = "Dynamit", Menge = 5, Belohnung = { Dynamit = 5 } },
	{ Text = "Bau einen Mauerabschnitt fertig", Stat = "Abschnitte", Menge = 1, Belohnung = { Skillpunkte = 2 } },
	{ Text = "Verdiene 2.000 Gold", Stat = "GoldVerdient", Menge = 2000, Belohnung = { Gold = 300 } },
	{ Text = "Baue 25 Marmor ab", Stat = "Stein_Marmor", Menge = 25, Belohnung = { Gold = 400 } },
	{ Text = "Poliere 30 Ziegel", Stat = "Poliert", Menge = 30, Belohnung = { Gold = 400 } },
	{ Text = "Setze 1.000 Ziegel auf die Mauer", Stat = "Gesetzt", Menge = 1000, Belohnung = { Gold = 1000, Skillpunkte = 2 } },
	{ Text = "Baue 30 Jade ab", Stat = "Stein_Jade", Menge = 30, Belohnung = { Gold = 1500 } },
	{ Text = "Bau 3 Mauerabschnitte fertig", Stat = "Abschnitte", Menge = 3, Belohnung = { Skillpunkte = 3 } },
	{ Text = "Mach einen Rebirth", Stat = "Rebirths", Menge = 1, Belohnung = { Skillpunkte = 3 } },
	{ Text = "Verzaubere 50 Ziegel", Stat = "Verzaubert", Menge = 50, Belohnung = { Gold = 2000 } },
	{ Text = "Baue 20 Lavastein ab", Stat = "Stein_Lavastein", Menge = 20, Belohnung = { Gold = 3000 } },
}

-- Sind alle Aufträge oben erledigt, geht es endlos mit diesen weiter.
-- Jede Runde werden Menge und Belohnung um den Faktor größer.
ZieleConfig.EndlosFaktor = 1.5
ZieleConfig.Endlos = {
	{ Text = "Baue %s Steine ab", Stat = "Steine", Menge = 500, Belohnung = { Gold = 800 } },
	{ Text = "Setze %s Ziegel auf die Mauer", Stat = "Gesetzt", Menge = 500, Belohnung = { Gold = 1000 } },
	{ Text = "Mach %s Ziegel", Stat = "Ziegel", Menge = 500, Belohnung = { Gold = 800 } },
	{ Text = "Verdiene %s Gold", Stat = "GoldVerdient", Menge = 10000, Belohnung = { Gold = 1500, Skillpunkte = 1 } },
	{ Text = "Finde %s Dinge in der Grube", Stat = "Funde", Menge = 10, Belohnung = { Gold = 1000 } },
	{ Text = "Bau %s Mauerabschnitte fertig", Stat = "Abschnitte", Menge = 2, Belohnung = { Skillpunkte = 2 } },
}

----------------------------------------------------------------------
-- Tägliche Belohnung: einmal pro Tag abholen. Wer jeden Tag kommt, baut eine Serie auf,
-- und die Belohnung wird größer. Nach Tag 7 geht es wieder bei Tag 1 los (die Serie zählt weiter).
-- Verpasst man einen Tag, fängt die Serie neu an.
-- Ein neuer Tag beginnt um Mitternacht UTC (in Deutschland 1 Uhr nachts, im Sommer 2 Uhr).
----------------------------------------------------------------------
ZieleConfig.Taeglich = {
	{ Gold = 50 },
	{ Gold = 100 },
	{ Gold = 100, Dynamit = 3 },
	{ Gold = 250 },
	{ Skillpunkte = 1 },
	{ Gold = 500, Dynamit = 5 },
	{ Gold = 1000, Skillpunkte = 2 },
}
-- Pro Rebirth gibt es so viel mehr Gold bei der täglichen Belohnung (0.5 = +50 %)
ZieleConfig.TaeglichRebirthBonus = 0.5

-- Zahl mit Punkten lesbar machen: 12500 -> "12.500"
function ZieleConfig.zahl(n)
	local text = tostring(math.floor(n))
	local mitPunkten = text:reverse():gsub("(%d%d%d)", "%1."):reverse()
	if mitPunkten:sub(1, 1) == "." then
		mitPunkten = mitPunkten:sub(2)
	end
	return mitPunkten
end

-- Auftrag Nummer nr (1, 2, 3, ...). Nach der festen Liste kommen die endlosen.
function ZieleConfig.auftrag(nr)
	local fest = ZieleConfig.Auftraege[nr]
	if fest then
		return fest
	end
	local k = nr - #ZieleConfig.Auftraege - 1 -- 0, 1, 2, ...
	local vorlage = ZieleConfig.Endlos[k % #ZieleConfig.Endlos + 1]
	local runde = math.floor(k / #ZieleConfig.Endlos)
	local faktor = ZieleConfig.EndlosFaktor ^ runde
	local menge = math.max(1, math.floor(vorlage.Menge * faktor + 0.5))
	local belohnung = {}
	for name, wert in vorlage.Belohnung do
		belohnung[name] = math.max(1, math.floor(wert * faktor + 0.5))
	end
	return {
		Text = string.format(vorlage.Text, ZieleConfig.zahl(menge)),
		Stat = vorlage.Stat,
		Menge = menge,
		Belohnung = belohnung,
	}
end

-- Belohnung als Text, z. B. "+50 Gold, +1 Skillpunkt"
function ZieleConfig.belohnungText(belohnung)
	if not belohnung then
		return ""
	end
	local teile = {}
	if belohnung.Gold then
		table.insert(teile, "+" .. ZieleConfig.zahl(belohnung.Gold) .. " Gold")
	end
	if belohnung.Skillpunkte then
		table.insert(teile, "+" .. belohnung.Skillpunkte .. (if belohnung.Skillpunkte == 1 then " Skillpunkt" else " Skillpunkte"))
	end
	if belohnung.Dynamit then
		table.insert(teile, "+" .. belohnung.Dynamit .. " Dynamit")
	end
	return table.concat(teile, ", ")
end

----------------------------------------------------------------------
-- Erfolge: einmalige Meilensteine. Die Belohnung kommt sofort.
-- Jede Reihe hat mehrere Stufen (I, II, III, ...). Gezählt wird alles seit Spielbeginn,
-- auch über Rebirths hinweg.
----------------------------------------------------------------------
-- Stufen = { Menge, Belohnung } pro Stufe
local ERFOLG_REIHEN = {
	{ Id = "Ziegelsetzer", Name = "Ziegelsetzer", Text = "Setze %s Ziegel auf die Mauer", Stat = "Gesetzt", Stufen = {
		{ 10, { Gold = 20 } }, { 100, { Gold = 100 } }, { 1000, { Gold = 800, Skillpunkte = 1 } }, { 10000, { Gold = 6000, Skillpunkte = 2 } }, { 100000, { Gold = 50000, Skillpunkte = 3 } },
	} },
	{ Id = "Steinbrecher", Name = "Steinbrecher", Text = "Baue %s Steine ab", Stat = "Steine", Stufen = {
		{ 50, { Gold = 20 } }, { 500, { Gold = 150 } }, { 5000, { Gold = 1500, Skillpunkte = 1 } }, { 50000, { Gold = 12000, Skillpunkte = 2 } },
	} },
	{ Id = "Ziegelmeister", Name = "Ziegelmeister", Text = "Mach %s Ziegel", Stat = "Ziegel", Stufen = {
		{ 50, { Gold = 30 } }, { 500, { Gold = 200 } }, { 5000, { Gold = 2000, Skillpunkte = 1 } },
	} },
	{ Id = "Reich", Name = "Reich wie ein Kaiser", Text = "Verdiene insgesamt %s Gold", Stat = "GoldVerdient", Stufen = {
		{ 1000, { Skillpunkte = 1 } }, { 25000, { Skillpunkte = 2 } }, { 500000, { Skillpunkte = 3 } },
	} },
	{ Id = "Baumeister", Name = "Baumeister", Text = "Bau %s Mauerabschnitte fertig", Stat = "Abschnitte", Stufen = {
		{ 1, { Gold = 200 } }, { 5, { Gold = 1500, Skillpunkte = 1 } }, { 25, { Gold = 10000, Skillpunkte = 2 } }, { 100, { Gold = 50000, Skillpunkte = 3 } },
	} },
	{ Id = "Schatzsucher", Name = "Schatzsucher", Text = "Finde %s Dinge in der Grube", Stat = "Funde", Stufen = {
		{ 1, { Gold = 25 } }, { 25, { Gold = 400 } }, { 200, { Gold = 3000, Skillpunkte = 1 } },
	} },
	{ Id = "Sprengmeister", Name = "Sprengmeister", Text = "Wirf %s Stangen Dynamit", Stat = "Dynamit", Stufen = {
		{ 1, { Dynamit = 2 } }, { 50, { Dynamit = 15 } }, { 500, { Dynamit = 60 } },
	} },
	{ Id = "Juwelier", Name = "Juwelier", Text = "Poliere %s Ziegel", Stat = "Poliert", Stufen = {
		{ 25, { Gold = 300 } }, { 500, { Gold = 4000 } },
	} },
	{ Id = "Zauberer", Name = "Zauberer", Text = "Verzaubere %s Ziegel", Stat = "Verzaubert", Stufen = {
		{ 25, { Gold = 1000 } }, { 500, { Gold = 10000, Skillpunkte = 2 } },
	} },
	{ Id = "Jadejaeger", Name = "Jadejäger", Text = "Baue %s Jade ab", Stat = "Stein_Jade", Stufen = {
		{ 1, { Gold = 50 } }, { 100, { Gold = 2500 } },
	} },
	{ Id = "Vulkan", Name = "Aus dem Vulkan", Text = "Baue %s Lavastein ab", Stat = "Stein_Lavastein", Stufen = {
		{ 1, { Gold = 100 } }, { 100, { Gold = 6000, Skillpunkte = 1 } },
	} },
	{ Id = "Werkzeugsammler", Name = "Werkzeugsammler", Text = "Schalte %s Werkzeuge frei", Stat = "Werkzeuge", Stufen = {
		{ 1, { Gold = 20 } }, { 3, { Gold = 300 } }, { 5, { Gold = 5000, Skillpunkte = 1 } },
	} },
	{ Id = "Fuhrpark", Name = "Fuhrpark", Text = "Kauf %s Fahrzeuge", Stat = "Fahrzeuge", Stufen = {
		{ 1, { Gold = 100 } }, { 4, { Gold = 5000 } },
	} },
	{ Id = "Gelehrter", Name = "Gelehrter", Text = "Lerne %s Fähigkeiten", Stat = "Faehigkeiten", Stufen = {
		{ 1, { Gold = 50 } }, { 10, { Skillpunkte = 2 } },
	} },
	{ Id = "Wiedergeburt", Name = "Wiedergeburt", Text = "Mach %s Rebirths", Stat = "Rebirths", Stufen = {
		{ 1, { Skillpunkte = 2 } }, { 5, { Skillpunkte = 4 } }, { 20, { Skillpunkte = 8 } },
	} },
	{ Id = "Treue", Name = "Treuer Baumeister", Text = "Hol %s Mal die tägliche Belohnung ab", Stat = "Tage", Stufen = {
		{ 3, { Gold = 150 } }, { 7, { Skillpunkte = 1 } }, { 30, { Skillpunkte = 3 } },
	} },
	{ Id = "Ausdauer", Name = "Ausdauer", Text = "Spiel %s Minuten", Stat = "Minuten", Stufen = {
		{ 30, { Gold = 100 } }, { 300, { Gold = 1500 } }, { 1500, { Gold = 10000, Skillpunkte = 2 } },
	} },
}

local ROEMISCH = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII" }

-- Die Liste aller Erfolge, Stufe für Stufe ausgeschrieben
ZieleConfig.Erfolge = {}
for _, reihe in ERFOLG_REIHEN do
	for nummer, stufe in reihe.Stufen do
		local name = reihe.Name
		if #reihe.Stufen > 1 then
			name ..= " " .. ROEMISCH[nummer]
		end
		table.insert(ZieleConfig.Erfolge, {
			Id = reihe.Id .. nummer,
			Reihe = reihe.Id,
			Stufe = nummer,
			Name = name,
			Text = string.format(reihe.Text, ZieleConfig.zahl(stufe[1])),
			Stat = reihe.Stat,
			Menge = stufe[1],
			Belohnung = stufe[2],
		})
	end
end

return ZieleConfig
