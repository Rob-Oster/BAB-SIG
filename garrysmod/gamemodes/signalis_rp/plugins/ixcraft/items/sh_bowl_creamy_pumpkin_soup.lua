ITEM.name = "Bowl of Creamy Pumpkin Soup"
ITEM.description = "A bowl of creamy pumpkin soup. Eat it or empty the bowl."
ITEM.model = "models/pumpkin_soup/pumpkin_soup.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.category = "Food and Drink"

local function applyNeeds(client)
	if not IsValid(client) then
		return
	end

	if not ix.config.Get("hungerThirstSystemEnabled", true) then
		return
	end

	if client.AddHunger then
		client:AddHunger(-35)
	end

	if client.AddThirst then
		client:AddThirst(-30)
	end
end

local function giveBowlAndChopstick(item)
	local client = item.player
	if not IsValid(client) or not client:GetCharacter() then
		return true
	end

	local inv = client:GetCharacter():GetInventory()
	if inv then
		inv:Add("bowl", 1)
		inv:Add("chopsticks", 1)
	end

	return true
end

ITEM.functions.Eat = {
	icon = "icon16/cake.png",
	tip = "eatTip",
	OnRun = function(item)
		local client = item.player
		if IsValid(client) then
			client:EmitSound("uh/eat/slurp.wav")
			applyNeeds(client)
			client:Notify("You eat the pumpkin soup.")
		end
		return giveBowlAndChopstick(item)
	end,
	OnCanRun = function(item)
		return not IsValid(item.entity)
	end,
}

ITEM.functions.ThrowOut = {
	icon = "icon16/delete.png",
	tip = "throwOutTip",
	OnRun = function(item)
		local client = item.player
		if IsValid(client) then
			client:EmitSound("uh/pickup/medkit.wav")
			client:Notify("You empty the bowl.")
		end
		return giveBowlAndChopstick(item)
	end,
	OnCanRun = function(item)
		return not IsValid(item.entity)
	end,
}