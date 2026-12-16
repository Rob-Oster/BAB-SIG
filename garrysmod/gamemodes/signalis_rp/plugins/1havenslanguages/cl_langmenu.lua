if (!CLIENT) then return end

ix.langmenu = ix.langmenu or {}

local function theme()
	local t = (ix.itemforge and ix.itemforge.themes and ix.itemforge.themes.default) or {}
	return {
		frameBg = t.frameBg or Color(28, 30, 36, 252),
		frameRadius = t.frameRadius or 12,
		contentBg = t.contentBg or Color(32, 35, 42, 255),
		cardBg = t.cardBg or Color(40, 44, 52, 255),
		cardRadius = t.cardRadius or 8,
		listHeaderBg = t.listHeaderBg or Color(50, 54, 64, 255),
		listText = t.listText or Color(230, 232, 240),
		listTextDim = t.listTextDim or Color(160, 164, 176),
		inputBg = t.inputBg or Color(24, 26, 32, 255),
		inputBorder = t.inputBorder or Color(70, 74, 88, 255),
		btnPrimary = t.btnPrimary or Color(52, 120, 200, 255),
		btnDanger = t.btnDanger or Color(180, 70, 70, 255),
		btnText = t.btnText or color_white,
		btnRadius = t.btnRadius or 8,
	}
end

--- Schema may set `Schema.font.langMenuTitle` to any Helix-registered font (e.g. ixSmallTitleFont, ixSubTitleFont).
local function langMenuTitleFont()
	if (istable(Schema) and istable(Schema.font) and isstring(Schema.font.langMenuTitle)) then
		return Schema.font.langMenuTitle
	end
	return "ixSmallTitleFont"
end

--- Fluency applies are queued until the user clicks Save (see ixLangMenuApplyMulti).

local function triFromEff(eff)
	if (eff == nil) then return 0, false end
	if (eff >= 100) then return 3, true end
	if (eff > 0) then return 2, true end
	return 1, true
end

local function triFromSliderVal(st, v)
	st.has = true
	if (v >= 100) then
		st.tri = 3
	elseif (v > 0) then
		st.tri = 2
	else
		st.tri = 1
	end
end

local function styleLangMenuSlider(slider, th)
	slider.Label:SetVisible(false)
	slider.TextArea:SetVisible(false)
	if (IsValid(slider.Slider)) then
		slider.Slider.Paint = function(me, w, h)
			draw.RoundedBox(4, 0, math.floor(h * 0.5) - 2, w, 4, th.inputBg)
			surface.SetDrawColor(th.inputBorder)
			surface.DrawOutlinedRect(0, math.floor(h * 0.5) - 2, w, 4, 1)
		end
	end
end

--- Compact tri-toggle: one rounded tile, iconography only (unknown / recognized / partial / fluent).
local function paintTriCheck(me, w, h, st, th)
	local pad = 2
	local x, y, cw, ch = pad, pad, w - pad * 2, h - pad * 2
	local cx, cy = x + cw * 0.5, y + ch * 0.5
	local border = Color(78, 82, 96, 255)

	if (st.tri == 0) then
		draw.RoundedBox(5, x, y, cw, ch, th.inputBg)
		surface.SetDrawColor(border)
		surface.DrawOutlinedRect(x, y, cw, ch, 1)
	elseif (st.tri == 1) then
		draw.RoundedBox(5, x, y, cw, ch, Color(32, 38, 54, 255))
		surface.SetDrawColor(130, 170, 255, 255)
		surface.DrawOutlinedRect(x, y, cw, ch, 1)
		surface.SetDrawColor(200, 215, 255, 255)
		surface.DrawRect(cx - 2, cy - 2, 4, 4)
	elseif (st.tri == 2) then
		draw.RoundedBox(5, x, y, cw, ch, Color(26, 42, 52, 255))
		surface.SetDrawColor(90, 200, 235, 255)
		surface.DrawOutlinedRect(x, y, cw, ch, 1)
		surface.SetDrawColor(130, 220, 245, 255)
		surface.DrawRect(cx - 6, cy - 1, 12, 2)
	else
		draw.RoundedBox(5, x, y, cw, ch, Color(28, 48, 34, 255))
		surface.SetDrawColor(120, 210, 140, 255)
		surface.DrawOutlinedRect(x, y, cw, ch, 1)
		draw.SimpleText("✓", "ixSmallFont", cx, cy + 1, Color(200, 255, 212, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

function ix.langmenu.Open(target)
	if (!IsValid(target) or !target:IsPlayer()) then return end
	if (!LocalPlayer():IsAdmin()) then return end

	local char = target:GetCharacter()
	if (!char) then
		LocalPlayer():Notify("Target has no character.")
		return
	end

	if (hook.Run("ixLanguagesKnowsEveryLanguage", char) == true) then
		LocalPlayer():Notify("Target has universal language comprehension; fluency is not editable here.")
		return
	end

	local langPlug = ix.languages.GetLangPlugin and ix.languages.GetLangPlugin() or nil
	if (langPlug and langPlug.POLYGLOT_FLAG and char.HasFlags and char:HasFlags(langPlug.POLYGLOT_FLAG)) then
		LocalPlayer():Notify("Target is a polyglot; fluency is not editable here.")
		return
	end

	local th = theme()
	local accent = ix.config.Get("color")
	local rowByUid = {}
	local categoryOrder = {}
	local byCategory = {}

	local rows = {}
	for uid, def in pairs(ix.languages:GetAll() or {}) do
		if (istable(def) and isstring(uid)) then
			rows[#rows + 1] = {
				uid = uid,
				name = def.name or uid,
				category = def.category or "",
				def = def,
			}
		end
	end

	table.sort(rows, function(a, b)
		local ca = (a.category or ""):lower()
		local cb = (b.category or ""):lower()
		if (ca != cb) then return ca < cb end
		return (a.name or ""):lower() < (b.name or ""):lower()
	end)

	for _, row in ipairs(rows) do
		local ck = row.category != "" and row.category or "__uncat__"
		if (!byCategory[ck]) then
			byCategory[ck] = {}
			categoryOrder[#categoryOrder + 1] = ck
		end
		byCategory[ck][#byCategory[ck] + 1] = row
	end

	--- Same category rail order as Languages Help (`cl_languages_help.lua` + `ix.langtables.HelpCategorySortRank`).
	if (ix.langtables and ix.langtables.HelpCategorySortRank) then
		local function rankKey(catKey)
			if (catKey == "__uncat__") then
				return ""
			end
			return tostring(catKey or "")
		end

		table.sort(categoryOrder, function(a, b)
			local pa = ix.langtables.HelpCategorySortRank(rankKey(a))
			local pb = ix.langtables.HelpCategorySortRank(rankKey(b))
			if (pa != nil and pb != nil and pa != pb) then
				return pa < pb
			end
			if (pa != nil and pb == nil) then
				return true
			end
			if (pa == nil and pb != nil) then
				return false
			end
			return rankKey(a):lower() < rankKey(b):lower()
		end)
	end

	local allUids = {}
	for _, r in ipairs(rows) do
		allUids[#allUids + 1] = r.uid
	end

	local pending = {}
	local flushTimerId = "ixlangmenu_flush_" .. tostring(target:SteamID64())
	local outbox = {}
	local saveCooldownUntil = 0

	local function hasAnyPending()
		for _ in pairs(pending) do
			return true
		end
		return false
	end

	local function hasAnyOutbox()
		for _ in pairs(outbox) do
			return true
		end
		return false
	end

	local function pumpOutbox()
		if (timer.Exists(flushTimerId)) then
			return
		end

		local tickDelay = 0.08
		local perTick = 5
		local sentAny = false

		timer.Create(flushTimerId, tickDelay, 0, function()
			if (!IsValid(target)) then
				timer.Remove(flushTimerId)
				for k in pairs(outbox) do
					outbox[k] = nil
				end
				return
			end

			local batch = {}
			for uid, e in pairs(outbox) do
				batch[#batch + 1] = {
					uid = uid,
					clear = e.clear == true,
					pct = math.Clamp(math.floor(tonumber(e.pct) or 0), 0, 100),
				}
				outbox[uid] = nil
				if (#batch >= perTick) then
					break
				end
			end

			if (#batch <= 0) then
				timer.Remove(flushTimerId)
				if (sentAny) then
					LocalPlayer():Notify(L("languagesLangMenuSaveDone"))
				end
				return
			end

			sentAny = true
			for i = 1, #batch do
				local e = batch[i]
				net.Start("ixLangMenuApply")
				net.WriteEntity(target)
				net.WriteString(e.uid)
				net.WriteBool(e.clear)
				net.WriteUInt(e.pct, 8)
				net.SendToServer()
			end
		end)
	end

	local function flushMenuPending()
		if (!IsValid(target)) then
			for k in pairs(pending) do
				pending[k] = nil
			end
			for k in pairs(outbox) do
				outbox[k] = nil
			end
			timer.Remove(flushTimerId)
			return
		end

		local moved = 0
		for uid, d in pairs(pending) do
			if (isstring(uid) and uid != "" and istable(d)) then
				outbox[uid] = {
					clear = d.clear == true,
					pct = math.Clamp(math.floor(tonumber(d.pct) or 0), 0, 100),
				}
				moved = moved + 1
			end
			pending[uid] = nil
		end
		if (moved <= 0 and !hasAnyOutbox()) then
			return
		end
		pumpOutbox()
	end

	local function queuePending(uid, clear, pct)
		if (!IsValid(target)) then return end
		uid = isstring(uid) and uid:Trim() or ""
		if (uid == "") then return end
		pending[uid] = {
			clear = clear == true,
			pct = math.Clamp(math.floor(tonumber(pct) or 0), 0, 100),
		}
	end

	local function queueBulkSame(uids, clear, pct)
		for _, uid in ipairs(uids) do
			queuePending(uid, clear, pct)
		end
	end

	local titleBarH = 56
	local menuTitleFont = langMenuTitleFont()
	local titleFull = L("languagesLangMenuTitle", target:GetName())

	local frame = vgui.Create("DFrame")
	frame:SetSize(math.min(720, ScrW() - 48), math.min(760, ScrH() - 48))
	frame:Center()
	frame:SetTitle("")
	frame:ShowCloseButton(true)
	--- `DockPadding` title strips do not contain VGUI children; dragging must use a real panel over the painted bar.
	frame:SetDraggable(false)
	if (IsValid(frame.lblTitle)) then
		frame.lblTitle:SetVisible(false)
	end
	frame:DockPadding(0, 0, 0, 0)

	local saveBtn
	local titleBar = vgui.Create("DPanel", frame)
	titleBar:SetMouseInputEnabled(true)
	titleBar:SetCursor("sizeall")
	titleBar:SetZPos(120)
	titleBar._ixDrag = {active = false, offx = 0, offy = 0}
	function titleBar:Paint() end
	function titleBar:OnMousePressed(mc)
		if (mc != MOUSE_LEFT) then return end
		local d = self._ixDrag
		d.active = true
		d.offx = gui.MouseX() - frame:GetX()
		d.offy = gui.MouseY() - frame:GetY()
		self:MouseCapture(true)
	end
	function titleBar:OnMouseReleased(mc)
		local d = self._ixDrag
		d.active = false
		self:MouseCapture(false)
	end
	function titleBar:Think()
		local d = self._ixDrag
		if (!d.active) then return end
		local nx = gui.MouseX() - d.offx
		local ny = gui.MouseY() - d.offy
		nx = math.Clamp(nx, 0, math.max(0, ScrW() - frame:GetWide()))
		ny = math.Clamp(ny, 0, math.max(0, ScrH() - frame:GetTall()))
		frame:SetPos(nx, ny)
	end

	saveBtn = vgui.Create("DButton", frame)
	saveBtn:SetZPos(400)
	saveBtn:SetText(L("languagesLangMenuSave"))
	saveBtn:SetFont("ixSmallFont")
	saveBtn:SetTextColor(Color(248, 250, 255))
	saveBtn:SetPaintBackground(false)
	saveBtn:SizeToContents()
	saveBtn:SetWide(math.max(96, saveBtn:GetWide() + 18))
	saveBtn:SetTall(26)
	saveBtn:SetCursor("hand")
	function saveBtn:Paint(w, h)
		local hov = self:IsHovered() or self:IsChildHovered()
		local dirty = hasAnyPending()
		local sending = hasAnyOutbox() or timer.Exists(flushTimerId)
		local bg = hov and Color(48, 52, 62, 255) or Color(38, 42, 52, 255)
		draw.RoundedBox(6, 0, 0, w, h, bg)
		local a = accent
		local alpha = dirty and (hov and 255 or 220) or (hov and 200 or 140)
		if (sending and !dirty) then
			alpha = hov and 230 or 190
		end
		surface.SetDrawColor(a.r, a.g, a.b, alpha)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		if (dirty or sending) then
			surface.SetDrawColor(a.r, a.g, a.b, 55)
			surface.DrawOutlinedRect(1, 1, w - 2, h - 2, 1)
		end
		draw.SimpleText(
			self:GetText(),
			self:GetFont() or "ixSmallFont",
			w * 0.5,
			h * 0.5,
			self:GetTextColor(),
			TEXT_ALIGN_CENTER,
			TEXT_ALIGN_CENTER
		)
	end
	function saveBtn:DoClick()
		local now = RealTime()
		if (now < saveCooldownUntil) then
			return
		end
		saveCooldownUntil = now + 0.35

		local n = 0
		for _ in pairs(pending) do
			n = n + 1
		end

		local sendingAlready = hasAnyOutbox() or timer.Exists(flushTimerId)
		flushMenuPending()
		if (n > 0 and !sendingAlready) then
			LocalPlayer():Notify("Language fluency save started. Large updates can take up to a minute to finish.")
		elseif (n <= 0 and !sendingAlready) then
			LocalPlayer():Notify("No pending language fluency changes.")
		elseif (sendingAlready and n <= 0) then
			LocalPlayer():Notify("Language fluency save is already in progress.")
		end
	end

	frame.Paint = function(me, w, h)
		draw.RoundedBox(th.frameRadius, 0, 0, w, h, th.frameBg)
		local rTop = math.min(th.frameRadius, 12)
		draw.RoundedBoxEx(rTop, 0, 0, w, titleBarH, Color(14, 16, 24, 255), true, true, false, false)
		surface.SetDrawColor(0, 0, 0, 120)
		surface.DrawRect(0, titleBarH - 1, w, 1)
		surface.SetDrawColor(accent.r, accent.g, accent.b, 255)
		surface.DrawRect(0, titleBarH - 3, w, 3)
		surface.SetDrawColor(accent.r, accent.g, accent.b, 28)
		surface.DrawRect(0, 0, 5, titleBarH)
		local titleY = math.floor(titleBarH * 0.5 - 2)
		local saveW = (IsValid(saveBtn) and saveBtn:GetWide() or 0)
		local titleX = 14 + saveW + 10
		draw.SimpleText(
			titleFull,
			menuTitleFont,
			titleX,
			titleY,
			Color(252, 253, 255),
			TEXT_ALIGN_LEFT,
			TEXT_ALIGN_CENTER
		)
	end
	frame.Think = function(me)
		local ww = me:GetWide()
		local cr = 52
		if (IsValid(me.btnClose)) then
			local bh = me.btnClose:GetTall()
			me.btnClose:SetZPos(500)
			me.btnClose:SetPos(ww - bh - 10, math.floor((titleBarH - bh) * 0.5))
			cr = bh + 20
		end
		if (IsValid(saveBtn)) then
			saveBtn:SetPos(14, math.floor((titleBarH - saveBtn:GetTall()) * 0.5))
		end
		local saveW = (IsValid(saveBtn) and (saveBtn:GetWide() + 10) or 14)
		if (IsValid(titleBar)) then
			titleBar:SetPos(saveW, 0)
			titleBar:SetSize(math.max(48, ww - cr - saveW), titleBarH)
		end
	end
	frame:MakePopup()
	do
		local _, y = frame:GetPos()
		y = math.Clamp(y, 12, math.max(12, ScrH() - frame:GetTall() - 12))
		frame:SetY(y)
	end

	function frame:OnRemove()
		for k in pairs(pending) do
			pending[k] = nil
		end
	end

	local categoryCtxList = {}
	local function syncAllCategorySlidersFromRows()
		for _, c in ipairs(categoryCtxList) do
			if (c.syncFromRows) then
				c.syncFromRows()
			end
		end
	end

	local function computeUniformSignature(uids)
		if (#uids == 0) then
			return "u", false
		end
		local first = nil
		for _, uid in ipairs(uids) do
			local rw = rowByUid[uid]
			if (rw) then
				local sig = (!rw.st.has) and "u" or string.format(
					"%d:%d",
					rw.st.tri,
					math.Clamp(math.floor(rw.slider:GetValue()), 0, 100)
				)
				if (first == nil) then
					first = sig
				elseif (first != sig) then
					return nil, true
				end
			end
		end
		return first, false
	end

	local function applyStToHeaderVisual(st, sig)
		if (!sig or sig == "u") then
			st.tri = 0
			st.has = false
			return
		end
		local triS, vS = sig:match("^(%d+):(%d+)$")
		local tri = tonumber(triS) or 0
		local vv = tonumber(vS) or 0
		if (tri >= 3 or vv >= 100) then
			st.tri = 3
			st.has = true
		elseif (tri <= 1 and vv <= 0) then
			st.tri = 1
			st.has = true
		else
			st.tri = 2
			st.has = true
		end
	end

	local masterHdrSt = { tri = 0, has = false }
	local masterHdrMixed = false
	local masterPct
	local masterCheck
	local masterSlider
	local masterDeb = "ixlangmenu_master_" .. tostring(target:SteamID64())

	local function syncMasterHdrFromRows()
		if (#allUids == 0) then
			masterHdrSt.tri = 0
			masterHdrSt.has = false
			if (IsValid(masterPct)) then
				masterPct:SetText("—")
				masterPct:SetTextColor(th.listTextDim)
			end
			if (IsValid(masterCheck)) then
				masterCheck:InvalidateLayout(true)
			end
			return
		end
		local sum, n = 0, 0
		local firstV = nil
		local mixedVals = false
		for _, uid in ipairs(allUids) do
			local rw = rowByUid[uid]
			if (rw and IsValid(rw.slider)) then
				local v = math.Clamp(math.floor(rw.slider:GetValue()), 0, 100)
				sum = sum + v
				n = n + 1
				if (firstV == nil) then
					firstV = v
				elseif (firstV != v) then
					mixedVals = true
				end
			end
		end
		local avg = n > 0 and math.floor(sum / n + 0.5) or 0
		local sig, mixedUniform = computeUniformSignature(allUids)
		masterHdrMixed = mixedUniform == true
		if (masterHdrMixed) then
			masterHdrSt.tri = 2
			masterHdrSt.has = true
			masterPct:SetText(L("languagesLangMenuCatAvgMixed", avg))
			masterPct:SetTextColor(Color(170, 178, 198))
		elseif (sig == "u") then
			masterHdrSt.tri = 0
			masterHdrSt.has = false
			masterPct:SetText("—")
			masterPct:SetTextColor(th.listTextDim)
		elseif (sig) then
			applyStToHeaderVisual(masterHdrSt, sig)
			local rw = rowByUid[allUids[1]]
			if (rw) then
				local v = math.Clamp(math.floor(rw.slider:GetValue()), 0, 100)
				if (v >= 100 or rw.st.tri >= 3) then
					masterPct:SetText(L("languagesLangMenuPctFluent"))
					masterPct:SetTextColor(Color(160, 235, 185))
				elseif (v <= 0 and rw.st.has) then
					masterPct:SetText("0%")
					masterPct:SetTextColor(th.listTextDim)
				else
					masterPct:SetText(string.format("%d%%", v))
					masterPct:SetTextColor(Color(150, 210, 245))
				end
			end
		else
			masterHdrSt.tri = 0
			masterHdrSt.has = false
			masterPct:SetText("—")
			masterPct:SetTextColor(th.listTextDim)
		end
		if (IsValid(masterSlider)) then
			local sum2, n2 = 0, 0
			for _, uid in ipairs(allUids) do
				local rw = rowByUid[uid]
				if (rw and IsValid(rw.slider)) then
					sum2 = sum2 + math.Clamp(math.floor(rw.slider:GetValue()), 0, 100)
					n2 = n2 + 1
				end
			end
			if (n2 > 0) then
				local avg2 = math.floor(sum2 / n2 + 0.5)
				masterSlider._ixQuiet = true
				masterSlider:SetValue(avg2)
				masterSlider._ixQuiet = false
			end
		end
		if (IsValid(masterCheck)) then
			masterCheck:InvalidateLayout(true)
		end
	end

	local function bulkTriQuick(uids)
		local sig, mixed = computeUniformSignature(uids)
		if (mixed or sig == nil) then
			queueBulkSame(uids, false, 0)
			for _, uid in ipairs(uids) do
				local rw = rowByUid[uid]
				if (rw) then
					rw.st.has = true
					rw.st.tri = 1
					rw.slider._ixQuiet = true
					rw.slider:SetValue(0)
					rw.slider._ixQuiet = false
					if (rw.syncPct) then rw.syncPct() end
					rw.check:InvalidateLayout(true)
				end
			end
		else
			local rw = rowByUid[uids[1]]
			if (!rw) then return end
			local st = rw.st
			local v = math.Clamp(math.floor(rw.slider:GetValue()), 0, 100)
			if (!st.has) then
				queueBulkSame(uids, false, 0)
				for _, uid in ipairs(uids) do
					local r = rowByUid[uid]
					if (r) then
						r.st.has = true
						r.st.tri = 1
						r.slider._ixQuiet = true
						r.slider:SetValue(0)
						r.slider._ixQuiet = false
						if (r.syncPct) then r.syncPct() end
						r.check:InvalidateLayout(true)
					end
				end
			elseif (v >= 100 or st.tri >= 3) then
				queueBulkSame(uids, true, 0)
				for _, uid in ipairs(uids) do
					local r = rowByUid[uid]
					if (r) then
						r.st.has = false
						r.st.tri = 0
						r.slider._ixQuiet = true
						r.slider:SetValue(0)
						r.slider._ixQuiet = false
						if (r.syncPct) then r.syncPct() end
						r.check:InvalidateLayout(true)
					end
				end
			elseif (v <= 0 and st.tri <= 1) then
				queueBulkSame(uids, false, 100)
				for _, uid in ipairs(uids) do
					local r = rowByUid[uid]
					if (r) then
						r.st.has = true
						r.st.tri = 3
						r.slider._ixQuiet = true
						r.slider:SetValue(100)
						r.slider._ixQuiet = false
						if (r.syncPct) then r.syncPct() end
						r.check:InvalidateLayout(true)
					end
				end
			else
				queueBulkSame(uids, false, 0)
				for _, uid in ipairs(uids) do
					local r = rowByUid[uid]
					if (r) then
						r.st.has = true
						r.st.tri = 1
						r.slider._ixQuiet = true
						r.slider:SetValue(0)
						r.slider._ixQuiet = false
						if (r.syncPct) then r.syncPct() end
						r.check:InvalidateLayout(true)
					end
				end
			end
		end
		syncAllCategorySlidersFromRows()
		syncMasterHdrFromRows()
	end

	local scroll = frame:Add("DScrollPanel")
	scroll:Dock(FILL)
	scroll:DockMargin(14, titleBarH + 6, 14, 18)
	function scroll:Paint(w, h)
		local x, y = self:LocalToScreen(0, 0)
		render.SetScissorRect(x, y, x + w, y + h, true)
		draw.RoundedBox(th.cardRadius, 0, 0, w, h, ColorAlpha(th.contentBg, math.min(255, math.floor(200 * 1.5 + 0.5))))
	end
	function scroll:PaintOver(w, h)
		render.SetScissorRect(0, 0, 0, 0, false)
	end

	local masterHdr = scroll:Add("Panel")
	masterHdr:Dock(TOP)
	masterHdr:SetTall(44)
	masterHdr:DockMargin(0, 2, 0, 8)
	masterHdr.Paint = function(me, w, h)
		draw.RoundedBox(th.cardRadius, 0, 0, w, h, th.listHeaderBg)
		surface.SetDrawColor(accent.r, accent.g, accent.b, 220)
		surface.DrawRect(0, 0, 4, h)
		surface.SetDrawColor(accent.r, accent.g, accent.b, 55)
		surface.DrawRect(0, 0, w, 2)
		surface.SetDrawColor(0, 0, 0, 40)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
	end

	masterCheck = masterHdr:Add("DButton")
	masterCheck:SetWide(28)
	masterCheck:Dock(LEFT)
	masterCheck:DockMargin(10, 8, 6, 8)
	masterCheck:SetText("")
	masterCheck.Paint = function(me, w, h)
		paintTriCheck(me, w, h, masterHdrSt, th)
	end
	function masterCheck:DoClick()
		bulkTriQuick(allUids)
	end

	local masterLbl = masterHdr:Add("DLabel")
	masterLbl:SetFont("ixMediumFont")
	masterLbl:SetText(L("languagesLangMenuMasterCategory"))
	masterLbl:SetTextColor(th.listText)
	masterLbl:Dock(LEFT)
	masterLbl:SetWide(200)
	masterLbl:SetContentAlignment(4)
	masterLbl:DockMargin(0, 0, 8, 0)

	masterSlider = masterHdr:Add("DNumSlider")
	masterSlider:Dock(FILL)
	masterSlider:DockMargin(0, 8, 10, 8)
	masterSlider:SetDecimals(0)
	masterSlider:SetMinMax(0, 100)
	masterSlider._ixQuiet = true
	masterSlider:SetValue(0)
	masterSlider._ixQuiet = false
	masterSlider:SetEnabled(true)
	styleLangMenuSlider(masterSlider, th)
	function masterSlider.OnValueChanged()
		if (masterSlider._ixQuiet) then return end
		local v = math.Clamp(math.floor(masterSlider:GetValue()), 0, 100)
		for _, uid in ipairs(allUids) do
			local rw = rowByUid[uid]
			if (rw) then
				rw.slider._ixQuiet = true
				rw.slider:SetValue(v)
				rw.slider._ixQuiet = false
				rw.st.has = true
				triFromSliderVal(rw.st, v)
				if (rw.syncPct) then rw.syncPct() end
				rw.check:InvalidateLayout(true)
			end
		end
		timer.Create(masterDeb, 0.22, 1, function()
			for _, uid in ipairs(allUids) do
				queuePending(uid, false, v)
			end
		end)
		syncAllCategorySlidersFromRows()
		syncMasterHdrFromRows()
	end

	masterPct = masterHdr:Add("DLabel")
	masterPct:SetWide(124)
	masterPct:Dock(RIGHT)
	masterPct:DockMargin(0, 0, 12, 0)
	masterPct:SetContentAlignment(6)
	masterPct:SetFont("ixSmallFont")
	masterPct:SetTextColor(th.listTextDim)
	masterPct:SetText("—")

	for _, catKey in ipairs(categoryOrder) do
		local catRows = byCategory[catKey]
		local catLabel = catKey != "__uncat__" and catKey or L("languagesUncategorized")
		local catUids = {}
		for _, r in ipairs(catRows) do
			catUids[#catUids + 1] = r.uid
		end

		local catHdrSt = { tri = 0, has = false }
		local catCtx = {
			uids = catUids,
			hdrSt = catHdrSt,
		}
		categoryCtxList[#categoryCtxList + 1] = catCtx

		local hdr = scroll:Add("Panel")
		hdr:Dock(TOP)
		hdr:SetTall(44)
		hdr:DockMargin(0, 6, 0, 6)
		hdr.Paint = function(me, w, h)
			draw.RoundedBox(th.cardRadius, 0, 0, w, h, th.listHeaderBg)
			surface.SetDrawColor(accent.r, accent.g, accent.b, 200)
			surface.DrawRect(0, 0, 4, h)
			surface.SetDrawColor(0, 0, 0, 40)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
		end

		local catCheck = hdr:Add("DButton")
		catCheck:SetWide(28)
		catCheck:Dock(LEFT)
		catCheck:DockMargin(10, 8, 6, 8)
		catCheck:SetText("")
		catCheck.Paint = function(me, w, h)
			paintTriCheck(me, w, h, catHdrSt, th)
		end
		function catCheck:DoClick()
			bulkTriQuick(catUids)
		end

		local catLbl = hdr:Add("DLabel")
		catLbl:SetFont("ixMediumFont")
		catLbl:SetText(catLabel)
		catLbl:SetTextColor(th.listText)
		catLbl:Dock(LEFT)
		catLbl:SetWide(180)
		catLbl:SetContentAlignment(4)
		catLbl:DockMargin(0, 0, 8, 0)

		local catPct = hdr:Add("DLabel")
		catPct:SetWide(124)
		catPct:Dock(RIGHT)
		catPct:DockMargin(0, 0, 12, 0)
		catPct:SetContentAlignment(6)
		catPct:SetFont("ixSmallFont")
		catPct:SetTextColor(th.listTextDim)

		local catSlider = hdr:Add("DNumSlider")
		catSlider:Dock(FILL)
		catSlider:DockMargin(0, 8, 10, 8)
		catSlider:SetDecimals(0)
		catSlider:SetMinMax(0, 100)
		catSlider._ixQuiet = true
		catSlider:SetValue(0)
		catSlider._ixQuiet = false
		catSlider:SetEnabled(true)
		styleLangMenuSlider(catSlider, th)

		local catDeb = "ixlangmenu_cat_" .. tostring(catKey) .. "_" .. tostring(target:SteamID64())

		function hdr:PerformLayout(w, h)
			local pctW = math.max(112, catPct:GetWide())
			catPct:SetWide(pctW)
			catLbl:SetWide(math.max(96, math.min(260, math.floor(w * 0.28) - 36)))
		end

		function catCtx.syncCatHdrVisual()
			local sum, n = 0, 0
			local firstV = nil
			local mixedVals = false
			for _, uid in ipairs(catUids) do
				local rw = rowByUid[uid]
				if (rw and IsValid(rw.slider)) then
					local v = math.Clamp(math.floor(rw.slider:GetValue()), 0, 100)
					sum = sum + v
					n = n + 1
					if (firstV == nil) then
						firstV = v
					elseif (firstV != v) then
						mixedVals = true
					end
				end
			end
			local avg = n > 0 and math.floor(sum / n + 0.5) or 0
			local sig, mixedUniform = computeUniformSignature(catUids)
			if (mixedUniform) then
				catHdrSt.tri = 2
				catHdrSt.has = true
				catPct:SetText(L("languagesLangMenuCatAvgMixed", avg))
				catPct:SetTextColor(Color(170, 178, 198))
			elseif (sig == "u") then
				catHdrSt.tri = 0
				catHdrSt.has = false
				catPct:SetText("—")
				catPct:SetTextColor(th.listTextDim)
			elseif (sig) then
				applyStToHeaderVisual(catHdrSt, sig)
				local rw = rowByUid[catUids[1]]
				if (rw) then
					local v = math.Clamp(math.floor(rw.slider:GetValue()), 0, 100)
					if (v >= 100 or rw.st.tri >= 3) then
						catPct:SetText(L("languagesLangMenuPctFluent"))
						catPct:SetTextColor(Color(160, 235, 185))
					elseif (v <= 0 and rw.st.has) then
						catPct:SetText("0%")
						catPct:SetTextColor(th.listTextDim)
					else
						catPct:SetText(string.format("%d%%", v))
						catPct:SetTextColor(Color(150, 210, 245))
					end
				end
			end
			catCheck:InvalidateLayout(true)
		end

		function catCtx.syncCatPct(avg, mixed)
			if (mixed) then
				catPct:SetText(L("languagesLangMenuCatAvgMixed", avg))
				catPct:SetTextColor(Color(170, 178, 198))
			elseif (avg >= 100) then
				catPct:SetText(L("languagesLangMenuPctFluent"))
				catPct:SetTextColor(Color(160, 235, 185))
			elseif (avg <= 0) then
				local anyHas = false
				for _, uid in ipairs(catUids) do
					local rw = rowByUid[uid]
					if (rw and rw.st.has) then
						anyHas = true
						break
					end
				end
				if (anyHas) then
					catPct:SetText("0%")
					catPct:SetTextColor(th.listTextDim)
				else
					catPct:SetText("—")
					catPct:SetTextColor(th.listTextDim)
				end
			else
				catPct:SetText(string.format("%d%%", avg))
				catPct:SetTextColor(Color(150, 210, 245))
			end
		end

		function catCtx.syncFromRows()
			if (!IsValid(catSlider)) then return end
			local sum, n = 0, 0
			local firstV = nil
			local mixed = false
			for _, uid in ipairs(catUids) do
				local rw = rowByUid[uid]
				if (rw and IsValid(rw.slider)) then
					local v = math.Clamp(math.floor(rw.slider:GetValue()), 0, 100)
					sum = sum + v
					n = n + 1
					if (firstV == nil) then
						firstV = v
					elseif (firstV != v) then
						mixed = true
					end
				end
			end
			if (n == 0) then return end
			local avg = math.floor(sum / n + 0.5)
			catSlider._ixQuiet = true
			catSlider:SetValue(avg)
			catSlider._ixQuiet = false
			catCtx.syncCatPct(avg, mixed)
			catCtx.syncCatHdrVisual()
			syncMasterHdrFromRows()
		end

		catSlider.OnValueChanged = function()
			if (catSlider._ixQuiet) then return end
			local v = math.Clamp(math.floor(catSlider:GetValue()), 0, 100)
			for _, uid in ipairs(catUids) do
				local rw = rowByUid[uid]
				if (rw) then
					rw.slider._ixQuiet = true
					rw.slider:SetValue(v)
					rw.slider._ixQuiet = false
					rw.st.has = true
					triFromSliderVal(rw.st, v)
					if (rw.syncPct) then rw.syncPct() end
					rw.check:InvalidateLayout(true)
				end
			end
			timer.Create(catDeb, 0.22, 1, function()
				for _, uid in ipairs(catUids) do
					queuePending(uid, false, v)
				end
			end)
			catCtx.syncCatPct(v, false)
			catCtx.syncCatHdrVisual()
			syncMasterHdrFromRows()
		end

		for _, row in ipairs(catRows) do
			local mapPct = char.GetLanguageFluencyPercent and char:GetLanguageFluencyPercent(row.uid)
			local eff = isnumber(mapPct) and mapPct or (char.GetEffectiveLanguageFluency and char:GetEffectiveLanguageFluency(row.uid) or nil)
			local st = {tri = select(1, triFromEff(eff)), has = select(2, triFromEff(eff))}

			local line = scroll:Add("Panel")
			line:Dock(TOP)
			line:SetTall(42)
			line:DockMargin(14, 0, 0, 6)
			line.Paint = function(me, w, h)
				draw.RoundedBox(th.cardRadius, 0, 0, w, h, th.cardBg)
				surface.SetDrawColor(0, 0, 0, 35)
				surface.DrawOutlinedRect(0, 0, w, h, 1)
			end

			local check = line:Add("DButton")
			check:SetWide(28)
			check:Dock(LEFT)
			check:DockMargin(8, 7, 6, 7)
			check:SetText("")
			check.Paint = function(me, w, h)
				paintTriCheck(me, w, h, st, th)
			end

			local nameLbl = line:Add("DLabel")
			nameLbl:SetFont("ixSmallFont")
			nameLbl:SetText(row.name)
			nameLbl:Dock(LEFT)
			nameLbl:SetWide(160)
			nameLbl:DockMargin(0, 0, 8, 0)
			nameLbl:SetContentAlignment(4)
			nameLbl:SetTextColor(th.listText)

			local pctLbl = line:Add("DLabel")
			pctLbl:SetWide(72)
			pctLbl:Dock(RIGHT)
			pctLbl:DockMargin(0, 0, 8, 0)
			pctLbl:SetContentAlignment(6)
			pctLbl:SetFont("ixSmallFont")
			pctLbl:SetTextColor(th.listTextDim)

			local slider = line:Add("DNumSlider")
			slider:Dock(FILL)
			slider:DockMargin(0, 6, 6, 6)
			slider:SetDecimals(0)
			slider:SetMinMax(0, 100)
			slider._ixQuiet = true
			slider:SetValue(st.has and math.Clamp(eff or 0, 0, 100) or 0)
			slider._ixQuiet = false
			slider:SetEnabled(true)
			styleLangMenuSlider(slider, th)

			function line:PerformLayout(w, h)
				nameLbl:SetWide(math.max(96, math.min(240, math.floor(w * 0.34))))
			end

			local function syncPct()
				local v = math.Clamp(math.floor(slider:GetValue()), 0, 100)
				if (!st.has and v == 0) then
					pctLbl:SetText("—")
				elseif (v >= 100) then
					pctLbl:SetText(L("languagesLangMenuPctFluent"))
					pctLbl:SetTextColor(Color(160, 235, 185))
				elseif (v == 0 and st.has) then
					pctLbl:SetText("0%")
					pctLbl:SetTextColor(th.listTextDim)
				else
					pctLbl:SetText(string.format("%d%%", v))
					pctLbl:SetTextColor(Color(150, 210, 245))
				end
			end

			syncPct()

			function check:DoClick()
				if (!st.has) then
					st.has = true
					st.tri = 1
					slider._ixQuiet = true
					slider:SetValue(0)
					slider._ixQuiet = false
					queuePending(row.uid, false, 0)
				elseif (slider:GetValue() >= 100 or st.tri >= 3) then
					st.has = false
					st.tri = 0
					slider._ixQuiet = true
					slider:SetValue(0)
					slider._ixQuiet = false
					queuePending(row.uid, true, 0)
				elseif (slider:GetValue() <= 0 and st.tri <= 1) then
					st.tri = 3
					slider._ixQuiet = true
					slider:SetValue(100)
					slider._ixQuiet = false
					queuePending(row.uid, false, 100)
				else
					st.tri = 1
					slider._ixQuiet = true
					slider:SetValue(0)
					slider._ixQuiet = false
					queuePending(row.uid, false, 0)
				end
				check:InvalidateLayout(true)
				syncPct()
				catCtx.syncFromRows()
			end

			slider.OnValueChanged = function()
				if (slider._ixQuiet) then return end
				local v = math.Clamp(math.floor(slider:GetValue()), 0, 100)
				if (!st.has) then
					st.has = true
					triFromSliderVal(st, v)
				else
					triFromSliderVal(st, v)
				end
				queuePending(row.uid, false, v)
				check:InvalidateLayout(true)
				syncPct()
				catCtx.syncFromRows()
			end

			rowByUid[row.uid] = {
				st = st,
				slider = slider,
				check = check,
				syncPct = syncPct,
				uid = row.uid,
			}
		end

		catCtx.syncFromRows()
	end

	syncMasterHdrFromRows()

	function masterHdr:PerformLayout(w, h)
		local pctW = math.max(112, masterPct:GetWide())
		masterPct:SetWide(pctW)
		masterLbl:SetWide(math.max(120, math.min(280, math.floor(w * 0.30))))
	end
end

net.Receive("ixLangMenuOpen", function()
	local ply = net.ReadEntity()
	ix.langmenu.Open(ply)
end)

properties.Add("ixhavens_langmenu", {
	MenuLabel = L("languagesLangMenu"),
	Order = 40,
	MenuIcon = "icon16/comments.png",
	Filter = function(self, ent, client)
		return IsValid(ent) and ent:IsPlayer() and IsValid(client) and client:IsAdmin()
	end,
	Action = function(self, ent)
		ix.langmenu.Open(ent)
	end,
})
