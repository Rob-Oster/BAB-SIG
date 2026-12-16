--[=[ix.handbook.Register({
	id = "hsf2e_skills",
	category = "hsf2e",
	categoryName = "HSF2e",
	sort = 60,
	title = "Skills, Increases & Lore",
	icon = "models/catps_office/cat202.mdl",
	keywords = "skill trained expert lore occultism athletics stealth computers crafting",
	body = [[Skills use the same proficiency ranks as saves. Your class trains a handful of skills automatically. Remaining trained slots and later skill increases come from your build budget.

Skill increases arrive on odd levels starting at 3. Rank caps unlock with level (Expert, Master, Legendary) so you cannot rush Legendary at level 2.

Religion and Arcana are not separate skills here; legacy ranks fold into Occultism.

Lore specialties are narrow knowledge skills (facility lore, manufacturing lore, and so on). Backgrounds usually grant one lore; you can add more when the budget allows.

Civilian-style classes often grant extra skill feats; that does not give unlimited skill ranks, only more feat slots of the skill kind.]],
	tables = {
		{
			title = "Skill budget rhythm",
			columns = {
				{id = "when", title = "When", width = 0.35},
				{id = "what", title = "What you get", width = 0.65, accent = true},
			},
			rows = {
				{when = "Level 1", what = "Class trained skills + attribute-linked extras", color = Color(104, 146, 186)},
				{when = "Odd levels ≥ 3", what = "Skill increases toward higher ranks", color = Color(96, 148, 132)},
				{when = "Even levels", what = "Skill feats (and class feats)", color = Color(146, 112, 178)},
			},
		},
	},
})
]=]