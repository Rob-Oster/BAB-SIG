TOOL.Tab = "Main"
TOOL.Category = "Haven's Farming"
TOOL.Name = "#tool.growingzone.name"
TOOL.Command = "gmod_tool growingzone"
TOOL.ConfigName = "growingzone"
TOOL.AddToMenu = false

TOOL.ClientConVar = {}
TOOL.RequiresTraceHit = false

function TOOL:Init()
end

function TOOL:LeftClick(trace)
	if not trace or not trace.Hit then
		return false
	end

	if SERVER then
		local owner = self:GetOwner()

		if not IsValid(owner) or not owner:IsAdmin() then
			if IsValid(owner) then
				owner:Notify("Admin only.")
			end

			return false
		end

		ix.farm.AddToolDraftPoint(owner, trace.HitPos)
		owner:Notify(string.format("Point %d placed.", #ix.farm.GetToolDraft(owner)))
	end

	if CLIENT then
		local draft = LocalPlayer().ixFarmToolDraftClient or {}

		draft[#draft + 1] = Vector(trace.HitPos)
		LocalPlayer().ixFarmToolDraftClient = draft
		ix.farm.toolDraft = draft
	end

	return true
end

function TOOL:RightClick(trace)
	if SERVER then
		local owner = self:GetOwner()

		if not IsValid(owner) or not owner:IsAdmin() then
			if IsValid(owner) then
				owner:Notify("Admin only.")
			end

			return false
		end

		local zone, err = ix.farm.ConfirmToolDraft(owner)

		if not zone then
			owner:Notify(err or "Could not create growing zone.")

			return false
		end

		if not zone._building then
			owner:Notify("Growing zone created: " .. zone.id)
		end
	end

	return true
end

function TOOL:Reload(trace)
	if CLIENT then
		local draft = LocalPlayer().ixFarmToolDraftClient or {}

		if #draft > 0 then
			draft[#draft] = nil
			LocalPlayer().ixFarmToolDraftClient = draft
			ix.farm.toolDraft = draft
		end
	end

	if SERVER then
		local owner = self:GetOwner()

		if IsValid(owner) and owner:IsAdmin() then
			if ix.farm.UndoToolDraftPoint(owner) then
				owner:Notify(string.format("Removed point. %d remaining.", #ix.farm.GetToolDraft(owner)))
			else
				owner:Notify("No points to undo.")
			end
		end
	end

	self:ClearObjects()

	return true
end

if SERVER then
	return
end

TOOL.Information = {
	{name = "left"},
	{name = "right"},
	{name = "reload"},
}

language.Add("tool.growingzone.name", "Growing Zone")
language.Add("tool.growingzone.desc", "Place polygon points on terrain to define a growing zone.")
language.Add("tool.growingzone.left", "Add a polygon point on the terrain.")
language.Add("tool.growingzone.right", "Confirm the zone (requires at least 3 points).")
language.Add("tool.growingzone.reload", "Undo the last point.")
