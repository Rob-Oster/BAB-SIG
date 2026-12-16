ix.handbook.Register({
	id = "hsf2e_sheet",
	category = "hsf2e",
	categoryName = "HSF2e",
	sort = 20,
	title = "Reading Your Sheet!",
	icon = "models/catps_office/cat202.mdl",
	keywords = "sheet hud hp ac perception speed attributes saves fortitude reflex will",
	body = [[Your HSF2e sheet is the mechanical truth the server trusts for combat and checks related to your character.

Hit Points come from ancestry (+ heritage bonuses) and your class's HP per level, modified by Constitution. Low HP is dangerous even when you are "full" for a tiny max, since death is very possible by running low on health.

Armor Class is 10 + Dexterity (up to armor's Dex Cap) + worn armor type proficiency + the armor's item bonus. Untrained proficiency adds nothing, but simply being trained adds your level. A penalty from Dexterity lowers AC, usually. Bonuses of the same type do not stack. Perception and the three saves (Fortitude, Reflex, Will) also use the same proficiency ladder as our skills: Untrained → Trained → Expert → Master → Legendary.

Speed is listed in feet everywhere; combat movement, such as the Stride, Fly, or Climb action if you have speeds for those, use these numbers to determine the distance you can move per action. Size (medium/large) comes from heritage when set, essentially exclusively.

Always make sure to click finish on your build so the sheet is marked complete, and make sure you allocate everything! Incomplete sheets may mask stats or block level-ups depending on server settings at the time.]],
	tables = {
		{
			title = "Proficiency ranks",
			columns = {
				{id = "rank", title = "Rank", width = 0.35},
				{id = "bonus", title = "Bonus", width = 0.65, accent = true},
			},
			rows = {
				{rank = "Untrained", bonus = "0. Your level is not added, and you're not proficient! ", color = Color(120, 120, 120)},
				{rank = "Trained", bonus = "Current Level + 2; available from level 1.", color = Color(104, 146, 186)},
				{rank = "Expert", bonus = "Level + 4; available starting at level 3.", color = Color(96, 148, 132)},
				{rank = "Master", bonus = "Level + 6; available starting at level 7.", color = Color(186, 150, 88)},
				{rank = "Legendary", bonus = "Level + 8; available starting at level 15.", color = Color(146, 112, 178)},
			},
		},
	},
})
