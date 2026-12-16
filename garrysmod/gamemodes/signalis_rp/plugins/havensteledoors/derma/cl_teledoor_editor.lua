local PANEL = {}

local ACCESS_ROW_BG = Color(48, 26, 30, 255)
local ACCESS_ROW_LINE = Color(90, 48, 54, 140)

--- rowStyle "access" = dark red band for password / listing / inaccessibility fields.
local function row(parent, labelText, tall, theme, scale, rowStyle)
	tall = tall or math.ceil(54 * scale)
	local sc = scale
	local rowp = parent:Add("DPanel")
	rowp:Dock(TOP)
	rowp:SetTall(tall)
	rowp:DockMargin(0, 0, 0, math.ceil(8 * scale))
	if rowStyle == "access" then
		rowp.Paint = function(s, w, h)
			draw.RoundedBox(6 * sc, 0, 0, w, h, ACCESS_ROW_BG)
			surface.SetDrawColor(ACCESS_ROW_LINE)
			surface.DrawOutlinedRect(0, 0, w, h)
		end
	else
		rowp.Paint = function() end
	end
	local L = rowp:Add("DLabel")
	L:SetText(labelText)
	L:Dock(LEFT)
	L:SetWide(math.ceil(220 * scale))
	L:SetTextColor(theme.listText or color_white)
	L:SetFont(theme.fontSmall or "ixSmallFont")
	L:SetContentAlignment(4)
	L:SetWrap(true)
	return rowp
end

function PANEL:Init()
	self.theme = TELEDOOR_UI.Theme()
	self.scale = TELEDOOR_UI.Scale()
	local sc = self.scale
	local th = self.theme

	self:SetSize(math.min(780 * sc, ScrW() * 0.94), math.min(740 * sc, ScrH() * 0.92))
	self:SetTitle("")
	self:ShowCloseButton(true)
	self:SetDraggable(true)
	self:SetSizable(false)
	self:SetPaintShadow(true)

	-- FILL first, then BOTTOM: reliable space for scroll + footer (GMod dock order).
	self.scroll = self:Add("DScrollPanel")
	self.scroll:Dock(FILL)
	local headerBand = math.ceil(50 * sc)
	self.scroll:DockMargin(math.ceil(12 * sc), headerBand, math.ceil(12 * sc), math.ceil(8 * sc))
	self.scroll.Paint = function(s, w, h)
		draw.RoundedBox((th.contentRadius or 10) * sc, 0, 0, w, h, th.contentBg or Color(32, 35, 42))
	end
	self.scroll:SetPaintBackground(false)
	TELEDOOR_UI.StyleScrollBar(self.scroll:GetVBar(), th, sc)
	local canvas = self.scroll:GetCanvas()
	if IsValid(canvas) and canvas.DockPadding then
		canvas:DockPadding(6 * sc, 6 * sc, 6 * sc, 10 * sc)
	end

	local bottom = self:Add("DPanel")
	bottom:Dock(BOTTOM)
	bottom:SetTall(math.ceil(52 * sc))
	bottom:DockMargin(math.ceil(12 * sc), math.ceil(6 * sc), math.ceil(12 * sc), math.ceil(14 * sc))
	bottom.Paint = function() end

	self.Fields = {}

	self.btnCap = bottom:Add("DButton")
	self.btnCap:SetText("Arm Exit (setexit / backupexit)")
	self.btnCap:Dock(LEFT)
	self.btnCap:SetWide(math.ceil(288 * sc))
	self.btnCap:SetTall(math.ceil(38 * sc))
	self.btnCap:DockMargin(0, 0, math.ceil(8 * sc), 0)
	TELEDOOR_UI.StyleButton(self.btnCap, th, sc, "secondary")
	self.btnCap.DoClick = function()
		if not IsValid(self.Target) then return end
		local targ = self.Target
		timer.Simple(0, function()
			if not IsValid(targ) then return end
			net.Start("ixTeleDoor_CaptureExit")
				net.WriteEntity(targ)
			net.SendToServer()
		end)
	end

	self.btnApply = bottom:Add("DButton")
	self.btnApply:SetText("Apply")
	self.btnApply:Dock(RIGHT)
	self.btnApply:SetWide(math.ceil(132 * sc))
	self.btnApply:SetTall(math.ceil(38 * sc))
	TELEDOOR_UI.StyleButton(self.btnApply, th, sc, "primary")
	self.btnApply.DoClick = function()
		local pnl = self
		timer.Simple(0, function()
			if IsValid(pnl) then pnl:DoApply() end
		end)
	end

	self.Paint = function(s, w, h)
		TELEDOOR_UI.PaintFrame(s, w, h, "TeleDoor — Edit Properties", s.theme, s.scale, 48)
	end

	-- Default DFrame title bar steals space and clips our custom header; hide it.
	timer.Simple(0, function()
		if not IsValid(self) then return end
		if IsValid(self.lblTitle) then
			self.lblTitle:SetVisible(false)
			self.lblTitle:SetTall(0)
		end
		if IsValid(self.btnClose) then
			TELEDOOR_UI.StyleFrameClose(self.btnClose, self.theme, self.scale)
		end
	end)
end

function PANEL:PerformLayout(w, h)
	local sc = self.scale or 1
	local band = math.ceil(48 * sc)
	local bh = math.ceil(22 * sc)
	if IsValid(self.btnClose) then
		self.btnClose:SetPos(w - math.ceil(38 * sc), math.max(0, math.floor((band - bh) / 2)))
		self.btnClose:SetSize(bh, bh)
	end
end

--- Section title only; fields are parented to self.scroll so the canvas grows and the scrollbar works.
--- variant "access" = muted red header to match access rows.
function PANEL:AddSectionHeader(title, variant)
	local th = self.theme
	local sc = self.scale
	local hdr = self.scroll:Add("DPanel")
	hdr:Dock(TOP)
	hdr:SetTall(math.ceil(38 * sc))
	hdr:DockMargin(math.ceil(2 * sc), math.ceil(12 * sc), math.ceil(2 * sc), math.ceil(6 * sc))
	hdr.Paint = function(s, w, h)
		local bg = th.listHeaderBg or Color(50, 54, 64)
		if variant == "access" then
			bg = Color(58, 34, 38)
		end
		draw.RoundedBox(6 * sc, 0, 0, w, h, bg)
		draw.SimpleText(title, th.fontSmall or "ixSmallFont", math.ceil(12 * sc), h / 2, th.listText or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
end

function PANEL:TextField(parent, id, label, rowStyle)
	local rp = row(parent, label, nil, self.theme, self.scale, rowStyle)
	local sc = self.scale
	local e = rp:Add("DTextEntry")
	e:Dock(FILL)
	e:DockMargin(math.ceil(10 * sc), math.ceil(6 * sc), math.ceil(4 * sc), math.ceil(6 * sc))
	e:SetFont(self.theme.fontSmall or "ixSmallFont")
	e:SetTall(math.ceil(34 * sc))
	TELEDOOR_UI.StyleTextEntry(e, self.theme, self.scale)
	self.Fields[id] = e
	return e
end

function PANEL:NumField(parent, id, label, min, max)
	local rp = row(parent, label, nil, self.theme, self.scale, nil)
	local sc = self.scale
	local e = rp:Add("DTextEntry")
	e:Dock(FILL)
	e:DockMargin(math.ceil(10 * sc), math.ceil(6 * sc), math.ceil(4 * sc), math.ceil(6 * sc))
	e:SetNumeric(true)
	e:SetFont(self.theme.fontSmall or "ixSmallFont")
	e:SetTall(math.ceil(34 * sc))
	TELEDOOR_UI.StyleTextEntry(e, self.theme, self.scale)
	self.Fields[id] = e
	self.Fields["_lim_" .. id] = { min = tonumber(min) or 0, max = tonumber(max) or 0 }
	return e
end

function PANEL:CheckField(parent, id, label, rowStyle)
	local sc = self.scale
	local rp = row(parent, label, math.ceil(54 * sc), self.theme, self.scale, rowStyle)
	local wrap = rp:Add("DPanel")
	wrap:Dock(FILL)
	wrap:DockMargin(math.ceil(10 * sc), math.ceil(6 * sc), math.ceil(4 * sc), math.ceil(6 * sc))
	wrap.Paint = function() end
	local c = wrap:Add("DCheckBox")
	c:Dock(LEFT)
	c:SetSize(math.ceil(24 * sc), math.ceil(24 * sc))
	c:DockMargin(0, math.ceil(5 * sc), 0, 0)
	TELEDOOR_UI.StyleCheckBox(c, self.theme, self.scale)
	self.Fields[id] = c
	return c
end

function PANEL:BuildForm()
	if IsValid(self.scroll) then
		self.scroll:Clear()
	end
	self.Fields = {}
	self.theme = TELEDOOR_UI.Theme()
	self.scale = TELEDOOR_UI.Scale()
	local sc = self.scale
	local th = self.theme

	self.scroll.Paint = function(s, w, h)
		draw.RoundedBox((th.contentRadius or 10) * sc, 0, 0, w, h, th.contentBg or Color(32, 35, 42))
	end
	TELEDOOR_UI.StyleScrollBar(self.scroll:GetVBar(), th, sc)
	local canvas = self.scroll:GetCanvas()
	if IsValid(canvas) and canvas.DockPadding then
		canvas:DockPadding(6 * sc, 6 * sc, 6 * sc, 10 * sc)
	end

	local scroll = self.scroll

	self:AddSectionHeader("Access", "access")
	self:TextField(scroll, "password", "Password", "access")
	self:CheckField(scroll, "accessible", "Is Accessible", "access")
	self:CheckField(scroll, "hidden", "Is Hidden", "access")
	self:TextField(scroll, "accessmsg", "Inaccessibility Message", "access")

	self:AddSectionHeader("General")
	self:TextField(scroll, "name", "Name")
	self:TextField(scroll, "desc", "Description")
	self:TextField(scroll, "noun", "Noun")
	self:TextField(scroll, "network", "Network")

	self:AddSectionHeader("Audio")
	self:TextField(scroll, "sndIn", "Entrance Sound")
	self:TextField(scroll, "sndOut", "Exit Sound")
	self:NumField(scroll, "volIn", "Entrance Volume", 0, 100)
	self:NumField(scroll, "volOut", "Exit Volume", 0, 100)

	self:AddSectionHeader("Fade (Seconds)")
	self:NumField(scroll, "fadeOut", "Fade Out", 0.05, 15)
	self:NumField(scroll, "fadeHold", "Hold Black", 0, 30)
	self:NumField(scroll, "fadeIn", "Fade In", 0.05, 15)

	self:AddSectionHeader("Exit")
	self:TextField(scroll, "exitInfo", "Primary Exit")
	self.Fields.exitInfo:SetEditable(false)
	self:TextField(scroll, "backupInfo", "Backup Exits")
	self.Fields.backupInfo:SetEditable(false)

	timer.Simple(0, function()
		if not IsValid(self) or not IsValid(self.scroll) then return end
		self.scroll:InvalidateLayout(true)
		local cv = self.scroll:GetCanvas()
		if IsValid(cv) then cv:InvalidateLayout(true) end
	end)
end

function PANEL:SetEntity(ent)
	self.Target = ent
	self._awaitingApplyAck = false
	self:BuildForm()
	net.Start("ixTeleDoor_EditorRequest")
		net.WriteEntity(ent)
	net.SendToServer()
end

function PANEL:DoApply()
	if not IsValid(self.Target) then return end
	-- DTextEntry often doesn't update GetValue until focus leaves; Apply must not send stale text.
	if IsValid(self.btnApply) then
		self.btnApply:RequestFocus()
	end

	local F = self.Fields
	local defHold = TELEDOOR.DEFAULT_FADE_HOLD or 1

	local function num(id, def)
		local ctrl = F[id]
		if not IsValid(ctrl) then return tonumber(def) or 0 end
		local v = tonumber(ctrl:GetValue())
		if v == nil then v = tonumber(def) or 0 end
		local lim = F["_lim_" .. id]
		if lim then
			local lo, hi = tonumber(lim.min), tonumber(lim.max)
			if lo ~= nil and hi ~= nil then
				v = math.Clamp(v, lo, hi)
			end
		end
		return v
	end

	local volIn = num("volIn", 75)
	local volOut = num("volOut", 75)
	local fadeOut = num("fadeOut", 0.35)
	local fadeHold = num("fadeHold", defHold)
	local fadeIn = num("fadeIn", 0.45)

	local function fieldStrCommitted(ctrl)
		if not IsValid(ctrl) then return "" end
		if ctrl.GetText then
			local t = ctrl:GetText()
			if isstring(t) then return t end
		end
		return ctrl:GetValue() or ""
	end

	--- If a Derma control is missing (scroll rebuild race), keep the entity value instead of wiping server state.
	local function fieldStrOrNWCommitted(ctrl, ent, fallbackFn)
		if IsValid(ctrl) then return fieldStrCommitted(ctrl) end
		if IsValid(ent) and fallbackFn then return fallbackFn(ent) or "" end
		return ""
	end

	local targ = self.Target
	net.Start("ixTeleDoor_EditorApply")
		net.WriteEntity(targ)
		net.WriteString(fieldStrCommitted(F.name))
		net.WriteString(fieldStrCommitted(F.desc))
		net.WriteString(fieldStrCommitted(F.network))
		net.WriteString(fieldStrCommitted(F.noun))
		net.WriteString(fieldStrOrNWCommitted(F.accessmsg, targ, function(e) return e.TD_GetAccessMsg and e:TD_GetAccessMsg() end))
		net.WriteBool(IsValid(F.accessible) and F.accessible:GetChecked() or false)
		net.WriteBool(IsValid(F.hidden) and F.hidden:GetChecked() or false)
		net.WriteString(fieldStrCommitted(F.password))
		net.WriteString(fieldStrCommitted(F.sndIn))
		net.WriteString(fieldStrCommitted(F.sndOut))
		net.WriteFloat(volIn)
		net.WriteFloat(volOut)
		net.WriteFloat(fadeOut)
		net.WriteFloat(fadeHold)
		net.WriteFloat(fadeIn)
	self._awaitingApplyAck = true
	net.SendToServer()
end

vgui.Register("ixTeleDoorEditor", PANEL, "DFrame")

local function fmtFloat(x)
	return string.format("%.2f", tonumber(x) or 0)
end

net.Receive("ixTeleDoor_EditorSync", function()
	local ent = net.ReadEntity()
	if not IsValid(ent) then return end
	local p = ix.gui.TeleDoorEditor
	if not IsValid(p) or p.Target ~= ent then return end
	local F = p.Fields

	net.ReadString()
	F.name:SetValue(net.ReadString())
	F.desc:SetValue(net.ReadString())
	F.network:SetValue(net.ReadString())
	F.noun:SetValue(net.ReadString())
	if IsValid(F.accessmsg) then F.accessmsg:SetValue(net.ReadString()) else net.ReadString() end
	F.accessible:SetChecked(net.ReadBool())
	if IsValid(F.hidden) then F.hidden:SetChecked(net.ReadBool()) else net.ReadBool() end
	F.password:SetValue(net.ReadString())
	F.sndIn:SetValue(net.ReadString())
	F.sndOut:SetValue(net.ReadString())
	F.volIn:SetValue(fmtFloat(net.ReadFloat()))
	F.volOut:SetValue(fmtFloat(net.ReadFloat()))
	F.fadeOut:SetValue(fmtFloat(net.ReadFloat()))
	F.fadeHold:SetValue(fmtFloat(net.ReadFloat()))
	F.fadeIn:SetValue(fmtFloat(net.ReadFloat()))
	if net.ReadBool() then
		local v = net.ReadVector()
		local a = net.ReadAngle()
		F.exitInfo:SetValue(string.format("%.1f %.1f %.1f  |  %.1f %.1f %.1f", v.x, v.y, v.z, a.p, a.y, a.r))
	else
		F.exitInfo:SetValue("(not set — Arm exit, then /teledoorsetexit)")
	end

	local backupCount = net.ReadUInt(8)
	if IsValid(F.backupInfo) then
		if backupCount > 0 then
			F.backupInfo:SetValue(tostring(backupCount) .. " backup(s) — /teledoorbackupexit (cleared on /teledoorsetexit)")
		else
			F.backupInfo:SetValue("(none — /teledoorbackupexit after primary is set)")
		end
	end

	if p._awaitingApplyAck then
		p._awaitingApplyAck = false
		local ply = LocalPlayer()
		if IsValid(ply) and ply.Notify then
			ply:Notify("TeleDoor properties saved.")
		end
	end
end)
