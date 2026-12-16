--[=[ix.handbook.Register({
	id = "hsf2e_leveling",
	category = "hsf2e",
	categoryName = "HSF2e",
	sort = 90,
	title = "Leveling, XP & Respec",
	icon = "models/catps_office/cat202.mdl",
	keywords = "level xp pending levelup respec rebuild chargen",
	body = [[Levels run from 1 to 20. Combat and staff awards grant XP; enough XP (or staff-granted pending levels) opens the Level Up wizard.

Level Up only spends the new choices for that level: new boosts, new skill increases, new feat slots. You cannot rip out old feats or change ancestry, heritage, background, or primary class there.

Full Respec rebuilds the sheet from scratch within the same Helix locks. Staff may force Respec after major rules patches.

Replika characters typically receive bonus pending levels after their first completed sheet so factory units are not stuck at absolute novice power.

If your sheet is incomplete, finish it before expecting combat stats or level-ups to behave.]],
	tables = {
		{
			title = "Wizard comparison",
			columns = {
				{id = "tool", title = "Tool", width = 0.28},
				{id = "use", title = "Use when", width = 0.72, accent = true},
			},
			rows = {
				{tool = "First build", use = "New character: full ancestry through feats", color = Color(104, 146, 186)},
				{tool = "Level Up", use = "You gained a level: spend only new budget", color = Color(96, 148, 132)},
				{tool = "Respec", use = "Rebuild allowed fields; staff may force it", color = Color(150, 46, 48)},
			},
		},
	},
})
]=]