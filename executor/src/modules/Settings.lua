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
