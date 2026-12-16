if (!CLIENT) then return end

--- Slightly larger spacing on tall displays (e.g. 1440p) so the tab does not feel cramped.
local function ixLanguagesHelpUiScale()
	return math.Clamp(ScrH() / 1080, 0.92, 1.28)
end

local function ixLanguagesHelpInputTheme()
	local t = (ix.itemforge and ix.itemforge.themes and ix.itemforge.themes.default) or {}
	return {
		bg = t.inputBg or Color(22, 24, 30, 255),
		border = t.inputBorder or Color(64, 68, 82, 255),
		focus = ix.config.Get("color"),
		radius = t.btnRadius or 8,
	}
end

--- Help tab row: `helpDisplayName` (extended) is the bold headline when set; else `helpListName` / `LANGUAGE.name`.
--- When both differ, the short “true” name (`helpListName` / `LANGUAGE.name`) sits on the muted line under it.
--- Lore uses `helpDescription` (see `libs/sh_langtables.lua`).
local function ixLanguagesHelpFallbackName(langDef, uid)
	if (istable(langDef) and isstring(langDef.name) and langDef.name:Trim() != "") then
		return langDef.name:Trim()
	end
	return tostring(uid or "")
end

--- Short / “true” name (`helpListName` overrides `LANGUAGE.name`); muted under the extended name when both differ.
local function ixLanguagesHelpPrimaryTitle(langDef, uid)
	if (istable(langDef) and isstring(langDef.helpListName) and langDef.helpListName:Trim() != "") then
		return langDef.helpListName:Trim()
	end
	return ixLanguagesHelpFallbackName(langDef, uid)
end

--- Extended / formal label for the help headline (`helpDisplayName`); blank if unused.
local function ixLanguagesHelpFormalDisplay(langDef, uid)
	if (istable(langDef) and isstring(langDef.helpDisplayName) and langDef.helpDisplayName:Trim() != "") then
		return langDef.helpDisplayName:Trim()
	end
	return ""
end

--- Help list sort key: extended name when present, else true name (matches on-screen headline).
local function ixLanguagesHelpSortName(langDef, uid)
	local p = ixLanguagesHelpPrimaryTitle(langDef, uid)
	local f = ixLanguagesHelpFormalDisplay(langDef, uid)
	return (f != "" and f or p)
end

local function ixLanguagesHelpDescriptionText(langDef, uid)
	if (istable(langDef) and isstring(langDef.helpDescription) and langDef.helpDescription:Trim() != "") then
		return langDef.helpDescription:Trim()
	end
	return ixLanguagesHelpFallbackName(langDef, uid)
end

--- Nil fluency tier: presets may set `helpFluencyLabelUnknown` / `helpStatusUnknown` (help only), or `fluencyLabelUnknown` (shared with `GetFluencyLabel`); else localized default.
local function ixLanguagesHelpNilFluencyLabel(langDef)
	if (istable(langDef)) then
		local h = langDef.helpFluencyLabelUnknown or langDef.helpStatusUnknown
		if (isstring(h) and h:Trim() != "") then
			return h:Trim()
		end
	end
	if (ix.languages.GetFluencyLabel) then
		local s = ix.languages.GetFluencyLabel(langDef, nil)
		if (isstring(s) and s:Trim() != "") then
			s = s:Trim()
			local hasCustomUnknown = istable(langDef) and isstring(langDef.fluencyLabelUnknown) and langDef.fluencyLabelUnknown:Trim() != ""
			-- `GetFluencyLabel` uses English `"Unknown"` when no per-language label; swap to locale string.
			if (!hasCustomUnknown and s == "Unknown") then
				return L("languagesUnknown")
			end
			return s
		end
	end
	return L("languagesUnknown")
end

--- Help tab: never show raw %%; rely on color key + qualitative labels.
local function ixLanguagesHelpFluencyLabelNoNumbers(langDef, eff)
	if (eff == nil) then
		return ixLanguagesHelpNilFluencyLabel(langDef)
	end
	if (eff >= 100) then
		local s = ix.languages.GetFluencyLabel and ix.languages.GetFluencyLabel(langDef, eff) or ""
		if (isstring(s) and s != "") then
			s = string.gsub(s, "%d+%%", "")
			s = string.gsub(s, "^%s+", "")
			s = string.gsub(s, "%s+$", "")
		end
		if (!isstring(s) or s == "") then
			return L("languagesLangMenuPctFluent")
		end
		return s
	end
	if (eff <= 0) then
		return L("languagesHelpSeenOnly")
	end
	local s = ix.languages.GetFluencyLabel and ix.languages.GetFluencyLabel(langDef, eff) or ""
	if (!isstring(s)) then
		return L("languagesHelpInBetween")
	end
	s = string.gsub(s, "%d+%%", "")
	s = string.gsub(s, "^%s+", "")
	s = string.gsub(s, "%s+$", "")
	if (s == "") then
		return L("languagesHelpInBetween")
	end
	return s
end

--- Comfortable vertical padding; rows use full canvas width (no max-width gutters).
local function ixLanguagesHelpInstallCanvasSizer(scroll)
	if (scroll._ixLanguagesHelpSizer) then return end
	scroll._ixLanguagesHelpSizer = true

	local oldPerformLayout = scroll.PerformLayout
	function scroll:PerformLayout(w, h)
		if (isfunction(oldPerformLayout)) then
			oldPerformLayout(self, w, h)
		end

		local canvas = self.GetCanvas and self:GetCanvas() or nil
		if (!IsValid(canvas)) then return end

		local s = ixLanguagesHelpUiScale()
		local side = math.floor(12 * s)
		canvas:DockPadding(side, math.floor(10 * s), side, math.floor(16 * s))
	end
end

--- Row of color chips: click toggles help-list tier filters (session-only); multi-select ORs tiers.
local function ixLanguagesHelpLegendChips(parent, scale, tierFilters, onTierChanged)
	scale = scale or 1
	tierFilters = tierFilters or {}
	local accent = ix.config.Get("color")
	local defs = {
		{"fluent", Color(110, 200, 130), L("languagesLangMenuPctFluent"), L("languagesHelpLegendRangeFluent")},
		{"partial", Color(100, 200, 230), L("languagesHelpInBetween"), L("languagesHelpLegendRangePartial")},
		{"recognized", Color(120, 170, 240), L("languagesHelpSeenOnly"), L("languagesHelpLegendRangeRec")},
		{"unknown", Color(220, 90, 90), L("languagesHelpLegendUnknown"), ""},
	}

	local barH = math.max(2, math.floor(3 * scale))
	local padX = math.max(4, math.floor(5 * scale))
	local padY = math.max(5, math.floor(6 * scale))
	local gapAfterBar = math.max(3, math.floor(4 * scale))
	local lineStep = math.floor(15 * scale)
	local chipH = barH + padY + gapAfterBar + lineStep * 2 + math.floor(10 * scale)
	local row = parent:Add("Panel")
	row:SetTall(chipH)

	local chips = {}
	for i = 1, #defs do
		local d = defs[i]
		local tierKey, col, line1, line2 = d[1], d[2], d[3], d[4]
		local chip = row:Add("DButton")
		chips[i] = chip
		chip:SetText("")
		chip:SetCursor("hand")
		chip._ixTierKey = tierKey
		chip.Paint = function(me, ww, hh)
			local sel = tierFilters[me._ixTierKey] == true
			draw.RoundedBox(8, 0, 0, ww, hh, Color(26, 28, 34, math.min(255, math.floor(215 * math.Clamp(scale, 0.85, 1.25)))))
			if (sel) then
				surface.SetDrawColor(accent.r, accent.g, accent.b, 255)
				surface.DrawOutlinedRect(0, 0, ww, hh, 2)
			else
				surface.SetDrawColor(0, 0, 0, 55)
				surface.DrawOutlinedRect(0, 0, ww, hh, 1)
				surface.SetDrawColor(accent.r, accent.g, accent.b, 32)
				surface.DrawOutlinedRect(0, 0, ww, hh, 1)
			end

			local bw = ww - padX * 2
			local by = padY
			if (bw > 4 and barH > 0) then
				draw.RoundedBox(2, padX, by, bw, barH, col)
			end

			local y1 = by + barH + gapAfterBar
			local y2 = y1 + lineStep
			draw.SimpleText(line1, "ixSmallFont", padX, y1, Color(248, 250, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			if (isstring(line2) and line2 != "") then
				draw.SimpleText(line2, "ixSmallFont", padX, y2, Color(200, 208, 222), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			end
		end
		function chip:DoClick()
			local k = self._ixTierKey
			if (!isstring(k) or k == "") then return end
			if (tierFilters[k]) then
				tierFilters[k] = nil
			else
				tierFilters[k] = true
			end
			if (onTierChanged) then
				onTierChanged()
			end
			for _, c in ipairs(chips) do
				if (IsValid(c)) then
					c:InvalidateLayout(true)
				end
			end
		end
	end

	function row:PerformLayout(w, h)
		local gap = math.floor(10 * scale)
		local n = #chips
		local cw = (w - gap * (n - 1)) / n
		local x = 0
		for j = 1, n do
			chips[j]:SetPos(math.floor(x), 0)
			chips[j]:SetSize(math.floor(cw), h)
			x = x + cw + gap
		end
	end

	return row
end

local function ixLanguagesHelpBanner(parent, text, font, scale)
	font = font or "ixSmallFont"
	scale = scale or 1
	local accent = ix.config.Get("color")

	local banner = parent:Add("Panel")
	banner:Dock(TOP)
	banner:DockMargin(0, 0, 0, math.floor(8 * scale))
	banner:DockPadding(math.floor(16 * scale), math.floor(14 * scale), math.floor(16 * scale), math.floor(14 * scale))
	banner.Paint = function(me, w, h)
		for i = 0, h - 1 do
			local t = i / math.max(h - 1, 1)
			surface.SetDrawColor(24 + t * 10, 26 + t * 8, 34 + t * 6, 250)
			surface.DrawRect(0, i, w, 1)
		end
		surface.SetDrawColor(accent.r, accent.g, accent.b, 255)
		surface.DrawRect(0, 0, w, 2)
		surface.SetDrawColor(accent.r, accent.g, accent.b, 70)
		surface.DrawRect(0, 0, 4, h)
		surface.SetDrawColor(255, 255, 255, 18)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		surface.SetDrawColor(0, 0, 0, 70)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
	end

	local label = banner:Add("DLabel")
	label:SetFont(font)
	label:SetText(text)
	label:SetTextColor(Color(244, 246, 252))
	label:SetExpensiveShadow(1, Color(0, 0, 0, 200))
	label:SetWrap(true)
	label:SetContentAlignment(5)

	function banner:PerformLayout(w, h)
		local l, t, r, b = self:GetDockPadding()
		local innerW = w - l - r
		if (innerW < 8) then return end
		label:SetPos(l, t)
		label:SetSize(innerW, 4096)
		label:SizeToContentsY()
		local textH = label:GetTall()
		label:SetSize(innerW, textH)
		label:SetPos(l, t)
		self:SetTall(t + b + textH)
	end

	return banner, label
end

--- Legend: title + color chips only (no redundant caption under the key).
local function ixLanguagesHelpLegendBlock(parent, scale, tierFilters, onTierChanged)
	scale = scale or 1
	local accent = ix.config.Get("color")
	local wrap = parent:Add("Panel")
	wrap:Dock(TOP)
	wrap:DockMargin(0, 0, 0, math.floor(10 * scale))
	wrap.Paint = function(me, w, h)
		for i = 0, h - 1 do
			local t = i / math.max(h - 1, 1)
			surface.SetDrawColor(22 + t * 12, 24 + t * 10, 32 + t * 8, 255)
			surface.DrawRect(0, i, w, 1)
		end
		surface.SetDrawColor(accent.r, accent.g, accent.b, 255)
		surface.DrawRect(0, 0, w, 2)
		surface.SetDrawColor(accent.r, accent.g, accent.b, 90)
		surface.DrawRect(0, 0, 5, h)
		surface.SetDrawColor(255, 255, 255, 12)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		surface.SetDrawColor(0, 0, 0, 45)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
	end

	local padX = math.floor(18 * scale)
	local padY = math.floor(16 * scale)
	local title = wrap:Add("DLabel")
	title:SetFont("ixSubTitleFont")
	title:SetText(L("languagesHelpLegendTitle"))
	title:SetTextColor(Color(252, 253, 255))
	title:SetExpensiveShadow(1, Color(0, 0, 0, 210))

	local clearDefBtn = wrap:Add("DButton")
	clearDefBtn:SetText(L("languagesHelpClearDefault"))
	clearDefBtn:SetFont("ixSmallFont")
	clearDefBtn:SetTextColor(Color(248, 250, 255))
	clearDefBtn:SetPaintBackground(false)
	clearDefBtn:SetCursor("hand")
	clearDefBtn:SizeToContents()
	clearDefBtn:SetWide(math.max(88, clearDefBtn:GetWide() + math.floor(14 * scale)))
	clearDefBtn:SetTall(math.max(22, math.floor(24 * scale)))
	clearDefBtn.Paint = function(me, bw, bh)
		local hov = me:IsHovered() or me:IsChildHovered()
		draw.RoundedBox(6, 0, 0, bw, bh, hov and Color(44, 48, 58, 255) or Color(34, 38, 48, 255))
		surface.SetDrawColor(accent.r, accent.g, accent.b, hov and 220 or 150)
		surface.DrawOutlinedRect(0, 0, bw, bh, 1)
		draw.SimpleText(
			me:GetText(),
			me:GetFont() or "ixSmallFont",
			bw * 0.5,
			bh * 0.5,
			me:GetTextColor(),
			TEXT_ALIGN_CENTER,
			TEXT_ALIGN_CENTER
		)
	end
	function clearDefBtn:DoClick()
		if (!IsValid(LocalPlayer()) or !LocalPlayer():GetCharacter()) then return end
		net.Start("ixLangHelpClearDefault")
		net.SendToServer()
	end

	local chipRow = ixLanguagesHelpLegendChips(wrap, scale, tierFilters, onTierChanged)

	function wrap:PerformLayout(w, h)
		if (w < 32) then return end
		local innerW = w - padX * 2
		local y = padY

		title:SizeToContents()
		clearDefBtn:SizeToContents()
		clearDefBtn:SetWide(math.max(88, clearDefBtn:GetWide() + math.floor(14 * scale)))
		local gapTitleBtn = math.floor(10 * scale)
		local titleRowH = math.max(title:GetTall(), clearDefBtn:GetTall())
		title:SetPos(padX, y + math.floor((titleRowH - title:GetTall()) * 0.5))
		title:SetWide(math.max(40, innerW - clearDefBtn:GetWide() - gapTitleBtn))
		clearDefBtn:SetPos(w - padX - clearDefBtn:GetWide(), y + math.floor((titleRowH - clearDefBtn:GetTall()) * 0.5))
		y = y + titleRowH + math.floor(14 * scale)

		local ch = chipRow:GetTall()
		chipRow:SetPos(padX, y)
		chipRow:SetSize(innerW, ch)
		chipRow:InvalidateLayout(true)
		y = y + ch + padY
		self:SetTall(y)
	end

	return wrap
end

--- DScrollPanel can push `DTextEntry` to the end of the child list while typing; keep order stable.
local function ixLanguagesHelpPinSearchOrder(legendWrap, searchShell, firstBelowSearch)
	if (!IsValid(searchShell)) then return end
	if (IsValid(legendWrap)) then
		searchShell:MoveToAfter(legendWrap)
	end
	if (IsValid(firstBelowSearch)) then
		searchShell:MoveToBefore(firstBelowSearch)
	end
end

function ix.languages.PopulateHelpLanguagesPanel(container)
	if (!IsValid(container)) then return end

	ix.languages._helpLangScroll = container
	ixLanguagesHelpInstallCanvasSizer(container)

	local scale = ixLanguagesHelpUiScale()
	local langPlugin = ix.languages.GetLangPlugin and ix.languages.GetLangPlugin() or nil
	local char = LocalPlayer():GetCharacter()
	local showIds = ix.option.Get("languagesShowHelpIds", false)

	local tierFilters = {}
	local searchRef = {}
	local applyFilter

	local legendWrap = ixLanguagesHelpLegendBlock(container, scale, tierFilters, function()
		if (applyFilter and IsValid(searchRef.panel)) then
			applyFilter(searchRef.panel:GetValue())
		end
	end)

	local inpTh = ixLanguagesHelpInputTheme()
	local tDef = (ix.itemforge and ix.itemforge.themes and ix.itemforge.themes.default) or {}
	--- Flat body that matches the help list (not `inputBg`, which reads as a second “foggy” plate behind the entry).
	local searchFieldBg = tDef.contentBg or Color(32, 35, 42, 255)
	local function searchShellCornerRadius()
		return math.max(4, math.floor(inpTh.radius * scale / 8 + inpTh.radius * 0.85))
	end

	local searchShell = container:Add("Panel")
	searchShell:Dock(TOP)
	searchShell:DockMargin(0, math.floor(6 * scale), 0, math.floor(8 * scale))
	local searchShellH = math.floor(38 * scale)
	searchShell:SetTall(searchShellH)
	searchShell.Paint = function(me, w, h)
		local r = searchShellCornerRadius()
		local borderCol = ix.config.Get("color")
		draw.RoundedBox(r, 0, 0, w, h, borderCol)
		draw.RoundedBox(math.max(2, r - 1), 1, 1, w - 2, h - 2, searchFieldBg)
	end

	local search = searchShell:Add("DTextEntry")
	searchRef.panel = search
	search:Dock(FILL)
	search:DockMargin(math.floor(10 * scale), math.floor(6 * scale), math.floor(10 * scale), math.floor(6 * scale))
	search:SetFont("ixMediumLightFont")
	search:SetDrawLanguageID(false)
	search:SetPaintBackground(false)
	search:SetTextColor(Color(236, 238, 245))
	search:SetCursorColor(Color(236, 238, 245))
	search:SetHighlightColor(Color(60, 110, 200, 90))
	search:SetUpdateOnType(true)
	-- Avoid default cream TextEntry skin; rounded fill matches shell inner (no square inner corners).
	function search:Paint(w, h)
		local r = math.max(2, searchShellCornerRadius() - 2)
		draw.RoundedBox(r, 0, 0, w, h, searchFieldBg)
		self:DrawTextEntryText(self:GetTextColor(), self:GetHighlightColor(), self:GetCursorColor())
	end

	local searchPh = L("languagesHelpSearch")
	function search:PaintOver(w, h)
		if (tostring(self:GetValue() or "") != "" or self:HasFocus()) then return end
		draw.SimpleText(
			searchPh,
			self:GetFont() or "ixMediumLightFont",
			2,
			h * 0.5,
			Color(120, 128, 145),
			TEXT_ALIGN_LEFT,
			TEXT_ALIGN_CENTER
		)
	end

	local filterGroups

	local function anyTierFiltersActive()
		for _ in pairs(tierFilters) do
			return true
		end
		return false
	end

	local function rowFluencyTier(row)
		local eff = char and char.GetEffectiveLanguageFluency and char:GetEffectiveLanguageFluency(row.uid) or nil
		if (eff == nil) then
			return "unknown"
		end
		if (eff >= 100) then
			return "fluent"
		end
		if (eff <= 0) then
			return "recognized"
		end
		return "partial"
	end

	local function matchesTier(row)
		if (!anyTierFiltersActive()) then
			return true
		end
		return tierFilters[rowFluencyTier(row)] == true
	end

	function applyFilter(raw)
		local s = string.lower(tostring(raw or ""))
		local ql = (s:gsub("^%s+", ""):gsub("%s+$", ""))
		local function matches(row)
			if (ql == "") then return true end
			local name = string.lower(row.name or "")
			local uid = string.lower(row.uid or "")
			local cat = string.lower(row.category or "")
			local def = row.def
			local prim = string.lower(ixLanguagesHelpPrimaryTitle(def, row.uid))
			local formal = string.lower(ixLanguagesHelpFormalDisplay(def, row.uid))
			local hdesc = string.lower(ixLanguagesHelpDescriptionText(def, row.uid))
			return name:find(ql, 1, true) ~= nil or uid:find(ql, 1, true) ~= nil or cat:find(ql, 1, true) ~= nil
				or prim:find(ql, 1, true) ~= nil or formal:find(ql, 1, true) ~= nil or hdesc:find(ql, 1, true) ~= nil
		end

		if (!filterGroups) then return end

		for _, g in ipairs(filterGroups) do
			local any = false
			for i, row in ipairs(g.rows) do
				local vis = matches(row) and matchesTier(row)
				local pnl = g.langPanels[i]
				if (IsValid(pnl)) then
					if (vis) then
						pnl:SetVisible(true)
						pnl:SetTall(pnl._ixBaseTall or 28)
						pnl:DockMargin(0, 0, 0, pnl._ixRowGap or 0)
					else
						pnl:SetVisible(false)
						pnl:SetTall(0)
						pnl:DockMargin(0, 0, 0, 0)
					end
				end
				if (vis) then
					any = true
				end
			end
			local cb = g.catBar
			if (IsValid(cb)) then
				if (any) then
					cb:SetVisible(true)
					cb:SetTall(cb._ixBaseTall or catBarH)
					cb:DockMargin(0, cb._ixDMt or 0, 0, cb._ixDMb or 0)
				else
					cb:SetVisible(false)
					cb:SetTall(0)
					cb:DockMargin(0, 0, 0, 0)
				end
			end
		end

		local canvas = container.GetCanvas and container:GetCanvas() or nil
		if (IsValid(canvas)) then
			canvas:InvalidateLayout(true)
		end

		ixLanguagesHelpPinSearchOrder(legendWrap, searchShell, searchShell._ixFirstListPanel)
	end

	function search:OnChange()
		applyFilter(self:GetValue())
	end

	local hookKnowAll = char and hook.Run("ixLanguagesKnowsEveryLanguage", char) == true
	local hookRecAll = char and hook.Run("ixLanguagesRecognizesEveryLanguage", char) == true
	local polyFlag = langPlugin and langPlugin.POLYGLOT_FLAG
	local recFlag = langPlugin and langPlugin.RECOGNIZER_FLAG
	local flagPoly = char and polyFlag and char.HasFlags and char:HasFlags(polyFlag)
	local flagRec = char and recFlag and char.HasFlags and char:HasFlags(recFlag)
	local polyglot = hookKnowAll or flagPoly
	local recAll = hookRecAll or flagRec

	local firstBelowSearch
	if (polyglot) then
		local b = ixLanguagesHelpBanner(container, hookKnowAll and L("languagesPolyglotHook") or L("languagesPolyglotFlag"), "ixMediumLightFont", scale)
		firstBelowSearch = b
	elseif (recAll) then
		local b = ixLanguagesHelpBanner(container, hookRecAll and L("languagesRecognizerHook") or L("languagesRecognizerFlag"), "ixMediumLightFont", scale)
		firstBelowSearch = b
	end

	local stored = ix.languages and ix.languages.GetAll and ix.languages:GetAll() or {}
	local isAdmin = IsValid(LocalPlayer()) and LocalPlayer():IsAdmin()
	local rows = {}
	for uid, lang in pairs(stored) do
		if (istable(lang) and isstring(uid)) then
			-- Hidden: admins see all; others need any effective tier (fluent / partial / 0% recognized — not unknown).
			-- Partial lives in the fluency map; `CanRecognizeLanguage` alone misses it.
			if (lang.isHidden and !isAdmin) then
				local eff = char and char.GetEffectiveLanguageFluency and char:GetEffectiveLanguageFluency(uid) or nil
				if (eff == nil) then
					continue
				end
			end
			rows[#rows + 1] = {
				uid = uid,
				name = lang.name or uid,
				category = lang.category or "",
				def = lang,
			}
		end
	end

	table.sort(rows, function(a, b)
		local ca = (a.category or ""):lower()
		local cb = (b.category or ""):lower()
		if (ca != cb) then
			return ca < cb
		end
		return ixLanguagesHelpSortName(a.def, a.uid):lower() < ixLanguagesHelpSortName(b.def, b.uid):lower()
	end)

	local groups = {}
	for _, row in ipairs(rows) do
		local ck = row.category or ""
		local last = groups[#groups]
		if (!last or last.ck != ck) then
			groups[#groups + 1] = {
				ck = ck,
				rows = {},
				langPanels = {},
			}
			last = groups[#groups]
		end
		last.rows[#last.rows + 1] = row
	end

	if (ix.langtables and ix.langtables.HelpCategorySortRank) then
		table.sort(groups, function(a, b)
			local pa = ix.langtables.HelpCategorySortRank(a.ck)
			local pb = ix.langtables.HelpCategorySortRank(b.ck)
			if (pa != nil and pb != nil and pa != pb) then
				return pa < pb
			end
			if (pa != nil and pb == nil) then
				return true
			end
			if (pa == nil and pb != nil) then
				return false
			end
			return (a.ck or ""):lower() < (b.ck or ""):lower()
		end)
	end

	local rowPad = math.floor(6 * scale)
	local rowGap = math.floor(5 * scale)
	local catGap = rowGap
	local catBarH = math.floor(36 * scale)

	for gi, g in ipairs(groups) do
		local accent = ix.config.Get("color")
		local catBar = container:Add("Panel")
		catBar:Dock(TOP)
		local dmT, dmB = catGap, catGap
		catBar:DockMargin(0, dmT, 0, dmB)
		catBar:SetTall(catBarH)
		catBar._ixBaseTall = catBarH
		catBar._ixDMt = dmT
		catBar._ixDMb = dmB
		catBar:DockPadding(math.floor(12 * scale), 0, math.floor(12 * scale), 0)
		catBar.Paint = function(me, w, h)
			-- Opaque-ish category rail (user asked for category opacity, not language row opacity).
			surface.SetDrawColor(36, 38, 48, 252)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(accent.r, accent.g, accent.b, 100)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(accent.r, accent.g, accent.b, 255)
			surface.DrawRect(0, 0, 4, h)
			surface.SetDrawColor(0, 0, 0, 72)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
			surface.SetDrawColor(255, 255, 255, 26)
			surface.DrawRect(0, h - 1, w, 1)
		end

		local catLabel = catBar:Add("DLabel")
		catLabel:SetFont("ixMediumFont")
		catLabel:SetText(g.ck != "" and g.ck or L("languagesUncategorized"))
		catLabel:Dock(FILL)
		catLabel:SetContentAlignment(4)
		catLabel:SetTextColor(Color(248, 250, 255))
		catLabel:SetExpensiveShadow(1, Color(0, 0, 0, 200))

		g.catBar = catBar

		for _, row in ipairs(g.rows) do
			local eff = char and char.GetEffectiveLanguageFluency and char:GetEffectiveLanguageFluency(row.uid) or nil

			local background
			local accentLine
			if (eff == nil) then
				background = Color(48, 28, 32, 140)
				accentLine = Color(220, 90, 90, 180)
			elseif (eff >= 100) then
				background = Color(28, 42, 32, 140)
				accentLine = Color(110, 200, 130, 200)
			elseif (eff <= 0) then
				background = Color(28, 34, 48, 140)
				accentLine = Color(120, 170, 240, 200)
			else
				background = Color(26, 40, 48, 140)
				accentLine = Color(100, 200, 230, 200)
			end

			-- Partial fluency lives in JSON only; `CanSpeakLanguage` is fluent/additionalLanguages only.
			local canSetDefaultHere = char and eff != nil and eff >= 1

			local function sendHelpSetDefault(mc)
				if (!canSetDefaultHere or mc != MOUSE_LEFT) then return end
				net.Start("ixLangHelpSetDefault")
				net.WriteString(row.uid)
				net.SendToServer()
			end

			local panel = container:Add("Panel")
			panel:Dock(TOP)
			panel:DockMargin(0, 0, 0, rowGap)
			panel._ixRowGap = rowGap
			panel:DockPadding(math.floor(8 * scale), rowPad, math.floor(8 * scale), rowPad)
			if (canSetDefaultHere) then
				panel:SetMouseInputEnabled(true)
				panel:SetCursor("hand")
				panel:SetTooltip(L("languagesHelpSetDefaultTip"))
				function panel:OnMousePressed(mc)
					sendHelpSetDefault(mc)
				end
			end
			-- Draw UIDs in Paint: a child DLabel still joined VGUI layout and could pin the UID to the row bottom.
			local idPaintText = showIds and string.format("[%s]", row.uid) or nil
			panel.Paint = function(me, w, h)
				surface.SetDrawColor(background)
				surface.DrawRect(0, 0, w, h)
				if (canSetDefaultHere and me:IsHovered()) then
					surface.SetDrawColor(255, 255, 255, 12)
					surface.DrawRect(0, 0, w, h)
				end
				surface.SetDrawColor(accentLine)
				surface.DrawRect(0, 0, 2, h)
				surface.SetDrawColor(0, 0, 0, 40)
				surface.DrawOutlinedRect(0, 0, w, h, 1)
				if (idPaintText) then
					local lpad, tpad = me:GetDockPadding()
					surface.SetFont("ixMonoMediumFont")
					local sx, sy = lpad + 6, tpad
					surface.SetTextColor(0, 0, 0, 120)
					surface.SetTextPos(sx + 1, sy + 1)
					surface.DrawText(idPaintText)
					surface.SetTextColor(190, 198, 210)
					surface.SetTextPos(sx, sy)
					surface.DrawText(idPaintText)
				end
			end

			local fluencyBand = ixLanguagesHelpFluencyLabelNoNumbers(row.def, eff)
			local statusText
			if (eff == nil) then
				statusText = "○ " .. fluencyBand
			elseif (eff >= 100) then
				statusText = "● " .. fluencyBand
			elseif (eff <= 0) then
				statusText = "◆ " .. fluencyBand
			else
				statusText = "◐ " .. fluencyBand
			end

			local prim = ixLanguagesHelpPrimaryTitle(row.def, row.uid)
			local formal = ixLanguagesHelpFormalDisplay(row.def, row.uid)
			local headline = (formal != "" and formal or prim)
			local showTrueSub = formal != "" and formal:lower() != prim:lower()
			local descResolved = ixLanguagesHelpDescriptionText(row.def, row.uid)

			local textInset = showIds and 8 or 10

			local meta = panel:Add("DLabel")
			meta:SetFont("ixMediumLightFont")
			meta:SetText(string.format("%s  ·  %s", headline, statusText))
			meta:SetContentAlignment(7)
			meta:SetTextColor(Color(218, 222, 230))
			meta:SetExpensiveShadow(1, Color(0, 0, 0, 120))
			meta:SetMouseInputEnabled(false)

			local subTrue = panel:Add("DLabel")
			subTrue:SetFont("ixSmallFont")
			subTrue:SetContentAlignment(7)
			subTrue:SetTextColor(Color(170, 176, 190))
			subTrue:SetExpensiveShadow(1, Color(0, 0, 0, 90))
			subTrue:SetMouseInputEnabled(false)
			if (showTrueSub) then
				subTrue:SetText(prim)
				subTrue:SetVisible(true)
			else
				subTrue:SetText("")
				subTrue:SetVisible(false)
			end

			local desc = panel:Add("DLabel")
			desc:SetFont("ixSmallFont")
			desc:SetContentAlignment(7)
			desc:SetTextColor(Color(160, 168, 182))
			desc:SetExpensiveShadow(1, Color(0, 0, 0, 100))
			desc:SetMouseInputEnabled(false)
			if (descResolved != "" and descResolved:lower() != headline:lower()) then
				desc:SetText(descResolved)
				desc:SetVisible(true)
			else
				desc:SetText("")
				desc:SetVisible(false)
			end

			function panel:PerformLayout(w, h)
				local me = self
				local l, t, r, b = me:GetDockPadding()
				local par = me:GetParent()
				-- Canvas `GetWide()` is the full panel; TOP-docked children must stay inside dock padding.
				-- Using scroll/canvas outer width or `me:GetWide()` here let the last row keep a stale wider width.
				local innerW = 0
				if (IsValid(par)) then
					local pl, _, pr = par:GetDockPadding()
					innerW = math.max(8, par:GetWide() - pl - pr)
				end
				local fromDock = (isnumber(w) and w > 0.5) and w or innerW
				local targetW = (innerW > 0) and math.min(innerW, fromDock) or fromDock
				if (targetW > 0.5) then
					me:SetWide(targetW)
				end
				local useW = me:GetWide()
				local rightEdge = useW - r
				local idw = 0
				local idGap = 0
				if (idPaintText) then
					surface.SetFont("ixMonoMediumFont")
					idw = surface.GetTextSize(idPaintText) + 6
					idGap = 6
				end
				local colX = l + idw + idGap
				local x0 = colX + textInset
				local w0 = math.max(8, rightEdge - x0)

				local y = t
				meta:SetPos(x0, y)
				meta:SetWide(w0)
				-- SizeToContents() resets DLabel width for wrapped text; keep width and grow height only.
				meta:SizeToContentsY()
				local mh = meta:GetTall()
				y = y + mh

				local subH = 0
				if (subTrue:IsVisible() and tostring(subTrue:GetText() or "") != "") then
					subTrue:SetPos(x0, y)
					subTrue:SetWide(w0)
					subTrue:SizeToContentsY()
					subH = subTrue:GetTall() + math.max(0, math.floor(2 * scale))
					y = y + subH
				end

				local dh = 0
				if (desc:IsVisible() and tostring(desc:GetText() or "") != "") then
					desc:SetPos(x0, y)
					desc:SetWrap(true)
					desc:SetWide(w0)
					desc:SizeToContentsY()
					dh = desc:GetTall()
				end

				local stackH = (y - t) + dh

				local totalH = t + stackH + b
				me:SetTall(totalH)
				me._ixBaseTall = totalH
			end

			panel:InvalidateLayout(true)

			g.langPanels[#g.langPanels + 1] = panel
		end
	end

	filterGroups = groups
	searchShell._ixFirstListPanel = firstBelowSearch or (groups[1] and groups[1].catBar) or nil
	ixLanguagesHelpPinSearchOrder(legendWrap, searchShell, searchShell._ixFirstListPanel)
	applyFilter(search:GetValue())
end

function ix.languages.RefreshHelpLanguagesContent()
	local scroll = ix.languages._helpLangScroll
	if (!IsValid(scroll)) then return end

	local canvas = scroll.GetCanvas and scroll:GetCanvas() or nil
	if (!IsValid(canvas)) then return end

	for _, ch in ipairs(canvas:GetChildren()) do
		if (IsValid(ch)) then
			ch:Remove()
		end
	end

	ix.languages.PopulateHelpLanguagesPanel(scroll)
end

hook.Add("PopulateHelpMenu", "ixLanguagesExtendedHelp", function(tabs)
	tabs["languages"] = function(container)
		ix.languages.PopulateHelpLanguagesPanel(container)
	end
end)

local function registerLanguageClientOptions()
	if (!ix.option or !ix.option.Add or !ix.option.stored) then
		return false
	end

	if (!ix.option.stored["languagesShortMonikers"]) then
		ix.option.Add("languagesShortMonikers", ix.type.bool, true, {
			category = "languages",
		})
	end

	if (!ix.option.stored["languagesShowHelpIds"]) then
		ix.option.Add("languagesShowHelpIds", ix.type.bool, false, {
			category = "languages",
			OnChanged = function()
				if (ix.languages and ix.languages.RefreshHelpLanguagesContent) then
					ix.languages.RefreshHelpLanguagesContent()
				end
			end,
		})
	end

	return true
end

if (!registerLanguageClientOptions()) then
	-- Late-load safety: ensure options are registered once client option library is fully ready.
	hook.Add("InitPostEntity", "ixLanguagesRegisterClientOptions", function()
		if (registerLanguageClientOptions()) then
			hook.Remove("InitPostEntity", "ixLanguagesRegisterClientOptions")
		end
	end)
end
