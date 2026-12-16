ITEM.name = "Cassette"
ITEM.description = "A magnetic cassette that stores music sources (YouTube links, direct media URLs, or local sound paths)."
ITEM.category = "Media"
ITEM.width = 1
ITEM.height = 1
ITEM.model = "models/props_lab/box01a.mdl"
ITEM.isCassette = true

function ITEM:GetMediaEntries()
	local entries = self:GetData("mediaEntries", {})
	if not istable(entries) then
		return {}
	end
	return entries
end

function ITEM:SetMediaEntries(entries)
	self:SetData("mediaEntries", istable(entries) and entries or {})
end

function ITEM:GetDescription()
	local entries = self:GetMediaEntries()
	local count = #entries
	local base = self.description or "A cassette."

	if count <= 0 then
		return base .. "\nEmpty."
	end

	local first = entries[1]
	return string.format("%s\n%d track(s). First: %s", base, count, tostring(first and first.title or "Untitled"))
end

ITEM.functions.EditMedia = {
	name = "Edit Tracks",
	tip = "Add YouTube links, URLs, or sound paths",
	icon = "icon16/pencil.png",
	OnRun = function(item)
		local client = item.player
		if not IsValid(client) then return false end

		if SERVER then
			net.Start("ixHavenMediaCassetteEditor")
			net.WriteUInt(item:GetID(), 32)
			net.WriteTable(item:GetMediaEntries())
			net.Send(client)
		end

		return false
	end
}

ITEM.functions.PreviewTracks = {
	name = "List Tracks",
	tip = "Show stored tracks",
	icon = "icon16/page_white_text.png",
	OnRun = function(item)
		local client = item.player
		if not IsValid(client) then return false end

		if SERVER then
			local entries = item:GetMediaEntries()
			if #entries <= 0 then
				ix.havenMedia.Toast(client, "Cassette is blank.")
			else
				for i, entry in ipairs(entries) do
					ix.havenMedia.Toast(client, string.format("%d. [%s] %s", i, entry.provider or "?", entry.title or "Untitled"))
				end
			end
		end

		return false
	end
}
