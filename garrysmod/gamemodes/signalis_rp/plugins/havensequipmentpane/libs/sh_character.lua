ix.char.RegisterVar("CharPanel", {
	bNoNetworking = true,
	bNoDisplay = true,
	OnSet = function(character, value)
		character.vars.charPanel = value
	end,
	OnGet = function(character)
		local panel = character.vars.charPanel

		-- After Helix character:Sync(), client character objects are rebuilt and
		-- this non-networked ref is lost. Recover from the global panel registry.
		if (!panel and CLIENT and ix.haven and ix.haven.RecoverCharPanel) then
			panel = ix.haven.RecoverCharPanel(character)
		elseif (!panel and CLIENT and ix.charPanels) then
			local charID = character:GetID()

			for _, candidate in pairs(ix.charPanels) do
				if (istable(candidate) and candidate.owner == charID) then
					character.vars.charPanel = candidate
					panel = candidate
					break
				end
			end
		end

		return panel
	end,
	alias = "charPanel"
})
