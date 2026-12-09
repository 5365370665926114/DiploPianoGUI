-- Orchestrates start-up: capability detection -> license gate -> services -> GUI.
-- Re-executing the script shuts the previous instance down first (never two windows / two players).
local Config = require("config")
local Cleanup = require("Cleanup")
local RuntimeCapabilities = require("RuntimeCapabilities")
local Settings = require("Settings")
local ApiClient = require("ApiClient")
local LicenseManager = require("LicenseManager")
local MusicCatalog = require("MusicCatalog")
local Favorites = require("Favorites")
local History = require("History")
local MusicPlayer = require("MusicPlayer")
local Interface = require("Interface")
local Pages = require("Pages")
local OriginalPiano = require("OriginalPiano")

local Bootstrap = {}

local function globalEnv()
	local ok, g = pcall(function() return getgenv() end)
	if ok and type(g) == "table" then
		return g
	end
	return _G
end

function Bootstrap.Run()
	local G = globalEnv()
	local previous = G.__DiploPianoInstance
	if previous and previous.Shutdown then
		pcall(previous.Shutdown)
	end
	G.__DiploPianoInstance = nil

	local options = type(G.DiploPianoOptions) == "table" and G.DiploPianoOptions or {}
	local caps = RuntimeCapabilities.Detect(options)
	RuntimeCapabilities.RemoveStale(caps, Config.GuiName) -- only our own, exclusively named GUI

	local cleanup = Cleanup.new()
	local settings = Settings.new(caps)
	local iface, err = Interface.new(caps, cleanup, settings)
	if not iface then
		cleanup:Run()
		warn("[DiploPiano] " .. tostring(err))
		return nil
	end

	local api = ApiClient.new(caps)
	local license = LicenseManager.new(api, cleanup)
	local history, favorites, catalog = History.new(api), Favorites.new(api), MusicCatalog.new(api)
	local player = MusicPlayer.new({
		api = api, license = license, history = history, cleanup = cleanup, notify = iface.Notify, settings = settings,
		confirm = function(song, onYes)
			iface:Confirm("Tocar esta música?", tostring(song.title), "Tocar", onYes)
		end,
	})

	-- Piano engine: either provided by the original script via getgenv().DiploPianoEngine,
	-- or bundled through executor/src/engine/OriginalPiano.lua. See executor/README.md.
	local engine = G.DiploPianoEngine
	if engine == nil then
		local ok, e = pcall(OriginalPiano.Create)
		if ok then engine = e end
	end
	if engine ~= nil then
		local ok, msg = player:AttachEngine(engine)
		if not ok then
			warn("[DiploPiano] " .. tostring(msg))
		end
	end

	local S = {
		U = iface.U, Notify = iface.Notify, Settings = settings, License = license, Api = api, Catalog = catalog,
		Favorites = favorites, History = history, Player = player, Caps = caps, Interface = iface, Cleanup = cleanup,
	}

	local closed = false
	local handle = {}
	local function shutdown()
		if closed then return end
		closed = true
		if G.__DiploPianoInstance == handle then
			G.__DiploPianoInstance = nil
		end
		cleanup:Run() -- destroys the ScreenGui, disconnects every listener, stops loops, stops the engine
	end
	handle.Shutdown = shutdown
	S.Shutdown = shutdown
	iface.OnClose = shutdown
	G.__DiploPianoInstance = handle

	local showGate
	local autoStarted = false
	local function enter()
		iface:BuildMain(S, function(nav)
			Pages.Register(nav, S)
		end)
		S.Nav:Go("home")
		if not autoStarted then
			autoStarted = true
			license:StartAutoRefresh()
		end
		task.spawn(function()
			history:Refresh()
			favorites:Refresh()
		end)
	end

	function showGate(message)
		local blocked
		if not caps.Http then
			blocked = ApiClient.Describe({ code = "NO_HTTP" })
		elseif not api:IsConfigured() then
			blocked = ApiClient.Describe({ code = "NOT_CONFIGURED" })
		end
		iface:ShowGate({
			portalUrl = api:IsConfigured() and api:PortalUrl() or "",
			blocked = blocked,
			message = message,
			onSubmit = function(key)
				local ok, text = license:Validate(key)
				if ok then
					iface:HideGate()
					enter()
					return true
				end
				return false, text
			end,
		})
	end

	S.SignOut = function()
		player:Stop()
		license:SignOut()
		iface:HideMain()
		favorites.Loaded, history.Loaded = false, false
		showGate("Informe uma chave para continuar.")
	end
	license.Invalidated:Connect(function(msg)
		player:Stop()
		iface:HideMain()
		showGate(msg)
	end)

	local autoOk, autoMessage = license:TryAutoLogin()
	if autoOk then
		enter()
	else
		showGate(autoMessage)
	end
	return handle
end

return Bootstrap
