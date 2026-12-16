--[[
	Client UIs: Heimat Post, Rechentafel, Storage Manager, Bildstempel.
]]

if (!CLIENT) then return end

ix.cs = ix.cs or {}
ix.cs.ui = ix.cs.ui or {}

local function StyleBtn(btn, label)
	local C = ix.cs.theme.col
	btn:SetText("")
	btn.Paint = function(s, w, h)
		surface.SetDrawColor(s:IsHovered() and C.title or C.faceDark)
		surface.DrawRect(0, 0, w, h)
		ix.cs.theme.DrawBevel(0, 0, w, h, false)
		draw.SimpleText(label, "ixCSSmall", w * 0.5, h * 0.5, s:IsHovered() and C.titleText or C.textDark, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

function ix.cs.ui.BuildEmailLogin(desktop, content)
	local C = ix.cs.theme.col
	local tip = content:Add("DLabel")
	tip:Dock(TOP)
	tip:SetFont("ixCSSmall")
	tip:SetTextColor(C.textDark)
	tip:SetWrap(true)
	tip:SetAutoStretchVertical(true)
	tip:SetText("Sign in with a Nation mail address (user@DOMAIN).\nAddresses are registered on an Email Server.")
	tip:DockMargin(8, 8, 8, 8)

	local addr = content:Add("DTextEntry")
	addr:Dock(TOP)
	addr:SetTall(28)
	addr:DockMargin(8, 0, 8, 4)
	addr:SetPlaceholderText("user@DOMAIN")
	local pass = content:Add("DTextEntry")
	pass:Dock(TOP)
	pass:SetTall(28)
	pass:DockMargin(8, 0, 8, 4)
	pass:SetPlaceholderText("Password")
	if (pass.SetPassword) then pass:SetPassword(true) end
	ix.cs.ui.BindTabCycle({addr, pass})

	local go = content:Add("DButton")
	go:Dock(TOP)
	go:SetTall(32)
	go:DockMargin(8, 8, 8, 8)
	StyleBtn(go, "SIGN IN")
	go.DoClick = function()
		ix.cs.actions.App("mail_login", {address = addr:GetText(), password = pass:GetText()})
	end

	desktop.appListeners = desktop.appListeners or {}
	desktop.appListeners.mail_login = function(payload)
		if (payload.ok) then
			content:Clear()
			ix.cs.ui.BuildEmailUI(desktop, content)
		elseif (IsValid(tip)) then
			tip:SetText(tostring(payload.error or "Login failed."))
			tip:SetTextColor(C.accent)
		end
	end
end

function ix.cs.ui.BuildEmailUI(desktop, content)
	local C = ix.cs.theme.col
	local folder = "Inbox"
	local list

	local toolbar = content:Add("DPanel")
	toolbar:Dock(TOP)
	toolbar:SetTall(32)
	toolbar:DockMargin(4, 4, 4, 2)
	toolbar.Paint = nil

	local function addTool(label, fn)
		local b = toolbar:Add("DButton")
		b:Dock(LEFT)
		b:SetWide(72)
		b:DockMargin(2, 2, 2, 2)
		StyleBtn(b, label)
		b.DoClick = fn
		return b
	end

	addTool("INBOX", function()
		folder = "Inbox"
		ix.cs.actions.App("mail_list", {folder = folder})
	end)
	addTool("OUTBOX", function()
		folder = "Outbox"
		ix.cs.actions.App("mail_list", {folder = folder})
	end)
	addTool("COMPOSE", function()
		content:Clear()
		ix.cs.ui.BuildEmailCompose(desktop, content)
	end)
	addTool("SIGN OUT", function()
		ix.cs.actions.App("mail_logout", {})
		content:Clear()
		ix.cs.ui.BuildEmailLogin(desktop, content)
	end)

	list = content:Add("DScrollPanel")
	list:Dock(FILL)
	list:DockMargin(4, 2, 4, 4)

	desktop.appListeners = desktop.appListeners or {}
	desktop.appListeners.mail_list = function(payload)
		if (payload.needLogin) then
			content:Clear()
			ix.cs.ui.BuildEmailLogin(desktop, content)
			return
		end

		if (!IsValid(list)) then return end
		list:Clear()
		local header = list:Add("DLabel")
		header:Dock(TOP)
		header:SetFont("ixCSTitle")
		header:SetTextColor(C.textDark)
		header:SetText(string.upper(payload.folder or folder) .. (payload.account and (" — " .. payload.account) or ""))
		header:SizeToContents()
		header:DockMargin(4, 4, 4, 6)

		for _, msg in ipairs(payload.messages or {}) do
			local row = list:Add("DButton")
			row:Dock(TOP)
			row:SetTall(36)
			row:DockMargin(2, 2, 2, 0)
			row:SetText("")
			row.Paint = function(s, w, h)
				if (s:IsHovered()) then
					surface.SetDrawColor(C.title)
					surface.DrawRect(0, 0, w, h)
				end
				local col = s:IsHovered() and C.titleText or C.textDark
				draw.SimpleText(tostring(msg.subject or "(no subject)"), "ixCSMenu", 8, 10, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				draw.SimpleText(tostring(msg.from or ""), "ixCSSmall", 8, 26, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
			row.DoClick = function()
				ix.cs.actions.App("mail_read", {id = msg.id})
			end
		end
	end

	desktop.appListeners.mail_read = function(payload)
		if (!payload.ok or !payload.message or !IsValid(list)) then return end
		local msg = payload.message
		list:Clear()
		local body = list:Add("DLabel")
		body:Dock(TOP)
		body:SetFont("ixCSBody")
		body:SetTextColor(C.textDark)
		body:SetWrap(true)
		body:SetAutoStretchVertical(true)
		body:SetText(string.format("From: %s\nTo: %s\nSubject: %s\n\n%s",
			tostring(msg.from), tostring(msg.to), tostring(msg.subject), tostring(msg.body)))
		body:DockMargin(8, 8, 8, 8)
	end

	ix.cs.actions.App("mail_list", {folder = folder})
end

function ix.cs.ui.BuildEmailCompose(desktop, content)
	local C = ix.cs.theme.col
	local status = content:Add("DLabel")
	status:Dock(TOP)
	status:SetFont("ixCSSmall")
	status:SetTextColor(C.textDark)
	status:SetText("")
	status:DockMargin(8, 4, 8, 0)

	local to = content:Add("DTextEntry")
	to:Dock(TOP)
	to:SetTall(28)
	to:DockMargin(8, 8, 8, 4)
	to:SetPlaceholderText("To (user@DOMAIN)")
	local subj = content:Add("DTextEntry")
	subj:Dock(TOP)
	subj:SetTall(28)
	subj:DockMargin(8, 0, 8, 4)
	subj:SetPlaceholderText("Subject")
	local body = content:Add("DTextEntry")
	body:Dock(FILL)
	body:DockMargin(8, 0, 8, 4)
	body:SetMultiline(true)
	body:SetPlaceholderText("Message body")
	ix.cs.ui.BindTabCycle({to, subj})
	ix.cs.ui.BindEditorIndent(body)

	local send = content:Add("DButton")
	send:Dock(BOTTOM)
	send:SetTall(32)
	send:DockMargin(8, 4, 8, 8)
	StyleBtn(send, "SEND")
	send.DoClick = function()
		status:SetText("Sending…")
		status:SetTextColor(C.textDark)
		ix.cs.actions.App("mail_send", {to = to:GetText(), subject = subj:GetText(), body = body:GetText()})
	end

	local back = content:Add("DButton")
	back:Dock(BOTTOM)
	back:SetTall(28)
	back:DockMargin(8, 0, 8, 4)
	StyleBtn(back, "BACK")
	back.DoClick = function()
		content:Clear()
		ix.cs.ui.BuildEmailUI(desktop, content)
	end

	desktop.appListeners = desktop.appListeners or {}
	desktop.appListeners.mail_send = function(payload)
		if (payload.ok) then
			content:Clear()
			ix.cs.ui.BuildEmailUI(desktop, content)
		elseif (IsValid(status)) then
			status:SetText(tostring(payload.error or "Send failed."))
			status:SetTextColor(C.accent)
		end
	end
end

function ix.cs.ui.BuildEmailRules(desktop, content)
	local match = content:Add("DTextEntry")
	match:Dock(TOP)
	match:SetTall(28)
	match:DockMargin(8, 8, 8, 4)
	match:SetPlaceholderText("Subject contains (blank = any)")
	local body = content:Add("DTextEntry")
	body:Dock(TOP)
	body:SetTall(64)
	body:DockMargin(8, 0, 8, 4)
	body:SetMultiline(true)
	body:SetPlaceholderText("Autoreply body")
	local fromH = content:Add("DTextEntry")
	fromH:Dock(TOP)
	fromH:SetTall(28)
	fromH:DockMargin(8, 0, 8, 4)
	fromH:SetPlaceholderText("From Heimat hour (0-23)")
	fromH:SetText("0")
	local toH = content:Add("DTextEntry")
	toH:Dock(TOP)
	toH:SetTall(28)
	toH:DockMargin(8, 0, 8, 4)
	toH:SetPlaceholderText("To Heimat hour (0-23)")
	toH:SetText("23")
	ix.cs.ui.BindTabCycle({match, fromH, toH})

	local save = content:Add("DButton")
	save:Dock(TOP)
	save:SetTall(32)
	save:DockMargin(8, 8, 8, 8)
	StyleBtn(save, "SAVE AUTOREPLY RULE")
	save.DoClick = function()
		ix.cs.actions.App("mail_rule", {
			match = match:GetText(),
			body = body:GetText(),
			fromHour = tonumber(fromH:GetText()) or 0,
			toHour = tonumber(toH:GetText()) or 23,
			enabled = true
		})
		LocalPlayer():Notify("Autoreply rule saved (Heimat hours).")
	end
end

function ix.cs.ui.BuildSpreadsheetUI(desktop, content)
	local C = ix.cs.theme.col
	local path = "/Documents/sheet1.dss"
	local grid = {rows = 12, cols = 8, cells = {}}
	local cells = {}

	local bar = content:Add("DPanel")
	bar:Dock(TOP)
	bar:SetTall(32)
	local pathE = bar:Add("DTextEntry")
	pathE:Dock(FILL)
	pathE:DockMargin(4, 4, 4, 4)
	pathE:SetText(path)
	local save = bar:Add("DButton")
	save:Dock(RIGHT)
	save:SetWide(64)
	save:DockMargin(2, 4, 4, 4)
	StyleBtn(save, "SAVE")
	local load = bar:Add("DButton")
	load:Dock(RIGHT)
	load:SetWide(64)
	load:DockMargin(2, 4, 2, 4)
	StyleBtn(load, "LOAD")

	local scroll = content:Add("DScrollPanel")
	scroll:Dock(FILL)
	scroll:DockMargin(4, 4, 4, 4)

	local function rebuild()
		scroll:Clear()
		cells = {}
		local tabOrder = {}

		for r = 0, (grid.rows or 12) - 1 do
			local row = scroll:Add("DPanel")
			row:Dock(TOP)
			row:SetTall(24)
			row:DockMargin(0, 0, 0, 1)
			row:SetPaintBackground(false)

			for c = 0, (grid.cols or 8) - 1 do
				local key = tostring(r) .. "," .. tostring(c)
				local e = row:Add("DTextEntry")
				e:Dock(LEFT)
				e:SetWide(72)
				e:DockMargin(0, 0, 1, 0)
				e:SetFont("ixCSSmall")
				e:SetText(tostring((grid.cells and grid.cells[key]) or ""))
				cells[key] = e
				tabOrder[#tabOrder + 1] = e
			end
		end

		ix.cs.ui.BindTabCycle(tabOrder)
	end

	desktop.appListeners = desktop.appListeners or {}
	desktop.appListeners.sheet_load = function(payload)
		if (payload.ok and payload.grid) then
			grid = payload.grid
			path = payload.path or path
			pathE:SetText(path)
			rebuild()
		end
	end

	save.DoClick = function()
		local nextCells = {}
		for key, e in pairs(cells) do
			local v = e:GetText()
			if (v != "") then nextCells[key] = v end
		end
		grid.cells = nextCells
		ix.cs.actions.App("sheet_save", {path = pathE:GetText(), grid = grid})
	end
	load.DoClick = function()
		ix.cs.actions.App("sheet_load", {path = pathE:GetText()})
	end

	rebuild()
	ix.cs.actions.App("sheet_load", {path = path})
end

function ix.cs.ui.BuildStorageUI(desktop, content)
	local C = ix.cs.theme.col
	local list = content:Add("DScrollPanel")
	list:Dock(FILL)
	list:DockMargin(8, 8, 8, 8)

	desktop.appListeners = desktop.appListeners or {}
	desktop.appListeners.storage_info = function(payload)
		if (!IsValid(list)) then return end
		list:Clear()
		local tip = list:Add("DLabel")
		tip:Dock(TOP)
		tip:SetFont("ixCSBody")
		tip:SetTextColor(C.textDark)
		tip:SetWrap(true)
		tip:SetAutoStretchVertical(true)
		tip:SetText("Storage volumes on this terminal. Insert/eject floppies from the tray.")
		tip:DockMargin(0, 0, 0, 8)

		for _, d in ipairs(payload.drives or {}) do
			local row = list:Add("DLabel")
			row:Dock(TOP)
			row:SetFont("ixCSMenu")
			row:SetTextColor(C.textDark)
			row:SetWrap(true)
			row:SetAutoStretchVertical(true)
			local free = math.max(0, (d.capacity or 0) - (d.used or 0))
			row:SetText(string.format("%s: %s\n  Used %s / %s  (%s free)%s",
				tostring(d.letter),
				tostring(d.label),
				ix.cs.FormatBytes and ix.cs.FormatBytes(d.used) or d.used,
				ix.cs.FormatBytes and ix.cs.FormatBytes(d.capacity) or d.capacity,
				ix.cs.FormatBytes and ix.cs.FormatBytes(free) or free,
				d.empty and "  [empty]" or ""))
			row:DockMargin(0, 0, 0, 10)
		end
	end

	ix.cs.actions.App("storage_info", {})
end

function ix.cs.ui.BuildPaintUI(desktop, content)
	local C = ix.cs.theme.col
	local w, h = 64, 64
	local pixels = select(1, ix.cs.image.Blank(w, h, 0))
	local palette = ix.cs.image.DEFAULT_PALETTE
	local brush = 7
	local path = "/Documents/image1.dsi"
	local revealY = h -- CRT reveal; h means fully shown

	local bar = content:Add("DPanel")
	bar:Dock(TOP)
	bar:SetTall(32)
	local pathE = bar:Add("DTextEntry")
	pathE:Dock(FILL)
	pathE:DockMargin(4, 4, 4, 4)
	pathE:SetText(path)

	local function tool(label, fn)
		local b = bar:Add("DButton")
		b:Dock(RIGHT)
		b:SetWide(56)
		b:DockMargin(2, 4, 2, 4)
		StyleBtn(b, label)
		b.DoClick = fn
		return b
	end

	tool("SAVE", function()
		local blob = ix.cs.image.Encode(pixels, w, h, palette)
		if (blob) then
			ix.cs.actions.App("paint_save", {path = pathE:GetText(), blob = blob})
		else
			LocalPlayer():Notify("Could not encode image.")
		end
	end)
	tool("LOAD", function()
		revealY = 0
		ix.cs.actions.App("paint_load", {path = pathE:GetText()})
	end)
	tool("NEW", function()
		ix.cs.actions.App("paint_new", {w = 64, h = 64})
	end)

	local pal = content:Add("DPanel")
	pal:Dock(BOTTOM)
	pal:SetTall(28)
	pal:DockMargin(4, 2, 4, 4)
	pal.Paint = function(_, pw, ph)
		local sw = pw / 16
		for i = 0, 15 do
			if (ix.cs.image.IsTransparent(i)) then
				ix.cs.image.DrawTransparentSwatch(i * sw, 0, sw, ph, 4)
			else
				local rgb = palette[i + 1] or {0, 0, 0}
				surface.SetDrawColor(rgb[1] or 0, rgb[2] or 0, rgb[3] or 0)
				surface.DrawRect(i * sw, 0, sw, ph)
			end
			if (brush == i) then
				surface.SetDrawColor(255, 255, 255)
				surface.DrawOutlinedRect(i * sw, 0, sw, ph)
			end
		end
	end
	pal.OnMousePressed = function(_, code)
		if (code != MOUSE_LEFT) then return end
		local x = pal:ScreenToLocal(gui.MouseX(), gui.MouseY())
		brush = math.Clamp(math.floor(x / (pal:GetWide() / 16)), 0, 15)
	end

	local canvas = content:Add("DPanel")
	canvas:Dock(FILL)
	canvas:DockMargin(8, 4, 8, 4)
	canvas:SetMouseInputEnabled(true)
	canvas.Paint = function(_, cw, ch)
		local scale = math.min(cw / w, ch / h)
		local ox = (cw - w * scale) * 0.5
		local oy = (ch - h * scale) * 0.5
		surface.SetDrawColor(30, 30, 30)
		surface.DrawRect(0, 0, cw, ch)

		local maxRow = math.min(h, revealY)

		for y = 0, maxRow - 1 do
			for x = 0, w - 1 do
				local idx = pixels[y * w + x + 1] or 0
				local px = ox + x * scale
				local py = oy + y * scale
				local ps = math.ceil(scale)

				if (ix.cs.image.IsTransparent(idx)) then
					ix.cs.image.DrawTransparentSwatch(px, py, ps, ps, math.max(2, math.floor(ps * 0.5)))
				else
					local rgb = palette[idx + 1] or {0, 0, 0}
					surface.SetDrawColor(rgb[1] or 0, rgb[2] or 0, rgb[3] or 0)
					surface.DrawRect(px, py, ps, ps)
				end
			end
		end

		if (revealY < h) then
			surface.SetDrawColor(200, 220, 180, 80)
			surface.DrawRect(ox, oy + revealY * scale, w * scale, 2)
		end
	end

	local function paintAt(mx, my)
		local cw, ch = canvas:GetSize()
		local scale = math.min(cw / w, ch / h)
		local ox = (cw - w * scale) * 0.5
		local oy = (ch - h * scale) * 0.5
		local x = math.floor((mx - ox) / scale)
		local y = math.floor((my - oy) / scale)
		if (x < 0 or y < 0 or x >= w or y >= h) then return end
		pixels[y * w + x + 1] = brush
	end

	canvas.OnMousePressed = function(_, code)
		if (code != MOUSE_LEFT) then return end
		canvas._painting = true
		local mx, my = canvas:CursorPos()
		paintAt(mx, my)
	end
	canvas.OnMouseReleased = function()
		canvas._painting = false
	end
	canvas.OnCursorMoved = function(_, mx, my)
		if (canvas._painting) then paintAt(mx, my) end
	end
	canvas.Think = function()
		if (revealY < h) then
			revealY = math.min(h, revealY + 2)
		end
	end

	desktop._paintState = {
		applyBlob = function(blob)
			local decoded = ix.cs.image.Decode(blob)
			if (!decoded) then return end
			w, h = decoded.w, decoded.h
			pixels = decoded.pixels
			palette = decoded.palette or palette
			revealY = h
		end,
		beginStream = function(meta)
			w, h = meta.w or 64, meta.h or 64
			pixels = select(1, ix.cs.image.Blank(w, h, 0))
			palette = meta.palette or palette
			revealY = 0
		end,
		band = function(meta)
			local y0 = meta.y or 0
			local rows = meta.rows or 0
			local slice = meta.pixels or {}
			local i = 1
			for row = 0, rows - 1 do
				for x = 0, w - 1 do
					pixels[(y0 + row) * w + x + 1] = slice[i] or 0
					i = i + 1
				end
			end
			revealY = math.max(revealY, y0 + rows)
		end
	}

	desktop.appListeners = desktop.appListeners or {}
	desktop.appListeners.paint_new = function(payload)
		if (payload.ok and payload.blob and desktop._paintState) then
			desktop._paintState.applyBlob(payload.blob)
		end
	end
	desktop.appListeners.paint_save = function(payload)
		if (payload.ok) then
			LocalPlayer():Notify("Saved " .. tostring(payload.path))
		end
	end
end

----------------------------------------------------------------
-- Email Server
----------------------------------------------------------------

function ix.cs.ui.BuildEmailServerUI(desktop, content)
	local C = ix.cs.theme.col
	local domainLabel = content:Add("DLabel")
	domainLabel:Dock(TOP)
	domainLabel:SetFont("ixCSTitle")
	domainLabel:SetTextColor(C.textDark)
	domainLabel:SetText("Email Server")
	domainLabel:SizeToContents()
	domainLabel:DockMargin(8, 8, 8, 2)

	local status = content:Add("DLabel")
	status:Dock(TOP)
	status:SetFont("ixCSSmall")
	status:SetTextColor(C.textDark)
	status:SetWrap(true)
	status:SetAutoStretchVertical(true)
	status:SetText("Loading…")
	status:DockMargin(8, 0, 8, 6)

	local tabs = content:Add("DPropertySheet")
	tabs:Dock(FILL)
	tabs:DockMargin(4, 0, 4, 4)

	-- Register
	local reg = vgui.Create("DScrollPanel")
	local fields = {}
	local function addField(placeholder, password)
		local e = reg:Add("DTextEntry")
		e:Dock(TOP)
		e:SetTall(26)
		e:DockMargin(8, 4, 8, 0)
		e:SetPlaceholderText(placeholder)
		if (password and e.SetPassword) then e:SetPassword(true) end
		fields[#fields + 1] = e
		return e
	end

	local userE = addField("Username (local part)")
	local passE = addField("Password", true)
	local desE = addField("Designation (or leave blank if using PKZ)")
	local pkzE = addField("PKZ (or leave blank if using designation)")
	local nickE = addField("Nickname (optional)")
	local deptE = addField("Department (optional)")
	local dispE = addField("Display name (optional)")
	ix.cs.ui.BindTabCycle({userE, passE, desE, pkzE, nickE, deptE, dispE})

	local regMsg = reg:Add("DLabel")
	regMsg:Dock(TOP)
	regMsg:SetFont("ixCSSmall")
	regMsg:SetTextColor(C.textDark)
	regMsg:SetText("")
	regMsg:DockMargin(8, 8, 8, 0)

	local regBtn = reg:Add("DButton")
	regBtn:Dock(TOP)
	regBtn:SetTall(30)
	regBtn:DockMargin(8, 8, 8, 8)
	StyleBtn(regBtn, "REGISTER ADDRESS")
	regBtn.DoClick = function()
		ix.cs.actions.App("mail_register", {
			username = userE:GetText(),
			password = passE:GetText(),
			designation = desE:GetText(),
			pkz = pkzE:GetText(),
			nickname = nickE:GetText(),
			department = deptE:GetText(),
			displayName = dispE:GetText()
		})
	end

	tabs:AddSheet("Register", reg, "icon16/user_add.png")

	-- Directory
	local dir = vgui.Create("DPanel")
	dir:SetPaintBackground(false)
	local searchBar = dir:Add("DPanel")
	searchBar:Dock(TOP)
	searchBar:SetTall(32)
	searchBar:DockMargin(4, 4, 4, 2)
	searchBar.Paint = nil
	local queryE = searchBar:Add("DTextEntry")
	queryE:Dock(FILL)
	queryE:DockMargin(0, 2, 4, 2)
	queryE:SetPlaceholderText("Search username, designation, PKZ, department…")
	local searchBtn = searchBar:Add("DButton")
	searchBtn:Dock(RIGHT)
	searchBtn:SetWide(72)
	searchBtn:DockMargin(0, 2, 0, 2)
	StyleBtn(searchBtn, "SEARCH")

	local dirList = dir:Add("DScrollPanel")
	dirList:Dock(FILL)
	dirList:DockMargin(4, 2, 4, 4)

	local function renderDirectory(rows, domain)
		if (!IsValid(dirList)) then return end
		dirList:Clear()
		local head = dirList:Add("DLabel")
		head:Dock(TOP)
		head:SetFont("ixCSSmall")
		head:SetTextColor(C.textDark)
		head:SetText(string.format("%d address(es) on @%s", #(rows or {}), tostring(domain or "?")))
		head:SizeToContents()
		head:DockMargin(4, 4, 4, 6)

		for _, row in ipairs(rows or {}) do
			local line = dirList:Add("DLabel")
			line:Dock(TOP)
			line:SetFont("ixCSBody")
			line:SetTextColor(C.textDark)
			line:SetWrap(true)
			line:SetAutoStretchVertical(true)
			line:SetText(string.format("%s\n  %s  |  %s  |  PKZ %s  |  %s",
				tostring(row.address or ""),
				tostring(row.displayName or row.username or ""),
				tostring((row.designation and row.designation != "") and row.designation or "-"),
				tostring((row.pkz and row.pkz != "") and row.pkz or "-"),
				tostring((row.department and row.department != "") and row.department or "-")
			))
			line:DockMargin(4, 0, 4, 6)
		end
	end

	searchBtn.DoClick = function()
		ix.cs.actions.App("mail_directory", {query = queryE:GetText()})
	end

	tabs:AddSheet("Directory", dir, "icon16/book_open.png")

	desktop.appListeners = desktop.appListeners or {}
	desktop.appListeners.mail_server_status = function(payload)
		if (!IsValid(status)) then return end
		if (payload.enabled) then
			status:SetText("Hosting mail for domain @" .. tostring(payload.domain or "?")
				.. "\nRegister addresses as user@" .. tostring(payload.domain or "DOMAIN") .. ".")
			status:SetTextColor(C.textDark)
		else
			status:SetText(tostring(payload.error or "Email Server is not enabled on this machine. Install Email Server and join a domain."))
			status:SetTextColor(C.accent)
		end
	end
	desktop.appListeners.mail_register = function(payload)
		if (!IsValid(regMsg)) then return end
		if (payload.ok and payload.account) then
			regMsg:SetTextColor(C.textDark)
			regMsg:SetText("Registered " .. tostring(payload.account.address))
			ix.cs.actions.App("mail_directory", {query = ""})
		else
			regMsg:SetTextColor(C.accent)
			regMsg:SetText(tostring(payload.error or "Registration failed."))
		end
	end
	desktop.appListeners.mail_directory = function(payload)
		if (!payload.ok) then
			if (IsValid(status)) then
				status:SetText(tostring(payload.error or "Directory unavailable."))
				status:SetTextColor(C.accent)
			end
			return
		end
		renderDirectory(payload.rows, payload.domain)
	end

	ix.cs.actions.App("mail_server_status", {})
	ix.cs.actions.App("mail_directory", {query = ""})
end

----------------------------------------------------------------
-- National Personnel Database Viewer
----------------------------------------------------------------

local NPD_SORT_OPTS = {
	{id = "name", label = "Name"},
	{id = "pay", label = "Pay / Period"},
	{id = "view", label = "View Access"},
	{id = "edit", label = "Edit Access"},
	{id = "charges", label = "Criminal Charges"},
	{id = "strikes", label = "Criminal Strikes"}
}

function ix.cs.ui.BuildNpdViewerUI(desktop, content)
	local C = ix.cs.theme.col
	local state = {
		page = 1,
		sort = "name",
		desc = false,
		query = "",
		profileId = nil
	}

	local root = content:Add("DPanel")
	root:Dock(FILL)
	root:SetPaintBackground(false)

	local listPane = root:Add("DPanel")
	listPane:Dock(FILL)
	listPane:SetPaintBackground(false)

	local detailPane = root:Add("DPanel")
	detailPane:Dock(FILL)
	detailPane:SetPaintBackground(false)
	detailPane:SetVisible(false)

	local tip = listPane:Add("DLabel")
	tip:Dock(TOP)
	tip:SetFont("ixCSSmall")
	tip:SetTextColor(C.textDark)
	tip:SetWrap(true)
	tip:SetAutoStretchVertical(true)
	tip:SetText("National Personnel Database — requires BNCD nation uplink. Index is cached locally for your clearance.")
	tip:DockMargin(8, 6, 8, 4)

	local bar = listPane:Add("DPanel")
	bar:Dock(TOP)
	bar:SetTall(30)
	bar:DockMargin(4, 0, 4, 2)
	bar.Paint = nil

	local queryE = bar:Add("DTextEntry")
	queryE:Dock(FILL)
	queryE:DockMargin(0, 2, 4, 2)
	queryE:SetPlaceholderText("Search name / PKZ / designation, nickname, department…")

	local searchBtn = bar:Add("DButton")
	searchBtn:Dock(RIGHT)
	searchBtn:SetWide(64)
	searchBtn:DockMargin(0, 2, 0, 2)
	StyleBtn(searchBtn, "GO")

	local refreshBtn = bar:Add("DButton")
	refreshBtn:Dock(RIGHT)
	refreshBtn:SetWide(84)
	refreshBtn:DockMargin(0, 2, 4, 2)
	StyleBtn(refreshBtn, "REFRESH")

	local orderBtn = bar:Add("DButton")
	orderBtn:Dock(RIGHT)
	orderBtn:SetWide(44)
	orderBtn:DockMargin(0, 2, 4, 2)
	StyleBtn(orderBtn, "ASC")

	local sortBox = bar:Add("DComboBox")
	sortBox:Dock(RIGHT)
	sortBox:SetWide(120)
	sortBox:DockMargin(0, 2, 4, 2)
	local function rebuildSortChoices(showPay)
		sortBox:Clear()
		local keep = state.sort or "name"

		if (!showPay and keep == "pay") then
			keep = "name"
			state.sort = "name"
		end

		for _, opt in ipairs(NPD_SORT_OPTS) do
			if (opt.id == "pay" and !showPay) then
				continue
			end

			sortBox:AddChoice(opt.label, opt.id, opt.id == keep)
		end
	end

	rebuildSortChoices(false)

	local function canSeePayColumn()
		local meta = ix.cs.npdClient and ix.cs.npdClient.GetMeta and ix.cs.npdClient.GetMeta()
		return meta and meta.canManagePayroll == true
	end

	local function rosterColumns(w, showPay)
		if (showPay) then
			return {
				{8, "Name"},
				{w * 0.38, "Pay"},
				{w * 0.50, "View"},
				{w * 0.58, "Edit"},
				{w * 0.68, "Charges"},
				{w * 0.82, "Strikes"}
			}
		end

		return {
			{8, "Name"},
			{w * 0.42, "View"},
			{w * 0.54, "Edit"},
			{w * 0.66, "Charges"},
			{w * 0.82, "Strikes"}
		}
	end

	local colHead = listPane:Add("DPanel")
	colHead:Dock(TOP)
	colHead:SetTall(22)
	colHead:DockMargin(4, 2, 4, 0)
	colHead.Paint = function(_, w, h)
		surface.SetDrawColor(C.faceDark)
		surface.DrawRect(0, 0, w, h)
		for _, c in ipairs(rosterColumns(w, canSeePayColumn())) do
			draw.SimpleText(c[2], "ixCSSmall", c[1], h * 0.5, C.textDark, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end

	local list = listPane:Add("DScrollPanel")
	list:Dock(FILL)
	list:DockMargin(4, 0, 4, 2)

	local pager = listPane:Add("DPanel")
	pager:Dock(BOTTOM)
	pager:SetTall(28)
	pager:DockMargin(4, 2, 4, 4)
	pager.Paint = nil
	local pageLbl = pager:Add("DLabel")
	pageLbl:Dock(FILL)
	pageLbl:SetFont("ixCSSmall")
	pageLbl:SetTextColor(C.textDark)
	pageLbl:SetText("")
	pageLbl:SetContentAlignment(5)
	local prevBtn = pager:Add("DButton")
	prevBtn:Dock(LEFT)
	prevBtn:SetWide(64)
	StyleBtn(prevBtn, "PREV")
	local nextBtn = pager:Add("DButton")
	nextBtn:Dock(RIGHT)
	nextBtn:SetWide(64)
	StyleBtn(nextBtn, "NEXT")

	local function openProfile(profileId)
		state.profileId = profileId
		ix.cs.actions.App("npd_open", {profileId = profileId})
	end

	local function invalidateListLayout()
		if (!IsValid(list)) then
			return
		end

		list:InvalidateLayout(true)

		local canvas = list.GetCanvas and list:GetCanvas()

		if (IsValid(canvas)) then
			canvas:InvalidateLayout(true)
		end

		if (IsValid(listPane)) then
			listPane:InvalidateLayout(true)
		end
	end

	local function applyLocalQuery()
		if (!IsValid(list) or !ix.cs.npdClient) then
			return
		end

		state.query = queryE:GetText()
		local _, sortId = sortBox:GetSelected()
		state.sort = sortId or state.sort or "name"

		local payload = ix.cs.npdClient.Query({
			query = state.query,
			sort = state.sort,
			desc = state.desc,
			page = state.page
		})

		if (payload.syncing) then
			tip:SetTextColor(C.textDark)
			local meta = ix.cs.npdClient.GetMeta and ix.cs.npdClient.GetMeta()
			tip:SetText((meta and (meta.status or meta.error)) or "Syncing NPD index for your clearance…")
			-- Keep the list empty while chunks stream (stale high-clearance rows must not linger).
			list:Clear()
			pageLbl:SetText("")
			invalidateListLayout()
			return
		end

		if (payload.error) then
			tip:SetTextColor(C.accent)
			tip:SetText(tostring(payload.error))
			list:Clear()
			pageLbl:SetText("")
			invalidateListLayout()
			return
		end

		if (!payload.synced) then
			tip:SetTextColor(C.textDark)
			tip:SetText("No local index yet — press REFRESH (requires BNCD uplink).")
			list:Clear()
			pageLbl:SetText("")
			invalidateListLayout()
			return
		end

		-- If the filtered roster shrank (e.g. clearance drop), never stay past the last page.
		if ((tonumber(state.page) or 1) > (tonumber(payload.pages) or 1)) then
			state.page = 1
			payload = ix.cs.npdClient.Query({
				query = state.query,
				sort = state.sort,
				desc = state.desc,
				page = 1
			})
		end

		local showPay = payload.canManagePayroll == true
		rebuildSortChoices(showPay)

		tip:SetTextColor(C.textDark)
		tip:SetText(string.format(
			"Cached index: %d visible (clearance %d)  |  Page %d / %d",
			payload.total or 0,
			payload.clearance or 0,
			payload.page or 1,
			payload.pages or 1
		))
		pageLbl:SetText(string.format("%d / %d", payload.page or 1, payload.pages or 1))
		state.page = payload.page or 1
		list:Clear()

		for _, row in ipairs(payload.rows or {}) do
			local btn = list:Add("DButton")
			btn:Dock(TOP)
			btn:SetTall(24)
			btn:DockMargin(0, 0, 0, 1)
			btn:SetText("")
			btn.Paint = function(s, w, h)
				if (s:IsHovered()) then
					surface.SetDrawColor(C.title)
					surface.DrawRect(0, 0, w, h)
				end
				local col = s:IsHovered() and C.titleText or C.textDark
				local cols = rosterColumns(w, showPay)
				local values

				if (showPay) then
					values = {
						tostring(row.name or ""),
						row.payPerPeriod != nil and tostring(row.payPerPeriod) or "—",
						tostring(row.viewAccessLevel or 0),
						tostring(row.editAccessLevel or 0),
						tostring(row.criminalCharges or 0),
						tostring(row.criminalStrikes or 0)
					}
				else
					values = {
						tostring(row.name or ""),
						tostring(row.viewAccessLevel or 0),
						tostring(row.editAccessLevel or 0),
						tostring(row.criminalCharges or 0),
						tostring(row.criminalStrikes or 0)
					}
				end

				for i, c in ipairs(cols) do
					draw.SimpleText(values[i] or "", "ixCSSmall", c[1], h * 0.5, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				end
			end
			btn.DoClick = function()
				openProfile(row.profileId)
			end
		end

		invalidateListLayout()
	end

	local function requestSync()
		state.page = 1
		tip:SetTextColor(C.textDark)
		tip:SetText("Refreshing NPD index for your clearance…")
		list:Clear()
		invalidateListLayout()
		ix.cs.actions.App("npd_sync", {})
	end

	orderBtn.DoClick = function()
		state.desc = !state.desc
		StyleBtn(orderBtn, state.desc and "DESC" or "ASC")
		state.page = 1
		applyLocalQuery()
	end

	searchBtn.DoClick = function()
		state.page = 1
		applyLocalQuery()
	end
	queryE.OnEnter = function()
		state.page = 1
		applyLocalQuery()
	end
	refreshBtn.DoClick = function()
		requestSync()
	end
	prevBtn.DoClick = function()
		state.page = math.max(1, state.page - 1)
		applyLocalQuery()
	end
	nextBtn.DoClick = function()
		local cur = ix.cs.npdClient and ix.cs.npdClient.Query({
			query = state.query,
			sort = state.sort,
			desc = state.desc,
			page = state.page
		})
		local maxPage = (cur and cur.pages) or 1
		state.page = math.min(maxPage, (tonumber(state.page) or 1) + 1)
		applyLocalQuery()
	end

	local function showList()
		listPane:SetVisible(true)
		detailPane:SetVisible(false)
		detailPane:Clear()
		applyLocalQuery()
	end

	local function renderProfile(payload)
		if (!payload.ok or !payload.profile) then
			if (IsValid(tip)) then
				tip:SetText(tostring(payload.error or "Unable to open profile."))
				tip:SetTextColor(C.accent)
			end
			return
		end

		local p = payload.profile
		listPane:SetVisible(false)
		detailPane:SetVisible(true)
		detailPane:Clear()

		local top = detailPane:Add("DPanel")
		top:Dock(TOP)
		top:SetTall(32)
		top:DockMargin(4, 4, 4, 2)
		top.Paint = nil
		local back = top:Add("DButton")
		back:Dock(LEFT)
		back:SetWide(72)
		StyleBtn(back, "BACK")
		back.DoClick = showList
		local title = top:Add("DLabel")
		title:Dock(FILL)
		title:SetFont("ixCSTitle")
		title:SetTextColor(C.textDark)
		title:SetText(tostring(p.name or "Profile"))
		title:DockMargin(8, 4, 4, 4)

		-- Symitar-style: vertical section nav on the left, page host on the right.
		local body = detailPane:Add("DPanel")
		body:Dock(FILL)
		body:DockMargin(4, 0, 4, 4)
		body:SetPaintBackground(false)

		local nav = body:Add("DPanel")
		nav:Dock(LEFT)
		nav:SetWide(152)
		nav:DockMargin(0, 0, 4, 0)
		nav.Paint = function(_, w, h)
			surface.SetDrawColor(C.faceDark)
			surface.DrawRect(0, 0, w, h)
			ix.cs.theme.DrawBevel(0, 0, w, h, true)
		end

		local pageHost = body:Add("DPanel")
		pageHost:Dock(FILL)
		pageHost:SetPaintBackground(false)

		local pages = {}
		local navBtns = {}
		local activePage = nil

		local function showPage(id)
			activePage = id

			for pid, pnl in pairs(pages) do
				if (IsValid(pnl)) then
					pnl:SetVisible(pid == id)
				end
			end

			for pid, btn in pairs(navBtns) do
				if (IsValid(btn)) then
					btn._npdActive = (pid == id)
				end
			end
		end

		local function addNav(id, label)
			local btn = nav:Add("DButton")
			btn:Dock(TOP)
			btn:SetTall(34)
			btn:DockMargin(3, 3, 3, 0)
			btn:SetText("")
			btn._npdActive = false
			btn.Paint = function(s, w, h)
				local active = s._npdActive
				local hovered = s:IsHovered()

				if (active) then
					surface.SetDrawColor(C.title)
					surface.DrawRect(0, 0, w, h)
				elseif (hovered) then
					surface.SetDrawColor(C.face)
					surface.DrawRect(0, 0, w, h)
				end

				local col = active and C.titleText or C.textDark
				draw.SimpleText(label, "ixCSSmall", 10, h * 0.5, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

				if (active) then
					surface.SetDrawColor(C.accent or C.title)
					surface.DrawRect(0, 0, 3, h)
				end
			end
			btn.DoClick = function()
				showPage(id)
			end
			navBtns[id] = btn

			local page = pageHost:Add("DPanel")
			page:Dock(FILL)
			page:SetPaintBackground(false)
			page:SetVisible(false)
			pages[id] = page

			return page
		end

		local function paintCard(_, w, h)
			surface.SetDrawColor(C.faceDark)
			surface.DrawRect(0, 0, w, h)
			ix.cs.theme.DrawBevel(0, 0, w, h, true)
		end

		local function addTextCard(parent, text, minH)
			local row = parent:Add("DPanel")
			row:Dock(TOP)
			row:SetTall(minH or 48)
			row:DockMargin(2, 0, 2, 4)
			row.Paint = paintCard

			local lbl = row:Add("DLabel")
			lbl:Dock(FILL)
			lbl:DockMargin(8, 6, 8, 6)
			lbl:SetFont("ixCSBody")
			lbl:SetTextColor(C.textDark)
			lbl:SetWrap(true)
			lbl:SetText(tostring(text or ""))

			-- Grow card to wrapped text once laid out.
			row.PerformLayout = function(s, w)
				local tw = math.max(40, w - 20)
				local _, th = lbl:GetContentSize()
				surface.SetFont("ixCSBody")
				local _, lineH = surface.GetTextSize("Ag")
				-- Approximate wrap height if GetContentSize is early.
				if ((th or 0) < 8) then
					th = lineH * math.max(1, math.ceil(#tostring(text or "") / math.max(1, tw / 7)))
				end
				s:SetTall(math.max(minH or 48, (th or lineH) + 16))
			end

			return row
		end

		--- Stable labeled field (label always above entry — order won't jump on rebuild).
		local function addLabeledField(parent, labelText, value, tall, multiline)
			local wrap = parent:Add("DPanel")
			wrap:Dock(TOP)
			wrap:DockMargin(8, 6, 8, 0)
			wrap:SetTall((tall or 26) + 18)
			wrap.Paint = nil

			local lbl = wrap:Add("DLabel")
			lbl:Dock(TOP)
			lbl:SetTall(16)
			lbl:SetFont("ixCSSmall")
			lbl:SetTextColor(C.textDark)
			lbl:SetText(tostring(labelText or ""))

			local entry = wrap:Add("DTextEntry")
			entry:Dock(FILL)
			entry:SetTall(tall or 26)
			entry:SetText(tostring(value or ""))

			if (multiline) then
				entry:SetMultiline(true)
			end

			return entry, wrap
		end

		--- Multiline notes/details: Enter inserts newlines; height grows with content up to maxTallFn().
		local function addExpandingMultiline(parent, labelText, maxChars, maxTallFn)
			local wrap = parent:Add("DPanel")
			wrap:Dock(TOP)
			wrap:DockMargin(8, 6, 8, 0)
			wrap:SetTall(66)
			wrap.Paint = nil

			local lbl = wrap:Add("DLabel")
			lbl:Dock(TOP)
			lbl:SetTall(16)
			lbl:SetFont("ixCSSmall")
			lbl:SetTextColor(C.textDark)
			lbl:SetText(tostring(labelText or ""))

			local entry = wrap:Add("DTextEntry")
			entry:Dock(FILL)
			entry:SetMultiline(true)
			entry:SetText("")
			entry:SetUpdateOnType(true)

			local function refreshHeight()
				local text = entry:GetValue() or ""
				local limit = math.max(1, tonumber(maxChars) or 10000)

				if (#text > limit) then
					text = string.sub(text, 1, limit)
					entry:SetText(text)
					entry:SetCaretPos(#text)
				end

				local maxH = isfunction(maxTallFn) and tonumber(maxTallFn()) or 220
				maxH = math.max(48, maxH or 220)

				surface.SetFont("DermaDefault")
				local _, lineH = surface.GetTextSize("Ag")
				lineH = math.max(14, lineH or 14)
				local availW = math.max(40, (wrap:GetWide() > 0 and wrap:GetWide() or 280) - 8)
				local totalLines = 0

				for _, line in ipairs(string.Explode("\n", text, false)) do
					local tw = surface.GetTextSize(line != "" and line or " ")
					totalLines = totalLines + math.max(1, math.ceil(tw / availW))
				end

				if (text == "") then
					totalLines = 2
				end

				local bodyH = math.Clamp((totalLines * lineH) + 10, 48, maxH)
				wrap:SetTall(18 + bodyH)
				parent:InvalidateLayout(true)
			end

			entry.OnValueChange = function()
				refreshHeight()
			end
			entry.OnChange = function()
				refreshHeight()
			end

			timer.Simple(0, refreshHeight)

			return entry, wrap, refreshHeight
		end

		--- BRAND tag chips + preset dropdown.
		local function addBrandTagPicker(parent, initialTags)
			local selected = ix.cs.npd.NormalizeTags(initialTags)
			local wrap = parent:Add("DPanel")
			wrap:Dock(TOP)
			wrap:DockMargin(8, 6, 8, 0)
			wrap:SetTall(72)
			wrap.Paint = nil

			local lbl = wrap:Add("DLabel")
			lbl:Dock(TOP)
			lbl:SetTall(16)
			lbl:SetFont("ixCSSmall")
			lbl:SetTextColor(C.textDark)
			lbl:SetText("Tags")

			local row = wrap:Add("DPanel")
			row:Dock(TOP)
			row:SetTall(24)
			row.Paint = nil

			local box = row:Add("DComboBox")
			box:Dock(FILL)
			box:DockMargin(0, 0, 4, 0)
			box:SetValue("Select tag…")

			for _, tag in ipairs((ix.cs.npd and ix.cs.npd.BRAND_TAGS) or {}) do
				box:AddChoice(tag)
			end

			local chips = wrap:Add("DPanel")
			chips:Dock(FILL)
			chips:DockMargin(0, 4, 0, 0)
			chips.Paint = nil

			local function rebuildChips()
				chips:Clear()
				local x = 0

				for i, tag in ipairs(selected) do
					local idx = i
					local chip = chips:Add("DButton")
					chip:SetText(tag .. " ×")
					chip:SizeToContentsX(10)
					chip:SetTall(20)
					chip:SetPos(x, 2)
					chip:SetTextColor(C.textDark)
					chip.Paint = function(s, w, h)
						surface.SetDrawColor(C.faceDark)
						surface.DrawRect(0, 0, w, h)
						ix.cs.theme.DrawBevel(0, 0, w, h, true)
					end
					chip.DoClick = function()
						table.remove(selected, idx)
						rebuildChips()
					end
					x = x + chip:GetWide() + 4
				end
			end

			local addBtn = row:Add("DButton")
			addBtn:Dock(RIGHT)
			addBtn:SetWide(52)
			StyleBtn(addBtn, "ADD")
			addBtn.DoClick = function()
				local text, data = box:GetSelected()
				local tag = string.Trim(tostring(data or text or box:GetValue() or ""))

				if (tag == "" or tag == "Select tag…") then
					return
				end

				local nextTags = {}

				for _, existing in ipairs(selected) do
					nextTags[#nextTags + 1] = existing
				end

				nextTags[#nextTags + 1] = tag
				nextTags = ix.cs.npd.NormalizeTags(nextTags)

				if (#nextTags == #selected) then
					return
				end

				selected = nextTags
				rebuildChips()
			end

			rebuildChips()

			return {
				GetTags = function()
					return ix.cs.npd.NormalizeTags(selected)
				end,
				Clear = function()
					selected = {}
					rebuildChips()
				end
			}
		end

		local function addLabeledCombo(parent, labelText, choices, selectedValue)
			local wrap = parent:Add("DPanel")
			wrap:Dock(TOP)
			wrap:DockMargin(8, 6, 8, 0)
			wrap:SetTall(44)
			wrap.Paint = nil

			local lbl = wrap:Add("DLabel")
			lbl:Dock(TOP)
			lbl:SetTall(16)
			lbl:SetFont("ixCSSmall")
			lbl:SetTextColor(C.textDark)
			lbl:SetText(tostring(labelText or ""))

			local box = wrap:Add("DComboBox")
			box:Dock(FILL)

			local selectedLabel = nil

			for _, choice in ipairs(choices or {}) do
				local label = istable(choice) and tostring(choice.label or choice[1] or "") or tostring(choice)
				local value = istable(choice) and (choice.value != nil and choice.value or choice[2]) or choice
				box:AddChoice(label, value)

				if (selectedValue != nil and value == selectedValue) then
					selectedLabel = label
				end
			end

			if (selectedLabel) then
				box:SetValue(selectedLabel)
			elseif (#(choices or {}) > 0) then
				local first = choices[1]
				box:SetValue(istable(first) and tostring(first.label or first[1] or "") or tostring(first))
			end

			return box, wrap
		end

		local function comboSelectedValue(box, fallback)
			local text, data = box:GetSelected()

			if (data != nil) then
				return data
			end

			local n = tonumber(text)

			if (n != nil) then
				return n
			end

			return fallback
		end

		--- Collapsible bottom drawer — when open, grows up to the search bar (hides the list).
		local function addExpandableForm(parent, collapsedLabel, expandedLabel, _formTall, buildForm)
			local SEARCH_RESERVE = 34
			local drawer = parent:Add("DPanel")
			drawer:Dock(BOTTOM)
			drawer:DockMargin(4, 0, 4, 4)
			drawer:SetTall(30)
			drawer._expanded = false
			drawer.Paint = function(_, w, h)
				surface.SetDrawColor(C.face)
				surface.DrawRect(0, 0, w, h)
				ix.cs.theme.DrawBevel(0, 0, w, h, false)
			end

			local toggle = drawer:Add("DButton")
			toggle:Dock(TOP)
			toggle:SetTall(28)
			toggle:DockMargin(2, 2, 2, 0)
			StyleBtn(toggle, collapsedLabel)

			local form = drawer:Add("DPanel")
			form:Dock(FILL)
			form:DockMargin(4, 4, 4, 4)
			form:SetVisible(false)
			form.Paint = nil

			local function targetTall()
				return math.max(180, (parent:GetTall() or 400) - SEARCH_RESERVE)
			end

			buildForm(form, targetTall)

			local function setExpanded(on)
				drawer._expanded = on == true
				form:SetVisible(drawer._expanded)
				drawer:SetTall(drawer._expanded and targetTall() or 30)
				StyleBtn(toggle, drawer._expanded and expandedLabel or collapsedLabel)
				drawer:InvalidateLayout(true)
				parent:InvalidateLayout(true)
			end

			toggle.DoClick = function()
				setExpanded(!drawer._expanded)
			end

			drawer.Think = function()
				if (!drawer._expanded) then
					return
				end

				local want = targetTall()

				if (math.abs(drawer:GetTall() - want) > 2) then
					drawer:SetTall(want)
				end
			end

			return drawer, form, setExpanded
		end

		----------------------------------------------------------------
		-- Basic Information (view + clearance-gated edit mode)
		----------------------------------------------------------------
		local basic = addNav("basic", "Basic Information")
		local basicScroll = basic:Add("DScrollPanel")
		basicScroll:Dock(FILL)
		basicScroll:DockMargin(4, 4, 4, 4)

		local nameLabel = tostring(p.nameFieldLabel or "Name")
		local akaList = {}

		for _, entry in ipairs(istable(p.aka) and p.aka or ((p.basic and p.basic.aka) or {})) do
			akaList[#akaList + 1] = tostring(entry)
		end

		local nickValue = tostring(p.nickname or "")
		local editingBasic = false

		local function akaText()
			if (#akaList == 0) then
				return "(none)"
			end

			local parts = {}

			for _, entry in ipairs(akaList) do
				if (nickValue != "" and string.lower(entry) == string.lower(nickValue)) then
					parts[#parts + 1] = entry .. " ★"
				else
					parts[#parts + 1] = entry
				end
			end

			return table.concat(parts, ", ")
		end

		local editingPayroll = false

		local function rebuildBasicView()
			basicScroll:Clear()

			if (editingPayroll and p.canManagePayroll) then
				local rateE = addLabeledField(basicScroll, "Pay rate (days)", tostring((tonumber(p.payRate) or 0) > 0 and p.payRate or ""), 26)
				local amountE = addLabeledField(basicScroll, "Pay amount (rationmarks per pay period)", tostring((tonumber(p.payPerPeriod) or 0) > 0 and p.payPerPeriod or ""), 26)
				local bonusE = addLabeledField(basicScroll, "Next paycheck bonus (rationmarks)", tostring((tonumber(p.nextBonus) or 0) > 0 and p.nextBonus or ""), 26)

				local hist = basicScroll:Add("DLabel")
				hist:Dock(TOP)
				hist:DockMargin(8, 10, 8, 4)
				hist:SetFont("ixCSSmall")
				hist:SetTextColor(C.textDark)
				hist:SetWrap(true)
				hist:SetAutoStretchVertical(true)
				hist:SetText(string.format(
					"Last paid: %s\nTime until next check: %s\nPay frequency: %s",
					tostring(p.lastPaid or "Never"),
					tostring(p.timeUntilNextCheck or "—"),
					tostring(p.payFrequency or "—")
				))

				local btnRow = basicScroll:Add("DPanel")
				btnRow:Dock(TOP)
				btnRow:SetTall(34)
				btnRow:DockMargin(8, 10, 8, 8)
				btnRow.Paint = nil

				local cancelBtn = btnRow:Add("DButton")
				cancelBtn:Dock(LEFT)
				cancelBtn:SetWide(90)
				StyleBtn(cancelBtn, "CANCEL")
				cancelBtn.DoClick = function()
					editingPayroll = false
					rebuildBasicView()
				end

				local saveBtn = btnRow:Add("DButton")
				saveBtn:Dock(RIGHT)
				saveBtn:SetWide(120)
				StyleBtn(saveBtn, "SAVE PAYROLL")
				saveBtn.DoClick = function()
					local bonusText = string.Trim(bonusE:GetText() or "")
					ix.cs.actions.App("npd_set_payroll", {
						profileId = p.profileId,
						payRate = tonumber(rateE:GetText()) or 0,
						payAmount = tonumber(amountE:GetText()) or 0,
						nextBonus = bonusText == "" and 0 or (tonumber(bonusText) or 0)
					})
				end

				return
			end

			if (!editingBasic) then
				local canSeePay = p.payPerPeriod != nil or p.isSelf == true
				local payPerPeriod = p.payPerPeriod != nil and tostring(p.payPerPeriod) or (p.isSelf and "0" or "(restricted)")
				local payFrequency = tostring(p.payFrequency or "—")
				local bonuses = p.bonusesAwaiting != nil and tostring(p.bonusesAwaiting) or (p.isSelf and "0" or "(restricted)")
				local nextBonusVal = tonumber(p.nextBonus)
				local nextBonusText

				if (nextBonusVal != nil) then
					nextBonusText = nextBonusVal > 0 and tostring(nextBonusVal) or "(none)"
				elseif (p.isSelf) then
					nextBonusText = "(none)"
				else
					nextBonusText = "(restricted)"
				end

				local lastPaid = tostring(p.lastPaid or "Never")
				local untilNext = tostring(p.timeUntilNextCheck or "—")

				if (p.payrollOnly) then
					addTextCard(basicScroll, string.format(
						"%s: %s\nPay Per Period: %s\nPay Frequency: %s\nBonuses Awaiting Collection: %s\nLast Paid: %s\nTime Until Next Check: %s\nPay Rate (days): %s\nNext Paycheck Bonus: %s",
						nameLabel,
						tostring(p.name or ""),
						payPerPeriod,
						payFrequency,
						bonuses,
						lastPaid,
						untilNext,
						tostring(p.payRate or 0),
						nextBonusText
					), 160)

					local warn = basicScroll:Add("DLabel")
					warn:Dock(TOP)
					warn:DockMargin(8, 12, 8, 8)
					warn:SetFont("ixCSBody")
					warn:SetTextColor(C.accent or Color(180, 40, 40))
					warn:SetWrap(true)
					warn:SetAutoStretchVertical(true)
					warn:SetText("CONSPIRACY IS A SERIOUS OFFENSE. AUTHORIZED ACCESS ONLY.")
				elseif (p.isSelf) then
					-- Own dossier always surfaces pay + next bonus, even without payroll manage rights.
					local lines = {
						string.format("%s: %s", nameLabel, tostring(p.name or "")),
						"Nickname: " .. (nickValue != "" and nickValue or "(none)"),
						"AKA: " .. akaText(),
						"Department: " .. tostring(p.department or ""),
						"Pay Per Period: " .. payPerPeriod,
						"Next Paycheck Bonus: " .. nextBonusText
					}

					if (!p.selfViewOnly) then
						lines[#lines + 1] = "Pay Frequency: " .. payFrequency
						lines[#lines + 1] = "Bonuses Awaiting Collection: " .. bonuses
						lines[#lines + 1] = "Last Paid: " .. lastPaid
						lines[#lines + 1] = "Time Until Next Check: " .. untilNext
						lines[#lines + 1] = "View Access: " .. tostring(p.viewAccessLevel or 0)
						lines[#lines + 1] = "Edit Access: " .. tostring(p.editAccessLevel or 0)
						lines[#lines + 1] = "Criminal Charges: " .. tostring(p.criminalCharges or 0)
						lines[#lines + 1] = "Criminal Strikes: " .. tostring(p.criminalStrikes or 0)
						lines[#lines + 1] = "Occupation: " .. tostring((p.basic and p.basic.occupation) or "")
						lines[#lines + 1] = "Notes: " .. tostring((p.basic and p.basic.notes) or "")
						lines[#lines + 1] = "UAID: " .. tostring(p.uaid or "—")
						lines[#lines + 1] = "Linked Chess: " .. ((p.linkedChessName and p.linkedChessName != "") and tostring(p.linkedChessName) or "(none)")
						lines[#lines + 1] = "Chess ELO: " .. (p.linkedElo != nil and tostring(p.linkedElo) or "—")
					else
						lines[#lines + 1] = "Occupation: " .. tostring((p.basic and p.basic.occupation) or "")
						lines[#lines + 1] = "Notes: " .. tostring((p.basic and p.basic.notes) or "")
						lines[#lines + 1] = "UAID: " .. tostring(p.uaid or "—")
					end

					addTextCard(basicScroll, table.concat(lines, "\n"), p.selfViewOnly and 140 or 260)
				else
					local payBlock = ""

					if (canSeePay and p.payPerPeriod != nil) then
						payBlock = string.format(
							"\nPay Per Period: %s\nPay Frequency: %s\nBonuses Awaiting Collection: %s\nNext Paycheck Bonus: %s\nLast Paid: %s\nTime Until Next Check: %s",
							payPerPeriod,
							payFrequency,
							bonuses,
							nextBonusText,
							lastPaid,
							untilNext
						)
					end

					addTextCard(basicScroll, string.format(
						"%s: %s\nNickname: %s\nAKA: %s\nDepartment: %s%s\nView Access: %s\nEdit Access: %s\nCriminal Charges: %s\nCriminal Strikes: %s\nOccupation: %s\nNotes: %s\nUAID: %s\nLinked Chess: %s\nChess ELO: %s",
						nameLabel,
						tostring(p.name or ""),
						nickValue != "" and nickValue or "(none)",
						akaText(),
						tostring(p.department or ""),
						payBlock,
						tostring(p.viewAccessLevel or 0),
						tostring(p.editAccessLevel or 0),
						tostring(p.criminalCharges or 0),
						tostring(p.criminalStrikes or 0),
						tostring((p.basic and p.basic.occupation) or ""),
						tostring((p.basic and p.basic.notes) or ""),
						tostring(p.uaid or "—"),
						(p.linkedChessName and p.linkedChessName != "") and tostring(p.linkedChessName) or "(none)",
						p.linkedElo != nil and tostring(p.linkedElo) or "—"
					), 260)
				end

				if (p.canEdit) then
					local editBtn = basicScroll:Add("DButton")
					editBtn:Dock(TOP)
					editBtn:SetTall(30)
					editBtn:DockMargin(4, 8, 4, 4)
					StyleBtn(editBtn, "EDIT")
					editBtn.DoClick = function()
						editingBasic = true
						rebuildBasicView()
					end
				end

				if (p.canManagePayroll) then
					local payBtn = basicScroll:Add("DButton")
					payBtn:Dock(TOP)
					payBtn:SetTall(30)
					payBtn:DockMargin(4, 4, 4, 4)
					StyleBtn(payBtn, "PAYROLL MANAGEMENT")
					payBtn.DoClick = function()
						editingPayroll = true
						rebuildBasicView()
					end
				end

				return
			end

			local function labeledEntry(placeholder, value, tall)
				local lbl = basicScroll:Add("DLabel")
				lbl:Dock(TOP)
				lbl:DockMargin(8, 8, 8, 0)
				lbl:SetFont("ixCSSmall")
				lbl:SetTextColor(C.textDark)
				lbl:SetText(placeholder)
				lbl:SizeToContents()

				local entry = basicScroll:Add("DTextEntry")
				entry:Dock(TOP)
				entry:SetTall(tall or 26)
				entry:DockMargin(8, 2, 8, 0)
				entry:SetText(tostring(value or ""))
				return entry
			end

			local notesMax = (ix.cs.npd and ix.cs.npd.BASIC_NOTES_MAX) or 2000
			local nameE = labeledEntry(nameLabel, p.name)
			local deptE = labeledEntry("Department", p.department)
			local occE = labeledEntry("Occupation", (p.basic and p.basic.occupation) or "")
			local notesE = labeledEntry("Notes", string.sub(tostring((p.basic and p.basic.notes) or ""), 1, notesMax), 64)
			notesE:SetMultiline(true)
			notesE:SetUpdateOnType(true)
			notesE.AllowInput = function(_, char)
				if (char == nil or char == "") then
					return
				end

				-- Block growth past the basic-notes cap.
				if (#(notesE:GetValue() or "") >= notesMax) then
					return true
				end
			end
			notesE.OnValueChange = function(this, value)
				if (isstring(value) and #value > notesMax) then
					this:SetText(string.sub(value, 1, notesMax))
					this:SetCaretPos(notesMax)
				end
			end

			local akaLbl = basicScroll:Add("DLabel")
			akaLbl:Dock(TOP)
			akaLbl:DockMargin(8, 10, 8, 0)
			akaLbl:SetFont("ixCSSmall")
			akaLbl:SetTextColor(C.textDark)
			akaLbl:SetText("AKA (set one as Nickname ★)")
			akaLbl:SizeToContents()

			local akaHost = basicScroll:Add("DPanel")
			akaHost:Dock(TOP)
			akaHost:DockMargin(8, 4, 8, 0)
			akaHost:SetTall(8)
			akaHost.Paint = nil

			local function refreshAkaHost()
				akaHost:Clear()

				for i, entry in ipairs(akaList) do
					local row = akaHost:Add("DPanel")
					row:Dock(TOP)
					row:SetTall(28)
					row:DockMargin(0, 0, 0, 2)
					row.Paint = function(_, w, h)
						surface.SetDrawColor(C.faceDark)
						surface.DrawRect(0, 0, w, h)
					end

					local isNick = nickValue != "" and string.lower(entry) == string.lower(nickValue)
					local txt = row:Add("DLabel")
					txt:Dock(FILL)
					txt:DockMargin(6, 0, 4, 0)
					txt:SetFont("ixCSBody")
					txt:SetTextColor(C.textDark)
					txt:SetText((isNick and "★ " or "") .. entry)

					local rm = row:Add("DButton")
					rm:Dock(RIGHT)
					rm:SetWide(56)
					rm:DockMargin(2, 2, 2, 2)
					StyleBtn(rm, "DEL")
					rm.DoClick = function()
						if (string.lower(tostring(akaList[i] or "")) == string.lower(nickValue)) then
							nickValue = ""
						end

						table.remove(akaList, i)
						refreshAkaHost()
					end

					local setNick = row:Add("DButton")
					setNick:Dock(RIGHT)
					setNick:SetWide(72)
					setNick:DockMargin(2, 2, 0, 2)
					StyleBtn(setNick, isNick and "NICK" or "SET NICK")
					setNick.DoClick = function()
						nickValue = entry
						refreshAkaHost()
					end
				end

				akaHost:SetTall(math.max(8, #akaList * 30))
			end

			refreshAkaHost()

			local addRow = basicScroll:Add("DPanel")
			addRow:Dock(TOP)
			addRow:SetTall(30)
			addRow:DockMargin(8, 4, 8, 0)
			addRow.Paint = nil

			local akaE = addRow:Add("DTextEntry")
			akaE:Dock(FILL)
			akaE:DockMargin(0, 2, 4, 2)
			akaE:SetPlaceholderText("Add AKA…")

			local addAka = addRow:Add("DButton")
			addAka:Dock(RIGHT)
			addAka:SetWide(64)
			addAka:DockMargin(0, 2, 0, 2)
			StyleBtn(addAka, "ADD")
			addAka.DoClick = function()
				local value = string.Trim(akaE:GetText() or "")

				if (value == "") then
					return
				end

				local key = string.lower(value)

				for _, entry in ipairs(akaList) do
					if (string.lower(entry) == key) then
						akaE:SetText("")
						return
					end
				end

				akaList[#akaList + 1] = string.sub(value, 1, 64)
				akaE:SetText("")
				refreshAkaHost()
			end

			local btnRow = basicScroll:Add("DPanel")
			btnRow:Dock(TOP)
			btnRow:SetTall(34)
			btnRow:DockMargin(8, 10, 8, 8)
			btnRow.Paint = nil

			local cancelBtn = btnRow:Add("DButton")
			cancelBtn:Dock(LEFT)
			cancelBtn:SetWide(90)
			StyleBtn(cancelBtn, "CANCEL")
			cancelBtn.DoClick = function()
				editingBasic = false
				akaList = {}

				for _, entry in ipairs(istable(p.aka) and p.aka or {}) do
					akaList[#akaList + 1] = tostring(entry)
				end

				nickValue = tostring(p.nickname or "")
				rebuildBasicView()
			end

			local saveBtn = btnRow:Add("DButton")
			saveBtn:Dock(RIGHT)
			saveBtn:SetWide(90)
			StyleBtn(saveBtn, "SAVE")
			saveBtn.DoClick = function()
				local trimmedAka = {}

				for _, entry in ipairs(akaList) do
					local value = string.sub(string.Trim(tostring(entry or "")), 1, 64)

					if (value != "") then
						trimmedAka[#trimmedAka + 1] = value
					end

					if (#trimmedAka >= 32) then
						break
					end
				end

				ix.cs.actions.App("npd_update_basic", {
					profileId = p.profileId,
					name = string.sub(tostring(nameE:GetText() or ""), 1, 128),
					department = string.sub(tostring(deptE:GetText() or ""), 1, 96),
					occupation = string.sub(tostring(occE:GetText() or ""), 1, 160),
					notes = string.sub(tostring(notesE:GetText() or ""), 1, notesMax),
					aka = trimmedAka,
					nickname = string.sub(tostring(nickValue or ""), 1, 64)
				})
			end
		end

		rebuildBasicView()

		----------------------------------------------------------------
		-- B.R.A.N.D. (hidden on clearance-0 self-view)
		----------------------------------------------------------------
		local criminalEntries = payload.criminal or {}
		state.brand = state.brand or {openFolders = {}, openEntries = {}}
		state.brand.entries = criminalEntries
		state.brand.profileId = p.profileId
		state.brand.canEdit = p.canEdit == true
		state.brand.opClearance = tonumber(p.operatorClearance) or 0

		if (!p.selfViewOnly and !p.payrollOnly) then
		local crim = addNav("criminal", "B.R.A.N.D.")
		local crimSearch = crim:Add("DTextEntry")
		crimSearch:Dock(TOP)
		crimSearch:SetTall(26)
		crimSearch:DockMargin(4, 4, 4, 2)
		crimSearch:SetPlaceholderText("Search B.R.A.N.D.…")

		local crimList = crim:Add("DScrollPanel")
		crimList:Dock(FILL)
		crimList:DockMargin(4, 0, 4, 4)

		local brandFormScroll, brandFormTargetTall, brandSetExpanded

		local function brandEmptyText()
			local clr = state.brand.opClearance or 0

			if (clr >= 4) then
				return "No viewable entries within the Behavioral Record of Anomalies and Neural Deviations for your clearance level relevant to this UAID."
			end

			return "No viewable entries within the Behavioral Record of Anomalies and Noncompliant Dissidence for your clearance level relevant to this UAID."
		end

		local function brandTierChoices()
			local out = {}
			local lo = tonumber(ix.cs.npd.BRAND_TIER_MIN) or -1
			local hi = tonumber(ix.cs.npd.BRAND_TIER_MAX) or 4

			-- 0 first, then Commendation (-1) below it, then crime tiers 1+.
			if (lo <= 0 and hi >= 0) then
				out[#out + 1] = {label = "0", value = 0}
			end

			if (lo <= -1) then
				out[#out + 1] = {label = "Commendation (-1)", value = -1}
			end

			for t = 1, hi do
				out[#out + 1] = {label = tostring(t), value = t}
			end

			return out
		end

		local function brandEnctChoices()
			local out = {}
			local maxClr = math.Clamp(state.brand.opClearance or 0, 0, ix.cs.npd.MAX_CLEARANCE or 6)

			for c = 0, maxClr do
				out[#out + 1] = {label = "ENCT" .. tostring(c), value = c}
			end

			return out
		end

		local function buildBrandTree(entries)
			local root = {folders = {}, entries = {}, path = ""}

			for _, e in ipairs(entries) do
				local segs = ix.cs.npd.FolderSegments(e.folder)
				local node = root

				for _, seg in ipairs(segs) do
					if (!node.folders[seg]) then
						local path = (node.path == "" and seg) or (node.path .. "/" .. seg)
						node.folders[seg] = {name = seg, path = path, folders = {}, entries = {}}
					end

					node = node.folders[seg]
				end

				node.entries[#node.entries + 1] = e
			end

			return root
		end

		local function entryMatches(e, filter)
			if (filter == "") then
				return true
			end

			local tagText = ix.cs.npd.FormatTags(e.tags or e.family)
			local blob = string.lower(table.concat({
				tostring(e.title or ""),
				tagText,
				tostring(e.notes or ""),
				tostring(e.tier or ""),
				tostring(e.folder or ""),
				"enct" .. tostring(e.clearanceLevel or 0)
			}, " "))

			return string.find(blob, filter, 1, true) != nil
		end

		local function fillBrandForm(scroll, targetTall, entry, onSave)
			scroll:Clear()
			local titleE = addLabeledField(scroll, "B.R.A.N.D. Entry Title", entry and entry.title or "", 26)
			local folderE = addLabeledField(scroll, "Folder (use / for subfolders)", entry and entry.folder or "", 26)
			local tagPicker = addBrandTagPicker(scroll, entry and entry.tags or {})
			local tierBox = addLabeledCombo(scroll, "Infraction Tier", brandTierChoices(), entry and tonumber(entry.tier) or 0)
			local clrBox = addLabeledCombo(scroll, "Classification (view)", brandEnctChoices(), entry and tonumber(entry.clearanceLevel) or 0)
			local notesMax = (ix.cs.npd and ix.cs.npd.ENTRY_NOTES_MAX) or 10000
			local notesE = addExpandingMultiline(scroll, "Notes (Enter for new line)", notesMax, function()
				return math.max(80, (isfunction(targetTall) and targetTall() or 280) - 260)
			end)

			if (entry and entry.notes) then
				notesE:SetText(tostring(entry.notes))
			end

			local saveBtn = scroll:Add("DButton")
			saveBtn:Dock(TOP)
			saveBtn:SetTall(30)
			saveBtn:DockMargin(8, 10, 8, 8)
			StyleBtn(saveBtn, entry and "SAVE ENTRY" or "ADD ENTRY")
			saveBtn.DoClick = function()
				onSave({
					title = titleE:GetText(),
					folder = folderE:GetText(),
					tags = tagPicker.GetTags(),
					tier = comboSelectedValue(tierBox, 0),
					clearanceLevel = comboSelectedValue(clrBox, 0),
					notes = string.sub(notesE:GetText() or "", 1, notesMax)
				})
			end
		end

		local function rebuildCriminal(filter)
			crimList:Clear()
			filter = string.lower(string.Trim(tostring(filter or "")))
			local matched = {}

			for _, e in ipairs(criminalEntries) do
				if (entryMatches(e, filter)) then
					matched[#matched + 1] = e
				end
			end

			local function renderEntry(parent, e, indent)
				local id = tostring(e.id or "")
				local open = state.brand.openEntries[id] == true
				local tagText = ix.cs.npd.FormatTags(e.tags or e.family)
				local head = parent:Add("DButton")
				head:Dock(TOP)
				head:SetTall(28)
				head:DockMargin(4 + indent, 0, 4, 2)
				head:SetText("")
				head.Paint = function(s, w, h)
					surface.SetDrawColor(C.faceDark)
					surface.DrawRect(0, 0, w, h)

					if (s:IsHovered() or open) then
						surface.SetDrawColor(C.title)
						surface.DrawOutlinedRect(0, 0, w, h)
					end

					local col = s:IsHovered() and C.titleText or C.textDark
					local tierNum = tonumber(e.tier) or 0
					local tierLabel = (tierNum == -1) and "T-1★" or string.format("T%d", tierNum)
					local summary = string.format("%s  %s  ENCT%d%s  %s",
						open and "▾" or "▸",
						tierLabel,
						tonumber(e.clearanceLevel) or 0,
						tagText != "" and ("  [" .. tagText .. "]") or "",
						tostring(e.title or "Untitled")
					)
					draw.SimpleText(summary, "ixCSSmall", 8, h * 0.5, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				end
				head.DoClick = function()
					state.brand.openEntries[id] = !open

					if (state.brand.openEntries[id] and e.notes == nil and e.hasNotes != false) then
						ix.cs.actions.App("npd_get_criminal", {
							profileId = p.profileId,
							entryId = id
						})
					end

					rebuildCriminal(crimSearch:GetText())
				end

				if (!open) then
					return
				end

				local body = parent:Add("DPanel")
				body:Dock(TOP)
				body:DockMargin(4 + indent, 0, 4, 6)
				body:SetTall(p.canEdit and 120 or 72)
				body.Paint = function(_, w, h)
					surface.SetDrawColor(C.face)
					surface.DrawRect(0, 0, w, h)
					ix.cs.theme.DrawBevel(0, 0, w, h, true)
				end

				local notesLbl = body:Add("DLabel")
				notesLbl:Dock(FILL)
				notesLbl:DockMargin(8, 6, 8, p.canEdit and 34 or 6)
				notesLbl:SetFont("ixCSBody")
				notesLbl:SetTextColor(C.textDark)
				notesLbl:SetWrap(true)

				if (e.notes != nil) then
					notesLbl:SetText((e.notes != "" and e.notes) or "(No notes.)")
				elseif (e.hasNotes == false) then
					notesLbl:SetText("(No notes.)")
				else
					notesLbl:SetText("Loading notes…")
				end

				if (p.canEdit) then
					local editBtn = body:Add("DButton")
					editBtn:Dock(BOTTOM)
					editBtn:SetTall(26)
					editBtn:DockMargin(8, 0, 8, 6)
					StyleBtn(editBtn, "EDIT ENTRY")
					editBtn.DoClick = function()
						local function openEditor(full)
							if (!IsValid(brandFormScroll)) then
								return
							end

							state.brand.editingId = tostring(full.id or id)
							fillBrandForm(brandFormScroll, brandFormTargetTall, full, function(fields)
								fields.profileId = p.profileId
								fields.entryId = state.brand.editingId
								ix.cs.actions.App("npd_update_criminal", fields)
							end)
						end

						if (e.notes != nil) then
							openEditor(e)
						else
							state.brand.pendingEditId = id
							ix.cs.actions.App("npd_get_criminal", {
								profileId = p.profileId,
								entryId = id
							})
						end
					end
				end
			end

			local function renderNode(parent, node, indent)
				local names = {}

				for name in pairs(node.folders or {}) do
					names[#names + 1] = name
				end

				table.sort(names)

				for _, name in ipairs(names) do
					local child = node.folders[name]
					local path = child.path or name
					local open = state.brand.openFolders[path] == true
					local folderBtn = parent:Add("DButton")
					folderBtn:Dock(TOP)
					folderBtn:SetTall(26)
					folderBtn:DockMargin(4 + indent, 0, 4, 2)
					folderBtn:SetText("")
					folderBtn.Paint = function(s, w, h)
						surface.SetDrawColor(C.face)
						surface.DrawRect(0, 0, w, h)
						local col = s:IsHovered() and C.titleText or C.textDark
						draw.SimpleText((open and "▾ " or "▸ ") .. name, "ixCSSmall", 8, h * 0.5, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					end
					folderBtn.DoClick = function()
						state.brand.openFolders[path] = !open
						rebuildCriminal(crimSearch:GetText())
					end

					if (open) then
						renderNode(parent, child, indent + 14)
					end
				end

				for _, e in ipairs(node.entries or {}) do
					renderEntry(parent, e, indent)
				end
			end

			if (#matched == 0) then
				local empty = crimList:Add("DLabel")
				empty:Dock(TOP)
				empty:SetFont("ixCSBody")
				empty:SetTextColor(C.textDark)
				empty:SetWrap(true)
				empty:SetAutoStretchVertical(true)
				empty:SetText(#criminalEntries == 0 and brandEmptyText() or "No matches.")
				empty:DockMargin(8, 8, 8, 8)
			else
				renderNode(crimList, buildBrandTree(matched), 0)
			end
		end

		state.brand.rebuild = rebuildCriminal
		state.brand.search = crimSearch
		state.brand.openEditor = function(full)
			if (!IsValid(brandFormScroll) or !full) then
				return
			end

			if (brandSetExpanded) then
				brandSetExpanded(true)
			end

			state.brand.editingId = tostring(full.id or "")
			fillBrandForm(brandFormScroll, brandFormTargetTall, full, function(fields)
				fields.profileId = p.profileId
				fields.entryId = state.brand.editingId
				ix.cs.actions.App("npd_update_criminal", fields)
			end)
		end

		crimSearch.OnChange = function(s)
			rebuildCriminal(s:GetText())
		end
		rebuildCriminal("")

		if (p.canEdit) then
			local _, _, setExpanded = addExpandableForm(crim, "ADD ENTRY ▾", "HIDE ADD ENTRY ▴", 280, function(form, targetTall)
				local scroll = form:Add("DScrollPanel")
				scroll:Dock(FILL)
				brandFormScroll = scroll
				brandFormTargetTall = targetTall

				fillBrandForm(scroll, targetTall, nil, function(fields)
					fields.profileId = p.profileId
					state.brand.editingId = nil
					ix.cs.actions.App("npd_add_criminal", fields)
				end)
			end)
			brandSetExpanded = setExpanded
		end
		end -- !selfViewOnly criminal

		----------------------------------------------------------------
		-- Access Log + Settings (hidden on clearance-0 / payroll-only)
		----------------------------------------------------------------
		if (!p.selfViewOnly and !p.payrollOnly) then
		local logPane = addNav("log", "Access Log")
		local opClr = tonumber(p.operatorClearance) or 0
		local hintParts = {}

		if (opClr >= 4) then
			hintParts[#hintParts + 1] = "ENCT-4 may see and click to redact names."
		end

		if (opClr >= 5) then
			hintParts[#hintParts + 1] = "ENCT-5 may delete access logs."
		end

		if (#hintParts > 0) then
			local logHint = logPane:Add("DLabel")
			logHint:Dock(TOP)
			logHint:SetFont("ixCSSmall")
			logHint:SetTextColor(C.textDark)
			logHint:SetWrap(true)
			logHint:SetAutoStretchVertical(true)
			logHint:SetText(table.concat(hintParts, " "))
			logHint:DockMargin(8, 6, 8, 4)
		end

		local logSearch = logPane:Add("DTextEntry")
		logSearch:Dock(TOP)
		logSearch:SetTall(26)
		logSearch:DockMargin(4, 4, 4, 2)
		logSearch:SetPlaceholderText("Search access log…")

		local logList = logPane:Add("DScrollPanel")
		logList:Dock(FILL)
		logList:DockMargin(4, 0, 4, 4)

		local logEntries = payload.log or {}

		local function formatLogTime(entry)
			if (istable(entry)) then
				if (isstring(entry.createdHeimat) and entry.createdHeimat != "" and entry.createdHeimat != "?") then
					return entry.createdHeimat
				end

				if (ix.cs.npd and ix.cs.npd.FormatHeimatStamp) then
					return ix.cs.npd.FormatHeimatStamp(entry.heimatJson, entry.createdAt)
				end

				entry = entry.createdAt
			end

			-- Last resort — should rarely hit once ix.date is synced.
			local ts = tonumber(entry) or 0
			if (ts <= 0) then return "?" end
			return os.date("%Y-%m-%d %H:%M", ts) or tostring(ts)
		end

		local REDACTED_COL = Color(200, 40, 40)

		local function rebuildLogList(filter)
			logList:Clear()
			filter = string.lower(string.Trim(tostring(filter or "")))
			local shown = 0

			for _, e in ipairs(logEntries) do
				local blob = string.lower(table.concat({
					tostring(e.actor or ""),
					tostring(e.actorTrue or ""),
					tostring(e.action or ""),
					tostring(e.detail or ""),
					formatLogTime(e)
				}, " "))

				if (filter != "" and !string.find(blob, filter, 1, true)) then
					continue
				end

				shown = shown + 1
				local row = logList:Add("DPanel")
				row:Dock(TOP)
				row:SetTall(44)
				row:DockMargin(2, 0, 2, 4)
				row.Paint = function(_, w, h)
					surface.SetDrawColor(C.faceDark)
					surface.DrawRect(0, 0, w, h)
					if (e.adminLocked) then
						draw.SimpleText("INSPEKTOR LOCK", "ixCSSmall", w - 8, 4, REDACTED_COL, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
					end
				end

				if (p.canRedact) then
					local nameBtn = row:Add("DButton")
					nameBtn:Dock(LEFT)
					nameBtn:SetWide(168)
					nameBtn:DockMargin(4, 4, 4, 4)
					nameBtn:SetText("")
					local shownName = tostring(e.actor or "")
					local peekRedacted = e.actorRedacted and p.canPeekRedacted
					nameBtn.Paint = function(s, w, h)
						local col = C.textDark
						local font = "ixCSSmall"
						if (peekRedacted) then
							col = REDACTED_COL
							font = "ixCSMenu"
						elseif (s:IsHovered()) then
							col = C.titleText
						end
						if (e.actorRedacted and !p.canPeekRedacted) then
							surface.SetDrawColor(REDACTED_COL.r, REDACTED_COL.g, REDACTED_COL.b, 35)
							surface.DrawRect(0, 0, w, h)
						end
						draw.SimpleText(shownName, font, 4, h * 0.5, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					end
					nameBtn:SetTooltip(e.actorRedacted and "Click to unredact name" or "Click to redact name")
					nameBtn.DoClick = function()
						ix.cs.actions.App("npd_redact_name", {
							profileId = p.profileId,
							logId = e.id
						})
					end
					if (p.canInspector) then
						nameBtn.DoRightClick = function()
							local menu = DermaMenu()
							if (e.adminLocked) then
								menu:AddOption("Remove Inspektor lock", function()
									ix.cs.actions.App("npd_log_lock", {
										profileId = p.profileId,
										logId = e.id
									})
								end):SetIcon("icon16/lock_open.png")
							else
								menu:AddOption("Lock: only clearance 5 may delete", function()
									ix.cs.actions.App("npd_log_lock", {
										profileId = p.profileId,
										logId = e.id
									})
								end):SetIcon("icon16/lock.png")
							end
							menu:AddSpacer()
							local del = menu:AddOption("Delete this log entry", function()
								ix.cs.actions.App("npd_log_delete", {
									profileId = p.profileId,
									logId = e.id
								})
							end)
							del:SetIcon("icon16/delete.png")
							menu:Open()
						end
					end
				else
					local nameLbl = row:Add("DLabel")
					nameLbl:Dock(LEFT)
					nameLbl:SetWide(168)
					nameLbl:DockMargin(4, 4, 4, 4)
					nameLbl:SetFont("ixCSSmall")
					nameLbl:SetTextColor(C.textDark)
					nameLbl:SetText(tostring(e.actor or ""))
					nameLbl:SetContentAlignment(4)
				end

				local bodyLbl = row:Add("DLabel")
				bodyLbl:Dock(FILL)
				bodyLbl:DockMargin(4, 4, 8, 4)
				bodyLbl:SetFont("ixCSSmall")
				bodyLbl:SetTextColor(C.textDark)
				bodyLbl:SetWrap(true)
				bodyLbl:SetText(string.format("%s\n%s — %s",
					formatLogTime(e),
					tostring(e.action or ""),
					tostring(e.detail or "")
				))
			end

			if (shown == 0) then
				local empty = logList:Add("DLabel")
				empty:Dock(TOP)
				empty:SetFont("ixCSBody")
				empty:SetTextColor(C.textDark)
				empty:SetText(#logEntries == 0 and "No log entries yet." or "No matches.")
				empty:DockMargin(8, 8, 8, 8)
			end
		end

		logSearch.OnChange = function(s)
			rebuildLogList(s:GetText())
		end
		rebuildLogList("")

		----------------------------------------------------------------
		-- Settings
		----------------------------------------------------------------
		local setp = addNav("settings", "Settings")
		local setScroll = setp:Add("DScrollPanel")
		setScroll:Dock(FILL)

		if (p.canSettings) then
			local logMundane = setScroll:Add("DCheckBoxLabel")
			logMundane:Dock(TOP)
			logMundane:SetText("Log Mundane Access Logs?")
			logMundane:SetTextColor(C.textDark)
			logMundane:SetValue(p.settings and p.settings.logMundaneAccess == true)
			logMundane:DockMargin(8, 8, 8, 4)
			logMundane:SetTooltip("When checked, opening this dossier to read it is recorded in the access log.")

			local hidePay = setScroll:Add("DCheckBoxLabel")
			hidePay:Dock(TOP)
			hidePay:SetText("Restrict Pay Per Period column")
			hidePay:SetTextColor(C.textDark)
			hidePay:SetValue(p.settings and p.settings.hidePay == true)
			hidePay:DockMargin(8, 4, 8, 4)

			local canPayroll = setScroll:Add("DCheckBoxLabel")
			canPayroll:Dock(TOP)
			canPayroll:SetText("User Can Manage Payroll?")
			canPayroll:SetTextColor(C.textDark)
			canPayroll:SetValue(p.settings and p.settings.canManagePayroll == true)
			canPayroll:DockMargin(8, 4, 8, 4)

			-- Fixed creation order (Dock TOP only) so save/rebuild never reorders fields.
			local payE = addLabeledField(setScroll, "Pay Per Period", tostring(p.payPerPeriod or 0), 26)
			local viewE = addLabeledField(setScroll, "View access level (1–6)", tostring(p.viewAccessLevel or 1), 26)
			local editE = addLabeledField(setScroll, "Edit access level (1–6, default 2; Unsorted default 6)", tostring(p.editAccessLevel or 2), 26)

			local accessHint = setScroll:Add("DLabel")
			accessHint:Dock(TOP)
			accessHint:DockMargin(8, 8, 8, 0)
			accessHint:SetFont("ixCSSmall")
			accessHint:SetTextColor(C.textDark)
			accessHint:SetWrap(true)
			accessHint:SetAutoStretchVertical(true)
			accessHint:SetText(string.format(
				"Manual overrides: view %s · edit %s",
				(p.settings and p.settings.viewLevelManual) and "yes" or "no",
				(p.settings and p.settings.editLevelManual) and "yes" or "no"
			))

			local deptE = addLabeledField(setScroll, "Department", tostring(p.department or ""), 26)

			local saveBtn = setScroll:Add("DButton")
			saveBtn:Dock(TOP)
			saveBtn:SetTall(30)
			saveBtn:DockMargin(8, 12, 8, 8)
			StyleBtn(saveBtn, "SAVE SETTINGS")
			saveBtn.DoClick = function()
				ix.cs.actions.App("npd_settings", {
					profileId = p.profileId,
					logMundaneAccess = logMundane:GetChecked(),
					hidePay = hidePay:GetChecked(),
					canManagePayroll = canPayroll:GetChecked(),
					payPerPeriod = tonumber(payE:GetText()) or 0,
					viewAccessLevel = tonumber(viewE:GetText()) or 0,
					editAccessLevel = tonumber(editE:GetText()) or 0,
					department = deptE:GetText()
				})
			end

			if (p.canForceUaReset and p.uaid) then
				local uaLbl = setScroll:Add("DLabel")
				uaLbl:Dock(TOP)
				uaLbl:DockMargin(8, 12, 8, 2)
				uaLbl:SetFont("ixCSSmall")
				uaLbl:SetTextColor(C.textDark)
				uaLbl:SetText("UAID " .. tostring(p.uaid) .. (p.linkedChessName and (" · chess " .. p.linkedChessName) or ""))
				uaLbl:SizeToContents()

				local resetUa = setScroll:Add("DButton")
				resetUa:Dock(TOP)
				resetUa:SetTall(30)
				resetUa:DockMargin(8, 4, 8, 8)
				StyleBtn(resetUa, "FORCE UA PASSWORD RESET")
				resetUa.DoClick = function()
					ix.cs.actions.App("npd_force_ua_reset", {
						uaid = p.uaid,
						charId = p.charId
					})
				end
			end
		else
			local locked = setScroll:Add("DLabel")
			locked:Dock(TOP)
			locked:SetFont("ixCSBody")
			locked:SetTextColor(C.textDark)
			locked:SetText("Settings require security clearance 2+ (and this dossier's edit level).")
			locked:DockMargin(8, 8, 8, 8)
		end
		end -- !selfViewOnly log + settings

		showPage("basic")
	end

	desktop.appListeners = desktop.appListeners or {}
	desktop.appListeners.npd_sync = function(payload)
		if (!IsValid(tip)) then return end

		if (payload and payload.ok == false) then
			tip:SetTextColor(C.accent)
			tip:SetText(tostring(payload.error or "NPD sync failed."))
			LocalPlayer():Notify(tostring(payload.error or "NPD sync failed."))
		end
	end

	local pendingDossier = nil

	desktop.appListeners.npd_open = function(payload)
		payload = payload or {}

		if (payload.ok == false) then
			pendingDossier = nil
			renderProfile(payload)
			return
		end

		local phase = payload.phase

		-- Legacy single-packet open (no phase).
		if (!phase) then
			pendingDossier = nil
			renderProfile(payload)
			return
		end

		if (phase == "begin") then
			pendingDossier = {
				ok = true,
				profile = payload.profile,
				criminal = {},
				service = {},
				log = {}
			}

			if (IsValid(tip)) then
				tip:SetTextColor(C.textDark)
				tip:SetText("Loading dossier records…")
			end

			return
		end

		if (!pendingDossier) then
			return
		end

		if (phase == "criminal" or phase == "service" or phase == "log") then
			local dest = pendingDossier[phase]

			for _, row in ipairs(payload.rows or {}) do
				dest[#dest + 1] = row
			end

			if (IsValid(tip)) then
				tip:SetText(string.format(
					"Loading dossier… B.R.A.N.D. %d · Service %d · Log %d",
					#pendingDossier.criminal,
					#pendingDossier.service,
					#pendingDossier.log
				))
			end

			return
		end

		if (phase == "end") then
			local full = pendingDossier
			pendingDossier = nil
			renderProfile(full)
		end
	end

	desktop.appListeners.npd_force_ua_reset = function(payload)
		if (payload.ok) then
			LocalPlayer():Notify("UA password reset. Target must create a new password.")
		else
			LocalPlayer():Notify(tostring(payload.error or "UA reset failed."))
		end
	end

	desktop.appListeners.npd_add_criminal = function(payload)
		if (payload.ok and state.profileId) then
			ix.cs.actions.App("npd_open", {profileId = state.profileId})
		elseif (!payload.ok) then
			LocalPlayer():Notify(tostring(payload.error or "Failed to add B.R.A.N.D. entry."))
		end
	end
	desktop.appListeners.npd_update_criminal = function(payload)
		if (payload.ok and state.profileId) then
			LocalPlayer():Notify("B.R.A.N.D. entry saved.")
			ix.cs.actions.App("npd_open", {profileId = state.profileId})
		elseif (!payload.ok) then
			LocalPlayer():Notify(tostring(payload.error or "Failed to update B.R.A.N.D. entry."))
		end
	end
	desktop.appListeners.npd_get_criminal = function(payload)
		if (!payload or !payload.ok or !payload.entry or !state.brand or !state.brand.entries) then
			if (payload and payload.error) then
				LocalPlayer():Notify(tostring(payload.error))
			end

			return
		end

		local entry = payload.entry
		local id = tostring(entry.id or "")

		for i, e in ipairs(state.brand.entries) do
			if (tostring(e.id or "") == id) then
				state.brand.entries[i] = entry
				break
			end
		end

		state.brand.openEntries[id] = true

		if (state.brand.rebuild) then
			local filter = IsValid(state.brand.search) and state.brand.search:GetText() or ""
			state.brand.rebuild(filter)
		end

		if (state.brand.pendingEditId and tostring(state.brand.pendingEditId) == id) then
			state.brand.pendingEditId = nil

			if (state.brand.openEditor) then
				state.brand.openEditor(entry)
			end
		end
	end
	desktop.appListeners.npd_set_payroll = function(payload)
		if (payload.ok and state.profileId) then
			LocalPlayer():Notify("Payroll updated.")
			ix.cs.actions.App("npd_open", {profileId = state.profileId})
		elseif (!payload.ok) then
			LocalPlayer():Notify(tostring(payload.error or "Failed to update payroll."))
		end
	end
	desktop.appListeners.npd_settings = function(payload)
		if (payload.ok and state.profileId) then
			LocalPlayer():Notify("Settings saved.")
			ix.cs.actions.App("npd_open", {profileId = state.profileId})
		elseif (!payload.ok) then
			LocalPlayer():Notify(tostring(payload.error or "Failed to save settings."))
		end
	end
	desktop.appListeners.npd_update_basic = function(payload)
		if (payload.ok and state.profileId) then
			LocalPlayer():Notify("Basic information saved.")
			ix.cs.actions.App("npd_open", {profileId = state.profileId})
		elseif (!payload.ok) then
			LocalPlayer():Notify(tostring(payload.error or "Failed to save basic information."))
		end
	end
	desktop.appListeners.npd_redact_name = function(payload)
		if (payload.ok and state.profileId) then
			ix.cs.actions.App("npd_open", {profileId = state.profileId})
		elseif (!payload.ok) then
			LocalPlayer():Notify(tostring(payload.error or "Redaction failed."))
		end
	end
	desktop.appListeners.npd_log_lock = function(payload)
		if (payload.ok and state.profileId) then
			LocalPlayer():Notify(payload.locked and "Entry locked (Inspektor-only delete)." or "Entry unlocked.")
			ix.cs.actions.App("npd_open", {profileId = state.profileId})
		elseif (!payload.ok) then
			LocalPlayer():Notify(tostring(payload.error or "Lock failed."))
		end
	end
	desktop.appListeners.npd_log_delete = function(payload)
		if (payload.ok and state.profileId) then
			LocalPlayer():Notify("Log entry deleted.")
			ix.cs.actions.App("npd_open", {profileId = state.profileId})
		elseif (!payload.ok) then
			LocalPlayer():Notify(tostring(payload.error or "Delete failed."))
		end
	end

	local hookId = "ixCSNpdViewer_" .. tostring(root)
	hook.Add("ixCSNpdIndexProgress", hookId, function()
		if (!IsValid(root)) then
			hook.Remove("ixCSNpdIndexProgress", hookId)
			hook.Remove("ixCSNpdIndexUpdated", hookId)
			hook.Remove("ixCSNpdClearanceChanged", hookId)
			return
		end

		-- Tip / status only while chunks stream — avoid clearing the scroll panel each tick.
		applyLocalQuery()
	end)
	hook.Add("ixCSNpdIndexUpdated", hookId, function(meta)
		if (!IsValid(root)) then
			hook.Remove("ixCSNpdIndexProgress", hookId)
			hook.Remove("ixCSNpdIndexUpdated", hookId)
			hook.Remove("ixCSNpdClearanceChanged", hookId)
			return
		end

		if (meta and meta.error) then
			LocalPlayer():Notify(tostring(meta.error))
		end

		state.page = 1
		list:Clear()

		-- Two-frame defer: DScrollPanel often needs a second layout pass after a
		-- clearance-filtered sync shrinks from hundreds of rows to one.
		local function rebuildList()
			if (!IsValid(root) or !IsValid(list)) then
				return
			end

			state.page = 1
			applyLocalQuery()
			invalidateListLayout()
		end

		timer.Simple(0, function()
			rebuildList()
			timer.Simple(0, rebuildList)
		end)
	end)
	hook.Add("ixCSNpdClearanceChanged", hookId, function()
		if (!IsValid(root)) then
			hook.Remove("ixCSNpdIndexProgress", hookId)
			hook.Remove("ixCSNpdIndexUpdated", hookId)
			hook.Remove("ixCSNpdClearanceChanged", hookId)
			return
		end

		-- Drop open dossiers that may have been opened under a higher clearance.
		if (IsValid(detailPane) and detailPane:IsVisible()) then
			showList()
		end

		state.page = 1
		LocalPlayer():Notify("NPD clearance changed — refreshing index.")
		ix.cs.actions.App("npd_sync", {})
	end)

	local oldRemove = root.OnRemove
	root.OnRemove = function(pnl)
		hook.Remove("ixCSNpdIndexProgress", hookId)
		hook.Remove("ixCSNpdIndexUpdated", hookId)
		hook.Remove("ixCSNpdClearanceChanged", hookId)

		if (isfunction(oldRemove)) then
			oldRemove(pnl)
		end
	end

	-- Always refresh once when the viewer opens (BNCD-gated on the server).
	-- Show any existing cache immediately, then pull a fresh index.
	local meta = ix.cs.npdClient and ix.cs.npdClient.GetMeta and ix.cs.npdClient.GetMeta()

	if (meta and meta.synced) then
		applyLocalQuery()
	end

	requestSync()
end

----------------------------------------------------------------
-- Storage Catalogue + controller / attached-device panels
----------------------------------------------------------------

local function MeSendController(ctrl, action, data)
	if (!IsValid(ctrl)) then
		return
	end

	net.Start("ixCSMeController")
		net.WriteEntity(ctrl)
		net.WriteString(action or "")
		net.WriteTable(data or {})
	net.SendToServer()
end

local function MeSendAttached(ent, action, data)
	if (!IsValid(ent)) then
		return
	end

	net.Start("ixCSMeAttached")
		net.WriteEntity(ent)
		net.WriteString(action or "")
		net.WriteTable(data or {})
	net.SendToServer()
end

local function OpenMeFrame(title, w, h)
	if (IsValid(ix.cs.ui._meFrame)) then
		ix.cs.ui._meFrame:Remove()
	end

	local frame = vgui.Create("DFrame")
	frame:SetSize(w or 420, h or 360)
	frame:Center()
	frame:SetTitle(title or "Storage")
	frame:MakePopup()
	ix.cs.ui._meFrame = frame
	return frame
end

function ix.cs.ui.OpenMePasswordBook(ctrl, payload)
	local frame = OpenMeFrame("Password Book — " .. tostring(payload.unitTag or "Controller"), 440, 400)
	local list = frame:Add("DScrollPanel")
	list:Dock(FILL)
	list:DockMargin(6, 6, 6, 6)

	local tip = list:Add("DLabel")
	tip:Dock(TOP)
	tip:SetWrap(true)
	tip:SetAutoStretchVertical(true)
	tip:SetText("Access keys unlock locked containers for the storage network. Labels are visible; passwords are never shown again.")
	tip:DockMargin(0, 0, 0, 8)

	for _, entry in ipairs(payload.passwords or {}) do
		local row = list:Add("DPanel")
		row:Dock(TOP)
		row:SetTall(56)
		row:DockMargin(0, 0, 0, 4)
		row.Paint = function(_, rw, rh)
			surface.SetDrawColor(40, 40, 40, 180)
			surface.DrawRect(0, 0, rw, rh)
		end

		local lbl = row:Add("DLabel")
		lbl:Dock(LEFT)
		lbl:SetWide(180)
		lbl:DockMargin(6, 0, 0, 0)
		lbl:SetText(entry.label or "Unlabeled")
		lbl:SetContentAlignment(4)

		local pass = row:Add("DTextEntry")
		pass:Dock(LEFT)
		pass:SetWide(120)
		pass:DockMargin(4, 12, 4, 12)
		pass:SetPlaceholderText("New password")
		if (pass.SetPassword) then pass:SetPassword(true) end

		local setBtn = row:Add("DButton")
		setBtn:Dock(LEFT)
		setBtn:SetWide(48)
		setBtn:DockMargin(2, 12, 2, 12)
		setBtn:SetText("Set")
		setBtn.DoClick = function()
			MeSendController(ctrl, "password_set", {id = entry.id, password = pass:GetText()})
		end

		local del = row:Add("DButton")
		del:Dock(RIGHT)
		del:SetWide(64)
		del:DockMargin(2, 12, 6, 12)
		del:SetText("Remove")
		del.DoClick = function()
			MeSendController(ctrl, "password_remove", {id = entry.id})
		end
	end

	local add = frame:Add("DPanel")
	add:Dock(BOTTOM)
	add:SetTall(36)
	add:DockMargin(6, 0, 6, 6)

	local labelE = add:Add("DTextEntry")
	labelE:Dock(LEFT)
	labelE:SetWide(140)
	labelE:SetPlaceholderText("Label")

	local passE = add:Add("DTextEntry")
	passE:Dock(LEFT)
	passE:SetWide(120)
	passE:DockMargin(4, 0, 4, 0)
	passE:SetPlaceholderText("Password")
	if (passE.SetPassword) then passE:SetPassword(true) end

	local addBtn = add:Add("DButton")
	addBtn:Dock(FILL)
	addBtn:SetText("Add Access Key")
	addBtn.DoClick = function()
		MeSendController(ctrl, "password_add", {label = labelE:GetText(), password = passE:GetText()})
	end
end

function ix.cs.ui.OpenMePairMac(ctrl, payload)
	local frame = OpenMeFrame("Pair Monitor — " .. tostring(payload.unitTag or "Controller"), 440, 380)
	local list = frame:Add("DScrollPanel")
	list:Dock(FILL)
	list:DockMargin(6, 6, 6, 6)

	for _, row in ipairs(payload.paired or {}) do
		local panel = list:Add("DPanel")
		panel:Dock(TOP)
		panel:SetTall(40)
		panel:DockMargin(0, 0, 0, 4)

		local lbl = panel:Add("DLabel")
		lbl:Dock(FILL)
		lbl:DockMargin(6, 0, 0, 0)
		lbl:SetText(string.format("%s  —  %s%s", row.mac, row.container or "?", row.inRange and "" or "  [out of range]"))
		lbl:SetContentAlignment(4)

		local un = panel:Add("DButton")
		un:Dock(RIGHT)
		un:SetWide(72)
		un:DockMargin(2, 6, 6, 6)
		un:SetText("Unpair")
		un.DoClick = function()
			MeSendController(ctrl, "unpair_mac", {mac = row.mac})
		end
	end

	local bar = frame:Add("DPanel")
	bar:Dock(BOTTOM)
	bar:SetTall(36)
	bar:DockMargin(6, 0, 6, 6)

	local macE = bar:Add("DTextEntry")
	macE:Dock(FILL)
	macE:SetPlaceholderText("SM:XX:XX:XX:XX")

	local go = bar:Add("DButton")
	go:Dock(RIGHT)
	go:SetWide(90)
	go:SetText("Pair")
	go.DoClick = function()
		MeSendController(ctrl, "pair_mac", {mac = macE:GetText()})
	end
end

function ix.cs.ui.OpenMeAuthorized(ctrl, payload)
	local frame = OpenMeFrame("Authorized Devices — " .. tostring(payload.unitTag or "Controller"), 420, 320)
	local list = frame:Add("DScrollPanel")
	list:Dock(FILL)
	list:DockMargin(6, 6, 6, 6)

	local tip = list:Add("DLabel")
	tip:Dock(TOP)
	tip:SetWrap(true)
	tip:SetAutoStretchVertical(true)
	tip:SetText("Computers that connected while pairing mode was enabled.")
	tip:DockMargin(0, 0, 0, 8)

	for _, row in ipairs(payload.authorized or {}) do
		local panel = list:Add("DPanel")
		panel:Dock(TOP)
		panel:SetTall(36)
		panel:DockMargin(0, 0, 0, 4)

		local lbl = panel:Add("DLabel")
		lbl:Dock(FILL)
		lbl:DockMargin(6, 0, 0, 0)
		lbl:SetText(tostring(row.hostname or row.machineId))
		lbl:SetContentAlignment(4)

		local rem = panel:Add("DButton")
		rem:Dock(RIGHT)
		rem:SetWide(72)
		rem:DockMargin(2, 4, 6, 4)
		rem:SetText("Revoke")
		rem.DoClick = function()
			MeSendController(ctrl, "auth_remove", {machineId = row.machineId})
		end
	end
end

function ix.cs.ui.OpenMeAttached(ent, devices)
	local frame = OpenMeFrame("Attached Devices", 400, 280)
	local list = frame:Add("DScrollPanel")
	list:Dock(FILL)
	list:DockMargin(6, 6, 6, 6)

	if (#devices == 0) then
		local empty = list:Add("DLabel")
		empty:Dock(TOP)
		empty:SetText("No devices attached.")
		return
	end

	for _, device in ipairs(devices) do
		local panel = list:Add("DPanel")
		panel:Dock(TOP)
		panel:SetTall(44)
		panel:DockMargin(0, 0, 0, 4)

		local lbl = panel:Add("DLabel")
		lbl:Dock(FILL)
		lbl:DockMargin(6, 0, 0, 0)
		lbl:SetText(string.format("%s\n%s", device.name or "Device", device.mac or ""))
		lbl:SetContentAlignment(4)

		local rem = panel:Add("DButton")
		rem:Dock(RIGHT)
		rem:SetWide(72)
		rem:DockMargin(2, 8, 6, 8)
		rem:SetText("Remove")
		rem.DoClick = function()
			MeSendAttached(ent, "remove", {mac = device.mac})
			frame:Close()
		end
	end
end

net.Receive("ixCSMeController", function()
	local ctrl = net.ReadEntity()
	local section = net.ReadString()
	local payload = net.ReadTable() or {}

	if (!IsValid(ctrl)) then
		return
	end

	if (section == "Password Book") then
		ix.cs.ui.OpenMePasswordBook(ctrl, payload)
	elseif (section == "Pair Monitor MAC") then
		ix.cs.ui.OpenMePairMac(ctrl, payload)
	elseif (section == "Authorized Devices") then
		ix.cs.ui.OpenMeAuthorized(ctrl, payload)
	end
end)

net.Receive("ixCSMeAttached", function()
	local ent = net.ReadEntity()
	local devices = net.ReadTable() or {}

	if (IsValid(ent)) then
		ix.cs.ui.OpenMeAttached(ent, devices)
	end
end)

function ix.cs.ui.BuildNotepadUI(desktop, content)
	local C = ix.cs.theme.col
	local path = "/Documents/note.txt"
	local page = 1
	local pageChars = (ix.cs.doc and ix.cs.doc.GetPageCharLimit and ix.cs.doc.GetPageCharLimit()) or 1024
	local doc = (ix.cs.doc and ix.cs.doc.Blank and ix.cs.doc.Blank("Untitled", 2)) or {
		v = 1, kind = "dsdoc", title = "Untitled", maxPages = 2, pages = {["1"] = ""}
	}
	local writingItems = {}

	local toolbar = content:Add("DPanel")
	toolbar:Dock(TOP)
	toolbar:SetTall(32)
	toolbar:DockMargin(4, 4, 4, 2)
	toolbar.Paint = nil

	local pathE = toolbar:Add("DTextEntry")
	pathE:Dock(FILL)
	pathE:DockMargin(0, 4, 4, 4)
	pathE:SetText(path)

	local function tool(label, wide, fn)
		local b = toolbar:Add("DButton")
		b:Dock(RIGHT)
		b:SetWide(wide or 56)
		b:DockMargin(2, 4, 2, 4)
		StyleBtn(b, label)
		b.DoClick = fn
		return b
	end

	local titleBar = content:Add("DPanel")
	titleBar:Dock(TOP)
	titleBar:SetTall(28)
	titleBar:DockMargin(8, 0, 8, 2)
	titleBar.Paint = nil

	local titleE = titleBar:Add("DTextEntry")
	titleE:Dock(FILL)
	titleE:SetPlaceholderText("Document title")
	titleE:SetText(doc.title or "Untitled")

	local pageBar = content:Add("DPanel")
	pageBar:Dock(BOTTOM)
	pageBar:SetTall(36)
	pageBar:DockMargin(8, 2, 8, 6)
	pageBar.Paint = function(_, w, h)
		surface.SetDrawColor(C.faceDark)
		surface.DrawRect(0, 0, w, h)
	end

	local pageLabel = pageBar:Add("DLabel")
	pageLabel:Dock(FILL)
	pageLabel:SetFont("ixCSSmall")
	pageLabel:SetTextColor(C.textDark)
	pageLabel:SetContentAlignment(5)

	local editor = content:Add("DTextEntry")
	editor:Dock(FILL)
	editor:DockMargin(8, 2, 8, 2)
	editor:SetMultiline(true)
	editor:SetFont("ixCSBody")
	ix.cs.ui.BindEditorIndent(editor, "  ")

	local status = content:Add("DLabel")
	status:Dock(BOTTOM)
	status:SetTall(18)
	status:DockMargin(8, 0, 8, 0)
	status:SetFont("ixCSSmall")
	status:SetTextColor(C.textDark)
	status:SetText(string.format("%d characters per page (Writing parity).", pageChars))

	local function SavePageToDoc()
		doc.pages = doc.pages or {}
		doc.pages[tostring(page)] = (ix.cs.doc and ix.cs.doc.ClampPageText and ix.cs.doc.ClampPageText(editor:GetText()))
			or string.sub(editor:GetText() or "", 1, pageChars)
		doc.title = titleE:GetText()
	end

	local function LoadPage()
		editor:SetText((doc.pages and doc.pages[tostring(page)]) or "")
		pageLabel:SetText(string.format("Page %d / %d", page, tonumber(doc.maxPages) or 1))
		status:SetText(string.format("%d / %d characters on this page.", #(editor:GetText() or ""), pageChars))
	end

	local function GoTo(p)
		SavePageToDoc()
		page = math.Clamp(math.floor(tonumber(p) or 1), 1, tonumber(doc.maxPages) or 1)
		LoadPage()
	end

	editor.OnChange = function()
		local text = editor:GetText() or ""

		if (#text > pageChars) then
			editor:SetText(string.sub(text, 1, pageChars))
			text = editor:GetText() or ""
		end

		status:SetText(string.format("%d / %d characters on this page.", #text, pageChars))
	end

	local prev = pageBar:Add("DButton")
	prev:Dock(LEFT)
	prev:SetWide(48)
	StyleBtn(prev, "<")
	prev.DoClick = function()
		GoTo(page - 1)
	end

	local nextBtn = pageBar:Add("DButton")
	nextBtn:Dock(RIGHT)
	nextBtn:SetWide(48)
	StyleBtn(nextBtn, ">")
	nextBtn.DoClick = function()
		if (page >= (tonumber(doc.maxPages) or 1)) then
			-- Allow extending if current page has text (writing-style).
			if (#(editor:GetText() or "") > 0 and (tonumber(doc.maxPages) or 1) < ((ix.cs.doc and ix.cs.doc.MAX_PAGES) or 64)) then
				SavePageToDoc()
				doc.maxPages = (tonumber(doc.maxPages) or 1) + 1
				GoTo(doc.maxPages)
			end
			return
		end

		GoTo(page + 1)
	end

	tool("PRINT", 56, function()
		SavePageToDoc()
		ix.cs.actions.App("doc_list_writing", {})

		local menu = DermaMenu()
		menu:AddOption("(refresh list first if empty)", function() end)

		for _, row in ipairs(writingItems) do
			menu:AddOption(string.format("Print → %s (%d pages)", row.name, row.maxPages), function()
				ix.cs.actions.App("doc_print", {itemID = row.itemID, doc = doc})
			end)
		end

		menu:Open()
	end)

	tool("SCAN", 56, function()
		ix.cs.actions.App("doc_list_writing", {})

		local menu = DermaMenu()

		for _, row in ipairs(writingItems) do
			menu:AddOption(string.format("Scan %s → %s", row.name, pathE:GetText()), function()
				ix.cs.actions.App("doc_scan", {itemID = row.itemID, path = pathE:GetText()})
			end)
		end

		if (#writingItems == 0) then
			menu:AddOption("No writing items in inventory", function() end)
		end

		menu:Open()
	end)

	tool("SAVE", 56, function()
		SavePageToDoc()
		path = pathE:GetText()
		ix.cs.actions.App("doc_save", {path = path, doc = doc})
	end)

	tool("LOAD", 56, function()
		path = pathE:GetText()
		ix.cs.actions.App("doc_load", {path = path})
	end)

	desktop.appListeners = desktop.appListeners or {}

	desktop.appListeners.doc_load = function(payload)
		if (!payload.ok) then
			status:SetText(tostring(payload.error or "Load failed."))
			return
		end

		doc = payload.doc or doc
		pageChars = tonumber(payload.pageChars) or pageChars
		path = payload.path or path
		pathE:SetText(path)
		titleE:SetText(doc.title or "Untitled")
		page = 1
		LoadPage()
		status:SetText("Loaded " .. tostring(path))
	end

	desktop.appListeners.doc_save = function(payload)
		status:SetText(payload.ok and ("Saved " .. tostring(payload.path)) or tostring(payload.error or "Save failed."))
	end

	desktop.appListeners.doc_list_writing = function(payload)
		writingItems = payload.items or {}
		status:SetText(string.format("%d writing item(s) in inventory.", #writingItems))
	end

	desktop.appListeners.doc_scan = function(payload)
		if (!payload.ok) then
			status:SetText(tostring(payload.error or "Scan failed."))
			return
		end

		doc = payload.doc or doc
		path = payload.path or path
		pathE:SetText(path)
		titleE:SetText(doc.title or "Untitled")
		page = 1
		LoadPage()
		status:SetText("Scanned into " .. tostring(path))
	end

	desktop.appListeners.doc_print = function(payload)
		status:SetText(payload.ok and "Printed to writing item." or tostring(payload.error or "Print failed."))
	end

	ix.cs.actions.App("doc_load", {path = path})
	ix.cs.actions.App("doc_list_writing", {})
end

function ix.cs.ui.BuildStorageCatalogueUI(desktop, content)
	local C = ix.cs.theme.col
	local connectedId
	local itemsCache = {}
	local containersCache = {}

	local toolbar = content:Add("DPanel")
	toolbar:Dock(TOP)
	toolbar:SetTall(32)
	toolbar:DockMargin(4, 4, 4, 2)
	toolbar.Paint = nil

	local status = content:Add("DLabel")
	status:Dock(TOP)
	status:SetFont("ixCSSmall")
	status:SetTextColor(C.textDark)
	status:SetText("Scan for Storage Controllers in radio range (or map-wide with BNCD).")
	status:DockMargin(8, 2, 8, 4)
	status:SetWrap(true)
	status:SetAutoStretchVertical(true)

	local filterBar = content:Add("DPanel")
	filterBar:Dock(TOP)
	filterBar:SetTall(28)
	filterBar:DockMargin(8, 0, 8, 4)
	filterBar.Paint = nil

	local search = filterBar:Add("DTextEntry")
	search:Dock(FILL)
	search:SetPlaceholderText("Search name / category / container…")

	local body = content:Add("DScrollPanel")
	body:Dock(FILL)
	body:DockMargin(8, 0, 8, 8)

	local function clearBody()
		body:Clear()
	end

	local function renderScan(payload)
		clearBody()
		connectedId = nil
		status:SetText(payload.mapWide and "Map-wide uplink active (BNCD)." or "Local radio scan (2000 units).")

		for _, ctrl in ipairs(payload.controllers or {}) do
			local row = body:Add("DPanel")
			row:Dock(TOP)
			row:SetTall(44)
			row:DockMargin(0, 0, 0, 4)
			row.Paint = function(_, w, h)
				surface.SetDrawColor(C.faceDark)
				surface.DrawRect(0, 0, w, h)
				ix.cs.theme.DrawBevel(0, 0, w, h, true)
			end

			local lbl = row:Add("DLabel")
			lbl:Dock(FILL)
			lbl:DockMargin(8, 0, 0, 0)
			lbl:SetFont("ixCSMenu")
			lbl:SetTextColor(C.textDark)
			lbl:SetText(string.format("%s\n%d paired monitor(s)%s",
				tostring(ctrl.unitTag),
				tonumber(ctrl.pairedMonitors) or 0,
				ctrl.pairing and "  · pairing ON" or ""))
			lbl:SetContentAlignment(4)

			local go = row:Add("DButton")
			go:Dock(RIGHT)
			go:SetWide(80)
			go:DockMargin(4, 6, 6, 6)
			StyleBtn(go, "CONNECT")
			go.DoClick = function()
				ix.cs.actions.App("me_connect", {controllerId = ctrl.controllerId})
			end
		end

		if (#(payload.controllers or {}) == 0) then
			local empty = body:Add("DLabel")
			empty:Dock(TOP)
			empty:SetFont("ixCSBody")
			empty:SetTextColor(C.textDark)
			empty:SetText("No controllers found.")
		end
	end

	local function renderInventory()
		clearBody()
		local q = string.lower(string.Trim(search:GetText() or ""))

		local filtered = {}

		for _, item in ipairs(itemsCache) do
			local hay = string.lower(table.concat({
				tostring(item.name),
				tostring(item.category),
				tostring(item.uniqueID),
				table.concat(item.containerNames or {}, " ")
			}, " "))

			if (q == "" or string.find(hay, q, 1, true)) then
				filtered[#filtered + 1] = item
			end
		end

		local summary = body:Add("DLabel")
		summary:Dock(TOP)
		summary:SetFont("ixCSSmall")
		summary:SetTextColor(C.textDark)
		summary:SetWrap(true)
		summary:SetAutoStretchVertical(true)
		summary:SetText(string.format("%d item type(s) across %d container(s).", #filtered, #containersCache))
		summary:DockMargin(0, 0, 0, 6)

		for _, c in ipairs(containersCache) do
			local crow = body:Add("DLabel")
			crow:Dock(TOP)
			crow:SetFont("ixCSSmall")
			crow:SetTextColor(c.readable and C.textDark or C.accent)
			crow:SetText(string.format("· %s%s%s",
				c.name,
				c.locked and " [locked]" or "",
				c.readable and "" or " — no matching access key"))
			crow:DockMargin(0, 0, 0, 2)
		end

		for _, item in ipairs(filtered) do
			local row = body:Add("DLabel")
			row:Dock(TOP)
			row:SetFont("ixCSMenu")
			row:SetTextColor(C.textDark)
			row:SetWrap(true)
			row:SetAutoStretchVertical(true)
			row:SetText(string.format("%s  ×%d\n  %s  ·  %s",
				tostring(item.name),
				tonumber(item.quantity) or 0,
				tostring(item.category or "Misc"),
				table.concat(item.containerNames or {}, ", ")))
			row:DockMargin(0, 6, 0, 0)
		end
	end

	local function addTool(label, fn)
		local b = toolbar:Add("DButton")
		b:Dock(LEFT)
		b:SetWide(72)
		b:DockMargin(0, 0, 4, 0)
		StyleBtn(b, label)
		b.DoClick = fn
		return b
	end

	addTool("SCAN", function()
		ix.cs.actions.App("me_scan", {})
	end)

	addTool("REFRESH", function()
		if (connectedId) then
			ix.cs.actions.App("me_refresh", {controllerId = connectedId})
		else
			ix.cs.actions.App("me_scan", {})
		end
	end)

	addTool("DISCONNECT", function()
		ix.cs.actions.App("me_disconnect", {})
		connectedId = nil
		ix.cs.actions.App("me_scan", {})
	end)

	search.OnChange = function()
		if (connectedId) then
			renderInventory()
		end
	end

	desktop.appListeners = desktop.appListeners or {}

	desktop.appListeners.me_scan = function(payload)
		if (!payload.ok) then
			status:SetText(tostring(payload.error or "Scan failed."))
			status:SetTextColor(C.accent)
			return
		end

		status:SetTextColor(C.textDark)
		renderScan(payload)
	end

	desktop.appListeners.me_connect = function(payload)
		if (!payload.ok) then
			status:SetText(tostring(payload.error or "Connect failed."))
			status:SetTextColor(C.accent)
			return
		end

		status:SetTextColor(C.textDark)
		status:SetText("Connected: " .. tostring(payload.unitTag))
		connectedId = payload.controllerId
		itemsCache = payload.items or {}
		containersCache = payload.containers or {}
		renderInventory()
	end

	desktop.appListeners.me_refresh = desktop.appListeners.me_connect

	desktop.appListeners.me_disconnect = function()
		connectedId = nil
		itemsCache = {}
		containersCache = {}
	end

	ix.cs.actions.App("me_scan", {})
end

----------------------------------------------------------------
-- UA Management
----------------------------------------------------------------

function ix.cs.ui.BuildUaManagementUI(desktop, content)
	local C = ix.cs.theme.col
	content:Clear()

	local tip = content:Add("DLabel")
	tip:Dock(TOP)
	tip:DockMargin(8, 8, 8, 4)
	tip:SetFont("ixCSBody")
	tip:SetTextColor(C.textDark)
	tip:SetWrap(true)
	tip:SetAutoStretchVertical(true)
	tip:SetText("Universal Account Management Service")

	local status = content:Add("DLabel")
	status:Dock(TOP)
	status:DockMargin(8, 4, 8, 4)
	status:SetFont("ixCSSmall")
	status:SetTextColor(C.textDark)
	status:SetWrap(true)
	status:SetAutoStretchVertical(true)
	status:SetText("Loading…")

	local uaidE = content:Add("DTextEntry")
	uaidE:Dock(TOP)
	uaidE:SetTall(28)
	uaidE:DockMargin(8, 4, 8, 2)
	uaidE:SetPlaceholderText("UAID (10 digits)")

	local passE = content:Add("DTextEntry")
	passE:Dock(TOP)
	passE:SetTall(28)
	passE:DockMargin(8, 2, 8, 2)
	passE:SetPlaceholderText("Password")
	passE:SetEnterAllowed(true)

	local linkBox = content:Add("DCheckBoxLabel")
	linkBox:Dock(TOP)
	linkBox:DockMargin(8, 4, 8, 2)
	linkBox:SetText("Link this OS account to UA after sign-in")
	linkBox:SetTextColor(C.textDark)
	linkBox:SetValue(true)

	local rememberBox = content:Add("DCheckBoxLabel")
	rememberBox:Dock(TOP)
	rememberBox:DockMargin(8, 2, 8, 2)
	rememberBox:SetText("Remember me on this OS account (until password reset)")
	rememberBox:SetTextColor(C.textDark)
	rememberBox:SetValue(true)

	local changeMode = false
	local primaryLabel = "SIGN IN"

	local function StyleBtn(btn, getLabel)
		btn:SetText("")
		btn:SetTall(30)
		btn.Paint = function(s, w, h)
			local label = isfunction(getLabel) and getLabel() or tostring(getLabel or "")
			surface.SetDrawColor(s:IsHovered() and C.title or C.faceDark)
			surface.DrawRect(0, 0, w, h)
			ix.cs.theme.DrawBevel(0, 0, w, h, false)
			draw.SimpleText(label, "ixCSSmall", w * 0.5, h * 0.5, s:IsHovered() and C.titleText or C.textDark, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	local function SetChangeMode(on)
		changeMode = on == true
		primaryLabel = changeMode and "CHANGE PASSWORD" or "SIGN IN"
	end

	local function RefreshProbe()
		local id = string.gsub(tostring(uaidE:GetText() or ""), "%D", "")

		if (#id == 10) then
			ix.cs.actions.App("ua_status", {uaid = id})
		else
			SetChangeMode(false)
			ix.cs.actions.App("ua_status", {})
		end
	end

	local primaryBtn = content:Add("DButton")
	primaryBtn:Dock(TOP)
	primaryBtn:DockMargin(8, 6, 8, 2)
	StyleBtn(primaryBtn, function() return primaryLabel end)
	primaryBtn.DoClick = function()
		local id = uaidE:GetText()
		local pass = passE:GetText()
		local norm = ix.cs.ua and ix.cs.ua.NormalizeUaid and select(1, ix.cs.ua.NormalizeUaid(id))

		if (!norm) then
			LocalPlayer():Notify("UAID must be exactly 10 digits (non-negative).")
			return
		end

		if (changeMode) then
			ix.cs.actions.App("ua_set_password", {
				uaid = norm,
				password = pass
			})
		else
			ix.cs.actions.App("ua_login", {
				uaid = norm,
				password = pass,
				linkAccount = linkBox:GetChecked(),
				remember = rememberBox:GetChecked()
			})
		end
	end

	passE.OnEnter = function()
		primaryBtn:DoClick()
	end

	local logoutBtn = content:Add("DButton")
	logoutBtn:Dock(TOP)
	logoutBtn:DockMargin(8, 10, 8, 2)
	StyleBtn(logoutBtn, "SIGN OUT")
	logoutBtn.DoClick = function()
		ix.cs.actions.App("ua_logout", {})
	end

	local probeTimer = "ixCSUaProbe" .. tostring(content)
	uaidE.OnChange = function()
		timer.Create(probeTimer, 0.25, 1, function()
			if (IsValid(content)) then
				RefreshProbe()
			end
		end)
	end

	desktop.appListeners = desktop.appListeners or {}

	desktop.appListeners.ua_status = function(payload)
		if (!payload.ok) then
			status:SetText(tostring(payload.error or "UA unavailable."))
			return
		end

		SetChangeMode(payload.needsPassword == true)

		local sess = payload.sessionUa

		if (sess and sess.authenticated) then
			status:SetText(string.format(
				"Session: signed in\nUAID: %s\nClearance: %d\nOS link: %s",
				tostring(sess.uaid or "?"),
				tonumber(sess.clearance) or 0,
				tostring(payload.linkedUaid or "none")
			))
		else
			status:SetText(string.format(
				"Session: signed out\nOS link: %s\nEnter your UAID and password to sign in.",
				tostring(payload.linkedUaid or "none")
			))
		end
	end

	desktop.appListeners.ua_login = function(payload)
		if (!payload.ok) then
			if (payload.error == "CREATE_PASSWORD") then
				SetChangeMode(true)
				status:SetText("No password yet. Enter a new password and press Change Password.")
			else
				if (IsValid(desktop) and desktop.PlayErrorSound) then
					desktop:PlayErrorSound()
				end

				status:SetText(tostring(payload.error or "Sign-in failed."))
			end
			return
		end

		SetChangeMode(false)
		status:SetText("Signed into UA.")
		RefreshProbe()
	end

	desktop.appListeners.ua_set_password = function(payload)
		if (!payload.ok) then
			if (IsValid(desktop) and desktop.PlayErrorSound) then
				desktop:PlayErrorSound()
			end

			status:SetText(tostring(payload.error or "Failed."))
			return
		end

		SetChangeMode(false)
		status:SetText("Password saved. Sign in with it.")
		RefreshProbe()
	end

	desktop.appListeners.ua_logout = function()
		status:SetText("Signed out of UA.")
		RefreshProbe()
	end

	RefreshProbe()
end

----------------------------------------------------------------
-- Nation Chess (red/black board; piece materials later)
----------------------------------------------------------------

function ix.cs.ui.BuildChessUI(desktop, content)
	local C = ix.cs.theme.col
	content:Clear()

	local state = {
		lobbies = {},
		board = nil,
		lobby = nil,
		youAre = nil,
		selected = nil
	}

	local pieceMats = {}

	local function PieceMat(piece)
		local path = ix.cs.chess and ix.cs.chess.PieceMaterialPath and ix.cs.chess.PieceMaterialPath(piece)

		if (!path) then
			return nil
		end

		if (pieceMats[path] != nil) then
			return pieceMats[path] or nil
		end

		local mat = Material(path, "alphatest smooth")

		if (!mat or mat:IsError()) then
			pieceMats[path] = false
			return nil
		end

		pieceMats[path] = mat
		return mat
	end

	local function SideLabel(youAre)
		if (youAre == "white") then
			return "red"
		elseif (youAre == "black") then
			return "black"
		end

		return tostring(youAre or "?")
	end

	local tip = content:Add("DLabel")
	tip:Dock(TOP)
	tip:DockMargin(8, 6, 8, 2)
	tip:SetFont("ixCSSmall")
	tip:SetTextColor(C.textDark)
	tip:SetWrap(true)
	tip:SetAutoStretchVertical(true)
	tip:SetText("")

	local profile = content:Add("DPanel")
	profile:Dock(TOP)
	profile:SetTall(32)
	profile:DockMargin(8, 2, 8, 2)
	profile:SetPaintBackground(false)

	local chessNameE = profile:Add("DTextEntry")
	chessNameE:Dock(LEFT)
	chessNameE:SetWide(180)
	chessNameE:DockMargin(0, 2, 4, 2)
	chessNameE:SetPlaceholderText("Display name (1-24)")

	local eloLbl = profile:Add("DLabel")
	eloLbl:Dock(RIGHT)
	eloLbl:SetWide(90)
	eloLbl:SetFont("ixCSSmall")
	eloLbl:SetTextColor(C.textDark)
	eloLbl:SetContentAlignment(6)
	eloLbl:SetText("ELO --")

	local saveName = profile:Add("DButton")
	saveName:Dock(LEFT)
	saveName:SetWide(100)
	saveName:DockMargin(0, 2, 4, 2)
	saveName:SetText("")
	saveName.Paint = function(s, w, h)
		surface.SetDrawColor(s:IsHovered() and C.title or C.faceDark)
		surface.DrawRect(0, 0, w, h)
		draw.SimpleText("SAVE NAME", "ixCSSmall", w * 0.5, h * 0.5, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	saveName.DoClick = function()
		ix.cs.actions.App("chess_set_name", {name = chessNameE:GetText()})
	end

	local function ApplyProfile(payload)
		if (payload.chessName != nil) then
			chessNameE:SetText(tostring(payload.chessName or ""))
		end

		if (payload.elo != nil) then
			eloLbl:SetText("ELO " .. tostring(tonumber(payload.elo) or 1200))
		elseif (payload.signedIn != true) then
			eloLbl:SetText("ELO --")
		end
	end

	local bar = content:Add("DPanel")
	bar:Dock(TOP)
	bar:SetTall(32)
	bar:DockMargin(8, 4, 8, 2)
	bar:SetPaintBackground(false)

	local function Mini(parent, label, fn)
		local b = parent:Add("DButton")
		b:Dock(LEFT)
		b:SetWide(110)
		b:DockMargin(0, 0, 4, 0)
		b:SetText("")
		b.Paint = function(s, w, h)
			surface.SetDrawColor(s:IsHovered() and C.title or C.faceDark)
			surface.DrawRect(0, 0, w, h)
			draw.SimpleText(label, "ixCSSmall", w * 0.5, h * 0.5, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		b.DoClick = fn
		return b
	end

	Mini(bar, "REFRESH", function() ix.cs.actions.App("chess_list", {}) end)
	Mini(bar, "CASUAL", function() ix.cs.actions.App("chess_create", {rated = false}) end)
	Mini(bar, "RATED", function() ix.cs.actions.App("chess_create", {rated = true}) end)
	Mini(bar, "RESIGN", function()
		if (state.lobby and state.lobby.id) then
			ix.cs.actions.App("chess_resign", {lobbyId = state.lobby.id})
		end
	end)

	local list = content:Add("DScrollPanel")
	list:Dock(LEFT)
	list:SetWide(220)
	list:DockMargin(8, 2, 4, 8)

	local boardP = content:Add("DPanel")
	boardP:Dock(FILL)
	boardP:DockMargin(4, 2, 8, 8)

	local info = boardP:Add("DLabel")
	info:Dock(TOP)
	info:SetTall(36)
	info:SetFont("ixCSSmall")
	info:SetTextColor(C.textDark)
	info:SetText("Select or create a lobby.")

	local grid = boardP:Add("DPanel")
	grid:Dock(FILL)
	grid:DockMargin(0, 4, 0, 0)

	local function RedrawList()
		list:Clear()

		for _, lobby in ipairs(state.lobbies or {}) do
			local row = list:Add("DButton")
			row:Dock(TOP)
			row:SetTall(44)
			row:DockMargin(0, 0, 0, 2)
			row:SetText("")
			row.Paint = function(s, w, h)
				surface.SetDrawColor(s:IsHovered() and C.title or C.faceDark)
				surface.DrawRect(0, 0, w, h)
				draw.SimpleText(string.format("%s  %s%s", lobby.status, lobby.hostName or "?", lobby.rated and " ★" or ""), "ixCSSmall", 6, 12, C.titleText)
				draw.SimpleText(string.format("vs %s  spec %d", lobby.guestName or "—", lobby.spectators or 0), "ixCSSmall", 6, 28, C.textDark)
			end
			row.DoClick = function()
				if (lobby.status == "open") then
					ix.cs.actions.App("chess_join", {lobbyId = lobby.id})
				else
					ix.cs.actions.App("chess_spectate", {lobbyId = lobby.id})
				end
			end
		end
	end

	local function ApplyBoard(board, lobby, youAre)
		state.board = board
		state.lobby = lobby
		state.youAre = youAre
		state.selected = nil

		if (lobby) then
			info:SetText(string.format("%s vs %s | %s | you: %s | ELO %s–%s",
				tostring(lobby.hostName), tostring(lobby.guestName or "waiting"),
				tostring(lobby.status), SideLabel(youAre),
				tostring(lobby.hostElo or "?"), tostring(lobby.guestElo or "?")))
		end

		grid:Clear()

		if (!board or !board.cells) then
			return
		end

		local cells = board.cells -- row 1 = rank 8
		local size = 0

		grid.PerformLayout = function(pnl, w, h)
			size = math.floor(math.min(w, h) / 8)
		end

		grid.Paint = function(pnl, w, h)
			size = math.floor(math.min(w, h) / 8)
			local ox = math.floor((w - size * 8) * 0.5)
			local oy = math.floor((h - size * 8) * 0.5)
			local pad = math.max(1, math.floor(size * 0.08))

			for r = 1, 8 do
				for f = 1, 8 do
					local light = ((f + r) % 2 == 0)
					-- Red / black Nation theme
					surface.SetDrawColor(light and Color(140, 36, 40) or Color(18, 18, 20))
					surface.DrawRect(ox + (f - 1) * size, oy + (r - 1) * size, size, size)

					local piece = cells[r] and cells[r][f] or ""
					local sq = string.char(96 + f) .. tostring(9 - r)

					if (state.selected == sq) then
						surface.SetDrawColor(220, 180, 60, 90)
						surface.DrawRect(ox + (f - 1) * size, oy + (r - 1) * size, size, size)
					end

					if (piece != "") then
						local mat = PieceMat(piece)
						local px = ox + (f - 1) * size + pad
						local py = oy + (r - 1) * size + pad
						local psz = size - pad * 2

						if (mat) then
							surface.SetMaterial(mat)
							surface.SetDrawColor(255, 255, 255, 255)
							surface.DrawTexturedRect(px, py, psz, psz)
						else
							local red = piece == string.upper(piece)
							draw.SimpleText(piece, "ixCSTitle",
								px + psz * 0.5, py + psz * 0.5,
								red and Color(240, 80, 70) or Color(200, 200, 200),
								TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
						end
					end
				end
			end
		end

		grid.OnMousePressed = function(pnl, code)
			if (code != MOUSE_LEFT or state.youAre == "spectate" or !state.board) then
				return
			end

			local w, h = pnl:GetWide(), pnl:GetTall()
			size = math.floor(math.min(w, h) / 8)
			local ox = math.floor((w - size * 8) * 0.5)
			local oy = math.floor((h - size * 8) * 0.5)
			local mx, my = pnl:CursorPos()
			local f = math.floor((mx - ox) / size) + 1
			local r = math.floor((my - oy) / size) + 1

			if (f < 1 or f > 8 or r < 1 or r > 8) then
				return
			end

			local sq = string.char(96 + f) .. tostring(9 - r)

			if (!state.selected) then
				state.selected = sq
			else
				ix.cs.actions.App("chess_move", {
					lobbyId = state.lobby and state.lobby.id,
					from = state.selected,
					to = sq,
					promo = "q"
				})
				state.selected = nil
			end
		end
	end

	desktop.appListeners = desktop.appListeners or {}

	desktop.appListeners.chess_list = function(payload)
		if (!payload.ok) then
			tip:SetText(tostring(payload.error or "Chess list failed."))
			return
		end

		state.lobbies = payload.lobbies or {}
		ApplyProfile(payload)
		tip:SetText(payload.signedIn and "" or "Sign into UA Management to play!")
		RedrawList()
	end

	desktop.appListeners.chess_set_name = function(payload)
		if (!payload.ok) then
			tip:SetText(tostring(payload.error or "Could not save name."))
			return
		end

		ApplyProfile(payload)
		tip:SetText("Display name saved: " .. tostring(payload.chessName or ""))
	end

	local function onOpen(payload, role)
		if (!payload.ok) then
			tip:SetText(tostring(payload.error or "Failed."))
			return
		end

		ApplyBoard(payload.board, payload.lobby, payload.youAre or role)
		ix.cs.actions.App("chess_list", {})
	end

	desktop.appListeners.chess_create = function(p) onOpen(p, "white") end
	desktop.appListeners.chess_join = function(p) onOpen(p, "black") end
	desktop.appListeners.chess_spectate = function(p) onOpen(p, "spectate") end
	desktop.appListeners.chess_move = function(payload)
		if (!payload.ok) then
			tip:SetText(tostring(payload.error or "Illegal."))
		end
	end

	desktop.appListeners.chess_event = function(payload)
		if (payload.board) then
			local lobby = payload.lobby or state.lobby

			if (lobby and payload.hostElo) then
				lobby.hostElo = payload.hostElo
				lobby.guestElo = payload.guestElo
			end

			ApplyBoard(payload.board, lobby, state.youAre)

			local st = payload.board.status

			if (st == "checkmate" or st == "stalemate" or st == "resign") then
				tip:SetText(string.format("Game over: %s | ELO %s-%s",
					tostring(st),
					tostring(payload.hostElo or (lobby and lobby.hostElo) or "?"),
					tostring(payload.guestElo or (lobby and lobby.guestElo) or "?")))
				ix.cs.actions.App("chess_list", {})
			end
		end
	end

	desktop.appListeners.chess_resign = function(payload)
		if (!payload.ok) then
			tip:SetText(tostring(payload.error or "Resign failed."))
		end
	end

	ix.cs.actions.App("chess_list", {})
end
