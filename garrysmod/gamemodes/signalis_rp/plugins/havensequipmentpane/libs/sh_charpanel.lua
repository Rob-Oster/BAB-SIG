ix.charPanel = ix.charPanel or {}
ix.charPanels = ix.charPanels or {
	[0] = {}
}

function ix.charPanel.CreatePanel(id)
	local panel = setmetatable({id = id, slots = {}, vars = {}, receivers = {}}, ix.meta.charPanel)
	ix.charPanels[id] = panel

	return panel
end

function ix.charPanel.ResolveSlotItem(entry)
	if (entry == nil) then
		return
	end

	local itemID

	if (isnumber(entry)) then
		itemID = entry
	elseif (istable(entry) and entry.id) then
		itemID = entry.id
	else
		return
	end

	-- Always resolve through the live instance table. Never call ix.item.New here:
	-- re-instantiating by ID replaces item.data with {} and wipes parasite links,
	-- recording state, and other persisted item data.
	local item = ix.item.instances[itemID]

	if (!istable(item) or item.id != itemID) then
		return
	end

	if (!isfunction(item.GetModel) and !(isstring(item.model) and item.model != "")) then
		return
	end

	return item
end

function ix.charPanel.GetItemDisplayModel(item)
	if (!item) then
		return "models/props_junk/popcan01a.mdl"
	end

	if (isfunction(item.GetModel)) then
		local model = item:GetModel()

		if (isstring(model) and model != "") then
			return model
		end
	end

	if (isstring(item.model) and item.model != "") then
		return item.model
	end

	return "models/props_junk/popcan01a.mdl"
end

function ix.charPanel.GetItemDisplaySkin(item)
	if (!item) then
		return 0
	end

	if (isfunction(item.GetSkin)) then
		return item:GetSkin()
	end

	return item.skin or 0
end
