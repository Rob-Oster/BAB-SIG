ITEM.name = "NVS-Modul"
ITEM.description = "Nicht-Volatiler Speicher. Experimental non-volatile flash storage module."
ITEM.model = Model("models/illusion/eftcontainers/flashstorage.mdl")
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.15
ITEM.price = 950
ITEM.category = "Tools"

function ITEM:GetDescription()
	return ix.spy.BuildNvsItemDescription(self)
end

ITEM.functions.BrowseStorage = {
	name = "Browse Archives",
	icon = "icon16/database.png",
	OnRun = function(item)
		ix.spy.OpenNvsBrowserForClient(item.player, item)
		return false
	end,
	OnCanRun = function(item)
		return !IsValid(item.entity) and ix.spy.CanManageDevice(item, item.player)
	end
}

ITEM.functions.CopyRecording = {
	name = "Copy Recording to Module",
	icon = "icon16/page_copy.png",
	OnClick = function(item)
		ix.spy.OpenNvsImportMenu(item, false)
		return false
	end,
	OnCanRun = function(item)
		return !IsValid(item.entity) and ix.spy.CanManageDevice(item, item.player)
	end
}

ITEM.functions.MoveRecording = {
	name = "Move Recording to Module",
	icon = "icon16/page_go.png",
	OnClick = function(item)
		ix.spy.OpenNvsImportMenu(item, true)
		return false
	end,
	OnCanRun = function(item)
		return !IsValid(item.entity) and ix.spy.CanManageDevice(item, item.player)
	end
}

function ITEM:OnInstanced(invID, x, y)
	self:SetData("archives", {})
	self:SetData("nextArchiveID", 1)
end

function ITEM:OnLoadData()
	if (!istable(self:GetData("archives"))) then
		self:SetData("archives", {})
	end

	if (!tonumber(self:GetData("nextArchiveID"))) then
		self:SetData("nextArchiveID", 1)
	end
end

function ITEM:OnRestored()
	if (!istable(self:GetData("archives"))) then
		self:SetData("archives", {})
	end

	if (SERVER) then
		local archives = self:GetData("archives", {})
		local changed = false

		-- JSON load turns digit string keys into numbers; every archive lookup is
		-- string-keyed, so numeric keys make open/delete/export silently miss
		local badKeys

		for key in pairs(archives) do
			if (!isstring(key)) then
				badKeys = badKeys or {}
				badKeys[#badKeys + 1] = key
			end
		end

		if (badKeys) then
			for _, key in ipairs(badKeys) do
				archives[tostring(key)] = archives[key]
				archives[key] = nil
			end

			changed = true
		end

		for _, archive in pairs(archives) do
			if (istable(archive) and ix.spy.LogStoreFreeze(archive)) then
				changed = true
			end
		end

		if (changed) then
			ix.spy.SetItemDataNoEntity(self, "archives", archives)
		end

		ix.spy.SyncNvsCounts(self)
	end
end
