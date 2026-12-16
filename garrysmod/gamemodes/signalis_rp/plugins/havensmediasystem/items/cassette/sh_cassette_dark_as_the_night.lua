ITEM.base = "base_cassette"
ITEM.name = "Dark as the Night"
ITEM.description = "No artist credited. A soldier of the Nation sings of a terrifying, lonely front and of how only the thought of his wife and infant daughter at home gives him a thread of hope from which to hang. It is neither nation nor faith that keeps him standing in the freezing dark."
ITEM.model = Model("models/eternalis/items/technical/vcr_cassette.mdl")
ITEM.skin = 1
ITEM.width = 1
ITEM.height = 1

if (SERVER) then
	function ITEM:OnInstanced()
		self:SetData("mediaEntries", {
			{
				title = "Dark as the Night",
				url = "sound/bsig/cassette/dark_as_the_night.mp3",
				provider = "localfile",
				duration = 168
			}
		})
	end
end
ITEM.iconCam = {
	pos = Vector(-80.24, 11.59, 100.71),
	ang = Angle(51.13, -8.21, 0),
	fov = 7.5
}