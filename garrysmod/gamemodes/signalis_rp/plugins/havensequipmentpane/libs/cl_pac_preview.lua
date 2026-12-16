if (SERVER) then
	return
end

HavenEquipPane = HavenEquipPane or {}

-- DrawEntity2D puts the camera at (center - camAng:Forward() * dist), looking along camAng.
-- The model must face the camera, so body yaw is 180° off from the camera yaw (not the same angle).
local CAM_ANGLE = Angle(0, 45, 0)
local BODY_ANGLE = Angle(0, CAM_ANGLE.y + 180, 0)
local ixModelPanelDraw = ixModelPanelDraw or nil

local function getIxModelPanelDraw()
	if (ixModelPanelDraw) then
		return ixModelPanelDraw
	end

	local class = vgui.GetControlTable("ixModelPanel")

	if (class and class.DrawModel) then
		ixModelPanelDraw = class.DrawModel
	end

	return ixModelPanelDraw
end

function HavenEquipPane.IsEquipmentModelPanel(panel)
	if (!IsValid(ix.gui.charPanel) or !IsValid(ix.gui.charPanel.model)) then
		return false
	end

	return panel == ix.gui.charPanel.model
end

local function snapshotPlayerOrientation(client)
	return {
		angles = client:GetAngles(),
		render = client.GetRenderAngles and client:GetRenderAngles() or nil,
		eye = client:EyeAngles()
	}
end

local function restorePlayerOrientation(client, snapshot)
	if (!snapshot) then
		return
	end

	client:SetAngles(snapshot.angles)

	if (snapshot.render and client.SetRenderAngles) then
		client:SetRenderAngles(snapshot.render)
	end

	client:SetEyeAngles(snapshot.eye)
end

--- Fixed preview facing (ixModelPanel style), head follows mouse via proxy pose params.
local function applyPreviewOrientation(client, panel)
	client:SetAngles(BODY_ANGLE)

	if (client.SetRenderAngles) then
		client:SetRenderAngles(BODY_ANGLE)
	end

	if (!IsValid(panel) or !IsValid(panel.Entity)) then
		client:SetEyeAngles(BODY_ANGLE)
		return
	end

	panel:LayoutEntity()

	local proxy = panel.Entity
	local headPitch = proxy:GetPoseParameter("head_pitch")
	local headYaw = proxy:GetPoseParameter("head_yaw")

	client:SetPoseParameter("head_pitch", headPitch)
	client:SetPoseParameter("head_yaw", headYaw)

	local eyeAngles = Angle(BODY_ANGLE.p, BODY_ANGLE.y, 0)

	eyeAngles.p = eyeAngles.p + headPitch
	eyeAngles.y = eyeAngles.y + headYaw

	client:SetEyeAngles(eyeAngles)
end

--- Draw the live player + PAC3 outfit into the equipment ixModelPanel viewport.
--- Same PAC source as the CHARACTER tab; body angle is locked for the panel only.
function HavenEquipPane.DrawPlayerInModelPanel(panel)
	if (!IsValid(panel)) then
		return false
	end

	local client = LocalPlayer()

	if (!IsValid(client) or !client:GetCharacter()) then
		return false
	end

	if (!pac or !pac.DrawEntity2D) then
		return false
	end

	local x, y = panel:LocalToScreen(0, 0)
	local w, h = panel:GetWide(), panel:GetTall()
	local fov = 50

	if (panel.GetFOV) then
		fov = panel:GetFOV() or fov
	end

	local orientation = snapshotPlayerOrientation(client)

	applyPreviewOrientation(client, panel)
	pac.DrawEntity2D(client, x, y, w, h, nil, CAM_ANGLE, fov)
	restorePlayerOrientation(client, orientation)

	return true
end

function HavenEquipPane.InstallEquipmentModelDraw(panel)
	if (!IsValid(panel)) then
		return
	end

	panel.enableHook = false
	panel.bHavenEquipPacPreview = true

	function panel:DrawModel()
		if (self.bHavenEquipPacPreview and HavenEquipPane.DrawPlayerInModelPanel(self)) then
			return
		end

		local draw = getIxModelPanelDraw()

		if (draw) then
			draw(self)
		end
	end
end
