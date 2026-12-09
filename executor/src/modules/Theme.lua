-- Design tokens for DiploPianoGUI (graphite surfaces, precise red accents).
local function hex(h)
  return Color3.fromHex(h)
end

local Theme = {
  Colors = {
    Bg = hex("#08090D"),
    Bg2 = hex("#0E1118"),
    Surface = hex("#151923"),
    Elevated = hex("#1D2330"),
    Border = hex("#2A3241"),
    Accent = hex("#E53950"),
    AccentHover = hex("#FF6478"),
    AccentPress = hex("#C42D42"),
    Text = hex("#F7F7FA"),
    TextDim = hex("#A5ADBA"),
    TextMuted = hex("#707989"),
    Success = hex("#43C58A"),
    Danger = hex("#EF5361"),
    Warning = hex("#E7AE54"),
  },
  Fonts = {
    Regular = Enum.Font.Gotham,
    Medium = Enum.Font.GothamMedium,
    Bold = Enum.Font.GothamBold,
  },
  Radius = { Sm = 7, Md = 11, Lg = 16 },
  Text = { Small = 11, Body = 13, H2 = 17, Title = 25 },
  Anim = { Fast = 0.12, Normal = 0.2 },
}

return Theme
