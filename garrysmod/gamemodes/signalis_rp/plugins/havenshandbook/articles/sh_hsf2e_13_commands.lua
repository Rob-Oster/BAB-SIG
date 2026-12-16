--[=[ix.handbook.Register({
	id = "hsf2e_commands",
	category = "hsf2e",
	categoryName = "HSF2e",
	sort = 130,
	title = "Tools, Commands & Staff Notes",
	icon = "models/catps_office/cat202.mdl",
	keywords = "command toolgun staff admin combat observer cent sheet respec levelup",
	body = [[Haven RPG tools live on the Tool Gun under Q → Tools → Haven's Tools (not a separate weapon category):

• CENT Spawner: click-drag to place presets and set facing; RMB opens the CENT creator
• SF2e Combat: start fights, pull combatants, or end encounters
• CENT Controller: possess a CENT and fight from its eyes

Selecting one of those options gives you gmod_tool (if needed) and switches to that mode. Admin only. Legacy CENT/Combat SWEPs redirect into these Tool Gun modes.

Useful chat ideas (exact names may vary by update):
• Combat Observer: watch an encounter without taking turns
• Leave Combat: fully exit an encounter
• CENT commands: spawn, edit, recognize, list presets (staff)
• Sheet / Level Up / Respec: character progression UIs

Staff sheet admin panels can unlock heritage, inspect builds, and force respecs. Prefer asking in staff channels before rewriting someone's sheet mid-scene.

When documenting new systems for players, register Handbook articles with ix.handbook.Register so they appear beside these HSF2e guides instead of living only in a single plugin's help tab.]],
	tables = {
		{
			title = "Where to look",
			columns = {
				{id = "place", title = "Place", width = 0.35},
				{id = "find", title = "You'll find", width = 0.65, accent = true},
			},
			rows = {
				{place = "F1 → Handbook", find = "These articles + other plugins' guides", color = Color(104, 146, 186)},
				{place = "Q → Tools → Haven's Tools", find = "CENT Spawner / Combat / Controller", color = Color(150, 46, 48)},
				{place = "Character UI", find = "Sheet, Level Up, Respec entry points", color = Color(96, 148, 132)},
			},
		},
	},
})
]=]