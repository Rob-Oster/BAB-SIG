
if (!CLIENT) then return end

ix.sanitymenu = ix.sanitymenu or {}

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

local function menuTitleFont()
	if (istable(Schema) and istable(Schema.font) and isstring(Schema.font.langMenuTitle)) then
		return Schema.font.langMenuTitle
	end
	return "ixSmallTitleFont"
end

--- Simple on/off checkbox (Languages menu style, without tri-state).
local function paintBoolCheck(me, w, h, checked, th)
	local pad = 2
	local x, y, cw, ch = pad, pad, w - pad * 2, h - pad * 2
	local border = Color(78, 82, 96, 255)

	if (!checked) then
		draw.RoundedBox(5, x, y, cw, ch, th.inputBg)
		surface.SetDrawColor(border)
		surface.DrawOutlinedRect(x, y, cw, ch, 1)
	else
		draw.RoundedBox(5, x, y, cw, ch, Color(28, 48, 34, 255))
		surface.SetDrawColor(120, 210, 140, 255)
		surface.DrawOutlinedRect(x, y, cw, ch, 1)
		draw.SimpleText("✓", "ixSmallFont", x + cw * 0.5, y + ch * 0.5 + 1, Color(200, 255, 212, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

function ix.sanitymenu.Open(target, snapshot)
	if (!IsValid(target) or !target:IsPlayer()) then return end
	if (!LocalPlayer():IsAdmin()) then return end

	local char = target:GetCharacter()
	if (!char) then
		LocalPlayer():Notify("Target has no character.")
		return
	end

	snapshot = isstring(snapshot) and snapshot or (char.GetHavenSanityEffects and char:GetHavenSanityEffects() or "")

	local th = theme()
	local accent = ix.config.Get("color")
	local titleBarH = 56
	local titleFull = L("sanityMenuTitle", target:GetName())
	local menuTitleFontName = menuTitleFont()

	local defs = ix.sanity.GetSortedList()
	if (#defs == 0) then
		LocalPlayer():Notify(L("sanityMenuNoEffects"))
		return
	end

	local enabled = ix.sanity.ParseEnabled(snapshot)

	local byCat = {}
	local catOrder = {}
	for _, def in ipairs(defs) do
		local ck = def.category != "" and def.category or "__uncat__"
		if (!byCat[ck]) then
			byCat[ck] = {}
			catOrder[#catOrder + 1] = ck
		end
		byCat[ck][#byCat[ck] + 1] = def
	end

	table.sort(catOrder, function(a, b)
		return tostring(a):lower() < tostring(b):lower()
	end)

	local allIds = {}
	for _, def in ipairs(defs) do
		allIds[#allIds + 1] = def.id
	end

	local function allEnabled(list)
		for _, id in ipairs(list) do
			if (!enabled[id]) then
				return false
			end
		end
		return true
	end

	local function setMany(list, on)
		for _, id in ipairs(list) do
			if (on) then
				enabled[id] = true
			else
				enabled[id] = nil
			end
		end
	end

	local frame = vgui.Create("DFrame")
	frame:SetSize(math.min(640, ScrW() - 48), math.min(720, ScrH() - 48))
	frame:Center()
	frame:SetTitle("")
	frame:ShowCloseButton(true)
	frame:SetDraggable(false)
	if (IsValid(frame.lblTitle)) then
		frame.lblTitle:SetVisible(false)
	end
	frame:DockPadding(0, 0, 0, 0)

	local saveBtn = vgui.Create("DButton", frame)
	saveBtn:SetZPos(400)
	saveBtn:SetText(L("sanityMenuSave"))
	saveBtn:SetFont("ixSmallFont")
	saveBtn:SetTextColor(Color(248, 250, 255))
	saveBtn:SetPaintBackground(false)
	saveBtn:SizeToContents()
	saveBtn:SetWide(math.max(96, saveBtn:GetWide() + 18))
	saveBtn:SetTall(26)
	saveBtn:SetCursor("hand")
	function saveBtn:Paint(w, h)
		local hov = self:IsHovered() or self:IsChildHovered()
		local bg = hov and Color(48, 52, 62, 255) or Color(38, 42, 52, 255)
		draw.RoundedBox(6, 0, 0, w, h, bg)
		local a = accent
		surface.SetDrawColor(a.r, a.g, a.b, hov and 220 or 150)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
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
		if (!IsValid(target)) then return end
		LocalPlayer():Notify(L("sanityMenuSaveSent", target:GetName()))
		net.Start("ixSanityMenuSave")
		net.WriteEntity(target)
		net.WriteString(ix.sanity.SerializeEnabled(enabled))
		net.SendToServer()
	end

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
		local saveW = saveBtn:GetWide()
		local titleX = 14 + saveW + 10
		draw.SimpleText(
			titleFull,
			menuTitleFontName,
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
		saveBtn:SetPos(14, math.floor((titleBarH - saveBtn:GetTall()) * 0.5))
		local saveW = saveBtn:GetWide() + 10
		titleBar:SetPos(saveW, 0)
		titleBar:SetSize(math.max(48, ww - cr - saveW), titleBarH)
	end

	frame:MakePopup()
	do
		local _, y = frame:GetPos()
		y = math.Clamp(y, 12, math.max(12, ScrH() - frame:GetTall() - 12))
		frame:SetY(y)
	end

	local scroll = frame:Add("DScrollPanel")
	scroll:Dock(FILL)
	scroll:DockMargin(12, titleBarH + 8, 12, 12)
	function scroll:Paint(w, h)
		local x, y = self:LocalToScreen(0, 0)
		render.SetScissorRect(x, y, x + w, y + h, true)
		draw.RoundedBox(th.cardRadius, 0, 0, w, h, ColorAlpha(th.contentBg, math.min(255, math.floor(200 * 1.5 + 0.5))))
	end
	function scroll:PaintOver(w, h)
		render.SetScissorRect(0, 0, 0, 0, false)
	end

	local function addLine(parent, checkW, onPaintCheck, onClickCheck, labelText, font)
		local line = parent:Add("Panel")
		line:Dock(TOP)
		line:SetTall(42)
		line:DockMargin(14, 0, 14, 6)
		line.Paint = function(me, w, h)
			draw.RoundedBox(th.cardRadius, 0, 0, w, h, th.cardBg)
			surface.SetDrawColor(0, 0, 0, 35)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
		end

		local check = line:Add("DButton")
		check:SetWide(checkW or 28)
		check:Dock(LEFT)
		check:DockMargin(8, 7, 6, 7)
		check:SetText("")
		check.Paint = function(me, w, h)
			onPaintCheck(me, w, h)
		end
		function check:DoClick()
			onClickCheck()
			self:InvalidateLayout(true)
			line:InvalidateChildren(true)
			local p = line:GetParent()
			if (IsValid(p)) then
				p:InvalidateChildren(true)
			end
		end

		local nameLbl = line:Add("DLabel")
		nameLbl:SetFont(font or "ixSmallFont")
		nameLbl:SetText(labelText)
		nameLbl:Dock(FILL)
		nameLbl:DockMargin(0, 0, 8, 0)
		nameLbl:SetContentAlignment(4)
		nameLbl:SetTextColor(th.listText)
		nameLbl:SetMouseInputEnabled(false)

		return check, line
	end

	--- Master row (avoid `line` inside the click callback before assignment; use scroll for invalidation.)
	do
		local st = {checked = allEnabled(allIds)}
		local _, masterRow = addLine(scroll, 28, function(me, w, h)
			paintBoolCheck(me, w, h, st.checked, th)
		end, function()
			if (st.checked) then
				setMany(allIds, false)
				st.checked = false
			else
				setMany(allIds, true)
				st.checked = true
			end
			scroll:InvalidateChildren(true)
		end, L("sanityMenuMaster"), "ixMediumFont")

		function masterRow:Think()
			st.checked = allEnabled(allIds)
		end
	end

	for _, catKey in ipairs(catOrder) do
		local catDefs = byCat[catKey]
		local catLabel = catKey != "__uncat__" and catKey or L("sanityMenuUncategorized")
		local catIds = {}
		for _, d in ipairs(catDefs) do
			catIds[#catIds + 1] = d.id
		end

		local hdr = scroll:Add("Panel")
		hdr:Dock(TOP)
		hdr:SetTall(44)
		hdr:DockMargin(0, 6, 0, 8)
		hdr.Paint = function(me, w, h)
			draw.RoundedBox(th.cardRadius, 0, 0, w, h, th.listHeaderBg)
			surface.SetDrawColor(accent.r, accent.g, accent.b, 220)
			surface.DrawRect(0, 0, 4, h)
			surface.SetDrawColor(accent.r, accent.g, accent.b, 55)
			surface.DrawRect(0, 0, w, 2)
			surface.SetDrawColor(0, 0, 0, 40)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
		end

		local catSt = {checked = allEnabled(catIds)}
		local catCheck = hdr:Add("DButton")
		catCheck:SetWide(28)
		catCheck:Dock(LEFT)
		catCheck:DockMargin(10, 8, 6, 8)
		catCheck:SetText("")
		catCheck.Paint = function(me, w, h)
			paintBoolCheck(me, w, h, catSt.checked, th)
		end
		function catCheck:DoClick()
			if (allEnabled(catIds)) then
				setMany(catIds, false)
			else
				setMany(catIds, true)
			end
			catSt.checked = allEnabled(catIds)
			scroll:InvalidateChildren(true)
		end

		local catLbl = hdr:Add("DLabel")
		catLbl:SetFont("ixMediumFont")
		catLbl:SetText(catLabel)
		catLbl:SetTextColor(th.listText)
		catLbl:Dock(FILL)
		catLbl:DockMargin(0, 0, 8, 0)
		catLbl:SetContentAlignment(4)

		function hdr:Think()
			catSt.checked = allEnabled(catIds)
		end

		for _, def in ipairs(catDefs) do
			local id = def.id
			addLine(scroll, 28, function(me, w, h)
				paintBoolCheck(me, w, h, enabled[id] == true, th)
			end, function()
				if (enabled[id]) then
					enabled[id] = nil
				else
					enabled[id] = true
				end
			end, def.name, "ixSmallFont")
		end
	end
end

net.Receive("ixSanityMenuOpen", function()
	local ply = net.ReadEntity()
	local snap = net.ReadString()
	ix.sanitymenu.Open(ply, snap)
end)

properties.Add("ixhavens_sanitymenu", {
	MenuLabel = L("sanityMenuPropLabel"),
	Order = 41,
	MenuIcon = "icon16/comments.png",
	Filter = function(self, ent, client)
		return IsValid(ent) and ent:IsPlayer() and IsValid(client) and client:IsAdmin()
	end,
	Action = function(self, ent)
		local ch = ent:GetCharacter()
		local snap = ch and ch.GetHavenSanityEffects and ch:GetHavenSanityEffects() or ""
		ix.sanitymenu.Open(ent, snap)
	end,
})
