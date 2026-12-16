--[=[ix.handbook.Register({
	id = "hsf2e_attributes",
	category = "hsf2e",
	categoryName = "HSF2e",
	sort = 50,
	title = "Attributes & Boosts",
	icon = "models/catps_office/cat202.mdl",
	keywords = "attribute boost strength dexterity constitution intelligence wisdom charisma str dex con int wis cha",
	body = [[HSF2e uses six attributes: Strength, Dexterity, Constitution, Intelligence, Wisdom, and Charisma. Scores are stored as modifiers (the number you add to checks).

At level 1 you receive four free boosts to distribute, on top of automatic boosts and flaws from ancestry, background, and class. Every five levels (5, 10, 15, 20) you receive another set of four boosts.

There is a soft cap that rises with level so early characters cannot dump everything into one god stat. The Respec and Level Up wizards show remaining boosts and refuse over-cap builds.

Ancestry often grants a Constitution boost and a free boost with a Charisma flaw for Replikas; check your ancestry card during build.]],
	tables = {
		{
			title = "When boosts arrive",
			columns = {
				{id = "lvl", title = "Level", width = 0.3},
				{id = "gain", title = "Boosts gained", width = 0.7, accent = true},
			},
			rows = {
				{lvl = "1", gain = "4 free (+ automatic ancestry/background/class)", color = Color(104, 146, 186)},
				{lvl = "5 / 10 / 15 / 20", gain = "+4 free each breakpoint", color = Color(96, 148, 132)},
			},
		},
	},
})
]=]