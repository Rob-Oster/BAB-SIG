
if (!SERVER) then return end

util.AddNetworkString("ixSanityMenuOpen")
util.AddNetworkString("ixSanityMenuSave")

net.Receive("ixSanityMenuSave", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local target = net.ReadEntity()
	if (!IsValid(target) or !target:IsPlayer()) then
		return
	end

	local char = target:GetCharacter()
	if (!char) then
		client:Notify("Target has no character loaded.")
		return
	end

	local raw = net.ReadString()
	if (!isstring(raw) or #raw > 4096) then
		client:Notify("Invalid sanity data.")
		return
	end

	local set = ix.sanity.ParseEnabled(raw)
	char:SetHavenSanityEffects(ix.sanity.SerializeEnabled(set))
	local icName = char.GetName and char:GetName() or target:GetName()
	client:Notify(L("sanityMenuSaveDone", client, icName))
end)
