-- Haven's Handbook core API.
-- Articles may be registered from schema (via stub queue), this plugin, or any later plugin.

ix.handbook = ix.handbook or {}
ix.handbook._queue = ix.handbook._queue or {}
ix.handbook.list = ix.handbook.list or {}
ix.handbook.categories = ix.handbook.categories or {}

local HB = ix.handbook

HB.DEFAULT_ICON = "models/props_lab/binderblue.mdl"

--- Normalize and store one article.
-- @realm shared
function HB._Commit(article)
	if (!istable(article) or !isstring(article.id) or article.id == "") then
		return false
	end

	local id = string.lower(string.Trim(article.id))
	local category = isstring(article.category) and string.lower(string.Trim(article.category)) or "general"

	if (category == "") then
		category = "general"
	end

	local body = isstring(article.body) and article.body or ""
	local lazyBody = article.lazyBody == true or category == "player_core"
	local sourceUrl = isstring(article.sourceUrl) and article.sourceUrl or nil
	local contentHash = isstring(article.contentHash) and article.contentHash or nil

	if (lazyBody and body != "" and !contentHash and util.SHA256) then
		contentHash = util.SHA256(body)
	end

	local entry = {
		id = id,
		category = category,
		categoryName = isstring(article.categoryName) and article.categoryName
			or (HB.categories[category] and HB.categories[category].name)
			or category,
		sort = tonumber(article.sort) or 100,
		title = isstring(article.title) and article.title or id,
		icon = isstring(article.icon) and article.icon or HB.DEFAULT_ICON,
		keywords = isstring(article.keywords) and article.keywords or "",
		-- Lazy Player Core bodies stay server-authoritative; clients get them via cache sync.
		body = (lazyBody and CLIENT) and "" or body,
		tables = istable(article.tables) and article.tables or nil,
		source = isstring(article.source) and article.source or nil,
		sourceUrl = sourceUrl,
		lazyBody = lazyBody,
		contentHash = contentHash,
	}

	-- Server keeps the full body even when lazy (for chunked delivery).
	if (SERVER and lazyBody) then
		entry.body = body
		HB._lazyBodies = HB._lazyBodies or {}
		HB._lazyBodies[id] = body
	end

	HB.list[id] = entry

	if (!HB.categories[category]) then
		HB.categories[category] = {
			id = category,
			name = entry.categoryName,
			sort = tonumber(article.categorySort) or 100,
		}
	elseif (isstring(article.categoryName) and article.categoryName != "") then
		HB.categories[category].name = article.categoryName
	end

	if (tonumber(article.categorySort)) then
		HB.categories[category].sort = tonumber(article.categorySort)
	end

	return true
end

--- Public register (also defined on schema stub; this replaces/extends it once ready).
-- @realm shared
function HB.Register(article)
	return HB._Commit(article)
end

--- @realm shared
function HB.RegisterMany(list)
	if (!istable(list)) then
		return
	end

	for _, article in ipairs(list) do
		HB.Register(article)
	end
end

--- Declare / update a category without an article.
-- @realm shared
function HB.RegisterCategory(id, name, sortOrder)
	if (!isstring(id) or id == "") then
		return
	end

	id = string.lower(string.Trim(id))
	HB.categories[id] = HB.categories[id] or {id = id}
	HB.categories[id].name = isstring(name) and name or HB.categories[id].name or id
	HB.categories[id].sort = tonumber(sortOrder) or HB.categories[id].sort or 100
end

--- Drain the early-load queue from schema stub / other files.
-- @realm shared
function HB.FlushQueue()
	local queue = HB._queue

	HB._queue = {}
	HB._ready = true

	for _, article in ipairs(queue) do
		HB._Commit(article)
	end
end

--- @realm shared
function HB.Get(id)
	if (!isstring(id)) then
		return nil
	end

	return HB.list[string.lower(id)]
end

--- Sorted article list, optionally filtered by category id.
-- @realm shared
function HB.GetArticles(categoryId)
	local out = {}

	for _, art in pairs(HB.list) do
		if (!categoryId or categoryId == "" or categoryId == "all" or art.category == categoryId) then
			out[#out + 1] = art
		end
	end

	table.sort(out, function(a, b)
		if (a.sort == b.sort) then
			return (a.title or "") < (b.title or "")
		end

		return a.sort < b.sort
	end)

	return out
end

--- Sorted category list.
-- @realm shared
function HB.GetCategories()
	local out = {}

	for _, cat in pairs(HB.categories) do
		out[#out + 1] = cat
	end

	table.sort(out, function(a, b)
		if (a.sort == b.sort) then
			return (a.name or "") < (b.name or "")
		end

		return (a.sort or 100) < (b.sort or 100)
	end)

	return out
end

--- Case-insensitive substring match across title, keywords, body, id, category.
-- @realm shared
function HB.ArticleMatches(art, query)
	if (!query or query == "") then
		return true
	end

	if (!istable(art)) then
		return false
	end

	local body = tostring(art.body or "")

	-- Prefer cached Player Core text for search when available (client).
	if (CLIENT and HB.IsLazyBody(art) and HB.GetCachedBody) then
		local cached = HB.GetCachedBody(art.id)

		if (isstring(cached) and cached != "") then
			body = cached
		end
	end

	local hay = string.lower(table.concat({
		tostring(art.title or ""),
		tostring(art.keywords or ""),
		body,
		tostring(art.id or ""),
		tostring(art.category or ""),
		tostring(art.categoryName or ""),
		tostring(art.sourceUrl or ""),
	}, " "))

	return string.find(hay, query, 1, true) != nil
end

HB.RegisterCategory("hsf2e", "HSF2e", 10)
HB.RegisterCategory("player_core", "Player Core", 20)
HB.RegisterCategory("general", "General", 50)
HB.RegisterCategory("cooking", "Cooking", 80)

--- A line that is only a bullet. Returns the item text, or nil when it is prose.
local function bulletBody(line)
	local trimmed = string.Trim(line or "")

	if (trimmed == "") then
		return nil
	end

	-- • and · are the markers used in articles. "- " / en-dash need a space so a hyphenated word stays prose.
	local body = string.match(trimmed, "^•%s*(.*)$")
		or string.match(trimmed, "^·%s*(.*)$")
		or string.match(trimmed, "^[-–—]%s+(.+)$")

	if (body == nil or body == "") then
		return nil
	end

	return body
end

--- Split a plain chunk into paragraphs and list items. Bullets stay list items.
local function pushFlow(blocks, text)
	local para = {}

	local function flushPara()
		local joined = string.Trim(table.concat(para, " "))
		para = {}

		if (joined != "") then
			blocks[#blocks + 1] = {kind = "p", text = joined}
		end
	end

	for line in string.gmatch(tostring(text or "") .. "\n", "(.-)\n") do
		local item = bulletBody(line)

		if (item != nil) then
			flushPara()
			blocks[#blocks + 1] = {kind = "li", text = item}
		elseif (string.Trim(line) == "") then
			flushPara()
		else
			para[#para + 1] = string.Trim(line)
		end
	end

	flushPara()
end

--- Parse handbook body markup ({{h1}} / {{p}} / {{box:Title}} … {{/box}}) into blocks.
-- Falls back to blank-line paragraphs for legacy plain bodies.
-- Lines that start with • become list items instead of run-on prose.
-- @realm shared
function HB.ParseBodyMarkup(body)
	body = tostring(body or "")
	body = string.gsub(body, "\r\n", "\n")

	local blocks = {}
	local hasMarkup = string.find(body, "{{", 1, true) != nil

	if (!hasMarkup) then
		for block in string.gmatch(body .. "\n\n", "(.-)\n\n") do
			block = string.Trim(block)

			if (block != "") then
				pushFlow(blocks, block)
			end
		end

		if (#blocks == 0 and string.Trim(body) != "") then
			pushFlow(blocks, body)
		end

		return blocks
	end

	local lines = string.Explode("\n", body, false)
	local i = 1
	local boxTitle = nil
	local boxBuf = {}

	local function flushBox()
		if (boxTitle == nil) then
			return
		end

		blocks[#blocks + 1] = {
			kind = "box",
			title = boxTitle,
			text = string.Trim(table.concat(boxBuf, "\n")),
		}
		boxTitle = nil
		boxBuf = {}
	end

	while (i <= #lines) do
		local line = lines[i]
		local trimmed = string.Trim(line)

		if (boxTitle != nil) then
			if (string.sub(trimmed, 1, 8) == "{{/box}}") then
				flushBox()
			else
				boxBuf[#boxBuf + 1] = line
			end
		else
			local kind, rest = string.match(trimmed, "^{{([%w_]+)}}(.*)$")
			local boxOpen = string.match(trimmed, "^{{box:(.-)}}$")

			if (boxOpen) then
				flushBox()
				boxTitle = boxOpen
				boxBuf = {}
			elseif (kind == "h1" or kind == "h2" or kind == "h3" or kind == "source" or kind == "p" or kind == "credit") then
				flushBox()

				local item = (kind == "p") and bulletBody(rest or "") or nil

				if (item != nil) then
					blocks[#blocks + 1] = {kind = "li", text = item}
				else
					blocks[#blocks + 1] = {kind = kind, text = string.Trim(rest or "")}
				end
			elseif (trimmed != "") then
				local item = bulletBody(trimmed)

				if (item != nil) then
					flushBox()
					blocks[#blocks + 1] = {kind = "li", text = item}
				else
					-- Continuation / unmarked line: append to previous paragraph when possible.
					local last = blocks[#blocks]

					if (last and (last.kind == "p" or last.kind == "credit")) then
						last.text = last.text .. " " .. trimmed
					else
						blocks[#blocks + 1] = {kind = "p", text = trimmed}
					end
				end
			end
		end

		i = i + 1
	end

	flushBox()

	return blocks
end

--- Strip inline **bold** / *italic* markers for plain display.
-- @realm shared
function HB.StripInlineMarkup(text)
	text = tostring(text or "")
	text = string.gsub(text, "%*%*(.-)%*%*", "%1")
	text = string.gsub(text, "%*(.-)%*", "%1")

	return text
end

--- True when the article body is delivered via hash/cache sync instead of shared Lua.
-- @realm shared
function HB.IsLazyBody(art)
	return istable(art) and (art.lazyBody == true or art.category == "player_core")
end

--- Build a thin index row (no body) for net sync / client list.
-- @realm shared
function HB.BuildIndexEntry(art)
	if (!istable(art)) then
		return nil
	end

	return {
		id = art.id,
		title = art.title,
		category = art.category,
		categoryName = art.categoryName,
		sort = art.sort,
		keywords = art.keywords,
		icon = art.icon,
		sourceUrl = art.sourceUrl,
		contentHash = art.contentHash,
		lazyBody = HB.IsLazyBody(art) and true or false,
	}
end

HB._ready = true
HB.FlushQueue()
