ix.emplacement = ix.emplacement or {}

net.Receive("ixEmpOpenMenu", function()
	local ent = net.ReadEntity()

	if (!IsValid(ent) or !ent.IsIxEmplacement) then
		return
	end

	-- Resolve hull/yaw → gun if a prop was written somehow.
	if (ix.emplacement.Resolve) then
		ent = ix.emplacement.Resolve(ent) or ent
	end

	if (!IsValid(ent) or !ent.IsIxEmplacement) then
		return
	end

	if (ix.menu and ix.menu.IsOpen and ix.menu.IsOpen()) then
		return
	end

	local options = {}

	if (ent.GetDeconstructing and ent:GetDeconstructing()) then
		local points = 0

		if (ent.GetDeconstructPoints) then
			points = tonumber(ent:GetDeconstructPoints()) or 0
		end

		if (points <= 0) then
			-- true = use Helix ixEntityMenuSelect (server patches range for emplacements).
			options["Cancel Deconstruction"] = true
		end

		options["Deconstruct (Hands LMB / RMB)"] = true
	else
		if (!(ent.IxIsLoaded and ent:IxIsLoaded())) then
			options["Deconstruct"] = true
		end
	end

	if (table.IsEmpty(options)) then
		return
	end

	ix.menu.Open(options, ent)
end)

-- Hull/yaw props are what players aim at; forward their entity tip to the gun.
hook.Add("ShouldPopulateEntityInfo", "ixEmpHideForActiveGunner", function(ent)
	local emp = ix.emplacement.Resolve and ix.emplacement.Resolve(ent) or nil

	if (!IsValid(emp)) then
		return
	end

	local client = LocalPlayer()
	local shooter = emp.GetShooter and emp:GetShooter() or nil

	if (IsValid(client) and IsValid(shooter) and shooter == client) then
		return false
	end
end)

hook.Add("PopulateEntityInfo", "ixEmpHullTooltip", function(ent, tooltip)
	if (!IsValid(ent) or !IsValid(tooltip)) then
		return
	end

	-- Gun ents use OnPopulateEntityInfo directly.
	if (ent.IsIxEmplacement) then
		return
	end

	local emp = ix.emplacement.Resolve and ix.emplacement.Resolve(ent) or nil

	if (!IsValid(emp) or !emp.OnPopulateEntityInfo) then
		return
	end

	emp:OnPopulateEntityInfo(tooltip)
end)
