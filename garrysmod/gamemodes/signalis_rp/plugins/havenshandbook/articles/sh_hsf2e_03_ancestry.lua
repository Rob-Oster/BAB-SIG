--[=[ix.handbook.Register({
	id = "hsf2e_ancestry",
	category = "hsf2e",
	categoryName = "HSF2e",
	sort = 30,
	title = "Ancestry & Heritage",
	icon = "models/catps_office/cat202.mdl",
	keywords = "ancestry heritage replika gestalt eulr star nsbr unit helix class lock",
	body = [[Ancestry is broad: Replika or Gestalt. Heritage is the specific imprint: EULR, LSTR, STAR, MNHR, NSBR, AEON Gestalt, Imperial Gestalt, and so on.

Your Helix class (the faction class you spawn as) locks heritage automatically. An EULR character builds as EULR heritage; they do not shop for STAR heritage unless staff unlocks heritage freedom on that character.

Heritage can change speed, size, and bonus Hit Points (MNHR and similar large frames). Ancestry feats must match your ancestry tag (replika vs gestalt).

NSBR (Nachtschwalbe) is the catch-all prototype Replika designation: unique frames that are not mass production. Mechanically it is still the Replika ancestry with NSBR heritage.

Staff can grant a heritage unlock so a character may pick outside the Helix lock (rare; ask first).]],
	tables = {
		{
			title = "Examples",
			columns = {
				{id = "helix", title = "Helix class", width = 0.4},
				{id = "heritage", title = "HSF2e heritage", width = 0.6, accent = true},
			},
			rows = {
				{helix = "replika_eulr", heritage = "EULR", color = Color(104, 146, 186)},
				{helix = "replika_star", heritage = "STAR", color = Color(150, 46, 48)},
				{helix = "replika_nsbr", heritage = "NSBR", color = Color(146, 112, 178)},
				{helix = "gestalt", heritage = "AEON", color = Color(96, 148, 132)},
			},
		},
	},
})
]=]