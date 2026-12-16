RECIPE.name = "Craft Deck of Cards"
RECIPE.description = "Cut, square, and stack four sheets of paper into a playable deck."
RECIPE.model = "models/eternalis/items/solitaire/solitaire_card_pack.mdl"
RECIPE.category = "General"
RECIPE.requirements = {
	["paper"] = 4,
}
RECIPE.results = {
	["cards"] = 1,
}
RECIPE.craftingTime = 30
RECIPE.craftingActionText = "Assembling deck of cards…"
RECIPE.craftingSoundStart = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
	"physics/cardboard/cardboard_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
	"physics/cardboard/cardboard_box_impact_hard7.wav",
	"physics/cardboard/cardboard_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoopInterval = 1.25
RECIPE.craftingSoundFinish = {
	"physics/cardboard/cardboard_box_break1.wav",
}
