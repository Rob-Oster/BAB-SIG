--[=[ix.handbook.Register({
	id = "hsf2e_combat",
	category = "hsf2e",
	categoryName = "HSF2e",
	sort = 100,
	title = "Turn Combat",
	icon = "models/catps_office/cat202.mdl",
	keywords = "combat turn action strike move speed initiative observer map",
	body = [[HSF2e combat is turn-based when staff starts an encounter. Initiative orders turns. On your turn you spend actions (typically three) and a movement budget equal to your Speed in feet.

Moving spends speed; when the budget hits zero you stop. Strikes resolve against Armor Class. Automatic or area weapons may call for Reflex-style resolution depending on the weapon.

You can Leave Combat to exit an encounter entirely. Combat Observer lets staff (or invited players) watch with HUD and free movement without taking turns.

Map mode and the Haven Combat toolgun are staff utilities for starting fights, placing markers, and controlling pacing. Players mostly need: wait for your turn, spend actions, don't walk through bullets you can't afford.

Dying / wounding follows sheet HP. Low HP screen effects trigger at 25% max HP or below (vignette and heartbeat; no red flash).]],
	tables = {
		{
			title = "On your turn",
			columns = {
				{id = "thing", title = "Resource", width = 0.3},
				{id = "note", title = "Reminder", width = 0.7, accent = true},
			},
			rows = {
				{thing = "Actions", note = "Usually 3: Strike, interact, skill uses", color = Color(150, 46, 48)},
				{thing = "Speed", note = "Feet remaining this turn", color = Color(104, 146, 186)},
				{thing = "Reaction", note = "Off-turn answers when the sheet grants them", color = Color(146, 112, 178)},
			},
		},
	},
})
]=]