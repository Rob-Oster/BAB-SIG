ITEM.base = "base_cassette"
ITEM.name = "Vperyod Kamaz"
ITEM.description = "Officially stamped with AEON's approval. A classic veteran's song honoring the simple truck driver who has historically enabled the Eusan Nation to function during ground campaigns — always the worker, always the common person, propelling the Nation forward. No artist is named; this version sounds like a soldier singing it."
ITEM.model = Model("models/eternalis/items/technical/vcr_cassette.mdl")
ITEM.skin = 0
ITEM.width = 1
ITEM.height = 1

if (SERVER) then
	function ITEM:OnInstanced()
		self:SetData("mediaEntries", {
			{
				title = "Vperyod Kamaz",
				url = "sound/bsig/cassette/vperyod_kamaz.mp3",
				provider = "localfile",
				duration = 217
			}
		})
	end
end
ITEM.iconCam = {
	pos = Vector(-80.24, 11.59, 100.71),
	ang = Angle(51.13, -8.21, 0),
	fov = 7.5
}