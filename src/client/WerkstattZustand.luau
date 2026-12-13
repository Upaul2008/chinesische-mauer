-- WerkstattZustand: Was gerade im Werkstatt-Fenster passiert.
-- Verarbeitung.client.luau schreibt hier hinein, WerkstattEffekte.client.luau liest es,
-- damit die Animationen zu den Minispielen passen (z. B. der Blasebalg bei jedem Tipp).

return {
	Station = nil, -- welche Station gerade offen ist (nil = Fenster zu)
	Hitze = 0, -- 0 bis 1: wie heiß das Feuer im Ofen ist
	Fortschritt = 0, -- 0 bis 1: wie weit das Minispiel ist (Schmelzen oder Formen)
	Gehalten = false, -- wird gerade gepresst?
	LetzterTipp = 0, -- os.clock() beim letzten Tipp auf den Blasebalg
}
