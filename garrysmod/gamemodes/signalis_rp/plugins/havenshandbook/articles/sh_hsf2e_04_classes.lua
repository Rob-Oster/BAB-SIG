--[=[ix.handbook.Register({
	id = "hsf2e_classes",
	category = "hsf2e",
	categoryName = "HSF2e",
	sort = 40,
	title = "Classes & Subclasses",
	icon = "models/catps_office/cat202.mdl",
	keywords = "class subclass soldier civilian operative envoy resonant bioresonance forbidden heritage",
	body = [[Your HSF2e class is your trained role, separate from Helix unit type.

Soldier: combat backbone. High HP, armor, Primary Target style features.
Civilian: station specialists. More skills, extra skill feats, light combat.
Operative: stealth, infiltration, precision.
Envoy: command, diplomacy, briefing presence.
Resonant: bioresonance casters. Requires a bioresonance tier on the character.

Each class picks a subclass (Fighting Style, Shift Specialty, Song path, and so on) at build time. Subclass colors which class feats make sense later.

Not every heritage may take every class. Unit doctrine blocks some primary roles (for example many labor frames cannot be Soldier). Those bans apply to your primary class only; multiclass dedications can still dip into a blocked role (see the Multiclass article).

FKLR heritage is locked out of Soldier, Operative, Envoy, and Civilian; Resonant is their primary lane.]],
	tables = {
		{
			title = "Class snapshot",
			columns = {
				{id = "cls", title = "Class", width = 0.22},
				{id = "hp", title = "HP/lvl", width = 0.18},
				{id = "key", title = "Key attr", width = 0.2},
				{id = "note", title = "Notes", width = 0.4, accent = true},
			},
			rows = {
				{cls = "Soldier", hp = "10", key = "STR", note = "Martial focus", color = Color(150, 46, 48)},
				{cls = "Civilian", hp = "6", key = "INT", note = "Extra skill feats", color = Color(104, 146, 186)},
				{cls = "Operative", hp = "8", key = "DEX", note = "Stealth / thievery", color = Color(96, 148, 132)},
				{cls = "Envoy", hp = "8", key = "CHA", note = "Social command", color = Color(186, 150, 88)},
				{cls = "Resonant", hp = "8", key = "WIS", note = "Needs bioresonance", color = Color(146, 112, 178)},
			},
		},
	},
})
]=]