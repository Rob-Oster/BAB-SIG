
local PLUGIN = PLUGIN

function PLUGIN:LoadFonts(font, genericFont)
	-- Use the resolved body face from LoadFonts (accessibility-aware), not "ixChatFont".
	local face = genericFont or font or "Roboto"
	local chatScale = ix.option.Get("chatFontScale", 1) or 1
	local globalScale = (ix.accessibility and ix.accessibility.GetGlobalFontScale
		and ix.accessibility.GetGlobalFontScale()) or 1

	surface.CreateFont("ixRadioFont", {
		font = face,
		size = math.max(1, math.floor(math.max(ScreenScale(8), 17) * chatScale * globalScale + 0.5)),
		extended = true,
		weight = 800,
		antialias = true
	})

	surface.CreateFont("ixRadioWhisperFont", {
		font = face,
		size = math.max(1, math.floor(math.max(ScreenScale(6), 16) * chatScale * globalScale + 0.5)),
		extended = true,
		weight = 1200,
		antialias = true
	})
end

local chatBorder = 32
local maxChatEntries = 50

-- radio chatbox history panel
-- holds individual messages in a scrollable panel
PANEL = {}

function PANEL:Init()
	self:DockMargin(4, 0, 4, 0) -- smaller top margin to help blend tab button/history panel transition
	self:SetPaintedManually(true)

	local bar = self:GetVBar()
	bar:SetWide(0)

	self.entries = {}
end

DEFINE_BASECLASS("Panel") -- DScrollPanel doesn't have SetVisible member
function PANEL:SetVisible(bState)
	self:GetCanvas():SetVisible(bState)
	BaseClass.SetVisible(self, bState)
end

DEFINE_BASECLASS("DScrollPanel")
function PANEL:PerformLayout(width, height)
	local bar = self:GetVBar()
	local bScroll = !ix.gui.chat:GetActive() or bar.Scroll == bar.CanvasSize -- only scroll when we're not at the bottom/inactive

	BaseClass.PerformLayout(self, width, height)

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
	local uidRaw = CHAT_CLASS and CHAT_CLASS.uniqueID
	local uid = isstring(uidRaw) and string.lower(uidRaw) or ""
	-- Same `radioYellBig` as radio_yell: larger font + tighter dock margin for scream too.
	local bYellLine = ix.config.Get("radioYellBig", true) and (uid == "radio_yell" or uid == "radio_scream")
	local bWhisperLine = ix.config.Get("radioWhisperSmall", true) and uid == "radio_whisper"

	-- Opening font: for yell/scream/whisper we must NOT follow with a second <font=ixChatFont> or it overrides the whole line.
	local startFont = "ixChatFont"
	if (bYellLine) then
		startFont = "ixRadioFont"
	elseif (bWhisperLine) then
		startFont = "ixRadioWhisperFont"
	end

	local buffer = {
		"<font=" .. startFont .. ">"
	}

	if (ix.option.Get("chatTimestamps", false)) then
		buffer[#buffer + 1] = "<color=150,150,150>("

		buffer[#buffer + 1] = ix.date.GetHeimatTimeString(true)

		buffer[#buffer + 1] = ") "
	end

	if (CHAT_CLASS and !bYellLine and !bWhisperLine) then
		buffer[#buffer + 1] = "<font="
		buffer[#buffer + 1] = CHAT_CLASS.font or "ixChatFont"
		buffer[#buffer + 1] = ">"
	end

	for _, v in ipairs(elements) do
		if (v == nil) then
			-- skip (e.g. malformed chat.AddText varargs)
		elseif (type(v) == "IMaterial") then
			local texture = v:GetName()

			if (texture) then
				buffer[#buffer + 1] = string.format("<img=%s,%dx%d> ", texture, v:Width(), v:Height())
			end
		elseif ((IsColor and IsColor(v)) or (istable(v) and isnumber(v.r) and isnumber(v.g) and isnumber(v.b))) then
			local r = math.floor(tonumber(v.r) or 255)
			local g = math.floor(tonumber(v.g) or 255)
			local b = math.floor(tonumber(v.b) or 255)
			buffer[#buffer + 1] = string.format("<color=%d,%d,%d>", r, g, b)
		elseif (type(v) == "Player") then
			local color = team.GetColor(v:Team())
			local cr = math.floor(tonumber(color.r) or 255)
			local cg = math.floor(tonumber(color.g) or 255)
			local cb = math.floor(tonumber(color.b) or 255)

			buffer[#buffer + 1] = string.format("<color=%d,%d,%d>%s", cr, cg, cb,
				(v:GetName() or ""):gsub("<", "&lt;"):gsub(">", "&gt;"))
		else
			local chunk = tostring(v)

			if (ix.chat.format and ix.chat.format.Sanitize) then
				chunk = ix.chat.format.Sanitize(chunk)
			else
				chunk = chunk:gsub("<", "&lt;"):gsub(">", "&gt;")
			end

			chunk = chunk:gsub("%b**", function(value)
				local inner = value:utf8sub(2, -2)

				if (inner and inner:find("%S")) then
					return "<i>" .. inner .. "</i>"
				end

				return value
			end)

			buffer[#buffer + 1] = chunk
		end
	end

	local panel = self:Add("ixChatMessage")
	panel:Dock(TOP)
	
	if (bYellLine) then
		panel:DockMargin(0,-2,0,0) -- Left, top, right, bottom
	end
	
	panel:InvalidateParent(true)

	local markupText = table.concat(buffer)

	if (ix.chat.format) then
		if (ix.chat.format.FixLinkPunctuation) then
			markupText = ix.chat.format.FixLinkPunctuation(markupText)
		end

		if (ix.chat.format.HoistMessageSize) then
			markupText = ix.chat.format.HoistMessageSize(markupText)
		end

		if (ix.chat.format.ApplyViewerAccessibility) then
			markupText = ix.chat.format.ApplyViewerAccessibility(markupText)
		end
	end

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

vgui.Register("radioChatboxHistory", PANEL, "DScrollPanel")

------

local PANEL = {}

AccessorFunc(PANEL, "bActive", "Active", FORCE_BOOL)

function PANEL:Init()
	self:SetSize(self:GetDefaultSize())
	self:SetPos(self:GetDefaultPosition())
	
	local histPanel = self:Add("radioChatboxHistory")
	histPanel:SetZPos(5) -- Big numbers
	histPanel:Dock(FILL)
	self.history = histPanel
	
	self.alpha = 0
	self:SetActive(false)
end

function PANEL:GetDefaultSize()
	local magicHeight = 153
	return ScrW() * 0.4, magicHeight --ScrH() * 0.2
end

function PANEL:GetDefaultPosition()
	local magicPos = 643 -- for 1080p screen this is default y positon, fuck this mess
	return chatBorder, magicPos -- ScrH() - 3 * self:GetTall() - chatBorder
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
	
	local magicHeight = 155
	local magicYPos = (643-459-16)
	self:SetSize(width, magicHeight) --0.375*height)
	self:SetPos(x, y - magicYPos) -- 0.4*height)

	--PLUGIN:SavePosition()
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

function PANEL:SetActive(bActive)
	if (bActive) then
		self:SetAlpha(255)
		self:SetVisible(true)
		self:SetMouseInputEnabled(true)
		self.history:SetMouseInputEnabled(true)
	else
		self:SetAlpha(0)
		self:SetMouseInputEnabled(false)
		self:SetKeyboardInputEnabled(false)
	end

	if (self.history) then
		-- we'll scroll to bottom even if we're opening since the SetVisible for the textentry will shift things a bit
		self.history:ScrollToBottom()
	end

	self.bActive = tobool(bActive)
end



function PANEL:Paint(width, height)
	local hist = self.history

	surface.SetAlphaMultiplier(1)

	if (IsValid(hist)) then
		hist:PaintManual()
	end

	-- Same global leak as the main chatbox. Restore it before the next panel paints.
	surface.SetAlphaMultiplier(1)
end



function PANEL:Think()
	if (IsValid(ix.gui.chat) and !ix.gui.chat.bActive) then
		self:SetActive(false)
		return
	end
	
	if (IsValid(ix.gui.chat) and ix.gui.chat.bActive and !self.bActive) then
		self:SetActive(true)
		return
	end
	
	if (!self.bActive) then
		return
	end
end

-- called when a message needs to be added to applicable tabs
function PANEL:AddMessage(...)
	local class = CHAT_CLASS and CHAT_CLASS.uniqueID or "notice"

	local bShown = false

	if (self.history) then
		self.history:AddLine({...}, true)
		bShown = true
	end

	if (bShown and !ix.config.Get("radioSounds", false)) then
		chat.PlaySound()
	end
end

vgui.Register("radioChatbox", PANEL, "EditablePanel")
