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
	USER_BANNED = "Esta conta foi banida do DiploPiano. Entre em contato com o suporte.",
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
function ApiClient:Ping()
	return self:Call("GET", "/api/license/ping", nil, nil, true)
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
