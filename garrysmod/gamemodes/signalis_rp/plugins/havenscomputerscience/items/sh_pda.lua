--[[
	Handheld Drei-Sterne terminal. Machine state lives in the CS DB/shadow —
	item.data only stores the light csMachineId key (same pattern as writing/spy).
]]

ITEM.name = "PDA Handterminal Typ K-4"
ITEM.description = "Compact handheld terminal issued for portable computing tasks. Carried by all sorts of personnel for all sorts of reasons, as long as they can afford a terminal or get one issued to them."
ITEM.model = Model("models/stalker2_item/sk_pda_tp.mdl")
ITEM.width = 2
ITEM.height = 1
ITEM.weight = 0.65
ITEM.price = 50
ITEM.category = "Technical"
ITEM.canrename = true
ITEM.organizationenabled = true

-- Itemforge-style submaterial map (index → path).
ITEM.submaterial = {
	[1] = "phoenix_storms/black_chrome"
}

ITEM.isCSHandheld = true
ITEM.csNoFloppy = true

local function ApplySubmaterials(ent, item)
	if (!IsValid(ent) or !item) then
		return
	end

	if (ix.itemforge and ix.itemforge.ApplyMaterialSubmaterialColor) then
		ix.itemforge.ApplyMaterialSubmaterialColor(ent, item.material, item.submaterial, item.color)
		return
	end

	if (!istable(item.submaterial)) then
		return
	end

	for k, path in pairs(item.submaterial) do
		local idx = tonumber(k)

		if (idx != nil and isstring(path) and path != "") then
			ent:SetSubMaterial(idx, path)
		end
	end
end

function ITEM:OnEntityCreated(entity)
	ApplySubmaterials(entity, self)
end

function ITEM:EnsureMachineId()
	local existing = self:GetData("csMachineId")

	if (isstring(existing) and existing != "") then
		return existing
	end

	if (!SERVER or !ix.cs or !ix.cs.NewID) then
		return nil
	end

	local machineId = ix.cs.NewID("m")
	-- Light key only — never put OS state / FS / bytecode on the item.
	self:SetData("csMachineId", machineId)

	return machineId
end

function ITEM:OnInstanced()
	if (SERVER) then
		self:EnsureMachineId()
	end
end

function ITEM:OnRestored()
	if (!SERVER or !ix.cs or !ix.cs.machines) then
		return
	end

	local machineId = self:EnsureMachineId()

	if (!isstring(machineId) or machineId == "") then
		return
	end

	if (ix.cs.machines.BindHandheldItem) then
		ix.cs.machines.BindHandheldItem(self, machineId)
	end
end

ITEM.functions.UnlockDevice = {
	name = "Unlock Device",
	icon = "icon16/computer.png",
	OnRun = function(item)
		local client = item.player

		if (!IsValid(client)) then
			return false
		end

		if (ix.cs and ix.cs.machines and ix.cs.machines.OpenForHandheld) then
			local ok, err = ix.cs.machines.OpenForHandheld(client, item)

			if (!ok and err and IsValid(client)) then
				client:Notify(err)
			end
		end

		return false
	end,
	OnCanRun = function(item)
		return IsValid(item.player)
	end
}
