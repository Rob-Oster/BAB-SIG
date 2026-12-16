ix.handbook.Register({
	id = "hsf2e_intro",
	category = "hsf2e",
	categoryName = "HSF2e",
	categorySort = 10,
	sort = 10,
	title = "HSF2e: What Is This?",
	icon = "models/catps_office/cat202.mdl",
	keywords = "hsf2e haven starfinder intro overview rpg sheet signalis",
	body = [[Haven's Starfinder 2e Port (HSF2e) is the character progression system used on Babylon: Signalis. It borrows Starfinder 2e structure (ancestry, heritage, class, feats, proficiency ranks) and maps it onto a Signalis theme.

Your faction/class (EULR, STAR, Gestalt, NSBR, …) locks your ancestry and heritage. Inside HSF2e you then pick a class (Soldier, Civilian, Operative, Envoy, or Resonant), spend attribute boosts, train skills, and choose feats as you level. XP is primarily gained by lectures, GM-award, events, and GM-involved combat, but in the event that your character existed before the RPG rework, there is a manual discord system to determine the stats upon carryover.

This Handbook category is the player-facing manual. Open F1 Help → Handbook, filter to HSF2e, and reference these articles if you have any common questions while building your sheet!

Key things players use:
• Rolling for skills in chat can be done by either clicking your character sheet's relevant button or typing something like /will or /crafting and hitting tab to fill the command via autofill.
• Rebuild and Level Up, when available, appears in the top right of your character menu

Nothing here replaces roleplay. The number one goal of the system is to make combat respect your backstory and character development while also being fair, rigid, and structured. Passive roleplay is largely quite similar to how it was before this system, but combat is much faster and things like bioresonance abilities are far less wishy-washy.]],
	tables = {
		{
			title = "Core Character Concepts",
			columns = {
				{id = "part", title = "Aspect", width = 0.28},
				{id = "means", title = "Meaning", width = 0.72, accent = true},
			},
			rows = {
				{part = "Ancestry", means = "Ancestry is basically boiled down to two things: Organic or Inorganic. Gestalts, humans, animals, and certain strange phenomena like the Flesh of Cantor would be Organic. Replikas, Machine Servants, and other inorganic 'beings' generally fall under Inorganic.", color = Color(96, 148, 132)},
				{part = "Heritage", means = "For an Inorganic individual, your heritage determines how or where you were produced, and what sort of 'thing' you are. RABM, EULR, KNCR, FKLR, etc. For Organic individuals, this generally determines the defining faith of your upbringing, so National Gestalt, Imperial Human, or the extremely rare Unaligned person.", color = Color(104, 146, 186)},
				{part = "Class", means = "Your class determines the most core 'function' of your character. If your character is primarily a foreman, worker, analyst, or some other kind of non-combatant, they're probably a Civilian. If they're Bioresonant, there's a decent chance they're a Resonant, but it's also possible that they're another class entirely and merely multiclassed into Resonant using dedications upon leveling up. Dedications are how you multiclass and get features from other classes, so a Civilian who has a bioresonance tier greater than 0 could use bioresonance abilities properly by taking that dedication.", color = Color(150, 46, 48)},
				{part = "Feats", means = "Specific abilities related to: class, skill, general, ancestry, and archetype. Civilians get more Skill feats than anyone else but are squishier and worse at fighting, but feats overall are how you diversify and really specialize your build. The feats make the build.", color = Color(146, 112, 178)},
				{part = "Level", means = "Levels really only go 1-20, and it represents your character's experience, life choices, military training, bioresonance potential, character development, and general 'potency' of sorts. It's a broad number that determines quite a lot.", color = Color(186, 150, 88)},
			},
		},
	},
})
