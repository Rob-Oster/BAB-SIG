-- Bridge: import legacy Craft Cooking handbook articles when that plugin is present.

ix.handbook = ix.handbook or {}

function ix.handbook.BridgeCraftCooking()
	local CC = ix.craftcooking

	if (!CC) then
		return
	end

	local articles = CC.GetHandbookArticles and CC.GetHandbookArticles() or CC.HANDBOOK_ARTICLES

	if (!istable(articles)) then
		return
	end

	ix.handbook.RegisterCategory("cooking", "Cooking", 80)

	for _, art in ipairs(articles) do
		if (istable(art) and isstring(art.id)) then
			ix.handbook.Register({
				id = art.id,
				category = "cooking",
				categoryName = "Cooking",
				categorySort = 80,
				sort = tonumber(art.sort) or 200,
				title = art.title,
				icon = art.icon,
				keywords = (art.keywords or "") .. " cooking brew taste meal",
				body = art.body,
				tables = art.tables,
				source = "ixcraftcooking",
			})
		end
	end
end
