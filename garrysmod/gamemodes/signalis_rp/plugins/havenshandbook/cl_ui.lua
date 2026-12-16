if (!CLIENT) then return end

local HB = ix.handbook
local UI = ix.handbook.ui

local function resolveBodyText(art)
	if (!istable(art)) then
		return ""
	end

	if (HB.IsLazyBody and HB.IsLazyBody(art) and HB.GetCachedBody) then
		local cached = HB.GetCachedBody(art.id)

		if (isstring(cached) and cached != "") then
			return cached
		end

		-- Still loading: empty signals caller to show placeholder + wait.
		if (art.lazyBody or art.category == "player_core") then
			return nil
		end
	end

	return tostring(art.body or "")
end

local function renderArticleBody(parent, art)
	if (!IsValid(parent) or !istable(art)) then
		return
	end

	local accent = UI.Accent()

	local head = parent:Add("DLabel")
	head:Dock(TOP)
	head:SetFont("ixMediumFont")
	head:SetText(art.title or "Article")
	head:SetTextColor(accent)
	head:SetExpensiveShadow(1, color_black)
	head:SizeToContents()
	head:DockMargin(0, 0, 0, 6)
	head._findText = string.lower(tostring(art.title or ""))
	head._setFindState = function(pnl, matched, filtering)
		pnl:SetAlpha((filtering and !matched) and 70 or 255)
	end

	if (isstring(art.categoryName) and art.categoryName != "") then
		local cat = parent:Add("DLabel")
		cat:Dock(TOP)
		cat:SetFont("ixSmallFont")
		cat:SetText(art.categoryName)
		cat:SetTextColor(Color(150, 155, 170))
		cat:SizeToContents()
		cat:DockMargin(0, 0, 0, 8)
		cat._findText = string.lower(art.categoryName)
		cat._setFindState = function(pnl, matched, filtering)
			pnl:SetAlpha((filtering and !matched) and 55 or 255)
		end
	end

	local body = resolveBodyText(art)

	if (body == nil) then
		UI.AddWrappedLabel(parent, "Loading rules text…", "ixSmallFont", Color(180, 185, 195), 8, 8)

		if (HB.WhenBodyReady) then
			local artId = art.id

			HB.WhenBodyReady(artId, function()
				if (!IsValid(parent)) then return end

				local keepFind = parent._findQuery or ""
				parent:Clear()
				renderArticleBody(parent, HB.Get(artId) or art)

				if (keepFind != "") then
					UI.ApplyFindFilter(parent, keepFind)
				end

				UI.ScheduleFit(parent, 8)
			end)
		end
	else
		local blocks = HB.ParseBodyMarkup and HB.ParseBodyMarkup(body) or {{kind = "p", text = body}}
		UI.AddBodyBlocks(parent, blocks)

		-- Keep article title/category in the find target list.
		local targets = parent._findTargets or {}
		table.insert(targets, 1, head)

		for _, child in ipairs(parent:GetChildren()) do
			if (IsValid(child) and child != head and child._findText and !table.HasValue(targets, child)) then
				-- already added by AddBodyBlocks
			end
		end

		parent._findTargets = targets
	end

	if (isstring(art.sourceUrl) and art.sourceUrl != "") then
		local link = parent:Add("DButton")
		link:Dock(TOP)
		link:DockMargin(0, 12, 0, 4)
		link:SetTall(24)
		link:SetFont("ixSmallFont")
		link:SetText("Open source page")
		link:SetTextColor(Color(120, 160, 210))
		link:SetContentAlignment(4)
		link._handbookNoFit = true
		link.Paint = function() end
		-- Prevent SizeToContents / fitters from collapsing this control.
		link.SizeToContents = function(pnl)
			pnl:SetTall(24)
		end
		link.DoClick = function()
			gui.OpenURL(art.sourceUrl)
		end
		link._findText = "open source page " .. string.lower(art.sourceUrl)
		link._setFindState = function(pnl, matched, filtering)
			pnl:SetAlpha((filtering and !matched) and 40 or 255)
		end

		parent._findTargets = parent._findTargets or {}
		parent._findTargets[#parent._findTargets + 1] = link
	end

	if (istable(art.tables)) then
		for _, tbl in ipairs(art.tables) do
			UI.AddTable(parent, tbl)
		end
	end
end

--- Populate Helix help tab contents (container is already a DScrollPanel).
function HB.PopulateHelpPanel(container)
	if (!IsValid(container)) then
		return
	end

	if (HB.RequestIndex) then
		HB.RequestIndex()
	end

	local scale = UI.Scale()
	local accent = UI.Accent()
	local activeCategory = "all"
	local rows = {}
	local applyFilter
	local rebuildList
	local showList
	local showReader

	local browseWrap = container:Add("Panel")
	browseWrap:Dock(TOP)
	browseWrap:DockMargin(0, 0, 0, 0)

	local readerWrap = container:Add("DPanel")
	readerWrap:Dock(TOP)
	readerWrap:DockMargin(0, 0, 0, 8)
	readerWrap:DockPadding(10, 10, 10, 10)
	readerWrap:SetVisible(false)
	readerWrap:SetTall(0)
	readerWrap._handbookReader = true
	readerWrap.Paint = function(_, w, h)
		if (h <= 1) then return end

		surface.SetDrawColor(16, 18, 24, 240)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(accent.r, accent.g, accent.b, 200)
		surface.DrawRect(0, 0, 3, h)
		surface.SetDrawColor(60, 64, 76, 255)
		surface.DrawOutlinedRect(0, 0, w, h)
	end

	local intro = browseWrap:Add("DLabel")
	intro:Dock(TOP)
	intro:DockMargin(0, 0, 0, math.floor(8 * scale))
	intro:SetFont("ixMediumLightFont")
	intro:SetText("Haven's Handbook")
	intro:SetTextColor(accent)
	intro:SetExpensiveShadow(1, color_black)
	intro:SizeToContents()

	local catBar = browseWrap:Add("Panel")
	catBar:Dock(TOP)
	catBar:DockMargin(0, 4, 0, 6)
	catBar:SetTall(math.floor(30 * scale))

	local search
	search = select(1, UI.AddSearchBar(browseWrap, "Search handbook…", function(value)
		applyFilter(value)
	end))

	local listWrap = browseWrap:Add("Panel")
	listWrap:Dock(TOP)
	listWrap:DockMargin(0, 0, 0, 8)

	local function sizeBrowse()
		if (!IsValid(browseWrap)) then
			return
		end

		if (IsValid(listWrap)) then
			listWrap:InvalidateLayout(true)
			listWrap:SizeToChildren(false, true)
		end

		browseWrap:InvalidateLayout(true)
		browseWrap:SizeToChildren(false, true)
	end

	local function scrollTop()
		if (!IsValid(container) or !container.GetVBar) then
			return
		end

		local bar = container:GetVBar()

		if (IsValid(bar)) then
			bar:SetScroll(0)
		end
	end

	local function scrollToFirstHit(bodyHost)
		if (!IsValid(bodyHost) or !IsValid(container) or !container.GetVBar) then
			return
		end

		for _, pnl in ipairs(bodyHost._findTargets or {}) do
			if (IsValid(pnl) and pnl._findHit) then
				local bar = container:GetVBar()

				if (IsValid(bar)) then
					local _, py = pnl:LocalToScreen(0, 0)
					local _, cy = container:LocalToScreen(0, 0)
					local offset = math.max(0, (py - cy) + bar:GetScroll() - 40)
					bar:SetScroll(offset)
				end

				return
			end
		end
	end

	showList = function()
		if (!IsValid(browseWrap) or !IsValid(readerWrap)) then
			return
		end

		readerWrap:Clear()
		readerWrap:SetVisible(false)
		readerWrap:SetTall(0)
		browseWrap:SetVisible(true)
		sizeBrowse()
		scrollTop()
	end

	showReader = function(art)
		if (!istable(art) or !IsValid(browseWrap) or !IsValid(readerWrap)) then
			return
		end

		browseWrap:SetVisible(false)
		browseWrap:SetTall(0)
		readerWrap:Clear()
		readerWrap:SetVisible(true)

		local back = readerWrap:Add("DButton")
		back:Dock(TOP)
		back:DockMargin(0, 0, 0, 8)
		back:SetTall(math.floor(28 * scale))
		back:SetFont("ixSmallFont")
		back:SetText("<  Back to handbook")
		back:SetTextColor(color_white)
		back._handbookNoFit = true
		back._handbookChromeTall = math.floor(28 * scale)
		back.SizeToContents = function(pnl)
			pnl:SetTall(pnl._handbookChromeTall or math.floor(28 * scale))
		end
		back.Paint = function(pnl, w, h)
			surface.SetDrawColor(28, 32, 40, 255)
			surface.DrawRect(0, 0, w, h)

			if (pnl:IsHovered()) then
				surface.SetDrawColor(accent.r, accent.g, accent.b, 50)
				surface.DrawRect(0, 0, w, h)
			end

			surface.SetDrawColor(accent.r, accent.g, accent.b, 220)
			surface.DrawRect(0, 0, 3, h)
			surface.SetDrawColor(60, 64, 76, 255)
			surface.DrawOutlinedRect(0, 0, w, h)
		end
		back.DoClick = showList

		local findStatus
		local bodyHost

		UI.AddSearchBar(readerWrap, "Find in article…", function(value)
			if (!IsValid(bodyHost)) then
				return
			end

			bodyHost._findQuery = value or ""
			local hits = UI.ApplyFindFilter(bodyHost, value)
			local q = string.Trim(tostring(value or ""))

			if (IsValid(findStatus)) then
				if (q == "") then
					findStatus:SetText("")
					findStatus:SetTall(0)
					findStatus:DockMargin(0, 0, 0, 0)
				else
					findStatus:SetText(hits > 0 and (hits .. " match" .. (hits == 1 and "" or "es")) or "No matches")
					findStatus:SizeToContents()
					findStatus:SetTall(math.max(16, findStatus:GetTall()))
					findStatus:DockMargin(0, 0, 0, 6)
				end
			end

			UI.ScheduleFit(bodyHost, 8, function()
				if (q != "" and hits > 0) then
					scrollToFirstHit(bodyHost)
				end
			end)
		end)

		-- Mark search shell so body fitters never shrink it.
		for _, child in ipairs(readerWrap:GetChildren()) do
			if (IsValid(child) and child != back) then
				child._handbookNoFit = true
				child._handbookChromeTall = child:GetTall()
				break
			end
		end

		findStatus = readerWrap:Add("DLabel")
		findStatus:Dock(TOP)
		findStatus:SetFont("ixSmallFont")
		findStatus:SetText("")
		findStatus:SetTextColor(Color(150, 155, 170))
		findStatus:SetTall(0)
		findStatus:DockMargin(0, 0, 0, 0)
		findStatus._handbookNoFit = true

		bodyHost = readerWrap:Add("Panel")
		bodyHost:Dock(TOP)
		bodyHost._findQuery = ""

		renderArticleBody(bodyHost, art)

		UI.ScheduleFit(bodyHost, 8, scrollTop)
	end

	applyFilter = function(raw)
		local q = string.lower(tostring(raw or ""))
		q = (q:gsub("^%s+", ""):gsub("%s+$", ""))

		for _, row in ipairs(rows) do
			if (IsValid(row)) then
				local art = row._article
				local catOk = activeCategory == "all" or (art and art.category == activeCategory)
				local ok = catOk and HB.ArticleMatches(art, q)
				row:SetVisible(ok)
				row:SetTall(ok and row._baseTall or 0)
			end
		end

		sizeBrowse()
	end

	local function rebuildCategoryChips()
		if (!IsValid(catBar)) then
			return
		end

		catBar:Clear()

		local cats = {{id = "all", name = "All"}}

		for _, cat in ipairs(HB.GetCategories()) do
			cats[#cats + 1] = cat
		end

		local x = 0

		for _, cat in ipairs(cats) do
			local btn = catBar:Add("DButton")
			btn:SetText(cat.name or cat.id)
			btn:SetFont("ixSmallFont")
			btn:SizeToContents()
			btn:SetTall(math.floor(26 * scale))
			btn:SetWide(math.max(btn:GetWide() + 16, 56))
			btn:SetPos(x, 2)
			x = x + btn:GetWide() + 6

			btn:SetTextColor((activeCategory == cat.id) and color_white or Color(180, 185, 195))
			btn.Paint = function(pnl, w, h)
				surface.SetDrawColor(20, 22, 28, 230)
				surface.DrawRect(0, 0, w, h)

				if (activeCategory == cat.id) then
					surface.SetDrawColor(accent.r, accent.g, accent.b, 55)
					surface.DrawRect(0, 0, w, h)
					surface.SetDrawColor(accent.r, accent.g, accent.b, 220)
					surface.DrawRect(0, h - 2, w, 2)
				elseif (pnl:IsHovered()) then
					surface.SetDrawColor(accent.r, accent.g, accent.b, 28)
					surface.DrawRect(0, 0, w, h)
				end

				surface.SetDrawColor(60, 64, 76, 255)
				surface.DrawOutlinedRect(0, 0, w, h)
			end

			btn.DoClick = function()
				activeCategory = cat.id
				rebuildCategoryChips()
				applyFilter(IsValid(search) and search:GetValue() or "")
			end
		end

		catBar:SetTall(math.floor(30 * scale))
	end

	rebuildList = function()
		if (!IsValid(listWrap)) then
			return
		end

		listWrap:Clear()
		rows = {}

		for _, art in ipairs(HB.GetArticles()) do
			local row = listWrap:Add("DButton")
			row:Dock(TOP)
			row:DockMargin(0, 0, 0, math.floor(6 * scale))
			row:SetTall(math.floor(64 * scale))
			row:SetText("")
			row._article = art
			row._baseTall = row:GetTall()

			local icon = row:Add("SpawnIcon")
			icon:SetSize(math.floor(52 * scale), math.floor(52 * scale))
			icon:SetPos(math.floor(6 * scale), math.floor(6 * scale))
			icon:SetModel(art.icon or HB.DEFAULT_ICON)
			icon:SetTooltip(false)
			icon:SetMouseInputEnabled(false)

			local title = row:Add("DLabel")
			title:SetFont("ixMediumLightFont")
			title:SetText(art.title or art.id or "Article")
			title:SetTextColor(Color(236, 238, 245))
			title:SetExpensiveShadow(1, color_black)
			title:SetMouseInputEnabled(false)

			local hint = row:Add("DLabel")
			hint:SetFont("ixSmallFont")
			hint:SetText((art.categoryName or art.category or "") .. "  ·  Click to open")
			hint:SetTextColor(Color(150, 155, 170))
			hint:SetMouseInputEnabled(false)

			row.Paint = function(pnl, w, h)
				surface.SetDrawColor(20, 22, 28, 230)
				surface.DrawRect(0, 0, w, h)

				if (pnl:IsHovered()) then
					surface.SetDrawColor(accent.r, accent.g, accent.b, 40)
					surface.DrawRect(0, 0, w, h)
				end

				surface.SetDrawColor(accent.r, accent.g, accent.b, 200)
				surface.DrawRect(0, 0, 3, h)
				surface.SetDrawColor(60, 64, 76, 255)
				surface.DrawOutlinedRect(0, 0, w, h)
			end

			row.PerformLayout = function(pnl, w, h)
				local left = math.floor(66 * scale)
				title:SetPos(left, math.floor(10 * scale))
				title:SetWide(math.max(40, w - left - 12))
				title:SizeToContentsY()
				hint:SetPos(left, math.floor(34 * scale))
				hint:SetWide(math.max(40, w - left - 12))
			end

			row.DoClick = function()
				showReader(art)
			end

			rows[#rows + 1] = row
		end

		rebuildCategoryChips()
		applyFilter(IsValid(search) and search:GetValue() or "")
		sizeBrowse()
	end

	rebuildList()
	showList()

	hook.Add("ixHandbookIndexReady", "ixHandbookHelpPanelRefresh", function()
		if (IsValid(listWrap) and IsValid(browseWrap) and browseWrap:IsVisible()) then
			rebuildList()
		elseif (!IsValid(listWrap)) then
			hook.Remove("ixHandbookIndexReady", "ixHandbookHelpPanelRefresh")
		end
	end)

	timer.Simple(0, function()
		if (IsValid(browseWrap)) then
			sizeBrowse()
		end
	end)
end
