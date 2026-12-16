
local PLUGIN = PLUGIN

netstream.Hook("ixWritingEdit", function(client, itemID, pages)
	if (!PLUGIN:PlayerHasWritingTool(client)) then
		client:Notify("You need a pen or pencil in your inventory to save writing.")

		return
	end

	if (!istable(pages)) then
		return
	end

	-- Normalize to a fresh numeric-keyed copy before anything mutates netstream memory.
	local normalized = {}

	for k, v in pairs(pages) do
		local idx = tonumber(k)

		if (idx != nil) then
			normalized[idx] = tostring(v):sub(1, PLUGIN.maxLength)
		end
	end

	pages = normalized

	local character = client:GetCharacter()
	local item = ix.item.instances[itemID]

	if (!character or !item or item.base != "base_writing") then
		return
	end

	if (!PLUGIN:PlayerCanAccessWritingItem(client, item)) then
		client:Notify("You cannot reach that writing item.")

		return
	end

	local existing = item:GetData("pages", nil)
	local incomingHas = ix.writing and ix.writing.PagesTableHasContent(pages)
	local existingHas = ix.writing and ix.writing.PagesTableHasContent(existing)

	-- Blank editor save must not erase existing writing.
	if (!incomingHas and existingHas) then
		client:Notify("Save ignored — that would erase existing writing.")

		return
	end

	if (!incomingHas) then
		item._ixWritingAllowEmptyPages = true
	end

	local ok = item:SetPages(pages, character)

	if (ok == false) then
		client:Notify("Could not save that writing.")
	end
end)

netstream.Hook("ixWritingSetTitle", function(client, itemID, text)
	local character = client:GetCharacter()
	local item = ix.item.instances[itemID]

	if (!character or !item or item.base != "base_writing") then
		return
	end

	if (!PLUGIN:PlayerCanAccessWritingItem(client, item)) then
		client:Notify("You cannot reach that writing item.")

		return
	end

	if (!PLUGIN:PlayerHasWritingTool(client)) then
		client:Notify("You need a pen or pencil in your inventory to write on that.")

		return
	end

	item:SetTitle(item, string.Trim(text))
end)


-- cards
netstream.Hook("ixCardSet", function(client, itemID, dataName, text)
	local character = client:GetCharacter()
	local item = ix.item.instances[itemID]

	if (character and item and item.base == "base_id_cards") then
		local charId = item:GetData("charId", nil)
		local charName = item:GetData(dataName, nil)

        if (charId and charId == character:GetID())
        || (charName and charName == character:GetName())
		|| client:IsAdmin()
        || client:IsUserGroup("operator")
        || client:IsUserGroup("moderator")
        || client:IsUserGroup("gamemaster")
        then
            item:SetData(dataName, string.Trim(text))
			item:SetData("charId", charId)
        end
	end
end)
