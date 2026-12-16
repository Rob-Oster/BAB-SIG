PLUGIN.name = "Haven's Farming"
PLUGIN.author = "Haven"
PLUGIN.description = "Vintage Story / Project Zomboid inspired farming: growing zones, fertility, crops, watering, and persistence."

ix.farm = ix.farm or {}

local folder = (PLUGIN.folder:gsub("\\", "/")) .. "/"
ix.farm.pluginFolder = folder

-- Shared libs load automatically via Helix IncludeDir(".../libs") before this file runs.
ix.util.Include(folder .. "sh_commands.lua")

if SERVER then
	AddCSLuaFile(folder .. "cl_toolmenu.lua")
	AddCSLuaFile(folder .. "cl_farm_esp.lua")
	AddCSLuaFile(folder .. "stools/sh_growingzone.lua")
	AddCSLuaFile(folder .. "cl_plugin.lua")
	AddCSLuaFile(folder .. "cl_zones.lua")
	AddCSLuaFile(folder .. "cl_watering.lua")
	AddCSLuaFile(folder .. "cl_container_select.lua")
	AddCSLuaFile(folder .. "cl_plant_admin.lua")
	AddCSLuaFile(folder .. "cl_farm_interact.lua")
	AddCSLuaFile(folder .. "entities/entities/ix_farm_plant.lua")

	ix.util.Include(folder .. "sv_network.lua")
	ix.util.Include(folder .. "sv_zone_build.lua")
	ix.util.Include(folder .. "sv_persistence.lua")
	ix.util.Include(folder .. "sv_zones.lua")
	ix.util.Include(folder .. "sv_plants.lua")
	ix.util.Include(folder .. "sv_growth.lua")
	ix.util.Include(folder .. "sv_watering.lua")
	ix.util.Include(folder .. "sv_interact.lua")
	ix.util.Include(folder .. "sv_admin.lua")
	ix.util.Include(folder .. "sv_plugin.lua", "server")
end

if CLIENT then
	ix.util.Include(folder .. "cl_toolmenu.lua", "client")
	ix.util.Include(folder .. "cl_zones.lua", "client")
	ix.util.Include(folder .. "cl_plugin.lua", "client")
	ix.util.Include(folder .. "cl_watering.lua", "client")
	ix.util.Include(folder .. "cl_container_select.lua", "client")
	ix.util.Include(folder .. "cl_farm_esp.lua", "client")
	ix.util.Include(folder .. "cl_plant_admin.lua", "client")
	ix.util.Include(folder .. "cl_farm_interact.lua", "client")
end

ix.config.Add("farmEnableSkillSystem", false, "Gate advanced farming actions (precise watering tiers, soil analyzer detail) behind RPG skills.", nil, {
	category = "Farming"
})

ix.config.Add("farmGrowthTickInterval", 30, "Seconds between crop growth simulation ticks.", nil, {
	data = {min = 1, max = 600},
	category = "Farming"
})

ix.config.Add("farmFertilityRegenTicks", 10000, "Growth ticks between chunked fertility regeneration passes (1% N/P/K per zone).", nil, {
	data = {min = 100, max = 1000000},
	category = "Farming"
})

ix.config.Add("farmFertilityRegenChunk", 32, "Fertility cells processed per server tick during regeneration.", nil, {
	data = {min = 1, max = 512},
	category = "Farming"
})

ix.config.Add("farmDefaultWaterTarget", 50, "Default target water % when entering watering mode.", nil, {
	data = {min = 0, max = 100},
	category = "Farming"
})

ix.config.Add("farmWaterStep", 5, "Mouse wheel step for target water level (requires skill when skill system enabled).", nil, {
	data = {min = 1, max = 25},
	category = "Farming"
})

ix.config.Add("farmZoneBuildLloydPerTick", 1, "Lloyd relaxation iterations processed per server tick while building a zone.", nil, {
	data = {min = 1, max = 8},
	category = "Farming"
})

ix.config.Add("farmZoneBuildClipPerTick", 12, "Voronoi cells clipped per server tick while building a zone.", nil, {
	data = {min = 1, max = 128},
	category = "Farming"
})

ix.config.Add("farmZoneBuildHeightsPerTick", 16, "Height traces processed per server tick while building a zone.", nil, {
	data = {min = 1, max = 256},
	category = "Farming"
})

ix.config.Add("farmZoneSyncCellsPerTick", 20, "Fertility cells streamed to clients per server tick during zone sync.", nil, {
	data = {min = 1, max = 128},
	category = "Farming"
})

ix.config.Add("farmGrowthPlantsPerTick", 24, "Plants simulated per server tick during each growth interval.", nil, {
	data = {min = 1, max = 512},
	category = "Farming"
})

function PLUGIN:InitializedPlugins()
	if CLIENT then
		timer.Simple(0, function()
			RunConsoleCommand("spawnmenu_reload")
		end)
	end

	if ix.farm.RegisterCrops then
		ix.farm.RegisterCrops()
	end

	if ix.farm.RegisterDiseases then
		ix.farm.RegisterDiseases()
	end

	if SERVER and ix.farm.EnsureToolAllowConvar then
		ix.farm.EnsureToolAllowConvar("growingzone")
	end

	timer.Simple(0, function()
		if ix.farm.RegisterStools then
			ix.farm.RegisterStools()
		end
	end)
end

function PLUGIN:SaveData()
	if SERVER and ix.farm.CollectSave then
		self:SetData(ix.farm.CollectSave())
	end
end

function PLUGIN:LoadData()
	if SERVER and ix.farm.ApplySave then
		ix.farm.ApplySave(self:GetData() or {})
	end
end

function PLUGIN:PostCleanupMap()
	if SERVER then
		timer.Simple(0, function()
			if ix.plugin.list[self.uniqueID] then
				ix.plugin.list[self.uniqueID]:LoadData()
			end
		end)
	end
end
