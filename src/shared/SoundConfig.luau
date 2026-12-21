-- SoundConfig: Alle Geräusche und die Musik an EINER Stelle.
--
-- So tauschst du einen Sound aus:
--   1. Im Creator Store (create.roblox.com/store/audio) einen Sound suchen und anhören.
--   2. Die Zahl aus der Adresse kopieren, z. B. .../store/asset/9118581497/Rock-Chiseling...
--   3. Hier bei "Id" eintragen: "rbxassetid://9118581497"
-- Alles, was im Creator Store öffentlich liegt, darf in jedem Spiel benutzt werden.
--
-- Felder:
--   Id          die Sound-Adresse (eine Liste = jedes Mal zufällig einer davon, klingt lebendiger)
--   Ersatz      wird genommen, wenn die Id nicht lädt (eingebaute Roblox-Klänge, gibt es immer)
--   Lautstaerke 0 bis 1 (darf auch etwas drüber, max 3)
--   Tonhoehe    1 = normal, 2 = eine Oktave höher, 0.5 = eine Oktave tiefer
--   Streuung    so viel darf die Tonhöhe zufällig schwanken (0.1 = ±10 %), damit es nicht roboterhaft klingt
--   Wiederholen nur bei Dauer-Geräuschen (Bohrer, Schleifrad): alle so viele Sekunden noch einmal
--
-- Beim Start in Studio steht im Ausgabefenster eine Zeile "[Sounds] ...", welche Sounds
-- geladen haben und welche nicht. Kaputte Ids einfach austauschen.
--
-- Herkunft der Ids (am 13.12.2026 im Creator Store nachgeschaut):
--   9118xxxxxx / 9116xxxxxx  = "ProSoundEffects" (lizenzierte Roblox-Bibliothek)
--   18417xxxxx / 18418xxxxx  = "APMOfficial" (lizenzierte Musik von APM)
--   122220xx                 = von Roblox selbst hochgeladen
--   76678784642927 usw.      = "DistrokidOfficial" (lizenzierte Musik)

local STEIN_MEISSELN = {
	"rbxassetid://9118581497", -- Rock Chiseling 1
	"rbxassetid://9118580907", -- Rock Chiseling 2
	"rbxassetid://9118581866", -- Rock Chiseling 4
	"rbxassetid://9118582124", -- Rock Chiseling 7
	"rbxassetid://9118582313", -- Rock Chiseling 8
}
local STEIN_AUFPRALL = "rbxassetid://9118622414" -- Rock Impacts 7
local METALL = {
	"rbxassetid://9116651688", -- Metal Hits 7
	"rbxassetid://9116652339", -- Metal Hits 13
	"rbxassetid://9116652350", -- Metal Hits 14
}
local ZISCHEN = "rbxassetid://12222065" -- Launching rocket (Roblox): lautes Zischen
local WUSCH = "rbxassetid://12222095" -- Rocket whoosh (Roblox)
local PING = "rbxasset://sounds/electronicpingshort.wav" -- eingebaut
local KLICK = "rbxasset://sounds/button.wav" -- eingebaut
local PLATSCH = "rbxasset://sounds/impact_water.mp3" -- eingebaut (Sprung ins Wasser)

local SoundConfig = {}

-- Grundlautstärke (der Spieler kann sie mit dem Lautsprecher-Knopf rechts ändern)
SoundConfig.Start = {
	Musik = 0.5,
	Effekte = 0.8,
}

SoundConfig.Effekte = {
	------------------------------------------------------------------
	-- Graben: jedes Werkzeug klingt anders
	------------------------------------------------------------------
	Faust = { Id = STEIN_AUFPRALL, Lautstaerke = 0.5, Tonhoehe = 0.75, Streuung = 0.1 },
	Schraubenzieher = { Id = METALL, Lautstaerke = 0.35, Tonhoehe = 1.6, Streuung = 0.1 },
	Schaufel = { Id = STEIN_MEISSELN, Lautstaerke = 0.6, Tonhoehe = 0.6, Streuung = 0.08 },
	Spitzhacke = { Id = STEIN_MEISSELN, Lautstaerke = 0.9, Tonhoehe = 1, Streuung = 0.12 },
	-- Bohrer und Maschine: schnelles Rattern, solange man gedrückt hält
	Bohrer = { Id = STEIN_MEISSELN, Lautstaerke = 0.45, Tonhoehe = 1.8, Streuung = 0.1, Wiederholen = 0.09 },
	Maschine = { Id = STEIN_AUFPRALL, Lautstaerke = 0.7, Tonhoehe = 0.55, Streuung = 0.1, Wiederholen = 0.12 },
	DynamitWurf = { Id = WUSCH, Lautstaerke = 0.4, Tonhoehe = 1.6, Streuung = 0.1 },
	-- Der Knall selbst kommt von der Roblox-Explosion (hat schon einen eingebauten Sound)

	SteinAufgehoben = { Id = STEIN_AUFPRALL, Lautstaerke = 0.35, Tonhoehe = 1.7, Streuung = 0.15 },
	Fund = { Id = PING, Lautstaerke = 0.6, Tonhoehe = 1.5, Melodie = { 1, 1.26, 1.5, 2 } }, -- kleine Fanfare
	InventarVoll = { Id = KLICK, Lautstaerke = 0.6, Tonhoehe = 0.5 },

	------------------------------------------------------------------
	-- Werkstatt
	------------------------------------------------------------------
	Blasebalg = { Id = WUSCH, Lautstaerke = 0.35, Tonhoehe = 0.55, Streuung = 0.1 },
	OfenFertig = { Id = ZISCHEN, Lautstaerke = 0.3, Tonhoehe = 0.7 },
	PresseDruecken = { Id = METALL, Lautstaerke = 0.25, Tonhoehe = 0.5, Streuung = 0.05, Wiederholen = 0.35 },
	PresseFertig = { Id = METALL, Lautstaerke = 0.8, Tonhoehe = 0.65 },
	Eintauchen = { Id = PLATSCH, Lautstaerke = 0.7, Tonhoehe = 1.1 },
	Zischen = { Id = ZISCHEN, Lautstaerke = 0.5, Tonhoehe = 1.25 },
	Polieren = { Id = STEIN_MEISSELN, Lautstaerke = 0.25, Tonhoehe = 2.4, Streuung = 0.1, Wiederholen = 0.07 },
	Verzaubern = { Id = PING, Lautstaerke = 0.5, Tonhoehe = 1, Melodie = { 1, 1.19, 1.5, 1.78, 2 } },
	ZiegelAbholen = { Id = STEIN_AUFPRALL, Lautstaerke = 0.5, Tonhoehe = 1.3 },

	------------------------------------------------------------------
	-- Mauer und Gold
	------------------------------------------------------------------
	ZiegelSetzen = { Id = STEIN_AUFPRALL, Lautstaerke = 0.8, Tonhoehe = 1, Streuung = 0.12 },
	Gold = { Id = PING, Lautstaerke = 0.35, Tonhoehe = 2.2, Streuung = 0.05, Melodie = { 1, 1.5 } }, -- "kling-kling"
	Kaufen = { Id = PING, Lautstaerke = 0.45, Tonhoehe = 1.3, Melodie = { 1.5, 1.26, 1 } },
	Abschnitt = { Id = "rbxassetid://1841827589", Lautstaerke = 0.6 }, -- "Pickaxe (sting b)" (APM)
	-- Die große Verwandlung bei Rebirth und Prestige
	VerwandlungLaden = { Id = WUSCH, Lautstaerke = 0.9, Tonhoehe = 0.32 },
	VerwandlungKnall = { Id = STEIN_AUFPRALL, Lautstaerke = 1.6, Tonhoehe = 0.34 },
	VerwandlungZischen = { Id = ZISCHEN, Lautstaerke = 0.7, Tonhoehe = 0.6 },
	Rebirth = { Id = "rbxassetid://1841827515", Lautstaerke = 0.7 }, -- "Pickaxe (sting a)" (APM)

	------------------------------------------------------------------
	-- Läden, Fahrzeuge, Knöpfe
	------------------------------------------------------------------
	LadenTuer = { Id = PING, Lautstaerke = 0.4, Tonhoehe = 1.8, Melodie = { 1, 0.84 } }, -- "ding-dong"
	Klick = { Id = KLICK, Lautstaerke = 0.35, Tonhoehe = 1, Streuung = 0.05 },
	-- Motor: Hier fehlt noch ein guter Motor-Sound (Endlosschleife). Bis dahin "brummt" ein
	-- tiefes Rattern, das schneller wird, je schneller du fährst.
	Motor = { Id = STEIN_AUFPRALL, Lautstaerke = 0.18, Tonhoehe = 0.35, Streuung = 0.05, Wiederholen = 0.11 },
	Einsteigen = { Id = METALL, Lautstaerke = 0.4, Tonhoehe = 0.9 },
}

-- Musik: je nachdem, wo du bist, läuft eine andere Liste. Die Lieder wechseln sich ab und
-- werden beim Gebietswechsel weich übergeblendet.
-- Gebiete stehen in GameConfig.Zonen (Steinbruch bei X = -900, Stadt bei 0, Mauer ab 450).
SoundConfig.Musik = {
	-- Nur noch Lieder von "Happy Voxel" (fröhliche Spielmusik ohne Gesang, DistrokidOfficial, frei nutzbar),
	-- im Stil von "Tiny Pickaxe BGM" und "Mining Fun BGM", die Paul an der Grube und Fabrik gefallen.
	-- Raus (15.12.2026): "The Oak Wheel" und "Pixel Pickaxe" (andere Künstler, Lied mit Gesang in der Stadt).
	-- Früher schon raus: "Pickaxe (60)" und die kurzen "Pickaxe (30)"-Lieder.
	Steinbruch = {
		{ Id = "rbxassetid://76678784642927", Name = "Tiny Pickaxe BGM", Lautstaerke = 0.5 },
		{ Id = "rbxassetid://84770156902104", Name = "Mining Fun BGM", Lautstaerke = 0.5 },
		{ Id = "rbxassetid://127582244484162", Name = "Sunny Mine Day BGM", Lautstaerke = 0.5 },
		{ Id = "rbxassetid://87764582879259", Name = "Pixel Picnic BGM", Lautstaerke = 0.5 },
	},
	Stadt = {
		{ Id = "rbxassetid://94358108977594", Name = "Happy Day Theme", Lautstaerke = 0.4 },
		{ Id = "rbxassetid://78812250134250", Name = "Playful Pixel World BGM", Lautstaerke = 0.4 },
		{ Id = "rbxassetid://125576180665799", Name = "Soft Pop BGM", Lautstaerke = 0.4 },
		{ Id = "rbxassetid://76678784642927", Name = "Tiny Pickaxe BGM", Lautstaerke = 0.4 },
	},
	Mauer = {
		{ Id = "rbxassetid://93310229093873", Name = "Green Hill Cubes BGM", Lautstaerke = 0.5 },
		{ Id = "rbxassetid://93300608336548", Name = "Sunny Steps BGM", Lautstaerke = 0.5 },
		{ Id = "rbxassetid://117688539187648", Name = "Light Adventure BGM", Lautstaerke = 0.5 },
		{ Id = "rbxassetid://84770156902104", Name = "Mining Fun BGM", Lautstaerke = 0.5 },
	},
}
SoundConfig.UeberblendZeit = 2.5 -- Sekunden

return SoundConfig
