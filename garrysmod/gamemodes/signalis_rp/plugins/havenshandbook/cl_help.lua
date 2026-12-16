if (!CLIENT) then return end

hook.Add("PopulateHelpMenu", "ixHavensHandbook", function(tabs)
	tabs["handbook"] = function(container)
		if (ix.handbook and ix.handbook.PopulateHelpPanel) then
			ix.handbook.PopulateHelpPanel(container)
		end
	end
end)
