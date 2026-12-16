ix.spy = ix.spy or {}

function ix.spy.OpenNvsImportMenu(nvsItem, move)
	if (!istable(nvsItem)) then
		return
	end

	netstream.Start("ixSpyRequestNvsImportMenu", nvsItem:GetID(), move == true)
end

netstream.Hook("ixSpyNvsImportMenu", function(nvsID, move, options)
	local menu = DermaMenu()
	local found = false

	for _, option in ipairs(options or {}) do
		found = true

		menu:AddOption(option.label or "Recording", function()
			netstream.Start("ixSpyNvsImport", nvsID, option.sourceID or 0, option.sourceKey or "", move == true, "", option.receiverID or "")
		end)
	end

	if (!found) then
		menu:AddOption("No recordings available nearby or in your inventory"):SetEnabled(false)
	end

	menu:Open()
end)

function ix.spy.OpenNvsExportMenu(nvsID, archiveKey, displayName, move)
	local menu = DermaMenu()
	local found = false
	local character = LocalPlayer():GetCharacter()
	local inventory = character and character:GetInventory()

	for _, item in pairs(inventory and inventory:GetItems() or {}) do
		if (!ix.spy.CanExportLogsToItem(item.uniqueID)) then
			continue
		end

		if (item:GetData("recording", false)) then
			continue
		end

		if (item.uniqueID == "kas_band" and item:GetData("inLogger", false)) then
			continue
		end

		found = true

		menu:AddOption(item:GetName(), function()
			if (move) then
				Derma_Query(
					"Move this archive off the NVS-Modul onto " .. item:GetName() .. "? The archive will be removed from the module.",
					"Move Archive",
					"Move",
					function()
						netstream.Start("ixSpyNvsExport", nvsID, archiveKey, item:GetID(), true)
					end,
					"Cancel"
				)
			else
				netstream.Start("ixSpyNvsExport", nvsID, archiveKey, item:GetID(), false)
			end
		end)
	end

	if (!found) then
		menu:AddOption("No valid export targets in your inventory"):SetEnabled(false)
	end

	menu:Open()
end
