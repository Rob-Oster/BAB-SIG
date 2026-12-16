local NUTRIENT_ARG = {
	ix.type.string,
	ix.type.number,
}

local function nutrientCommand(description, handler)
	return {
		description = description,
		adminOnly = true,
		arguments = NUTRIENT_ARG,
		OnRun = function(_, client, nutrient, value)
			if not SERVER then
				return
			end

			local ok, msg = handler(client, nutrient, value)

			if not ok then
				return msg or "Command failed."
			end

			if IsValid(client) then
				client:Notify(msg)
			end

			return msg
		end,
	}
end

ix.command.Add("farmsetdefault", nutrientCommand(
	"Set default N/P/K/water for new fertility cells in the growing zone under your crosshair.",
	function(client, nutrient, value)
		return ix.farm.AdminSetZoneDefault(client, nutrient, value)
	end
))

ix.command.Add("farmsetcell", nutrientCommand(
	"Set current N/P/K/water for the fertility region under your crosshair.",
	function(client, nutrient, value)
		return ix.farm.AdminSetCellNutrient(client, nutrient, value)
	end
))

ix.command.Add("farmsetzone", nutrientCommand(
	"Set current N/P/K/water for every fertility region in the growing zone under your crosshair.",
	function(client, nutrient, value)
		return ix.farm.AdminSetZoneNutrient(client, nutrient, value)
	end
))

ix.command.Add("farmadddiseaseregion", {
	description = "Add a disease to the plant in the fertility region under your crosshair (default: blight).",
	adminOnly = true,
	arguments = {
		bit.bor(ix.type.string, ix.type.optional),
	},
	OnRun = function(_, client, disease)
		if not SERVER then
			return
		end

		local ok, msg = ix.farm.AdminInfectRegion(client, disease)

		if not ok then
			return msg or "Could not add disease."
		end

		if IsValid(client) then
			client:Notify(msg)
		end

		return msg
	end,
})

ix.command.Add("farmadddiseasezone", {
	description = "Add a disease to every plant in the growing zone under your crosshair (default: blight).",
	adminOnly = true,
	arguments = {
		bit.bor(ix.type.string, ix.type.optional),
	},
	OnRun = function(_, client, disease)
		if not SERVER then
			return
		end

		local ok, msg = ix.farm.AdminInfectZone(client, disease)

		if not ok then
			return msg or "Could not add disease."
		end

		if IsValid(client) then
			client:Notify(msg)
		end

		return msg
	end,
})

ix.command.Add("farmremovediseaseregion", {
	description = "Remove disease from the plant in the fertility region under your crosshair. Omit disease id to clear any disease.",
	adminOnly = true,
	arguments = {
		bit.bor(ix.type.string, ix.type.optional),
	},
	OnRun = function(_, client, disease)
		if not SERVER then
			return
		end

		local ok, msg = ix.farm.AdminCureRegion(client, disease)

		if not ok then
			return msg or "Could not remove disease."
		end

		if IsValid(client) then
			client:Notify(msg)
		end

		return msg
	end,
})

ix.command.Add("farmremovediseasezone", {
	description = "Remove disease from plants in the growing zone under your crosshair. Omit disease id to clear all diseases.",
	adminOnly = true,
	arguments = {
		bit.bor(ix.type.string, ix.type.optional),
	},
	OnRun = function(_, client, disease)
		if not SERVER then
			return
		end

		local ok, msg = ix.farm.AdminCureZone(client, disease)

		if not ok then
			return msg or "Could not remove disease."
		end

		if IsValid(client) then
			client:Notify(msg)
		end

		return msg
	end,
})

ix.command.Add("growingzoneremove", {
	description = "Soft-remove a growing zone: existing plants finish growing; no new planting.",
	adminOnly = true,
	arguments = ix.type.string,
	OnRun = function(_, client, zoneId)
		if not SERVER then
			return
		end

		local ok, msg = ix.farm.SoftRemoveZone(zoneId)

		if not ok then
			return msg or "Growing zone not found."
		end

		return msg or "Growing zone soft-removed."
	end,
})

ix.command.Add("growingzonehardremove", {
	description = "Hard-remove a growing zone and delete all plants inside it.",
	adminOnly = true,
	arguments = ix.type.string,
	OnRun = function(_, client, zoneId)
		if not SERVER then
			return
		end

		local ok, msg = ix.farm.HardRemoveZone(zoneId)

		if not ok then
			return msg or "Growing zone not found."
		end

		return msg or "Growing zone removed."
	end,
})

ix.command.Add("growingzonelist", {
	description = "List all growing zone IDs on the map.",
	adminOnly = true,
	OnRun = function(_, client)
		if not SERVER then
			return
		end

		local zones = ix.farm.GetZones()

		if table.IsEmpty(zones) then
			return "No growing zones."
		end

		for id, zone in pairs(zones) do
			local plants = zone.plants and table.Count(zone.plants) or 0
			local cells = zone.cells and table.Count(zone.cells) or 0

			client:ChatPrint(string.format("[%s] %d fertility cells, %d plants, soft=%s", id, cells, plants, tostring(zone.softRemoved)))
		end
	end,
})
