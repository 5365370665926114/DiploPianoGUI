-- DiploPianoGUI configuration (compile-time constants).
-- ApiBase is substituted by `node executor/build.mjs` (env DIPLO_API_BASE) or, when the file is
-- downloaded from the portal, by the portal itself. If it is still the placeholder, the client refuses
-- to contact any server and tells the user.
local Config = {}

Config.Version = "1.0.0"
Config.ApiBase = "__DIPLO_API_BASE__"

-- Exclusive name: only instances with this name are ever removed on re-execution.
Config.GuiName = "DiploPianoGUI_7c1e"
Config.ToggleKey = "RightShift"
Config.SettingsFile = "DiploPianoGUI_settings.json"

-- Window design size (scaled down on small screens).
Config.WindowSize = { 920, 600 }
Config.MinScale = 0.55

return Config
