local function registerCropItem(uid, fields)
	local ITEM = ix.item.Register(uid, nil, false, nil, true)

	if not ITEM then
		return
	end

	for key, value in pairs(fields) do
		ITEM[key] = value
	end

	return ITEM
end

registerCropItem("farm_crop_apple", {
	name = "Apple",
	description = "Fresh produce from a Haven farm plot.",
	model = "models/maniasfood/apple/apple.mdl",
	category = "Farming",
	width = 1,
	height = 1,
})

registerCropItem("farm_crop_banana", {
	name = "Banana",
	description = "Fresh produce from a Haven farm plot.",
	model = "models/props/cs_italy/orange.mdl",
	category = "Farming",
	width = 1,
	height = 1,
})

registerCropItem("farm_crop_cabbage", {
	name = "Cabbage",
	description = "Fresh produce from a Haven farm plot.",
	model = "models/hlvr/food/cabbage01a.mdl",
	category = "Farming",
	width = 1,
	height = 1,
})

local POISON = registerCropItem("farm_poison_potato", {
	name = "Poison Potato",
	description = "A potato with an unhealthy green tint. Eating it would be a bad idea.",
	model = "models/potato/potato.mdl",
	category = "Food and Drink",
	width = 1,
	height = 1,
	addHunger = -30,
	addThirst = 20,
	addHealth = -7,
	addStamina = 0,
	eatMessage = "That didn't feel good...",
})

registerCropItem("farm_crop_garlic", {
	name = "Garlic",
	description = "Fresh produce from a Haven farm plot.",
	model = "models/onion/onion.mdl",
	material = "models/debug/debugwhite",
	category = "Farming",
	width = 1,
	height = 1,
})

if POISON then
	function POISON:GetName()
		local revealLevel = ix.farm.POISON_POTATO_SKILL_REVEAL or 5
		local skillKey = ix.farm.SKILL_KEY or "plants"

		if CLIENT then
			local char = LocalPlayer():GetCharacter()

			if char and char.GetSkill and char:GetSkill(skillKey, 0) >= revealLevel then
				return self.name or "Poison Potato"
			end

			return "Potato"
		end

		return self.name or "Poison Potato"
	end
end
