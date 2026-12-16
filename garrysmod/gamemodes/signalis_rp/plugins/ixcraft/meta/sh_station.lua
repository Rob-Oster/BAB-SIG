
local PLUGIN = PLUGIN
PLUGIN.meta = PLUGIN.meta or {}

local STATION = PLUGIN.meta.station or {}
STATION.__index = STATION
STATION.name = "undefined"
STATION.description = "undefined"
STATION.uniqueID = "undefined"
-- Optional: logical station type (e.g. "heat_source") so multiple station entities can satisfy one requirement
STATION.provides = nil

function STATION:GetModel()
	return self.model
end

PLUGIN.meta.station = STATION
