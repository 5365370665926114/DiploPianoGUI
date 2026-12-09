-- License validation and session lifecycle. When FileIO exists, the last key is saved locally for auto-login.
-- The UserId sent to the server is a *declared* value (consistency check), not proof of identity.
local Players = game:GetService("Players")
local ApiClient = require("ApiClient")
local Signal = require("Signal")

local LicenseManager = {}
LicenseManager.__index = LicenseManager

local FATAL = { LICENSE_REVOKED = true, LICENSE_EXPIRED = true, USER_MISMATCH = true, INVALID_KEY = true, USER_BANNED = true }

function LicenseManager.new(api, cleanup)
	local self = setmetatable({
		api = api,
		cleanup = cleanup,
		caps = api.caps,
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

function LicenseManager:_saveKey(key)
	local io = self.caps and self.caps.FileIO
	if io then pcall(function() io.write("DiploPianoGUI_license.key", key) end) end
end

function LicenseManager:_loadKey()
	local io = self.caps and self.caps.FileIO
	if not io then return nil end
	local ok, key = pcall(function()
		if io.exists("DiploPianoGUI_license.key") then return io.read("DiploPianoGUI_license.key") end
	end)
	if ok and type(key) == "string" and #key >= 20 and #key <= 120 then return key end
	return nil
end

function LicenseManager:_clearSavedKey()
	local io = self.caps and self.caps.FileIO
	if io then pcall(function()
		io.write("DiploPianoGUI_license.key", "")
		if type(delfile) == "function" and isfile("DiploPianoGUI_license.key") then delfile("DiploPianoGUI_license.key") end
	end) end
end

function LicenseManager:TryAutoLogin()
	local key = self:_loadKey()
	if not key then return false, nil end
	local ok, message, err = self:Validate(key)
	if ok then return true end
	if err and FATAL[err.code] then self:_clearSavedKey() end
	return false, message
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
	self:_saveKey(key)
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

-- Re-validates with the saved/in-memory key; server validation remains authoritative.
function LicenseManager:Refresh()
	if not self.key or self.refreshing then
		return false
	end
	self.refreshing = true
	local ok, msg, err = self:Validate(self.key)
	self.refreshing = false
	if not ok and err and FATAL[err.code] then
		self.State.valid = false
		self:_clearSavedKey()
		self.key = nil
		self.api:SetToken(nil)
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
			if self.State.valid then
				local pingOk, pingError = self.api:Ping()
				if not pingOk and pingError and FATAL[pingError.code] then self:Refresh() end
				if self.State.valid and os.clock() > self.deadline - 90 then self:Refresh() end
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
	self:_clearSavedKey()
	self.api:SetToken(nil)
	self.State.valid = false
	self.Changed:Fire(self.State)
end

return LicenseManager
