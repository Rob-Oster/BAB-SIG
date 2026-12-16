--[=[ix.handbook.Register({
	id = "hsf2e_cents",
	category = "hsf2e",
	categoryName = "HSF2e",
	sort = 110,
	title = "CENTs: Combat Entities",
	icon = "models/catps_office/cat202.mdl",
	keywords = "cent npc enemy ally controller possess preset recognition",
	body = [[CENTs are Haven combat entities: hostiles, allies, or set dressing with full HSF2e sheets. Staff spawn them from presets or the CENT tool.

Players may recognize a CENT to learn its true name instead of the cover label (\"Armed Protektor\", \"Unknown Figure\", and so on). Recognition is stored per character.

The CENT Controller tool lets authorized staff possess a CENT: move it, fight from its point of view, and spend its combat actions. Possessing often pulls the controller into the encounter as an observer so the HUD stays coherent.

Persistent CENTs can survive map cleanups when flagged; ephemeral ones are encounter fodder.

If you are not staff, treat CENTs like any other threat or ally the scene presents; your sheet still rolls against theirs.]],
	tables = {
		{
			title = "CENT tooling",
			columns = {
				{id = "tool", title = "Tool / idea", width = 0.35},
				{id = "job", title = "Job", width = 0.65, accent = true},
			},
			rows = {
				{tool = "CENT spawner", job = "Place presets into the world", color = Color(104, 146, 186)},
				{tool = "CENT Controller", job = "Possess and fight as the CENT", color = Color(150, 46, 48)},
				{tool = "Recognition", job = "Reveal true name to a character", color = Color(96, 148, 132)},
			},
		},
	},
})
]=]