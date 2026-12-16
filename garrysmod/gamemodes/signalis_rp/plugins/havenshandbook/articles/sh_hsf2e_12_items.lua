--[=[ix.handbook.Register({
	id = "hsf2e_items",
	category = "hsf2e",
	categoryName = "HSF2e",
	sort = 120,
	title = "Items, Grades & Traits",
	icon = "models/catps_office/cat202.mdl",
	keywords = "item grade quality trait commercial masterwork legendary armor weapon bulk",
	body = [[Weapons and armor can carry HSF2e-style grades and traits. Internally the system may still use Starfinder grade ids; what you see in UI prefers Haven quality names: Commercial, Decent, High Quality, Exceptional, Masterwork, Legendary, Artifact (plus damaged states).

Traits describe how an item behaves: Agile, Hefty, Analog, Tracking, Injection, and many others. Itemforge and Haven item libraries attach these to gear.

Bulk and worn armor affect how much you can carry and your Dex Cap for AC. Always read the item description and trait list before assuming a gun works like a baton.

Improving gear is a crafting / staff economy question; the sheet only cares what bonuses the item grants once it is in your hands.]],
	tables = {
		{
			title = "Quality names (display)",
			columns = {
				{id = "name", title = "Haven name", width = 0.45},
				{id = "feel", title = "Feel", width = 0.55, accent = true},
			},
			rows = {
				{name = "Commercial", feel = "Issue kit", color = Color(120, 120, 120)},
				{name = "High Quality", feel = "Trusted duty gear", color = Color(104, 146, 186)},
				{name = "Masterwork", feel = "Specialist or officer kit", color = Color(186, 150, 88)},
				{name = "Legendary / Artifact", feel = "Story pieces", color = Color(146, 112, 178)},
			},
		},
	},
})
]=]