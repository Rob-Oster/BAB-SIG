ITEM.name = "Diskette"
ITEM.description = "A magneto-optical data storage diskette for Drei-Sterne-OS machines."
ITEM.model = Model("models/eternalis/items/technical/diskette.mdl")
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.1
ITEM.category = "Technical"
ITEM.isCSDiskette = true
-- Default to cheapest tier; concrete items override ITEM.skin.
ITEM.skin = 2
-- Optional: seed instance packages on first spawn (e.g. {"notepad"}).
ITEM.defaultPackages = nil

function ITEM:GetSkin()
	return self:GetData("skin", self.skin or 2)
end

function ITEM:GetCapacity()
	return ix.cs.GetDisketteCapacity(self:GetSkin())
end

function ITEM:GetPackageEntries()
	return ix.cs.ExpandPackageEntries(self:GetData("csPackages", self.defaultPackages or {}))
end

function ITEM:GetPackages()
	return ix.cs.NormalizePackages(self:GetData("csPackages", self.defaultPackages or {}))
end

function ITEM:SetPackages(packages)
	-- Preserve rich PRISM package tables when provided.
	if (istable(packages) and packages[1] and istable(packages[1]) and packages[1].bytecode) then
		self:SetData("csPackages", packages)
		return
	end

	self:SetData("csPackages", ix.cs.NormalizePackages(packages))
end

function ITEM:SetPackageEntries(entries)
	self:SetData("csPackages", entries or {})
end

function ITEM:GetPackageUsedBytes()
	return ix.cs.PackagesUsedBytes(self:GetData("csPackages", self.defaultPackages or {}))
end

function ITEM:GetFreeBytes()
	return math.max(0, self:GetCapacity() - self:GetPackageUsedBytes())
end

function ITEM:CanFitPackage(programIdOrSize)
	local need = tonumber(programIdOrSize)

	if (!need) then
		need = ix.cs.GetProgramInstallSize(programIdOrSize)
	end

	return self:GetFreeBytes() >= (need or 0)
end

function ITEM:FindPackageEntry(programId)
	for _, entry in ipairs(self:GetPackageEntries()) do
		if (entry.id == programId) then
			return entry
		end
	end
end

ITEM.functions = ITEM.functions or {}

ITEM.functions.Prepare = {
	name = "Initialize Volume",
	tip = "Format this diskette for portable file storage.",
	icon = "icon16/drive_add.png",
	OnRun = function(item)
		local client = item.player

		if (SERVER and ix.cs and ix.cs.volumes) then
			ix.cs.volumes.EnsureItemVolume(item, function(volumeId)
				if (IsValid(client) and volumeId) then
					client:Notify("Diskette volume ready: " .. volumeId)
				end
			end)
		end

		return false
	end
}

if (SERVER) then
	function ITEM:OnInstanced(invID, x, y, item)
		-- Persist skin into instance data so it survives if definition changes.
		if (item:GetData("skin") == nil and item.skin != nil) then
			item:SetData("skin", item.skin)
		end

		-- Seed default install packages once (loot / admin give variants).
		if (item:GetData("csPackages") == nil and istable(item.defaultPackages) and #item.defaultPackages > 0) then
			local seeded = ix.cs.NormalizePackages(item.defaultPackages)
			local need = ix.cs.PackagesUsedBytes(seeded)
			local cap = ix.cs.GetDisketteCapacity(item:GetSkin())

			if (need <= cap) then
				item:SetData("csPackages", seeded)
			else
				ErrorNoHalt(string.format("[HavenCS] defaultPackages on %s exceed capacity (%s > %s)\n",
					tostring(item.uniqueID), ix.cs.FormatBytes(need), ix.cs.FormatBytes(cap)))
			end
		end
	end
end
