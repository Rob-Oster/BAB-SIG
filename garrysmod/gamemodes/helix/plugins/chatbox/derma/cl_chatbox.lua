
local PLUGIN = PLUGIN

local animationTime = 0.5
local chatBorder = 32
local sizingBorder = 20
local maxChatEntries = 100

local chatAccent = Color(200, 16, 16)
local chatLine = Color(170, 170, 170, 200)

local function DrawChatTriangle(x, y, w, h, bUp)
	local poly

	if (bUp) then
		poly = {
			{x = x + w * 0.5, y = y + 2},
			{x = x + w - 2, y = y + h - 2},
			{x = x + 2, y = y + h - 2},
		}
	else
		poly = {
			{x = x + 2, y = y + 2},
			{x = x + w - 2, y = y + 2},
			{x = x + w * 0.5, y = y + h - 2},
		}
	end

	surface.SetDrawColor(chatLine)
	draw.NoTexture()
	surface.DrawPoly(poly)
end

local aeonCrestMat

local function DrawAeonCrest(x, y, size)
	local s = size or 16
	aeonCrestMat = aeonCrestMat or ix.util.GetMaterial("icon16/babylon/penrose_red.png")

	if (aeonCrestMat and !aeonCrestMat:IsError()) then
		surface.SetDrawColor(255, 255, 255, 255)
		surface.SetMaterial(aeonCrestMat)
		surface.DrawTexturedRect(x, y, s, s)
		return
	end

	-- Fallback if the material is missing.
	surface.SetDrawColor(chatAccent)
	surface.DrawRect(x, y, s, s)
end

-- called when a markup object should paint its text
local function PaintMarkupOverride(text, font, x, y, color, alignX, alignY, alpha, blk)
	alpha = alpha or 255

	if (blk and blk.href) then
		color = Color(80, 160, 255, alpha)
	end

	if (ix.option.Get("chatOutline", false)) then
		draw.SimpleTextOutlined(text, font, x, y, ColorAlpha(color, alpha), alignX, alignY, 1, Color(0, 0, 0, alpha))
	else
		surface.SetTextPos(x + 1, y + 1)
		surface.SetTextColor(0, 0, 0, alpha)
		surface.SetFont(font)
		surface.DrawText(text)

		surface.SetTextPos(x, y)
		surface.SetTextColor(color.r, color.g, color.b, alpha)
		surface.SetFont(font)
		surface.DrawText(text)
	end

	if (!blk) then
		return
	end

	surface.SetFont(font)
	local tw, th = surface.GetTextSize(text)

	if (blk.underline or blk.href) then
		surface.SetDrawColor(color.r, color.g, color.b, alpha)
		surface.DrawRect(x, y + th - 1, tw, 1)
	end

	if (blk.strike) then
		surface.SetDrawColor(color.r, color.g, color.b, alpha)
		surface.DrawRect(x, y + math.floor(th * 0.5), tw, 1)
	end
end

-- chat message
local PANEL = {}

AccessorFunc(PANEL, "fadeDelay", "FadeDelay", FORCE_NUMBER)
AccessorFunc(PANEL, "fadeDuration", "FadeDuration", FORCE_NUMBER)

function PANEL:Init()
	self.text = ""
	self.alpha = 255
	self.fadeDelay = 15
	self.fadeDuration = 5
end

function PANEL:SetMarkup(text)
	self.text = text

	local ok, markup = pcall(ix.markup.Parse, self.text, self:GetWide())

	if (!ok or !markup) then
		-- Strip tags instead of escaping them (escaping made raw <font=...> visible).
		local safe = tostring(self.text or ""):gsub("<.->", "")
		safe = safe:gsub("<", "&lt;"):gsub(">", "&gt;")
		ok, markup = pcall(ix.markup.Parse, "<font=ixChatFont>" .. safe, self:GetWide())
	end

	if (!ok or !markup) then
		self.markup = nil
		self:SetTall(16)
		return
	end

	self.markup = markup
	self.markup.onDrawText = PaintMarkupOverride

	self:SetTall(self.markup:GetHeight())
	self:SetMouseInputEnabled(true)
	self:SetCursor("arrow")

	timer.Simple(self.fadeDelay, function()
		if (!IsValid(self)) then
			return
		end

		self:CreateAnimation(self.fadeDuration, {
			index = 3,
			target = {alpha = 0}
		})
	end)
end

function PANEL:PerformLayout(width, height)
	if (!self.markup) then
		return
	end

	if ((IsValid(ix.gui.chat) and ix.gui.chat.bSizing) or width == self.markup:GetWidth()) then
		return
	end

	local ok, markup = pcall(ix.markup.Parse, self.text, width)

	if (!ok or !markup) then
		return
	end

	self.markup = markup
	self.markup.onDrawText = PaintMarkupOverride

	self:SetTall(self.markup:GetHeight())
end

function PANEL:GetHrefAt(localX, localY)
	if (!self.markup or !self.markup.blocks) then
		return
	end

	for i = 1, #self.markup.blocks do
		local blk = self.markup.blocks[i]

		if (!blk.href or !blk.text) then
			continue
		end

		local x = blk.offset.x
		local y = (blk.height or blk.thisY or 0) - (blk.thisY or 0) + blk.offset.y
		local w = blk.thisX or 0
		local h = blk.thisY or blk.height or 12

		if (localX >= x and localX <= x + w and localY >= y and localY <= y + h) then
			return blk.href
		end
	end
end

function PANEL:OnMousePressed(key)
	if (key != MOUSE_LEFT) then
		return
	end

	local x, y = self:CursorPos()
	local href = self:GetHrefAt(x, y)

	if (href) then
		local url = href:find("^https?://") and href or ("https://" .. href)
		SetClipboardText(url)
		ix.util.Notify(L("chatUrlCopied") or "URL copied to clipboard!")
	end
end

function PANEL:Think()
	if (!self.markup) then
		return
	end

	local x, y = self:CursorPos()
	self:SetCursor(self:GetHrefAt(x, y) and "hand" or "arrow")
end

function PANEL:Paint(width, height)
	local newAlpha

	-- we'll want to hide the chat while some important menus are open
	if (IsValid(ix.gui.characterMenu)) then
		newAlpha = math.min(255 - ix.gui.characterMenu.currentAlpha, self.alpha)
	elseif (IsValid(ix.gui.menu)) then
		newAlpha = math.min(255 - ix.gui.menu.currentAlpha, self.alpha)
	elseif (IsValid(ix.gui.chat) and ix.gui.chat:GetActive()) then
		newAlpha = math.max(ix.gui.chat.alpha, self.alpha)
	else
		newAlpha = self.alpha
	end

	if (newAlpha < 1 or !self.markup) then
		return
	end

	self.markup:draw(0, 0, nil, nil, newAlpha)
end

vgui.Register("ixChatMessage", PANEL, "Panel")

-- chatbox tab button
PANEL = {}

AccessorFunc(PANEL, "bActive", "Active", FORCE_BOOL)
AccessorFunc(PANEL, "bUnread", "Unread", FORCE_BOOL)

function PANEL:Init()
	self:SetFont("ixChatFont")
	self:SetContentAlignment(5)

	self.unreadAlpha = 0
end

function PANEL:SetUnread(bValue)
	self.bUnread = bValue

	self:CreateAnimation(animationTime, {
		index = 4,
		target = {unreadAlpha = bValue and 1 or 0},
		easing = "outQuint"
	})
end

function PANEL:SizeToContents()
	local width, height = self:GetContentSize()
	-- Extra tall so header tabs can sit on / overlap the chat body top edge.
	self:SetSize(width + 12, height + 8)
end

function PANEL:Paint(width, height)
	derma.SkinFunc("PaintChatboxTabButton", self, width, height)
end

vgui.Register("ixChatboxTabButton", PANEL, "DButton")

-- chatbox tab panel
-- holds all tab buttons and corresponding history panels
PANEL = {}

function PANEL:Init()
	-- holds all tab buttons (reparented under the chat header in ixChatbox:Init)
	self.buttons = self:Add("Panel")
	self.buttons:Dock(TOP)
	self.buttons:DockPadding(1, 0, 0, 0)
	self.buttons:SetTall(28)
	self.buttons.OnMousePressed = function(_, key)
		if (IsValid(ix.gui.chat)) then
			ix.gui.chat:OnMousePressed(key)
		end
	end
	self.buttons.OnMouseReleased = function()
		if (IsValid(ix.gui.chat)) then
			ix.gui.chat:OnMouseReleased()
		end
	end
	self.buttons.Paint = function(_, width, height)
		derma.SkinFunc("PaintChatboxTabs", self, width, height)
	end

	self.tabs = {}
end

--- Moves the tab button strip into another parent (header channel row).
function PANEL:AttachButtonsTo(parent)
	if (!IsValid(parent) or !IsValid(self.buttons)) then
		return
	end

	self.buttons:SetParent(parent)
	self.buttons:Dock(FILL)
	self.buttons:DockMargin(0, 0, 0, 0)
end

function PANEL:GetTabs()
	return self.tabs
end

function PANEL:AddTab(id, filter)
	local button = self.buttons:Add("ixChatboxTabButton")
	button:Dock(LEFT)
	button:DockMargin(0, 0, 2, 0)
	button:SetText(id) -- display name is also the ID
	button:SetActive(false)
	button:SetMouseInputEnabled(true)
	button:SizeToContents()
	-- Fill the header strip height so the bottom edge can overlap the body.
	button:SetTall(math.max(button:GetTall(), IsValid(self.buttons) and self.buttons:GetTall() or 28))

	button.DoClick = function(this)
		self:SetActiveTab(this:GetText())
	end

	-- Tab management lives in the gear menu now (no right-click).
	button.DoRightClick = function() end

	local panel = self:Add("ixChatboxHistory")
	panel:SetButton(button)
	panel:SetID(id)
	panel:Dock(FILL)
	panel:SetVisible(false)
	panel:SetFilter(filter or {})

	self.tabs[id] = panel

	return panel
end

function PANEL:RemoveTab(id)
	local tab = self.tabs[id]

	if (!tab) then
		return
	end

	tab:GetButton():Remove()
	tab:Remove()

	self.tabs[id] = nil

	-- add default tab if we don't have any tabs left
	if (table.IsEmpty(self.tabs)) then
		self:AddTab(L("chat"), {})
		self:SetActiveTab(L("chat"))
	elseif (id == self:GetActiveTabID()) then
		-- set a different active tab if we've removed a tab that is currently active
		self:SetActiveTab(next(self.tabs))
	end
end

function PANEL:RenameTab(id, newID)
	local tab = self.tabs[id]

	if (!tab) then
		return
	end

	tab:GetButton():SetText(newID)
	tab:GetButton():SizeToContents()

	self.tabs[id] = nil
	self.tabs[newID] = tab
end

function PANEL:SetActiveTab(id)
	local tab = self.tabs[id]

	if (!tab) then
		error("attempted to set non-existent active tab")
	end

	for _, v in ipairs(self.buttons:GetChildren()) do
		v:SetActive(v:GetText() == id)
	end

	for _, v in pairs(self.tabs) do
		v:SetVisible(v:GetID() == id)
	end

	tab:GetButton():SetUnread(false)

	self.activeTab = id
	self:OnTabChanged(tab)
end

function PANEL:GetActiveTabID()
	return self.activeTab
end

function PANEL:GetActiveTab()
	return self.tabs[self.activeTab]
end

-- called when the active tab is changed
-- `panel` is the corresponding history panel
function PANEL:OnTabChanged(panel)
end

vgui.Register("ixChatboxTabs", PANEL, "EditablePanel")

-- chatbox history panel
-- holds individual messages in a scrollable panel
PANEL = {}

AccessorFunc(PANEL, "filter", "Filter") -- blacklist of message classes
AccessorFunc(PANEL, "id", "ID", FORCE_STRING)
AccessorFunc(PANEL, "button", "Button") -- button panel that this panel corresponds to

function PANEL:Init()
	self:DockMargin(6, 4, 2, 4)
	self:SetPaintedManually(true)

	-- Reference scrollbar: thin white track, arrow buttons, solid red thumb.
	-- Hidden while chat is closed — history PaintManual would otherwise leave it visible.
	local bar = self:GetVBar()
	bar:SetWide(10)
	bar:SetHideButtons(false)
	bar:SetVisible(false)

	local function chatOpen()
		return IsValid(ix.gui.chat) and ix.gui.chat:GetActive()
	end

	bar.Paint = function(_, w, h)
		if (!chatOpen()) then
			return
		end

		surface.SetDrawColor(chatLine.r, chatLine.g, chatLine.b, 80)
		surface.DrawRect(math.floor(w * 0.5), 0, 1, h)
	end

	bar.btnUp:SetTall(10)
	bar.btnUp.Paint = function(_, w, h)
		if (!chatOpen()) then
			return
		end

		surface.SetDrawColor(8, 8, 8, 200)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(chatLine)
		surface.DrawOutlinedRect(0, 0, w, h)
		DrawChatTriangle(1, 1, w - 2, h - 2, true)
	end

	bar.btnDown:SetTall(10)
	bar.btnDown.Paint = function(_, w, h)
		if (!chatOpen()) then
			return
		end

		surface.SetDrawColor(8, 8, 8, 200)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(chatLine)
		surface.DrawOutlinedRect(0, 0, w, h)
		DrawChatTriangle(1, 1, w - 2, h - 2, false)
	end

	bar.btnGrip.Paint = function(_, w, h)
		if (!chatOpen()) then
			return
		end

		local inset = 2
		surface.SetDrawColor(chatAccent)
		surface.DrawRect(inset, 0, w - inset * 2, h)
	end

	self.entries = {}
	self.filter = {}
end

DEFINE_BASECLASS("Panel") -- DScrollPanel doesn't have SetVisible member
function PANEL:SetVisible(bState)
	self:GetCanvas():SetVisible(bState)
	BaseClass.SetVisible(self, bState)
end

DEFINE_BASECLASS("DScrollPanel")
function PANEL:PerformLayoutInternal()
	local bar = self:GetVBar()
	local bScroll = !ix.gui.chat:GetActive() or bar.Scroll == bar.CanvasSize -- only scroll when we're not at the bottom/inactive

	BaseClass.PerformLayoutInternal(self)

	if (bScroll) then
		self:ScrollToBottom()
	end
end

function PANEL:ScrollToBottom()
	local bar = self:GetVBar()
	bar:SetScroll(bar.CanvasSize)
end

-- adds a line of text as described by its elements
function PANEL:AddLine(elements, bShouldScroll)
	-- Open with the chat class font when one is set (intercom, etc). Nesting
	-- `<font=ixChatFont>` first then the class font was easy to lose once
	-- ResolveFont started remapping ix*Font names onto the chat body face.
	local startFont = (CHAT_CLASS and CHAT_CLASS.font) or "ixChatFont"
	local buffer = {
		"<font=" .. startFont .. ">"
	}

	if (ix.option.Get("chatTimestamps", false)) then
		buffer[#buffer + 1] = "<color=150,150,150>("

		buffer[#buffer + 1] = ix.date.GetHeimatTimeString(true)

		buffer[#buffer + 1] = ") "
	end

	for _, v in ipairs(elements) do
		if (type(v) == "IMaterial") then
			local texture = v:GetName()

			if (texture) then
				buffer[#buffer + 1] = string.format("<img=%s,%dx%d> ", texture, v:Width(), v:Height())
			end
		elseif (istable(v) and v.r and v.g and v.b) then
			buffer[#buffer + 1] = string.format("<color=%d,%d,%d>", v.r, v.g, v.b)
		elseif (type(v) == "Player") then
			local color = team.GetColor(v:Team())

			buffer[#buffer + 1] = string.format("<color=%d,%d,%d>%s", color.r, color.g, color.b,
				v:GetName():gsub("<", "&lt;"):gsub(">", "&gt;"))
		else
			-- Whitelisted markup tags pass through; everything else stays escaped.
			-- Legacy **italics** still converts for plain text.
			local chunk = tostring(v)

			if (ix.chat.format and ix.chat.format.Sanitize) then
				chunk = ix.chat.format.Sanitize(chunk)
			else
				chunk = chunk:gsub("<", "&lt;"):gsub(">", "&gt;")
			end

			if (ix.chat.format and ix.chat.format.FixLinkPunctuation) then
				chunk = ix.chat.format.FixLinkPunctuation(chunk)
			end

			chunk = chunk:gsub("%b**", function(value)
				local inner = value:utf8sub(2, -2)

				if (inner:find("%S")) then
					return "<i>" .. inner .. "</i>"
				end
			end)

			buffer[#buffer + 1] = chunk
		end
	end

	local markupText = table.concat(buffer)

	if (ix.chat.format and ix.chat.format.FixLinkPunctuation) then
		markupText = ix.chat.format.FixLinkPunctuation(markupText)
	end

	if (ix.chat.format and ix.chat.format.HoistMessageSize) then
		markupText = ix.chat.format.HoistMessageSize(markupText)
	end

	if (ix.chat.format and ix.chat.format.ApplyViewerAccessibility) then
		markupText = ix.chat.format.ApplyViewerAccessibility(markupText)
	end

	local panel = self:Add("ixChatMessage")
	panel:Dock(TOP)
	panel:InvalidateParent(true)
	panel:SetMarkup(markupText)

	if (#self.entries >= maxChatEntries) then
		local oldPanel = table.remove(self.entries, 1)

		if (IsValid(oldPanel)) then
			oldPanel:Remove()
		end
	end

	self.entries[#self.entries + 1] = panel
	return panel
end

vgui.Register("ixChatboxHistory", PANEL, "DScrollPanel")

PANEL = {}
DEFINE_BASECLASS("DTextEntry")

local ENTRY_PAD = 8

-- Reading-order compare for caret positions in laid-out markup.
local function CaretBefore(ax, ay, bx, by)
	if (math.abs(ay - by) > 1) then
		return ay < by
	end

	return ax < bx
end

-- When green tags are hidden they have zero width — snap paint endpoints out of
-- raw <> interiors so the highlight doesn't collapse. When tags are visible,
-- paint the exact selection (partial green labels must highlight partially).
local function ExpandSelectionAroundTags(text, selStart, selEnd)
	if (ix.option.Get("chatShowFormatting", false)) then
		return math.min(selStart, selEnd), math.max(selStart, selEnd)
	end

	text = tostring(text or "")

	if (selStart > selEnd) then
		selStart, selEnd = selEnd, selStart
	end

	for _, range in ipairs(ix.chat.format.GetTagCaretRanges(text)) do
		local tagStart, tagEnd = range[1], range[2]

		if (selStart > tagStart and selStart < tagEnd) then
			selStart = tagStart
		end

		if (selEnd > tagStart and selEnd < tagEnd) then
			selEnd = tagEnd
		end
	end

	return selStart, selEnd
end

function PANEL:Init()
	self:SetFont("ixChatFont")
	self:SetUpdateOnType(true)
	self:SetHistoryEnabled(false)
	self:SetMultiline(true)
	self:SetEnterAllowed(false)

	-- Engine TextEntry lays out raw "<tag>" widths and draws its own caret/selection.
	-- We paint live markup ourselves, so keep the engine visuals fully invisible.
	self:SetTextColor(Color(0, 0, 0, 0))
	self:SetCursorColor(Color(0, 0, 0, 0))
	self:SetHighlightColor(Color(0, 0, 0, 0))

	self.History = ix.chat.history
	self.m_bLoseFocusOnClickAway = false
	self.baseLineHeight = 20
	self.liveMarkup = nil
	self.liveMarkupKey = nil
	self.liveScrollY = 0
	self._undoStack = {}
	self._redoStack = {}
	self._undoAnchor = ""
	self._undoCaret = 0
end

local UNDO_LIMIT = 80

function PANEL:ResetHistoryBrowse()
	self.historyBrowse = nil
	self.historyDraft = nil
end

--- Remember the text from before this edit so Ctrl+Z can restore it.
-- Session-only; capped so a long compose does not grow without bound.
function PANEL:NoteUndoPoint(newText)
	newText = tostring(newText or "")

	if (self._suppressUndo) then
		self._undoAnchor = newText
		return
	end

	local prev = self._undoAnchor

	if (prev == nil) then
		prev = ""
	end

	if (prev == newText) then
		return
	end

	self._undoStack = self._undoStack or {}
	self._redoStack = {}

	local stack = self._undoStack

	stack[#stack + 1] = {
		text = prev,
		caret = self._undoCaret or 0
	}

	while (#stack > UNDO_LIMIT) do
		table.remove(stack, 1)
	end

	self._undoAnchor = newText
end

function PANEL:ApplyUndoState(state)
	local text = (state and state.text) or ""
	local caret = math.Clamp((state and state.caret) or text:utf8len(), 0, text:utf8len())

	self._suppressUndo = true
	self:SetText(text)
	self:SetCaretPos(caret)
	self:InvalidateLiveMarkup()

	if (self.ClearLiveSelection) then
		self:ClearLiveSelection()
	end

	if (self.OnValueChange) then
		self:OnValueChange(text)
	end

	self._undoAnchor = text
	self._undoCaret = caret
	self._suppressUndo = false
end

function PANEL:UndoText()
	local stack = self._undoStack

	if (!stack or #stack == 0) then
		return false
	end

	self._redoStack = self._redoStack or {}

	local redo = self._redoStack

	redo[#redo + 1] = {
		text = self:GetText() or "",
		caret = self:GetUtf8CaretPos()
	}

	while (#redo > UNDO_LIMIT) do
		table.remove(redo, 1)
	end

	self:ApplyUndoState(table.remove(stack))
	return true
end

function PANEL:RedoText()
	local redo = self._redoStack

	if (!redo or #redo == 0) then
		return false
	end

	self._undoStack = self._undoStack or {}

	local stack = self._undoStack

	stack[#stack + 1] = {
		text = self:GetText() or "",
		caret = self:GetUtf8CaretPos()
	}

	while (#stack > UNDO_LIMIT) do
		table.remove(stack, 1)
	end

	self:ApplyUndoState(table.remove(redo))
	return true
end

function PANEL:SetFont(font)
	BaseClass.SetFont(self, font)

	surface.SetFont(font)
	local _, height = surface.GetTextSize("W@")

	self.baseLineHeight = height
	self:SetTall(height + ENTRY_PAD)
	self.liveMarkupKey = nil
end

function PANEL:InvalidateLiveMarkup()
	self.liveMarkupKey = nil
	self.liveMarkup = nil
	self.liveRawToLive = nil
	self.liveRawToDisplay = nil
	self.liveString = nil
	self.liveCaretCache = nil
	self.liveCaretCheckpoints = nil
end

function PANEL:GetLiveCaretCheckpoints(text)
	if (self.liveCaretCheckpoints) then
		return self.liveCaretCheckpoints
	end

	text = text or self:GetText() or ""
	-- Prefer display-map edges so green tag labels get start/end hit stops.
	local map = self.liveRawToDisplay or self.liveRawToLive

	if (!map) then
		return {0}
	end

	local len = text:utf8len()
	local points = {0}
	local lastDisp = map[0] or 0

	for i = 1, len do
		local dispAt = map[i]

		if (dispAt == nil) then
			dispAt = lastDisp
		end

		if (dispAt != lastDisp) then
			points[#points + 1] = i
			lastDisp = dispAt
		end
	end

	if (points[#points] != len) then
		points[#points + 1] = len
	end

	self.liveCaretCheckpoints = points
	return points
end

function PANEL:GetLiveWrapWidth(width)
	return math.max((width or self:GetWide()) - 8, 32)
end

function PANEL:GetLiveMarkup(width, text)
	text = text or self:GetText() or ""
	-- Callers pass panel width; wrap width is derived once here (never subtract twice).
	local wrapW = self:GetLiveWrapWidth(width)

	local bShowTags = ix.option.Get("chatShowFormatting", false)
	local key = text .. "\0" .. tostring(wrapW) .. "\0" .. tostring(bShowTags)

	if (self.liveMarkup and self.liveMarkupKey == key) then
		return self.liveMarkup
	end

	local live, rawToLive, rawToDisplay = ix.chat.format.BuildLivePreviewEx(text, bShowTags)
	local ok, markup = pcall(ix.markup.Parse, "<font=ixChatFont>" .. live, wrapW)

	if (!ok or !markup) then
		self.liveMarkup = nil
		self.liveMarkupKey = key
		self.liveString = nil
		self.liveRawToLive = nil
		self.liveRawToDisplay = nil
		self.liveCaretCache = nil
		self.liveCaretCheckpoints = nil
		return nil
	end

	markup.onDrawText = PaintMarkupOverride
	self.liveMarkup = markup
	self.liveMarkupKey = key
	self.liveString = live
	self.liveRawToLive = rawToLive
	self.liveRawToDisplay = rawToDisplay
	self.liveCaretCheckpoints = nil

	local len = text:utf8len()
	local carets = {}

	for i = 0, len do
		carets[#carets + 1] = i
	end

	self.liveCaretCache = ix.chat.format.BuildLiveCaretCache(markup, rawToDisplay, carets)

	return markup
end

-- Visual caret from the batched live-layout cache.
function PANEL:GetLiveCaretVisual(caret, width, text)
	text = text or self:GetText() or ""
	width = width or self:GetWide()
	self:GetLiveMarkup(width, text)

	-- When tags are hidden they have zero width — park the caret on an edge.
	if (!ix.option.Get("chatShowFormatting", false)) then
		caret = ix.chat.format.SnapCaretOutOfTag(text, caret)
	end

	local cache = self.liveCaretCache

	if (cache and cache[caret]) then
		local c = cache[caret]
		return c.x, c.y, c.ch, c.lineH
	end

	-- Nearest cached checkpoint (plain indices between tag edges).
	if (cache) then
		local best, bestDist

		for idx, c in pairs(cache) do
			local dist = math.abs(idx - caret)

			if (!bestDist or dist < bestDist) then
				best, bestDist = c, dist
			end
		end

		if (best) then
			return best.x, best.y, best.ch, best.lineH
		end
	end

	return 0, 0, 16, 16
end

function PANEL:HitTestCaretAt(localX, localY)
	local text = self:GetText() or ""
	local pad = 4
	local width = self:GetWide()
	self:GetLiveMarkup(width, text)

	local scrollY = self.liveScrollY or 0
	local mx = localX - pad
	local my = localY - pad + scrollY
	local len = text:utf8len()

	if (len <= 0) then
		return 0
	end

	local points = self:GetLiveCaretCheckpoints(text)

	local function visual(i)
		local cx, cy, ch, lineH = self:GetLiveCaretVisual(i, width, text)
		lineH = math.max(lineH or ch, ch or 16)
		return cx, cy, ch, lineH
	end

	local lo, hi = 1, #points

	while (lo < hi) do
		local mid = math.floor((lo + hi + 1) * 0.5)
		local cx, cy, _, lineH = visual(points[mid])

		if (cy + lineH < my - 1) then
			lo = mid
		elseif (cy > my + 1) then
			hi = mid - 1
		elseif (cx <= mx) then
			lo = mid
		else
			hi = mid - 1
		end
	end

	local best = points[lo] or 0
	local bx, by, _, blh = visual(best)

	-- Prefer the nearer side of the glyph between this checkpoint and the next.
	local nextPt = points[lo + 1]

	if (nextPt) then
		local nx, ny, _, nlh = visual(nextPt)

		if (math.abs(ny - by) <= 1 and nx > bx) then
			local midX = (bx + nx) * 0.5

			if (mx >= midX) then
				best = nextPt
				bx, by, blh = nx, ny, nlh
			end
		end
	end

	local prevPt = points[lo - 1]

	if (prevPt and best == (points[lo] or 0)) then
		local px, py, _, plh = visual(prevPt)

		if (math.abs(py - by) <= 1 and bx > px) then
			local midX = (px + bx) * 0.5

			if (mx < midX) then
				best = prevPt
			end
		end
	end

	if (!ix.option.Get("chatShowFormatting", false)) then
		best = ix.chat.format.SnapCaretOutOfTag(text, best, mx >= bx)
	end

	return best
end

function PANEL:ApplyLiveSelection(a, b)
	a = math.Clamp(a or 0, 0, (self:GetText() or ""):utf8len())
	b = math.Clamp(b or a, 0, (self:GetText() or ""):utf8len())

	if (a > b) then
		a, b = b, a
	end

	self._fmtSelStart = (a != b) and a or nil
	self._fmtSelEnd = (a != b) and b or nil
	self._fmtCaret = b

	self:SetCaretPos(b)

	-- Do not call SetSelectedTextRange here — the engine fights live WYSIWYG
	-- layout and re-applying it in Think was causing sticky auto-highlights.
end

function PANEL:ClearLiveSelection()
	self._fmtSelStart = nil
	self._fmtSelEnd = nil
end

-- Engine caret as a utf8 character index (0 .. len), clamped to the text.
function PANEL:GetUtf8CaretPos()
	local text = self:GetText() or ""
	local charLen = text:utf8len()
	local caret = self:GetCaretPos() or 0

	if (caret < 0) then
		return 0
	end

	if (caret <= charLen) then
		return caret
	end

	-- Caret past utf8len → treat as a byte offset into the string.
	return math.Clamp((text:sub(1, caret)):utf8len(), 0, charLen)
end

function PANEL:GetSelectedPlainText()
	local a, b = self:GetSelectionRange()

	if (!a) then
		return
	end

	local text = self:GetText() or ""

	return text:utf8sub(a + 1, b)
end

function PANEL:DeleteSelectionRange()
	local a, b = self:GetSelectionRange()

	if (!a) then
		return false
	end

	local text = self:GetText() or ""
	local left = (a > 0) and text:utf8sub(1, a) or ""
	local right = text:utf8sub(b + 1)
	local nextText = left .. right

	self:SetText(nextText)
	self:InvalidateLiveMarkup()
	self:ApplyLiveSelection(a, a)

	if (self.OnValueChange) then
		self:OnValueChange(nextText)
	elseif (self.OnChange) then
		self:OnChange()
	end

	return true
end

function PANEL:EndLiveDrag()
	if (!self._liveDragging) then
		return
	end

	self._liveDragging = false
	self._fmtCaret = self:GetUtf8CaretPos()

	if (self.MouseCapture) then
		self:MouseCapture(false)
	end
end

function PANEL:OnMousePressed(code)
	if (code == MOUSE_LEFT) then
		local x, y = self:CursorPos()
		local caret = self:HitTestCaretAt(x, y)

		self:RequestFocus()
		self._liveDragAnchor = caret
		self._liveDragging = true
		self:ApplyLiveSelection(caret, caret)

		-- Capture so release outside the entry still ends the drag.
		if (self.MouseCapture) then
			self:MouseCapture(true)
		end

		-- Do not call BaseClass — engine TextEntry caret hit-testing uses raw
		-- "<tag>" widths and fights the live markup layout.
		return true
	end

	return BaseClass.OnMousePressed(self, code)
end

function PANEL:OnMouseReleased(code)
	if (code == MOUSE_LEFT) then
		self:EndLiveDrag()
		return true
	end

	if (BaseClass.OnMouseReleased) then
		return BaseClass.OnMouseReleased(self, code)
	end
end

-- Tall enough to show a full chatMax-length message at the current wrap width,
-- but never more than ~half the screen.
function PANEL:GetMaxEntryHeight()
	local font = self:GetFont() or "ixChatFont"
	local lineHeight = self.baseLineHeight or 20

	surface.SetFont(font)
	lineHeight = select(2, surface.GetTextSize("W@")) or lineHeight
	self.baseLineHeight = lineHeight

	local maxLen = tonumber(ix.config.Get("chatMax", 600)) or 600
	local maxWidth = math.max(self:GetWide() - 8, 32)
	local charW = math.max(4, select(1, surface.GetTextSize("n")))
	local charsPerLine = math.max(8, math.floor(maxWidth / charW))
	local linesForMax = math.max(1, math.ceil(maxLen / charsPerLine))
	local contentCap = linesForMax * lineHeight + ENTRY_PAD
	local screenCap = math.floor(ScrH() * 0.55)

	return math.max(lineHeight + ENTRY_PAD, math.min(contentCap, screenCap))
end

-- Same height a first typed character will request (live markup + pad).
function PANEL:GetSingleLineHeight()
	local font = self:GetFont() or "ixChatFont"
	local lineHeight = self.baseLineHeight or 20

	surface.SetFont(font)
	lineHeight = select(2, surface.GetTextSize("W@")) or lineHeight
	self.baseLineHeight = lineHeight

	local wrapW = math.max(self:GetWide() - 8, 32)
	local live = ix.chat.format.BuildLivePreview("W", false)
	local ok, sample = pcall(ix.markup.Parse, "<font=ixChatFont>" .. live, wrapW)

	if (ok and sample) then
		return math.max(sample:GetHeight() + ENTRY_PAD, lineHeight + ENTRY_PAD)
	end

	return lineHeight + ENTRY_PAD
end

function PANEL:GetDesiredTall()
	local font = self:GetFont() or "ixChatFont"
	local lineHeight = self.baseLineHeight or 20

	surface.SetFont(font)
	lineHeight = select(2, surface.GetTextSize("W@")) or lineHeight
	self.baseLineHeight = lineHeight

	local minHeight = self:GetSingleLineHeight()
	local maxHeight = self:GetMaxEntryHeight()
	local text = (self:GetText() or ""):gsub("[\r\n]+", " ")

	-- Empty / whitespace-only: keep the bar at the real one-line size so the
	-- first keypress doesn't bump the footer.
	if (text == "" or !text:find("%S")) then
		return minHeight
	end

	local markup = self:GetLiveMarkup(self:GetWide(), text)

	if (markup) then
		return math.Clamp(markup:GetHeight() + ENTRY_PAD, minHeight, maxHeight)
	end

	local maxWidth = math.max(self:GetWide() - 6, 32)
	local lines = 1

	if (ix.util and ix.util.WrapText) then
		lines = math.max(1, #ix.util.WrapText(text, maxWidth, font))
	else
		local tw = surface.GetTextSize(text)
		lines = math.max(1, math.ceil(tw / maxWidth))
	end

	return math.Clamp(lines * lineHeight + ENTRY_PAD, minHeight, maxHeight)
end

function PANEL:AllowInput(newCharacter)
	-- Multiline would insert real newlines; we only want soft wrap.
	if (newCharacter == "\n" or newCharacter == "\r") then
		return true
	end

	-- Live drag / Ctrl+A selection is not the engine selection (SetSelectedTextRange
	-- fights WYSIWYG layout), so DTextEntry will not replace it on its own.
	if (self._fmtSelStart and self._fmtSelEnd and self._fmtSelStart != self._fmtSelEnd) then
		self:DeleteSelectionRange()
	end

	local text = self:GetText()
	local maxLength = ix.config.Get("chatMax")

	-- we can't check for the proper length using utf-8 since AllowInput is called for single bytes instead of full characters
	if (string.len(text .. newCharacter) > maxLength) then
		surface.PlaySound("common/talk.wav")
		return true
	end
end

-- Called from the chatbox's OnKeyCodeTyped (entry's own handler is rebound).
-- @treturn bool true if the key was fully handled
function PANEL:HandleFormatKey(code)
	local ctrl = input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL)

	if (ctrl) then
		-- Engine selection often desyncs from live drag-select; drive clipboard ourselves.
		if (code == KEY_A) then
			local len = (self:GetText() or ""):utf8len()
			self:ApplyLiveSelection(0, len)
			return true
		end

		if (code == KEY_C or code == KEY_INSERT) then
			local selected = self:GetSelectedPlainText()

			if (selected and selected != "") then
				SetClipboardText(selected)
			end

			return true
		end

		if (code == KEY_X) then
			local selected = self:GetSelectedPlainText()

			if (selected and selected != "") then
				SetClipboardText(selected)
				self:DeleteSelectionRange()
			end

			return true
		end

		if (code == KEY_V) then
			-- Let paste replace the live selection first.
			if (self._fmtSelStart and self._fmtSelEnd) then
				self:DeleteSelectionRange()
			end

			return false
		end

		if (code == KEY_Z) then
			local shift = input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)

			if (shift) then
				self:RedoText()
			else
				self:UndoText()
			end

			return true
		end
	end

	-- Typing / arrows without shift collapse our live selection.
	local shift = input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)

	if (!shift and !ctrl and self._fmtSelStart) then
		local collapseKeys = {
			[KEY_LEFT] = true,
			[KEY_RIGHT] = true,
			[KEY_UP] = true,
			[KEY_DOWN] = true,
			[KEY_HOME] = true,
			[KEY_END] = true,
			[KEY_BACKSPACE] = true,
			[KEY_DELETE] = true
		}

		if (collapseKeys[code]) then
			if ((code == KEY_BACKSPACE or code == KEY_DELETE) and self:DeleteSelectionRange()) then
				return true
			end

			self:ClearLiveSelection()
		end
	end

	return false
end

function PANEL:OnKeyCodeTyped(code)
	if (code == KEY_ENTER or code == KEY_PAD_ENTER) then
		if (IsValid(ix.gui.chat)) then
			ix.gui.chat:OnMessageSent()
		end

		return true
	end

	if (self:HandleFormatKey(code)) then
		return true
	end

	return BaseClass.OnKeyCodeTyped(self, code)
end

function PANEL:Think()
	local text = self:GetText()
	local maxLength = ix.config.Get("chatMax", 600)

	-- Continue a drag that started in OnMousePressed only — never begin one from
	-- hover + IsMouseDown (that made the caret scrub while the mouse just moved).
	if (self._liveDragging) then
		if (!input.IsMouseDown(MOUSE_LEFT)) then
			self:EndLiveDrag()
		else
			local x, y = self:CursorPos()
			local caret = self:HitTestCaretAt(x, y)
			self:ApplyLiveSelection(self._liveDragAnchor or caret, caret)
		end
	end

	-- Track caret for toolbar buttons. Selection is owned by live drag / Ctrl+A
	-- and cleared on edit (OnValueChange) or arrows (HandleFormatKey) — not here.
	if (self:HasFocus() and !self._liveDragging) then
		local caret = self:GetUtf8CaretPos()

		-- Skip invisible interiors of raw <> tags when arrowing through them.
		if (!ix.option.Get("chatShowFormatting", false)) then
			local prev = self._fmtCaret
			local preferEnd = !prev or caret > prev
			local snapped = ix.chat.format.SnapCaretOutOfTag(text, caret, preferEnd)

			if (snapped != caret) then
				self:SetCaretPos(snapped)
				caret = snapped
			end
		end

		self._fmtCaret = caret
	end

	if ((text or "") == (self._undoAnchor or "")) then
		self._undoCaret = self:GetUtf8CaretPos()
	end

	if (text:find("[\r\n]")) then
		text = text:gsub("[\r\n]+", " ")
		self:SetText(text)
		self:SetCaretPos(text:utf8len())
		self:InvalidateLiveMarkup()
	end

	if (text:utf8len() > maxLength) then
		local newText = text:utf8sub(0, maxLength)

		self:SetText(newText)
		self:SetCaretPos(newText:utf8len())
		self:InvalidateLiveMarkup()
	end
end

function PANEL:GetSelectionRange()
	local a, b

	-- Prefer live drag-select; engine range is often empty/wrong with WYSIWYG layout.
	if (self._fmtSelStart and self._fmtSelEnd and self._fmtSelStart != self._fmtSelEnd) then
		a, b = self._fmtSelStart, self._fmtSelEnd
	elseif (self:HasFocus() and self.GetSelectedTextRange) then
		a, b = self:GetSelectedTextRange()
	end

	if (!a or !b or a == b) then
		return
	end

	return math.min(a, b), math.max(a, b)
end

-- Keep the caret line in view once the entry has hit its max height.
function PANEL:FollowCaretScroll(width, height)
	local text = self:GetText() or ""
	local pad = 4
	width = width or self:GetWide()
	height = height or self:GetTall()

	if (text == "" or !text:find("%S")) then
		self.liveScrollY = 0
		return 0
	end

	local markup = self:GetLiveMarkup(width, text)

	if (!markup) then
		self.liveScrollY = 0
		return 0
	end

	local viewH = math.max(height - pad * 2, 1)
	local contentH = markup:GetHeight()
	local maxScroll = math.max(0, contentH - viewH)
	local scroll = math.Clamp(self.liveScrollY or 0, 0, maxScroll)

	local caret = self:GetUtf8CaretPos()
	local _, cy, ch, lineH = self:GetLiveCaretVisual(caret, width, text)
	ch = math.max(ch, self.baseLineHeight or 16)
	lineH = math.max(lineH or ch, ch)

	local caretTop = cy
	local caretBottom = cy + lineH

	if (caretBottom - scroll > viewH) then
		scroll = caretBottom - viewH
	elseif (caretTop - scroll < 0) then
		scroll = caretTop
	end

	-- Prefer pinning to the bottom while typing at the end of the message.
	if (caret >= text:utf8len() - 1) then
		scroll = maxScroll
	end

	self.liveScrollY = math.Clamp(scroll, 0, maxScroll)
	return self.liveScrollY
end

function PANEL:PaintSelectionHighlight(width, pad, text, scrollY)
	local selStart, selEnd = self:GetSelectionRange()

	if (!selStart) then
		return
	end

	selStart, selEnd = ExpandSelectionAroundTags(text, selStart, selEnd)
	scrollY = scrollY or 0

	local fullMarkup = self:GetLiveMarkup(width, text)

	if (!fullMarkup) then
		return
	end

	local sx, sy, sh = self:GetLiveCaretVisual(selStart, width, text)
	local ex, ey, eh = self:GetLiveCaretVisual(selEnd, width, text)
	local lineH = math.max(sh, eh, self.baseLineHeight or 16)

	surface.SetDrawColor(chatAccent.r, chatAccent.g, chatAccent.b, 120)

	-- Prefer painting from live blocks so visible formatting marks (green tags)
	-- are covered the same way as styled text.
	if (fullMarkup and fullMarkup.blocks) then
		for _, blk in ipairs(fullMarkup.blocks) do
			if (!blk.text or blk.text == "") then
				continue
			end

			local bx = blk.offset and blk.offset.x or 0
			local by = blk.offset and blk.offset.y or 0
			local bw = blk.thisX

			if (!bw) then
				surface.SetFont(blk.font or "ixChatFont")
				bw = surface.GetTextSize(blk.text)
			end

			local bh = blk.height or lineH
			local bEndX = bx + bw

			-- Skip blocks entirely outside the selection caret range.
			if (CaretBefore(bEndX, by, sx, sy) or CaretBefore(ex, ey, bx, by)) then
				continue
			end

			local hlX, hlW = bx, bw

			if (math.abs(by - sy) <= 1 and bx < sx) then
				hlX = sx
				hlW = bEndX - sx
			end

			if (math.abs(by - ey) <= 1 and bEndX > ex) then
				hlW = ex - hlX
			end

			if (hlW > 0) then
				surface.DrawRect(pad + hlX, pad + by - scrollY, hlW, bh)
			end
		end

		return
	end

	-- Fallback: simple start→end rectangle(s).
	sy, ey = sy - scrollY, ey - scrollY
	local contentW = math.max(width - pad * 2, 1)

	if (math.abs(sy - ey) < 2) then
		surface.DrawRect(pad + sx, pad + sy, math.max(ex - sx, 2), lineH)
		return
	end

	surface.DrawRect(pad + sx, pad + sy, math.max(contentW - sx, 2), lineH)

	local y = sy + lineH

	while (y + 1 < ey) do
		surface.DrawRect(pad, pad + y, contentW, lineH)
		y = y + lineH
	end

	surface.DrawRect(pad, pad + ey, math.max(ex, 2), lineH)
end

function PANEL:PaintLiveContent(width, height)
	local text = self:GetText() or ""
	local pad = 4

	if (text == "") then
		self.liveScrollY = 0
		local placeholder = self:GetPlaceholderText()

		if (isstring(placeholder) and placeholder != "") then
			draw.SimpleText(placeholder, "ixChatFont", pad + 2, height * 0.5,
				Color(120, 120, 120), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		if (self:HasFocus() and (math.floor(CurTime() * 2.4) % 2 == 0)) then
			local lineH = self.baseLineHeight or 16
			surface.SetDrawColor(255, 255, 255, 220)
			surface.DrawRect(pad + 2, math.floor((height - lineH) * 0.5), 1, lineH)
		end

		return
	end

	local markup = self:GetLiveMarkup(width, text)

	if (!markup) then
		self:DrawTextEntryText(Color(230, 230, 230), chatAccent, color_white)
		return
	end

	local scrollY = self:FollowCaretScroll(width, height)
	local drawY = pad - scrollY

	-- Clip so scrolled lines don't spill outside the entry.
	local x, y = self:LocalToScreen(0, 0)
	render.SetScissorRect(x, y, x + width, y + height, true)

	self:PaintSelectionHighlight(width, pad, text, scrollY)
	markup:draw(pad, drawY)

	if (self:HasFocus() and (math.floor(CurTime() * 2.4) % 2 == 0)) then
		local caret = self:GetUtf8CaretPos()
		local cx, cy, ch, lineH = self:GetLiveCaretVisual(caret, width, text)
		ch = math.max(ch or 16, self.baseLineHeight or 16)
		lineH = math.max(lineH or ch, ch)
		-- Match markup text: glyphs sit on the bottom of the line box.
		local caretY = cy + math.max(0, lineH - ch)
		surface.SetDrawColor(255, 255, 255, 230)
		surface.DrawRect(pad + cx, drawY + caretY, 1, ch)
	end

	render.SetScissorRect(0, 0, 0, 0, false)
end

function PANEL:Paint(width, height)
	derma.SkinFunc("PaintChatboxEntry", self, width, height)
end

vgui.Register("ixChatboxEntry", PANEL, "DTextEntry")

-- chatbox additional command info panel
PANEL = {}

AccessorFunc(PANEL, "text", "Text", FORCE_STRING)
AccessorFunc(PANEL, "padding", "Padding", FORCE_NUMBER)
AccessorFunc(PANEL, "backgroundColor", "BackgroundColor")
AccessorFunc(PANEL, "textColor", "TextColor")

function PANEL:Init()
	self.text = ""
	self.padding = 4
	self.currentWidth = 0
	self.currentMargin = 0
	self.backgroundColor = ix.config.Get("color")
	self.textColor = color_white

	self:SetWide(0)
	self:DockMargin(0, 0, 0, 0)
end

function PANEL:SetText(text)
	self:SetVisible(true)

	if (!isstring(text) or text == "") then
		self:CreateAnimation(animationTime, {
			index = 9,
			easing = "outQuint",
			target = {
				currentWidth = 0,
				currentMargin = 0
			},

			Think = function(animation, panel)
				panel:SetWide(panel.currentWidth)
				panel:DockMargin(0, 0, panel.currentMargin, 0)
			end,

			OnComplete = function(animation, panel)
				panel:SetVisible(false)
				self.text = ""
			end
		})
	else
		text = tostring(text)

		surface.SetFont("ixChatFont")
		local textWidth = surface.GetTextSize(text)

		self:CreateAnimation(animationTime, {
			index = 9,
			easing = "outQuint",
			target = {
				currentWidth = textWidth + self.padding * 2,
				currentMargin = 4
			},

			Think = function(animation, panel)
				panel:SetWide(panel.currentWidth)
				panel:DockMargin(0, 0, panel.currentMargin, 0)
			end,
		})

		self.text = text
	end
end

function PANEL:Paint(width, height)
	derma.SkinFunc("DrawChatboxPrefixBox", self, width, height)

	surface.SetFont("ixChatFont")
	local textWidth, textHeight = surface.GetTextSize(self.text)

	surface.SetTextColor(self.textColor)
	surface.SetTextPos(width * 0.5 - textWidth * 0.5, height * 0.5 - textHeight * 0.5)
	surface.DrawText(self.text)
end

vgui.Register("ixChatboxPrefix", PANEL, "Panel")

-- chatbox command preview panel
PANEL = {}
DEFINE_BASECLASS("Panel")

AccessorFunc(PANEL, "targetHeight", "TargetHeight", FORCE_NUMBER)
AccessorFunc(PANEL, "command", "Command", FORCE_STRING)

function PANEL:Init()
	self:SetTall(0)
	self:SetVisible(false, true)

	self.height = 0
	self.targetHeight = 16
	self.margin = 0

	self.command = ""
end

function PANEL:SetCommand(command)
	-- if we're setting it to an empty command, then we'll hold the reference to the old command table to render it for the
	-- fade out animation
	if (command == "") then
		self.command = ""
		ix.chat.currentCommand = ""

		return
	end

	local commandTable = ix.command.list[command]

	if (!commandTable) then
		return
	end

	self.command = command
	self.commandTable = commandTable
	self.arguments = {}

	ix.chat.currentCommand = command:lower()
end

function PANEL:UpdateArguments(text)
	if (self.command == "") then
		ix.chat.currentArguments = {}
		return
	end

	local commandName = text:match("(/(%w+)%s)") or self.command -- we could be using a chat class prefix and not a proper command
	local givenArguments = ix.command.ExtractArgs(text:utf8sub(commandName:utf8len()))
	local commandArguments = self.commandTable.arguments or {}
	local arguments = {}

	-- we want to concat any text types so they show up as one argument at the end of the list, this is so the argument
	-- highlighting is accurate since ExtractArgs will not account because it has no type context
	for k, v in ipairs(givenArguments) do
		if (k == #commandArguments) then
			arguments[#arguments + 1] = table.concat(givenArguments, " ", k)
			break
		end

		arguments[#arguments + 1] = v
	end

	self.arguments = arguments
	ix.chat.currentArguments = table.Copy(arguments)
end

-- returns the target SetVisible value
function PANEL:IsOpen()
	return self.bOpen
end

function PANEL:SetVisible(bValue, bForce)
	if (bForce) then
		BaseClass.SetVisible(self, bValue)
		return
	end

	BaseClass.SetVisible(self, true) -- make sure this panel is visible during animation
	self.bOpen = bValue

	self:CreateAnimation(animationTime * 0.5, {
		index = 5,
		target = {
			height = bValue and self.targetHeight or 0,
			margin = bValue and 4 or 0
		},
		easing = "outQuint",

		Think = function(animation, panel)
			panel:SetTall(math.ceil(panel.height))
			panel:DockMargin(4, 0, 4, math.ceil(panel.margin))
		end,

		OnComplete = function(animation, panel)
			BaseClass.SetVisible(panel, bValue)
		end
	})
end

function PANEL:Paint(width, height)
	local command = self.commandTable

	if (!command) then
		return
	end

	local color = ix.config.Get("color")
	surface.SetFont("ixChatFont")

	-- command name
	local x = derma.SkinFunc("DrawChatboxPreviewBox", 0, 0, "/" .. command.name) + 6

	-- command arguments
	if (istable(command.arguments)) then
		for k, v in ipairs(command.arguments) do
			local bOptional = bit.band(v, ix.type.optional) > 0
			local type = bOptional and bit.bxor(v, ix.type.optional) or v

			x = x + derma.SkinFunc(
				"DrawChatboxPreviewBox", x, 0,
				-- draw text in format of <name: type> or [name: type] if it's optional
				string.format(bOptional and "[%s: %s]" or "<%s: %s>", command.argumentNames[k], ix.type[type]),
				-- fill in the color for arguments that are before the one the user is currently typing, otherwise draw a faded
				-- color instead (optional arguments will not have any background color unless it's been filled out by user)
				(k <= #self.arguments) and color or (bOptional and Color(0, 0, 0, 66) or ColorAlpha(color, 100))
			) + 6
		end
	end
end

vgui.Register("ixChatboxPreview", PANEL, "Panel")

-- chatbox autocomplete panel
-- holds and displays similar commands based on the textentry
PANEL = {}
DEFINE_BASECLASS("Panel")

AccessorFunc(PANEL, "maxEntries", "MaxEntries", FORCE_NUMBER)

function PANEL:Init()
	self:SetVisible(false, true)
	self:SetMouseInputEnabled(true)

	self.maxEntries = 20
	self.currentAlpha = 0

	self.commandIndex = 0 -- currently selected entry in command list
	self.commands = {}
	self.commandPanels = {}
end

function PANEL:GetCommands()
	return self.commands
end

function PANEL:IsOpen()
	return self.bOpen
end

function PANEL:SetVisible(bValue, bForce)
	if (bForce) then
		BaseClass.SetVisible(self, bValue)
		return
	end

	BaseClass.SetVisible(self, true) -- make sure this panel is visible during animation
	self.bOpen = bValue

	self:CreateAnimation(animationTime, {
		index = 6,
		target = {
			currentAlpha = bValue and 255 or 0
		},
		easing = "outQuint",

		Think = function(animation, panel)
			panel:SetAlpha(math.ceil(panel.currentAlpha))
		end,

		OnComplete = function(animation, panel)
			BaseClass.SetVisible(panel, bValue)

			if (!bValue) then
				self.commands = {}
			end
		end
	})
end

function PANEL:Update(text)
	local commands = ix.command.FindAll(text, true, true, true)

	self.commandIndex = 0 -- reset the command index because the command list could be different
	self.commands = {}

	for _, v in ipairs(self.commandPanels) do
		v:Remove()
	end

	self.commandPanels = {}

	-- manually loop over the found commands so we can ignore commands the user doesn't have access to
	local i = 1
	local bSelected -- just to make sure we don't reset it during the loop for whatever reason

	for _, v in ipairs(commands) do
		-- @todo chat classes aren't checked since they're done through the class's OnCanSay callback
		if (v.OnCheckAccess and !v:OnCheckAccess(LocalPlayer())) then
			continue
		end

		local panel = self:Add("ixChatboxAutocompleteEntry")
		panel:SetCommand(v)

		if (!bSelected and text:utf8lower():utf8sub(1, v.uniqueID:utf8len()) == v.uniqueID) then
			panel:SetHighlighted(true)

			self.commandIndex = i
			bSelected = true
		end

		self.commandPanels[i] = panel
		self.commands[i] = v

		if (i == self.maxEntries) then
			break
		end

		i = i + 1
	end
end

-- selects the next entry in the autocomplete if possible and returns the text that should replace the textentry
function PANEL:SelectNext()
	-- wrap back to beginning if we're past the end
	if (self.commandIndex == #self.commands) then
		self.commandIndex = 1
	else
		self.commandIndex = self.commandIndex + 1
	end

	for k, v in ipairs(self.commandPanels) do
		if (k == self.commandIndex) then
			v:SetHighlighted(true)
			self:ScrollToChild(v)
		else
			v:SetHighlighted(false)
		end
	end

	return "/" .. self.commands[self.commandIndex].uniqueID
end

function PANEL:Paint(width, height)
	ix.util.DrawBlur(self)

	surface.SetDrawColor(0, 0, 0, 200)
	surface.DrawRect(0, 0, width, height)
end

vgui.Register("ixChatboxAutocomplete", PANEL, "DScrollPanel")

-- autocomplete entry
PANEL = {}

AccessorFunc(PANEL, "bSelected", "Highlighted", FORCE_BOOL)

function PANEL:Init()
	self:Dock(TOP)

	self.name = self:Add("DLabel")
	self.name:Dock(TOP)
	self.name:DockMargin(4, 4, 0, 0)
	self.name:SetContentAlignment(4)
	self.name:SetFont("ixChatFont")
	self.name:SetTextColor(ix.config.Get("color"))
	self.name:SetExpensiveShadow(1, color_black)

	self.description = self:Add("DLabel")
	self.description:Dock(BOTTOM)
	self.description:DockMargin(4, 4, 0, 4)
	self.description:SetContentAlignment(4)
	self.description:SetFont("ixChatFont")
	self.description:SetTextColor(color_white)
	self.description:SetExpensiveShadow(1, color_black)

	self.highlightAlpha = 0
end

function PANEL:SetHighlighted(bValue)
	self:CreateAnimation(animationTime * 2, {
		index = 7,
		target = {highlightAlpha = bValue and 1 or 0},
		easing = "outQuint"
	})

	self.bHighlighted = true
end

function PANEL:SetCommand(command)
	local description = command:GetDescription()

	self.name:SetText("/" .. command.name)

	if (description and description != "") then
		self.description:SetText(command:GetDescription())
	else
		self.description:SetVisible(false)
	end

	self:SizeToContents()
	self.command = command
end

function PANEL:SizeToContents()
	local bDescriptionVisible = self.description:IsVisible()
	local _, height = self.name:GetContentSize()

	self.name:SetTall(height)

	if (bDescriptionVisible) then
		_, height = self.description:GetContentSize()
		self.description:SetTall(height)
	else
		self.description:SetTall(0)
	end

	self:SetTall(self.name:GetTall() + self.description:GetTall() + (bDescriptionVisible and 12 or 8))
end

function PANEL:Paint(width, height)
	derma.SkinFunc("PaintChatboxAutocompleteEntry", self, width, height)
end

vgui.Register("ixChatboxAutocompleteEntry", PANEL, "Panel")

-- main chatbox panel
-- this contains the text entry, tab sheets, and callbacks for other panel events
PANEL = {}

AccessorFunc(PANEL, "bActive", "Active", FORCE_BOOL)

function PANEL:Init()
	ix.gui.chat = self

	self:SetSize(self:GetDefaultSize())
	self:SetPos(self:GetDefaultPosition())

	-- Header: crest | channel tabs ......... + / gear / minimize / close
	self.header = self:Add("Panel")
	self.header:Dock(TOP)
	self.header:SetTall(30)
	-- No right pad — close button sits on the frame border.
	-- No bottom pad — tabs hang over the header/body divider.
	self.header:DockPadding(0, 2, 0, 0)
	self.header:NoClipping(true)
	self.header.Paint = function(_, w, h)
		surface.SetDrawColor(8, 8, 8, 250)
		surface.DrawRect(0, 0, w, h)

		DrawAeonCrest(8, (h - 16) * 0.5, 16)

		-- Vertical white separator after crest
		surface.SetDrawColor(chatLine)
		surface.DrawRect(30, 6, 1, h - 12)

		-- Thin white section divider under header
		surface.SetDrawColor(chatLine)
		surface.DrawRect(0, h - 1, w, 1)
	end
	self.header.OnMousePressed = ix.util.Bind(self, self.OnMousePressed)
	self.header.OnMouseReleased = ix.util.Bind(self, self.OnMouseReleased)

	local function headerIcon(text, tip, click, yNudge, dockMargin)
		local btn = self.header:Add("DButton")
		btn:Dock(RIGHT)
		btn:SetWide(24)
		btn:DockMargin(dockMargin and dockMargin[1] or 4, dockMargin and dockMargin[2] or 0,
			dockMargin and dockMargin[3] or 0, dockMargin and dockMargin[4] or 0)
		-- Paint glyph ourselves — DButton baseline drops emoji (⚙) too low.
		btn:SetText("")
		btn:SetTooltip(tip)
		btn.Paint = function(this, w, h)
			local hovered = this:IsHovered()
			surface.SetDrawColor(14, 14, 14, 240)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(hovered and chatAccent or chatLine)
			surface.DrawOutlinedRect(0, 0, w, h)

			local col = hovered and color_white or Color(200, 200, 200)
			draw.SimpleText(text, "ixChatFormatBtn", w * 0.5, h * 0.5 + (yNudge or 0),
				col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		btn.DoClick = click
		return btn
	end

	-- Dock(RIGHT) first = rightmost. Order on screen: + | ⚙ | — | ✕
	-- Close sits flush on the frame's right border (overlaps the outline).
	headerIcon("✕", L("close") or "Close", function()
		self:SetActive(false)
	end, nil, {4, 0, 0, 0})

	headerIcon("—", L("chatMinimizeFormatting") or "Minimize formatting", function()
		local nextVal = !ix.option.Get("chatShowFormatting", false)
		ix.option.Set("chatShowFormatting", nextVal)

		if (IsValid(self.entry) and self.entry.InvalidateLiveMarkup) then
			self.entry:InvalidateLiveMarkup()
		end
	end)

	-- Gear emoji sits optically low in most fonts; nudge it up a pixel.
	headerIcon("⚙", L("chatSettings"), function()
		self:OpenSettings()
	end, -2)

	self.tabAddButton = headerIcon("+", L("chatNewTab"), function()
		self:OpenNewTab()
	end)

	-- Leave room for the painted crest + separator; tabs fill the middle.
	local crestPad = self.header:Add("Panel")
	crestPad:Dock(LEFT)
	crestPad:SetWide(34)
	crestPad:SetMouseInputEnabled(false)

	self.channelRow = self.header:Add("Panel")
	self.channelRow:Dock(FILL)
	-- Hang 2px past the header so tab bottoms overlap the body top edge.
	self.channelRow:DockMargin(4, 0, 4, -2)
	self.channelRow:NoClipping(true)

	-- Footer stack: format bar (above entry) → entry. No channel row / bottom pad.
	self.footer = self:Add("Panel")
	self.footer:Dock(BOTTOM)
	self.footer:DockMargin(6, 0, 6, 4)
	self.footer:SetTall(56)
	self.footer.Paint = function(_, w, h)
		-- Thin white divider above the formatting row
		surface.SetDrawColor(chatLine)
		surface.DrawRect(0, 0, w, 1)
	end

	local entryPanel = self.footer:Add("Panel")
	entryPanel:Dock(BOTTOM)
	entryPanel:SetTall(28)
	entryPanel:DockMargin(0, 4, 0, 0)
	self.entryPanel = entryPanel
	self.baseEntryTall = 28
	self.baseFooterTall = self.footer:GetTall()
	self.entryGrowExtra = 0
	self.entryGrowApplied = 0

	self.send = entryPanel:Add("DButton")
	self.send:Dock(RIGHT)
	self.send:SetWide(28)
	self.send:DockMargin(4, 0, 0, 0)
	self.send:SetText("▶")
	self.send:SetFont("ixChatFormatBtn")
	self.send:SetTextColor(Color(12, 12, 12))
	self.send:SetTooltip(L("send") or "Send")
	self.send.Paint = function(this, w, h)
		local hovered = this:IsHovered()
		surface.SetDrawColor(hovered and Color(230, 40, 40) or chatAccent)
		surface.DrawRect(0, 0, w, h)
	end
	self.send.DoClick = function()
		self:OnMessageSent()
	end

	self.entry = entryPanel:Add("ixChatboxEntry")
	self.entry:Dock(FILL)
	self.entry:SetPlaceholderText(L("chatTypeMessage"))
	self.entry.OnValueChange = function(entry, text)
		-- Any edit collapses live selection so highlights don't stick while typing.
		if (!entry._liveDragging) then
			entry:ClearLiveSelection()
		end

		if (!entry._suppressUndo and entry.historyBrowse) then
			entry:ResetHistoryBrowse()
		end

		if (entry.NoteUndoPoint) then
			entry:NoteUndoPoint(text or "")
		end

		self:OnTextChanged(text)
		self:UpdateEntryLayout()
	end
	self.entry.OnKeyCodeTyped = ix.util.Bind(self, self.OnKeyCodeTyped)
	self.entry.OnEnter = ix.util.Bind(self, self.OnMessageSent)

	self.prefix = entryPanel:Add("ixChatboxPrefix")
	self.prefix:Dock(LEFT)

	self.formatBar = self.footer:Add("Panel")
	self.formatBar:Dock(FILL)
	self.formatBar:DockMargin(0, 4, 0, 0)

	-- Match empty-bar height to the live one-line markup size (avoids a bump on first key).
	self:SyncEntryBaseHeight(true)

	self.preview = self:Add("ixChatboxPreview")
	self.preview:SetZPos(2)
	self.preview:Dock(BOTTOM)
	self.preview:SetTargetHeight(28)

	self.tabs = self:Add("ixChatboxTabs")
	self.tabs:Dock(FILL)
	self.tabs.OnTabChanged = ix.util.Bind(self, self.OnTabChanged)
	self.tabs:AttachButtonsTo(self.channelRow)

	self.autocomplete = self.tabs:Add("ixChatboxAutocomplete")
	self.autocomplete:Dock(FILL)
	self.autocomplete:DockMargin(4, 4, 4, 4)
	self.autocomplete:SetZPos(3)

	self:RebuildFormatToolbar()

	self.alpha = 0
	self.bMinimized = false
	self:SetActive(false)

	-- luacheck: globals chat
	chat.GetChatBoxPos = function()
		return self:GetPos()
	end

	chat.GetChatBoxSize = function()
		return self:GetSize()
	end
end

function PANEL:RebuildFormatToolbar()
	if (!IsValid(self.formatBar)) then
		return
	end

	for _, child in ipairs(self.formatBar:GetChildren()) do
		child:Remove()
	end

	surface.SetFont("ixChatFormatBtn")

	for _, def in ipairs(ix.chat.format.GetToolbarButtons()) do
		local label = tostring(def.label or "")
		local textW = select(1, surface.GetTextSize(label)) or 12

		local btn = self.formatBar:Add("DButton")
		btn:Dock(LEFT)
		-- Pad so longer labels (URL, Sz) clear the outline on both sides.
		btn:SetWide(math.max(28, textW + 14))
		btn:DockMargin(0, 0, 4, 0)
		btn:SetText("")
		btn:SetTooltip(def.tip)
		btn.Paint = function(this, w, h)
			local hovered = this:IsHovered()
			surface.SetDrawColor(14, 14, 14, 240)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(hovered and chatAccent or chatLine)
			surface.DrawOutlinedRect(0, 0, w, h)

			local col = hovered and color_white or Color(200, 200, 200)
			draw.SimpleText(label, "ixChatFormatBtn", w * 0.5, h * 0.5,
				col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		-- Capture highlight on press — focus leaves the entry before DoClick.
		btn.OnMousePressed = function(this, code)
			if (IsValid(self.entry)) then
				ix.chat.format.CaptureSelection(self.entry)
			end

			DLabel.OnMousePressed(this, code)
		end
		btn.DoClick = function()
			if (IsValid(self.entry)) then
				ix.chat.format.CaptureSelection(self.entry)
			end

			ix.chat.format.ApplyButton(self.entry, def, self)
		end
	end
end

function PANEL:ApplyMinimized()
	if (self.bMinimized) then
		self.footer:SetVisible(false)
		self.preview:SetVisible(false)
		self.tabs:SetVisible(false)
		self:SetTall(self.header:GetTall() + 4)
	else
		self.footer:SetVisible(true)
		self.tabs:SetVisible(true)
		self:SetupPosition(util.JSONToTable(ix.option.Get("chatPosition", "")))
	end
end

function PANEL:OpenSettings()
	if (IsValid(ix.gui.chatSettings)) then
		ix.gui.chatSettings:Remove()
	end

	vgui.Create("ixChatboxSettings")
end

function PANEL:OpenNewTab()
	if (IsValid(ix.gui.chatTabCustomize)) then
		ix.gui.chatTabCustomize:Remove()
	end

	local panel = vgui.Create("ixChatboxTabCustomize")
	panel.OnTabCreated = ix.util.Bind(self, self.OnTabCreated)
end

function PANEL:GetDefaultSize()
	return ScrW() * 0.4, ScrH() * 0.375
end

function PANEL:GetDefaultPosition()
	return chatBorder, ScrH() - self:GetTall() - chatBorder
end

DEFINE_BASECLASS("Panel")
function PANEL:SetAlpha(amount, duration)
	self:CreateAnimation(duration or animationTime, {
		index = 1,
		target = {alpha = amount},
		easing = "outQuint",

		Think = function(animation, panel)
			BaseClass.SetAlpha(panel, panel.alpha)
		end
	})
end

function PANEL:SizingInBounds()
	local screenX, screenY = self:LocalToScreen(0, 0)
	local mouseX, mouseY = gui.MousePos()

	return mouseX > screenX + self:GetWide() - sizingBorder and mouseY > screenY + self:GetTall() - sizingBorder
end

function PANEL:DraggingInBounds()
	local _, screenY = self:LocalToScreen(0, 0)
	local mouseY = gui.MouseY()
	local headerTall = IsValid(self.header) and self.header:GetTall() or 28

	return mouseY > screenY and mouseY < screenY + headerTall
end

function PANEL:SetHistoryScrollbarsVisible(bVisible)
	if (!IsValid(self.tabs)) then
		return
	end

	for _, history in pairs(self.tabs:GetTabs()) do
		if (IsValid(history) and history.GetVBar) then
			local bar = history:GetVBar()

			if (IsValid(bar)) then
				bar:SetVisible(bVisible)
			end
		end
	end
end

function PANEL:SetActive(bActive)
	if (bActive) then
		if (self.bMinimized) then
			self.bMinimized = false
			self:ApplyMinimized()
		end

		-- Open from the resting rect so a prior clamp-grow can't leave us shifted.
		if ((self.entryGrowApplied or 0) != 0 or (self.entryGrowExtra or 0) != 0) then
			self:ResetEntryLayout()
		else
			self:CaptureRestSize()
		end

		self:SetAlpha(255)
		self:MakePopup()
		self.entry:RequestFocus()
		self:SetHistoryScrollbarsVisible(true)

		input.SetCursorPos(self:LocalToScreen(-1, -1))

		hook.Run("StartChat")
		self.prefix:SetText(hook.Run("GetChatPrefixInfo", ""))

		if (IsValid(self.footer)) then
			self.footer:SetVisible(true)
		end
	else
		-- make sure we aren't still sizing/dragging anything
		if (self.bSizing or self.DragOffset) then
			self:OnMouseReleased(MOUSE_LEFT)
		end

		self:SetHistoryScrollbarsVisible(false)
		self:SetAlpha(0)
		self:SetMouseInputEnabled(false)
		self:SetKeyboardInputEnabled(false)

		self.autocomplete:SetVisible(false)
		self.preview:SetVisible(false)
		self.entry:SetText("")
		self.preview:SetCommand("")
		self.prefix:SetText(hook.Run("GetChatPrefixInfo", ""))
		self:ResetEntryLayout()

		CloseDermaMenus()
		gui.EnableScreenClicker(false)

		hook.Run("FinishChat")
	end

	local tab = self.tabs:GetActiveTab()

	if (tab) then
		-- we'll scroll to bottom even if we're opening since the SetVisible for the textentry will shift things a bit
		tab:ScrollToBottom()
	end

	self.bActive = tobool(bActive)
end

function PANEL:SetupTabs(tabs)
	if (!tabs or table.IsEmpty(tabs)) then
		self.tabs:AddTab(L("chat"), {})
		self.tabs:SetActiveTab(L("chat"))

		return
	end

	for id, filter in pairs(tabs) do
		self.tabs:AddTab(id, filter)
	end

	self.tabs:SetActiveTab(next(tabs))
end

function PANEL:SetupPosition(info)
	local x, y, width, height

	if (!istable(info)) then
		x, y = self:GetDefaultPosition()
		width, height = self:GetDefaultSize()
	else
		-- screen size may have changed so we'll need to clamp the values
		width = math.Clamp(info[3], 32, ScrW() - chatBorder * 2)
		height = math.Clamp(info[4], 32, ScrH() - chatBorder * 2)
		x = math.Clamp(info[1], 0, ScrW() - width)
		y = math.Clamp(info[2], 0, ScrH() - height)
	end

	self.entryGrowExtra = 0
	self.entryGrowApplied = 0
	self:SetSize(width, height)
	self:SetPos(x, y)
	self:CaptureRestSize()

	PLUGIN:SavePosition()
end

function PANEL:OnMousePressed(key)
	-- Right-click management moved into the gear menu.
	if (key == MOUSE_RIGHT) then
		self:OpenSettings()
		return
	end

	if (key != MOUSE_LEFT) then
		return
	end

	-- capture the mouse if we're in bounds for sizing this panel
	if (self:SizingInBounds()) then
		self.bSizing = true
		self:MouseCapture(true)
	elseif (self:DraggingInBounds()) then
		local mouseX, mouseY = self:ScreenToLocal(gui.MousePos())

		-- mouse offset relative to the panel
		self.DragOffset = {mouseX, mouseY}
		self:MouseCapture(true)
	end
end

function PANEL:OnMouseReleased()
	self:MouseCapture(false)
	self:SetCursor("arrow")

	-- save new position/size if we were dragging/resizing
	if (self.bSizing or self.DragOffset) then
		-- Commit the dragged rect as the new resting size (peel temp growth).
		self:CaptureRestSize()
		PLUGIN:SavePosition()

		self.bSizing = nil
		self.DragOffset = nil

		-- resize chat messages to fit new width
		self:InvalidateChildren(true)

		local x, y, width, height = self:GetRestSize()

		hook.Run("ChatboxPositionChanged", x, y, width, height)
	end
end

function PANEL:Think()
	if (!self.bActive) then
		return
	end

	if (gui.IsGameUIVisible()) then
		self:SetActive(false)
		gui.HideGameUI()

		return
	end

	local mouseX = math.Clamp(gui.MouseX(), 0, ScrW())
	local mouseY = math.Clamp(gui.MouseY(), 0, ScrH())

	if (self.bSizing) then
		local x, y = self:GetPos()
		local width = math.Clamp(mouseX - x, chatBorder, ScrW() - chatBorder * 2)
		local height = math.Clamp(mouseY - y, chatBorder, ScrH() - chatBorder * 2)

		self:SetSize(width, height)
		self:SetCursor("sizenwse")
	elseif (self.DragOffset) then
		local x = math.Clamp(mouseX - self.DragOffset[1], 0, ScrW() - self:GetWide())
		local y = math.Clamp(mouseY - self.DragOffset[2], 0, ScrH() - self:GetTall())

		self:SetPos(x, y)
	elseif (self:SizingInBounds()) then
		self:SetCursor("sizenwse")
	elseif (self:DraggingInBounds()) then
		if (IsValid(self.header)) then
			self.header:SetCursor("sizeall")
		end
	else
		self:SetCursor("arrow")

		if (IsValid(self.header)) then
			self.header:SetCursor("arrow")
		end
	end
end

function PANEL:Paint(width, height)
	local tab = self.tabs:GetActiveTab()
	local alpha = self:GetAlpha()

	derma.SkinFunc("PaintChatboxBackground", self, width, height)

	if (tab) then
		-- manually paint active tab since messages handle their own alpha lifetime
		surface.SetAlphaMultiplier(1)
			tab:PaintManual()
		surface.SetAlphaMultiplier(alpha / 255)
	end

	if (alpha > 0) then
		hook.Run("PostChatboxDraw", width, height, self:GetAlpha())
	end
end

-- get the command of the current chat class in the textentry if possible
function PANEL:GetTextEntryChatClass(text)
	text = text or self.entry:GetText()

	local chatType = ix.chat.Parse(LocalPlayer(), text, true)

	if (chatType and chatType != "ic") then
		-- OOC is the only one with two slashes as its prefix, so we'll make a special case for it here
		if (chatType == "ooc") then
			return "ooc"
		end

		local class = ix.chat.classes[chatType]

		if (istable(class.prefix)) then
			for _, v in ipairs(class.prefix) do
				if (v:utf8sub(1, 1) == "/") then
					return v:utf8sub(2):utf8lower()
				end
			end
		elseif (class.prefix:utf8sub(1, 1) == "/") then
			return class.prefix:utf8sub(2):utf8lower()
		end
	end
end

-- chatbox panel hooks
-- called when the textentry value changes
function PANEL:OnTextChanged(text)
	hook.Run("ChatTextChanged", text)

	local preview = self.preview
	local autocomplete = self.autocomplete
	local chatClassCommand = self:GetTextEntryChatClass(text)

	self.prefix:SetText(hook.Run("GetChatPrefixInfo", text))

	if (chatClassCommand) then
		preview:SetCommand(chatClassCommand)
		preview:SetVisible(true)
		preview:UpdateArguments(text)

		autocomplete:SetVisible(false)
		return
	end

	local start, _, command = text:find("(/(%w+)%s)")
	command = ix.command.list[tostring(command):utf8sub(2, tostring(command):utf8len() - 1):utf8lower()]

	-- update preview if we've found a command
	if (start == 1 and command) then
		preview:SetCommand(command.uniqueID)
		preview:SetVisible(true)
		preview:UpdateArguments(text)

		-- we don't need the autocomplete because we have a command already typed out
		autocomplete:SetVisible(false)
		return
	-- if there's a slash then we're probably going to be (or are currently) typing out a command
	elseif (text:utf8sub(1, 1) == "/") then
		command = text:match("(/(%w+))") or "/"

		preview:SetVisible(false) -- we don't have a valid command yet
		autocomplete:Update(command:utf8sub(2))
		autocomplete:SetVisible(true)

		return
	end

	if (preview:GetCommand() != "") then
		preview:SetCommand("")
		preview:SetVisible(false)
	end

	if (autocomplete:IsVisible()) then
		autocomplete:SetVisible(false)
	end
end

DEFINE_BASECLASS("DTextEntry")
--- Up/down walks messages this session already sent. Plain arrows only.
function PANEL:RecallSentHistory(direction)
	local history = ix.chat.history or {}

	if (#history == 0 or !IsValid(self.entry)) then
		return false
	end

	local entry = self.entry
	local index = entry.historyBrowse

	if (!index) then
		entry.historyDraft = entry:GetText() or ""
		index = #history + 1

		entry._undoStack = entry._undoStack or {}

		local stack = entry._undoStack
		local top = stack[#stack]

		if (!top or top.text != entry.historyDraft) then
			stack[#stack + 1] = {
				text = entry.historyDraft,
				caret = entry:GetUtf8CaretPos()
			}

			while (#stack > 80) do
				table.remove(stack, 1)
			end
		end

		entry._redoStack = {}
	end

	index = index + direction

	if (index < 1) then
		index = 1
	elseif (index > #history + 1) then
		index = #history + 1
	end

	local text

	if (index > #history) then
		text = entry.historyDraft or ""
		entry:ResetHistoryBrowse()
	else
		entry.historyBrowse = index
		text = history[index] or ""
	end

	entry._suppressUndo = true
	entry:SetText(text)
	entry:SetCaretPos(text:utf8len())
	entry:InvalidateLiveMarkup()

	if (entry.ClearLiveSelection) then
		entry:ClearLiveSelection()
	end

	entry._undoAnchor = text
	entry._undoCaret = text:utf8len()

	if (entry.OnValueChange) then
		entry:OnValueChange(text)
	end

	entry._suppressUndo = false
	entry._undoAnchor = text
	return true
end

function PANEL:OnKeyCodeTyped(key)
	if (key == KEY_ENTER or key == KEY_PAD_ENTER) then
		self:OnMessageSent()
		return true
	end

	local ctrl = input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL)
	local shift = input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)

	if (!ctrl and !shift and (key == KEY_UP or key == KEY_DOWN)) then
		local direction = (key == KEY_UP) and -1 or 1

		if (self:RecallSentHistory(direction)) then
			self:UpdateEntryLayout()
			return true
		end
	end

	if (key == KEY_TAB) then
		if (self.autocomplete:IsOpen() and #self.autocomplete:GetCommands() > 0) then
			local newText = self.autocomplete:SelectNext()

			self.entry:SetText(newText)
			self.entry:SetCaretPos(newText:utf8len())
			self:UpdateEntryLayout()
		end

		return true
	end

	-- Entry owns live-select clipboard / selection collapse (bound over DTextEntry).
	if (IsValid(self.entry) and self.entry.HandleFormatKey) then
		local handled = self.entry:HandleFormatKey(key)

		if (handled) then
			self:UpdateEntryLayout()
			return true
		end
	end

	return BaseClass.OnKeyCodeTyped(self.entry, key)
end

-- Snapshot of the chatbox rect before temporary multiline growth.
-- Only call while at rest (entryGrowApplied == 0), or after a manual drag/resize.
function PANEL:CaptureRestSize()
	local x, y = self:GetPos()
	local w, h = self:GetSize()
	local applied = self.entryGrowApplied or 0

	-- If currently grown, peel off only what we actually added to the panel.
	self.restX = x
	self.restY = y + applied
	self.restW = w
	self.restH = math.max(32, h - applied)
end

function PANEL:GetRestSize()
	if (self.restH) then
		return self.restX, self.restY, self.restW, self.restH
	end

	local x, y = self:GetPos()
	local w, h = self:GetSize()
	local applied = self.entryGrowApplied or 0

	return x, y + applied, w, math.max(32, h - applied)
end

-- Match empty-bar height to the live one-line markup size (avoids a bump on first key).
function PANEL:SyncEntryBaseHeight(bInitial)
	if (!IsValid(self.entry) or !IsValid(self.entryPanel) or !IsValid(self.footer)) then
		return
	end

	-- Width may still be zero during Init — retry next frame.
	if (self.entry:GetWide() < 8) then
		timer.Simple(0, function()
			if (IsValid(self)) then
				self:SyncEntryBaseHeight(bInitial)
			end
		end)
		return
	end

	local single = self.entry:GetSingleLineHeight()
	local oldEntry = self.entryPanel:GetTall()
	local delta = single - oldEntry

	self.baseEntryTall = single

	if ((self.entryGrowApplied or 0) != 0) then
		return
	end

	if (delta == 0) then
		self:CaptureRestSize()
		return
	end

	self.entryPanel:SetTall(single)
	self.baseFooterTall = (self.baseFooterTall or self.footer:GetTall()) + delta
	self.footer:SetTall(self.baseFooterTall)

	if (bInitial) then
		local x, y = self:GetPos()
		local w, h = self:GetSize()
		local newH = math.max(32, h + delta)

		self:SetSize(w, newH)
		self:SetPos(x, math.max(0, y - delta))
	end

	self:CaptureRestSize()
end

-- Grow the entry (and chatbox) so typed text wraps onto new visual lines.
-- Panel growth is tracked separately from entry height so screen clamping cannot
-- permanently shrink/move the resting chatbox when the text is cleared/sent.
function PANEL:UpdateEntryLayout()
	if (!IsValid(self.entry) or !IsValid(self.entryPanel) or !IsValid(self.footer)) then
		return
	end

	local baseEntry = self.baseEntryTall or self.entry:GetSingleLineHeight()
	local desired = math.max(self.entry:GetDesiredTall(), baseEntry)
	local extra = desired - baseEntry

	-- Even when height is capped, keep the live preview scrolled to the caret line.
	self.entry:FollowCaretScroll(self.entry:GetWide(), desired)

	if (extra <= 0) then
		if ((self.entryGrowApplied or 0) != 0 or (self.entryGrowExtra or 0) != 0
		or self.entryPanel:GetTall() != baseEntry) then
			self:ResetEntryLayout()
		end

		return
	end

	-- Capture resting rect only while still at rest; never overwrite mid-grow.
	if ((self.entryGrowApplied or 0) == 0) then
		self:CaptureRestSize()
	elseif (!self.restH) then
		self:CaptureRestSize()
	end

	local restX, restY, restW, restH = self:GetRestSize()
	local maxH = ScrH() - chatBorder * 2
	local newH = math.Clamp(restH + extra, 32, maxH)
	local appliedExtra = newH - restH

	self.entryPanel:SetTall(desired)
	self.entryGrowExtra = extra
	self.entryGrowApplied = appliedExtra
	self.footer:SetTall((self.baseFooterTall or 56) + appliedExtra)

	self:SetSize(restW, newH)
	self:SetPos(restX, math.Clamp(restY - appliedExtra, 0, ScrH() - newH))
	self:InvalidateLayout(true)
end

function PANEL:ResetEntryLayout()
	if (!IsValid(self.entryPanel) or !IsValid(self.footer)) then
		return
	end

	local restX, restY, restW, restH = self:GetRestSize()

	self.entryPanel:SetTall(self.baseEntryTall or 28)
	self.footer:SetTall(self.baseFooterTall or 56)
	self.entryGrowExtra = 0
	self.entryGrowApplied = 0

	if (IsValid(self.entry)) then
		self.entry.liveScrollY = 0
	end

	self:SetSize(restW, restH)
	self:SetPos(
		math.Clamp(restX or 0, 0, math.max(0, ScrW() - restW)),
		math.Clamp(restY or 0, 0, math.max(0, ScrH() - restH))
	)

	-- Resting rect is authoritative again.
	self.restX, self.restY, self.restW, self.restH = restX, restY, restW, restH
end

-- called when player types something and presses enter in the textentry
function PANEL:OnMessageSent()
	local text = self.entry:GetText() or ""

	-- Soft-wrap only in the entry; sent text stays a single line.
	text = text:gsub("[\r\n]+", " "):Trim()

	if (text:find("%S")) then
		local lastEntry = ix.chat.history[#ix.chat.history]

		-- only add line to textentry history if it isn't the same message
		if (lastEntry != text) then
			if (#ix.chat.history >= 20) then
				table.remove(ix.chat.history, 1)
			end

			ix.chat.history[#ix.chat.history + 1] = text
		end

		net.Start("ixChatMessage")
			net.WriteString(text)
		net.SendToServer()
	end

	self:SetActive(false) -- textentry is set to "" in SetActive
end

-- called when the player changes the currently active tab
function PANEL:OnTabChanged(panel)
	panel:InvalidateLayout(true)
	panel:ScrollToBottom()
end

-- called when the player creates a new tab
function PANEL:OnTabCreated(id, filter)
	self.tabs:AddTab(id, filter)
	PLUGIN:SaveTabs()
end

-- called when the player updates a tab's filter
function PANEL:OnTabUpdated(id, filter, newID)
	local tab = self.tabs:GetTabs()[id]

	if (!tab) then
		return
	end

	tab:SetFilter(filter)
	self.tabs:RenameTab(id, newID)

	PLUGIN:SaveTabs()
end

-- Tab right-click is disabled; use the gear menu instead.
function PANEL:OnTabRightClick(button, tab, id)
	self:OpenSettings()
end

-- called when a message needs to be added to applicable tabs
function PANEL:AddMessage(...)
	local class = CHAT_CLASS and CHAT_CLASS.uniqueID or "notice"
	local activeTab = self.tabs:GetActiveTab()

	-- track whether or not the message was filtered out in the active tab
	local bShown = false

	if (activeTab and !activeTab:GetFilter()[class]) then
		activeTab:AddLine({...}, true)
		bShown = true
	end

	for _, v in pairs(self.tabs:GetTabs()) do
		if (v:GetID() == activeTab:GetID()) then
			continue -- we already added it to the active tab
		end

		if (!v:GetFilter()[class]) then
			v:AddLine({...}, true)

			-- mark other tabs as unread if we didn't show the message in the active tab
			if (!bShown) then
				v:GetButton():SetUnread(true)
			end
		end
	end

	if (bShown) then
		chat.PlaySound()

		-- Taskbar nudge when a message lands on the tab you're viewing while alt-tabbed.
		if (ix.option.Get("chatTaskbarFlash", true)
			and system.FlashWindow
			and (!(system.HasFocus) or !system.HasFocus())) then
			system.FlashWindow()
		end
	end
end

vgui.Register("ixChatbox", PANEL, "EditablePanel")
