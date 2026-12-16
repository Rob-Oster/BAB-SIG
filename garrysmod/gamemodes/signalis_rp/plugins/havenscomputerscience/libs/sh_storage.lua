--[[
	Storage units for Drei-Sterne-OS.
	Diskette skins map to capacity (2 cheapest/smallest → 0 premium/largest).
]]

ix.cs = ix.cs or {}

local KB = 1024
local MB = 1024 * KB

-- Skin → capacity (bytes). Matches models/eternalis/.../diskette.mdl skins.
ix.cs.DISKETTE_TIERS = {
	[2] = {
		label = "Low-Density",
		short = "DD",
		capacity = 720 * KB, -- 720 KB
		priceHint = "cheap"
	},
	[1] = {
		label = "High-Density",
		short = "HD",
		capacity = 1440 * KB, -- 1.44 MB — fits Domain Controller (512 KB) + room
		priceHint = "mid"
	},
	[0] = {
		label = "Extended-Density",
		short = "ED",
		capacity = 2880 * KB, -- 2.88 MB
		priceHint = "premium"
	}
}

-- Default fixed disk on a desktop computer.
ix.cs.DEFAULT_MACHINE_CAPACITY = 32 * MB

function ix.cs.FormatBytes(n)
	n = tonumber(n) or 0

	if (n >= MB) then
		return string.format("%.2f MB", n / MB)
	end

	if (n >= KB) then
		return string.format("%.0f KB", n / KB)
	end

	return string.format("%d B", math.floor(n))
end

function ix.cs.GetDisketteTier(skin)
	skin = tonumber(skin)

	if (skin == nil) then
		skin = 2
	end

	return ix.cs.DISKETTE_TIERS[skin] or ix.cs.DISKETTE_TIERS[2]
end

function ix.cs.GetDisketteCapacity(skin)
	return ix.cs.GetDisketteTier(skin).capacity
end

function ix.cs.GetProgramInstallSize(programId)
	local prog = ix.cs.GetProgram(programId)

	if (!prog) then
		return 0
	end

	if (prog.system) then
		return 0
	end

	return math.max(0, tonumber(prog.installSize) or (64 * KB))
end

--- Normalize package list from item data to program ids only.
-- Accepts {"notepad"} or {{id="notepad"}, {id="prism_x", prism=true, ...}, ...}
function ix.cs.NormalizePackages(raw)
	local out = {}
	local seen = {}

	for _, entry in ipairs(ix.cs.ExpandPackageEntries(raw)) do
		if (entry.id and !seen[entry.id]) then
			seen[entry.id] = true
			out[#out + 1] = entry.id
		end
	end

	return out
end

--- Full package entries (built-in ids or PRISM executables burned onto media).
function ix.cs.ExpandPackageEntries(raw)
	local out = {}

	if (!istable(raw)) then
		return out
	end

	for _, entry in ipairs(raw) do
		if (isstring(entry) and entry != "") then
			out[#out + 1] = {
				id = entry,
				name = (ix.cs.GetProgram(entry) and ix.cs.GetProgram(entry).name) or entry,
				prism = false,
				installSize = ix.cs.GetProgramInstallSize(entry)
			}
		elseif (istable(entry) and isstring(entry.id) and entry.id != "") then
			local prism = entry.prism == true or isstring(entry.bytecode)
			local size = tonumber(entry.installSize)

			if (!size or size <= 0) then
				if (prism and isstring(entry.bytecode)) then
					size = math.max(8 * 1024, math.ceil(#entry.bytecode * 0.75))
				else
					size = ix.cs.GetProgramInstallSize(entry.id)
				end
			end

			out[#out + 1] = {
				id = entry.id,
				name = isstring(entry.name) and string.sub(entry.name, 1, 48) or entry.id,
				prism = prism,
				bytecode = prism and entry.bytecode or nil,
				author = entry.author,
				installSize = size
			}
		end
	end

	return out
end

function ix.cs.PackagesUsedBytes(packages)
	local used = 0

	for _, entry in ipairs(ix.cs.ExpandPackageEntries(packages)) do
		used = used + (tonumber(entry.installSize) or 0)
	end

	return used
end
