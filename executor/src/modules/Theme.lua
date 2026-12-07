-- Design tokens for DiploPianoGUI (identity: graphite + red, restrained accent usage).
local function hex(h)
	return Color3.fromHex(h)
end

local Theme = {
	Colors = {
		Bg = hex("#090A0D"),
		Bg2 = hex("#101218"),
		Surface = hex("#171A22"),
		Elevated = hex("#1D212B"),
		Border = hex("#292E39"),
		Accent = hex("#E53950"),
		AccentHover = hex("#FF5368"),
		AccentPress = hex("#C42D42"),
		Text = hex("#F5F6F8"),
		TextDim = hex("#A2A8B4"),
		TextMuted = hex("#686F7C"),
		Success = hex("#3FB97C"),
		Danger = hex("#E5484D"),
		Warning = hex("#E5A23A"),
	},
	Fonts = {
		Regular = Enum.Font.Gotham,
		Medium = Enum.Font.GothamMedium,
		Bold = Enum.Font.GothamBold,
	},
	Radius = { Sm = 6, Md = 10, Lg = 14 },
	Text = { Small = 11, Body = 13, H2 = 16, Title = 24 },
	Anim = { Fast = 0.12, Normal = 0.2 },
}

return Theme
