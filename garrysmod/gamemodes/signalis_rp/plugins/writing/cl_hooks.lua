
local PLUGIN = PLUGIN

ix.util.Include("derma/cl_photocopier.lua")

netstream.Hook("ixWritingOpenPhotocopier", function(copierIndex)
	local copier = Entity(tonumber(copierIndex) or 0)

	if (!IsValid(copier)) then
		return
	end

	PLUGIN:OpenPhotocopierMenu(copier)
end)

netstream.Hook("ixViewPaper", function(maxPages, startFromPage0, backgroundPhoto, itemID, pages, bEditable)
	if (ix.writing and ix.writing.OpenViewPaperUI) then
		ix.writing.OpenViewPaperUI(maxPages, startFromPage0, backgroundPhoto, itemID, pages, bEditable)

		return
	end

	bEditable = tobool(bEditable)
	startFromPage0 = tobool(startFromPage0)
	pages = PLUGIN:NormalizeWritingPages(pages, startFromPage0)

	if (bEditable and !PLUGIN:PlayerHasWritingTool(LocalPlayer())) then
		LocalPlayer():Notify("You need a pen or pencil to write on that.")

		return
	end

	if bEditable then
		local panel = vgui.Create("ixPaperEdit")
		panel.maxPages = maxPages
		panel.startFromPage0 = startFromPage0
		panel:SetPages(pages)
		panel:SetEditable(bEditable)
		panel:SetItemID(itemID)
	else
		local panel = vgui.Create("ixPaperView")
		panel.pages = pages
		panel.maxPages = maxPages
		panel.startFromPage0 = startFromPage0
		if backgroundPhoto then
			panel.img_bg:SetImage(backgroundPhoto)
		end
		panel:SetItemID(itemID)
		panel:OpenToFirstPage()
	end
end)

netstream.Hook("ixEditTitlePaper", function(itemID)
	if (!PLUGIN:PlayerHasWritingTool(LocalPlayer())) then
		LocalPlayer():Notify("You need a pen or pencil to write on that.")

		return
	end

	local panel = vgui.Create("ixPaperEditTitle")
	panel:SetItemID(itemID)
end)


netstream.Hook("ixGenericItemEdit", function(itemID, dataType, maxLength)
	local panel = vgui.Create("ixGenericEdit")
	panel.itemID = itemID
	panel.dataType = dataType
	panel.maxLength = maxLength
	panel:AfterInit()
end)
