
local PLUGIN = PLUGIN

function PLUGIN:BuildCraftingMenu()
	if (table.IsEmpty(self.craft.GetCategories(LocalPlayer()))) then
		return false
	end
end

function PLUGIN:BuildBuildingMenu()
	local craft = ix.buildmode and ix.buildmode.GetCraft and ix.buildmode.GetCraft()

	if (!craft) then
		return false
	end

	for _, recipe in pairs(craft.recipes) do
		if (recipe.isBuild and recipe:OnCanSee(LocalPlayer()) != false) then
			return
		end
	end

	return false
end

function PLUGIN:PopulateRecipeTooltip(tooltip, recipe)
	local failLines, eA, eB, eC, eD, eE, eF = recipe:GetCanCraftFailureLines(LocalPlayer())
	local canCraft = (#failLines == 0)

	if (eA != nil and #failLines == 0) then
		canCraft = (eA == true)
	end

	local name = tooltip:AddRow("name")
	name:SetImportant()
	name:SetText(recipe.category..": "..(recipe.GetName and recipe:GetName() or L(recipe.name)))
	name:SetMaxWidth(math.max(name:GetMaxWidth(), ScrW() * 0.5))
	name:SizeToContents()

	if (!canCraft) then
		local errMax = math.max(200, math.min(ScrW() * 0.35, 420))

		if (#failLines > 0) then
			for i, line in ipairs(failLines) do
				local errorRow = tooltip:AddRow("errorRow"..i)
				errorRow:SetText(line)
				-- Do not SetWrap before SizeToContents: ixTooltipRow measures at default width and becomes huge.
				errorRow:SetMaxWidth(math.max(errorRow:GetMaxWidth(), errMax))
				errorRow:SetBackgroundColor(Color(255, 24, 0))
				errorRow:SizeToContents()
			end
		elseif (eB != nil and tostring(eB) != "") then
			local msg = tostring(eB)

			if (msg:sub(1, 1) == "@") then
				msg = L(msg:sub(2), eC, eD, eE, eF)
			end

			local errorRow = tooltip:AddRow("errorRow1")
			errorRow:SetText(msg)
			errorRow:SetMaxWidth(math.max(errorRow:GetMaxWidth(), errMax))
			errorRow:SetBackgroundColor(Color(255, 24, 0))
			errorRow:SizeToContents()
		end
	end

	local description = tooltip:AddRow("description")
	description:SetText(recipe.GetDescription and recipe:GetDescription() or L(recipe.description))
	description:SizeToContents()

	if (recipe.tools and next(recipe.tools)) then
		local tools = tooltip:AddRow("tools")
		tools:SetText(L("CraftTools"))
		tools:SetBackgroundColor(Color(150,150,25))
		tools:SizeToContents()

		local toolParts = {}

		for _, v in pairs(recipe.tools) do
			if (istable(v)) then
				if (istable(v[1])) then
					-- New format: { { "small_knife", 2 }, { "large_knife", 1 } }
					local names = {}
					for _, opt in ipairs(v) do
						local uid = opt[1]
						local amt = opt[2] or 1
						local itemTable = ix.item.Get(uid)
						table.insert(names, amt.."x "..(itemTable and itemTable.name or uid))
					end
					table.insert(toolParts, table.concat(names, " or "))
				else
					-- Old format: { "a", "b" } - 1 of any
					local names = {}
					for _, uid in ipairs(v) do
						local itemTable = ix.item.Get(uid)
						table.insert(names, itemTable and itemTable.name or uid)
					end
					table.insert(toolParts, table.concat(names, " or "))
				end
			else
				local itemTable = ix.item.Get(v)
				table.insert(toolParts, itemTable and itemTable.name or v)
			end
		end

		if (#toolParts > 0) then
			local tools = tooltip:AddRow("toolList")
			tools:SetText("- " .. table.concat(toolParts, ", "))
			tools:SizeToContents()
		end
	end

	local requirements = tooltip:AddRow("requirements")
	requirements:SetText(L("CraftRequirements"))
	requirements:SetBackgroundColor(Color(25,150,150))
	requirements:SizeToContents()

	local requirementString = ""

	for k, v in pairs(recipe.requirements or {}) do
		local itemTable = ix.item.Get(k)
		local itemName = k
		local amount = v

		if (itemTable) then
		    itemName = itemTable.name
		end

		local character = LocalPlayer().GetCharacter and LocalPlayer():GetCharacter() or nil

		if (character and ix.haven and ix.haven.rpg and ix.haven.rpg.GetCraftRequirementAmount) then
			amount = ix.haven.rpg.GetCraftRequirementAmount(character, recipe, amount)
		end

		requirementString = requirementString..amount.."x "..itemName..", "
	end

	for _, altGroup in ipairs(recipe.requirementAlternatives or {}) do
		local options = altGroup.options or altGroup
		local names = {}

		if (istable(options[1])) then
			-- New format: item pairs and/or thermo `{ substance = "gunpowder", volume = n }`
			for _, opt in ipairs(options) do
				if (istable(opt) and opt.substance and (opt.volume != nil or opt.weight != nil)) then
					local sub = ix.thermo and ix.thermo.GetSubstance and ix.thermo.GetSubstance(opt.substance)
					local nm = sub and sub.name or opt.substance

					if (opt.volume != nil) then
						local vf = (ix.thermo and ix.thermo.FormatVolume) and ix.thermo.FormatVolume(tonumber(opt.volume) or 0) or string.format("%.4f L", tonumber(opt.volume) or 0)

						table.insert(names, vf.." "..nm)
					else
						table.insert(names, string.format("%.3f kg %s", tonumber(opt.weight) or 0, nm))
					end
				elseif (istable(opt) and opt[1]) then
					local uid = opt[1]
					local amt = opt[2] or 1
					local itemTable = ix.item.Get(uid)

					table.insert(names, amt.."x "..(itemTable and itemTable.name or uid))
				end
			end

			requirementString = requirementString.."("..table.concat(names, " or ").."), "
		else
			-- Old format: { options = { "a", "b" }, amount = 1 }
			local amount = altGroup.amount or 1
			for _, uid in ipairs(options) do
				local itemTable = ix.item.Get(uid)
				table.insert(names, itemTable and itemTable.name or uid)
			end
			requirementString = requirementString..amount.."x ("..table.concat(names, " or ").."), "
		end
	end

	local thermoText = recipe.GetThermoRequirementPreviewText and recipe:GetThermoRequirementPreviewText() or ""

	if (thermoText != "") then
		requirementString = requirementString..thermoText..", "
	end

	if (requirementString != "") then
		local requirement = tooltip:AddRow("ingredientList")
		requirement:SetText("- "..string.sub(requirementString, 0, #requirementString-2))
		requirement:SizeToContents()
	end

	-- SF2e craft specialty / DC / product type.
	do
		local rpg = ix.haven and ix.haven.rpg
		local parts = {}
		local specialty = recipe.sfCraftSpecialty
		local needRank = math.floor(tonumber(recipe.sfCraftRank) or 0)
		local dc = math.floor(tonumber(recipe.sfCraftDC) or 0)
		local productType = (rpg and rpg.GetCraftProductType and rpg.GetCraftProductType(recipe)) or (recipe.productType or "commodity")
		local character = LocalPlayer().GetCharacter and LocalPlayer():GetCharacter() or nil

		if (isstring(specialty) and specialty != "") then
			local have = 0

			if (character and rpg and rpg.GetCraftSpecialtyRank) then
				have = rpg.GetCraftSpecialtyRank(character, specialty) or 0
			end

			local needLabel = needRank > 0 and ((rpg and rpg.CRAFT_RANK_NAMES and rpg.CRAFT_RANK_NAMES[needRank]) or tostring(needRank)) or "none"
			local haveLabel = (rpg and rpg.CRAFT_RANK_NAMES and rpg.CRAFT_RANK_NAMES[have]) or "none"
			parts[#parts + 1] = string.format("%s (need %s, you: %s)", specialty, needLabel, haveLabel)
		end

		if (istable(recipe.sfCraftRequirements)) then
			for extraSpec, extraRank in pairs(recipe.sfCraftRequirements) do
				local have = 0

				if (character and rpg and rpg.GetCraftSpecialtyRank) then
					have = rpg.GetCraftSpecialtyRank(character, extraSpec) or 0
				end

				extraRank = math.floor(tonumber(extraRank) or 0)
				local needLabel = extraRank > 0 and ((rpg and rpg.CRAFT_RANK_NAMES and rpg.CRAFT_RANK_NAMES[extraRank]) or tostring(extraRank)) or "none"
				local haveLabel = (rpg and rpg.CRAFT_RANK_NAMES and rpg.CRAFT_RANK_NAMES[have]) or "none"
				parts[#parts + 1] = string.format("%s (need %s, you: %s)", extraSpec, needLabel, haveLabel)
			end
		end

		if (dc > 0) then
			parts[#parts + 1] = "DC " .. tostring(dc)
		end

		parts[#parts + 1] = tostring(productType)

		if (#parts > 0) then
			local skills = tooltip:AddRow("skills")
			skills:SetText(L("CraftSkills") or "Crafting")
			skills:SetBackgroundColor(Color(90, 70, 160))
			skills:SizeToContents()

			local skillList = tooltip:AddRow("skillList")
			skillList:SetText("- " .. table.concat(parts, ", "))
			skillList:SizeToContents()
		end
	end

	-- Trait effects that apply to this recipe for the local character.
	do
		local character = LocalPlayer().GetCharacter and LocalPlayer():GetCharacter() or nil
		local altLines = ix.haven and ix.haven.rpg and ix.haven.rpg.GetCraftTraitAlterationLines
			and ix.haven.rpg.GetCraftTraitAlterationLines(character, recipe) or {}

		if (#altLines > 0) then
			local altHeader = tooltip:AddRow("relevantAlterations")
			altHeader:SetText("Relevant Alterations:")
			altHeader:SetBackgroundColor(Color(28, 90, 48))
			altHeader:SizeToContents()

			for i, line in ipairs(altLines) do
				local row = tooltip:AddRow("relevantAlteration" .. i)
				row:SetText("- " .. line)
				row:SizeToContents()
			end
		end
	end

	-- Build recipes: show deconstruct tools under skills (OOC planning for teardown).
	if (recipe.isBuild and ix.buildable and ix.buildable.GetDeconstructTools) then
		local deconTools = ix.buildable.GetDeconstructTools(recipe)

		if (istable(deconTools) and #deconTools > 0) then
			local deconHeader = tooltip:AddRow("deconstructTools")
			deconHeader:SetText("DECONSTRUCT TOOLS")
			deconHeader:SetBackgroundColor(Color(150, 90, 40))
			deconHeader:SizeToContents()

			local deconParts = {}

			for _, uniqueID in ipairs(deconTools) do
				local itemTable = ix.item.Get(uniqueID)
				deconParts[#deconParts + 1] = itemTable and itemTable.name or uniqueID
			end

			local deconList = tooltip:AddRow("deconstructToolList")
			deconList:SetText("- " .. table.concat(deconParts, ", "))
			deconList:SizeToContents()
		end
	end

	-- Build recipes place a world entity — no inventory RESULTS section.
	local resultString = ""

	for k, v in pairs(recipe.results or {}) do
		local itemTable = ix.item.Get(k)
		local itemName = k
		local amount = v

		if (itemTable) then
		    itemName = itemTable.name
		end

		if (istable(v)) then
			if (v["min"] and v["max"]) then
				amount = v["min"].."-"..v["max"]
			else
				amount = v[1].."-"..v[#v]
			end
		else
			local character = LocalPlayer().GetCharacter and LocalPlayer():GetCharacter() or nil

			if (character and ix.haven and ix.haven.rpg and ix.haven.rpg.GetCraftResultAmount) then
				amount = ix.haven.rpg.GetCraftResultAmount(character, recipe, amount)
			end
		end

		resultString = resultString..amount.."x "..itemName..", "
	end

	local thermoResultText = recipe.GetThermoResultPreviewText and recipe:GetThermoResultPreviewText() or ""
	local showResults = !recipe.isBuild and (resultString != "" or thermoResultText != "")

	if (showResults) then
		local result = tooltip:AddRow("result")
		result:SetText(L("CraftResults"))
		result:SetBackgroundColor(derma.GetColor("Warning", tooltip))
		result:SizeToContents()

		if (resultString != "") then
			local resultList = tooltip:AddRow("resultList")
			resultList:SetText("- "..string.sub(resultString, 0, #resultString-2))
			resultList:SizeToContents()
		end

		if (thermoResultText != "") then
			local resultFluid = tooltip:AddRow("resultFluidList")
			resultFluid:SetText("- "..thermoResultText)
			resultFluid:SizeToContents()
		end
	end

	if (recipe.PopulateTooltip) then
		recipe:PopulateTooltip(tooltip)
	end
end

function PLUGIN:PopulateStationTooltip(tooltip, station)
	local name = tooltip:AddRow("name")
	name:SetImportant()
	name:SetText(station.GetName and station:GetName() or L(station.name))
	name:SetMaxWidth(math.max(name:GetMaxWidth(), ScrW() * 0.5))
	name:SizeToContents()

	local description = tooltip:AddRow("description")
	description:SetText(station.GetDescription and station:GetDescription() or L(station.description))
	description:SizeToContents()

	if (station.PopulateTooltip) then
		station:PopulateTooltip(tooltip)
	end
end

-- Helix draws `ix.bar.DrawAction()` in `GM:PostDrawHUD`, which runs before VGUI. The tab/F1 menu
-- (`ix.gui.menu`) therefore paints on top and dims the crafting bar. Redraw the same bar in
-- `DrawOverlay` (after VGUI) only while that menu is open so timed crafting stays readable.
hook.Add("DrawOverlay", "ixcraft_ActionBarOverTabMenu", function()
	if (!ix or !ix.bar) then
		return
	end

	local finish = ix.bar.actionEnd or 0

	if (finish <= CurTime()) then
		return
	end

	if ((ix.bar.actionText or "") == "") then
		return
	end

	if (IsValid(ix.gui.deathScreen)) then
		return
	end

	if (IsValid(ix.gui.characterMenu) and !ix.gui.characterMenu:IsClosing()) then
		return
	end

	if (!IsValid(ix.gui.menu)) then
		return
	end

	cam.Start2D()
	ix.bar.DrawAction()
	cam.End2D()
end)
