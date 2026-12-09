--[[
  DiploPianoGUI v1.0.0  -  standalone executor script (single file, no Roblox Studio required)
  Run it directly in your Roblox executor. It builds its whole interface at runtime.
  It does NOT load remote code. Network use: only the DiploPiano portal API (license + music services).
  Third-party UI libraries: none embedded (see executor/third_party/NOTICE.md).
]]
local __mods, __cache = {}, {}
local function __require(name)
	local cached = __cache[name]
	if cached ~= nil then return cached end
	local factory = __mods[name]
	if not factory then error("DiploPianoGUI: missing module " .. tostring(name)) end
	local value = factory(__require)
	if value == nil then value = true end
	__cache[name] = value
	return value
end

__mods["config"] = function(require)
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
Config.WindowSize = { 980, 640 }
Config.MinScale = 0.52

return Config

end
__mods["Signal"] = function(require)
-- Minimal event emitter used for internal state changes (no Roblox dependency).
local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ _h = {} }, Signal)
end

function Signal:Connect(fn)
	local h = { fn = fn, on = true }
	table.insert(self._h, h)
	return {
		Disconnect = function()
			h.on = false
		end,
	}
end

function Signal:Fire(...)
	local list = self._h
	for i = #list, 1, -1 do
		if not list[i].on then
			table.remove(list, i)
		end
	end
	local snapshot = {}
	for i, h in ipairs(list) do
		snapshot[i] = h
	end
	for _, h in ipairs(snapshot) do
		if h.on then
			local ok, err = pcall(h.fn, ...)
			if not ok then
				warn("[DiploPiano] handler error: " .. tostring(err))
			end
		end
	end
end

function Signal:Destroy()
	self._h = {}
end

return Signal

end

__mods["Cleanup"] = function(require)
-- Tracks every connection / instance / callback created by DiploPianoGUI so that
-- closing (or re-executing) leaves nothing behind. `Running` is checked by all background loops.
local Cleanup = {}
Cleanup.__index = Cleanup

function Cleanup.new()
	return setmetatable({ items = {}, Running = true }, Cleanup)
end

function Cleanup:Add(obj)
	if obj ~= nil then
		table.insert(self.items, obj)
	end
	return obj
end

-- Connect to a GLOBAL signal (UserInputService, Camera, ...). Instance-level events are released
-- automatically when the instance is destroyed, so they do not need to be tracked.
function Cleanup:Connect(signal, fn)
	local c = signal:Connect(fn)
	self:Add(c)
	return c
end

function Cleanup:Run()
	if not self.Running then
		return
	end
	self.Running = false
	for i = #self.items, 1, -1 do
		local o = self.items[i]
		pcall(function()
			local t = typeof(o)
			if t == "RBXScriptConnection" then
				o:Disconnect()
			elseif t == "Instance" then
				o:Destroy()
			elseif t == "function" then
				o()
			elseif t == "table" then
				if o.Destroy then
					o:Destroy()
				elseif o.Disconnect then
					o:Disconnect()
				elseif o.Cleanup then
					o:Cleanup()
				end
			end
		end)
	end
	self.items = {}
end

return Cleanup

end

__mods["Theme"] = function(require)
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

end

__mods["RuntimeCapabilities"] = function(require)
-- Detects, at runtime and with pcall, what the current executor really supports.
-- Nothing is assumed: every capability is probed and has a fallback or an explicit message.
local Players = game:GetService("Players")

local M = {}

local function safe(fn, ...)
	local ok, a = pcall(fn, ...)
	if ok then
		return a
	end
	return nil
end

function M.Detect(opts)
	opts = opts or {}
	local disabled = {}
	for _, n in ipairs(opts.disable or {}) do
		disabled[n] = true
	end
	local caps = { Disabled = disabled }

	caps.Executor = safe(function()
		if identifyexecutor then
			return tostring((identifyexecutor()))
		end
	end) or "desconhecido"

	-- gethui
	if not disabled.gethui and type(gethui) == "function" then
		local root = safe(gethui)
		if typeof(root) == "Instance" then
			caps.GetHui = gethui
		end
	end

	-- CoreGui (probe parenting permission with a harmless Folder)
	if not disabled.CoreGui then
		caps.CoreGui = pcall(function()
			local probe = Instance.new("Folder")
			probe.Name = "DiploProbe"
			probe.Parent = game:GetService("CoreGui")
			probe:Destroy()
		end)
	end

	-- protect_gui (only used when the GUI goes to CoreGui)
	if not disabled.protect_gui and syn and type(syn.protect_gui) == "function" then
		caps.ProtectGui = syn.protect_gui
	end

	-- HTTP
	local candidates = {
		{ "request", function() return type(request) == "function" and request or nil end },
		{ "http_request", function() return type(http_request) == "function" and http_request or nil end },
		{ "syn.request", function() return syn and type(syn.request) == "function" and syn.request or nil end },
		{ "http.request", function() return http and type(http.request) == "function" and http.request or nil end },
		{ "fluxus.request", function() return fluxus and type(fluxus.request) == "function" and fluxus.request or nil end },
	}
	if not disabled.http then
		for _, c in ipairs(candidates) do
			local fn = safe(c[2])
			if fn then
				caps.Http, caps.HttpName = fn, c[1]
				break
			end
		end
	end

	-- Clipboard
	if not disabled.clipboard then
		if type(setclipboard) == "function" then
			caps.Clipboard = setclipboard
		elseif type(toclipboard) == "function" then
			caps.Clipboard = toclipboard
		elseif type(set_clipboard) == "function" then
			caps.Clipboard = set_clipboard
		elseif Clipboard and type(Clipboard.set) == "function" then
			caps.Clipboard = Clipboard.set
		end
	end

	-- File IO (settings only; never used for license keys)
	if not disabled.fileio and type(readfile) == "function" and type(writefile) == "function" and type(isfile) == "function" then
		caps.FileIO = { read = readfile, write = writefile, exists = isfile }
	end

	caps.Player = Players.LocalPlayer
	return caps
end

-- Parent a ScreenGui using the best available root: gethui -> CoreGui -> PlayerGui.
function M.Mount(gui, caps)
	if caps.GetHui and pcall(function() gui.Parent = caps.GetHui() end) and gui.Parent then
		caps.UiRoot = "gethui"
		return true
	end
	if caps.CoreGui then
		if caps.ProtectGui then
			pcall(caps.ProtectGui, gui)
		end
		if pcall(function() gui.Parent = game:GetService("CoreGui") end) and gui.Parent then
			caps.UiRoot = "CoreGui"
			return true
		end
	end
	local player = caps.Player or Players.LocalPlayer
	local pg = player and (player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 10))
	if pg and pcall(function() gui.Parent = pg end) then
		caps.UiRoot = "PlayerGui"
		return true
	end
	return false
end

-- Removes ONLY leftovers that carry this project's exclusive GUI name.
function M.RemoveStale(caps, guiName)
	local roots = {}
	if caps.GetHui then
		table.insert(roots, safe(caps.GetHui))
	end
	table.insert(roots, safe(function() return game:GetService("CoreGui") end))
	local player = caps.Player or Players.LocalPlayer
	table.insert(roots, player and player:FindFirstChildOfClass("PlayerGui"))
	for _, root in ipairs(roots) do
		if typeof(root) == "Instance" then
			pcall(function()
				for _, child in ipairs(root:GetChildren()) do
					if child.Name == guiName then
						child:Destroy()
					end
				end
			end)
		end
	end
end

function M.Summary(caps)
	return {
		{ "Executor", tostring(caps.Executor) },
		{ "Interface em", tostring(caps.UiRoot or "-") },
		{ "HTTP", caps.HttpName or "indisponível" },
		{ "Área de transferência", caps.Clipboard and "disponível" or "indisponível" },
		{ "Arquivos (config.)", caps.FileIO and "disponível" or "indisponível" },
	}
end

return M

end

__mods["Settings"] = function(require)
-- Local UI preferences only. NEVER stores the license key, tokens, plan or quotas
-- (those are always decided by the server).
local HttpService = game:GetService("HttpService")
local Config = require("config")
local Signal = require("Signal")

local Settings = {}
Settings.__index = Settings

local DEFAULTS = {
	notifications = true,
	confirmBeforePlay = false,
	uiScale = 1,
	viewMode = "grid",
}

function Settings.new(caps)
	local self = setmetatable({ caps = caps, values = {}, Changed = Signal.new() }, Settings)
	for k, v in pairs(DEFAULTS) do
		self.values[k] = v
	end
	self:_load()
	return self
end

function Settings:_load()
	local io = self.caps.FileIO
	if not io then
		return
	end
	local ok, text = pcall(function()
		if io.exists(Config.SettingsFile) then
			return io.read(Config.SettingsFile)
		end
	end)
	if not ok or type(text) ~= "string" then
		return
	end
	local okj, data = pcall(HttpService.JSONDecode, HttpService, text)
	if not okj or type(data) ~= "table" then
		return
	end
	-- accept only known keys with the right type
	for k, def in pairs(DEFAULTS) do
		if type(data[k]) == type(def) then
			self.values[k] = data[k]
		end
	end
	self.values.uiScale = math.clamp(self.values.uiScale, 0.7, 1.2)
	if self.values.viewMode ~= "grid" and self.values.viewMode ~= "list" then
		self.values.viewMode = "grid"
	end
end

function Settings:Get(key)
	return self.values[key]
end

function Settings:Set(key, value)
	if DEFAULTS[key] == nil or type(value) ~= type(DEFAULTS[key]) then
		return
	end
	self.values[key] = value
	local io = self.caps.FileIO
	if io then
		pcall(function()
			io.write(Config.SettingsFile, HttpService:JSONEncode(self.values))
		end)
	end
	self.Changed:Fire(key, value)
end

return Settings

end

__mods["ApiClient"] = function(require)
-- Single HTTP adapter + typed calls to the DiploPiano backend.
-- All secrets stay on the server; the client only holds a short-lived access token in memory.
local HttpService = game:GetService("HttpService")
local Config = require("config")
local Signal = require("Signal")

local ApiClient = {}
ApiClient.__index = ApiClient

local MESSAGES = {
	INVALID_KEY = "Chave inválida. Confira se copiou a chave completa.",
	LICENSE_REVOKED = "Licença revogada ou substituída por uma chave mais nova.",
	LICENSE_EXPIRED = "Licença expirada. Gere uma nova chave no portal.",
	USER_MISMATCH = "Esta chave pertence a outra conta Roblox.",
	RATE_LIMITED = "Muitas tentativas. Aguarde um instante e tente de novo.",
	PLAN_REQUIRED = "Este recurso é exclusivo do plano PREMIUM.",
	DAILY_LIMIT_REACHED = "Limite diário de músicas atingido. Reinicia à meia-noite (Brasília).",
	SERVICE_UNAVAILABLE = "Serviço temporariamente indisponível. Tente novamente.",
	SERVICE_NOT_CONFIGURED = "O servidor ainda não foi configurado pelo administrador.",
	TOKEN_EXPIRED = "Sessão expirada. Valide a licença novamente.",
	SESSION_REVOKED = "Sessão encerrada (licença usada em outro lugar ou revogada).",
	TICKET_EXPIRED = "A autorização da música expirou. Tente novamente.",
	SONG_NOT_FOUND = "Música não encontrada.",
	FAVORITES_LIMIT = "Limite de favoritos atingido.",
	TRANSPORT = "Sem conexão com o servidor DiploPiano.",
	BAD_RESPONSE = "Resposta inesperada do servidor.",
	NO_HTTP = "Seu executor não oferece função HTTP (request). O DiploPianoGUI precisa dela para validar a licença.",
	NOT_CONFIGURED = "Este arquivo não foi configurado com o endereço do portal. Baixe-o novamente no portal.",
}

local TOKEN_CODES = { TOKEN_EXPIRED = true, TOKEN_INVALID = true, SESSION_REVOKED = true, TOKEN_MISSING = true }

function ApiClient.Describe(err)
	if type(err) ~= "table" then
		return tostring(err)
	end
	return MESSAGES[err.code] or err.message or "Erro desconhecido."
end

function ApiClient.new(caps)
	return setmetatable({ caps = caps, base = Config.ApiBase, token = nil, Refresher = nil, Online = nil, StatusChanged = Signal.new() }, ApiClient)
end

function ApiClient:IsConfigured()
	local placeholder = "__DIPLO_" .. "API_BASE__"
	if string.find(self.base, placeholder, 1, true) then
		return false
	end
	return string.match(self.base, "^https://") ~= nil
		or string.match(self.base, "^http://localhost") ~= nil
		or string.match(self.base, "^http://127%.0%.0%.1") ~= nil
end

function ApiClient:PortalUrl()
	return self.base
end

function ApiClient:SetToken(token)
	self.token = token
end

function ApiClient.NewIdempotencyKey()
	return (string.gsub(HttpService:GenerateGUID(false), "[^%w]", "")) .. "dpg"
end

local function buildQuery(q)
	if not q then
		return ""
	end
	local keys = {}
	for k in pairs(q) do
		table.insert(keys, k)
	end
	table.sort(keys)
	local parts = {}
	for _, k in ipairs(keys) do
		local v = q[k]
		if v ~= nil and v ~= "" then
			table.insert(parts, HttpService:UrlEncode(k) .. "=" .. HttpService:UrlEncode(tostring(v)))
		end
	end
	if #parts == 0 then
		return ""
	end
	return "?" .. table.concat(parts, "&")
end

-- Returns (true, data) or (false, { code, message, status }).
function ApiClient:_once(method, path, query, body, auth)
	if not self:IsConfigured() then
		return false, { code = "NOT_CONFIGURED" }
	end
	if not self.caps.Http then
		return false, { code = "NO_HTTP" }
	end
	local headers = { ["Accept"] = "application/json" }
	if auth and self.token then
		headers["Authorization"] = "Bearer " .. self.token
	end
	local req = { Url = self.base .. path .. buildQuery(query), Method = method, Headers = headers }
	if body ~= nil then
		req.Body = HttpService:JSONEncode(body)
		headers["Content-Type"] = "application/json"
	end
	local ok, res = pcall(self.caps.Http, req)
	if not ok or type(res) ~= "table" then
		return false, { code = "TRANSPORT", message = tostring(res) }
	end
	local status = res.StatusCode or res.status_code or res.Status or 0
	local text = res.Body or res.body or ""
	local okj, decoded = pcall(HttpService.JSONDecode, HttpService, text)
	if not okj or type(decoded) ~= "table" then
		return false, { code = "BAD_RESPONSE", status = status }
	end
	if decoded.ok == true then
		return true, decoded.data
	end
	local e = type(decoded.error) == "table" and decoded.error or {}
	return false, { code = e.code or "ERROR", message = e.message, status = status, requestId = e.request_id }
end

function ApiClient:_setOnline(v)
	if self.Online ~= v then
		self.Online = v
		self.StatusChanged:Fire(v)
	end
end

function ApiClient:Call(method, path, query, body, auth)
	local ok, r = self:_once(method, path, query, body, auth)
	self:_setOnline(not (not ok and r.code == "TRANSPORT"))
	if not ok and r.code == "TRANSPORT" and method == "GET" then
		task.wait(0.6)
		ok, r = self:_once(method, path, query, body, auth)
	end
	if not ok and auth and TOKEN_CODES[r.code] and self.Refresher then
		-- one transparent re-validation, then retry
		if self.Refresher() then
			ok, r = self:_once(method, path, query, body, auth)
		end
	end
	return ok, r
end

-- Typed endpoints ------------------------------------------------------------
function ApiClient:Validate(key, userId)
	return self:Call("POST", "/api/license/validate", nil, { license_key = key, user_id = userId }, false)
end
function ApiClient:Catalog(params)
	return self:Call("GET", "/api/music/catalog", params, nil, true)
end
function ApiClient:Authorize(songId)
	return self:Call("POST", "/api/music/authorize", nil, { song_id = songId }, true)
end
function ApiClient:Start(ticketId)
	return self:Call("POST", "/api/music/start", nil, { ticket_id = ticketId, idempotency_key = ApiClient.NewIdempotencyKey() }, true)
end
function ApiClient:History()
	return self:Call("GET", "/api/music/history", nil, nil, true)
end
function ApiClient:ClearHistory()
	return self:Call("DELETE", "/api/music/history", nil, { confirm = true }, true)
end
function ApiClient:Favorites()
	return self:Call("GET", "/api/music/favorites", nil, nil, true)
end
function ApiClient:AddFavorite(songId)
	return self:Call("POST", "/api/music/favorites", nil, { song_id = songId }, true)
end
function ApiClient:RemoveFavorite(songId)
	return self:Call("DELETE", "/api/music/favorites", { song_id = songId }, nil, true)
end

return ApiClient

end

__mods["LicenseManager"] = function(require)
-- License validation and session lifecycle. The key lives ONLY in memory for this session.
-- The UserId sent to the server is a *declared* value (consistency check), not proof of identity.
local Players = game:GetService("Players")
local ApiClient = require("ApiClient")
local Signal = require("Signal")

local LicenseManager = {}
LicenseManager.__index = LicenseManager

local FATAL = { LICENSE_REVOKED = true, LICENSE_EXPIRED = true, USER_MISMATCH = true, INVALID_KEY = true }

function LicenseManager.new(api, cleanup)
	local self = setmetatable({
		api = api,
		cleanup = cleanup,
		key = nil,
		deadline = 0,
		refreshing = false,
		State = { valid = false, plan = "free", permissions = {}, usage = nil, prefix = nil, expiresAt = nil },
		Changed = Signal.new(),
		Invalidated = Signal.new(),
	}, LicenseManager)
	api.Refresher = function()
		return self:Refresh()
	end
	return self
end

function LicenseManager:IsPremium()
	return self.State.valid and self.State.plan == "premium"
end

function LicenseManager:Validate(key)
	local player = Players.LocalPlayer
	if not player then
		return false, "Jogador local não encontrado."
	end
	local ok, r = self.api:Validate(key, player.UserId)
	if not ok then
		self.State.lastError = r
		return false, ApiClient.Describe(r), r
	end
	self.key = key
	self.api:SetToken(r.token)
	self.deadline = os.clock() + 8 * 60 -- server token lives 10 minutes
	local S = self.State
	S.valid, S.plan, S.prefix = true, r.plan, r.license and r.license.prefix
	S.expiresAt = r.license and r.license.expires_at
	S.permissions = r.permissions or {}
	S.usage = r.usage
	S.serverTime = r.server_time
	self.Changed:Fire(S)
	return true
end

-- Re-validates with the in-memory key (no permanent secret is stored anywhere).
function LicenseManager:Refresh()
	if not self.key or self.refreshing then
		return false
	end
	self.refreshing = true
	local ok, msg, err = self:Validate(self.key)
	self.refreshing = false
	if not ok and err and FATAL[err.code] then
		self.State.valid = false
		self.Invalidated:Fire(msg)
	end
	return ok
end

function LicenseManager:StartAutoRefresh()
	task.spawn(function()
		while self.cleanup.Running do
			task.wait(20)
			if not self.cleanup.Running then
				break
			end
			if self.State.valid and os.clock() > self.deadline - 90 then
				self:Refresh()
			end
		end
	end)
end

function LicenseManager:UpdateUsage(usage)
	if type(usage) == "table" then
		self.State.usage = usage
		self.Changed:Fire(self.State)
	end
end

function LicenseManager:SignOut()
	self.key = nil
	self.api:SetToken(nil)
	self.State.valid = false
	self.Changed:Fire(self.State)
end

return LicenseManager

end

__mods["MusicCatalog"] = function(require)
-- Paginated catalog access. The server decides which catalogs this license may see;
-- this module never filters protected data client-side.
local ApiClient = require("ApiClient")

local MusicCatalog = {}
MusicCatalog.__index = MusicCatalog

function MusicCatalog.new(api)
	return setmetatable({ api = api, categories = {} }, MusicCatalog)
end

-- params: q, category, catalog ("official"|"community"|"all"), page, page_size, sort, order
-- returns (true, result) | (false, message)
function MusicCatalog:Search(params)
	local ok, r = self.api:Catalog(params)
	if not ok then
		return false, ApiClient.Describe(r), r
	end
	if type(r.categories) == "table" then
		self.categories = r.categories
	end
	return true, r
end

return MusicCatalog

end

__mods["Favorites"] = function(require)
-- Favorites: optimistic UI, confirmed (or rolled back) by the server.
local ApiClient = require("ApiClient")
local Signal = require("Signal")

local Favorites = {}
Favorites.__index = Favorites

function Favorites.new(api)
	return setmetatable({ api = api, Items = {}, ids = {}, Limit = nil, Loaded = false, Changed = Signal.new() }, Favorites)
end

function Favorites:IsFav(id)
	return self.ids[id] == true
end

function Favorites:Refresh()
	local ok, r = self.api:Favorites()
	if not ok then
		return false, ApiClient.Describe(r)
	end
	self.Items, self.Limit, self.Loaded = r.items or {}, r.limit, true
	self.ids = {}
	for _, s in ipairs(self.Items) do
		self.ids[s.id] = true
	end
	self.Changed:Fire()
	return true
end

function Favorites:Toggle(song)
	local was = self:IsFav(song.id)
	self.ids[song.id] = not was or nil
	self.Changed:Fire() -- immediate feedback
	local ok, r
	if was then
		ok, r = self.api:RemoveFavorite(song.id)
	else
		ok, r = self.api:AddFavorite(song.id)
	end
	if not ok then
		self.ids[song.id] = was or nil -- roll back
		self.Changed:Fire()
		return false, ApiClient.Describe(r)
	end
	self:Refresh() -- server is the source of truth
	return true, not was
end

return Favorites

end

__mods["History"] = function(require)
-- Play history (server-side; FREE is limited to the 10 most recent entries by the server).
local ApiClient = require("ApiClient")
local Signal = require("Signal")

local History = {}
History.__index = History

function History.new(api)
	return setmetatable({ api = api, Items = {}, Limit = nil, Loaded = false, Changed = Signal.new() }, History)
end

function History:Refresh()
	local ok, r = self.api:History()
	if not ok then
		return false, ApiClient.Describe(r)
	end
	self.Items, self.Limit, self.Loaded = r.items or {}, r.limit, true
	self.Changed:Fire()
	return true
end

function History:Clear()
	local ok, r = self.api:ClearHistory()
	if not ok then
		return false, ApiClient.Describe(r)
	end
	self.Items = {}
	self.Changed:Fire()
	return true
end

return History

end

__mods["MusicPlayer"] = function(require)
-- Single integration layer between the UI and the piano engine.
--
-- IMPORTANT: the ORIGINAL piano script was not present in the repository this project was built from, so
-- no musical logic is re-implemented here. The engine is attached through the documented contract in
-- executor/README.md ("Piano engine contract"). Without an engine the UI still works, but playback is
-- refused with a clear message and NOTHING is counted.
--
-- Required engine functions (called as engine:Fn(...)):  LoadSong(song), Play(), Stop()
-- Optional: Pause(), Resume(), Next(), Previous(), GetPlaybackState(), SetVolume(v), OnNote(cb), Cleanup()
local ApiClient = require("ApiClient")
local Signal = require("Signal")

local MusicPlayer = {}
MusicPlayer.__index = MusicPlayer

function MusicPlayer.new(deps)
	local self = setmetatable({
		api = deps.api,
		license = deps.license,
		history = deps.history,
		cleanup = deps.cleanup,
		notify = deps.notify,
		settings = deps.settings,
		confirm = deps.confirm, -- function(song, onYes)
		engine = nil,
		queue = {},
		queueIndex = 0,
		busy = false,
		State = { status = "stopped", song = nil, position = nil, duration = nil },
		Changed = Signal.new(),
		NoteFired = Signal.new(),
		_ticker = false,
		_noteConn = nil,
	}, MusicPlayer)
	deps.cleanup:Add(function()
		self:Cleanup()
	end)
	return self
end

function MusicPlayer:AttachEngine(engine)
	if type(engine) ~= "table" or type(engine.LoadSong) ~= "function" or type(engine.Play) ~= "function" or type(engine.Stop) ~= "function" then
		return false, "O motor de piano não cumpre o contrato (LoadSong, Play e Stop são obrigatórios)."
	end
	self.engine = engine
	if type(engine.OnNote) == "function" then
		local ok, conn = pcall(engine.OnNote, engine, function(note)
			self.NoteFired:Fire(note)
		end)
		if ok then
			self._noteConn = conn
		end
	end
	self.Changed:Fire(self.State)
	return true
end

function MusicPlayer:HasEngine()
	return self.engine ~= nil
end

function MusicPlayer:Capabilities()
	local e = self.engine
	return {
		engine = e ~= nil,
		pause = e ~= nil and type(e.Pause) == "function",
		progress = e ~= nil and type(e.GetPlaybackState) == "function",
		notes = e ~= nil and type(e.OnNote) == "function",
		volume = e ~= nil and type(e.SetVolume) == "function",
		queue = #self.queue > 1,
	}
end

function MusicPlayer:SetQueue(list, index)
	self.queue = list or {}
	self.queueIndex = index or 0
	self.Changed:Fire(self.State)
end

function MusicPlayer:_set(status, song)
	self.State.status = status
	if song ~= nil then
		self.State.song = song
	end
	if status == "stopped" then
		self.State.position, self.State.duration = nil, nil
	end
	self.Changed:Fire(self.State)
end

function MusicPlayer:_engineStop()
	if self.engine then
		pcall(self.engine.Stop, self.engine)
	end
end

function MusicPlayer:_fail(msg)
	self:_engineStop()
	self.State.status = "stopped"
	self.State.position, self.State.duration = nil, nil
	self.Changed:Fire(self.State)
	self.notify:Push("error", msg)
end

function MusicPlayer:_startTicker()
	if self._ticker then
		return
	end
	self._ticker = true
	task.spawn(function()
		while self.cleanup.Running and self.State.status ~= "stopped" do
			task.wait(0.5)
			self:_sync()
		end
		self._ticker = false
	end)
end

function MusicPlayer:_sync()
	local e = self.engine
	if not e or type(e.GetPlaybackState) ~= "function" then
		return
	end
	local ok, st = pcall(e.GetPlaybackState, e)
	if not ok or type(st) ~= "table" then
		return
	end
	if (st.state == "stopped" or st.state == "finished") and (self.State.status == "playing" or self.State.status == "paused") then
		self:_set("stopped")
		return
	end
	if type(st.position) == "number" and type(st.duration) == "number" and st.duration > 0 then
		self.State.position, self.State.duration = st.position, st.duration
		self.Changed:Fire(self.State)
	end
end

local function playInternal(self, song)
	self:_set("loading", song)
	local ok, ticket = self.api:Authorize(song.id)
	if not ok then
		self:_fail(ApiClient.Describe(ticket))
		return false
	end
	self:_engineStop() -- a single playback at a time; never two overlapping players
	local lok, res, lerr = pcall(self.engine.LoadSong, self.engine, {
		id = ticket.song.id,
		title = ticket.song.title,
		artist = ticket.song.artist,
		category = ticket.song.category,
		payload = ticket.song.payload,
		payload_format = ticket.song.payload_format,
	})
	if not lok or res == false then
		-- load failures are NOT confirmed as a start: the quota is not consumed
		self:_fail("Não foi possível carregar a música: " .. tostring(lok and (lerr or "falha desconhecida") or res))
		return false
	end
	local pok, perr = pcall(self.engine.Play, self.engine)
	if not pok then
		self:_fail("Falha ao iniciar a reprodução: " .. tostring(perr))
		return false
	end
	local sok, sres = self.api:Start(ticket.ticket_id)
	if not sok then
		self:_fail(ApiClient.Describe(sres))
		return false
	end
	if type(sres) == "table" then
		self.license:UpdateUsage({ used = sres.usage and sres.usage.used, limit = sres.usage and sres.usage.limit })
	end
	self:_set("playing", song)
	self:_startTicker()
	task.spawn(function()
		self.history:Refresh()
	end)
	return true
end

function MusicPlayer:Play(song)
	if self.busy then
		return false
	end
	if not self.engine then
		self.notify:Push("error", "Motor de piano não conectado. Veja o README do executor (contrato do motor).")
		return false
	end
	local function run()
		self.busy = true
		local ok, err = pcall(playInternal, self, song)
		self.busy = false
		if not ok then
			self:_fail("Erro inesperado ao tocar: " .. tostring(err))
		end
	end
	if self.settings:Get("confirmBeforePlay") and self.confirm then
		self.confirm(song, run)
	else
		run()
	end
	return true
end

function MusicPlayer:Pause()
	local e = self.engine
	if e and type(e.Pause) == "function" and self.State.status == "playing" then
		local ok = pcall(e.Pause, e)
		if ok then
			self:_set("paused")
		end
	end
end

function MusicPlayer:Resume()
	local e = self.engine
	if e and self.State.status == "paused" then
		local fn = e.Resume or e.Play
		local ok = pcall(fn, e)
		if ok then
			self:_set("playing")
			self:_startTicker()
		end
	end
end

function MusicPlayer:Toggle()
	local s = self.State.status
	if s == "playing" then
		self:Pause()
	elseif s == "paused" then
		self:Resume()
	elseif s == "stopped" and self.State.song then
		self:Play(self.State.song)
	end
end

function MusicPlayer:Stop()
	self:_engineStop()
	self:_set("stopped")
end

function MusicPlayer:_step(delta)
	local i = self.queueIndex + delta
	local song = self.queue[i]
	if song then
		self.queueIndex = i
		self:Play(song)
	end
end

function MusicPlayer:Next()
	self:_step(1)
end

function MusicPlayer:Previous()
	self:_step(-1)
end

function MusicPlayer:GetPlaybackState()
	return self.State
end

function MusicPlayer:Cleanup()
	if self._noteConn then
		pcall(function()
			if type(self._noteConn) == "function" then
				self._noteConn()
			else
				self._noteConn:Disconnect()
			end
		end)
		self._noteConn = nil
	end
	if self.engine then
		pcall(self.engine.Stop, self.engine)
		if type(self.engine.Cleanup) == "function" then
			pcall(self.engine.Cleanup, self.engine)
		end
	end
	self.State.status = "stopped"
	self.Changed:Destroy()
	self.NoteFired:Destroy()
end

return MusicPlayer

end

__mods["Components"] = function(require)
-- Reusable UI primitives built with Instance.new (no Studio assets, no remote libraries).
-- Instance-level events are released automatically when the instance is destroyed.
local TweenService = game:GetService("TweenService")
local Theme = require("Theme")

local C, F, R = Theme.Colors, Theme.Fonts, Theme.Radius

local Components = {}

local BORDERLESS = { Frame = true, TextButton = true, TextLabel = true, TextBox = true, ScrollingFrame = true, ImageLabel = true, ImageButton = true }

function Components.new()
	local U = {}

	function U.tween(inst, props, t)
		local info = TweenInfo.new(t or Theme.Anim.Fast, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local tw = TweenService:Create(inst, info, props)
		tw:Play()
		return tw
	end

	function U.new(class, props, parent)
		local inst = Instance.new(class)
		if BORDERLESS[class] then
			inst.BorderSizePixel = 0
		end
		if class == "TextLabel" or class == "TextButton" or class == "TextBox" then
			inst.Font = F.Regular
			inst.TextSize = Theme.Text.Body
			inst.TextColor3 = C.Text
		end
		if class == "TextLabel" then
			inst.BackgroundTransparency = 1
		end
		if class == "TextButton" then
			inst.AutoButtonColor = false
		end
		for k, v in pairs(props or {}) do
			inst[k] = v
		end
		if parent then
			inst.Parent = parent
		end
		return inst
	end

	function U.corner(inst, r)
		return U.new("UICorner", { CornerRadius = UDim.new(0, r or R.Md) }, inst)
	end

	function U.stroke(inst, color, thickness, transparency)
		return U.new("UIStroke", {
			Color = color or C.Border,
			Thickness = thickness or 1,
			Transparency = transparency or 0,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}, inst)
	end

	function U.pad(inst, l, t, r, b)
		return U.new("UIPadding", {
			PaddingLeft = UDim.new(0, l or 0),
			PaddingTop = UDim.new(0, t or l or 0),
			PaddingRight = UDim.new(0, r or l or 0),
			PaddingBottom = UDim.new(0, b or t or l or 0),
		}, inst)
	end

	function U.list(inst, dir, gap, halign, valign)
		return U.new("UIListLayout", {
			FillDirection = dir or Enum.FillDirection.Vertical,
			Padding = UDim.new(0, gap or 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = halign or Enum.HorizontalAlignment.Left,
			VerticalAlignment = valign or Enum.VerticalAlignment.Top,
		}, inst)
	end

	function U.frame(parent, o)
		o = o or {}
		local f = U.new("Frame", {
			Name = o.name or "Frame",
			Size = o.size or UDim2.new(1, 0, 1, 0),
			Position = o.position or UDim2.new(0, 0, 0, 0),
			AnchorPoint = o.anchor or Vector2.new(0, 0),
			BackgroundColor3 = o.color or C.Surface,
			BackgroundTransparency = o.transparency or 0,
			AutomaticSize = o.autosize or Enum.AutomaticSize.None,
			ClipsDescendants = o.clip or false,
			LayoutOrder = o.order or 0,
			Visible = o.visible ~= false,
		}, parent)
		if o.radius then
			U.corner(f, o.radius)
		end
		if o.stroke then
			U.stroke(f, o.stroke == true and C.Border or o.stroke)
		end
		return f
	end

	function U.label(parent, text, o)
		o = o or {}
		return U.new("TextLabel", {
			Name = o.name or "Label",
			Text = text or "",
			Size = o.size or UDim2.new(1, 0, 0, (o.textSize or Theme.Text.Body) + 4),
			Position = o.position or UDim2.new(0, 0, 0, 0),
			AnchorPoint = o.anchor or Vector2.new(0, 0),
			TextSize = o.textSize or Theme.Text.Body,
			TextColor3 = o.color or C.Text,
			Font = o.font or F.Regular,
			TextXAlignment = o.xalign or Enum.TextXAlignment.Left,
			TextYAlignment = o.yalign or Enum.TextYAlignment.Center,
			TextWrapped = o.wrap or false,
			TextTruncate = o.truncate and Enum.TextTruncate.AtEnd or Enum.TextTruncate.None,
			AutomaticSize = o.autosize or Enum.AutomaticSize.None,
			RichText = false,
			LayoutOrder = o.order or 0,
		}, parent)
	end

	local PALETTE = {
		primary = { bg = C.Accent, hover = C.AccentHover, press = C.AccentPress, text = C.Text },
		secondary = { bg = C.Elevated, hover = C.Border, press = C.Surface, text = C.Text },
		ghost = { bg = C.Surface, hover = C.Elevated, press = C.Bg2, text = C.TextDim },
		danger = { bg = C.Danger, hover = C.Danger, press = C.AccentPress, text = C.Text },
	}

	-- opts: text, variant, size, position, onClick, order, name, textSize, radius
	function U.button(parent, o)
		local pal = PALETTE[o.variant or "secondary"]
		local btn = U.new("TextButton", {
			Name = o.name or "Button",
			Size = o.size or UDim2.new(0, 120, 0, 34),
			Position = o.position or UDim2.new(0, 0, 0, 0),
			AnchorPoint = o.anchor or Vector2.new(0, 0),
			BackgroundColor3 = pal.bg,
			Text = o.text or "",
			TextColor3 = pal.text,
			Font = F.Medium,
			TextSize = o.textSize or Theme.Text.Body,
			LayoutOrder = o.order or 0,
			Visible = o.visible ~= false,
		}, parent)
		U.corner(btn, o.radius or R.Sm)
		local focus = U.stroke(btn, C.Accent, 1, 1)
		local st = { hover = false, down = false, disabled = false, loading = false, text = o.text or "" }
		local api = { Instance = btn }

		local function paint()
			local col = pal.bg
			if st.disabled or st.loading then
				col = C.Elevated
			elseif st.down then
				col = pal.press
			elseif st.hover then
				col = pal.hover
			end
			U.tween(btn, { BackgroundColor3 = col, TextTransparency = (st.disabled and not st.loading) and 0.55 or 0 }, 0.1)
		end
		btn.MouseEnter:Connect(function() st.hover = true paint() end)
		btn.MouseLeave:Connect(function() st.hover, st.down = false, false paint() end)
		btn.MouseButton1Down:Connect(function() st.down = true paint() end)
		btn.MouseButton1Up:Connect(function() st.down = false paint() end)
		btn.SelectionGained:Connect(function() focus.Transparency = 0 end)
		btn.SelectionLost:Connect(function() focus.Transparency = 1 end)
		btn.Activated:Connect(function()
			if st.disabled or st.loading or not o.onClick then
				return
			end
			local ok, err = pcall(o.onClick)
			if not ok then
				warn("[DiploPiano] button error: " .. tostring(err))
			end
		end)

		function api.SetText(t) st.text = t btn.Text = t end
		function api.SetDisabled(b) st.disabled = b and true or false paint() end
		function api.SetLoading(b, text)
			st.loading = b and true or false
			btn.Text = st.loading and (text or "Aguarde...") or st.text
			paint()
		end
		function api.SetVisible(b) btn.Visible = b end
		return api
	end

	-- opts: placeholder, size, position, onChanged, onSubmit, text
	function U.input(parent, o)
		local holder = U.frame(parent, { name = o.name or "Input", size = o.size or UDim2.new(1, 0, 0, 36), position = o.position, color = C.Bg2, radius = R.Sm, order = o.order })
		local stroke = U.stroke(holder, C.Border)
		local box = U.new("TextBox", {
			Name = "Box",
			Size = UDim2.new(1, -20, 1, 0),
			Position = UDim2.new(0, 10, 0, 0),
			BackgroundTransparency = 1,
			Text = o.text or "",
			PlaceholderText = o.placeholder or "",
			PlaceholderColor3 = C.TextMuted,
			TextColor3 = C.Text,
			Font = F.Regular,
			TextSize = Theme.Text.Body,
			TextXAlignment = Enum.TextXAlignment.Left,
			ClearTextOnFocus = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, holder)
		box.Focused:Connect(function() U.tween(stroke, { Color = C.Accent }) end)
		box.FocusLost:Connect(function(enter)
			U.tween(stroke, { Color = C.Border })
			if enter and o.onSubmit then
				o.onSubmit(box.Text)
			end
		end)
		if o.onChanged then
			box:GetPropertyChangedSignal("Text"):Connect(function() o.onChanged(box.Text) end)
		end
		return { Frame = holder, Box = box }
	end

	function U.card(parent, o)
		o = o or {}
		o.color = o.color or C.Surface
		o.radius = o.radius or R.Md
		o.stroke = true
		return U.frame(parent, o)
	end

	function U.scroll(parent, o)
		o = o or {}
		local s = U.new("ScrollingFrame", {
			Name = o.name or "Scroll",
			Size = o.size or UDim2.new(1, 0, 1, 0),
			Position = o.position or UDim2.new(0, 0, 0, 0),
			BackgroundTransparency = 1,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = C.Border,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ElasticBehavior = Enum.ElasticBehavior.Never,
			Visible = o.visible ~= false,
			LayoutOrder = o.order or 0,
		}, parent)
		return s
	end

	function U.progress(parent, o)
		o = o or {}
		local track = U.frame(parent, { name = "Progress", size = o.size or UDim2.new(1, 0, 0, 4), position = o.position, color = C.Elevated, radius = 2, order = o.order })
		local fill = U.frame(track, { name = "Fill", size = UDim2.new(0, 0, 1, 0), color = o.color or C.Accent, radius = 2 })
		return {
			Track = track,
			Set = function(ratio)
				ratio = math.clamp(ratio or 0, 0, 1)
				U.tween(fill, { Size = UDim2.new(ratio, 0, 1, 0) }, 0.2)
			end,
		}
	end

	function U.pill(parent, text, color, o)
		o = o or {}
		local p = U.frame(parent, { name = "Pill", size = UDim2.new(0, 0, 0, 20), autosize = Enum.AutomaticSize.X, color = C.Elevated, radius = 10, order = o.order })
		U.pad(p, 8, 0, 8, 0)
		local dot = o.dot and U.frame(p, { name = "Dot", size = UDim2.new(0, 6, 0, 6), position = UDim2.new(0, 0, 0.5, -3), color = color or C.TextDim, radius = 3 })
		local l = U.label(p, text, { textSize = Theme.Text.Small, color = o.textColor or color or C.TextDim, font = F.Medium, size = UDim2.new(0, 0, 1, 0), autosize = Enum.AutomaticSize.X, position = UDim2.new(0, dot and 12 or 0, 0, 0) })
		return { Frame = p, Label = l, Dot = dot }
	end

	function U.toggle(parent, o)
		local value = o.value and true or false
		local track = U.new("TextButton", {
			Name = "Toggle", Text = "", Size = UDim2.new(0, 40, 0, 22), BackgroundColor3 = value and C.Accent or C.Border,
			Position = o.position or UDim2.new(0, 0, 0, 0), AnchorPoint = o.anchor or Vector2.new(0, 0),
		}, parent)
		U.corner(track, 11)
		local knob = U.frame(track, { name = "Knob", size = UDim2.new(0, 16, 0, 16), position = value and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8), color = C.Text, radius = 8 })
		local function paint()
			U.tween(track, { BackgroundColor3 = value and C.Accent or C.Border })
			U.tween(knob, { Position = value and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8) })
		end
		track.Activated:Connect(function()
			value = not value
			paint()
			if o.onChanged then o.onChanged(value) end
		end)
		return { Instance = track, Set = function(v) value = v and true or false paint() end }
	end

	function U.skeleton(parent, size, order)
		local s = U.frame(parent, { name = "Skeleton", size = size, color = C.Elevated, radius = R.Sm, order = order })
		TweenService:Create(s, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.65 }):Play()
		return s
	end

	function U.empty(parent, title, subtitle, o)
		o = o or {}
		local card = U.card(parent, { name = "Empty", size = UDim2.new(1, 0, 0, o.height or 150), order = o.order })
		U.label(card, title, { textSize = Theme.Text.H2, font = F.Bold, xalign = Enum.TextXAlignment.Center, position = UDim2.new(0, 0, 0.5, -28), size = UDim2.new(1, 0, 0, 22) })
		U.label(card, subtitle or "", { color = C.TextDim, xalign = Enum.TextXAlignment.Center, wrap = true, yalign = Enum.TextYAlignment.Top, position = UDim2.new(0.1, 0, 0.5, -2), size = UDim2.new(0.8, 0, 0, 44) })
		return card
	end

	return U
end

return Components

end

__mods["Notifications"] = function(require)
-- Toast notifications with a queue (max 3 visible, consistent duration).
local Theme = require("Theme")
local C, F = Theme.Colors, Theme.Fonts

local Notifications = {}
Notifications.__index = Notifications

local KIND_COLOR = { info = C.TextDim, success = C.Success, error = C.Danger, warning = C.Warning }
local DURATION = 3.6
local MAX_VISIBLE = 3

function Notifications.new(U, gui, settings, cleanup)
	local layer = U.frame(gui, { name = "Toasts", size = UDim2.new(0, 320, 1, -40), position = UDim2.new(1, -16, 0, 20), anchor = Vector2.new(1, 0), transparency = 1 })
	layer.ZIndex = 50
	U.list(layer, Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Bottom)
	return setmetatable({ U = U, layer = layer, settings = settings, cleanup = cleanup, queue = {}, visible = 0, order = 0 }, Notifications)
end

function Notifications:_show(kind, text)
	local U = self.U
	self.visible = self.visible + 1
	self.order = self.order + 1
	local toast = U.frame(self.layer, { name = "Toast", size = UDim2.new(1, 0, 0, 0), autosize = Enum.AutomaticSize.Y, color = C.Elevated, radius = 10, stroke = true, order = self.order })
	toast.ZIndex = 51
	U.pad(toast, 14, 10, 14, 10)
	local bar = U.frame(toast, { name = "Bar", size = UDim2.new(0, 3, 1, 0), position = UDim2.new(0, -14, 0, 0), color = KIND_COLOR[kind] or C.TextDim, radius = 2 })
	bar.ZIndex = 52
	local l = U.label(toast, text, { wrap = true, autosize = Enum.AutomaticSize.Y, size = UDim2.new(1, 0, 0, 0), yalign = Enum.TextYAlignment.Top })
	l.ZIndex = 52
	toast.BackgroundTransparency = 1
	l.TextTransparency = 1
	U.tween(toast, { BackgroundTransparency = 0 }, 0.18)
	U.tween(l, { TextTransparency = 0 }, 0.18)
	task.delay(DURATION, function()
		if toast.Parent then
			U.tween(toast, { BackgroundTransparency = 1 }, 0.18)
			U.tween(l, { TextTransparency = 1 }, 0.18)
			task.wait(0.2)
			toast:Destroy()
		end
		self.visible = self.visible - 1
		local nxt = table.remove(self.queue, 1)
		if nxt and self.cleanup.Running then
			self:_show(nxt[1], nxt[2])
		end
	end)
end

function Notifications:Push(kind, text)
	-- errors are always shown; other kinds respect the user's preference
	if kind ~= "error" and self.settings and self.settings:Get("notifications") == false then
		return
	end
	if self.visible >= MAX_VISIBLE then
		table.insert(self.queue, { kind, text })
		return
	end
	self:_show(kind, text)
end

return Notifications

end

__mods["Navigation"] = function(require)
-- Tab system. Pages are built lazily ONCE and then only shown/hidden, so switching tabs never
-- rebuilds the UI, never restarts music and never creates a second player.
local Theme = require("Theme")
local Signal = require("Signal")
local C, F = Theme.Colors, Theme.Fonts

local Navigation = {}
Navigation.__index = Navigation

function Navigation.new(U, sidebar, pagesHost)
	return setmetatable({ U = U, sidebar = sidebar, host = pagesHost, defs = {}, items = {}, pages = {}, controllers = {}, current = nil, Changed = Signal.new() }, Navigation)
end

-- def: { id, label, glyph, build = function(pageFrame) -> controller|nil, badge }
function Navigation:Register(def)
	local U = self.U
	table.insert(self.defs, def)
	local btn = U.new("TextButton", { Name = "Tab_" .. def.id, Text = "", Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = C.Elevated, BackgroundTransparency = 1, LayoutOrder = #self.defs }, self.sidebar)
	U.corner(btn, 8)
	local chip = U.frame(btn, { name = "Chip", size = UDim2.new(0, 24, 0, 24), position = UDim2.new(0, 8, 0.5, -12), color = C.Elevated, radius = 7 })
	local glyph = U.label(chip, def.glyph, { textSize = 12, font = F.Bold, color = C.TextDim, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
	local activeRail = U.frame(btn, { name = "ActiveRail", size = UDim2.new(0, 3, 0, 18), position = UDim2.new(0, 0, 0.5, -9), color = C.Accent, radius = 2, transparency = 1 })
	local text = U.label(btn, def.label, { color = C.TextDim, font = F.Medium, position = UDim2.new(0, 42, 0, 0), size = UDim2.new(1, -48, 1, 0) })
	local badge
	if def.badge then
		badge = U.pill(btn, def.badge, C.Accent, { textColor = C.Accent })
		badge.Frame.AnchorPoint = Vector2.new(1, 0.5)
		badge.Frame.Position = UDim2.new(1, -8, 0.5, 0)
	end
	btn.MouseEnter:Connect(function()
		if self.current ~= def.id then U.tween(btn, { BackgroundTransparency = 0.6 }) end
	end)
	btn.MouseLeave:Connect(function()
		if self.current ~= def.id then U.tween(btn, { BackgroundTransparency = 1 }) end
	end)
	btn.Activated:Connect(function() self:Go(def.id) end)
	self.items[def.id] = { btn = btn, chip = chip, glyph = glyph, text = text, rail = activeRail }
end

function Navigation:_paint(id, active)
	local it = self.items[id]
	local U = self.U
	U.tween(it.btn, { BackgroundTransparency = active and 0 or 1 })
	U.tween(it.chip, { BackgroundColor3 = active and C.Accent or C.Elevated })
	U.tween(it.glyph, { TextColor3 = active and C.Text or C.TextDim })
	U.tween(it.text, { TextColor3 = active and C.Text or C.TextDim })
	U.tween(it.rail, { BackgroundTransparency = active and 0 or 1, Size = active and UDim2.new(0, 3, 0, 24) or UDim2.new(0, 3, 0, 18) })
end

function Navigation:Go(id)
	local def
	for _, d in ipairs(self.defs) do
		if d.id == id then def = d end
	end
	if not def then return end
	if self.current == id then return end
	if self.current then
		self:_paint(self.current, false)
		local prevCtl = self.controllers[self.current]
		if prevCtl and prevCtl.OnHide then pcall(prevCtl.OnHide) end
		self.pages[self.current].Visible = false
	end
	if not self.pages[id] then
		local page = self.U.frame(self.host, { name = "Page_" .. id, size = UDim2.new(1, 0, 1, 0), transparency = 1 })
		self.pages[id] = page
		local ok, ctl = pcall(def.build, page)
		if not ok then
			warn("[DiploPiano] page '" .. id .. "' failed: " .. tostring(ctl))
			self.U.empty(page, "Não foi possível abrir esta seção", tostring(ctl))
		else
			self.controllers[id] = ctl
		end
	end
	self.current = id
	self.pages[id].Visible = true
	self:_paint(id, true)
	local ctl = self.controllers[id]
	if ctl and ctl.OnShow then
		task.spawn(function() pcall(ctl.OnShow) end)
	end
	self.Changed:Fire(id)
end

return Navigation

end

__mods["Interface"] = function(require)
-- Main window, license gate, persistent player bar, floating re-open button, confirm dialogs.
-- Everything is created at runtime with Instance.new. No Studio objects are required.
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Config = require("config")
local Theme = require("Theme")
local Components = require("Components")
local Notifications = require("Notifications")
local Navigation = require("Navigation")
local RuntimeCapabilities = require("RuntimeCapabilities")

local C, F = Theme.Colors, Theme.Fonts

local Interface = {}
Interface.__index = Interface

function Interface.new(caps, cleanup, settings)
	local self = setmetatable({ caps = caps, cleanup = cleanup, settings = settings, scales = {}, OnClose = nil }, Interface)
	self.U = Components.new()

	local gui = Instance.new("ScreenGui")
	gui.Name = Config.GuiName
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 999
	pcall(function() gui.ResetOnSpawn = false end)
	if not RuntimeCapabilities.Mount(gui, caps) then
		gui:Destroy()
		return nil, "Não foi possível anexar a interface (gethui, CoreGui e PlayerGui falharam)."
	end
	cleanup:Add(gui)
	self.Gui = gui
	self.Notify = Notifications.new(self.U, gui, settings, cleanup)

	local camera = workspace.CurrentCamera
	if camera then
		cleanup:Connect(camera:GetPropertyChangedSignal("ViewportSize"), function() self:_rescale() end)
	end
	cleanup:Add(settings.Changed:Connect(function(key)
		if key == "uiScale" then self:_rescale() end
	end))

	cleanup:Connect(UserInputService.InputBegan, function(input, processed)
		if processed then return end
		local ok, key = pcall(function() return Enum.KeyCode[Config.ToggleKey] end)
		if ok and input.KeyCode == key and self.Window then
			self:ToggleVisible()
		end
	end)
	return self
end

function Interface:_viewport()
	local cam = workspace.CurrentCamera
	return cam and cam.ViewportSize or Vector2.new(1280, 720)
end

function Interface:_rescale()
	local vp = self:_viewport()
	local base = math.min(vp.X / (Config.WindowSize[1] + 40), vp.Y / (Config.WindowSize[2] + 60), 1)
	local s = math.max(base, Config.MinScale) * (self.settings:Get("uiScale") or 1)
	for _, sc in ipairs(self.scales) do
		sc.Scale = s
	end
end

function Interface:_addScale(frame)
	local sc = self.U.new("UIScale", { Scale = 1 }, frame)
	table.insert(self.scales, sc)
	self:_rescale()
	return sc
end

function Interface:CopyToClipboard(text, what)
	if self.caps.Clipboard then
		local ok = pcall(self.caps.Clipboard, text)
		if ok then
			self.Notify:Push("success", (what or "Texto") .. " copiado.")
			return true
		end
	end
	self.Notify:Push("warning", "Sem área de transferência neste executor. Selecione e copie manualmente: " .. text)
	return false
end

-- Modal confirmation ------------------------------------------------------------
function Interface:Confirm(title, body, okText, onYes, danger)
	local U = self.U
	local overlay = U.frame(self.Gui, { name = "Modal", color = Color3.new(0, 0, 0), transparency = 0.45 })
	overlay.ZIndex = 80
	overlay.Active = true -- swallow clicks behind the dialog
	local card = U.card(overlay, { size = UDim2.new(0, 380, 0, 172), position = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0.5, 0.5), color = C.Elevated })
	card.ZIndex = 81
	self:_addScale(card)
	U.pad(card, 20)
	local t = U.label(card, title, { textSize = Theme.Text.H2, font = F.Bold, size = UDim2.new(1, 0, 0, 22) })
	local b = U.label(card, body, { color = C.TextDim, wrap = true, yalign = Enum.TextYAlignment.Top, position = UDim2.new(0, 0, 0, 32), size = UDim2.new(1, 0, 0, 56) })
	local function close() overlay:Destroy() end
	U.button(card, { text = "Cancelar", variant = "ghost", size = UDim2.new(0, 110, 0, 34), position = UDim2.new(1, -230, 1, 0), anchor = Vector2.new(0, 1), onClick = close })
	U.button(card, { text = okText or "Confirmar", variant = danger and "danger" or "primary", size = UDim2.new(0, 110, 0, 34), position = UDim2.new(1, 0, 1, 0), anchor = Vector2.new(1, 1), onClick = function()
		close()
		if onYes then onYes() end
	end })
	for _, d in ipairs({ t, b }) do d.ZIndex = 82 end
	for _, d in ipairs(card:GetDescendants()) do
		if d:IsA("GuiObject") then d.ZIndex = 82 end
	end
end

-- License gate -------------------------------------------------------------------
-- opts: { portalUrl, blocked = "reason" | nil, message, onSubmit = function(key) -> ok, message }
function Interface:ShowGate(opts)
	local U = self.U
	self:HideGate()
	local card = U.card(self.Gui, { name = "Gate", size = UDim2.new(0, 460, 0, 360), position = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0.5, 0.5), color = C.Bg2, radius = Theme.Radius.Lg })
	self.Gate = card
	self:_addScale(card)
	U.pad(card, 28)
	local logo = U.frame(card, { name = "Logo", size = UDim2.new(0, 36, 0, 36), color = C.Accent, radius = 10 })
	U.label(logo, "D", { font = F.Bold, textSize = 18, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
	U.label(card, "DiploPiano", { font = F.Bold, textSize = Theme.Text.Title, position = UDim2.new(0, 48, 0, -2), size = UDim2.new(1, -48, 0, 28) })
	U.label(card, "Versão " .. Config.Version, { color = C.TextMuted, textSize = Theme.Text.Small, position = UDim2.new(0, 48, 0, 24), size = UDim2.new(1, -48, 0, 14) })
	U.label(card, "Insira sua chave de licença", { font = F.Medium, textSize = Theme.Text.H2, position = UDim2.new(0, 0, 0, 62), size = UDim2.new(1, 0, 0, 22) })

	local input = U.input(card, { placeholder = "DPL-FREE-XXXX-XXXX-...", position = UDim2.new(0, 0, 0, 94), size = UDim2.new(1, 0, 0, 40) })
	local msg = U.label(card, opts.blocked or opts.message or "", { color = opts.blocked and C.Danger or C.TextDim, wrap = true, yalign = Enum.TextYAlignment.Top, position = UDim2.new(0, 0, 0, 142), size = UDim2.new(1, 0, 0, 36) })
	local submit
	local function try()
		if opts.blocked then return end
		local key = string.gsub(input.Box.Text, "%s+", "")
		if #key < 20 then
			msg.Text, msg.TextColor3 = "Cole a chave completa.", C.Warning
			return
		end
		submit.SetLoading(true, "Validando...")
		msg.Text, msg.TextColor3 = "", C.TextDim
		local ok, text = opts.onSubmit(key)
		if card.Parent then
			submit.SetLoading(false)
			if not ok then
				msg.Text, msg.TextColor3 = text or "Falha na validação.", C.Danger
			end
		end
	end
	submit = U.button(card, { text = "Validar licença", variant = "primary", size = UDim2.new(1, 0, 0, 40), position = UDim2.new(0, 0, 0, 184), onClick = try })
	if opts.blocked then submit.SetDisabled(true) end
	input.Box.FocusLost:Connect(function(enter) if enter then try() end end)

	U.label(card, "Ainda não tem uma chave? Gere no portal:", { color = C.TextDim, textSize = Theme.Text.Small, position = UDim2.new(0, 0, 0, 238), size = UDim2.new(1, 0, 0, 16) })
	local url = U.input(card, { text = opts.portalUrl or "", position = UDim2.new(0, 0, 0, 258), size = UDim2.new(1, -108, 0, 32) })
	url.Box.TextEditable = false
	if self.caps.Clipboard then
		U.button(card, { text = "Copiar", variant = "secondary", size = UDim2.new(0, 98, 0, 32), position = UDim2.new(1, 0, 0, 258), anchor = Vector2.new(1, 0), onClick = function()
			self:CopyToClipboard(opts.portalUrl or "", "Link do portal")
		end })
	end
	U.button(card, { text = "×", variant = "ghost", size = UDim2.new(0, 28, 0, 28), position = UDim2.new(1, 14, 0, -14), anchor = Vector2.new(1, 0), textSize = 18, onClick = function()
		if self.OnClose then self.OnClose() end
	end })
	return card
end

function Interface:HideGate()
	if self.Gate then
		self.Gate:Destroy()
		self.Gate = nil
	end
end

-- Main window -----------------------------------------------------------------------
local function statusText(state)
	return ({ stopped = "Parado", loading = "Carregando...", playing = "Reproduzindo", paused = "Pausado" })[state] or state
end

function Interface:BuildMain(S, buildPages)
	local U = self.U
	local W, H = Config.WindowSize[1], Config.WindowSize[2]
	local win = U.frame(self.Gui, { name = "Window", size = UDim2.new(0, W, 0, H), position = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0.5, 0.5), color = C.Bg, radius = Theme.Radius.Lg, stroke = true, clip = true })
	self.Window = win
	local scale = self:_addScale(win)
	win.BackgroundTransparency = 0.12
	scale.Scale = 0.965
	U.tween(win, { BackgroundTransparency = 0 }, 0.22)
	TweenService:Create(scale, TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	-- top bar ----------------------------------------------------------------
	local top = U.frame(win, { name = "TopBar", size = UDim2.new(1, 0, 0, 50), color = C.Bg2 })
	local logo = U.frame(top, { name = "Logo", size = UDim2.new(0, 26, 0, 26), position = UDim2.new(0, 14, 0.5, -13), color = C.Accent, radius = 8 })
	U.label(logo, "D", { font = F.Bold, textSize = 14, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
	U.label(top, "DiploPiano", { font = F.Bold, textSize = 15, position = UDim2.new(0, 48, 0, 0), size = UDim2.new(0, 110, 1, 0) })
	local pills = U.frame(top, { name = "Pills", size = UDim2.new(0, 300, 0, 22), position = UDim2.new(0, 160, 0.5, -11), transparency = 1 })
	U.list(pills, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	local statusPill = U.pill(pills, "Conectado", C.Success, { dot = true, order = 1 })
	local planPill = U.pill(pills, "FREE", C.TextDim, { order = 2 })
	U.frame(top, { name = "Line", size = UDim2.new(1, 0, 0, 1), position = UDim2.new(0, 0, 1, -1), color = C.Border })

	U.button(top, { text = "–", variant = "ghost", size = UDim2.new(0, 30, 0, 28), position = UDim2.new(1, -78, 0.5, -14), textSize = 16, onClick = function() self:Minimize() end })
	U.button(top, { text = "×", variant = "ghost", size = UDim2.new(0, 30, 0, 28), position = UDim2.new(1, -42, 0.5, -14), textSize = 18, onClick = function()
		self:Confirm("Fechar o DiploPiano?", "A música será parada e a interface removida. Você poderá executar o script de novo quando quiser.", "Fechar", function()
			if self.OnClose then self.OnClose() end
		end, true)
	end })

	-- drag (explicit input handling; GuiObject.Draggable is deprecated) -------------
	local dragging, dragStart, startPos = false, nil, nil
	top.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, dragStart, startPos = true, input.Position, win.Position
		end
	end)
	self.cleanup:Connect(UserInputService.InputChanged, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - dragStart
			local vp = self:_viewport()
			local x = math.clamp(startPos.X.Offset + d.X, -vp.X / 2 + 80, vp.X / 2 - 80)
			local y = math.clamp(startPos.Y.Offset + d.Y, -vp.Y / 2 + 40, vp.Y / 2 - 40)
			win.Position = UDim2.new(startPos.X.Scale, x, startPos.Y.Scale, y)
		end
	end)
	self.cleanup:Connect(UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	-- body: sidebar + pages -------------------------------------------------------
	local body = U.frame(win, { name = "Body", size = UDim2.new(1, 0, 1, -50 - 82), position = UDim2.new(0, 0, 0, 50), transparency = 1 })
	local sidebar = U.frame(body, { name = "Sidebar", size = UDim2.new(0, 190, 1, 0), color = C.Bg2 })
	U.pad(sidebar, 10, 12, 10, 10)
	U.list(sidebar, Enum.FillDirection.Vertical, 5)
	U.label(sidebar, "DIPLO  /  STUDIO", { font = F.Bold, textSize = 10, color = C.TextMuted, size = UDim2.new(1, 0, 0, 15), order = -3 })
	U.label(sidebar, "MUSIC HUB", { font = F.Bold, textSize = 17, color = C.Text, size = UDim2.new(1, 0, 0, 26), order = -2 })
	U.label(sidebar, "NAVEGAÇÃO", { font = F.Medium, textSize = 9, color = C.TextMuted, size = UDim2.new(1, 0, 0, 14), order = 0 })
	U.frame(sidebar, { name = "SidebarAccent", size = UDim2.new(0, 42, 0, 2), color = C.Accent, radius = 1, order = -1 })
	U.frame(body, { name = "SideLine", size = UDim2.new(0, 1, 1, 0), position = UDim2.new(0, 190, 0, 0), color = C.Border })
	local host = U.frame(body, { name = "Pages", size = UDim2.new(1, -191, 1, 0), position = UDim2.new(0, 191, 0, 0), transparency = 1, clip = true })
	self.Nav = Navigation.new(U, sidebar, host)

	-- player bar --------------------------------------------------------------------
	local bar = U.frame(win, { name = "PlayerBar", size = UDim2.new(1, 0, 0, 82), position = UDim2.new(0, 0, 1, -82), color = C.Bg2 })
	U.frame(bar, { name = "Line", size = UDim2.new(1, 0, 0, 1), color = C.Border })
	local cover = U.frame(bar, { name = "Cover", size = UDim2.new(0, 50, 0, 50), position = UDim2.new(0, 16, 0.5, -25), color = C.Elevated, radius = 8, stroke = true })
	local coverGlyph = U.label(cover, "♪", { textSize = 20, color = C.TextMuted, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
	local title = U.label(bar, "Nada tocando", { font = F.Bold, textSize = 14, truncate = true, position = UDim2.new(0, 78, 0, 19), size = UDim2.new(0, 230, 0, 18) })
	local artist = U.label(bar, "Escolha uma música na biblioteca", { color = C.TextDim, textSize = Theme.Text.Small + 1, truncate = true, position = UDim2.new(0, 78, 0, 40), size = UDim2.new(0, 230, 0, 16) })

	local controls = U.frame(bar, { name = "Controls", size = UDim2.new(0, 220, 0, 38), position = UDim2.new(0.5, 0, 0, 10), anchor = Vector2.new(0.5, 0), transparency = 1 })
	U.list(controls, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	local P = S.Player
	local prev = U.button(controls, { text = "|◀", variant = "ghost", size = UDim2.new(0, 38, 0, 34), order = 1, onClick = function() P:Previous() end })
	local play = U.button(controls, { text = "▶", variant = "primary", size = UDim2.new(0, 48, 0, 36), order = 2, radius = 18, onClick = function() P:Toggle() end })
	local stop = U.button(controls, { text = "■", variant = "ghost", size = UDim2.new(0, 38, 0, 34), order = 3, onClick = function() P:Stop() end })
	local nxt = U.button(controls, { text = "▶|", variant = "ghost", size = UDim2.new(0, 38, 0, 34), order = 4, onClick = function() P:Next() end })
	local stateLabel = U.label(bar, "Parado", { color = C.TextMuted, textSize = Theme.Text.Small, xalign = Enum.TextXAlignment.Center, position = UDim2.new(0.5, -110, 0, 52), size = UDim2.new(0, 220, 0, 14) })
	local progress = U.progress(bar, { size = UDim2.new(0, 260, 0, 4), position = UDim2.new(0.5, -130, 0, 62) })
	progress.Track.Visible = false

	U.button(bar, { text = "Abrir player", variant = "ghost", size = UDim2.new(0, 104, 0, 34), position = UDim2.new(1, -16, 0.5, -17), anchor = Vector2.new(1, 0), onClick = function() self.Nav:Go("player") end })

	local function refreshBar()
		local st = P.State
		local caps = P:Capabilities()
		title.Text = st.song and st.song.title or "Nada tocando"
		artist.Text = st.song and (st.song.artist or "Artista desconhecido") or (caps.engine and "Escolha uma música na biblioteca" or "Motor de piano não conectado")
		coverGlyph.Text = st.song and string.upper(string.sub(st.song.title or "?", 1, 1)) or "♪"
		coverGlyph.TextColor3 = st.song and C.Text or C.TextMuted
		play.SetText(st.status == "playing" and "||" or "▶")
		play.SetLoading(st.status == "loading", "...")
		play.SetDisabled(not caps.engine or (st.status == "stopped" and not st.song))
		stop.SetDisabled(st.status == "stopped")
		prev.SetDisabled(not (caps.queue and P.queueIndex > 1))
		nxt.SetDisabled(not (caps.queue and P.queueIndex < #P.queue))
		stateLabel.Text = statusText(st.status)
		local showProgress = st.duration ~= nil and st.position ~= nil
		progress.Track.Visible = showProgress -- only with REAL data from the engine
		stateLabel.Visible = not showProgress
		if showProgress then progress.Set(st.position / st.duration) end
	end
	P.Changed:Connect(refreshBar)
	refreshBar()

	-- top bar status reacts to license / API state -----------------------------------
	local function refreshTop()
		local L = S.License.State
		planPill.Label.Text = string.upper(L.plan or "free")
		planPill.Label.TextColor3 = L.plan == "premium" and C.Accent or C.TextDim
		local online = S.Api.Online ~= false and L.valid
		statusPill.Label.Text = online and "Conectado" or "Sem conexão"
		statusPill.Label.TextColor3 = online and C.Success or C.Danger
		statusPill.Dot.BackgroundColor3 = online and C.Success or C.Danger
	end
	S.License.Changed:Connect(refreshTop)
	S.Api.StatusChanged:Connect(refreshTop)
	refreshTop()

	-- floating re-open button -------------------------------------------------------
	local fab = U.new("TextButton", { Name = "Reopen", Text = "D", Font = F.Bold, TextSize = 18, TextColor3 = C.Text, Size = UDim2.new(0, 44, 0, 44), Position = UDim2.new(0, 18, 1, -62), BackgroundColor3 = C.Accent, Visible = false }, self.Gui)
	U.corner(fab, 22)
	U.stroke(fab, C.AccentHover, 1, 0.5)
	fab.MouseEnter:Connect(function() U.tween(fab, { BackgroundColor3 = C.AccentHover }) end)
	fab.MouseLeave:Connect(function() U.tween(fab, { BackgroundColor3 = C.Accent }) end)
	fab.Activated:Connect(function() self:Restore() end)
	self.Fab = fab

	buildPages(self.Nav)
	return win
end

function Interface:Minimize()
	if self.Window then
		self.Window.Visible = false
		self.Fab.Visible = true
	end
end

function Interface:Restore()
	if self.Window then
		self.Window.Visible = true
		self.Fab.Visible = false
	end
end

function Interface:ToggleVisible()
	if self.Window.Visible then self:Minimize() else self:Restore() end
end

function Interface:HideMain()
	if self.Window then
		self.Window:Destroy()
		self.Window = nil
	end
	if self.Fab then
		self.Fab:Destroy()
		self.Fab = nil
	end
	self.Nav = nil
end

return Interface

end
function Interface:_viewport()
	local cam = workspace.CurrentCamera
	return cam and cam.ViewportSize or Vector2.new(1280, 720)
end

function Interface:_rescale()
	local vp = self:_viewport()
	local base = math.min(vp.X / (Config.WindowSize[1] + 40), vp.Y / (Config.WindowSize[2] + 60), 1)
	local s = math.max(base, Config.MinScale) * (self.settings:Get("uiScale") or 1)
	for _, sc in ipairs(self.scales) do
		sc.Scale = s
	end
end

function Interface:_addScale(frame)
	local sc = self.U.new("UIScale", { Scale = 1 }, frame)
	table.insert(self.scales, sc)
	self:_rescale()
	return sc
end

function Interface:CopyToClipboard(text, what)
	if self.caps.Clipboard then
		local ok = pcall(self.caps.Clipboard, text)
		if ok then
			self.Notify:Push("success", (what or "Texto") .. " copiado.")
			return true
		end
	end
	self.Notify:Push("warning", "Sem área de transferência neste executor. Selecione e copie manualmente: " .. text)
	return false
end

-- Modal confirmation ------------------------------------------------------------
function Interface:Confirm(title, body, okText, onYes, danger)
	local U = self.U
	local overlay = U.frame(self.Gui, { name = "Modal", color = Color3.new(0, 0, 0), transparency = 0.45 })
	overlay.ZIndex = 80
	overlay.Active = true -- swallow clicks behind the dialog
	local card = U.card(overlay, { size = UDim2.new(0, 380, 0, 172), position = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0.5, 0.5), color = C.Elevated })
	card.ZIndex = 81
	self:_addScale(card)
	U.pad(card, 20)
	local t = U.label(card, title, { textSize = Theme.Text.H2, font = F.Bold, size = UDim2.new(1, 0, 0, 22) })
	local b = U.label(card, body, { color = C.TextDim, wrap = true, yalign = Enum.TextYAlignment.Top, position = UDim2.new(0, 0, 0, 32), size = UDim2.new(1, 0, 0, 56) })
	local function close() overlay:Destroy() end
	U.button(card, { text = "Cancelar", variant = "ghost", size = UDim2.new(0, 110, 0, 34), position = UDim2.new(1, -230, 1, 0), anchor = Vector2.new(0, 1), onClick = close })
	U.button(card, { text = okText or "Confirmar", variant = danger and "danger" or "primary", size = UDim2.new(0, 110, 0, 34), position = UDim2.new(1, 0, 1, 0), anchor = Vector2.new(1, 1), onClick = function()
		close()
		if onYes then onYes() end
	end })
	for _, d in ipairs({ t, b }) do d.ZIndex = 82 end
	for _, d in ipairs(card:GetDescendants()) do
		if d:IsA("GuiObject") then d.ZIndex = 82 end
	end
end

-- License gate -------------------------------------------------------------------
-- opts: { portalUrl, blocked = "reason" | nil, message, onSubmit = function(key) -> ok, message }
function Interface:ShowGate(opts)
	local U = self.U
	self:HideGate()
	local card = U.card(self.Gui, { name = "Gate", size = UDim2.new(0, 460, 0, 360), position = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0.5, 0.5), color = C.Bg2, radius = Theme.Radius.Lg })
	self.Gate = card
	self:_addScale(card)
	U.pad(card, 28)
	local logo = U.frame(card, { name = "Logo", size = UDim2.new(0, 36, 0, 36), color = C.Accent, radius = 10 })
	U.label(logo, "D", { font = F.Bold, textSize = 18, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
	U.label(card, "DiploPiano", { font = F.Bold, textSize = Theme.Text.Title, position = UDim2.new(0, 48, 0, -2), size = UDim2.new(1, -48, 0, 28) })
	U.label(card, "Versão " .. Config.Version, { color = C.TextMuted, textSize = Theme.Text.Small, position = UDim2.new(0, 48, 0, 24), size = UDim2.new(1, -48, 0, 14) })
	U.label(card, "Insira sua chave de licença", { font = F.Medium, textSize = Theme.Text.H2, position = UDim2.new(0, 0, 0, 62), size = UDim2.new(1, 0, 0, 22) })

	local input = U.input(card, { placeholder = "DPL-FREE-XXXX-XXXX-...", position = UDim2.new(0, 0, 0, 94), size = UDim2.new(1, 0, 0, 40) })
	local msg = U.label(card, opts.blocked or opts.message or "", { color = opts.blocked and C.Danger or C.TextDim, wrap = true, yalign = Enum.TextYAlignment.Top, position = UDim2.new(0, 0, 0, 142), size = UDim2.new(1, 0, 0, 36) })
	local submit
	local function try()
		if opts.blocked then return end
		local key = string.gsub(input.Box.Text, "%s+", "")
		if #key < 20 then
			msg.Text, msg.TextColor3 = "Cole a chave completa.", C.Warning
			return
		end
		submit.SetLoading(true, "Validando...")
		msg.Text, msg.TextColor3 = "", C.TextDim
		local ok, text = opts.onSubmit(key)
		if card.Parent then
			submit.SetLoading(false)
			if not ok then
				msg.Text, msg.TextColor3 = text or "Falha na validação.", C.Danger
			end
		end
	end
	submit = U.button(card, { text = "Validar licença", variant = "primary", size = UDim2.new(1, 0, 0, 40), position = UDim2.new(0, 0, 0, 184), onClick = try })
	if opts.blocked then submit.SetDisabled(true) end
	input.Box.FocusLost:Connect(function(enter) if enter then try() end end)

	U.label(card, "Ainda não tem uma chave? Gere no portal:", { color = C.TextDim, textSize = Theme.Text.Small, position = UDim2.new(0, 0, 0, 238), size = UDim2.new(1, 0, 0, 16) })
	local url = U.input(card, { text = opts.portalUrl or "", position = UDim2.new(0, 0, 0, 258), size = UDim2.new(1, -108, 0, 32) })
	url.Box.TextEditable = false
	if self.caps.Clipboard then
		U.button(card, { text = "Copiar", variant = "secondary", size = UDim2.new(0, 98, 0, 32), position = UDim2.new(1, 0, 0, 258), anchor = Vector2.new(1, 0), onClick = function()
			self:CopyToClipboard(opts.portalUrl or "", "Link do portal")
		end })
	end
	U.button(card, { text = "×", variant = "ghost", size = UDim2.new(0, 28, 0, 28), position = UDim2.new(1, 14, 0, -14), anchor = Vector2.new(1, 0), textSize = 18, onClick = function()
		if self.OnClose then self.OnClose() end
	end })
	return card
end

function Interface:HideGate()
	if self.Gate then
		self.Gate:Destroy()
		self.Gate = nil
	end
end

-- Main window -----------------------------------------------------------------------
local function statusText(state)
	return ({ stopped = "Parado", loading = "Carregando...", playing = "Reproduzindo", paused = "Pausado" })[state] or state
end

function Interface:BuildMain(S, buildPages)
	local U = self.U
	local W, H = Config.WindowSize[1], Config.WindowSize[2]
	local win = U.frame(self.Gui, { name = "Window", size = UDim2.new(0, W, 0, H), position = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0.5, 0.5), color = C.Bg, radius = Theme.Radius.Lg, stroke = true, clip = true })
	self.Window = win
	local scale = self:_addScale(win)
	win.BackgroundTransparency = 0.12
	scale.Scale = 0.965
	U.tween(win, { BackgroundTransparency = 0 }, 0.22)
	TweenService:Create(scale, TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	-- top bar ----------------------------------------------------------------
	local top = U.frame(win, { name = "TopBar", size = UDim2.new(1, 0, 0, 44), color = C.Bg2 })
	local logo = U.frame(top, { name = "Logo", size = UDim2.new(0, 26, 0, 26), position = UDim2.new(0, 14, 0.5, -13), color = C.Accent, radius = 8 })
	U.label(logo, "D", { font = F.Bold, textSize = 14, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
	U.label(top, "DiploPiano", { font = F.Bold, textSize = 15, position = UDim2.new(0, 48, 0, 0), size = UDim2.new(0, 110, 1, 0) })
	local pills = U.frame(top, { name = "Pills", size = UDim2.new(0, 300, 0, 22), position = UDim2.new(0, 160, 0.5, -11), transparency = 1 })
	U.list(pills, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	local statusPill = U.pill(pills, "Conectado", C.Success, { dot = true, order = 1 })
	local planPill = U.pill(pills, "FREE", C.TextDim, { order = 2 })
	U.frame(top, { name = "Line", size = UDim2.new(1, 0, 0, 1), position = UDim2.new(0, 0, 1, -1), color = C.Border })

	U.button(top, { text = "–", variant = "ghost", size = UDim2.new(0, 30, 0, 28), position = UDim2.new(1, -78, 0.5, -14), textSize = 16, onClick = function() self:Minimize() end })
	U.button(top, { text = "×", variant = "ghost", size = UDim2.new(0, 30, 0, 28), position = UDim2.new(1, -42, 0.5, -14), textSize = 18, onClick = function()
		self:Confirm("Fechar o DiploPiano?", "A música será parada e a interface removida. Você poderá executar o script de novo quando quiser.", "Fechar", function()
			if self.OnClose then self.OnClose() end
		end, true)
	end })

	-- drag (explicit input handling; GuiObject.Draggable is deprecated) -------------
	local dragging, dragStart, startPos = false, nil, nil
	top.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, dragStart, startPos = true, input.Position, win.Position
		end
	end)
	self.cleanup:Connect(UserInputService.InputChanged, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - dragStart
			local vp = self:_viewport()
			local x = math.clamp(startPos.X.Offset + d.X, -vp.X / 2 + 80, vp.X / 2 - 80)
			local y = math.clamp(startPos.Y.Offset + d.Y, -vp.Y / 2 + 40, vp.Y / 2 - 40)
			win.Position = UDim2.new(startPos.X.Scale, x, startPos.Y.Scale, y)
		end
	end)
	self.cleanup:Connect(UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	-- body: sidebar + pages -------------------------------------------------------
	local body = U.frame(win, { name = "Body", size = UDim2.new(1, 0, 1, -44 - 76), position = UDim2.new(0, 0, 0, 44), transparency = 1 })
	local sidebar = U.frame(body, { name = "Sidebar", size = UDim2.new(0, 176, 1, 0), color = C.Bg2 })
	U.pad(sidebar, 10, 12, 10, 10)
	U.list(sidebar, Enum.FillDirection.Vertical, 5)
	U.label(sidebar, "DIPLO  /  STUDIO", { font = F.Bold, textSize = 10, color = C.TextMuted, size = UDim2.new(1, 0, 0, 15), order = -3 })
	U.label(sidebar, "MUSIC HUB", { font = F.Bold, textSize = 16, color = C.Text, size = UDim2.new(1, 0, 0, 24), order = -2 })
	U.frame(sidebar, { name = "SidebarAccent", size = UDim2.new(0, 42, 0, 2), color = C.Accent, radius = 1, order = -1 })
	U.frame(body, { name = "SideLine", size = UDim2.new(0, 1, 1, 0), position = UDim2.new(0, 176, 0, 0), color = C.Border })
	local host = U.frame(body, { name = "Pages", size = UDim2.new(1, -177, 1, 0), position = UDim2.new(0, 177, 0, 0), transparency = 1, clip = true })
	self.Nav = Navigation.new(U, sidebar, host)

	-- player bar --------------------------------------------------------------------
	local bar = U.frame(win, { name = "PlayerBar", size = UDim2.new(1, 0, 0, 76), position = UDim2.new(0, 0, 1, -76), color = C.Bg2 })
	U.frame(bar, { name = "Line", size = UDim2.new(1, 0, 0, 1), color = C.Border })
	local cover = U.frame(bar, { name = "Cover", size = UDim2.new(0, 48, 0, 48), position = UDim2.new(0, 16, 0.5, -24), color = C.Elevated, radius = 8, stroke = true })
	local coverGlyph = U.label(cover, "♪", { textSize = 20, color = C.TextMuted, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
	local title = U.label(bar, "Nada tocando", { font = F.Bold, textSize = 14, truncate = true, position = UDim2.new(0, 76, 0, 18), size = UDim2.new(0, 230, 0, 18) })
	local artist = U.label(bar, "Escolha uma música na biblioteca", { color = C.TextDim, textSize = Theme.Text.Small + 1, truncate = true, position = UDim2.new(0, 76, 0, 38), size = UDim2.new(0, 230, 0, 16) })

	local controls = U.frame(bar, { name = "Controls", size = UDim2.new(0, 220, 0, 38), position = UDim2.new(0.5, 0, 0, 10), anchor = Vector2.new(0.5, 0), transparency = 1 })
	U.list(controls, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	local P = S.Player
	local prev = U.button(controls, { text = "|◀", variant = "ghost", size = UDim2.new(0, 38, 0, 34), order = 1, onClick = function() P:Previous() end })
	local play = U.button(controls, { text = "▶", variant = "primary", size = UDim2.new(0, 48, 0, 36), order = 2, radius = 18, onClick = function() P:Toggle() end })
	local stop = U.button(controls, { text = "■", variant = "ghost", size = UDim2.new(0, 38, 0, 34), order = 3, onClick = function() P:Stop() end })
	local nxt = U.button(controls, { text = "▶|", variant = "ghost", size = UDim2.new(0, 38, 0, 34), order = 4, onClick = function() P:Next() end })
	local stateLabel = U.label(bar, "Parado", { color = C.TextMuted, textSize = Theme.Text.Small, xalign = Enum.TextXAlignment.Center, position = UDim2.new(0.5, -110, 0, 52), size = UDim2.new(0, 220, 0, 14) })
	local progress = U.progress(bar, { size = UDim2.new(0, 260, 0, 4), position = UDim2.new(0.5, -130, 0, 56) })
	progress.Track.Visible = false

	U.button(bar, { text = "Abrir player", variant = "ghost", size = UDim2.new(0, 104, 0, 32), position = UDim2.new(1, -16, 0.5, -16), anchor = Vector2.new(1, 0), onClick = function() self.Nav:Go("player") end })

	local function refreshBar()
		local st = P.State
		local caps = P:Capabilities()
		title.Text = st.song and st.song.title or "Nada tocando"
		artist.Text = st.song and (st.song.artist or "Artista desconhecido") or (caps.engine and "Escolha uma música na biblioteca" or "Motor de piano não conectado")
		coverGlyph.Text = st.song and string.upper(string.sub(st.song.title or "?", 1, 1)) or "♪"
		coverGlyph.TextColor3 = st.song and C.Text or C.TextMuted
		play.SetText(st.status == "playing" and "||" or "▶")
		play.SetLoading(st.status == "loading", "...")
		play.SetDisabled(not caps.engine or (st.status == "stopped" and not st.song))
		stop.SetDisabled(st.status == "stopped")
		prev.SetDisabled(not (caps.queue and P.queueIndex > 1))
		nxt.SetDisabled(not (caps.queue and P.queueIndex < #P.queue))
		stateLabel.Text = statusText(st.status)
		local showProgress = st.duration ~= nil and st.position ~= nil
		progress.Track.Visible = showProgress -- only with REAL data from the engine
		stateLabel.Visible = not showProgress
		if showProgress then progress.Set(st.position / st.duration) end
	end
	P.Changed:Connect(refreshBar)
	refreshBar()

	-- top bar status reacts to license / API state -----------------------------------
	local function refreshTop()
		local L = S.License.State
		planPill.Label.Text = string.upper(L.plan or "free")
		planPill.Label.TextColor3 = L.plan == "premium" and C.Accent or C.TextDim
		local online = S.Api.Online ~= false and L.valid
		statusPill.Label.Text = online and "Conectado" or "Sem conexão"
		statusPill.Label.TextColor3 = online and C.Success or C.Danger
		statusPill.Dot.BackgroundColor3 = online and C.Success or C.Danger
	end
	S.License.Changed:Connect(refreshTop)
	S.Api.StatusChanged:Connect(refreshTop)
	refreshTop()

	-- floating re-open button -------------------------------------------------------
	local fab = U.new("TextButton", { Name = "Reopen", Text = "D", Font = F.Bold, TextSize = 18, TextColor3 = C.Text, Size = UDim2.new(0, 44, 0, 44), Position = UDim2.new(0, 18, 1, -62), BackgroundColor3 = C.Accent, Visible = false }, self.Gui)
	U.corner(fab, 22)
	U.stroke(fab, C.AccentHover, 1, 0.5)
	fab.MouseEnter:Connect(function() U.tween(fab, { BackgroundColor3 = C.AccentHover }) end)
	fab.MouseLeave:Connect(function() U.tween(fab, { BackgroundColor3 = C.Accent }) end)
	fab.Activated:Connect(function() self:Restore() end)
	self.Fab = fab

	buildPages(self.Nav)
	return win
end

function Interface:Minimize()
	if self.Window then
		self.Window.Visible = false
		self.Fab.Visible = true
	end
end

function Interface:Restore()
	if self.Window then
		self.Window.Visible = true
		self.Fab.Visible = false
	end
end

function Interface:ToggleVisible()
	if self.Window.Visible then self:Minimize() else self:Restore() end
end

function Interface:HideMain()
	if self.Window then
		self.Window:Destroy()
		self.Window = nil
	end
	if self.Fab then
		self.Fab:Destroy()
		self.Fab = nil
	end
	self.Nav = nil
end

return Interface

end

__mods["Pages"] = function(require)
-- The eight tabs. Each page is built once (lazily) and only shown/hidden afterwards.
-- No data is invented: empty states are shown when the server returns nothing.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Theme = require("Theme")
local RuntimeCapabilities = require("RuntimeCapabilities")

local C, F, R = Theme.Colors, Theme.Fonts, Theme.Radius
local H, V = Enum.FillDirection.Horizontal, Enum.FillDirection.Vertical

local Pages = {}

-- helpers -------------------------------------------------------------------------
local function coverColor(id)
	local sum = 0
	for i = 1, #id do
		sum = (sum + string.byte(id, i) * i) % 360
	end
	return Color3.fromHSV(sum / 360, 0.42, 0.36)
end

local function fmtTime(iso)
	local ok, res = pcall(function()
		return DateTime.fromIsoDate(iso):FormatLocalTime("DD/MM HH:mm", "pt-br")
	end)
	if ok and res then
		return res
	end
	return string.sub(tostring(iso or ""), 1, 16)
end

local function clear(container)
	for _, ch in ipairs(container:GetChildren()) do
		if not ch:IsA("UIListLayout") and not ch:IsA("UIGridLayout") and not ch:IsA("UIPadding") then
			ch:Destroy()
		end
	end
end

local function drawCover(U, parent, song, size, radius)
	local box = U.frame(parent, { name = "Cover", size = size, color = coverColor(song.id or "x"), radius = radius or R.Sm })
	local url = song.cover_url
	-- Roblox can only render rbxassetid/rbxasset images; external https covers are not loadable here.
	if type(url) == "string" and (string.match(url, "^rbxassetid://") or string.match(url, "^rbxasset://")) then
		U.new("ImageLabel", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Image = url, ScaleType = Enum.ScaleType.Crop }, box)
		U.corner(box:FindFirstChildOfClass("ImageLabel"), radius or R.Sm)
	else
		U.label(box, string.upper(string.sub(song.title or "?", 1, 1)), { font = F.Bold, textSize = 22, color = C.Text, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
	end
	return box
end

-- Song list (cards / rows) -------------------------------------------------------
local function buildSongList(U, parent, S, opts)
	opts = opts or {}
	local scroll = U.scroll(parent, { size = opts.size, position = opts.position })
	U.pad(scroll, 0, 0, 8, 12)
	U.list(scroll, V, 10)
	local holder = U.frame(scroll, { name = "Holder", size = UDim2.new(1, 0, 0, 0), autosize = Enum.AutomaticSize.Y, transparency = 1, order = 1 })
	local more = U.frame(scroll, { name = "More", size = UDim2.new(1, 0, 0, 0), autosize = Enum.AutomaticSize.Y, transparency = 1, order = 2 })
	local obj = { mode = opts.mode or "list", items = {}, rows = {} }

	local function paintRow(ref)
		local fav = S.Favorites:IsFav(ref.song.id)
		ref.star.SetText(fav and "★" or "☆")
		ref.star.Instance.TextColor3 = fav and C.Accent or C.TextDim
		local current = S.Player.State.song
		ref.title.TextColor3 = (current and current.id == ref.song.id and S.Player.State.status ~= "stopped") and C.Accent or C.Text
	end
	local function paintAll()
		for _, ref in ipairs(obj.rows) do
			paintRow(ref)
		end
	end
	S.Favorites.Changed:Connect(paintAll)
	S.Player.Changed:Connect(paintAll)

	local function playAt(i)
		S.Player:SetQueue(obj.items, i)
		S.Player:Play(obj.items[i])
	end
	local function toggleFav(song)
		local ok, msg = S.Favorites:Toggle(song)
		if not ok then
			S.Notify:Push("error", tostring(msg))
		end
	end

	function obj.Clear()
		obj.rows = {}
		clear(holder)
		for _, l in ipairs(holder:GetChildren()) do l:Destroy() end
	end

	function obj.ShowLoading()
		obj.Clear()
		U.list(holder, V, 8)
		for i = 1, 6 do
			U.skeleton(holder, UDim2.new(1, 0, 0, 58), i)
		end
		more:ClearAllChildren()
	end

	function obj.ShowMessage(title, sub)
		obj.Clear()
		U.list(holder, V, 8)
		U.empty(holder, title, sub)
		more:ClearAllChildren()
	end

	function obj.Render()
		obj.Clear()
		if obj.mode == "grid" then
			U.new("UIGridLayout", { CellSize = UDim2.new(0, 212, 0, 198), CellPadding = UDim2.new(0, 12, 0, 12), SortOrder = Enum.SortOrder.LayoutOrder }, holder)
		else
			U.list(holder, V, 8)
		end
		for i, song in ipairs(obj.items) do
			local ref = { song = song }
			if obj.mode == "grid" then
				local card = U.card(holder, { name = "SongCard", size = UDim2.new(0, 212, 0, 198), order = i, clip = true, color = C.Surface })
				local stroke = card:FindFirstChildOfClass("UIStroke")
				if stroke then stroke.Color, stroke.Transparency = C.Border, 0.12 end
				local scale = U.new("UIScale", { Scale = 0.94 }, card)
				local cover = drawCover(U, card, song, UDim2.new(1, 0, 0, 104), 0)
				cover.BackgroundTransparency = 0.08
				U.new("UIGradient", { Rotation = 18, Color = ColorSequence.new(coverColor(song.id or song.title or "diplo"), C.Bg2) }, cover)
				local topLine = U.frame(card, { name = "AccentLine", size = UDim2.new(0, 34, 0, 3), position = UDim2.new(0, 12, 0, 110), color = C.Accent, radius = 2 })
				ref.title = U.label(card, song.title, { font = F.Bold, textSize = 13, truncate = true, position = UDim2.new(0, 12, 0, 120), size = UDim2.new(1, -24, 0, 18) })
				U.label(card, song.artist or "Artista desconhecido", { color = C.TextDim, textSize = Theme.Text.Small + 1, truncate = true, position = UDim2.new(0, 12, 0, 140), size = UDim2.new(1, -24, 0, 15) })
				local meta = song.bpm and ("BPM " .. tostring(song.bpm)) or (song.category or song.meta or "PIANO TRACK")
				U.label(card, string.upper(tostring(meta)), { color = C.TextMuted, textSize = 9, font = F.Medium, truncate = true, position = UDim2.new(0, 12, 0, 160), size = UDim2.new(1, -24, 0, 12) })
				local origin = song.source or song.source_name or song.origin
				if origin then
					local badge = U.pill(card, string.upper(tostring(origin)), C.Accent, { textColor = C.Accent })
					badge.Frame.Position = UDim2.new(0, 12, 1, -11)
					badge.Frame.AnchorPoint = Vector2.new(0, 1)
				end
				U.button(card, { text = "▶", variant = "primary", size = UDim2.new(0, 42, 0, 30), position = UDim2.new(1, -12, 1, -10), anchor = Vector2.new(1, 1), radius = 10, onClick = function() playAt(i) end })
				ref.star = U.button(card, { text = "☆", variant = "ghost", size = UDim2.new(0, 32, 0, 28), position = UDim2.new(1, -60, 1, -10), anchor = Vector2.new(1, 1), textSize = 16, onClick = function() toggleFav(song) end })
				card.MouseEnter:Connect(function()
					U.tween(scale, { Scale = 1.025 }, 0.16)
					if stroke then U.tween(stroke, { Color = C.Accent, Transparency = 0.04 }, 0.16) end
					U.tween(topLine, { Size = UDim2.new(0, 58, 0, 3) }, 0.16)
				end)
				card.MouseLeave:Connect(function()
					U.tween(scale, { Scale = 1 }, 0.16)
					if stroke then U.tween(stroke, { Color = C.Border, Transparency = 0.12 }, 0.16) end
					U.tween(topLine, { Size = UDim2.new(0, 34, 0, 3) }, 0.16)
				end)
				task.delay(math.min(i * 0.018, 0.24), function()
					if card.Parent then TweenService:Create(scale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play() end
				end)
			else
				local row = U.card(holder, { name = "Song", size = UDim2.new(1, 0, 0, 58), order = i })
				drawCover(U, row, song, UDim2.new(0, 42, 0, 42), R.Sm).Position = UDim2.new(0, 8, 0.5, -21)
				ref.title = U.label(row, song.title, { font = F.Medium, truncate = true, position = UDim2.new(0, 60, 0, 10), size = UDim2.new(1, -330, 0, 18) })
				U.label(row, song.artist or "Artista desconhecido", { color = C.TextDim, textSize = Theme.Text.Small + 1, truncate = true, position = UDim2.new(0, 60, 0, 30), size = UDim2.new(1, -330, 0, 16) })
				local meta = song.meta or song.category
				if meta then
					U.label(row, meta, { color = C.TextMuted, textSize = Theme.Text.Small, xalign = Enum.TextXAlignment.Right, position = UDim2.new(1, -250, 0, 0), size = UDim2.new(0, 110, 1, 0), truncate = true })
				end
				ref.star = U.button(row, { text = "☆", variant = "ghost", size = UDim2.new(0, 34, 0, 30), position = UDim2.new(1, -136, 0.5, -15), textSize = 16, onClick = function() toggleFav(song) end })
				U.button(row, { text = "Tocar", variant = "primary", size = UDim2.new(0, 74, 0, 30), position = UDim2.new(1, -86, 0.5, -15), onClick = function() playAt(i) end })
			end
			table.insert(obj.rows, ref)
			paintRow(ref)
		end
	end

	function obj.SetItems(items)
		obj.items = items
		obj.Render()
	end

	function obj.SetMode(mode)
		obj.mode = mode
		if #obj.items > 0 then
			obj.Render()
		end
	end

	function obj.SetMore(can, onMore)
		more:ClearAllChildren()
		if can then
			local b
			b = U.button(more, { text = "Carregar mais", variant = "secondary", size = UDim2.new(1, 0, 0, 36), onClick = function()
				b.SetLoading(true, "Carregando...")
				onMore()
			end })
		end
	end
	return obj
end

-- Library / Community browser ----------------------------------------------------
local function songBrowser(U, parent, S, cfg)
	local root = U.frame(parent, { name = "Browser", transparency = 1 })
	U.pad(root, 20, 18, 12, 0)
	local eyebrow = U.pill(root, "DIPLO  /  MUSIC DISCOVERY", C.Accent, { dot = true, textColor = C.Accent })
	eyebrow.Frame.Position = UDim2.new(0, 0, 0, 0)
	U.label(root, cfg.title, { font = F.Bold, textSize = 24, size = UDim2.new(1, 0, 0, 30), position = UDim2.new(0, 0, 0, 26) })
	U.label(root, cfg.subtitle, { color = C.TextDim, position = UDim2.new(0, 0, 0, 57), size = UDim2.new(1, 0, 0, 18) })
	local headerAccent = U.frame(root, { name = "HeaderAccent", size = UDim2.new(0, 3, 0, 64), position = UDim2.new(1, -3, 0, 0), color = C.Accent, radius = 2 })

	local st = { q = "", category = nil, page = 1, total = 0, items = {}, token = 0, loaded = false, debounce = 0, cats = "" }
	local list
	local chips = U.new("ScrollingFrame", { Name = "Chips", Size = UDim2.new(1, -8, 0, 30), Position = UDim2.new(0, 0, 0, 132), BackgroundTransparency = 1, ScrollBarThickness = 0, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X }, root)
	U.list(chips, H, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local load
	local function drawChips(cats)
		local key = table.concat(cats, "|") .. "#" .. tostring(st.category)
		if key == st.cats then return end
		st.cats = key
		clear(chips)
		local function chip(label, value, order)
			local active = st.category == value
			U.button(chips, { text = label, variant = active and "primary" or "secondary", size = UDim2.new(0, math.max(64, #label * 8 + 24), 0, 26), order = order, textSize = Theme.Text.Small + 1, radius = 13, onClick = function()
				st.category = value
				load(true)
			end })
		end
		chip("Todas", nil, 0)
		for i, c in ipairs(cats) do chip(c, c, i) end
	end

	load = function(reset)
		if reset then
			st.page, st.items = 1, {}
			list.ShowLoading()
		end
		st.token = st.token + 1
		local my = st.token
		local ok, r = S.Catalog:Search({ q = st.q, category = st.category, catalog = cfg.catalog, page = st.page, page_size = 18, sort = "title" })
		if my ~= st.token then return end
		if not ok then
			list.ShowMessage("Não foi possível carregar a biblioteca", tostring(r))
			S.Notify:Push("error", tostring(r))
			return
		end
		for _, s in ipairs(r.items) do table.insert(st.items, s) end
		st.total = r.total
		drawChips(r.categories or {})
		if #st.items == 0 then
			if st.q ~= "" or st.category then
				list.ShowMessage("Nenhum resultado", "Tente outro termo ou remova o filtro de categoria.")
			else
				list.ShowMessage("Biblioteca vazia", "Ainda não há músicas neste catálogo. O administrador pode cadastrá-las pelo painel do portal.")
			end
		else
			list.SetItems(st.items)
			list.SetMore(#st.items < st.total, function()
				st.page = st.page + 1
				load(false)
			end)
		end
	end

	local searchInput = U.input(root, { placeholder = "Buscar por nome ou artista...", position = UDim2.new(0, 0, 0, 86), size = UDim2.new(1, -188, 0, 38), onChanged = function(text)
		st.q = string.gsub(text, "^%s*(.-)%s*$", "%1")
		st.debounce = st.debounce + 1
		local my = st.debounce
		task.delay(0.35, function()
			if my == st.debounce and st.loaded then load(true) end
		end)
	end })
	local gridBtn, listBtn
	local function paintMode()
		local m = S.Settings:Get("viewMode")
		gridBtn.Instance.BackgroundColor3 = m == "grid" and C.Accent or C.Elevated
		listBtn.Instance.BackgroundColor3 = m == "list" and C.Accent or C.Elevated
	end
	gridBtn = U.button(root, { text = "Cards", size = UDim2.new(0, 84, 0, 36), position = UDim2.new(1, -176, 0, 86), onClick = function() S.Settings:Set("viewMode", "grid") list.SetMode("grid") paintMode() end })
	listBtn = U.button(root, { text = "Lista", size = UDim2.new(0, 84, 0, 36), position = UDim2.new(1, -88, 0, 86), onClick = function() S.Settings:Set("viewMode", "list") list.SetMode("list") paintMode() end })

	list = buildSongList(U, root, S, { size = UDim2.new(1, 0, 1, -174), position = UDim2.new(0, 0, 0, 174), mode = S.Settings:Get("viewMode") })
	paintMode()
	return {
		Frame = root,
		OnShow = function()
			if not st.loaded then
				st.loaded = true
				load(true)
			end
		end,
		Reload = function() if st.loaded then load(true) end end,
	}
end

-- Pages --------------------------------------------------------------------------------
local function libraryPage(page, S)
	local b = songBrowser(S.U, page, S, { title = "Script Hub", subtitle = "Descubra, organize e toque sua próxima música.", catalog = "official" })
	b.Frame.Size = UDim2.new(1, 0, 1, 0)
	return b
end

local function communityPage(page, S)
	local U = S.U
	local locked = U.frame(page, { name = "Locked", transparency = 1 })
	local card = U.card(locked, { size = UDim2.new(0, 460, 0, 220), position = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0.5, 0.5) })
	U.pill(card, "PREMIUM", C.Accent, { textColor = C.Accent }).Frame.Position = UDim2.new(0.5, -34, 0, 24)
	U.label(card, "Biblioteca da comunidade", { font = F.Bold, textSize = 20, xalign = Enum.TextXAlignment.Center, position = UDim2.new(0, 0, 0, 62), size = UDim2.new(1, 0, 0, 26) })
	U.label(card, "Exclusiva do plano PREMIUM. Seu plano atual não inclui acesso, e o servidor também bloqueia estas músicas.", { color = C.TextDim, wrap = true, xalign = Enum.TextXAlignment.Center, yalign = Enum.TextYAlignment.Top, position = UDim2.new(0.1, 0, 0, 98), size = UDim2.new(0.8, 0, 0, 44) })
	U.button(card, { text = "Copiar link do portal", variant = "primary", size = UDim2.new(0, 190, 0, 36), position = UDim2.new(0.5, -95, 0, 160), onClick = function() S.Interface:CopyToClipboard(S.Api:PortalUrl(), "Link do portal") end })
	local host = U.frame(page, { name = "Community", transparency = 1 })
	local browser = songBrowser(U, host, S, { title = "Comunidade", subtitle = "Músicas enviadas pela comunidade", catalog = "community" })
	local function apply()
		local prem = S.License:IsPremium()
		locked.Visible, host.Visible = not prem, prem
		return prem
	end
	S.License.Changed:Connect(apply)
	return {
		OnShow = function()
			if apply() then browser.OnShow() end -- FREE never sends a community request
		end,
	}
end

local function favoritesPage(page, S)
	local U = S.U
	local root = U.frame(page, { transparency = 1 })
	U.pad(root, 20, 18, 12, 0)
	U.label(root, "Favoritos", { font = F.Bold, textSize = 22, size = UDim2.new(1, 0, 0, 28) })
	local sub = U.label(root, "", { color = C.TextDim, position = UDim2.new(0, 0, 0, 30), size = UDim2.new(1, 0, 0, 18) })
	local list = buildSongList(U, root, S, { size = UDim2.new(1, 0, 1, -64), position = UDim2.new(0, 0, 0, 64), mode = "list" })
	local function render()
		local items = S.Favorites.Items
		sub.Text = S.Favorites.Limit and (#items .. " de " .. S.Favorites.Limit .. " favoritos") or ""
		if #items == 0 then
			list.ShowMessage("Nenhum favorito ainda", "Toque na estrela de uma música na biblioteca para guardá-la aqui.")
		else
			list.SetItems(items)
		end
	end
	local pending = false
	S.Favorites.Changed:Connect(function()
		if page.Visible and S.Favorites.Loaded then render() end
	end)
	return {
		OnShow = function()
			if not S.Favorites.Loaded then list.ShowLoading() S.Favorites:Refresh() end
			render()
		end,
	}
end

local function historyPage(page, S)
	local U = S.U
	local root = U.frame(page, { transparency = 1 })
	U.pad(root, 20, 18, 12, 0)
	U.label(root, "Histórico", { font = F.Bold, textSize = 22, size = UDim2.new(1, 0, 0, 28) })
	local sub = U.label(root, "", { color = C.TextDim, position = UDim2.new(0, 0, 0, 30), size = UDim2.new(1, -170, 0, 18) })
	local clearBtn = U.button(root, { text = "Limpar histórico", variant = "secondary", size = UDim2.new(0, 150, 0, 32), position = UDim2.new(1, -150, 0, 6), onClick = function()
		S.Interface:Confirm("Limpar histórico?", "Todas as entradas do seu histórico serão apagadas no servidor. Esta ação não pode ser desfeita.", "Limpar", function()
			local ok, msg = S.History:Clear()
			S.Notify:Push(ok and "success" or "error", ok and "Histórico limpo." or tostring(msg))
		end, true)
	end })
	local list = buildSongList(U, root, S, { size = UDim2.new(1, 0, 1, -64), position = UDim2.new(0, 0, 0, 64), mode = "list" })
	local function render()
		local items = {}
		for _, h in ipairs(S.History.Items) do
			table.insert(items, { id = h.song_id, title = h.title, artist = h.artist, cover_url = h.cover_url, meta = fmtTime(h.played_at) })
		end
		sub.Text = S.History.Limit and ("Últimas " .. S.History.Limit .. " músicas do seu plano") or ""
		clearBtn.SetDisabled(#items == 0)
		if #items == 0 then
			list.ShowMessage("Sem histórico", "As músicas aparecem aqui depois que você iniciar a reprodução.")
		else
			list.SetItems(items)
		end
	end
	S.History.Changed:Connect(function() if page.Visible then render() end end)
	return {
		OnShow = function()
			if not S.History.Loaded then list.ShowLoading() S.History:Refresh() end
			render()
		end,
	}
end

local function homePage(page, S)
	local U = S.U
	local scroll = U.scroll(page)
	U.pad(scroll, 20, 18, 14, 18)
	U.list(scroll, V, 14)
	local player = Players.LocalPlayer
	U.label(scroll, "Olá, " .. (player and player.DisplayName or "músico"), { color = C.TextDim, size = UDim2.new(1, 0, 0, 18), order = 1 })
	U.label(scroll, "Seu espaço musical", { font = F.Bold, textSize = Theme.Text.Title, size = UDim2.new(1, 0, 0, 32), order = 2 })

	local row = U.frame(scroll, { size = UDim2.new(1, 0, 0, 150), transparency = 1, order = 3 })
	local last = U.card(row, { size = UDim2.new(0.58, -7, 1, 0) })
	U.pad(last, 16)
	U.label(last, "ÚLTIMA MÚSICA", { textSize = Theme.Text.Small, color = C.TextMuted, font = F.Medium, size = UDim2.new(1, 0, 0, 14) })
	local lastTitle = U.label(last, "", { font = F.Bold, textSize = 18, truncate = true, position = UDim2.new(0, 0, 0, 26), size = UDim2.new(1, 0, 0, 24) })
	local lastSub = U.label(last, "", { color = C.TextDim, wrap = true, yalign = Enum.TextYAlignment.Top, position = UDim2.new(0, 0, 0, 52), size = UDim2.new(1, 0, 0, 36) })
	local lastBtn = U.button(last, { text = "Tocar novamente", variant = "primary", size = UDim2.new(0, 150, 0, 34), position = UDim2.new(0, 0, 1, 0), anchor = Vector2.new(0, 1), onClick = function()
		local h = S.History.Items[1]
		if h then S.Player:SetQueue({}, 0) S.Player:Play({ id = h.song_id, title = h.title, artist = h.artist }) end
	end })

	local plan = U.card(row, { size = UDim2.new(0.42, -7, 1, 0), position = UDim2.new(0.58, 7, 0, 0) })
	U.pad(plan, 16)
	U.label(plan, "SEU PLANO", { textSize = Theme.Text.Small, color = C.TextMuted, font = F.Medium, size = UDim2.new(1, 0, 0, 14) })
	local planName = U.label(plan, "", { font = F.Bold, textSize = 18, position = UDim2.new(0, 0, 0, 24), size = UDim2.new(1, 0, 0, 24) })
	local usageText = U.label(plan, "", { color = C.TextDim, position = UDim2.new(0, 0, 0, 56), size = UDim2.new(1, 0, 0, 18) })
	local usageBar = U.progress(plan, { position = UDim2.new(0, 0, 0, 82), size = UDim2.new(1, 0, 0, 6) })
	local expText = U.label(plan, "", { color = C.TextMuted, textSize = Theme.Text.Small, position = UDim2.new(0, 0, 1, -16), size = UDim2.new(1, 0, 0, 16) })

	local actions = U.frame(scroll, { size = UDim2.new(1, 0, 0, 36), transparency = 1, order = 4 })
	U.list(actions, H, 10)
	U.button(actions, { text = "Abrir biblioteca", variant = "primary", size = UDim2.new(0, 150, 0, 36), order = 1, onClick = function() S.Nav:Go("library") end })
	U.button(actions, { text = "Ver favoritos", variant = "secondary", size = UDim2.new(0, 130, 0, 36), order = 2, onClick = function() S.Nav:Go("favorites") end })

	local lists = U.frame(scroll, { size = UDim2.new(1, 0, 0, 236), transparency = 1, order = 5 })
	local function miniCard(x, title)
		local card = U.card(lists, { size = UDim2.new(0.5, -7, 1, 0), position = UDim2.new(x, x == 0 and 0 or 7, 0, 0) })
		U.pad(card, 16, 14, 16, 12)
		U.label(card, title, { font = F.Bold, textSize = Theme.Text.H2 - 1, size = UDim2.new(1, 0, 0, 20) })
		local body = U.frame(card, { size = UDim2.new(1, 0, 1, -28), position = UDim2.new(0, 0, 0, 28), transparency = 1 })
		U.list(body, V, 4)
		return body
	end
	local recentBody = miniCard(0, "Recentes")
	local favBody = miniCard(0.5, "Favoritos recentes")
	local function fill(body, items, emptyText, mapper)
		clear(body)
		if #items == 0 then
			U.label(body, emptyText, { color = C.TextMuted, wrap = true, yalign = Enum.TextYAlignment.Top, size = UDim2.new(1, 0, 0, 40) })
			return
		end
		for i = 1, math.min(5, #items) do
			local s = mapper(items[i])
			local b = U.new("TextButton", { Text = "", Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = C.Elevated, BackgroundTransparency = 1, LayoutOrder = i }, body)
			U.corner(b, 6)
			U.label(b, s.title, { truncate = true, font = F.Medium, position = UDim2.new(0, 8, 0, 0), size = UDim2.new(0.62, -8, 1, 0) })
			U.label(b, s.artist or "", { truncate = true, color = C.TextDim, textSize = Theme.Text.Small + 1, xalign = Enum.TextXAlignment.Right, position = UDim2.new(0.62, 0, 0, 0), size = UDim2.new(0.38, -8, 1, 0) })
			b.MouseEnter:Connect(function() U.tween(b, { BackgroundTransparency = 0 }) end)
			b.MouseLeave:Connect(function() U.tween(b, { BackgroundTransparency = 1 }) end)
			b.Activated:Connect(function() S.Player:SetQueue({}, 0) S.Player:Play(s) end)
		end
	end

	local function refresh()
		local L = S.License.State
		planName.Text = L.plan == "premium" and "PREMIUM" or "FREE"
		planName.TextColor3 = L.plan == "premium" and C.Accent or C.Text
		local u = L.usage
		if u and u.limit then
			usageText.Text = tostring(u.used or 0) .. "/" .. tostring(u.limit) .. " músicas hoje"
			usageBar.Track.Visible = true
			usageBar.Set((u.used or 0) / u.limit)
		else
			usageText.Text = "Sem limite diário de músicas"
			usageBar.Track.Visible = false
		end
		expText.Text = L.expiresAt and ("Licença válida até " .. fmtTime(L.expiresAt)) or "Licença sem data de expiração fixa"
		local h = S.History.Items[1]
		if h then
			lastTitle.Text, lastSub.Text = h.title, (h.artist or "Artista desconhecido") .. "  •  " .. fmtTime(h.played_at)
			lastBtn.SetVisible(true)
		else
			lastTitle.Text = "Nada por aqui ainda"
			lastSub.Text = "Escolha uma música na biblioteca. Sua última execução aparecerá aqui."
			lastBtn.SetVisible(false)
		end
		fill(recentBody, S.History.Items, "Sem músicas recentes.", function(x) return { id = x.song_id, title = x.title, artist = x.artist } end)
		fill(favBody, S.Favorites.Items, "Você ainda não favoritou nenhuma música.", function(x) return x end)
	end
	S.License.Changed:Connect(refresh)
	S.History.Changed:Connect(refresh)
	S.Favorites.Changed:Connect(refresh)
	refresh()
	return {
		OnShow = function()
			if not S.History.Loaded then S.History:Refresh() end
			if not S.Favorites.Loaded then S.Favorites:Refresh() end
		end,
	}
end

-- Expanded player + real-note piano visualisation ----------------------------------------
local WHITE = { "C", "D", "E", "F", "G", "A", "B" }
local BLACK_AFTER = { C = true, D = true, F = true, G = true, A = true }

local function playerPage(page, S)
	local U = S.U
	local P = S.Player
	local root = U.frame(page, { transparency = 1 })
	U.pad(root, 20, 18, 20, 12)
	U.label(root, "Player", { font = F.Bold, textSize = 22, size = UDim2.new(1, 0, 0, 28) })

	local coverHolder = U.frame(root, { name = "CoverHolder", size = UDim2.new(0, 190, 0, 190), position = UDim2.new(0, 0, 0, 44), transparency = 1 })
	local function drawBigCover(song)
		clear(coverHolder)
		if song then
			drawCover(U, coverHolder, song, UDim2.new(1, 0, 1, 0), R.Md)
		else
			local ph = U.frame(coverHolder, { size = UDim2.new(1, 0, 1, 0), color = C.Elevated, radius = R.Md, stroke = true })
			U.label(ph, "♪", { textSize = 54, color = C.TextMuted, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
		end
	end
	drawBigCover(nil)

	local title = U.label(root, "Nada tocando", { font = F.Bold, textSize = 24, truncate = true, position = UDim2.new(0, 214, 0, 52), size = UDim2.new(1, -214, 0, 30) })
	local artist = U.label(root, "", { color = C.TextDim, textSize = 14, truncate = true, position = UDim2.new(0, 214, 0, 84), size = UDim2.new(1, -214, 0, 20) })
	local statePill = U.pill(root, "Parado", C.TextDim, { dot = true })
	statePill.Frame.Position = UDim2.new(0, 214, 0, 114)

	local ctl = U.frame(root, { size = UDim2.new(1, -214, 0, 44), position = UDim2.new(0, 214, 0, 146), transparency = 1 })
	U.list(ctl, H, 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	local prev = U.button(ctl, { text = "|◀", variant = "secondary", size = UDim2.new(0, 46, 0, 40), order = 1, onClick = function() P:Previous() end })
	local play = U.button(ctl, { text = "▶", variant = "primary", size = UDim2.new(0, 64, 0, 40), order = 2, radius = 20, onClick = function() P:Toggle() end })
	local stop = U.button(ctl, { text = "■", variant = "secondary", size = UDim2.new(0, 46, 0, 40), order = 3, onClick = function() P:Stop() end })
	local nxt = U.button(ctl, { text = "▶|", variant = "secondary", size = UDim2.new(0, 46, 0, 40), order = 4, onClick = function() P:Next() end })
	local volDown = U.button(ctl, { text = "Vol −", variant = "ghost", size = UDim2.new(0, 56, 0, 34), order = 5, onClick = function() end })
	local volUp = U.button(ctl, { text = "Vol +", variant = "ghost", size = UDim2.new(0, 56, 0, 34), order = 6, onClick = function() end })
	local volume = 1
	local function setVolume(v)
		volume = math.clamp(v, 0, 1)
		pcall(P.engine.SetVolume, P.engine, volume)
	end
	volDown.Instance.Activated:Connect(function() setVolume(volume - 0.1) end)
	volUp.Instance.Activated:Connect(function() setVolume(volume + 0.1) end)

	local prog = U.progress(root, { position = UDim2.new(0, 214, 0, 202), size = UDim2.new(1, -214, 0, 5) })
	local progLabel = U.label(root, "", { color = C.TextMuted, textSize = Theme.Text.Small, position = UDim2.new(0, 214, 0, 212), size = UDim2.new(1, -214, 0, 14) })

	-- keyboard: C3..B5, highlighted only by notes the engine actually reports
	local kb = U.card(root, { name = "Keys", size = UDim2.new(1, 0, 0, 132), position = UDim2.new(0, 0, 0, 244), color = C.Bg2, clip = true })
	local keys = {}
	local OCT0, NOCT = 3, 3
	local total = NOCT * 7
	local keyArea = U.frame(kb, { size = UDim2.new(1, -16, 1, -34), position = UDim2.new(0, 8, 0, 8), transparency = 1 })
	for i = 0, total - 1 do
		local name, oct = WHITE[(i % 7) + 1], OCT0 + math.floor(i / 7)
		local k = U.frame(keyArea, { name = name .. oct, size = UDim2.new(1 / total, -2, 1, 0), position = UDim2.new(i / total, 1, 0, 0), color = C.Text, radius = 3 })
		keys[name .. oct] = { frame = k, base = C.Text }
		if BLACK_AFTER[name] and i < total - 1 then
			local b = U.frame(keyArea, { name = name .. "#" .. oct, size = UDim2.new(0.6 / total, 0, 0.62, 0), position = UDim2.new((i + 1) / total - 0.3 / total, 0, 0, 0), color = C.Bg, radius = 2, stroke = true })
			b.ZIndex = 3
			keys[name .. "#" .. oct] = { frame = b, base = C.Bg }
		end
	end
	local noteInfo = U.label(kb, "", { color = C.TextDim, textSize = Theme.Text.Small, position = UDim2.new(0, 10, 1, -22), size = UDim2.new(1, -20, 0, 16) })
	local unavailable = U.label(kb, "O motor de piano conectado não informa as notas, então a visualização fica indisponível (nada é simulado).", { color = C.TextMuted, wrap = true, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, -40, 0, 40), position = UDim2.new(0, 20, 0.5, -26) })
	unavailable.ZIndex = 10
	unavailable.BackgroundTransparency = 0.1
	unavailable.BackgroundColor3 = C.Bg2

	P.NoteFired:Connect(function(n)
		local raw = type(n) == "table" and (n.note or n.name or n.key) or n
		local name = tostring(raw)
		noteInfo.Text = "Última nota: " .. name
		local k = keys[name]
		if k then
			k.frame.BackgroundColor3 = C.Accent
			U.tween(k.frame, { BackgroundColor3 = k.base }, 0.35)
		end
	end)

	local function fmtClock(sec)
		sec = math.max(0, math.floor(sec))
		return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
	end
	local function refresh()
		local st, caps = P.State, P:Capabilities()
		title.Text = st.song and st.song.title or "Nada tocando"
		artist.Text = st.song and (st.song.artist or "Artista desconhecido") or (caps.engine and "Escolha uma música na biblioteca" or "Motor de piano não conectado")
		if (st.song and st.song.id) ~= root:GetAttribute("coverId") then
			root:SetAttribute("coverId", st.song and st.song.id or "")
			drawBigCover(st.song)
		end
		local label = ({ stopped = "Parado", loading = "Carregando", playing = "Reproduzindo", paused = "Pausado" })[st.status]
		statePill.Label.Text = label
		local col = st.status == "playing" and C.Success or (st.status == "paused" and C.Warning or C.TextDim)
		statePill.Label.TextColor3, statePill.Dot.BackgroundColor3 = col, col
		play.SetText(st.status == "playing" and "||" or "▶")
		play.SetLoading(st.status == "loading", "...")
		play.SetDisabled(not caps.engine or (st.status == "stopped" and not st.song))
		stop.SetDisabled(st.status == "stopped")
		prev.SetDisabled(not (caps.queue and P.queueIndex > 1))
		nxt.SetDisabled(not (caps.queue and P.queueIndex < #P.queue))
		volDown.SetVisible(caps.volume)
		volUp.SetVisible(caps.volume)
		local hasProg = st.duration ~= nil and st.position ~= nil
		prog.Track.Visible, progLabel.Visible = hasProg, hasProg
		if hasProg then
			prog.Set(st.position / st.duration)
			progLabel.Text = fmtClock(st.position) .. " / " .. fmtClock(st.duration)
		end
		unavailable.Visible = not caps.notes
	end
	P.Changed:Connect(refresh)
	refresh()
	return { OnShow = refresh }
end

local function settingsPage(page, S)
	local U = S.U
	local scroll = U.scroll(page)
	U.pad(scroll, 20, 18, 14, 18)
	U.list(scroll, V, 12)
	U.label(scroll, "Configurações", { font = F.Bold, textSize = 22, size = UDim2.new(1, 0, 0, 28), order = 1 })
	local order = 1
	local function row(title, desc)
		order = order + 1
		local card = U.card(scroll, { size = UDim2.new(1, 0, 0, 64), order = order })
		U.label(card, title, { font = F.Medium, position = UDim2.new(0, 16, 0, 12), size = UDim2.new(1, -150, 0, 18) })
		U.label(card, desc, { color = C.TextDim, textSize = Theme.Text.Small + 1, position = UDim2.new(0, 16, 0, 34), size = UDim2.new(1, -150, 0, 16), truncate = true })
		return card
	end
	local c1 = row("Notificações", "Mostrar avisos rápidos (erros sempre aparecem).")
	U.toggle(c1, { value = S.Settings:Get("notifications"), position = UDim2.new(1, -16, 0.5, -11), anchor = Vector2.new(1, 0), onChanged = function(v) S.Settings:Set("notifications", v) end })
	local c2 = row("Confirmar antes de tocar", "Pede confirmação a cada música iniciada.")
	U.toggle(c2, { value = S.Settings:Get("confirmBeforePlay"), position = UDim2.new(1, -16, 0.5, -11), anchor = Vector2.new(1, 0), onChanged = function(v) S.Settings:Set("confirmBeforePlay", v) end })
	local c3 = row("Tamanho da interface", "Escala adicional sobre o ajuste automático da tela.")
	local scaleBtns = {}
	local function paintScale()
		local cur = S.Settings:Get("uiScale")
		for v, b in pairs(scaleBtns) do b.Instance.BackgroundColor3 = math.abs(cur - v) < 0.01 and C.Accent or C.Elevated end
	end
	for i, v in ipairs({ 0.85, 1, 1.1 }) do
		scaleBtns[v] = U.button(c3, { text = math.floor(v * 100 + 0.5) .. "%", size = UDim2.new(0, 54, 0, 30), position = UDim2.new(1, -16 - (3 - i) * 60, 0.5, -15), anchor = Vector2.new(1, 0), onClick = function() S.Settings:Set("uiScale", v) paintScale() end })
	end
	paintScale()
	local c4 = row("Atalho da janela", "Tecla para minimizar/reabrir: " .. require("config").ToggleKey)
	local c5 = row("Encerrar DiploPiano", "Para a música e remove toda a interface.")
	U.button(c5, { text = "Encerrar", variant = "danger", size = UDim2.new(0, 100, 0, 32), position = UDim2.new(1, -16, 0.5, -16), anchor = Vector2.new(1, 0), onClick = function()
		S.Interface:Confirm("Encerrar o DiploPiano?", "A música será parada e a interface removida.", "Encerrar", function() S.Shutdown() end, true)
	end })
	if not S.Caps.FileIO then
		U.label(scroll, "Seu executor não oferece acesso a arquivos: as preferências valem apenas nesta sessão.", { color = C.TextMuted, textSize = Theme.Text.Small + 1, wrap = true, size = UDim2.new(1, 0, 0, 30), order = 99 })
	end
	return {}
end

local function licensePage(page, S)
	local U = S.U
	local scroll = U.scroll(page)
	U.pad(scroll, 20, 18, 14, 18)
	U.list(scroll, V, 12)
	U.label(scroll, "Licença", { font = F.Bold, textSize = 22, size = UDim2.new(1, 0, 0, 28), order = 1 })

	local card = U.card(scroll, { size = UDim2.new(1, 0, 0, 176), order = 2 })
	U.pad(card, 18)
	local planLabel = U.label(card, "", { font = F.Bold, textSize = 20, size = UDim2.new(1, 0, 0, 26) })
	local lines = {}
	for i = 1, 4 do
		lines[i] = U.label(card, "", { color = C.TextDim, position = UDim2.new(0, 0, 0, 32 + (i - 1) * 22), size = UDim2.new(1, 0, 0, 18) })
	end
	local btns = U.frame(card, { size = UDim2.new(1, 0, 0, 34), position = UDim2.new(0, 0, 1, 0), anchor = Vector2.new(0, 1), transparency = 1 })
	U.list(btns, H, 10)
	local revalidate
	revalidate = U.button(btns, { text = "Revalidar agora", variant = "primary", size = UDim2.new(0, 140, 0, 34), order = 1, onClick = function()
		revalidate.SetLoading(true, "Validando...")
		local ok = S.License:Refresh()
		revalidate.SetLoading(false)
		S.Notify:Push(ok and "success" or "error", ok and "Licença revalidada." or "Não foi possível revalidar agora.")
	end })
	U.button(btns, { text = "Trocar chave", variant = "secondary", size = UDim2.new(0, 120, 0, 34), order = 2, onClick = function()
		S.Interface:Confirm("Trocar a chave?", "A música será parada e você precisará informar uma chave novamente.", "Trocar", function() S.SignOut() end)
	end })
	U.button(btns, { text = "Copiar link do portal", variant = "ghost", size = UDim2.new(0, 160, 0, 34), order = 3, onClick = function() S.Interface:CopyToClipboard(S.Api:PortalUrl(), "Link do portal") end })

	local env = U.card(scroll, { size = UDim2.new(1, 0, 0, 20 + 5 * 22), order = 3 })
	U.pad(env, 18, 14, 18, 14)
	U.label(env, "Ambiente do executor", { font = F.Medium, size = UDim2.new(1, 0, 0, 18) })
	for i, kv in ipairs(RuntimeCapabilities.Summary(S.Caps)) do
		U.label(env, kv[1] .. ": " .. kv[2], { color = C.TextDim, position = UDim2.new(0, 0, 0, 22 + (i - 1) * 20), size = UDim2.new(1, 0, 0, 18) })
	end
	U.label(scroll, "Nota: executores não permitem provar a identidade do jogador pelo cliente. A chave é validada pelo servidor e vinculada ao UserId informado, o que reduz o compartilhamento casual, mas não é autenticação forte.", { color = C.TextMuted, textSize = Theme.Text.Small + 1, wrap = true, yalign = Enum.TextYAlignment.Top, size = UDim2.new(1, 0, 0, 52), order = 4 })

	local function refresh()
		local L = S.License.State
		planLabel.Text = L.plan == "premium" and "Plano PREMIUM" or "Plano FREE"
		planLabel.TextColor3 = L.plan == "premium" and C.Accent or C.Text
		lines[1].Text = "Chave: " .. tostring(L.prefix or "-") .. "-••••  (nunca armazenada neste dispositivo)"
		lines[2].Text = L.expiresAt and ("Validade: " .. fmtTime(L.expiresAt)) or "Validade: sem data de expiração fixa"
		local u = L.usage
		lines[3].Text = (u and u.limit) and ("Uso hoje: " .. tostring(u.used or 0) .. "/" .. tostring(u.limit) .. " músicas") or "Uso hoje: sem limite diário"
		lines[4].Text = "Biblioteca da comunidade: " .. ((L.permissions and L.permissions.community) and "liberada" or "indisponível no seu plano")
	end
	S.License.Changed:Connect(refresh)
	refresh()
	return { OnShow = refresh }
end

function Pages.Register(nav, S)
	local U = S.U
	local function wrap(fn)
		return function(page) return fn(page, S) end
	end
	nav:Register({ id = "home", label = "Início", glyph = "I", build = wrap(homePage) })
	nav:Register({ id = "library", label = "Script Hub", glyph = "D", build = wrap(libraryPage) })
	nav:Register({ id = "community", label = "Comunidade", glyph = "C", badge = "PRO", build = wrap(communityPage) })
	nav:Register({ id = "favorites", label = "Favoritos", glyph = "F", build = wrap(favoritesPage) })
	nav:Register({ id = "history", label = "Histórico", glyph = "H", build = wrap(historyPage) })
	nav:Register({ id = "player", label = "Player", glyph = "P", build = wrap(playerPage) })
	nav:Register({ id = "settings", label = "Configurações", glyph = "S", build = wrap(settingsPage) })
	nav:Register({ id = "license", label = "Licença", glyph = "L", build = wrap(licensePage) })
	S.Nav = nav
end

return Pages

end

__mods["OriginalPiano"] = function(require)
-- ====================================================================================
-- INTEGRATION POINT FOR THE ORIGINAL PIANO SCRIPT  (not present in this repository)
-- ====================================================================================
-- The repository used to build this project contained no piano script, so there is no
-- musical logic here and none was invented. To connect your working piano mechanism:
--
--   1. Keep its note/key logic untouched.
--   2. Wrap it in a table implementing the contract below and return it from Create().
--      (Alternative without rebuilding: before running DiploPianoGUI, execute your piano
--       script so that it sets  getgenv().DiploPianoEngine = <engine table>.)
--   3. Rebuild:  node executor/build.mjs
--
-- CONTRACT (functions are called with the engine as first argument: engine:Fn(...))
--   REQUIRED
--     engine:LoadSong(song) -> true | false, errorMessage
--         song = { id, title, artist, category, payload, payload_format }
--         `payload` is the opaque string stored in the catalog, in the ORIGINAL format of your piano.
--     engine:Play()     start playback of the loaded song; when paused (and no Resume) resume it
--     engine:Stop()     stop playback and release scheduled notes
--   OPTIONAL (the GUI enables the matching controls only if they exist)
--     engine:Pause(), engine:Resume(), engine:Next(), engine:Previous()
--     engine:GetPlaybackState() -> { state = "playing"|"paused"|"stopped"|"finished",
--                                    position = seconds?, duration = seconds? }   (progress bar needs both numbers)
--     engine:SetVolume(v)   v in [0,1]  (volume buttons appear only if present)
--     engine:OnNote(callback) -> connection|function   callback(noteName) e.g. "C4" or "F#3"
--                                    (the piano visualisation only reflects notes reported here)
--     engine:Cleanup()      called on shutdown
-- ====================================================================================
local OriginalPiano = {}

-- Return nil while no original engine is wired in: the GUI then refuses to play (and
-- counts nothing) with a clear message, instead of faking playback.
function OriginalPiano.Create()
	return nil
end

return OriginalPiano

end

__mods["Bootstrap"] = function(require)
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

	showGate(nil)
	return handle
end

return Bootstrap

end

local function __main(require)
-- DiploPianoGUI entry point (executor script). Built into executor/dist/DiploPianoGUI.lua.
local Bootstrap = require("Bootstrap")
local ok, err = pcall(Bootstrap.Run)
if not ok then
	warn("[DiploPiano] falha na inicialização: " .. tostring(err))
end

end
__main(__require)
