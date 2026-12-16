
local PLUGIN = PLUGIN

function PLUGIN:OnLoaded()
	for _, path in ipairs(self.paths or {}) do
		self.craft.LoadFromDir(path.."/recipes", "recipe")
		self.craft.LoadFromDir(path.."/stations", "station")
	end

	if (ix.buildable and ix.buildable.RegisterFortificationRecipes) then
		ix.buildable.RegisterFortificationRecipes()
	end

	if (ix.ore and ix.ore.RegisterRecipes) then
		ix.ore.RegisterRecipes()
	end

	-- Keep old class names working after the in-dev rename (spawn menu / saves / stale recipes).
	if (ix.emplacement and istable(ix.emplacement.classAliases) and scripted_ents and scripted_ents.Alias) then
		for alias, class in pairs(ix.emplacement.classAliases) do
			scripted_ents.Alias(alias, class)
		end
	end

	-- Soft-check: missing SENTs spawn as ERROR models even when ghosts look fine.
	if (scripted_ents and scripted_ents.Get) then
		for _, className in ipairs({"gred_emp_base", "gred_prop_emp"}) do
			if (!scripted_ents.Get(className)) then
				ErrorNoHalt(string.format("[ixcraft] Required emplacement base SENT missing: %s (vendored Gredwitch Lua failed to load)\n", className))
			end
		end

		-- Backfill stashed parent methods from the registered SENT if load order skipped them.
		if (ix.emplacement) then
			ix.emplacement._gred = ix.emplacement._gred or {}
			local stored = scripted_ents.GetStored and scripted_ents.GetStored("gred_emp_base")

			if (stored and istable(stored.t)) then
				for _, method in ipairs({"Initialize", "OnRemove", "PreFire", "CanShoot"}) do
					if (!isfunction(ix.emplacement._gred[method]) and isfunction(stored.t[method])) then
						ix.emplacement._gred[method] = stored.t[method]
					end
				end
			end

			if (!isfunction(ix.emplacement._gred.Initialize)) then
				ErrorNoHalt("[ixcraft] gred_emp_base.Initialize was not captured — builds will spawn as ERROR\n")
			end
		end

		if (ix.emplacement and istable(ix.emplacement.defs)) then
			for key, def in pairs(ix.emplacement.defs) do
				if (istable(def) and isstring(def.entClass) and !scripted_ents.Get(def.entClass)) then
					ErrorNoHalt(string.format("[ixcraft] Emplacement SENT missing: %s (def %s)\n", def.entClass, tostring(key)))
				end
			end
		end
	end
end
