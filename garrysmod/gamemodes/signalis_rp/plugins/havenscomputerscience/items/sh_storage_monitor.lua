ITEM.name = "Storage Monitor"
ITEM.description = "A compact storage-bus module. Adhere it to a world container to expose that inventory to a Storage Controller network. Serial/MAC is burned in at manufacture."
ITEM.model = Model("models/eternalis/items/equipment/radio_module.mdl")
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.4
ITEM.category = "Technical"
ITEM.canrename = true
ITEM.organizationenabled = true
ITEM.isCSStorageMonitor = true

function ITEM:GetMonitorMac()
	local mac = self:GetData("meMac")

	if (isstring(mac) and mac != "") then
		return string.upper(mac)
	end

	if (ix.cs and ix.cs.me and ix.cs.me.DeriveMonitorMac) then
		mac = ix.cs.me.DeriveMonitorMac(self:GetID())
	else
		mac = "SM:00:00:00:00"
	end

	return mac
end

function ITEM:GetDescription()
	local base = self.description or ""
	local mac = self:GetMonitorMac()

	return base .. "\nSerial: " .. tostring(mac)
end

ITEM.functions = ITEM.functions or {}

ITEM.functions.Adhere = {
	name = "Adhere to Container",
	tip = "Attach this monitor to the storage container you are looking at.",
	icon = "icon16/link_add.png",
	OnRun = function(item)
		local client = item.player

		if (!IsValid(client) or !SERVER) then
			return false
		end

		if (!(ix.cs and ix.cs.me and ix.cs.me.TryAdhereMonitor)) then
			client:Notify("Storage network unavailable.")
			return false
		end

		local ok, err = ix.cs.me.TryAdhereMonitor(client, item)

		if (!ok) then
			client:Notify(err or "Could not adhere monitor.")
			return false
		end

		return true
	end,
	OnCanRun = function(item)
		return !IsValid(item.entity)
	end
}

if (SERVER) then
	function ITEM:OnInstanced(invID, x, y, item)
		if (!isstring(item:GetData("meMac")) or item:GetData("meMac") == "") then
			local mac = (ix.cs and ix.cs.me and ix.cs.me.DeriveMonitorMac and ix.cs.me.DeriveMonitorMac(item:GetID()))
				or ("SM:" .. string.upper(string.format("%08X", (tonumber(util.CRC(tostring(item:GetID()))) or 0) % 4294967296)))

			item:SetData("meMac", mac)
		end
	end
end
