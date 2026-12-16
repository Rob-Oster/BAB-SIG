-- Helper function to check if paper has content
local function paperHasContent(item)
	if not item then return false end
	if not item.GetData then return false end

	if (ix.writing and ix.writing.ItemHasContent and ix.writing.ItemHasContent(item)) then
		return true
	end
	
	-- Check title
	local title = item:GetData("title")
	if title and string.len(tostring(title)) > 0 then
		return true
	end

	-- Prefer light index — page bodies are no longer synced to clients.
	local writtenCount = tonumber(item:GetData("writtenCount", nil))
	if writtenCount and writtenCount > 0 then
		return true
	end
	
	-- Legacy fallback if an old client still has pages cached locally
	local pages = item:GetData("pages")
	if pages then
		if istable(pages) and #pages > 0 then
			for _, page in ipairs(pages) do
				if page then
					local pageText = ""
					if istable(page) then
						pageText = page.text or ""
					elseif isstring(page) then
						pageText = page
					end
					if pageText and string.len(tostring(pageText)) > 0 then
						return true
					end
				end
			end
		elseif isstring(pages) and string.len(pages) > 0 then
			return true
		end
	end
	
	return false
end

-- Helper function to find best paper to use
local function findBestPaper(inv)
	local blankPaper = nil
	local writtenPaper = nil
	
	for _, item in pairs(inv:GetItems()) do
		if item.uniqueID == "paper" then
			if not paperHasContent(item) then
				blankPaper = item
				break
			elseif not writtenPaper then
				writtenPaper = item
			end
		end
	end
	
	return blankPaper, writtenPaper
end

-- Function to create a noticeboard panel for a specific board ID
local function createNoticeBoardPanel(boardID)
	local PANEL = {}
	
	function PANEL:Init()
		self:MakePopup()
		self:SetSize(ScrW(), ScrH())
		
		self.notices = {}
		self.boardID = boardID
		
		self:SetSkin("glass")
		
		main = self:Add("DPanel")
			main:SetSize(768, 512)
			main:Center()
			main:SetPaintBackground(false)
			main:DockPadding(0, 12, 0, 12)
			main:DockMargin(0, 0, 0, 0)
			
			s1 = main:Add("DPanel")
				s1:SetSize(768 / 3, 888)
				s1:Dock(LEFT)
				s1:DockPadding(5, 0, 5, 0)
				s1:SetPaintBackground(false)
				
			s2 = main:Add("DPanel")
				s2:SetSize((768 / 3) * 2, 888)
				s2:Dock(LEFT)
				s2:SetWrap(true)
				s2:DockPadding(5, 0, 5, 0)
				s2:SetPaintBackground(false)
							
		exitButton = self:Add("DButton")
			exitButton:SetSize(768, 24)
			exitButton:SetText("Exit")
			
			local x, y = main:GetPos()
			exitButton:SetPos(x, y + 512 + 12)
			
			exitButton.DoClick = function(this)
				self:panelExit()
			end;
			
		-- Admin-only button to set board ID
		if LocalPlayer():IsAdmin() then
			adminButton = self:Add("DButton")
			adminButton:SetSize(768, 24)
			adminButton:SetText("Set Board ID")
			
			adminButton:SetPos(x, y + 512 + 12 + 24 + 6) -- Under exit button with 6px spacing
			
			adminButton.DoClick = function(this)
				-- Find the closest noticeboard entity
				local closestEnt = nil
				local closestDist = math.huge
				local playerPos = LocalPlayer():GetPos()
				
				for _, ent in ipairs(ents.FindByClass("helix_noticeboard")) do
					if IsValid(ent) then
						local dist = playerPos:Distance(ent:GetPos())
						if dist < closestDist and dist < 200 then -- Within 200 units
							closestDist = dist
							closestEnt = ent
						end
					end
				end
				
				if IsValid(closestEnt) then
					local currentBoardID = closestEnt:GetNWInt("noticeBoardID", boardID)
					Derma_StringRequest(
						"Set Board ID",
						"Enter the board ID (1-512):",
						tostring(currentBoardID),
						function(text)
							if not LocalPlayer():IsAdmin() then return end -- Double check admin
							local newBoardID = tonumber(text)
							if newBoardID and newBoardID >= 1 and newBoardID <= 512 then
								-- Close the current panel, then send the board ID change
								if IsValid(PLUGIN and PLUGIN.currentPanel) then
									local panel = PLUGIN.currentPanel
									-- Remove immediately without animation so server can reopen quickly
									panel:Remove()
									PLUGIN.currentPanel = nil
								end
								-- Small delay to ensure panel is fully removed, then send the change
								timer.Simple(0.1, function()
									netstream.Start("ixNoticeBoardSetID", closestEnt:EntIndex(), newBoardID)
								end)
							else
								LocalPlayer():Notify("Invalid board ID. Must be between 1 and 512.")
							end
						end
					)
				else
					LocalPlayer():Notify("Could not find noticeboard entity.")
				end
			end;
			
			adminButton:SetAlpha(0)
		end
			
		title = self:Add("DLabel")
			title:SetSize(768, 48)
			title:SetText("Notice Board")
			title:SetPos(x, y - (35 + 12))
			title:SetFont("ixChatFont")
			title:SetContentAlignment(5)
		
		self:SetAlpha(0)
		s1:SetAlpha(0)
		s2:SetAlpha(0)
		title:SetAlpha(0)
		exitButton:SetAlpha(0)
		if LocalPlayer():IsAdmin() and adminButton then
			adminButton:SetAlpha(0)
		end
		self:AlphaTo(255, 0.5, 0, function()
			title:AlphaTo(255, 0.6)
			exitButton:AlphaTo(255, 0.6)
			if LocalPlayer():IsAdmin() and adminButton then
				adminButton:AlphaTo(255, 0.6)
			end
			s1:AlphaTo(255, 0.3, 0, function()
				s2:AlphaTo(255, 0.3)
			end)
		end)
	end;
	
	function PANEL:loadText(index)
		s2:AlphaTo(0, 0.3, 0, function()
			s2:Clear()
			
			-- Create scrollable panel for notice text
			local scrollPanel = s2:Add("DScrollPanel")
				scrollPanel:Dock(FILL)
				scrollPanel:DockMargin(0, 0, 0, 0)
			
			noticeText = scrollPanel:Add("DLabel")
				noticeText:Dock(TOP)
				noticeText:SetWrap(true)
				noticeText:SetAutoStretchVertical(true)
				noticeText:SetFont("ixSmallFont")
				noticeText:SetTextColor(Color(255, 255, 255))
				if(self.notices[index]) then
					noticeText:SetText(self.notices[index]["text"] or "")
				end
				noticeText:SetContentAlignment(7)
				noticeText:SetTextInset(4, 4) -- Add padding
			
			-- Show owner name for admins (below notice text, above buttons)
			if LocalPlayer():IsAdmin() and self.notices[index] and self.notices[index]["ownerName"] then
				local ownerLabel = s2:Add("DLabel")
				ownerLabel:Dock(BOTTOM)
				ownerLabel:SetHeight(20)
				ownerLabel:DockMargin(0, 10, 0, 12)
				ownerLabel:SetText("Posted by: " .. self.notices[index]["ownerName"])
				ownerLabel:SetFont("ixSmallFont")
				ownerLabel:SetTextColor(Color(200, 200, 200))
				ownerLabel:SetContentAlignment(4) -- Left align
				ownerLabel:SetTextInset(4, 0)
			end
				
			removeText = s2:Add("DButton")
				removeText:Dock(BOTTOM)
				removeText:SetHeight(24)
				removeText:SetText("Remove Notice")
				removeText:SetDisabled(true)
				removeText.DoClick = function()
					Derma_Query("Are you sure you want to remove this notice? (This cannot be undone!)", "Are You Sure?", "Yes", function()
						-- Remove from local table first
						table.remove(self.notices, index)
						-- Send to server
						netstream.Start("ixNoticeRemove", boardID, index)
						
						-- Refresh the menu with updated local notices
						self:populate(self.notices)
					end, "No")
				end;
			editText = s2:Add("DButton")
				editText:Dock(BOTTOM)
				editText:SetHeight(24)
				editText:DockMargin(0, 12, 0, 12)
				editText:SetText("Edit Notice")
				editText.DoClick = function()
					self:editText(index)
				end;
				editText:SetDisabled(true)
			
			if(self.notices[index]) then
				local noticeOwner = self.notices[index]["owner"]
				local currentCharID = LocalPlayer():GetCharacter() and LocalPlayer():GetCharacter():GetID()
				
				-- Non-admins can only edit/remove their own notices
				-- Admins can edit/remove any notice
				if LocalPlayer():IsAdmin() or (noticeOwner and currentCharID == noticeOwner) then
					editText:SetDisabled(false)
					removeText:SetDisabled(false)
				end
			end;
			s2:AlphaTo(255, 0.3)
		end)
	end;
	
	function PANEL:editText(index)
		s2:AlphaTo(0, 0.3, 0, function()
			s2:Clear()
			noticeEdit = s2:Add("DTextEntry")
				noticeEdit:Dock(FILL)
				noticeEdit:SetMultiline(true)
				noticeEdit:SetFont("ixChatFont")
				if(self.notices[index]) then
					local noticeText = self.notices[index]["text"] or ""
					noticeEdit:SetText(noticeText)
				end
			saveText = s2:Add("DButton")
				saveText:Dock(BOTTOM)
				saveText:SetHeight(24)
				saveText:SetText("Save Notice")
				saveText:DockMargin(0, 12, 0, 0)
				saveText.DoClick = function()
					if(self.notices[index]) then
						self.notices[index]["text"] = noticeEdit:GetText()
						
						-- Check if this is a new notice (has _paperID) and consume paper now
						-- NO ADMIN CHECK - everyone consumes paper if config requires it
						local consumePaper = ix.config.Get("noticeboardConsumePaper", true)
						local paperID = self.notices[index]["_paperID"]
						
						-- Verify paper still exists in inventory before consuming
						if paperID and consumePaper then
							local char = LocalPlayer():GetCharacter()
							if char then
								local inv = char:GetInventory()
								local paperStillExists = false
								for _, item in pairs(inv:GetItems()) do
									if item:GetID() == paperID and item.uniqueID == "paper" then
										paperStillExists = true
										break
									end
								end
								
								if paperStillExists then
									netstream.Start("ixNoticeTakePaper", boardID, paperID)
								end
							end
							self.notices[index]["_paperID"] = nil  -- Clear the flag
						end
						
						netstream.Start("ixNoticeUpdate", boardID, index, noticeEdit:GetText(), LocalPlayer():GetCharacter():GetID(), self.notices[index]["label"])
					end
					-- Refresh the menu properly after saving
					self:populate(self.notices)
					self:loadText(index)
				end;
			s2:AlphaTo(255, 0.3)
		end)
	end;
	
	function PANEL:createNewNotice(inv, paperItem)
		-- Get paper data if it exists
		local paperTitle = ""
		local paperText = ""
		
		if paperItem and paperItem.GetData then
			-- Get title (this should be available on client)
			paperTitle = paperItem:GetData("title", "") or ""
			
			-- Get paper ID to request pages from server
			local paperID = paperItem:GetID()
			
			-- Function to process paper data and create notice
			local function processPaperData(title, text)
				-- Request notice name, pre-fill with paper title if available
				Derma_StringRequest("Notice Name", "What would you like to label your notice?", title, function(titleLabel)
					if (string.len(titleLabel) < 6) then return end;
					
					-- Create notice with paper content if available
					local newNotice = {
						owner = LocalPlayer():GetCharacter():GetID(), 
						label = titleLabel, 
						text = text,
						_paperID = paperID  -- Store paper ID for consumption when saved
					}
					table.insert(self.notices, newNotice)
					self:populate(self.notices)
					-- Open edit mode with the paper content pre-filled
					self:editText(#self.notices)
				end)
			end
			
			-- Try to get pages locally first (might be synced)
			local pages = nil
			if paperItem.GetData then
				pages = paperItem:GetData("pages")
			end
			
			-- Also check server item instance
			if not pages and paperItem.id and ix.item.instances and ix.item.instances[paperItem.id] then
				local serverItem = ix.item.instances[paperItem.id]
				if serverItem and serverItem.GetData then
					pages = serverItem:GetData("pages")
				end
			end
			
			-- Convert pages array to string if we have it
			if pages then
				if istable(pages) and #pages > 0 then
					for i = 1, #pages do
						if pages[i] and isstring(pages[i]) then
							if string.len(pages[i]) > 0 then
								paperText = paperText .. (paperText ~= "" and "\n\n" or "") .. pages[i]
							end
						end
					end
				elseif isstring(pages) and string.len(pages) > 0 then
					paperText = pages
				end
			end
			
			-- If we have pages, process immediately
			if paperText and string.len(paperText) > 0 then
				processPaperData(paperTitle, paperText)
			else
				-- Request pages from server and wait for response
				if paperID then
					-- Store callback for when server responds
					if not PLUGIN then PLUGIN = {} end
					if not PLUGIN.pendingPaperCallbacks then PLUGIN.pendingPaperCallbacks = {} end
					
					PLUGIN.pendingPaperCallbacks[paperID] = function(serverPages)
						local serverText = ""
						if serverPages and istable(serverPages) and #serverPages > 0 then
							for i = 1, #serverPages do
								if serverPages[i] and isstring(serverPages[i]) then
									if string.len(serverPages[i]) > 0 then
										serverText = serverText .. (serverText ~= "" and "\n\n" or "") .. serverPages[i]
									end
								end
							end
						end
						processPaperData(paperTitle, serverText)
					end
					
					-- Request pages from server
					netstream.Start("ixNoticeGetPaperPages", paperID)
					
					-- Wait for server response - don't show dialog yet
					-- The callback will show it when pages arrive
				else
					-- No paper ID, just process with what we have
					processPaperData(paperTitle, paperText)
				end
			end
		end
	end
	
	function PANEL:populate(data)
		s1:Clear()
		s2:Clear()
		
		self.notices = data or {}
		
		noticeList = s1:Add("DScrollPanel")
			noticeList:Dock(FILL)
			noticeList:DockMargin(0, 0, 0, 12)
			
		newNotice = s1:Add("DButton")
			newNotice:Dock(BOTTOM)
			newNotice:SetText("New Notice")
			newNotice.DoClick = function()
				local char = LocalPlayer():GetCharacter()
				if not char then return end
				
				-- Check if paper consumption is enabled
				local consumePaper = ix.config.Get("noticeboardConsumePaper", true)
				
				local inv = char:GetInventory()
				local blankPaper, writtenPaper = findBestPaper(inv)
				local hasPaper = blankPaper ~= nil or writtenPaper ~= nil
				
				-- Check if we need paper and don't have it - show notification and return
				if consumePaper and not hasPaper then
					LocalPlayer():Notify("You need paper to create a notice.")
					return
				end
				
				-- Also check if button appears disabled (dimmed) - this means no paper
				if newNotice:GetAlpha() < 200 and consumePaper and not hasPaper then
					LocalPlayer():Notify("You need paper to create a notice.")
					return
				end
				
				-- If we have written paper but no blank paper, ask for confirmation (if config allows)
				-- Show confirmation for everyone (including admins) when they only have written paper
				if consumePaper and writtenPaper and not blankPaper then
					if ix.config.Get("noticeboardAllowWrittenPaper", true) then
						local paperTitle = writtenPaper:GetData("title") or "untitled"
						Derma_Query("You only have paper with content (titled: \"" .. tostring(paperTitle) .. "\"). Are you sure you want to destroy it to create a notice?", "Destroy Written Paper?", "Yes", function()
							self:createNewNotice(inv, writtenPaper)
						end, "No")
						return
					else
						LocalPlayer():Notify("You cannot use written paper to create notices.")
						return
					end
				elseif consumePaper and writtenPaper and blankPaper then
					-- We have both, use blank paper (no confirmation needed)
					self:createNewNotice(inv, blankPaper)
				else
					-- Use blank paper if available, otherwise written paper (or nil if admin/no paper needed)
					local paperToUse = blankPaper or writtenPaper
					self:createNewNotice(inv, paperToUse)
				end
			end;
			
			-- Update button text based on paper availability and config
			local char = LocalPlayer():GetCharacter()
			if char then
				local consumePaper = ix.config.Get("noticeboardConsumePaper", true)
				local inv = char:GetInventory()
				local blankPaper, writtenPaper = findBestPaper(inv)
				local hasPaper = blankPaper ~= nil or writtenPaper ~= nil
				
				if LocalPlayer():IsAdmin() then
					newNotice:SetText("New Notice")
					newNotice:SetDisabled(false)
					newNotice:SetAlpha(255)
				elseif not consumePaper then
					newNotice:SetText("New Notice")
					newNotice:SetDisabled(false)
					newNotice:SetAlpha(255)
				elseif hasPaper then
					newNotice:SetText("New Notice (Consumes one paper)")
					newNotice:SetDisabled(false)
					newNotice:SetAlpha(255)
				else
					-- Don't disable the button, just make it look disabled and show notification on click
					newNotice:SetText("New Notice (Requires one paper)")
					newNotice:SetDisabled(false)
					-- Make it look disabled with alpha
					newNotice:SetAlpha(150)
				end
			end
		
		for i, v in ipairs(self.notices) do
			local noticeButton = noticeList:Add("DButton")
				noticeButton:Dock(TOP)
				noticeButton:DockMargin(0, 0, 0, 12)
				
				-- Calculate height based on number of lines in title
				local labelText = v["label"] or ""
				local lineCount = 1
				if labelText then
					-- Count newlines
					for _ in string.gmatch(labelText, "\n") do
						lineCount = lineCount + 1
					end
				end
				
				-- Set button height based on line count (minimum 24, +16 per additional line)
				local buttonHeight = math.max(24, 24 + (lineCount - 1) * 16)
				noticeButton:SetHeight(buttonHeight)
				
				-- Store text for custom rendering
				noticeButton.buttonText = labelText
				noticeButton:SetText("") -- Clear default text
				
				-- Custom Paint function to center text manually
				noticeButton.Paint = function(self, w, h)
					-- Draw default button
					DButton.Paint(self, w, h)
					
					-- Draw centered text
					if self.buttonText then
						surface.SetFont("DermaDefault")
						surface.SetTextColor(color_white)
						
						-- Split text into lines
						local lines = {}
						for line in string.gmatch(self.buttonText, "([^\n]+)") do
							table.insert(lines, line)
						end
						
						if #lines == 0 then
							lines = {self.buttonText}
						end
						
						-- Calculate total height of text
						local lineHeight = draw.GetFontHeight("DermaDefault")
						local totalHeight = #lines * lineHeight
						local startY = (h - totalHeight) / 2
						
						-- Draw each line centered
						for i, line in ipairs(lines) do
							local textW = surface.GetTextSize(line)
							local x = (w - textW) / 2
							local y = startY + (i - 1) * lineHeight
							surface.SetTextPos(math.max(8, x), y) -- Minimum 8px padding
							surface.DrawText(line)
						end
					end
				end
				
				noticeButton.DoClick = function()
					self:loadText(i)
				end;
		end;
	end;
	
	function PANEL:panelExit()
		if IsValid(exitButton) then
			exitButton:SetDisabled(true)
			exitButton:AlphaTo(0, 0.6)
		end
		if LocalPlayer():IsAdmin() and IsValid(adminButton) then
			adminButton:SetDisabled(true)
			adminButton:AlphaTo(0, 0.6)
		end
		if IsValid(title) then
			title:AlphaTo(0, 0.6)
		end
		if (IsValid(model)) then model:Remove() end;
		if IsValid(s2) then
			s2:AlphaTo(0, 0.3, 0, function()
				if IsValid(s1) then
					s1:AlphaTo(0, 0.3, 0, function()
						self:AlphaTo(0, 0.5, 0, function() 
							self:Remove()
						end)
					end)
				else
					self:AlphaTo(0, 0.5, 0, function() 
						self:Remove()
					end)
				end
			end)
		else
			self:AlphaTo(0, 0.5, 0, function() 
				self:Remove()
			end)
		end
	end;
	
	function PANEL:Paint(w, h)
		ix.util.DrawBlur(self, 5)
		surface.SetDrawColor(10, 10, 10, 150)
		surface.DrawRect(0, 0, w, h)
		surface.DrawRect(0, (ScrH() * 0.5) - 256, w, 512)
	end;
	
	return PANEL
end

-- Register all noticeboard panels (1-512)
for i = 1, 512 do
	local panelName = "noticeBoard" .. i
	local panel = createNoticeBoardPanel(i)
	vgui.Register(panelName, panel, "EditablePanel")
end
