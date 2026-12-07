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
