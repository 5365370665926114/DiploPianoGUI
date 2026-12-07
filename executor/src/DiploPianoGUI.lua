-- DiploPianoGUI entry point (executor script). Built into executor/dist/DiploPianoGUI.lua.
local Bootstrap = require("Bootstrap")
local ok, err = pcall(Bootstrap.Run)
if not ok then
	warn("[DiploPiano] falha na inicialização: " .. tostring(err))
end
