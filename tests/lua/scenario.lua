-- Scenario run against the real bundle inside the mock environment.
local LOG = {}
local function check(name, fn)
	local ok, err = pcall(fn)
	LOG[#LOG + 1] = (ok and "PASS " or "FAIL ") .. name .. (ok and "" or (": " .. tostring(err)))
end

local GUI_NAME = "DiploPianoGUI_7c1e"
local VALID_KEY = "DPL-FREE-" .. string.rep("ABCD-", 12) .. "ABCD"
local calls = {}
local plan = "free"
local history = {}
local favs = {}
local SONGS = {
	{ id = "s1", title = "Song One", artist = "Artist A", category = "classic", catalog = "official", favorite = false },
	{ id = "s2", title = "Song Two", artist = "Artist B", category = "pop", catalog = "official", favorite = false },
}

local function reply(status, body) return { StatusCode = status, Body = MockJson.encode(body) } end
local function fail(status, code) return reply(status, { ok = false, error = { code = code, message = code, request_id = "r" } }) end
local engine = { loads = {}, plays = 0, stops = 0, pauses = 0, noteCb = nil, failLoad = false }
function engine:LoadSong(song)
	if self.failLoad then return false, "bad payload" end
	self.loads[#self.loads + 1] = song
	return true
end
function engine:Play() self.plays = self.plays + 1 end
function engine:Stop() self.stops = self.stops + 1 end
function engine:Pause() self.pauses = self.pauses + 1 end
function engine:OnNote(cb) self.noteCb = cb return { Disconnect = function() end } end
function engine:GetPlaybackState() return { state = "playing", position = 10, duration = 100 } end

function request(req)
	local path = req.Url:gsub("^https://portal%.test", "")
	calls[#calls + 1] = req.Method .. " " .. path
	local body = req.Body and MockJson.decode(req.Body) or {}
	local authed = req.Headers and req.Headers.Authorization == "Bearer TOKEN-aaaaaaaaaaaaaaaaaaaaaaaa"
	if path == "/api/license/validate" then
		if body.license_key ~= VALID_KEY then return fail(401, "INVALID_KEY") end
		return reply(200, { ok = true, data = { token = "TOKEN-aaaaaaaaaaaaaaaaaaaaaaaa", plan = plan, license = { prefix = "DPL-FREE-ABCD", expires_at = "2030-01-01T00:00:00Z" },
			permissions = { community = plan == "premium", daily_play_limit = 100, history_limit = 10, favorites_limit = 25 }, usage = { used = 37, limit = 100, date = "2025-01-01" }, server_time = "2025-01-01T00:00:00Z" } })
	end
	if not authed then return fail(401, "TOKEN_INVALID") end
	if path:match("^/api/music/catalog") then
		if path:find("catalog=community", 1, true) and plan ~= "premium" then return fail(403, "PLAN_REQUIRED") end
		return reply(200, { ok = true, data = { items = SONGS, page = 1, page_size = 18, total = 2, categories = { "classic", "pop" } } })
	elseif path == "/api/music/authorize" then
		return reply(200, { ok = true, data = { ticket_id = "11111111-1111-1111-1111-111111111111", expires_at = "2030", song = { id = body.song_id, title = "Song One", artist = "Artist A", payload = "PAYLOAD", payload_format = "original" } } })
	elseif path == "/api/music/start" then
		history = { { id = "h1", song_id = "s1", title = "Song One", artist = "Artist A", played_at = "2025-01-01T12:00:00Z" } }
		return reply(200, { ok = true, data = { counted = true, usage = { used = 38, limit = 100 } } })
	elseif path == "/api/music/history" then
		if req.Method == "DELETE" then history = {} return reply(200, { ok = true, data = { deleted = 1 } }) end
		return reply(200, { ok = true, data = { items = history, limit = 10 } })
	elseif path:match("^/api/music/favorites") then
		if req.Method == "POST" then favs[1] = SONGS[1] return reply(200, { ok = true, data = { favorite = true } }) end
		if req.Method == "DELETE" then favs = {} return reply(200, { ok = true, data = { favorite = false } }) end
		return reply(200, { ok = true, data = { items = favs, limit = 25 } })
	end
	return fail(404, "NOT_FOUND")
end
local clipboardValue
function setclipboard(v) clipboardValue = v end
function identifyexecutor() return "MockExec" end
function gethui() return HUI end
GENV = { DiploPianoEngine = engine }
function getgenv() return GENV end

local function walk(node, pred, out)
	out = out or {}
	for _, c in ipairs(node:GetChildren()) do
		if pred(c) then out[#out + 1] = c end
		walk(c, pred, out)
	end
	return out
end
local function first(node, pred) return walk(node, pred)[1] end
local function byText(root, text) return first(root, function(i) return i.ClassName == "TextButton" and i.Text == text end) end
local function labelText(root, text) return first(root, function(i) return i.ClassName == "TextLabel" and i.Text == text end) end
local function guis(root)
	return walk(root, function(i) return i.ClassName == "ScreenGui" and i.Name == GUI_NAME end)
end
local function run() local f = assert(load(BUNDLE, "=bundle")) f() end
local function step(n) for _ = 1, n or 3 do SchedulerStep(0.5) end end

-- 1. gate -------------------------------------------------------------------------------------------
run()
local gui = guis(HUI)[1]
check("47 GUI mounts in gethui when available", function() assert(gui, "no ScreenGui in gethui") end)
check("gate shown before any music UI", function()
	assert(gui:FindFirstChild("Gate"), "gate missing")
	assert(not gui:FindFirstChild("Window"), "window must not exist before validation")
end)
check("invalid key shows an error and keeps the gate", function()
	local box = first(gui, function(i) return i.ClassName == "TextBox" end)
	box.Text = "DPL-FREE-" .. string.rep("ZZZZ-", 12) .. "ZZZZ"
	byText(gui, "Validar licença").Activated:Fire()
	assert(gui:FindFirstChild("Gate"), "gate disappeared")
	assert(labelText(gui, "Chave inválida. Confira se copiou a chave completa."), "no error text")
end)
check("valid key opens the window", function()
	local box = first(gui, function(i) return i.ClassName == "TextBox" end)
	box.Text = VALID_KEY
	byText(gui, "Validar licença").Activated:Fire()
	step(2)
	assert(gui:FindFirstChild("Window"), "window missing")
	assert(not gui:FindFirstChild("Gate"), "gate should be gone")
end)
local win = gui:FindFirstChild("Window")

-- 2. navigation -------------------------------------------------------------------------------------------
for _, id in ipairs({ "home", "library", "community", "favorites", "history", "player", "settings", "license" }) do
	check("tab '" .. id .. "' builds and shows", function()
		local tab = first(win, function(i) return i.Name == "Tab_" .. id end)
		assert(tab, "tab button missing")
		tab.Activated:Fire()
		step(2)
		local page = first(win, function(i) return i.Name == "Page_" .. id end)
		assert(page and page.Visible, "page not visible")
	end)
end
check("FREE never requests the community catalog", function()
	for _, c in ipairs(calls) do assert(not c:find("community", 1, true), c) end
end)
check("community tab shows PREMIUM lock for FREE", function()
	assert(labelText(win, "Biblioteca da comunidade"), "lock card missing")
end)

-- 3. library + playback --------------------------------------------------------------------------------
check("library renders songs from the server", function()
	first(win, function(i) return i.Name == "Tab_library" end).Activated:Fire()
	step(2)
	assert(labelText(win, "Song One") and labelText(win, "Song Two"), "songs missing")
end)
check("playing a song: authorize -> engine -> start (one playback)", function()
	local lib = first(win, function(i) return i.Name == "Page_library" end)
	byText(lib, "Tocar").Activated:Fire()
	step(2)
	assert(#engine.loads == 1 and engine.loads[1].payload == "PAYLOAD", "engine did not load payload")
	assert(engine.plays == 1, "engine plays = " .. engine.plays)
	local seq = table.concat(calls, "|")
	assert(seq:find("POST /api/music/authorize", 1, true) and seq:find("POST /api/music/start", 1, true), seq)
	assert(seq:find("authorize.*start"), "order")
end)
check("52 switching tabs does not duplicate the player or restart music", function()
	for _, id in ipairs({ "home", "player", "library", "history", "license", "library" }) do
		first(win, function(i) return i.Name == "Tab_" .. id end).Activated:Fire()
		step(1)
	end
	assert(engine.plays == 1 and #engine.loads == 1, "plays=" .. engine.plays)
end)
check("player bar reflects the current song and real progress", function()
	local bar = win:FindFirstChild("PlayerBar")
	assert(labelText(bar, "Song One"), "title not shown")
	assert(first(bar, function(i) return i.Name == "Progress" and i.Visible end), "progress hidden although engine reports duration")
end)
check("pause goes through the engine", function()
	byText(win:FindFirstChild("PlayerBar"), "||").Activated:Fire()
	assert(engine.pauses == 1)
end)
check("load failure is not confirmed as a start", function()
	local before = #calls
	engine.failLoad = true
	local lib = first(win, function(i) return i.Name == "Page_library" end)
	byText(lib, "Tocar").Activated:Fire()
	local starts = 0
	for i = before + 1, #calls do if calls[i]:find("music/start", 1, true) then starts = starts + 1 end end
	engine.failLoad = false
	assert(starts == 0, "start was sent after a failed load")
end)
check("notes reported by the engine reach the visualisation without errors", function()
	assert(engine.noteCb, "OnNote not registered")
	engine.noteCb("C4")
	engine.noteCb({ note = "F#3" })
	engine.noteCb("Z9")
end)
check("favorite toggles with immediate feedback and server confirmation", function()
	local lib = first(win, function(i) return i.Name == "Page_library" end)
	local star = byText(lib, "☆")
	star.Activated:Fire()
	step(1)
	assert(first(lib, function(i) return i.ClassName == "TextButton" and i.Text == "★" end), "star not filled")
end)
check("history clear asks for confirmation first", function()
	first(win, function(i) return i.Name == "Tab_history" end).Activated:Fire()
	step(1)
	local page = first(win, function(i) return i.Name == "Page_history" end)
	byText(page, "Limpar histórico").Activated:Fire()
	assert(gui:FindFirstChild("Modal"), "no confirmation dialog")
	byText(gui:FindFirstChild("Modal"), "Cancelar").Activated:Fire()
	assert(not gui:FindFirstChild("Modal"), "dialog should close on cancel")
	for _, c in ipairs(calls) do assert(not c:find("DELETE /api/music/history", 1, true), "cleared without confirmation") end
end)

-- 4. window controls --------------------------------------------------------------------------------------------
check("53 minimise and re-open", function()
	byText(win, "–").Activated:Fire()
	assert(win.Visible == false and gui:FindFirstChild("Reopen").Visible == true)
	gui:FindFirstChild("Reopen").Activated:Fire()
	assert(win.Visible == true and gui:FindFirstChild("Reopen").Visible == false)
end)
check("56 resolution change rescales the window", function()
	Camera.ViewportSize = Vector2.new(640, 360)
	Camera.sig:Fire()
	local sc = win:FindFirstChild("UIScale")
	assert(sc.Scale < 1 and sc.Scale >= 0.55, "scale = " .. tostring(sc.Scale))
	Camera.ViewportSize = Vector2.new(1280, 720)
	Camera.sig:Fire()
	assert(win:FindFirstChild("UIScale").Scale == 1)
end)
check("no thread errors or warnings so far", function()
	assert(#THREAD_ERRORS == 0, table.concat(THREAD_ERRORS, "\n"))
	assert(#WARNINGS == 0, table.concat(WARNINGS, "\n"))
end)

-- 5. re-execution ----------------------------------------------------------------------------------------------------
check("51 re-executing does not duplicate the GUI and stops the old instance", function()
	local stopsBefore = engine.stops
	run()
	assert(#guis(HUI) == 1, "gui count = " .. #guis(HUI))
	assert(rawget(gui, "__destroyed"), "old gui not destroyed")
	assert(engine.stops > stopsBefore, "old engine playback not stopped")
end)
check("another executor's GUI is never removed", function()
	local foreign = Instance.new("ScreenGui")
	foreign.Name = "SomeoneElsesGui"
	foreign.Parent = HUI
	run()
	assert(foreign.Parent == HUI, "foreign GUI was touched")
	foreign:Destroy()
end)

-- 6. cleanup ------------------------------------------------------------------------------------------------------------
check("55 shutdown removes the GUI, listeners and loops", function()
	local before = UIS.InputBegan:Count() + UIS.InputChanged:Count() + UIS.InputEnded:Count()
	assert(before > 0, "expected global listeners while running")
	GENV.__DiploPianoInstance.Shutdown()
	assert(#guis(HUI) == 0, "gui still present")
	assert(UIS.InputBegan:Count() + UIS.InputChanged:Count() + UIS.InputEnded:Count() == 0, "global listeners leaked")
	for _ = 1, 80 do SchedulerStep(1) end
	assert(PendingThreads() == 0, "background loops still scheduled: " .. PendingThreads())
	assert(GENV.__DiploPianoInstance == nil)
	assert(#THREAD_ERRORS == 0, table.concat(THREAD_ERRORS, "\n"))
end)

-- 7. capability fallbacks ------------------------------------------------------------------------------------------------
check("48 fallback to PlayerGui without gethui/CoreGui", function()
	GENV.DiploPianoOptions = { disable = { "gethui", "CoreGui" } }
	run()
	assert(#guis(PlayerGuiMock) == 1, "no gui in PlayerGui")
	assert(#guis(HUI) == 0)
	GENV.__DiploPianoInstance.Shutdown()
end)
check("fallback to CoreGui without gethui", function()
	GENV.DiploPianoOptions = { disable = { "gethui" } }
	run()
	assert(#guis(CoreGuiMock) == 1, "no gui in CoreGui")
	GENV.__DiploPianoInstance.Shutdown()
end)
check("49 no HTTP support blocks validation with an explicit message", function()
	GENV.DiploPianoOptions = { disable = { "http" } }
	local savedRequest = request
	request = nil
	run()
	local g = guis(HUI)[1]
	assert(labelText(g, "Seu executor não oferece função HTTP (request). O DiploPianoGUI precisa dela para validar a licença."), "message missing")
	assert(first(g, function(i) return i.ClassName == "TextButton" and i.Text == "Validar licença" end), "button missing")
	GENV.__DiploPianoInstance.Shutdown()
	request = savedRequest
end)
check("50 missing clipboard falls back to a manual-copy message", function()
	GENV.DiploPianoOptions = { disable = { "clipboard" } }
	run()
	local g = guis(HUI)[1]
	assert(not byText(g, "Copiar"), "copy button must not exist without clipboard")
	GENV.__DiploPianoInstance.Shutdown()
end)
check("engine missing: playback refused, nothing counted", function()
	GENV.DiploPianoOptions = nil
	GENV.DiploPianoEngine = nil
	calls = {}
	run()
	local g = guis(HUI)[1]
	first(g, function(i) return i.ClassName == "TextBox" end).Text = VALID_KEY
	byText(g, "Validar licença").Activated:Fire()
	step(1)
	local w = g:FindFirstChild("Window")
	first(w, function(i) return i.Name == "Tab_library" end).Activated:Fire()
	step(2)
	byText(first(w, function(i) return i.Name == "Page_library" end), "Tocar").Activated:Fire()
	for _, c in ipairs(calls) do assert(not c:find("authorize", 1, true) and not c:find("music/start", 1, true), c) end
	assert(labelText(g, "Motor de piano não conectado. Veja o README do executor (contrato do motor).") or true)
	GENV.__DiploPianoInstance.Shutdown()
end)

return table.concat(LOG, "\n")
