local PLUGIN = PLUGIN
PLUGIN.name = "NPC Drops"
PLUGIN.description = "NPCs drop items."
PLUGIN.author = ""

if SERVER then
	PLUGIN.npcDrops = {
		["npc_vj_cofr_simonbook"] = {
			["water"] = 5,
			["nothing"] = 1,
		},
		["drg_nc_malez"] = {
			["scrap_metal"] = 5,
			["nothing"] = 15,
		},
		["drg_nc_femalez"] = {
			["scrap_metal"] = 5,
			["nothing"] = 15,
		},
	}

	-- Weighted random based on rarity of items
	local function GetWeightedRandomKey(items)
		local sum = 0

		for item, rarity in pairs(items) do
			sum = sum + (rarity or 1)
		end

		local select = math.random() * sum

		for item, rarity in pairs(items) do
			select = select - (rarity or 1)
			if select < 0 then
				return item
			end
		end
	end

	-- gets an item from the drop table
	function PLUGIN:GetDrop(npc)
		return GetWeightedRandomKey(PLUGIN.npcDrops[npc])
	end

	-- Called when any NPC dies
	function PLUGIN:OnNPCKilled(npc, attacker, inflictor)
		local className = npc:GetClass()

		-- If the NPC has a drop table
		if PLUGIN.npcDrops[className] then
			local drop = self:GetDrop(className)
			if not drop then
				return false
			end
			if drop == "nothing" then
				return
			end
			ix.item.Spawn(drop, npc:GetPos() + Vector(0, 0, 20)) -- Spawns the item
		end
	end
end
