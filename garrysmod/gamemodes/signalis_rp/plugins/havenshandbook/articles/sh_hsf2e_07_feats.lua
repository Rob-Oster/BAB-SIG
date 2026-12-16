--[=[ix.handbook.Register({
	id = "hsf2e_feats",
	category = "hsf2e",
	categoryName = "HSF2e",
	sort = 70,
	title = "Feats: Kinds & Budgets",
	icon = "models/catps_office/cat202.mdl",
	keywords = "feat class skill general ancestry archetype slot budget",
	body = [[Feats are the specific capabilities you choose. The build wizards filter by kind and refuse picks that break prerequisites or budgets.

Class feats belong to your primary class list.
Skill feats need matching skill ranks and often unlock better exploration options.
General feats are broad utility.
Ancestry feats require your ancestry (Replika or Gestalt).
Archetype feats are the multiclass / specialty track; see the Multiclass article.

You do not have to fill every slot when you level, but empty slots are gone until a full Respec (level-up cannot remove or rearrange old feats).]],
	tables = {
		{
			title = "When feat slots appear",
			columns = {
				{id = "kind", title = "Kind", width = 0.28},
				{id = "timing", title = "Typical timing", width = 0.72, accent = true},
			},
			rows = {
				{kind = "Class", timing = "Level 1, then every even level", color = Color(150, 46, 48)},
				{kind = "Skill", timing = "Every even level (+ extras for some classes)", color = Color(104, 146, 186)},
				{kind = "General", timing = "Odd levels from 3, every 4 levels", color = Color(186, 150, 88)},
				{kind = "Ancestry", timing = "Level 1, then 5 / 9 / 13 / 17", color = Color(96, 148, 132)},
				{kind = "Archetype", timing = "Spends class feat slots (unless Free Archetypes)", color = Color(146, 112, 178)},
			},
		},
	},
})
]=]