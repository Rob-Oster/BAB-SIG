local SEED_DEFS = {
	{uid = "farm_seed_apple", crop = "apple", skin = 0, name = "Apple Seeds"},
	{uid = "farm_seed_orange", crop = "orange", skin = 1, name = "Orange Seeds"},
	{uid = "farm_seed_tomato", crop = "tomato", skin = 2, name = "Tomato Seeds"},
	{uid = "farm_seed_watermelon", crop = "watermelon", skin = 3, name = "Watermelon Seeds"},
	{uid = "farm_seed_cucumber", crop = "cucumber", skin = 4, name = "Cucumber Seeds"},
	{uid = "farm_seed_banana", crop = "banana", skin = 5, name = "Banana Seeds"},
	{uid = "farm_seed_cabbage", crop = "cabbage", skin = 6, name = "Cabbage Seeds"},
	{uid = "farm_seed_onion", crop = "onion", skin = 7, name = "Onion Seeds"},
	{uid = "farm_seed_potato", crop = "potato", skin = 8, name = "Seed Potato"},
	{uid = "farm_seed_garlic", crop = "garlic", skin = 9, name = "Garlic Seeds"},
}

for _, def in ipairs(SEED_DEFS) do
	local ITEM = ix.item.Register(def.uid, "base_farm_seed", false, nil, true)

	if ITEM then
		ITEM.name = def.name
		ITEM.description = "Plant in a growing zone."
		ITEM.model = "models/seed packet/seed packet.mdl"
		ITEM.skin = def.skin
		ITEM.seedCrop = def.crop
		ITEM.category = "Farming"
		ITEM.width = 1
		ITEM.height = 1
	end
end
