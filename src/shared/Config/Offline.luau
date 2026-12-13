-- GDD 3.13: offline kereset. Kilépéskor a bevétel egy része tovább "fut", belépéskor Claim ablak.
-- Döntés (2026-11-12): most csak sima Claim; az x2 (reklám / napi ingyen) és az x10 (Robux) később.
-- Az arány és a max idő a rebirth-fával nő (Config.Rebirth.Tree).
return table.freeze({
	BaseRate = 0.30, -- a becsült bevétel ennyi része fut offline
	BaseMaxSeconds = 2 * 60 * 60, -- max 2 óra
	-- Plafonok (playteszt 2026-12-13): perkekkel + Offline passal az arány 120% lett (több, mint online!),
	-- az idő 22 óra. A pass alapból így is x2-t ad (0,30 → 0,60), csak a perkekkel együtt áll meg.
	MaxRate = 0.80,
	MaxSeconds = 16 * 60 * 60,
	MinSeconds = 60, -- ennél rövidebb távollét után nincs ablak
	HeartbeatInterval = 60, -- mp-enként mentjük az "utoljára online" időt (crash esetére)
})
