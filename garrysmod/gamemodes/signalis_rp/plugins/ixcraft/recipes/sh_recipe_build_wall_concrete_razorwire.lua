RECIPE.name = "Wall: Concrete and Razorwire"
RECIPE.description = "Pour a concrete barrier topped with razorwire for hardened perimeter defense."
RECIPE.model = "models/s29/fence.mdl"
RECIPE.category = "Fortification"
RECIPE.isBuild = true
RECIPE.requirements = {
	["bag_of_concrete"] = 1,
	["concrete_block"] = 5,
	["reel_of_razorwire"] = 1,
}
RECIPE.tools = {
	"masonry_toolkit",
	"multi_purpose_toolkit",
}
RECIPE.results = {}
RECIPE.craftingTime = 15
RECIPE.craftingActionText = "Constructing Wall: Concrete and Razorwire..."
RECIPE.build = {
	model = "models/s29/fence.mdl",
	class = "ix_buildable",
	deconstructTools = {
		"sledgehammer",
		"multi_purpose_toolkit",
	},
	-- Concrete is spent; reclaim the razorwire reel.
	deconstructReturns = {
		["reel_of_razorwire"] = 1,
	},
}
