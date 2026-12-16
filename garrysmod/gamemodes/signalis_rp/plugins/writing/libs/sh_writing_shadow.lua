-- Writing page bodies must never ride inventory:Sync, ixInventoryData, or entity
-- netvars — hundreds of papers/books overflow the reliable channel on join.
-- Heavy key `pages` lives in item.ixWritingWorldShadow on the server only.
-- item.data keeps presentation index fields (writtenCount, title, owner, org*).
-- Full page bodies are sent only when a player opens View/Edit (ixViewPaper),
-- and large payloads are chunked via ixWritingViewPaperStream.
--
-- DB saves merge shadow + light keys into a temporary table for SQL only.
-- That merge is never assigned back onto live item.data (no "backup" rehydrate).

ix.writing = ix.writing or {}

ix.writing.SERVER_ONLY_ITEM_DATA_KEYS = {
	pages = true,
}

ix.writing.LIGHT_INDEX_KEY = "writtenCount"

function ix.writing.IsWritingItem(item)
	if (!istable(item)) then
		return false
	end

	if (item.base == "base_writing") then
		return true
	end

	local def = item.uniqueID and ix.item and ix.item.list and ix.item.list[item.uniqueID]

	return istable(def) and def.base == "base_writing"
end

function ix.writing.IsServerOnlyItemDataKey(key)
	return ix.writing.SERVER_ONLY_ITEM_DATA_KEYS[tostring(key or "")] == true
end

function ix.writing.PageHasContent(content)
	if (isstring(content)) then
		return content:Trim() != ""
	end

	return istable(content)
end

-- Drop blank pages and store indices as strings so GMod TableToJSON cannot
-- emit a sparse array (that produces invalid/huge JSON and can blow TEXT).
function ix.writing.PagesToJsonSafe(pages)
	local out = {}

	for idx, content in pairs(pages or {}) do
		if (!ix.writing.PageHasContent(content)) then
			continue
		end

		local numIdx = tonumber(idx)

		out[numIdx != nil and tostring(numIdx) or tostring(idx)] = content
	end

	return out
end

function ix.writing.CountWrittenPages(pages)
	if (!istable(pages)) then
		return 0
	end

	local count = 0

	for _, content in pairs(pages) do
		if (ix.writing.PageHasContent(content)) then
			count = count + 1
		end
	end

	return count
end

function ix.writing.PagesTableHasContent(pages)
	return ix.writing.CountWrittenPages(pages) > 0
end

-- Client/server: prefer real page bodies over a stale writtenCount of 0.
function ix.writing.GetWrittenCount(item)
	if (!istable(item) or !item.GetData) then
		return 0
	end

	if (SERVER) then
		local pages = (istable(item.ixWritingWorldShadow) and item.ixWritingWorldShadow.pages)
			or item:GetData("pages", nil)

		if (pages == nil and item.pages) then
			pages = item.pages
		end

		local actual = ix.writing.CountWrittenPages(pages)
		local stored = tonumber(item:GetData(ix.writing.LIGHT_INDEX_KEY, nil))

		-- Heal stale index either direction so tooltips match View.
		if (actual > 0 and (stored or 0) != actual and item.SetData) then
			item:SetData(ix.writing.LIGHT_INDEX_KEY, actual, false, true, true)
		elseif (actual <= 0 and (stored or 0) > 0 and item.SetData) then
			-- Orphan count with no page bodies (netstream-clear wipe). Trust bodies.
			item:SetData(ix.writing.LIGHT_INDEX_KEY, 0, false, true, true)
			stored = 0
		end

		if (actual > 0) then
			return actual
		end

		return math.max(0, stored or 0)
	end

	local stored = item:GetData(ix.writing.LIGHT_INDEX_KEY, nil)

	if (stored != nil) then
		return math.max(0, tonumber(stored) or 0)
	end

	-- Client fallback for lore books whose definition ships ITEM.pages (not networked).
	if (item.pages) then
		return ix.writing.CountWrittenPages(item.pages)
	end

	local owner = item:GetData("owner", 0)

	return (owner and owner != 0) and 1 or 0
end

function ix.writing.ItemHasContent(item)
	if (!istable(item)) then
		return false
	end

	if (ix.writing.GetWrittenCount(item) > 0) then
		return true
	end

	return item.GetData and item:GetData("owner", 0) != 0
end
