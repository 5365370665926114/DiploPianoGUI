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
