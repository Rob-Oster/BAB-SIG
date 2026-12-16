local PLUGIN = PLUGIN

PLUGIN.name = "Chathead"
PLUGIN.author = "Project Revival"

ix.lang.AddTable("english", {
	optChatHeadsEnabled = "Enable chat heads",
})

if CLIENT then
	ix.option.Add("chatHeadsEnabled", ix.type.bool, true, {
		category = "Visual Effects"
	})

	surface.CreateFont("prChatFont", {
		font = altFont and "Roboto" or "Khand Regular",
		size = altFont and (math.max(ScreenScale(7), 17) * ix.option.Get("chatFontScale", 1)) or math.max(ScreenScale(11), 32) * ix.option.Get("chatFontScale", 1),
		extended = true,
		weight = altFont and 600 or 100,
		antialias = true
	})

	local function GetChatHeadDrawPos(ply)
		if not IsValid(ply) then return end

		-- SitAnywhere puts players in a vehicle, so use the seat position there.
		-- if ply:InVehicle() then
		-- 	local veh = ply:GetVehicle()

		-- 	if IsValid(veh) then
		-- 		-- For SitAnywhere seats, this gives a much more reliable position.
		-- 		if veh.playerdynseat then
		-- 			return veh:LocalToWorld(Vector(0, 0, 54))
		-- 		end

		-- 		return veh:LocalToWorld(Vector(0, 0, 64))
		-- 	end
		-- end

		local bone = ply:LookupBone("ValveBiped.Bip01_Head1")
		if bone then
			local pos = ply:GetBonePosition(bone)

			if pos and pos ~= vector_origin then
				pos.z = pos.z + 10
				return pos
			end
		end

		-- Fallback
		local pos = ply:EyePos()
		pos.z = pos.z + 8

		return pos
	end

	local function GetChatHeadDistancePos(ply)
		if not IsValid(ply) then return end

		if ply:InVehicle() then
			local veh = ply:GetVehicle()
			if IsValid(veh) then
				return veh:GetPos()
			end
		end

		return ply:GetPos()
	end

	local function resolveSpeakerName(client, info)
		local anonymous = istable(info) and info.bAnonymous == true
		return anonymous and L("someone") or
			hook.Run("GetCharacterName", client, "ic") or
			(IsValid(client) and client:Name() or "Console")
	end

	local function parseLanguageChatType(chatType)
		chatType = tostring(chatType or "")
		local mode, uid = nil, nil

		if (string.sub(chatType, 1, 8) == "whisper_") then
			mode = "whisper"
			uid = string.sub(chatType, 9)
		elseif (string.sub(chatType, 1, 5) == "yell_") then
			mode = "yell"
			uid = string.sub(chatType, 6)
		elseif (string.sub(chatType, 1, 7) == "scream_") then
			mode = "scream"
			uid = string.sub(chatType, 8)
		else
			mode = "say"
			uid = chatType
		end

		if (string.sub(uid, -8) == "_unknown") then
			uid = string.sub(uid, 1, #uid - 8)
		end
		if (string.sub(uid, 1, 9) != "language_") then
			return nil, nil
		end

		return mode, uid
	end

	local function getChatHeadText(client, info, typeClass)
		local chatType = tostring((istable(info) and info.chatType) or "")
		local text = tostring((istable(info) and info.text) or "")

		if (chatType == "radio" or chatType == "radio_yell" or chatType == "radio_whisper" or chatType == "radio_scream"
		or chatType == "radio_eavesdrop" or chatType == "radio_eavesdrop_yell" or chatType == "radio_eavesdrop_whisper" or chatType == "radio_eavesdrop_scream") then
			if (ix.radioextended and ix.radioextended.FormatRadioLineForListener) then
				return ix.radioextended.FormatRadioLineForListener(chatType, client, text, info.data or {}, info.bAnonymous)
			end
			return text
		end

		if (ix.languages and ix.languages.GetAll and ix.languages.FormatHeardLineForListener) then
			local mode, langUID = parseLanguageChatType(chatType)
			if (mode and langUID) then
				local language = (ix.languages:GetAll() or {})[langUID]
				if (language) then
					local name = resolveSpeakerName(client, info)
					return ix.languages.FormatHeardLineForListener(language, mode, client, text, name, LocalPlayer(), info.data)
				end
			end
		end

		if (chatType == "ic" or chatType == "y" or chatType == "w" or chatType == "scream") then
			return text
		end

		return nil
	end

	function PLUGIN:MessageReceived(client, info)
		if not IsValid(client) then return end

		local typeClass = ix.chat.classes[info.chatType]
		if (type(typeClass) != "table") then
			return
		end

		if not ix.option.Get("chatHeadsEnabled", true) or client:GetNoDraw() then
			return
		end

		local displayText = getChatHeadText(client, info, typeClass)
		if (!isstring(displayText) or displayText == "") then
			return
		end
		local font = (type(typeClass) == "table" and typeClass.font) or "prChatFont"
		local lines = ix.util.WrapText(displayText, 500, font)

		client.TotalMsgLines = table.Copy(lines)
		client.LastMessageTime = CurTime()
		client.CurrentMsgFont = font
		client.CurrentMsgColor = type(typeClass) == "table"
			and ((typeClass.GetColor and typeClass:GetColor(client, displayText)) or typeClass.color)
			or ix.config.Get("chatColor")

		client.CurrentMsgDistance = type(typeClass.CanHear) ~= "function"
			and typeClass.CanHear
			or ix.config.Get("chatRange")

		client.CurrentMsgLines = {}

		local msgTime = client.LastMessageTime
		local timerID = "MessageDisplayCycles_" .. client:EntIndex()

		timer.Remove(timerID)

		if #lines > 3 then
			timer.Create(timerID, 10, math.ceil(#lines / 3), function()
				if not IsValid(client) or client.LastMessageTime ~= msgTime then
					timer.Remove(timerID)
					return
				end

				client.CurrentMsgLines = {}

				client.CurrentMsgLines[1] = table.remove(client.TotalMsgLines, 1)
				client.CurrentMsgLines[2] = table.remove(client.TotalMsgLines, 1)
				client.CurrentMsgLines[3] = table.remove(client.TotalMsgLines, 1)

				if timer.RepsLeft(timerID) == 0 then
					local remainingText = table.concat(client.CurrentMsgLines, "")
					local hideDelay = math.floor(math.Clamp(#remainingText * 0.1, 3, 10))

					timer.Simple(hideDelay, function()
						if IsValid(client) and client.LastMessageTime == msgTime then
							client.CurrentMsgLines = nil
						end
					end)
				end
			end)

			-- show first batch instantly instead of waiting 10 seconds
			client.CurrentMsgLines[1] = table.remove(client.TotalMsgLines, 1)
			client.CurrentMsgLines[2] = table.remove(client.TotalMsgLines, 1)
			client.CurrentMsgLines[3] = table.remove(client.TotalMsgLines, 1)
		else
			client.CurrentMsgLines[1] = table.remove(client.TotalMsgLines, 1)
			client.CurrentMsgLines[2] = table.remove(client.TotalMsgLines, 1)
			client.CurrentMsgLines[3] = table.remove(client.TotalMsgLines, 1)

			local hideDelay = math.floor(math.Clamp(#table.concat(lines, "") * 0.1, 3, 10))
			timer.Simple(hideDelay, function()
				if IsValid(client) and client.LastMessageTime == msgTime then
					client.CurrentMsgLines = nil
				end
			end)
		end
	end

	-- PostDrawHUD is after every RenderScreenspaceEffects pass (pixelation included).
	local function DrawChatHeadMessages()
		local localPlayer = LocalPlayer()
		if not IsValid(localPlayer) then return end

		if (localPlayer:Team() == FACTION_STAFF and ix.option.Get("drawCinematicOverlays", true))
		or not ix.option.Get("chatHeadsEnabled", true) then
			return
		end

		for _, ply in ipairs(player.GetAll()) do
			if ply == localPlayer then continue end
			if not ply.CurrentMsgLines then continue end

			local distPos = GetChatHeadDistancePos(ply)
			if not distPos then continue end

			local distance = localPlayer:GetPos():Distance(distPos)
			local maxDist = ply.CurrentMsgDistance or ix.config.Get("chatRange")

			if distance > maxDist then continue end

			local drawPos = GetChatHeadDrawPos(ply)
			if not drawPos then continue end

			local screenPosition = drawPos:ToScreen()
			if not screenPosition.visible then continue end

			local x, y = screenPosition.x, screenPosition.y

			local alpha = 255 * (1 - (distance / maxDist))
			local msgColor = Color(
				ply.CurrentMsgColor.r,
				ply.CurrentMsgColor.g,
				ply.CurrentMsgColor.b,
				alpha
			)

			local outlineColor = Color(0, 0, 0, alpha)

			for k, text in ipairs(ply.CurrentMsgLines) do
				if text then
					draw.SimpleTextOutlined(
						text,
						ply.CurrentMsgFont or "prChatFont",
						x,
						y - (#ply.CurrentMsgLines * 22) + (k * 28),
						msgColor,
						TEXT_ALIGN_CENTER,
						TEXT_ALIGN_CENTER,
						1,
						outlineColor
					)
				end
			end
		end
	end

	hook.Add("PostDrawHUD", "ixChatHeads", DrawChatHeadMessages)

	function PLUGIN:HUDPaint()
		local localPlayer = LocalPlayer()
		if not IsValid(localPlayer) then return end

		if localPlayer:GetNetVar("ShowBlackScreen", false) then
			surface.SetDrawColor(0, 0, 0, 255)
			surface.DrawRect(0, 0, ScrW(), ScrH())
		end

		local topText = localPlayer:GetNetVar("TopText", false)
		if topText then
			draw.SimpleText(topText, "ixSubTitleFont", ScrW() / 2, ScrH() / 4, Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		if localPlayer:GetNetVar("ScreenText", nil) then
			draw.SimpleText(localPlayer:GetNetVar("ScreenText"), "ixTitleFont", ScrW() / 2, ScrH() / 2, Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		if localPlayer:GetNetVar("CenterSubtitle", nil) then
			draw.SimpleText(localPlayer:GetNetVar("CenterSubtitle"), "ixSubTitleFont", ScrW() / 2, ScrH() / 2 + 35, Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end

		if localPlayer:GetNetVar("DrawLoading", false) then
			draw.SimpleText("Loading...", "ixSubTitleFont", ScrW() / 2, ScrH() - 200, Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
end