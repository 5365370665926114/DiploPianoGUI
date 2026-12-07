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
