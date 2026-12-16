local PLUGIN = PLUGIN

if (!CLIENT) then
	return
end

local FRAME = {}

function FRAME:BuildGroupPanel(parent, group, mode)
	local panel = parent:Add("DPanel")
	panel:Dock(TOP)
	panel:DockMargin(0, 0, 0, 8)
	panel:SetTall(132)
	panel.Paint = function(this, w, h)
		surface.SetDrawColor(0, 0, 0, 100)
		surface.DrawRect(0, 0, w, h)
	end

	local title = panel:Add("DLabel")
	title:Dock(TOP)
	title:DockMargin(8, 8, 8, 2)
	title:SetTextColor(color_white)
	title:SetFont("ixMediumFont")
	title:SetText(string.format("%s (%s)", group.title or "Fluid", group.options[1] and group.options[1].needText or "?"))
	title:SizeToContents()

	local state = {
		groupID = group.groupID,
		optionID = (group.options[1] and group.options[1].optionID) or 1,
		mode = mode,
		containerRows = {},
		maxContainers = tonumber(group.maxContainers),
		refreshing = false,
	}

	local optionCombo
	if (group.alternatives and #group.options > 1) then
		optionCombo = panel:Add("DComboBox")
		optionCombo:Dock(TOP)
		optionCombo:DockMargin(8, 0, 8, 4)

		for _, opt in ipairs(group.options) do
			optionCombo:AddChoice(string.format("%s (%s)", opt.substanceName or opt.substance, opt.needText or "?"), tonumber(opt.optionID) or 1)
		end

		optionCombo.OnSelect = function(_, _, _, data)
			if (state.refreshing) then
				return
			end

			local newID = tonumber(data) or state.optionID

			if (newID == state.optionID) then
				return
			end

			state.optionID = newID
			self:RefreshGroupRows(panel, group, state)
		end

		state.refreshing = true
		optionCombo:ChooseOptionID(1)
		state.refreshing = false
	end

	local rows = panel:Add("DPanel")
	rows:Dock(FILL)
	rows:DockMargin(8, 0, 8, 8)
	rows.Paint = function() end
	state.rowsHost = rows

	local controls = panel:Add("DPanel")
	controls:Dock(BOTTOM)
	controls:SetTall(24)
	controls:DockMargin(8, 0, 8, 6)
	controls.Paint = function() end

	local addButton = controls:Add("DButton")
	addButton:Dock(LEFT)
	addButton:SetWide(120)
	addButton:SetText("Add Container")
	addButton.DoClick = function()
		self:AddContainerRow(panel, group, state)
	end
	state.addButton = addButton

	local status = controls:Add("DLabel")
	status:Dock(FILL)
	status:DockMargin(8, 0, 0, 0)
	status:SetTextColor(Color(210, 210, 210))
	status:SetContentAlignment(4)
	state.statusLabel = status

	panel.groupState = state
	self:AddContainerRow(panel, group, state)
	self:RefreshGroupRows(panel, group, state)

	return panel, state
end

function FRAME:GetSelectedOption(group, state)
	local wanted = tonumber(state.optionID) or 1

	for _, opt in ipairs(group.options or {}) do
		if ((tonumber(opt.optionID) or 1) == wanted) then
			return opt
		end
	end

	return group.options and group.options[1] or nil
end

function FRAME:BuildCandidateText(mode, cand)
	if (mode == "source") then
		return string.format("%s  -  %s available (%s)", cand.itemName, cand.availableText or "?", cand.storedName or "Empty")
	end

	return string.format("%s  -  %s free (%s)", cand.itemName, cand.spaceText or "?", cand.storedName or "Empty")
end

function FRAME:AddContainerRow(groupPanel, group, state)
	if (state.maxContainers and state.maxContainers > 0 and #state.containerRows >= state.maxContainers) then
		return
	end

	local row = state.rowsHost:Add("DPanel")
	row:Dock(TOP)
	row:SetTall(24)
	row:DockMargin(0, 0, 0, 4)
	row.Paint = function() end

	local combo = row:Add("DComboBox")
	combo:Dock(FILL)

	local remove = row:Add("DButton")
	remove:Dock(RIGHT)
	remove:SetWide(22)
	remove:SetText("x")
	remove.DoClick = function()
		for idx, rowState in ipairs(state.containerRows) do
			if (rowState.row == row) then
				table.remove(state.containerRows, idx)
				break
			end
		end
		row:Remove()
		self:RefreshGroupRows(groupPanel, group, state)
	end

	local rowState = {
		row = row,
		combo = combo,
		itemID = nil,
	}

	combo.OnSelect = function(_, _, _, data)
		if (state.refreshing) then
			return
		end

		local newID = tonumber(data)

		if (rowState.itemID == newID) then
			return
		end

		rowState.itemID = newID
		self:RefreshGroupRows(groupPanel, group, state)
	end

	state.containerRows[#state.containerRows + 1] = rowState
	self:RefreshGroupRows(groupPanel, group, state)
end

function FRAME:RefreshGroupRows(groupPanel, group, state)
	if (state.refreshing) then
		return
	end

	state.refreshing = true

	local selectedOpt = self:GetSelectedOption(group, state)
	if (!selectedOpt) then
		state.refreshing = false
		return
	end

	local candidates = selectedOpt.candidates or {}
	local selectedIDs = {}

	for _, rowState in ipairs(state.containerRows) do
		if (rowState.itemID) then
			selectedIDs[rowState.itemID] = true
		end
	end

	local total = 0

	for _, rowState in ipairs(state.containerRows) do
		local combo = rowState.combo
		local prev = rowState.itemID
		combo:Clear()

		local pickedID = nil
		for _, cand in ipairs(candidates) do
			if (!selectedIDs[cand.itemID] or cand.itemID == prev) then
				combo:AddChoice(self:BuildCandidateText(state.mode, cand), cand.itemID)
				if (prev and prev == cand.itemID) then
					pickedID = cand.itemID
				end
			end
		end

		if (!pickedID and combo:GetOptionData(1) != nil) then
			pickedID = tonumber(combo:GetOptionData(1))
		end

		rowState.itemID = pickedID

		if (pickedID != nil) then
			for idx, line in ipairs(combo.Choices) do
				if (tonumber(combo.Data[idx]) == tonumber(pickedID)) then
					combo:ChooseOptionID(idx)
					break
				end
			end
		end

		if (pickedID) then
			selectedIDs[pickedID] = true
		end
	end

	for _, rowState in ipairs(state.containerRows) do
		if (!rowState.itemID) then
			continue
		end

		for _, cand in ipairs(candidates) do
			if (cand.itemID == rowState.itemID) then
				if (state.mode == "source") then
					total = total + (tonumber(cand.availableLiters) or 0)
				else
					total = total + (tonumber(cand.spaceLiters) or 0)
				end
				break
			end
		end
	end

	local consumeNeed = tonumber(selectedOpt.needLiters)
	local minNeed = tonumber(selectedOpt.minLiters)
	-- Source groups: minVolume is the selection bar; needLiters is only what gets consumed on craft.
	local threshold = (state.mode == "source") and (minNeed or consumeNeed) or consumeNeed
	local fmt = (ix.thermo and ix.thermo.FormatVolume) and ix.thermo.FormatVolume or function(v) return string.format("%.2f L", v or 0) end
	local needText = selectedOpt.needText or ((threshold and fmt(threshold)) or "*")
	local status = string.format("Selected: %s / Needed: %s", fmt(total), needText)

	if (state.statusLabel) then
		state.statusLabel:SetText(status)
	end

	local selectedCount = 0
	for _ in pairs(selectedIDs) do
		selectedCount = selectedCount + 1
	end

	local hasMore = false
	if (!threshold) then
		hasMore = selectedCount < #candidates
	elseif (total + 1e-6 < threshold) then
		hasMore = selectedCount < #candidates
	end

	if (state.maxContainers and state.maxContainers > 0 and #state.containerRows >= state.maxContainers) then
		hasMore = false
	end

	if (state.addButton) then
		state.addButton:SetEnabled(hasMore)
	end

	if (state.maxContainers and state.maxContainers > 0 and state.statusLabel) then
		state.statusLabel:SetText(status .. string.format("  | Slots: %d/%d", #state.containerRows, state.maxContainers))
	end

	local extra = math.max(#state.containerRows - 1, 0)
	groupPanel:SetTall(132 + extra * 28)

	state.refreshing = false
end

function FRAME:BuildFromPayload(payload)
	self.payload = payload
	self.sourceStates = {}
	self.fillStates = {}

	self:SetSize(math.min(ScrW() * 0.7, 900), math.min(ScrH() * 0.8, 700))
	self:Center()
	self:MakePopup()
	self:SetTitle("Fluid Crafting Protocol: " .. (payload.recipeName or payload.recipeID or "Recipe"))

	local outer = self:Add("DScrollPanel")
	outer:Dock(FILL)
	outer:DockMargin(6, 6, 6, 6)

	if (#(payload.sourceGroups or {}) > 0) then
		local sourceHeader = outer:Add("DLabel")
		sourceHeader:Dock(TOP)
		sourceHeader:DockMargin(4, 4, 4, 6)
		sourceHeader:SetFont("ixMediumFont")
		sourceHeader:SetTextColor(color_white)
		sourceHeader:SetText(payload.sourcePrompt or "Select containers to source:")
		sourceHeader:SizeToContents()

		for _, group in ipairs(payload.sourceGroups or {}) do
			local _, state = self:BuildGroupPanel(outer, group, "source")
			self.sourceStates[#self.sourceStates + 1] = {
				groupID = group.groupID,
				group = group,
				state = state,
			}
		end
	elseif (isstring(payload.sourcePrompt) and payload.sourcePrompt != "") then
		local infoHeader = outer:Add("DLabel")
		infoHeader:Dock(TOP)
		infoHeader:DockMargin(4, 4, 4, 6)
		infoHeader:SetFont("ixMediumFont")
		infoHeader:SetTextColor(color_white)
		infoHeader:SetText(payload.sourcePrompt)
		infoHeader:SizeToContents()
	end

	local fillHeader = outer:Add("DLabel")
	if (payload.fillSourceWithProduct) then
		fillHeader:Dock(TOP)
		fillHeader:DockMargin(4, 8, 4, 6)
		fillHeader:SetFont("ixMediumFont")
		fillHeader:SetTextColor(color_white)
		fillHeader:SetText("Product destination: source container(s) are reused automatically.")
		fillHeader:SizeToContents()
	elseif (#(payload.fillGroups or {}) > 0) then
		fillHeader:Dock(TOP)
		fillHeader:DockMargin(4, 8, 4, 6)
		fillHeader:SetFont("ixMediumFont")
		fillHeader:SetTextColor(color_white)
		fillHeader:SetText(payload.fillPrompt or "Select containers to fill:")
		fillHeader:SizeToContents()

		for _, group in ipairs(payload.fillGroups or {}) do
			local _, state = self:BuildGroupPanel(outer, group, "fill")
			self.fillStates[#self.fillStates + 1] = {
				groupID = group.groupID,
				group = group,
				state = state,
			}
		end
	else
		fillHeader:Remove()
	end

	local submit = self:Add("DButton")
	submit:Dock(BOTTOM)
	submit:DockMargin(6, 6, 6, 6)
	submit:SetTall(30)
	submit:SetText("Submit Fluid Plan and Craft")
	submit.DoClick = function()
		local submitPayload = {
			recipeID = payload.recipeID,
			sources = {},
			fills = {},
		}

		for _, entry in ipairs(self.sourceStates or {}) do
			local row = {
				optionID = tonumber(entry.state.optionID) or 1,
				containerIDs = {},
			}
			for _, rowState in ipairs(entry.state.containerRows or {}) do
				if (rowState.itemID) then
					row.containerIDs[#row.containerIDs + 1] = tonumber(rowState.itemID)
				end
			end
			submitPayload.sources[entry.groupID] = row
		end

		if (!payload.fillSourceWithProduct) then
			for _, entry in ipairs(self.fillStates or {}) do
				local row = {
					optionID = tonumber(entry.state.optionID) or 1,
					containerIDs = {},
				}
				for _, rowState in ipairs(entry.state.containerRows or {}) do
					if (rowState.itemID) then
						row.containerIDs[#row.containerIDs + 1] = tonumber(rowState.itemID)
					end
				end
				submitPayload.fills[entry.groupID] = row
			end
		end

		net.Start("ixCraftFluidProtocolSubmit")
		net.WriteTable(submitPayload)
		net.SendToServer()

		self:Close()
	end
end

vgui.Register("ixCraftFluidProtocol", FRAME, "DFrame")

net.Receive("ixCraftFluidProtocolOpen", function()
	local payload = net.ReadTable() or {}

	if (IsValid(ix.gui.craftFluidProtocol)) then
		ix.gui.craftFluidProtocol:Remove()
	end

	local frame = vgui.Create("ixCraftFluidProtocol")
	ix.gui.craftFluidProtocol = frame
	frame:BuildFromPayload(payload)
end)
