local PLUGIN = PLUGIN

function PLUGIN:OpenPhotocopierMenu(client, copier)
	if (!IsValid(client) or !IsValid(copier)) then
		return
	end

	if (!self:PlayerNearPhotocopier(client, copier)) then
		client:Notify("You are too far from the photocopier.")

		return
	end

	netstream.Start(client, "ixWritingOpenPhotocopier", copier:EntIndex())
end

netstream.Hook("ixWritingPhotocopy", function(client, copierIndex, sourceID, targetID, startPage, endPage)
	local plugin = ix.plugin.Get("writing")

	if (!plugin) then
		return
	end

	local copier = Entity(tonumber(copierIndex) or 0)

	if (!IsValid(copier) or copier:GetClass() != "ix_writing_photocopier") then
		client:Notify("That photocopier is no longer available.")

		return
	end

	if (!plugin:PlayerNearPhotocopier(client, copier)) then
		client:Notify("You are too far from the photocopier.")

		return
	end

	sourceID = tonumber(sourceID)
	targetID = tonumber(targetID)
	startPage = tonumber(startPage)
	endPage = tonumber(endPage)

	if (startPage == 0) then
		startPage = nil
	end

	if (endPage == 0) then
		endPage = nil
	end

	if (!sourceID or !targetID) then
		return
	end

	local sourceItem = ix.item.instances[sourceID]
	local targetItem = ix.item.instances[targetID]
	local ok, message = plugin:PerformPhotocopy(client, sourceItem, targetItem, startPage, endPage)

	client:Notify(message or "Could not copy that document.")
end)

function PLUGIN:SaveData()
	local photocopiers = {}

	for _, ent in ipairs(ents.FindByClass(self.PHOTOCOPIER_CLASS)) do
		if (IsValid(ent)) then
			photocopiers[#photocopiers + 1] = {
				pos = ent:GetPos(),
				ang = ent:GetAngles(),
			}
		end
	end

	self:SetData({
		photocopiers = photocopiers,
	})
end

function PLUGIN:LoadData()
	local data = self:GetData() or {}

	for _, info in ipairs(data.photocopiers or {}) do
		if (!istable(info) or !info.pos) then
			continue
		end

		local ent = ents.Create(self.PHOTOCOPIER_CLASS)

		if (!IsValid(ent)) then
			continue
		end

		ent:SetPos(info.pos)
		ent:SetAngles(info.ang or angle_zero)
		ent:Spawn()
		ent:Activate()
	end
end
