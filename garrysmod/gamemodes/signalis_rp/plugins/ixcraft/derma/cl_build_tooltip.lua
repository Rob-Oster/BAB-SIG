--[[
	Helix-styled build / deconstruct entity tooltips.
	One self-sized panel avoids dock/wrap overlap with ixTooltipRow.
]]

local COLOR_TITLE = Color(175, 45, 45, 100)
local COLOR_ADDED_HDR = Color(45, 120, 70, 100)
local COLOR_MISSING_HDR = Color(140, 45, 45, 100)
local COLOR_READY_HDR = Color(45, 120, 70, 100)
local COLOR_STATUS = Color(40, 40, 40, 100)
local COLOR_LINE = Color(255, 255, 255, 230)

local COLOR_CONSTRUCT_EMPTY = Color(160, 40, 40, 100)
local COLOR_CONSTRUCT_FILL = Color(50, 160, 70, 100)
local COLOR_DECONSTRUCT_EMPTY = Color(50, 160, 70, 100)
local COLOR_DECONSTRUCT_FILL = Color(200, 35, 35, 220)
local COLOR_EMP_SPENT_FILL = Color(200, 35, 35, 220)
local COLOR_MULT = Color(255, 230, 90, 255)

local PAD_X = 12
local PAD_Y = 8
local TITLE_H = 32
local HEADER_H = 28
local ITEM_H = 26
local STATUS_H = 26
local BAR_H = 28
local BAR_GAP = 3 -- blank gap above separator
local BAR_SEP_H = 3 -- lighter rule between content and progress bar
local MIN_WIDE = 240
local MAX_WIDE = math.floor(ScrW() * 0.28)

local COLOR_BAR_SEP = Color(210, 120, 120, 140)

local function schemaColor()
	local c = ix.config.Get("color")

	if (istable(c)) then
		return Color(c.r or 175, c.g or 45, c.b or 45, 100)
	end

	return COLOR_TITLE
end

local function itemDisplayName(uniqueID)
	local itemTable = ix.item and ix.item.Get and ix.item.Get(uniqueID)

	return (itemTable and itemTable.name) or tostring(uniqueID)
end

local function localInventoryHas(uniqueID)
	local client = LocalPlayer()
	local character = IsValid(client) and client:GetCharacter() or nil
	local inventory = character and character:GetInventory()

	if (!inventory or !uniqueID or uniqueID == "") then
		return false
	end

	local craft = ix.plugin and ix.plugin.list and ix.plugin.list["ixcraft"]
	craft = craft and craft.craft

	if (craft and craft.GetItemRequirementCount) then
		return craft.GetItemRequirementCount(inventory, uniqueID) > 0
	end

	local item = inventory:HasItem(uniqueID)

	return item != nil and item != false
end

--- Evaluate one recipe.tools entry (string, alt list, or amount options).
--- @return boolean hasAny, string presentLabel|nil, string missingLabel
local function evaluateToolEntry(toolEntry)
	local options = istable(toolEntry) and toolEntry or {toolEntry}

	if (istable(options[1])) then
		-- { { "uid", n }, ... }
		local missingParts = {}

		for _, opt in ipairs(options) do
			local uid = opt[1]
			local amt = math.max(1, math.floor(tonumber(opt[2]) or 1))
			local name = itemDisplayName(uid)

			if (localInventoryHas(uid)) then
				-- Amount-aware check when craft helper exists
				local craft = ix.plugin and ix.plugin.list and ix.plugin.list["ixcraft"]
				craft = craft and craft.craft
				local have = 1

				if (craft and craft.GetItemRequirementCount) then
					local inv = LocalPlayer():GetCharacter():GetInventory()
					have = craft.GetItemRequirementCount(inv, uid)
				end

				if (have >= amt) then
					return true, (amt > 1 and string.format("%dx  %s", amt, name) or name), nil
				end
			end

			missingParts[#missingParts + 1] = (amt > 1 and string.format("%dx %s", amt, name) or name)
		end

		return false, nil, table.concat(missingParts, " or ")
	end

	-- "tool" or { "a", "b" }
	local names = {}
	local presentName

	for _, uniqueID in ipairs(options) do
		if (!isstring(uniqueID) or uniqueID == "") then
			continue
		end

		local name = itemDisplayName(uniqueID)
		names[#names + 1] = name

		if (!presentName and localInventoryHas(uniqueID)) then
			presentName = name
		end
	end

	if (presentName) then
		return true, presentName, nil
	end

	if (#names == 0) then
		return true, nil, nil
	end

	return false, nil, table.concat(names, " or ")
end

local function collectRecipeTools(recipe, mode)
	if (mode == "deconstruct" and ix.buildable and ix.buildable.GetDeconstructTools) then
		return ix.buildable.GetDeconstructTools(recipe)
	end

	if (!istable(recipe) or !istable(recipe.tools)) then
		return {}
	end

	local out = {}

	for _, entry in pairs(recipe.tools) do
		out[#out + 1] = entry
	end

	return out
end

local function toolPresenceFingerprint(recipe, mode)
	local tools = collectRecipeTools(recipe, mode)
	local bits = {}

	for i, entry in ipairs(tools) do
		local hasAny = evaluateToolEntry(entry)
		bits[i] = hasAny and "1" or "0"
	end

	return table.concat(bits, "")
end

local function sortedRequirementKeys(requirements)
	local keys = {}

	for uniqueID in pairs(requirements or {}) do
		keys[#keys + 1] = uniqueID
	end

	table.sort(keys, function(a, b)
		return itemDisplayName(a) < itemDisplayName(b)
	end)

	return keys
end

local function wrapText(font, text, maxWidth)
	surface.SetFont(font)
	local fullW = surface.GetTextSize(text)

	if (fullW <= maxWidth) then
		return {text}, fullW, select(2, surface.GetTextSize(text))
	end

	local lines = {}
	local words = string.Explode(" ", text)
	local current = ""
	local lineH = select(2, surface.GetTextSize("Ay"))
	local widest = 0

	for _, word in ipairs(words) do
		local candidate = (current != "" and (current .. " " .. word)) or word
		local tw = surface.GetTextSize(candidate)

		if (tw > maxWidth and current != "") then
			lines[#lines + 1] = current
			widest = math.max(widest, surface.GetTextSize(current))
			current = word
		else
			current = candidate
		end
	end

	if (current != "") then
		lines[#lines + 1] = current
		widest = math.max(widest, surface.GetTextSize(current))
	end

	if (#lines == 0) then
		lines[1] = text
		widest = fullW
	end

	return lines, widest, lineH
end

local function measureText(font, text)
	surface.SetFont(font)
	return surface.GetTextSize(text)
end

local function drawTextShadowed(font, text, x, y, color)
	surface.SetFont(font)
	surface.SetTextColor(0, 0, 0, 200)
	surface.SetTextPos(x + 1, y + 1)
	surface.DrawText(text)
	surface.SetTextColor(color.r, color.g, color.b, color.a or 255)
	surface.SetTextPos(x, y)
	surface.DrawText(text)
end

function ix.buildmode.GetLocalConstructionMultiplier()
	local client = LocalPlayer()
	local character = IsValid(client) and client:GetCharacter() or nil

	if (!character or !ix.buildmode.GetConstructionHitPoints) then
		return 0
	end

	return math.max(0, math.floor(tonumber(ix.buildmode.GetConstructionHitPoints(character)) or 0))
end

--- Keep build/deconstruct tips anchored near the entity instead of Helix's
--- right-half clamp / weapon-raised center flip (which looks like flickering).
function ix.buildmode.StabilizeEntityTooltip(tooltip)
	if (!IsValid(tooltip)) then
		return
	end

	tooltip.ixBuildStableTip = true
	tooltip.bHideArrowWhenRaised = false

	tooltip.Think = function(self)
		if (self.bClosing or !IsValid(self.entity)) then
			return
		end

		local ent = self.entity
		local center = ent:LocalToWorld(ent:OBBCenter())
		local screen = center:ToScreen()

		-- Invalid screen coords while the entity is off-screen / still streaming in.
		if (screen.visible == false) then
			return
		end

		local x = math.floor(screen.x + 40)
		local y = math.floor(screen.y - self:GetTall() * 0.5)
		local maxX = math.max(8, ScrW() - self:GetWide() - 8)
		local maxY = math.max(8, ScrH() - self:GetTall() - 8)

		x = math.Clamp(x, 8, maxX)
		y = math.Clamp(y, 8, maxY)

		self:SetPos(x, y)
	end
end

local PANEL = {}

function PANEL:Init()
	self:Dock(TOP)
	self:SetPaintedManually(true)
	self.entity = nil
	self.mode = "construct" -- construct | deconstruct
	self.displayProgress = 0
	self.blocks = {}
	self.contentW = MIN_WIDE
	self.contentH = TITLE_H + BAR_H
end

function PANEL:SetEntity(ent)
	self.entity = ent
end

function PANEL:SetMode(mode)
	self.mode = mode or "construct"
end

function PANEL:BuildBlocks()
	local ent = self.entity
	local blocks = {}
	local wide = MIN_WIDE
	local titleFont = "ixSmallFont"
	local wrapLimit = MAX_WIDE - PAD_X * 2

	if (!IsValid(ent)) then
		self.blocks = blocks
		return
	end

	local function pushTitle(text, color)
		local lines, textW, lineH = wrapText(titleFont, text, wrapLimit)
		local titleH = (#lines * lineH) + (PAD_Y * 2)
		wide = math.max(wide, math.min(MAX_WIDE, textW + PAD_X * 2))

		blocks[#blocks + 1] = {
			kind = "title",
			lines = lines,
			color = color,
			font = titleFont,
			lineH = lineH,
			height = math.max(TITLE_H, titleH),
		}
	end

	local function pushHeader(text, color)
		blocks[#blocks + 1] = {
			kind = "header",
			text = text,
			color = color,
			font = "ixSmallFont",
			height = HEADER_H,
		}
		wide = math.max(wide, select(1, measureText("ixSmallFont", text)) + PAD_X * 2)
	end

	local function pushItem(text, color)
		blocks[#blocks + 1] = {
			kind = "item",
			text = text,
			font = "ixSmallFont",
			height = ITEM_H,
			color = color,
		}
		wide = math.max(wide, select(1, measureText("ixSmallFont", text)) + PAD_X * 2 + 4)
	end

	if (self.mode == "deconstruct") then
		local recipe = (ix.emplacement and ix.emplacement.GetRecipe and ix.emplacement.GetRecipe(ent))
			or (ix.buildable and ix.buildable.GetRecipe and ix.buildable.GetRecipe(ent.GetRecipeID and ent:GetRecipeID() or ""))
		local isOre = (ix.ore and ix.ore.IsOreEntity and ix.ore.IsOreEntity(ent))
			or (ix.ore and ix.ore.IsOreRecipe and ix.ore.IsOreRecipe(recipe))
		local character = LocalPlayer():GetCharacter()
		local titleText

		if (isOre) then
			if (ix.ore.CanIdentifyOre and ix.ore.CanIdentifyOre(character)) then
				titleText = (ix.ore.GetEntityTooltipTitle and ix.ore.GetEntityTooltipTitle(ent, recipe))
					or (ent.GetDisplayName and ent:GetDisplayName())
					or (recipe and recipe.name)
					or "Ore Deposit"
			else
				titleText = (ix.ore.HIDDEN_TITLE or "Ore Deposit")
			end
		else
			titleText = (ent.GetDisplayName and ent:GetDisplayName())
				or (recipe and recipe.name)
				or "Deconstructing"
		end

		pushTitle(titleText, COLOR_DECONSTRUCT_FILL)

		local oreStatus = "Can be Mined"

		if (isOre) then
			local points = tonumber(ent.GetDeconstructPoints and ent:GetDeconstructPoints()) or 0
			local surveying = (ent.GetDeconstructing and ent:GetDeconstructing()) and points <= 0

			if (surveying) then
				oreStatus = "Surveying"
			end
		end

		pushHeader(isOre and oreStatus or "Deconstruction in progress", COLOR_STATUS)

		if (isOre) then
			local desc

			if (ix.ore.CanIdentifyOre and ix.ore.CanIdentifyOre(character)) then
				desc = (ix.ore.GetEntityTooltipDescription and ix.ore.GetEntityTooltipDescription(ent, recipe))
					or (recipe and recipe.description)
					or ""
			else
				desc = ix.ore.HIDDEN_DESCRIPTION
					or "Some sort of mineral deposit. It could be useful, but you can't tell what it is."
			end

			if (isstring(desc) and desc != "") then
				local descLines = wrapText("ixSmallFont", desc, wrapLimit)

				for _, line in ipairs(descLines) do
					pushItem(line)
				end
			end
		end

		if (isOre and ix.ore.INFO_SKILLS) then
			pushHeader("Information Skills", COLOR_ADDED_HDR)

			for _, entry in ipairs(ix.ore.INFO_SKILLS) do
				local have = ix.ore.GetSubskill and ix.ore.GetSubskill(character, entry.id) or 0
				local need = tonumber(entry.level) or 0
				local ok = have >= need
				local label = string.format("%s %d", entry.name or entry.id, need)

				pushItem(label, ok and Color(90, 220, 120, 255) or Color(220, 80, 80, 255))
			end
		end

		local toolsHave = {}
		local toolsNeed = {}

		for _, entry in ipairs(collectRecipeTools(recipe, "deconstruct")) do
			local hasAny, presentLabel, missingLabel = evaluateToolEntry(entry)

			if (hasAny and presentLabel) then
				toolsHave[#toolsHave + 1] = presentLabel
			elseif (!hasAny and missingLabel) then
				toolsNeed[#toolsNeed + 1] = missingLabel
			end
		end

		if (#toolsHave > 0) then
			pushHeader("Tools Present:", COLOR_ADDED_HDR)

			for _, text in ipairs(toolsHave) do
				pushItem(text)
			end
		end

		if (#toolsNeed > 0) then
			pushHeader("Tools Missing:", COLOR_MISSING_HDR)

			for _, text in ipairs(toolsNeed) do
				pushItem(text)
			end
		end
	elseif (self.mode == "emplacement") then
		local def = ent.GetIxDef and ent:GetIxDef() or nil
		local gunItem = def and def.gunItem and ix.item.list and ix.item.list[def.gunItem]
		local mountItem = def and def.mountItem and ix.item.list and ix.item.list[def.mountItem]
		local titleText = (gunItem and gunItem.name)
			or (ent.GetDisplayName and ent:GetDisplayName())
			or (def and def.name)
			or "Emplacement"

		pushTitle(titleText, schemaColor())

		-- def.description is the full mounted blurb when provided; otherwise gun + mount line.
		local desc = (def and isstring(def.description) and def.description != "" and def.description) or nil

		if (!desc) then
			desc = (gunItem and gunItem.description) or ""
			local mountName = (mountItem and mountItem.name) or "emplacement mount"
			local mountLine = string.format("It is currently seated on a %s.", string.lower(mountName))

			if (desc != "") then
				desc = desc .. " " .. mountLine
			else
				desc = mountLine
			end
		end

		local descLines = wrapText("ixSmallFont", desc, wrapLimit)

		for _, line in ipairs(descLines) do
			blocks[#blocks + 1] = {
				kind = "item",
				text = line,
				font = "ixSmallFont",
				height = ITEM_H,
			}
			wide = math.max(wide, select(1, measureText("ixSmallFont", line)) + PAD_X * 2 + 4)
		end

		local ammo = math.max(0, tonumber(ent.GetAmmo and ent:GetAmmo()) or 0)
		local spent = ent.GetIxSpentCasing and ent:GetIxSpentCasing() or false
		local capacity = tonumber(def and def.capacity) or 0

		if (ent.EmplacementType == "Cannon" or capacity < 0) then
			capacity = 1
		end

		capacity = math.max(1, capacity)

		-- Spent casing still occupies the breech - show 1/1 but mark safe.
		local displayAmmo = (spent and ammo <= 0) and 1 or ammo

		pushHeader(string.format("Ammunition: %d / %d", math.min(displayAmmo, capacity), capacity), COLOR_STATUS)
	else
		local recipe = ix.buildmode and ix.buildmode.GetRecipe(ent:GetRecipeID())
		local titleText = (recipe and recipe.name) or "Build Site"

		pushTitle(titleText, schemaColor())

		local requirements = (recipe and recipe.requirements) or {}
		local deposited = ent.GetDepositedTable and ent:GetDepositedTable() or {}
		local keys = sortedRequirementKeys(requirements)
		local added = {}
		local missing = {}

		for _, uniqueID in ipairs(keys) do
			local need = math.max(0, math.floor(tonumber(requirements[uniqueID]) or 0))
			local have = math.max(0, math.floor(tonumber(deposited[uniqueID]) or 0))
			local name = itemDisplayName(uniqueID)

			if (have > 0) then
				local shown = need > 0 and math.min(have, need) or have
				added[#added + 1] = string.format("%dx  %s", shown, name)
			end

			local remain = need - have

			if (remain > 0) then
				missing[#missing + 1] = string.format("%dx  %s", remain, name)
			end
		end

		local toolsHave = {}
		local toolsNeed = {}

		for _, entry in ipairs(collectRecipeTools(recipe, "construct")) do
			local hasAny, presentLabel, missingLabel = evaluateToolEntry(entry)

			if (hasAny and presentLabel) then
				toolsHave[#toolsHave + 1] = presentLabel
			elseif (!hasAny and missingLabel) then
				toolsNeed[#toolsNeed + 1] = missingLabel
			end
		end

		if (#added > 0) then
			pushHeader("Items Added:", COLOR_ADDED_HDR)

			for _, text in ipairs(added) do
				pushItem(text)
			end
		end

		if (#toolsHave > 0) then
			pushHeader("Tools Present:", COLOR_ADDED_HDR)

			for _, text in ipairs(toolsHave) do
				pushItem(text)
			end
		end

		if (#missing > 0) then
			pushHeader("Items Missing:", COLOR_MISSING_HDR)

			for _, text in ipairs(missing) do
				pushItem(text)
			end
		elseif (#keys > 0) then
			pushHeader("Ready!", COLOR_READY_HDR)
		end

		if (#toolsNeed > 0) then
			pushHeader("Tools Missing:", COLOR_MISSING_HDR)

			for _, text in ipairs(toolsNeed) do
				pushItem(text)
			end
		end
	end

	blocks[#blocks + 1] = {
		kind = "spacer",
		height = BAR_GAP,
	}

	blocks[#blocks + 1] = {
		kind = "separator",
		height = BAR_SEP_H,
	}

	blocks[#blocks + 1] = {
		kind = "bar",
		height = BAR_H,
	}

	self.blocks = blocks
	self.contentW = math.Clamp(wide, MIN_WIDE, MAX_WIDE)

	local tall = 0

	for _, block in ipairs(blocks) do
		tall = tall + (block.height or 0)
	end

	self.contentH = math.max(tall, TITLE_H + BAR_H)
end

function PANEL:SizeToContents()
	self:BuildBlocks()
	self:SetSize(self.contentW, self.contentH)
end

function PANEL:Think()
	local ent = self.entity

	if (!IsValid(ent)) then
		return
	end

	local fingerprint

	local recipe

	if (self.mode == "deconstruct") then
		recipe = ix.buildable and ix.buildable.GetRecipe(ent:GetRecipeID())
		fingerprint = tostring(ent.GetDeconstructing and ent:GetDeconstructing())
			.. ":"
			.. tostring(ent.GetDisplayName and ent:GetDisplayName() or "")
			.. ":"
			.. toolPresenceFingerprint(recipe, "deconstruct")
	elseif (self.mode == "emplacement") then
		local ammo = tonumber(ent.GetAmmo and ent:GetAmmo()) or 0
		local reloading = ent.GetIsReloading and ent:GetIsReloading() or false
		local magIn = ent.GetIxMagIn and ent:GetIxMagIn() or false
		local spent = ent.GetIxSpentCasing and ent:GetIxSpentCasing() or false
		fingerprint = tostring(ammo) .. ":" .. tostring(reloading) .. ":" .. tostring(magIn)
			.. ":" .. tostring(spent)
			.. ":" .. tostring(ent.GetDisplayName and ent:GetDisplayName() or "")
	else
		recipe = ix.buildmode and ix.buildmode.GetRecipe(ent:GetRecipeID())
		fingerprint = tostring(ent.GetDepositedJSON and ent:GetDepositedJSON() or "")
			.. ":"
			.. tostring(ent.GetRecipeID and ent:GetRecipeID() or "")
			.. ":"
			.. toolPresenceFingerprint(recipe, "construct")
	end

	if (fingerprint != self.lastFingerprint) then
		self.lastFingerprint = fingerprint
		self:SizeToContents()

		local parent = self:GetParent()

		if (IsValid(parent) and parent.SizeToContents) then
			parent:SizeToContents()
		end
	end

	local target = 0

	if (self.mode == "deconstruct") then
		target = math.Clamp(tonumber(ent.GetDeconstructProgress and ent:GetDeconstructProgress()) or 0, 0, 1)
		self.barLabel = nil
		self.barSpent = false

		local recipe = ix.buildable and ix.buildable.GetRecipe and ix.buildable.GetRecipe(ent:GetRecipeID())

		if (ix.ore and ix.ore.IsOreRecipe and ix.ore.IsOreRecipe(recipe) and ix.ore.GetLocalMiningMultiplier) then
			self.multiplier = ix.ore.GetLocalMiningMultiplier()
		else
			self.multiplier = ix.buildmode.GetLocalConstructionMultiplier()
		end
	elseif (self.mode == "emplacement") then
		local def = ent.GetIxDef and ent:GetIxDef() or nil
		local ammo = math.max(0, tonumber(ent.GetAmmo and ent:GetAmmo()) or 0)
		local capacity = tonumber(def and def.capacity) or 0
		local spent = ent.GetIxSpentCasing and ent:GetIxSpentCasing() or false

		if (ent.EmplacementType == "Cannon" or capacity < 0) then
			capacity = 1
		end

		capacity = math.max(1, capacity)

		-- Spent casing: still "full" chamber occupancy, but safe (cannot fire).
		if (spent and ammo <= 0) then
			target = 1
		else
			target = math.Clamp(ammo / capacity, 0, 1)
		end

		local reloading = ent.GetIsReloading and ent:GetIsReloading() or false
		self.barLabel = (ammo > 0 and !reloading and !spent) and "F" or "S"
		self.barSpent = spent and ammo <= 0
		self.multiplier = ix.buildmode.GetLocalConstructionMultiplier()
	else
		target = math.Clamp(tonumber(ent.GetBuildProgress and ent:GetBuildProgress()) or 0, 0, 1)
		self.barLabel = nil
		self.barSpent = false
		self.multiplier = ix.buildmode.GetLocalConstructionMultiplier()
	end

	self.displayProgress = Lerp(FrameTime() * 10, self.displayProgress or 0, target)
end

function PANEL:PaintBar(x, y, width, height)
	local emptyColor = self.mode == "deconstruct" and COLOR_DECONSTRUCT_EMPTY or COLOR_CONSTRUCT_EMPTY
	local fillColor = self.mode == "deconstruct" and COLOR_DECONSTRUCT_FILL or COLOR_CONSTRUCT_FILL

	if (self.mode == "emplacement" and self.barSpent) then
		fillColor = COLOR_EMP_SPENT_FILL
	end

	local fillFrac = math.Clamp(self.displayProgress or 0, 0, 1)
	local fillW = math.floor(width * fillFrac)
	local sx, sy = self:LocalToScreen(x, y)

	-- Paint empty / fill in separate scissor regions so translucent Helix
	-- gradients do not blend into muddy beige (esp. green→red deconstruct).
	if (fillW < width) then
		render.SetScissorRect(sx + fillW, sy, sx + width, sy + height, true)
			derma.SkinFunc("DrawImportantBackground", x, y, width, height, emptyColor)
		render.SetScissorRect(0, 0, 0, 0, false)
	end

	if (fillW > 0) then
		render.SetScissorRect(sx, sy, sx + fillW, sy + height, true)
			derma.SkinFunc("DrawImportantBackground", x, y, width, height, fillColor)
		render.SetScissorRect(0, 0, 0, 0, false)
	end

	local mult = math.max(0, math.floor(tonumber(self.multiplier) or 0))
	local label = isstring(self.barLabel) and self.barLabel != "" and self.barLabel or string.format("%dx", mult)
	local tw, th = measureText("ixSmallFont", label)
	local tx = x + width - tw - PAD_X
	local ty = y + math.floor((height - th) * 0.5)

	drawTextShadowed("ixSmallFont", label, tx, ty, COLOR_MULT)
end

function PANEL:Paint(width, height)
	local y = 0

	for _, block in ipairs(self.blocks or {}) do
		local h = block.height or 0

		if (block.kind == "spacer") then
			-- intentional blank gap above the separator
		elseif (block.kind == "separator") then
			derma.SkinFunc("DrawImportantBackground", 0, y, width, h, COLOR_BAR_SEP)
		elseif (block.kind == "bar") then
			self:PaintBar(0, y, width, h)
		elseif (block.kind == "title") then
			derma.SkinFunc("DrawImportantBackground", 0, y, width, h, block.color or schemaColor())

			local font = block.font or "ixSmallFont"
			local lines = block.lines or {block.text or ""}
			local lineH = block.lineH or select(2, measureText(font, "Ay"))
			local totalTextH = #lines * lineH
			local ty = y + math.floor((h - totalTextH) * 0.5)

			for i, line in ipairs(lines) do
				drawTextShadowed(font, line, PAD_X, ty + (i - 1) * lineH, color_white)
			end
		elseif (block.kind == "header") then
			derma.SkinFunc("DrawImportantBackground", 0, y, width, h, block.color or schemaColor())

			local font = block.font or "ixSmallFont"
			local _, th = measureText(font, block.text or "")
			drawTextShadowed(font, block.text or "", PAD_X, y + math.floor((h - th) * 0.5), color_white)
		else
			local font = block.font or "ixSmallFont"
			local _, th = measureText(font, block.text or "")
			drawTextShadowed(font, block.text or "", PAD_X + 2, y + math.floor((h - th) * 0.5), block.color or COLOR_LINE)
		end

		y = y + h
	end
end

vgui.Register("ixBuildSiteTooltipBody", PANEL, "Panel")

local function attachBody(tooltip, ent, mode)
	if (!IsValid(tooltip) or !IsValid(ent)) then
		return
	end

	local body = tooltip:Add("ixBuildSiteTooltipBody")
	body:SetMode(mode)
	body:SetEntity(ent)
	body:SizeToContents()
	body:SetZPos(10)
	tooltip:SizeToContents()
	ix.buildmode.StabilizeEntityTooltip(tooltip)
end

function ix.buildmode.PopulateBuildSiteTooltip(tooltip, site)
	attachBody(tooltip, site, "construct")
end

function ix.buildmode.PopulateBuildableDeconstructTooltip(tooltip, ent)
	attachBody(tooltip, ent, "deconstruct")
end

function ix.buildmode.PopulateEmplacementStatusTooltip(tooltip, ent)
	attachBody(tooltip, ent, "emplacement")
end

-- Refresh entity tooltip when buildable enters/leaves deconstruct mode while aimed.
hook.Add("Think", "ixBuildTooltipModeRefresh", function()
	local panel = ix.gui and ix.gui.entityInfo

	if (!IsValid(panel) or !IsValid(panel.entity)) then
		return
	end

	local ent = panel.entity

	if (ent:GetClass() == "ix_buildable") then
		local decon = ent.GetDeconstructing and ent:GetDeconstructing() or false
		local isOre = ix.ore and ix.ore.IsOreEntity and ix.ore.IsOreEntity(ent)
		local key = tostring(decon) .. ":" .. tostring(isOre)

		if (panel.ixTrackedDeconKey ~= nil and panel.ixTrackedDeconKey != key) then
			panel:Remove()
			return
		end

		panel.ixTrackedDeconKey = key
		return
	end

	if (ent.IsIxEmplacement or (ix.emplacement and ix.emplacement.Resolve and IsValid(ix.emplacement.Resolve(ent)))) then
		local emp = ent.IsIxEmplacement and ent or ix.emplacement.Resolve(ent)
		local decon = emp.GetDeconstructing and emp:GetDeconstructing() or false
		local shooter = emp.GetShooter and emp:GetShooter() or nil
		local key = tostring(decon) .. ":" .. tostring(IsValid(shooter) and shooter:EntIndex() or 0)

		if (panel.ixTrackedEmpKey ~= nil and panel.ixTrackedEmpKey != key) then
			panel:Remove()
			return
		end

		panel.ixTrackedEmpKey = key
	end
end)
