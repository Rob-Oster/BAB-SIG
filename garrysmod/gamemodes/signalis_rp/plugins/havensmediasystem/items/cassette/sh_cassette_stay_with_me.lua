ITEM.base = "base_cassette"
ITEM.name = "Stay With Me"
ITEM.description = "A worn cassette with no artist credited. The song itself is about love, catchy enough to stick, but it is not in Eusan Standard, nor anything that even sounds like it."
ITEM.model = Model("models/eternalis/items/technical/vcr_cassette.mdl")
ITEM.skin = 1
ITEM.width = 1
ITEM.height = 1

if (SERVER) then
	function ITEM:OnInstanced()
		self:SetData("mediaEntries", {
			{
				title = "Stay With Me",
				url = "sound/bsig/cassette/stay_with_me.mp3",
				provider = "localfile",
				duration = 312
			}
		})
	end
end
ITEM.iconCam = {
	pos = Vector(-80.24, 11.59, 100.71),
	ang = Angle(51.13, -8.21, 0),
	fov = 7.5
}