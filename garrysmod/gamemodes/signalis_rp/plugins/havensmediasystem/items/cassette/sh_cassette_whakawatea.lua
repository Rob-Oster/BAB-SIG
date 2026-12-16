ITEM.base = "base_cassette"
ITEM.name = "Whakawatea"
ITEM.description = "An infamous and banned live recording of \"Whakawatea.\" The shell is covered in markings that warn of slanderous leaders, evil fiction, institutionalized dishonesty, oppression, and uniting against tyranny. The performance itself is a large chorus of men and women — unmistakably humans from Vineta long ago — singing in perfect support of one another."
ITEM.model = Model("models/eternalis/items/technical/vcr_cassette.mdl")
ITEM.skin = 1
ITEM.width = 1
ITEM.height = 1

if (SERVER) then
	function ITEM:OnInstanced()
		self:SetData("mediaEntries", {
			{
				title = "Whakawatea",
				url = "sound/bsig/cassette/whakawatea.mp3",
				provider = "localfile",
				duration = 123
			}
		})
	end
end
ITEM.iconCam = {
	pos = Vector(-80.24, 11.59, 100.71),
	ang = Angle(51.13, -8.21, 0),
	fov = 7.5
}