ITEM.base = "base_cassette"
ITEM.name = "Onward to the Fight"
ITEM.description = "Officially stamped with AEON's approval. 'Onward to the Fight' by Hannes Wader — a solemn but inspiring live recording about two heroes of a then-fledgling revolution, murdered for their audacity on Buyan. It does not sugar-coat the brutality of conflict; bravery and loss sit side by side."
ITEM.model = Model("models/eternalis/items/technical/vcr_cassette.mdl")
ITEM.skin = 0
ITEM.width = 1
ITEM.height = 1

if (SERVER) then
	function ITEM:OnInstanced()
		self:SetData("mediaEntries", {
			{
				title = "Onward to the Fight",
				url = "sound/bsig/cassette/onward_to_the_fight.mp3",
				provider = "localfile",
				duration = 230
			}
		})
	end
end
ITEM.iconCam = {
	pos = Vector(-80.24, 11.59, 100.71),
	ang = Angle(51.13, -8.21, 0),
	fov = 7.5
}