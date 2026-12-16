--[=[ix.handbook.Register({
	id = "hsf2e_multiclass",
	category = "hsf2e",
	categoryName = "HSF2e",
	sort = 80,
	title = "Multiclass & Dedications",
	icon = "models/catps_office/cat202.mdl",
	keywords = "multiclass dedication archetype soldier operative envoy civilian resonant free archetype",
	body = [[HSF2e does not let you change primary class on level-up. Multiclassing means taking Dedication archetype feats.

Open the Archetype filter in Respec or Level Up. Dedications such as Soldier Dedication, Operative Dedication, Envoy Dedication, Civilian Dedication, and Resonant Dedication become available from level 2. Each one spends a class feat slot (unless the server enables Free Archetypes).

You cannot take a dedication for the class you already are. After you take a dedication, take two feats from that archetype before starting another dedication.

Heritage class bans block primary class only. An EULR who cannot be Soldier may still take Soldier Dedication and walk the Soldier archetype track.

Thematic dedications (Medic, Mechanic, Protektor) work the same way and unlock their own follow-up feats.

Resonant Dedication still requires a bioresonance tier.]],
	tables = {
		{
			title = "Multiclass checklist",
			columns = {
				{id = "step", title = "Step", width = 0.2},
				{id = "do", title = "Do this", width = 0.8, accent = true},
			},
			rows = {
				{step = "1", ["do"] = "Reach level 2+ with a free class feat slot", color = Color(104, 146, 186)},
				{step = "2", ["do"] = "Pick a Dedication under Archetype feats", color = Color(146, 112, 178)},
				{step = "3", ["do"] = "Take two follow-up feats from that tag", color = Color(96, 148, 132)},
				{step = "4", ["do"] = "Optional: start another dedication", color = Color(186, 150, 88)},
			},
		},
	},
})
]=]