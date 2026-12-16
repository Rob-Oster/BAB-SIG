local PLUGIN = PLUGIN

ix.detdesc = ix.detdesc or {}
ix.detdesc.roster = ix.detdesc.roster or {}

local COLLAPSED_TALL = 64
local PERSISTENT_ACTION_COLOR = Color(255, 140, 0)
local EMERGENT_ACTION_COLOR = Color(255, 0, 0)
local ROW_BG = Color(20, 22, 28, 230)
local INPUT_BG = Color(24, 26, 32, 255)

local function CacheKey(charID)
	return "detDescRoster_" .. tostring(charID)
end

function PLUGIN:GetRosterCache(charID)
	charID = charID or (LocalPlayer():GetCharacter() and LocalPlayer():GetCharacter():GetID())

	if (!charID) then
		return {}
	end

	ix.detdesc.roster[charID] = ix.detdesc.roster[charID]
		or ix.data.Get(CacheKey(charID), {}, false, true, true)
		or {}

	return ix.detdesc.roster[charID]
end

function PLUGIN:SaveRosterCache(charID)
	charID = charID or (LocalPlayer():GetCharacter() and LocalPlayer():GetCharacter():GetID())

	if (!charID) then
		return
	end

	local cache = ix.detdesc.roster[charID] or {}
	ix.data.Set(CacheKey(charID), cache, false, true)
end

function PLUGIN:MergeRosterEntry(entry)
	if (!istable(entry) or !entry.id) then
		return
	end

	local character = LocalPlayer():GetCharacter()

	if (!character) then
		return
	end

	local charID = character:GetID()
	local cache = self:GetRosterCache(charID)
	cache[entry.id] = entry
	ix.detdesc.roster[charID] = cache
end

function PLUGIN:GetRosterDisplayName(entry)
	if (!istable(entry)) then
		return L("unknown")
	end

	if (entry.hasName) then
		local name = entry.fullName or entry.name

		if (isstring(name) and name != "") then
			return name
		end
	end

	if (entry.hasNick and isstring(entry.nick) and entry.nick != "") then
		return entry.nick
	end

	return L("unknown")
end

-- GMod panel Paint often ignores alpha on DrawRect, so bake 30% faction over the dark base.
local function GetFactionRowColor(factionID)
	if (factionID == nil or factionID == "" or factionID == 0) then
		return nil
	end

	local faction = ix.faction.Get(factionID)

	if (!faction) then
		local asIndex = tonumber(factionID)
		faction = asIndex and ix.faction.indices[asIndex] or ix.faction.teams[tostring(factionID)]
	end

	local color = faction and faction.color

	if (!istable(color)) then
		return nil
	end

	-- 15% faction mix (~half of the previous 30%) so tints stay muted.
	local amount = 0.15

	return Color(
		math.floor(Lerp(amount, ROW_BG.r, color.r or 255)),
		math.floor(Lerp(amount, ROW_BG.g, color.g or 255)),
		math.floor(Lerp(amount, ROW_BG.b, color.b or 255)),
		ROW_BG.a
	)
end

local function TruncateOneLine(text, maxChars)
	text = tostring(text or "")
	text = string.gsub(text, "[\r\n]+", " ")

	if (#text > maxChars) then
		return string.sub(text, 1, maxChars - 3) .. "..."
	end

	return text
end

local function MeasureWrappedLabel(label, wide)
	if (!IsValid(label) or !label:IsVisible()) then
		return 0
	end

	label:SetWide(wide)
	label:SetWrap(true)
	label:SetAutoStretchVertical(true)
	label:InvalidateLayout(true)
	label:SizeToContentsY()

	return label:GetTall()
end

--- Sanity / Languages menu style checkbox paint.
local function PaintBoolCheck(me, w, h, checked)
	local pad = 2
	local x, y, cw, ch = pad, pad, w - pad * 2, h - pad * 2
	local border = Color(78, 82, 96, 255)

	if (!checked) then
		draw.RoundedBox(5, x, y, cw, ch, INPUT_BG)
		surface.SetDrawColor(border)
		surface.DrawOutlinedRect(x, y, cw, ch, 1)
	else
		draw.RoundedBox(5, x, y, cw, ch, Color(28, 48, 34, 255))
		surface.SetDrawColor(120, 210, 140, 255)
		surface.DrawOutlinedRect(x, y, cw, ch, 1)
		draw.SimpleText("✓", "ixSmallFont", x + cw * 0.5, y + ch * 0.5 + 1, Color(200, 255, 212, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

local function ReadRosterEntry()
	return {
		id = net.ReadUInt(32),
		rev = net.ReadString(),
		name = net.ReadString(),
		nick = net.ReadString(),
		fullName = net.ReadString(),
		description = net.ReadString(),
		model = net.ReadString(),
		skin = net.ReadUInt(8),
		faction = net.ReadString(),
		detDesc = net.ReadString(),
		imageURL = net.ReadString(),
		emergentAction = net.ReadString(),
		persistentAction = net.ReadString(),
		hasName = net.ReadBool(),
		hasNick = net.ReadBool(),
		hasExam = net.ReadBool(),
		canDetDesc = net.ReadBool(),
		canImage = net.ReadBool(),
	}
end

net.Receive("ixDetDescRosterSyncChunk", function()
	local finished = net.ReadBool()
	local count = net.ReadUInt(8)

	for i = 1, count do
		local entry = ReadRosterEntry()
		PLUGIN:MergeRosterEntry(entry)
	end

	if (finished) then
		PLUGIN:SaveRosterCache()
		hook.Run("ixDetDescRosterSyncFinished")
	else
		hook.Run("ixDetDescRosterSyncProgress")
	end
end)

--- Request authoritative deltas for the current character's roster.
-- @realm client
function PLUGIN:RequestRosterSync()
	local character = LocalPlayer():GetCharacter()

	if (!character) then
		return
	end

	local cache = self:GetRosterCache(character:GetID())
	local ids = {}

	for id, entry in pairs(cache) do
		ids[#ids + 1] = {id = tonumber(id) or (entry and entry.id), rev = entry and entry.rev or ""}
	end

	net.Start("ixDetDescRosterSyncRequest")
		net.WriteUInt(#ids, 16)

		for _, row in ipairs(ids) do
			net.WriteUInt(tonumber(row.id) or 0, 32)
			net.WriteString(tostring(row.rev or ""))
		end
	net.SendToServer()
end

local function EntryMatches(entry, query, fields)
	if (query == "") then
		return true
	end

	local hay = {}

	if (fields.name and entry.hasName) then
		hay[#hay + 1] = entry.name
		hay[#hay + 1] = entry.fullName
	end

	if (fields.nick and entry.hasNick) then
		hay[#hay + 1] = entry.nick
	end

	if (fields.desc) then
		hay[#hay + 1] = entry.description
		hay[#hay + 1] = entry.emergentAction
		hay[#hay + 1] = entry.persistentAction
	end

	if (fields.detDesc and entry.canDetDesc) then
		hay[#hay + 1] = entry.detDesc
	end

	hay[#hay + 1] = PLUGIN:GetRosterDisplayName(entry)

	local q = string.lower(query)

	for _, part in ipairs(hay) do
		if (isstring(part) and part != "" and string.find(string.lower(part), q, 1, true)) then
			return true
		end
	end

	return false
end

local function OpenEntryMenu(entry)
	if (!istable(entry)) then
		return
	end

	local menu = DermaMenu()
	local title = PLUGIN:GetRosterDisplayName(entry)

	local detOption = menu:AddOption(L("detDescViewDetailed"), function()
		if (!entry.canDetDesc) then
			LocalPlayer():NotifyLocalized("detDescNoDetailed")
			return
		end

		PLUGIN:OpenDetailedDescriptionFrame(title, entry.detDesc, entry.imageURL)
	end)

	if (!entry.canDetDesc) then
		detOption:SetEnabled(false)
	end

	local imgOption = menu:AddOption(L("detDescViewImage"), function()
		if (!entry.canImage or !PLUGIN:IsValidDescriptionImageURL(entry.imageURL)) then
			LocalPlayer():NotifyLocalized("detDescNoImage")
			return
		end

		PLUGIN:OpenDescriptionImageViewer(entry.imageURL)
	end)

	if (!entry.canImage or !PLUGIN:IsValidDescriptionImageURL(entry.imageURL)) then
		imgOption:SetEnabled(false)
	end

	menu:Open()
end

local function LayoutCollapsed(row)
	local desc = TruncateOneLine(row._entry.description or "", 140)

	if (IsValid(row.emergentLbl)) then
		row.emergentLbl:SetVisible(false)
	end

	if (IsValid(row.persistentLbl)) then
		row.persistentLbl:SetVisible(false)
	end

	if (IsValid(row.descLbl)) then
		row.descLbl:SetVisible(true)
		row.descLbl:SetWrap(false)
		row.descLbl:SetAutoStretchVertical(false)
		row.descLbl:SetText(desc)
		row.descLbl:SetPos(66, 30)
		row.descLbl:SetSize(math.max(row:GetWide() - 78, 80), 22)
	end
end

local function LayoutExpanded(row)
	local entry = row._entry
	local textWide = math.max(row:GetWide() - 78, 80)
	local y = 30
	local gap = 2

	local emergent = isstring(entry.emergentAction) and entry.emergentAction or ""
	local persistent = isstring(entry.persistentAction) and entry.persistentAction or ""
	local desc = tostring(entry.description or "")

	if (IsValid(row.emergentLbl)) then
		local show = emergent != ""
		row.emergentLbl:SetVisible(show)

		if (show) then
			row.emergentLbl:SetText(emergent)
			row.emergentLbl:SetPos(66, y)
			local h = MeasureWrappedLabel(row.emergentLbl, textWide)
			row.emergentLbl:SetSize(textWide, h)
			y = y + h + gap
		end
	end

	if (IsValid(row.persistentLbl)) then
		local show = persistent != ""
		row.persistentLbl:SetVisible(show)

		if (show) then
			row.persistentLbl:SetText(persistent)
			row.persistentLbl:SetPos(66, y)
			local h = MeasureWrappedLabel(row.persistentLbl, textWide)
			row.persistentLbl:SetSize(textWide, h)
			y = y + h + gap
		end
	end

	if (IsValid(row.descLbl)) then
		row.descLbl:SetVisible(true)
		row.descLbl:SetText(desc != "" and desc or " ")
		row.descLbl:SetPos(66, y)
		local h = MeasureWrappedLabel(row.descLbl, textWide)
		row.descLbl:SetSize(textWide, h)
		y = y + h
	end

	return math.max(COLLAPSED_TALL, y + 10)
end

function PLUGIN:PopulateRosterHelpPanel(container)
	if (!IsValid(container)) then
		return
	end

	container:Clear()

	local character = LocalPlayer():GetCharacter()

	if (!character) then
		local label = container:Add("DLabel")
		label:Dock(TOP)
		label:SetText(L("detDescEmpty"))
		label:SetFont("ixMediumFont")
		label:SizeToContents()
		return
	end

	local accent = ix.config.Get("color") or Color(235, 70, 15)
	local syncing = true
	local activeQuery = nil
	local fields = {
		name = true,
		nick = true,
		desc = true,
		detDesc = true,
	}

	local intro = container:Add("DLabel")
	intro:Dock(TOP)
	intro:DockMargin(0, 0, 0, 8)
	intro:SetFont("ixMediumLightFont")
	intro:SetText(L("detDescRoster"))
	intro:SetTextColor(accent)
	intro:SetExpensiveShadow(1, color_black)
	intro:SizeToContents()

	local blurb = container:Add("DLabel")
	blurb:Dock(TOP)
	blurb:DockMargin(0, 0, 0, 6)
	blurb:SetFont("ixSmallFont")
	blurb:SetText(L("detDescRosterBlurb", character:GetName()))
	blurb:SetTextColor(Color(200, 200, 200))
	blurb:SetWrap(true)
	blurb:SetAutoStretchVertical(true)

	local searchShell = container:Add("Panel")
	searchShell:Dock(TOP)
	searchShell:DockMargin(0, 4, 0, 6)
	searchShell:SetTall(36)
	searchShell.Paint = function(_, w, h)
		surface.SetDrawColor(20, 22, 28, 230)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(60, 64, 76, 255)
		surface.DrawOutlinedRect(0, 0, w, h)
	end

	local search = searchShell:Add("DTextEntry")
	search:Dock(FILL)
	search:DockMargin(10, 6, 10, 6)
	search:SetFont("ixMediumLightFont")
	search:SetDrawLanguageID(false)
	search:SetPaintBackground(false)
	search:SetTextColor(Color(236, 238, 245))
	search:SetPlaceholderText(L("detDescRosterSearch"))
	search:SetUpdateOnType(false)

	local checkBar = container:Add("Panel")
	checkBar:Dock(TOP)
	checkBar:DockMargin(0, 0, 0, 4)
	checkBar:SetTall(28)

	local function AddSearchCheck(id, phrase)
		local line = checkBar:Add("Panel")
		line:Dock(LEFT)
		line:DockMargin(0, 0, 14, 0)
		line:SetTall(28)

		local check = line:Add("DButton")
		check:SetWide(22)
		check:Dock(LEFT)
		check:DockMargin(0, 3, 6, 3)
		check:SetText("")
		check._checked = fields[id] and true or false

		check.Paint = function(me, w, h)
			PaintBoolCheck(me, w, h, me._checked)
		end

		check.DoClick = function(me)
			me._checked = not me._checked
			fields[id] = me._checked
		end

		local nameLbl = line:Add("DLabel")
		nameLbl:SetFont("ixSmallFont")
		nameLbl:SetText(L(phrase))
		nameLbl:Dock(FILL)
		nameLbl:SetContentAlignment(4)
		nameLbl:SetTextColor(Color(210, 212, 220))
		nameLbl:SetMouseInputEnabled(false)
		nameLbl:SizeToContents()

		line:SetWide(22 + 6 + nameLbl:GetWide() + 4)
	end

	AddSearchCheck("name", "detDescSearchName")
	AddSearchCheck("nick", "detDescSearchNick")
	AddSearchCheck("desc", "detDescSearchDesc")
	AddSearchCheck("detDesc", "detDescSearchDetDesc")

	local status = container:Add("DLabel")
	status:Dock(TOP)
	status:DockMargin(0, 0, 0, 3)
	status:SetFont("ixSmallFont")
	status:SetTextColor(Color(180, 185, 195))
	status:SetText(L("detDescLoading"))
	status:SizeToContents()

	local function SetStatusText(text)
		text = tostring(text or "")
		status:SetText(text)

		if (text == "") then
			status:SetTall(0)
			status:DockMargin(0, 0, 0, 0)
		else
			status:DockMargin(0, 0, 0, 3)
			status:SizeToContents()
		end
	end

	local listWrap = container:Add("Panel")
	listWrap:Dock(TOP)
	listWrap:DockMargin(0, 0, 0, 8)

	local rows = {}
	local CHUNK_PAINT = 10

	local function SizeList()
		if (!IsValid(listWrap)) then
			return
		end

		listWrap:InvalidateLayout(true)
		listWrap:SizeToChildren(true, true)
	end

	local function ClearRows()
		for _, row in ipairs(rows) do
			if (IsValid(row)) then
				row:Remove()
			end
		end

		rows = {}
		listWrap:Clear()
		SizeList()
	end

	local function BuildVisibleList(query)
		ClearRows()

		local cache = PLUGIN:GetRosterCache(character:GetID())
		local list = {}

		for _, entry in pairs(cache) do
			if (istable(entry) and entry.id and EntryMatches(entry, query or "", fields)) then
				list[#list + 1] = entry
			end
		end

		table.sort(list, function(a, b)
			return string.lower(PLUGIN:GetRosterDisplayName(a)) < string.lower(PLUGIN:GetRosterDisplayName(b))
		end)

		if (#list == 0) then
			SetStatusText(syncing and L("detDescLoading") or ((query and query != "") and L("detDescNoResults") or L("detDescEmpty")))
			return
		end

		SetStatusText(syncing and L("detDescLoading") or "")

		local index = 1

		local function paintChunk()
			if (!IsValid(listWrap)) then
				return
			end

			local built = 0

			while (index <= #list and built < CHUNK_PAINT) do
				local entry = list[index]
				index = index + 1
				built = built + 1

				local row = listWrap:Add("DButton")
				row:Dock(TOP)
				row:DockMargin(0, 0, 0, 6)
				row:SetTall(COLLAPSED_TALL)
				row:SetText("")
				row._entry = entry
				row._expanded = false
				row._factionRowColor = GetFactionRowColor(entry.faction)
				rows[#rows + 1] = row

				local icon = row:Add("SpawnIcon")
				icon:SetSize(52, 52)
				icon:SetPos(6, 6)
				icon:SetModel(entry.model or "models/error.mdl", entry.skin or 0)
				icon:SetTooltip(false)
				icon:SetMouseInputEnabled(false)

				local nameLbl = row:Add("DLabel")
				nameLbl:SetFont("ixMediumFont")
				nameLbl:SetTextColor(color_white)
				nameLbl:SetText(PLUGIN:GetRosterDisplayName(entry))
				nameLbl:SetPos(66, 8)
				nameLbl:SizeToContents()
				nameLbl:SetMouseInputEnabled(false)

				local emergentLbl = row:Add("DLabel")
				emergentLbl:SetFont("ixSmallFont")
				emergentLbl:SetTextColor(EMERGENT_ACTION_COLOR)
				emergentLbl:SetVisible(false)
				emergentLbl:SetMouseInputEnabled(false)
				emergentLbl:SetExpensiveShadow(1, color_black)
				row.emergentLbl = emergentLbl

				local persistentLbl = row:Add("DLabel")
				persistentLbl:SetFont("ixSmallFont")
				persistentLbl:SetTextColor(PERSISTENT_ACTION_COLOR)
				persistentLbl:SetVisible(false)
				persistentLbl:SetMouseInputEnabled(false)
				persistentLbl:SetExpensiveShadow(1, color_black)
				row.persistentLbl = persistentLbl

				local descLbl = row:Add("DLabel")
				descLbl:SetFont("ixSmallFont")
				descLbl:SetTextColor(Color(190, 195, 205))
				descLbl:SetMouseInputEnabled(false)
				row.descLbl = descLbl

				LayoutCollapsed(row)

				row.Paint = function(pnl, w, h)
					local bg = pnl._factionRowColor or ROW_BG
					surface.SetDrawColor(bg.r, bg.g, bg.b, bg.a)
					surface.DrawRect(0, 0, w, h)

					if (pnl:IsHovered()) then
						surface.SetDrawColor(accent.r, accent.g, accent.b, 35)
						surface.DrawRect(0, 0, w, h)
					end

					surface.SetDrawColor(60, 64, 76, 255)
					surface.DrawOutlinedRect(0, 0, w, h)
				end

				row.DoClick = function(pnl)
					if (syncing) then
						return
					end

					if (pnl._expanded) then
						pnl._expanded = false
						LayoutCollapsed(pnl)
						pnl:SetTall(COLLAPSED_TALL)
					else
						pnl._expanded = true
						pnl:SetTall(LayoutExpanded(pnl))
					end

					SizeList()
				end

				row.DoRightClick = function()
					if (syncing) then
						return
					end

					OpenEntryMenu(entry)
				end

				row.PerformLayout = function(pnl, w)
					if (pnl._expanded) then
						local tall = LayoutExpanded(pnl)

						if (pnl:GetTall() != tall) then
							pnl:SetTall(tall)
							SizeList()
						end
					else
						LayoutCollapsed(pnl)
					end
				end
			end

			if (index <= #list) then
				timer.Simple(0, paintChunk)
			else
				SizeList()
			end
		end

		paintChunk()
	end

	search.OnEnter = function(me)
		if (syncing) then
			return
		end

		activeQuery = string.Trim(me:GetValue() or "")
		BuildVisibleList(activeQuery)
	end

	local function onSyncProgress()
		if (!IsValid(container)) then
			return
		end

		SetStatusText(L("detDescLoading"))
	end

	local function onSyncFinished()
		if (!IsValid(container)) then
			return
		end

		syncing = false
		BuildVisibleList(activeQuery or "")
	end

	hook.Add("ixDetDescRosterSyncProgress", "ixDetDescRosterPanel", onSyncProgress)
	hook.Add("ixDetDescRosterSyncFinished", "ixDetDescRosterPanel", onSyncFinished)

	container.OnRemove = function()
		hook.Remove("ixDetDescRosterSyncProgress", "ixDetDescRosterPanel")
		hook.Remove("ixDetDescRosterSyncFinished", "ixDetDescRosterPanel")
	end

	-- Show cached rows collapsed (no wrap scrunch), then pull deltas once.
	BuildVisibleList("")
	self:RequestRosterSync()
end

hook.Add("PopulateHelpMenu", "ixDetDescRoster", function(tabs)
	tabs["detDescRoster"] = function(container)
		PLUGIN:PopulateRosterHelpPanel(container)
	end
end)
