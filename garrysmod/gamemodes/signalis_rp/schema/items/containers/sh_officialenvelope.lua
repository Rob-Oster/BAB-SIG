
ITEM.name = "Official Envelope"
ITEM.model = Model("models/eternalis/items/library/envelope.mdl")
ITEM.description = "An official envelope. Sometimes used by National officials."
ITEM.category = "Writing"
ITEM.skin = 1

ITEM.invWidth = 1
ITEM.invHeight = 1

ITEM.width = 1
ITEM.height = 1

ITEM.iconCam = {
	pos = Vector(17.35, 4.85, -199.19),
	ang = Angle(-84.84, 195.67, 0),
	fov = 8.75
}

ITEM.weight = 0.1

-- containersplus adds ground Open to isBag items, bypassing seal checks.
ITEM.isBag = false

ITEM.AcceptableItems = {
	["paper"] = true,
}

ITEM.AcceptableCategories = {
	["Photos"] = true,
}

function ITEM:GetName()
	if self:GetData("sealed", nil) == nil then
		return "Official Envelope"
	end

	return self:GetData("opened", false) and "Opened Official Envelope" or "Sealed Official Envelope"
end

function ITEM:GetDescription()
	if self:GetData("sealed", nil) == nil then
		return "An official AEON envelope."
	end

	return self:GetData("opened", false) and "An opened official AEON envelope." or "A sealed official AEON envelope."
end

-- Single bodygroup "waxseal": value 0 = unsealed, 1 = wax seal visible (GMod bodygroup values are 0-based).
function ITEM:GetBodygroups()
	return self:GetData("sealed", false) and "1" or "0"
end

local function syncWaxSealVisual(item)
	local bodygroups = item:GetBodygroups()

	if IsValid(item.entity) then
		if isstring(bodygroups) then
			item.entity:SetBodyGroups(bodygroups)
		elseif istable(bodygroups) then
			for k, v in pairs(bodygroups) do
				local idx = isnumber(k) and k or item.entity:FindBodygroupByName(tostring(k))

				if idx ~= nil and idx >= 0 then
					item.entity:SetBodygroup(idx, tonumber(v) or 0)
				end
			end
		end
	end
end

local function canAccessContents(item)
	if item:GetData("sealed", false) then
		return false
	end

	if not item:GetData("id") then
		return false
	end

	if IsValid(ix.gui["inv" .. item:GetData("id", "")]) then
		return false
	end

	return item:GetData("opened", false) or not item:GetData("sealed", false)
end

-- Single code path for envelope windows (View and Break Seal both end up here) so only
-- one panel can exist per envelope. The shared opener handles reuse and z-order.
ITEM.CreatePanel = function(item)
	if (CLIENT and ix.haven and ix.haven.bagUI and ix.haven.bagUI.OpenMenuBag) then
		ix.haven.bagUI.OpenMenuBag(item)
	end
end

ITEM.functions.View = {
	icon = "icon16/briefcase.png",
	OnClick = function(item)
		if item:GetData("sealed", false) then
			return false
		end

		-- Shared opener handles character-search popups. Legacy CreatePanel only ran
		-- when the local inventory menu was already open, so View did nothing in search.
		if (CLIENT and ix.haven and ix.haven.bagUI and ix.haven.bagUI.OpenMenuBag) then
			return ix.haven.bagUI.OpenMenuBag(item)
		end

		if IsValid(ix.gui.menuInventoryContainer) then
			item:CreatePanel()
		end

		return false
	end,
	OnRun = function(item)
		if item:GetData("sealed", false) then
			return false
		end

		local inventory = item:GetInventory()

		if (inventory and item.player and IsValid(item.entity)) then
			ix.storage.Open(item.player, inventory, {
				entity = item.entity,
				name = item:GetName(),
				bMultipleUsers = true,
				searchTime = 0,
			})
		end

		return false
	end,
	OnCanRun = function(item)
		return canAccessContents(item)
	end
}

ITEM.functions.combine = {
	OnRun = function(item, data)
		ix.item.instances[data[1]]:Transfer(item:GetData("id"), nil, nil, item.player)

		return false
	end,
	OnCanRun = function(item, data)
		if not item:GetData("sealed", false) then
			return false
		end

		local index = item:GetData("id", "")

		if (index) then
			local inventory = ix.item.inventories[index]

			if (inventory) then
				return true
			end
		end

		return false
	end
}

ITEM.functions.Open = {
	name = "Break Seal",
	icon = "icon16/email_open.png",
	OnClick = function(item)
		timer.Simple(0.05, function()
			if item:GetData("opened", false) and IsValid(ix.gui.menuInventoryContainer) then
				item:CreatePanel()
			end
		end)
	end,
	OnRun = function(item)
		item:SetData("opened", true)
		item:SetData("sealed", false)
		syncWaxSealVisual(item)
		return false
	end,
	OnCanRun = function(item)
		return not item:GetData("opened", false) and item:GetData("sealed", false)
	end
}

ITEM.functions.Seal = {
	name = "Seal",
	icon = "icon16/email.png",
	OnRun = function(item)
		item:SetData("sealed", true)
		syncWaxSealVisual(item)
		return false
	end,
	OnCanRun = function(item)
		return not item:GetData("sealed", false) and not item:GetData("opened", false)
	end
}
ITEM.canrename = true
ITEM.organizationenabled = true
