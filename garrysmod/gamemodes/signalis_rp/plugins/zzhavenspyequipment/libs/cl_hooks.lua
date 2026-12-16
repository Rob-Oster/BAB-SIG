-- Helix draws the action bar in PostDrawHUD (before VGUI), so panels paint over it. Redraw after VGUI.
hook.Add("DrawOverlay", "ixSpyEquipment_ActionBarOverlay", function()
	if (!ix or !ix.bar) then
		return
	end

	local finish = ix.bar.actionEnd or 0

	if (finish <= CurTime()) then
		return
	end

	if ((ix.bar.actionText or "") == "") then
		return
	end

	if (IsValid(ix.gui.deathScreen)) then
		return
	end

	if (IsValid(ix.gui.characterMenu) and !ix.gui.characterMenu:IsClosing()) then
		return
	end

	cam.Start2D()
	ix.bar.DrawAction()
	cam.End2D()
end)
