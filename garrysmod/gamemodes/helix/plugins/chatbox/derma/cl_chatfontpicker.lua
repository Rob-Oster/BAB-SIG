--[[--
Scrollable font picker for chat markup: alphabetical list, search, name drawn in its face.
GMod has no system font enumerator, so this uses a curated Windows-friendly list plus
any faces found under resource/fonts and the schema config font.
]]

local chatAccent = Color(200, 16, 16)
local chatLine = Color(170, 170, 170, 200)
local chatBg = Color(12, 12, 12, 245)

-- Common typefaces that CreateFont accepts on typical Windows GMod installs.
local CURATED_FACES = {
	"Arial",
	"Arial Black",
	"Bahnschrift",
	"Calibri",
	"Cambria",
	"Candara",
	"Comic Sans MS",
	"Consolas",
	"Constantia",
	"Corbel",
	"Courier New",
	"Georgia",
	"Helvetica",
	"Impact",
	"Lucida Console",
	"Lucida Sans Unicode",
	"Microsoft Sans Serif",
	"Palatino Linotype",
	"Roboto",
	"Roboto Th",
	"Segoe UI",
	"Tahoma",
	"Times New Roman",
	"Trebuchet MS",
	"Verdana",
	"VT323",
}

local previewFonts = {}
-- FontData.font is capped at 31 characters by the engine.
local MAX_FONT_FACE = 31

local function EnsurePreviewFont(face)
	face = tostring(face or "")

	-- Oversized source names can't be registered — fall back to chat font for the row.
	if (face == "" or #face > MAX_FONT_FACE) then
		return "ixChatFont"
	end

	-- Keep CreateFont ids short (CRC) so long sanitized names never blow the limit.
	local key = "ixChatFontPick_" .. util.CRC(face)

	if (!previewFonts[key]) then
		surface.CreateFont(key, {
			font = face,
			size = 18,
			extended = true,
			weight = 500,
			antialias = true
		})

		previewFonts[key] = true
	end

	return key
end

--- Builds a sorted unique list of typeface names for the picker.
-- @realm client
-- @treturn table
function ix.chat.format.GetFontFaces()
	local seen = {}
	local list = {}

	-- Collapse "After Shok" / "after_shok" / "AFTER_SHOK.ttf" into one slot.
	local function faceKey(name)
		return tostring(name):lower():gsub("%.[ot]tf$", ""):gsub("[^%w]", "")
	end

	local function add(name)
		name = tostring(name or ""):Trim()

		-- Engine rejects FontData.font longer than 31 characters.
		if (name == "" or #name > MAX_FONT_FACE) then
			return
		end

		-- Never list raw font files — only usable CreateFont face names.
		if (name:lower():match("%.[ot]tf$")) then
			return
		end

		local key = faceKey(name)

		if (key == "" or seen[key]) then
			return
		end

		seen[key] = true
		list[#list + 1] = name
	end

	if (ix.config and ix.config.Get) then
		add(ix.config.Get("font"))
		add(ix.config.Get("genericFont"))
	end

	for _, face in ipairs(CURATED_FACES) do
		add(face)
	end

	-- Addon / GMod bundled fonts. One readable face name per file (no .ttf clones).
	local files = file.Find("resource/fonts/*", "GAME") or {}

	for _, fileName in ipairs(files) do
		local base = fileName:match("(.+)%.[ot]tf$") or fileName:match("(.+)%.[oO][tT][fF]$")

		if (base) then
			if (system.IsLinux()) then
				-- Linux is more reliable with the file base / file name.
				add(base)
			else
				-- Windows wants the embedded face name; spaced labels usually match.
				add(base:gsub("[_%-]+", " "):gsub("%s+", " "):Trim())
			end
		end
	end

	hook.Run("PopulateChatboxFontFaces", add)

	table.sort(list, function(a, b)
		return a:lower() < b:lower()
	end)

	return list
end

local PANEL = {}

function PANEL:Init()
	if (IsValid(ix.gui.chatFontPicker)) then
		ix.gui.chatFontPicker:Remove()
	end

	ix.gui.chatFontPicker = self

	self:SetTitle(L("chatFontPicker") or "Select Font")
	self:SetSize(math.min(ScrW() * 0.32, 420), math.min(ScrH() * 0.55, 480))
	self:Center()
	self:MakePopup()
	self:SetBackgroundBlur(true)
	self:SetDeleteOnClose(true)

	self.Paint = function(this, w, h)
		surface.SetDrawColor(chatBg)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(chatLine)
		surface.DrawOutlinedRect(0, 0, w, h)
	end

	self.search = self:Add("DTextEntry")
	self.search:Dock(TOP)
	self.search:DockMargin(8, 8, 8, 4)
	self.search:SetTall(28)
	self.search:SetPlaceholderText(L("chatFontSearch") or "Search fonts...")
	self.search:SetUpdateOnType(true)
	self.search.Paint = function(this, w, h)
		surface.SetDrawColor(6, 6, 6, 240)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(chatLine)
		surface.DrawOutlinedRect(0, 0, w, h)
		this:DrawTextEntryText(color_white, chatAccent, color_white)
	end
	self.search.OnValueChange = function(_, value)
		self:RebuildList(value)
	end

	self.scroll = self:Add("DScrollPanel")
	self.scroll:Dock(FILL)
	self.scroll:DockMargin(8, 4, 8, 8)

	local bar = self.scroll:GetVBar()
	bar:SetWide(8)
	bar:SetHideButtons(true)
	bar.Paint = function(_, w, h)
		surface.SetDrawColor(chatLine.r, chatLine.g, chatLine.b, 60)
		surface.DrawRect(math.floor(w * 0.5), 0, 1, h)
	end
	bar.btnGrip.Paint = function(_, w, h)
		surface.SetDrawColor(chatAccent)
		surface.DrawRect(2, 0, w - 4, h)
	end

	self.faces = ix.chat.format.GetFontFaces()
	self:RebuildList("")
	self.search:RequestFocus()
end

function PANEL:RebuildList(filter)
	if (!IsValid(self.scroll)) then
		return
	end

	self.scroll:Clear()
	filter = string.lower(tostring(filter or ""):Trim())

	for _, face in ipairs(self.faces) do
		if (filter != "" and !string.find(face:lower(), filter, 1, true)) then
			continue
		end

		local preview = EnsurePreviewFont(face)
		local row = self.scroll:Add("DButton")
		row:Dock(TOP)
		row:DockMargin(0, 0, 0, 3)
		row:SetTall(28)
		row:SetText("")
		row.face = face
		row.Paint = function(this, w, h)
			surface.SetDrawColor(8, 8, 8, this:IsHovered() and 255 or 200)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(this:IsHovered() and chatAccent or chatLine)
			surface.DrawOutlinedRect(0, 0, w, h)

			draw.SimpleText(face, preview, 10, h * 0.5, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		row.DoClick = function(this)
			if (self.OnFontSelected) then
				self:OnFontSelected(this.face)
			end

			self:Close()
		end
	end
end

function PANEL:OnFontSelected(face)
end

vgui.Register("ixChatboxFontPicker", PANEL, "DFrame")
