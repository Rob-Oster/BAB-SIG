--[[
	Base for items that can be dragged onto the equipment pane.
	Example item:

	ITEM.name = "Example Vest"
	ITEM.model = "models/props_c17/suitcase_passenger_physics.mdl"
	ITEM.width = 2
	ITEM.height = 2
	ITEM.outfitCategory = "outerwear"
]]

ITEM.name = "Equipment Base"
ITEM.description = "Can be equipped on the character equipment pane."
ITEM.category = "Equipment"
ITEM.noBusiness = true

-- Override on children using a slot key from libs/sh_equipment_slots.lua, e.g. "head", "top_under", "back"
-- Legacy Helix outfit categories still map via accepts: "hat" -> head, "body" -> top_over, "back" -> back, "nvg" -> eyes
ITEM.outfitCategory = ""

function ITEM:GetMaterial()
	return self.material
end

if (SERVER) then
	function ITEM:OnInstanced(invID, x, y)
		self:SetData("equippedOnPane", false)
	end
end

function ITEM:GetDescription()
	local lines = {self.description or ""}

	if (self.outfitCategory and self.outfitCategory != "") then
		lines[#lines + 1] = "Equip on the Character equipment pane."
	end

	if (istable(self.blockedSlots) and #self.blockedSlots > 0) then
		lines[#lines + 1] = "Blocks additional slots while worn."
	end

	return table.concat(lines, "\n")
end
