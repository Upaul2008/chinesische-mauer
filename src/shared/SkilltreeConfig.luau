-- SkilltreeConfig: der große Skilltree, die Runen für Werkzeuge und die aktiven Kräfte.
--
-- GameConfig.Skilltree, GameConfig.Runen und GameConfig.Kraefte kommen aus dieser Datei
-- (GameConfig.luau holt sie mit require). Hier kann man alles ändern, ohne GameConfig anzufassen.
--
-- SKILLTREE
--   Skillpunkte gibt es für jedes neue Level (siehe GameConfig.Level) und für jeden Rebirth.
--   Mit Punkten lernt man Fähigkeiten im Laden "Fähigkeiten". Jeder Zweig hat einen eigenen Reiter.
--   Eine Fähigkeit kann man erst lernen, wenn
--     - alle Fähigkeiten unter "Braucht" schon gelernt sind (so entsteht der Baum),
--     - man Level "AbLevel" erreicht hat (ohne Angabe: gleich),
--     - man schon "AbRebirth" Rebirths gemacht hat (zählt alle Rebirths, auch vor einem Prestige).
--   Der Skilltree bleibt bei Rebirth und Prestige erhalten.
--
--   Platz = wo die Fähigkeit im Reiter steht: { links/rechts, Reihe }
--     links/rechts: 0 = links, 0.5 = Mitte, 1 = rechts.  Reihe: 0 = ganz oben, 1 darunter, ...
--
--   Wirkung (mehrere Fähigkeiten zählen zusammen; Prozente werden mit Upgrades malgenommen):
--     Kraft = +0.2 heißt 20 % mehr Stein pro Schlag      Abklingzeit = -0.1 heißt 10 % kürzere Pause
--     Tragkraft = +10 Steine                              Laufen = +3 Lauftempo
--     Springen = +3 Studs höher springen                  ZeitProStein = -0.2 heißt Werkstatt 20 % schneller
--     ZeitProZiegel = -0.3 heißt "Alle setzen" 30 % schneller
--     Gold = +0.2 heißt 20 % mehr Gold pro Ziegel          Funde = +0.5 heißt 50 % öfter Funde
--     FundWert = +0.5 heißt Funde bringen 50 % mehr Gold im Antiquitätenladen
--     Doppelschlag = 0.05 heißt: jeder abgebaute Stein ist mit 5 % Chance doppelt
--     Edelader = 0.03 heißt: jeder abgebaute Stein wird mit 3 % Chance zur nächstbesseren Steinart
--     Glueckskelle = 0.03 heißt: jeder Ziegel bringt mit 3 % Chance fünfmal so viel Gold
--     DynamitRadius = +0.3 heißt Dynamit-Loch 30 % größer
--     OfenStufe = +1 heißt: doppelt so viel Platz im Schmelzofen (wie eine Stufe "Größerer Schmelzofen")
--     VeredelGold = +0.25 heißt polierte und verzauberte Ziegel bringen 25 % vom Grundwert mehr
--     HauerTempo, TraegerTempo, LagerGroesse, FabrikLager, BandZeit, MaschinenZeit: Mitarbeiter und Fabrik
--     KraftDauer = +0.25 heißt aktive Kräfte halten 25 % länger
--     KraftAbklingzeit = -0.2 heißt aktive Kräfte sind 20 % schneller wieder bereit
--     RunenPlaetze = +1 Rune mehr pro Werkzeug        RunenMax = +2 Stufen mehr pro Rune
--     RunenPreis = -0.3 heißt Runen 30 % billiger
--     Erbe (wirkt beim Rebirth, damit man schneller wieder dort ist, wo man vorher war):
--       StartWerkzeug = 3 heißt: nach jedem Rebirth hat man die ersten 3 Werkzeuge schon (bis Schaufel)
--       UpgradesBehalten = 0.2 heißt: 20 % jeder Upgrade-Stufe bleiben beim Rebirth
--       StartGold = so viel Gold hat man nach jedem Rebirth (zusätzlich zum Siegel-Bonus)
--       RebirthPunkte = so viele Skillpunkte gibt es bei jedem Rebirth zusätzlich
--
--   Kraft = "Riesenkraft"  schaltet eine aktive Kraft frei (siehe Kraefte unten)
--   Runen = { "Wucht" }    schaltet Runen für Werkzeuge frei (siehe Runen unten)
--   Fähigkeiten ohne Wirkung schalten sonst etwas frei (BrauchtFaehigkeit bei Werkzeugen, Mitarbeitern, Fabrik).

local SkilltreeConfig = {}

local function farbe(r, g, b)
	return Color3.fromRGB(r, g, b)
end

SkilltreeConfig.Skilltree = {
	-- Früher kaufte man Skillpunkte mit Gold (geht nicht mehr, nur für alte Spielstände)
	PunktPreis = 50,
	PunktPreisFaktor = 1.5,

	-- Die Reiter im Fenster, von links nach rechts. AbRebirth: Reiter ist bis dahin noch zu (nur zum Anschauen).
	Zweige = {
		{ Id = "Abbau", Name = "Abbau", Farbe = farbe(190, 90, 60) },
		{ Id = "Tragen", Name = "Tragen", Farbe = farbe(70, 130, 190) },
		{ Id = "Handwerk", Name = "Werkstatt", Farbe = farbe(90, 160, 90) },
		{ Id = "Mauer", Name = "Mauer & Gold", Farbe = farbe(220, 170, 50) },
		{ Id = "Kraefte", Name = "Kräfte", Farbe = farbe(230, 110, 60) },
		{ Id = "Zauberei", Name = "Runen", Farbe = farbe(160, 100, 230), AbRebirth = 1 },
		{ Id = "Betrieb", Name = "Betrieb", Farbe = farbe(110, 170, 180), AbRebirth = 1 },
		{ Id = "Erbe", Name = "Erbe", Farbe = farbe(230, 80, 120), AbRebirth = 1 },
	},

	Faehigkeiten = {
		------------------------------------------------------------------
		-- Abbau: links Kraft und Tempo, Mitte Glück, rechts neue Werkzeuge
		------------------------------------------------------------------
		{ Id = "StarkeArme1", Zweig = "Abbau", Platz = { 0.5, 0 }, Name = "Starke Arme I", Kosten = 1, Wirkung = { Kraft = 0.2 } },
		{ Id = "SchnellerSchlag1", Zweig = "Abbau", Platz = { 0, 1 }, Name = "Schneller Schlag I", Kosten = 1, Braucht = { "StarkeArme1" }, Wirkung = { Abklingzeit = -0.1 } },
		{ Id = "Zwillingsschlag1", Zweig = "Abbau", Platz = { 0.5, 1 }, Name = "Zwillingsschlag I", Kosten = 2, AbLevel = 6, Braucht = { "StarkeArme1" }, Wirkung = { Doppelschlag = 0.05 } },
		{ Id = "StarkeArme2", Zweig = "Abbau", Platz = { 1, 1 }, Name = "Starke Arme II", Kosten = 2, Braucht = { "StarkeArme1" }, Wirkung = { Kraft = 0.3 } },
		{ Id = "SchnellerSchlag2", Zweig = "Abbau", Platz = { 0, 2 }, Name = "Schneller Schlag II", Kosten = 3, Braucht = { "SchnellerSchlag1" }, Wirkung = { Abklingzeit = -0.15 } },
		{ Id = "Steinkenner1", Zweig = "Abbau", Platz = { 0.5, 2 }, Name = "Steinkenner I", Kosten = 3, AbLevel = 12, Braucht = { "Zwillingsschlag1" }, Wirkung = { Edelader = 0.03 } },
		{ Id = "Meisterschmied", Zweig = "Abbau", Platz = { 1, 2 }, Name = "Meisterschmied", Kosten = 3, AbLevel = 8, Braucht = { "StarkeArme2" }, Wirkung = {}, Text = "Der Werkzeugladen verkauft dir den Bohrer." },
		{ Id = "Sprengmeister1", Zweig = "Abbau", Platz = { 0, 3 }, Name = "Sprengmeister I", Kosten = 2, AbLevel = 10, Braucht = { "SchnellerSchlag2" }, Wirkung = { DynamitRadius = 0.3 } },
		{ Id = "Zwillingsschlag2", Zweig = "Abbau", Platz = { 0.5, 3 }, Name = "Zwillingsschlag II", Kosten = 4, AbLevel = 20, Braucht = { "Steinkenner1" }, Wirkung = { Doppelschlag = 0.07 } },
		{ Id = "Drachenschmiede", Zweig = "Abbau", Platz = { 1, 3 }, Name = "Ingenieur", Kosten = 5, AbLevel = 18, Braucht = { "Meisterschmied" }, Wirkung = {}, Text = "Der Werkzeugladen verkauft dir die Grabmaschine." },
		{ Id = "StarkeArme3", Zweig = "Abbau", Platz = { 0, 4 }, Name = "Starke Arme III", Kosten = 4, AbLevel = 24, Braucht = { "Sprengmeister1" }, Wirkung = { Kraft = 0.4 } },
		{ Id = "Steinkenner2", Zweig = "Abbau", Platz = { 0.5, 4 }, Name = "Steinkenner II", Kosten = 5, AbRebirth = 1, Braucht = { "Zwillingsschlag2" }, Wirkung = { Edelader = 0.04 } },
		{ Id = "Jadeschmied", Zweig = "Abbau", Platz = { 1, 4 }, Name = "Jadeschmied", Kosten = 4, AbRebirth = 1, Braucht = { "Drachenschmiede" }, Wirkung = {}, Text = "Der Werkzeugladen verkauft dir die Jadehacke: riesige Kuhlen, jeder Ziegel x22 Gold." },
		{ Id = "SchnellerSchlag3", Zweig = "Abbau", Platz = { 0, 5 }, Name = "Schneller Schlag III", Kosten = 5, AbLevel = 35, Braucht = { "StarkeArme3" }, Wirkung = { Abklingzeit = -0.15 } },
		{ Id = "Zwillingsschlag3", Zweig = "Abbau", Platz = { 0.5, 5 }, Name = "Zwillingsschlag III", Kosten = 6, AbRebirth = 2, Braucht = { "Steinkenner2" }, Wirkung = { Doppelschlag = 0.1 } },
		{ Id = "Kaiserschmied", Zweig = "Abbau", Platz = { 1, 5 }, Name = "Kaiserschmied", Kosten = 6, AbRebirth = 2, Braucht = { "Jadeschmied" }, Wirkung = {}, Text = "Der Werkzeugladen verkauft dir den Kaiserbohrer: bohrt fast ohne Pause, jeder Ziegel x35 Gold." },
		{ Id = "Sprengmeister2", Zweig = "Abbau", Platz = { 0, 6 }, Name = "Sprengmeister II", Kosten = 4, AbLevel = 50, Braucht = { "SchnellerSchlag3" }, Wirkung = { DynamitRadius = 0.4 } },
		{ Id = "Steinkenner3", Zweig = "Abbau", Platz = { 0.5, 6 }, Name = "Steinkenner III", Kosten = 7, AbRebirth = 3, Braucht = { "Zwillingsschlag3" }, Wirkung = { Edelader = 0.05 } },
		{ Id = "Drachenschmied", Zweig = "Abbau", Platz = { 1, 6 }, Name = "Drachenschmied", Kosten = 8, AbRebirth = 4, Braucht = { "Kaiserschmied" }, Wirkung = {}, Text = "Der Werkzeugladen verkauft dir die Drachenhacke: das stärkste Werkzeug, jeder Ziegel x70 Gold." },
		{ Id = "HerrDerBerge", Zweig = "Abbau", Platz = { 0.5, 7 }, Name = "Herr der Berge", Kosten = 10, AbRebirth = 5, Braucht = { "Sprengmeister2", "Steinkenner3", "Drachenschmied" }, Wirkung = { Kraft = 1.0, Abklingzeit = -0.1, Doppelschlag = 0.1 } },

		------------------------------------------------------------------
		-- Tragen: links Laufen, Mitte Springen, rechts Rucksack
		------------------------------------------------------------------
		{ Id = "Rucksack1", Zweig = "Tragen", Platz = { 0.5, 0 }, Name = "Großer Rucksack I", Kosten = 1, Wirkung = { Tragkraft = 10 } },
		{ Id = "FlinkeFuesse1", Zweig = "Tragen", Platz = { 0, 1 }, Name = "Flinke Füße I", Kosten = 1, Braucht = { "Rucksack1" }, Wirkung = { Laufen = 3 } },
		{ Id = "Rucksack2", Zweig = "Tragen", Platz = { 1, 1 }, Name = "Großer Rucksack II", Kosten = 2, Braucht = { "Rucksack1" }, Wirkung = { Tragkraft = 20 } },
		{ Id = "FlinkeFuesse2", Zweig = "Tragen", Platz = { 0, 2 }, Name = "Flinke Füße II", Kosten = 2, Braucht = { "FlinkeFuesse1" }, Wirkung = { Laufen = 4 } },
		{ Id = "Bergziege1", Zweig = "Tragen", Platz = { 0.5, 2 }, Name = "Bergziege I", Kosten = 2, AbLevel = 8, Braucht = { "FlinkeFuesse1" }, Wirkung = { Springen = 3 }, Text = "Damit kommst du leichter aus der Grube." },
		{ Id = "Rucksack3", Zweig = "Tragen", Platz = { 1, 2 }, Name = "Großer Rucksack III", Kosten = 4, Braucht = { "Rucksack2" }, Wirkung = { Tragkraft = 40 } },
		{ Id = "FlinkeFuesse3", Zweig = "Tragen", Platz = { 0, 3 }, Name = "Flinke Füße III", Kosten = 4, AbLevel = 22, Braucht = { "FlinkeFuesse2" }, Wirkung = { Laufen = 5 } },
		{ Id = "Bergziege2", Zweig = "Tragen", Platz = { 0.5, 3 }, Name = "Bergziege II", Kosten = 3, AbLevel = 18, Braucht = { "Bergziege1" }, Wirkung = { Springen = 4 } },
		{ Id = "Rucksack4", Zweig = "Tragen", Platz = { 1, 3 }, Name = "Großer Rucksack IV", Kosten = 5, AbLevel = 20, Braucht = { "Rucksack3" }, Wirkung = { Tragkraft = 60 } },
		{ Id = "Packesel1", Zweig = "Tragen", Platz = { 0.5, 4 }, Name = "Packesel I", Kosten = 5, AbLevel = 30, Braucht = { "Bergziege2", "Rucksack4" }, Wirkung = { Tragkraft = 50 } },
		{ Id = "Windlaeufer", Zweig = "Tragen", Platz = { 0, 4 }, Name = "Windläufer", Kosten = 6, AbRebirth = 1, Braucht = { "FlinkeFuesse3" }, Wirkung = { Laufen = 8 } },
		{ Id = "Rucksack5", Zweig = "Tragen", Platz = { 1, 4 }, Name = "Großer Rucksack V", Kosten = 6, AbRebirth = 1, Braucht = { "Rucksack4" }, Wirkung = { Tragkraft = 100 } },
		{ Id = "Packesel2", Zweig = "Tragen", Platz = { 0.5, 5 }, Name = "Packesel II", Kosten = 7, AbRebirth = 2, Braucht = { "Packesel1" }, Wirkung = { Tragkraft = 120 } },
		{ Id = "Bodenlos", Zweig = "Tragen", Platz = { 1, 5 }, Name = "Bodenloser Sack", Kosten = 8, AbRebirth = 3, Braucht = { "Rucksack5" }, Wirkung = { Tragkraft = 200 } },
		{ Id = "Lastdrache", Zweig = "Tragen", Platz = { 0.5, 6 }, Name = "Lastdrache", Kosten = 12, AbRebirth = 5, Braucht = { "Packesel2", "Bodenlos", "Windlaeufer" }, Wirkung = { Tragkraft = 400, Laufen = 6 } },

		------------------------------------------------------------------
		-- Werkstatt: links Funde und Veredeln, Mitte Ofen, rechts Tempo
		------------------------------------------------------------------
		{ Id = "GeuebteHaende1", Zweig = "Handwerk", Platz = { 0.5, 0 }, Name = "Geübte Hände I", Kosten = 1, Wirkung = { ZeitProStein = -0.2 } },
		{ Id = "Sparsam", Zweig = "Handwerk", Platz = { 0, 1 }, Name = "Sorgfältig", Kosten = 2, Braucht = { "GeuebteHaende1" }, Wirkung = { Funde = 0.25 } },
		{ Id = "GeuebteHaende2", Zweig = "Handwerk", Platz = { 1, 1 }, Name = "Geübte Hände II", Kosten = 2, Braucht = { "GeuebteHaende1" }, Wirkung = { ZeitProStein = -0.2 } },
		{ Id = "Glueckspilz", Zweig = "Handwerk", Platz = { 0, 2 }, Name = "Glückspilz", Kosten = 2, Braucht = { "Sparsam" }, Wirkung = { Funde = 0.5 } },
		{ Id = "Ofenbauer1", Zweig = "Handwerk", Platz = { 0.5, 2 }, Name = "Ofenbauer I", Kosten = 3, AbLevel = 8, Braucht = { "GeuebteHaende2" }, Wirkung = { OfenStufe = 1 } },
		{ Id = "GeuebteHaende3", Zweig = "Handwerk", Platz = { 1, 2 }, Name = "Geübte Hände III", Kosten = 4, Braucht = { "GeuebteHaende2" }, Wirkung = { ZeitProStein = -0.25 } },
		-- Veredeln an der Werkstatt (siehe GameConfig.Verarbeitung.Veredelungen)
		{ Id = "Polieren", Zweig = "Handwerk", Platz = { 0, 3 }, Name = "Polieren", Kosten = 2, AbLevel = 6, Braucht = { "Glueckspilz" }, Wirkung = {}, Text = "Am Veredelungstisch kannst du Ziegel polieren: +50 % Gold." },
		{ Id = "Ofenbauer2", Zweig = "Handwerk", Platz = { 0.5, 3 }, Name = "Ofenbauer II", Kosten = 4, AbLevel = 18, Braucht = { "Ofenbauer1" }, Wirkung = { OfenStufe = 1 } },
		{ Id = "GeuebteHaende4", Zweig = "Handwerk", Platz = { 1, 3 }, Name = "Geübte Hände IV", Kosten = 5, AbLevel = 24, Braucht = { "GeuebteHaende3" }, Wirkung = { ZeitProStein = -0.25 } },
		{ Id = "Verzaubern", Zweig = "Handwerk", Platz = { 0, 4 }, Name = "Verzaubern", Kosten = 4, AbLevel = 12, Braucht = { "Polieren" }, Wirkung = {}, Text = "Am Veredelungstisch kannst du Ziegel verzaubern: +150 % Gold." },
		{ Id = "Edelpolitur", Zweig = "Handwerk", Platz = { 0.5, 4 }, Name = "Edelpolitur", Kosten = 5, AbLevel = 28, Braucht = { "Ofenbauer2", "Verzaubern" }, Wirkung = { VeredelGold = 0.25 } },
		{ Id = "Feuerhand", Zweig = "Handwerk", Platz = { 1, 4 }, Name = "Feuerhand", Kosten = 6, AbRebirth = 1, Braucht = { "GeuebteHaende4" }, Wirkung = { ZeitProStein = -0.3 } },
		{ Id = "Hexenmeister", Zweig = "Handwerk", Platz = { 0, 5 }, Name = "Hexenmeister", Kosten = 7, AbRebirth = 1, Braucht = { "Verzaubern" }, Wirkung = { VeredelGold = 0.5 } },
		{ Id = "Ofenbauer3", Zweig = "Handwerk", Platz = { 0.5, 5 }, Name = "Ofenbauer III", Kosten = 7, AbRebirth = 2, Braucht = { "Edelpolitur" }, Wirkung = { OfenStufe = 2 } },
		{ Id = "GeuebteHaende5", Zweig = "Handwerk", Platz = { 1, 5 }, Name = "Geübte Hände V", Kosten = 8, AbRebirth = 3, Braucht = { "Feuerhand" }, Wirkung = { ZeitProStein = -0.35 } },
		{ Id = "Werkstattmeister", Zweig = "Handwerk", Platz = { 0.5, 6 }, Name = "Meister der Werkstatt", Kosten = 12, AbRebirth = 4, Braucht = { "Hexenmeister", "Ofenbauer3", "GeuebteHaende5" }, Wirkung = { VeredelGold = 1.0, ZeitProStein = -0.3 } },

		------------------------------------------------------------------
		-- Mauer & Gold: links Gold, Mitte Glückskelle, rechts Tempo und Händler
		------------------------------------------------------------------
		{ Id = "Maurer1", Zweig = "Mauer", Platz = { 0.5, 0 }, Name = "Flinker Maurer I", Kosten = 1, Wirkung = { ZeitProZiegel = -0.3 } },
		{ Id = "GoldeneKelle1", Zweig = "Mauer", Platz = { 0, 1 }, Name = "Goldene Kelle I", Kosten = 2, Braucht = { "Maurer1" }, Wirkung = { Gold = 0.2 } },
		{ Id = "Maurer2", Zweig = "Mauer", Platz = { 1, 1 }, Name = "Flinker Maurer II", Kosten = 2, Braucht = { "Maurer1" }, Wirkung = { ZeitProZiegel = -0.3 } },
		{ Id = "GoldeneKelle2", Zweig = "Mauer", Platz = { 0, 2 }, Name = "Goldene Kelle II", Kosten = 5, Braucht = { "GoldeneKelle1" }, Wirkung = { Gold = 0.3 } },
		{ Id = "Glueckskelle1", Zweig = "Mauer", Platz = { 0.5, 2 }, Name = "Glückskelle I", Kosten = 3, AbLevel = 10, Braucht = { "GoldeneKelle1" }, Wirkung = { Glueckskelle = 0.03 } },
		{ Id = "Haendler", Zweig = "Mauer", Platz = { 1, 2 }, Name = "Feilschen", Kosten = 3, Braucht = { "Maurer2" }, Wirkung = { FundWert = 0.5 } },
		{ Id = "GoldeneKelle3", Zweig = "Mauer", Platz = { 0, 3 }, Name = "Goldene Kelle III", Kosten = 6, AbLevel = 22, Braucht = { "GoldeneKelle2" }, Wirkung = { Gold = 0.4 } },
		{ Id = "Glueckskelle2", Zweig = "Mauer", Platz = { 0.5, 3 }, Name = "Glückskelle II", Kosten = 5, AbLevel = 30, Braucht = { "Glueckskelle1" }, Wirkung = { Glueckskelle = 0.04 } },
		{ Id = "Maurer3", Zweig = "Mauer", Platz = { 1, 3 }, Name = "Flinker Maurer III", Kosten = 3, AbLevel = 15, Braucht = { "Haendler" }, Wirkung = { ZeitProZiegel = -0.3 } },
		{ Id = "Kaiserkelle", Zweig = "Mauer", Platz = { 0, 4 }, Name = "Kaiserkelle", Kosten = 7, AbRebirth = 1, Braucht = { "GoldeneKelle3" }, Wirkung = { Gold = 0.6 } },
		{ Id = "Glueckskelle3", Zweig = "Mauer", Platz = { 0.5, 4 }, Name = "Glückskelle III", Kosten = 7, AbRebirth = 2, Braucht = { "Glueckskelle2" }, Wirkung = { Glueckskelle = 0.05 } },
		{ Id = "Schatzhaendler", Zweig = "Mauer", Platz = { 1, 4 }, Name = "Schatzhändler", Kosten = 4, AbLevel = 25, Braucht = { "Maurer3" }, Wirkung = { FundWert = 0.75 } },
		{ Id = "Himmelskelle", Zweig = "Mauer", Platz = { 0, 5 }, Name = "Himmelskelle", Kosten = 9, AbRebirth = 3, Braucht = { "Kaiserkelle" }, Wirkung = { Gold = 1.0 } },
		{ Id = "Goldregen", Zweig = "Mauer", Platz = { 0.5, 5 }, Name = "Goldregen", Kosten = 9, AbRebirth = 4, Braucht = { "Glueckskelle3" }, Wirkung = { Glueckskelle = 0.08 } },
		{ Id = "Drachengold", Zweig = "Mauer", Platz = { 0.5, 6 }, Name = "Drachengold", Kosten = 14, AbRebirth = 5, Braucht = { "Himmelskelle", "Goldregen" }, Wirkung = { Gold = 2.0 } },

		------------------------------------------------------------------
		-- Kräfte: aktive Fähigkeiten mit Taste 1-6 (siehe Kraefte unten)
		------------------------------------------------------------------
		{ Id = "KraftRiesen", Zweig = "Kraefte", Platz = { 0.5, 0 }, Name = "Riesenkraft", Kosten = 2, AbLevel = 5, Kraft = "Riesenkraft", Wirkung = {} },
		{ Id = "KraftSturm", Zweig = "Kraefte", Platz = { 0, 1 }, Name = "Sturmschritt", Kosten = 2, AbLevel = 9, Braucht = { "KraftRiesen" }, Kraft = "Sturmschritt", Wirkung = {} },
		{ Id = "KraftOfen", Zweig = "Kraefte", Platz = { 1, 1 }, Name = "Ofenglut", Kosten = 3, AbLevel = 12, Braucht = { "KraftRiesen" }, Kraft = "Ofenglut", Wirkung = {} },
		{ Id = "KraftMaurer", Zweig = "Kraefte", Platz = { 0.5, 2 }, Name = "Maurerrausch", Kosten = 3, AbLevel = 16, Braucht = { "KraftSturm", "KraftOfen" }, Kraft = "Maurerrausch", Wirkung = {} },
		{ Id = "Ausdauer1", Zweig = "Kraefte", Platz = { 0, 3 }, Name = "Ausdauer I", Kosten = 3, AbLevel = 20, Braucht = { "KraftMaurer" }, Wirkung = { KraftDauer = 0.25 } },
		{ Id = "Kraftquelle1", Zweig = "Kraefte", Platz = { 1, 3 }, Name = "Kraftquelle I", Kosten = 3, AbLevel = 22, Braucht = { "KraftMaurer" }, Wirkung = { KraftAbklingzeit = -0.2 } },
		{ Id = "KraftKaiser", Zweig = "Kraefte", Platz = { 0.5, 4 }, Name = "Kaisers Gunst", Kosten = 5, AbRebirth = 1, Braucht = { "Ausdauer1", "Kraftquelle1" }, Kraft = "KaisersGunst", Wirkung = {} },
		{ Id = "Ausdauer2", Zweig = "Kraefte", Platz = { 0, 5 }, Name = "Ausdauer II", Kosten = 5, AbRebirth = 2, Braucht = { "KraftKaiser" }, Wirkung = { KraftDauer = 0.35 } },
		{ Id = "KraftGlueck", Zweig = "Kraefte", Platz = { 0.5, 5 }, Name = "Glückssträhne", Kosten = 6, AbRebirth = 2, Braucht = { "KraftKaiser" }, Kraft = "Gluecksstraehne", Wirkung = {} },
		{ Id = "Kraftquelle2", Zweig = "Kraefte", Platz = { 1, 5 }, Name = "Kraftquelle II", Kosten = 6, AbRebirth = 3, Braucht = { "KraftKaiser" }, Wirkung = { KraftAbklingzeit = -0.25 } },
		{ Id = "Unermuedlich", Zweig = "Kraefte", Platz = { 0.5, 6 }, Name = "Unermüdlich", Kosten = 10, AbRebirth = 5, Braucht = { "Ausdauer2", "KraftGlueck", "Kraftquelle2" }, Wirkung = { KraftDauer = 0.5, KraftAbklingzeit = -0.25 } },

		------------------------------------------------------------------
		-- Runen: Werkzeuge verzaubern (ab dem 1. Rebirth, siehe Runen unten)
		------------------------------------------------------------------
		{ Id = "Runenkunde", Zweig = "Zauberei", Platz = { 0.5, 0 }, Name = "Runenkunde", Kosten = 3, AbRebirth = 1, Runen = { "Wucht", "Eile" }, Wirkung = {}, Text = "Im Werkzeugladen kannst du dein Werkzeug mit Runen verzaubern (Knopf \"Runen\"): Rune der Wucht und Rune der Eile." },
		{ Id = "Gluecksrunen", Zweig = "Zauberei", Platz = { 0, 1 }, Name = "Glücksrunen", Kosten = 3, AbRebirth = 1, Braucht = { "Runenkunde" }, Runen = { "Glueck" }, Wirkung = {}, Text = "Neue Rune: Rune des Glücks (mehr Funde)." },
		{ Id = "Zwillingsrunen", Zweig = "Zauberei", Platz = { 1, 1 }, Name = "Zwillingsrunen", Kosten = 4, AbRebirth = 1, Braucht = { "Runenkunde" }, Runen = { "Zwilling" }, Wirkung = {}, Text = "Neue Rune: Zwillingsrune (Steine öfter doppelt)." },
		{ Id = "Runenplatz2", Zweig = "Zauberei", Platz = { 0.5, 2 }, Name = "Zweiter Runenplatz", Kosten = 5, AbRebirth = 2, Braucht = { "Gluecksrunen", "Zwillingsrunen" }, Wirkung = { RunenPlaetze = 1 } },
		{ Id = "Edelrunen", Zweig = "Zauberei", Platz = { 0, 3 }, Name = "Edelrunen", Kosten = 5, AbRebirth = 2, Braucht = { "Runenplatz2" }, Runen = { "Edel" }, Wirkung = {}, Text = "Neue Rune: Edelrune (Steine werden öfter zur besseren Sorte)." },
		{ Id = "Goldrunen", Zweig = "Zauberei", Platz = { 1, 3 }, Name = "Goldrunen", Kosten = 6, AbRebirth = 3, Braucht = { "Runenplatz2" }, Runen = { "Goldglanz" }, Wirkung = {}, Text = "Neue Rune: Goldglanz (mehr Gold pro Ziegel)." },
		{ Id = "Runenmeister", Zweig = "Zauberei", Platz = { 0.5, 4 }, Name = "Runenmeister", Kosten = 6, AbRebirth = 3, Braucht = { "Edelrunen", "Goldrunen" }, Wirkung = { RunenMax = 2 } },
		{ Id = "Runenrabatt", Zweig = "Zauberei", Platz = { 1, 5 }, Name = "Runenhändler", Kosten = 4, AbRebirth = 3, Braucht = { "Runenmeister" }, Wirkung = { RunenPreis = -0.3 } },
		{ Id = "Runenplatz3", Zweig = "Zauberei", Platz = { 0, 5 }, Name = "Dritter Runenplatz", Kosten = 7, AbRebirth = 4, Braucht = { "Runenmeister" }, Wirkung = { RunenPlaetze = 1 } },
		{ Id = "Erzmagier", Zweig = "Zauberei", Platz = { 0.5, 6 }, Name = "Erzmagier", Kosten = 12, AbRebirth = 6, Braucht = { "Runenplatz3", "Runenrabatt" }, Wirkung = { RunenPlaetze = 1, RunenMax = 2 } },

		------------------------------------------------------------------
		-- Betrieb: Mitarbeiter (ab Rebirth 1) und Fabrik (ab Rebirth 2)
		------------------------------------------------------------------
		{ Id = "Vorarbeiter", Zweig = "Betrieb", Platz = { 0.5, 0 }, Name = "Vorarbeiter", Kosten = 4, AbRebirth = 1, Wirkung = {}, Text = "Im Arbeiterlager am Steinbruch kannst du Mitarbeiter einstellen." },
		{ Id = "Antreiber", Zweig = "Betrieb", Platz = { 0, 1 }, Name = "Antreiber", Kosten = 4, AbRebirth = 1, Braucht = { "Vorarbeiter" }, Wirkung = { HauerTempo = 0.25, TraegerTempo = 0.15 }, Text = "Steinhauer arbeiten 25 % schneller, Träger laufen 15 % schneller." },
		{ Id = "Fabrikant", Zweig = "Betrieb", Platz = { 1, 1 }, Name = "Fabrikant", Kosten = 6, AbRebirth = 2, Braucht = { "Vorarbeiter" }, Wirkung = {}, Text = "Du darfst die Fabrik neben der Mauer kaufen." },
		{ Id = "Grosslager", Zweig = "Betrieb", Platz = { 0, 2 }, Name = "Großlager", Kosten = 4, AbRebirth = 1, Braucht = { "Antreiber" }, Wirkung = { LagerGroesse = 300, FabrikLager = 500 }, Text = "+300 Platz im Steinlager, +500 Platz im Fabriklager." },
		{ Id = "Fliessbandprofi", Zweig = "Betrieb", Platz = { 1, 2 }, Name = "Fließband-Profi", Kosten = 5, AbRebirth = 2, Braucht = { "Fabrikant" }, Wirkung = { BandZeit = -0.2, MaschinenZeit = -0.2 }, Text = "Fließbänder und Maschinen in der Fabrik 20 % schneller." },
		{ Id = "Antreiber2", Zweig = "Betrieb", Platz = { 0, 3 }, Name = "Peitschenknall", Kosten = 6, AbRebirth = 3, Braucht = { "Grosslager" }, Wirkung = { HauerTempo = 0.4, TraegerTempo = 0.25 }, Text = "Steinhauer 40 % schneller, Träger 25 % schneller." },
		{ Id = "Grosslager2", Zweig = "Betrieb", Platz = { 0.5, 3 }, Name = "Riesenlager", Kosten = 5, AbRebirth = 3, Braucht = { "Grosslager", "Fliessbandprofi" }, Wirkung = { LagerGroesse = 600, FabrikLager = 1000 }, Text = "+600 Platz im Steinlager, +1000 Platz im Fabriklager." },
		{ Id = "Fliessbandmeister", Zweig = "Betrieb", Platz = { 1, 3 }, Name = "Fließbandmeister", Kosten = 7, AbRebirth = 4, Braucht = { "Fliessbandprofi" }, Wirkung = { BandZeit = -0.25, MaschinenZeit = -0.25 }, Text = "Fließbänder und Maschinen in der Fabrik noch 25 % schneller." },

		------------------------------------------------------------------
		-- Erbe: nach jedem Rebirth schneller wieder dort, wo man vorher war
		------------------------------------------------------------------
		{ Id = "Schnellstart1", Zweig = "Erbe", Platz = { 0.5, 0 }, Name = "Schnellstart I", Kosten = 2, AbRebirth = 1, Wirkung = { StartWerkzeug = 3 }, Text = "Nach jedem Rebirth hast du die Schaufel (und alles davor) schon." },
		{ Id = "Erbe1", Zweig = "Erbe", Platz = { 0, 1 }, Name = "Erbe des Baumeisters I", Kosten = 3, AbRebirth = 1, Braucht = { "Schnellstart1" }, Wirkung = { UpgradesBehalten = 0.2 } },
		{ Id = "ReicheAhnen1", Zweig = "Erbe", Platz = { 1, 1 }, Name = "Reiche Ahnen I", Kosten = 2, AbRebirth = 1, Braucht = { "Schnellstart1" }, Wirkung = { StartGold = 1500 } },
		{ Id = "Schnellstart2", Zweig = "Erbe", Platz = { 0.5, 2 }, Name = "Schnellstart II", Kosten = 4, AbRebirth = 2, Braucht = { "Erbe1", "ReicheAhnen1" }, Wirkung = { StartWerkzeug = 4 }, Text = "Nach jedem Rebirth hast du die Spitzhacke (und alles davor) schon." },
		{ Id = "Erbe2", Zweig = "Erbe", Platz = { 0, 3 }, Name = "Erbe des Baumeisters II", Kosten = 5, AbRebirth = 3, Braucht = { "Schnellstart2" }, Wirkung = { UpgradesBehalten = 0.2 } },
		{ Id = "ReicheAhnen2", Zweig = "Erbe", Platz = { 1, 3 }, Name = "Reiche Ahnen II", Kosten = 4, AbRebirth = 2, Braucht = { "Schnellstart2" }, Wirkung = { StartGold = 10000 } },
		{ Id = "Lehrmeister", Zweig = "Erbe", Platz = { 0.5, 4 }, Name = "Kaiserlicher Lehrer", Kosten = 5, AbRebirth = 3, Braucht = { "Erbe2", "ReicheAhnen2" }, Wirkung = { RebirthPunkte = 2 } },
		{ Id = "Schnellstart3", Zweig = "Erbe", Platz = { 0, 5 }, Name = "Schnellstart III", Kosten = 6, AbRebirth = 4, Braucht = { "Lehrmeister" }, Wirkung = { StartWerkzeug = 5 }, Text = "Nach jedem Rebirth hast du den Bohrer (und alles davor) schon." },
		{ Id = "Erbe3", Zweig = "Erbe", Platz = { 1, 5 }, Name = "Erbe des Baumeisters III", Kosten = 7, AbRebirth = 5, Braucht = { "Lehrmeister" }, Wirkung = { UpgradesBehalten = 0.2 } },
		{ Id = "Dynastie", Zweig = "Erbe", Platz = { 0.5, 6 }, Name = "Dynastie", Kosten = 10, AbRebirth = 6, Braucht = { "Schnellstart3", "Erbe3" }, Wirkung = { StartGold = 100000, RebirthPunkte = 3 } },
	},
}

----------------------------------------------------------------------
-- Runen: Werkzeuge verzaubern (im Werkzeugladen, Knopf "Runen")
-- Jedes Werkzeug hat Runenplätze (am Anfang 1, mehr über den Skilltree). Eine Rune kann man
-- Stufe für Stufe verbessern (bis MaxStufe, mehr mit "Runenmeister").
-- Runen wirken, solange das Werkzeug in der Hand ist. Bei einem Rebirth sind sie weg (wie die Werkzeuge).
--   Preis einer Stufe = Grundpreis * PreisFaktor ^ (schon gekaufte Stufen dieser Rune)
--   Grundpreis = max(MinPreis, Werkzeugpreis * WerkzeugAnteil) * Preis der Rune
----------------------------------------------------------------------
SkilltreeConfig.Runen = {
	Plaetze = 1,
	MaxStufe = 3,
	MinPreis = 400,
	WerkzeugAnteil = 0.5,
	PreisFaktor = 2.2,
	Liste = {
		{ Id = "Wucht", Name = "Rune der Wucht", Zeichen = "力", Preis = 1, ProStufe = { Kraft = 0.25 }, Farbe = farbe(230, 110, 60) },
		{ Id = "Eile", Name = "Rune der Eile", Zeichen = "速", Preis = 1, ProStufe = { Abklingzeit = -0.07 }, Farbe = farbe(90, 200, 230) },
		{ Id = "Glueck", Name = "Rune des Glücks", Zeichen = "福", Preis = 0.8, ProStufe = { Funde = 0.4 }, Farbe = farbe(120, 210, 90) },
		{ Id = "Zwilling", Name = "Zwillingsrune", Zeichen = "双", Preis = 1.5, ProStufe = { Doppelschlag = 0.05 }, Farbe = farbe(240, 200, 70) },
		{ Id = "Edel", Name = "Edelrune", Zeichen = "玉", Preis = 2, ProStufe = { Edelader = 0.03 }, Farbe = farbe(80, 210, 160) },
		{ Id = "Goldglanz", Name = "Goldglanz", Zeichen = "金", Preis = 3, ProStufe = { Gold = 0.15 }, Farbe = farbe(255, 210, 60) },
	},
}

----------------------------------------------------------------------
-- Kräfte: aktive Fähigkeiten. Im Skilltree (Reiter "Kräfte") freischalten, dann mit
-- Taste 1 bis 6 oder dem Knopf unten am Bildschirm auslösen.
--   Dauer       = so lange (Sekunden) wirkt die Kraft
--   Abklingzeit = so lange (Sekunden) muss man danach warten (ab dem Auslösen gezählt)
--   Wirkung     = wie bei den Fähigkeiten (wirkt nur, solange die Kraft an ist)
----------------------------------------------------------------------
SkilltreeConfig.Kraefte = {
	{ Id = "Riesenkraft", Name = "Riesenkraft", Kurz = "Kraft", Dauer = 15, Abklingzeit = 90, Wirkung = { Kraft = 2 }, Text = "15 s lang dreimal so viel Stein pro Schlag.", Farbe = farbe(220, 90, 50) },
	{ Id = "Sturmschritt", Name = "Sturmschritt", Kurz = "Sturm", Dauer = 20, Abklingzeit = 60, Wirkung = { Laufen = 14, Springen = 4 }, Text = "20 s lang viel schneller laufen und höher springen.", Farbe = farbe(80, 170, 230) },
	{ Id = "Ofenglut", Name = "Ofenglut", Kurz = "Glut", Dauer = 45, Abklingzeit = 150, Wirkung = { ZeitProStein = -0.6 }, Text = "45 s lang arbeitet die Werkstatt mehr als doppelt so schnell.", Farbe = farbe(255, 140, 40) },
	{ Id = "Maurerrausch", Name = "Maurerrausch", Kurz = "Rausch", Dauer = 30, Abklingzeit = 120, Wirkung = { ZeitProZiegel = -0.75, Gold = 0.25 }, Text = "30 s lang Ziegel blitzschnell setzen und +25 % Gold.", Farbe = farbe(200, 160, 90) },
	{ Id = "KaisersGunst", Name = "Kaisers Gunst", Kurz = "Gunst", Dauer = 30, Abklingzeit = 300, Wirkung = { Gold = 1.0 }, Text = "30 s lang doppelt so viel Gold für jeden Ziegel.", Farbe = farbe(255, 205, 50) },
	{ Id = "Gluecksstraehne", Name = "Glückssträhne", Kurz = "Glück", Dauer = 30, Abklingzeit = 240, Wirkung = { Funde = 2, Doppelschlag = 0.25, Edelader = 0.1 }, Text = "30 s lang dreimal so viele Funde, viele doppelte und edle Steine.", Farbe = farbe(110, 220, 120) },
}

return SkilltreeConfig
