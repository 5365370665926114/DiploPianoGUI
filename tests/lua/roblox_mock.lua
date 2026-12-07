-- Minimal Roblox/executor environment mock used ONLY by tests (runs in a Lua VM via fengari).
-- It validates the bundle's control flow (gate, pages, player integration, cleanup),
-- NOT real rendering. Real executors must still be tested manually (docs/EXECUTOR_COMPATIBILITY.md).
math.clamp = function(x, a, b) return math.max(a, math.min(b, x)) end
function warn(...) WARNINGS[#WARNINGS + 1] = table.concat({ ... }, " ") end
WARNINGS = {}
function typeof(x)
	if type(x) == "table" and rawget(x, "__type") then return rawget(x, "__type") end
	return type(x)
end

local function proxy(path)
	return setmetatable({}, { __index = function(_, k) return proxy(path .. "." .. tostring(k)) end, __tostring = function() return path end })
end
Enum = proxy("Enum")

-- signals ---------------------------------------------------------------------
local function newSignal()
	local s = { handlers = {} }
	function s.Connect(self, fn)
		local c = { fn = fn, connected = true, __type = "RBXScriptConnection" }
		c.Disconnect = function() c.connected = false end
		table.insert(self.handlers, c)
		return c
	end
	function s.Fire(self, ...)
		local copy = {}
		for i, h in ipairs(self.handlers) do copy[i] = h end
		for _, h in ipairs(copy) do if h.connected then h.fn(...) end end
	end
	function s.Count(self)
		local n = 0
		for _, h in ipairs(self.handlers) do if h.connected then n = n + 1 end end
		return n
	end
	return s
end
function MockSignal() return newSignal() end

-- value types --------------------------------------------------------------------
UDim2 = { new = function(xs, xo, ys, yo) return { X = { Scale = xs, Offset = xo }, Y = { Scale = ys, Offset = yo } } end }
UDim = { new = function(s, o) return { Scale = s, Offset = o } end }
local V2mt = {}
V2mt.__sub = function(a, b) return setmetatable({ X = a.X - b.X, Y = a.Y - b.Y }, V2mt) end
Vector2 = { new = function(x, y) return setmetatable({ X = x, Y = y }, V2mt) end }
Color3 = {
	fromHex = function(h) return { hex = h } end,
	new = function(r, g, b) return { r = r, g = g, b = b } end,
	fromHSV = function(h, s, v) return { h = h, s = s, v = v } end,
}
TweenInfo = { new = function() return {} end }
DateTime = { fromIsoDate = function(s) return { FormatLocalTime = function() return "01/01 12:00" end } end }

-- instances -------------------------------------------------------------------------
local EVENTS = {}
for _, n in ipairs({ "MouseEnter", "MouseLeave", "MouseButton1Down", "MouseButton1Up", "Activated", "SelectionGained", "SelectionLost", "InputBegan", "InputEnded", "InputChanged", "Focused", "FocusLost", "Destroying", "AncestryChanged", "Changed" }) do
	EVENTS[n] = true
end
local methods = {}
local function sig(self, key)
	local sigs = rawget(self, "__signals")
	if not sigs[key] then sigs[key] = newSignal() end
	return sigs[key]
end
function methods.GetChildren(self)
	local out = {}
	for i, c in ipairs(rawget(self, "__children")) do out[i] = c end
	return out
end
function methods.GetDescendants(self)
	local out = {}
	local function walk(n)
		for _, c in ipairs(n:GetChildren()) do out[#out + 1] = c walk(c) end
	end
	walk(self)
	return out
end
function methods.FindFirstChild(self, name)
	for _, c in ipairs(rawget(self, "__children")) do if c.Name == name then return c end end
end
function methods.FindFirstChildOfClass(self, cls)
	for _, c in ipairs(rawget(self, "__children")) do if c.ClassName == cls then return c end end
end
function methods.WaitForChild(self, name) return self:FindFirstChild(name) end
function methods.IsA(self, cls)
	local c = self.ClassName
	if c == cls or cls == "Instance" then return true end
	if cls == "GuiObject" then return not c:match("^UI") and c ~= "ScreenGui" and c ~= "Folder" end
	return false
end
function methods.Destroy(self)
	if rawget(self, "__destroyed") then return end
	rawset(self, "__destroyed", true)
	for _, c in ipairs(self:GetChildren()) do c:Destroy() end
	local p = rawget(self, "__parent")
	if p then
		for i, c in ipairs(rawget(p, "__children")) do if c == self then table.remove(rawget(p, "__children"), i) break end end
	end
	rawset(self, "__parent", nil)
	for _, s in pairs(rawget(self, "__signals")) do for _, h in ipairs(s.handlers) do h.connected = false end end
end
function methods.ClearAllChildren(self) for _, c in ipairs(self:GetChildren()) do c:Destroy() end end
function methods.GetPropertyChangedSignal(self, name) return sig(self, "prop:" .. name) end
function methods.SetAttribute(self, k, v) rawget(self, "__attrs")[k] = v end
function methods.GetAttribute(self, k) return rawget(self, "__attrs")[k] end

local Instmt = {}
Instmt.__index = function(self, k)
	if methods[k] then return methods[k] end
	if EVENTS[k] then return sig(self, k) end
	if k == "Parent" then return rawget(self, "__parent") end
	return rawget(self, "__props")[k]
end
Instmt.__newindex = function(self, k, v)
	if k == "Parent" then
		local old = rawget(self, "__parent")
		if old then
			for i, c in ipairs(rawget(old, "__children")) do if c == self then table.remove(rawget(old, "__children"), i) break end end
		end
		rawset(self, "__parent", v)
		if v then table.insert(rawget(v, "__children"), self) end
		return
	end
	rawget(self, "__props")[k] = v
	local sigs = rawget(self, "__signals")
	if sigs["prop:" .. k] then sigs["prop:" .. k]:Fire() end
end
Instance = {
	new = function(class)
		local o = { __type = "Instance", ClassName = class, __props = { Name = class }, __children = {}, __signals = {}, __attrs = {} }
		return setmetatable(o, Instmt)
	end,
}

-- services ------------------------------------------------------------------------------
local PlayerGui = Instance.new("Folder")
PlayerGui.Name = "PlayerGui"
PlayerGui.ClassName = "PlayerGui"
rawset(PlayerGui, "ClassName", "PlayerGui")
LocalPlayer = {
	UserId = 424242, DisplayName = "Tester", Name = "tester",
	FindFirstChildOfClass = function(self, cls) if cls == "PlayerGui" then return PlayerGui end end,
	WaitForChild = function(self, n) return PlayerGui end,
}
CoreGuiMock = Instance.new("Folder")
HUI = Instance.new("Folder")
PlayerGuiMock = PlayerGui

-- JSON ----------------------------------------------------------------------------------------
local json = {}
local function esc(s)
	return '"' .. (s:gsub('[%c"\\]', function(c)
		local m = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
		return m[c] or string.format("\\u%04x", c:byte())
	end)) .. '"'
end
function json.encode(v)
	local t = type(v)
	if t == "nil" then return "null" end
	if t == "boolean" or t == "number" then return tostring(v) end
	if t == "string" then return esc(v) end
	local parts = {}
	if #v > 0 or next(v) == nil then
		for _, x in ipairs(v) do parts[#parts + 1] = json.encode(x) end
		return "[" .. table.concat(parts, ",") .. "]"
	end
	for k, x in pairs(v) do parts[#parts + 1] = esc(tostring(k)) .. ":" .. json.encode(x) end
	return "{" .. table.concat(parts, ",") .. "}"
end
function json.decode(s)
	local pos = 1
	local function skip() pos = s:find("%S", pos) or (#s + 1) end
	local value
	local function str()
		local out = {}
		pos = pos + 1
		while true do
			local c = s:sub(pos, pos)
			if c == "" then error("unterminated string") end
			if c == '"' then pos = pos + 1 break end
			if c == "\\" then
				local n = s:sub(pos + 1, pos + 1)
				local map = { n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" }
				if n == "u" then out[#out + 1] = utf8.char(tonumber(s:sub(pos + 2, pos + 5), 16)) pos = pos + 6
				else out[#out + 1] = map[n] or n pos = pos + 2 end
			else out[#out + 1] = c pos = pos + 1 end
		end
		return table.concat(out)
	end
	function value()
		skip()
		local c = s:sub(pos, pos)
		if c == "{" then
			pos = pos + 1
			local obj = {}
			skip()
			if s:sub(pos, pos) == "}" then pos = pos + 1 return obj end
			while true do
				skip()
				local k = str()
				skip()
				if s:sub(pos, pos) ~= ":" then error("expected :") end
				pos = pos + 1
				obj[k] = value()
				skip()
				local d = s:sub(pos, pos)
				pos = pos + 1
				if d == "}" then return obj elseif d ~= "," then error("bad object") end
			end
		elseif c == "[" then
			pos = pos + 1
			local arr = {}
			skip()
			if s:sub(pos, pos) == "]" then pos = pos + 1 return arr end
			while true do
				arr[#arr + 1] = value()
				skip()
				local d = s:sub(pos, pos)
				pos = pos + 1
				if d == "]" then return arr elseif d ~= "," then error("bad array") end
			end
		elseif c == '"' then return str()
		elseif s:sub(pos, pos + 3) == "true" then pos = pos + 4 return true
		elseif s:sub(pos, pos + 4) == "false" then pos = pos + 5 return false
		elseif s:sub(pos, pos + 3) == "null" then pos = pos + 4 return nil
		end
		local num = s:match("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
		if not num or num == "" then error("bad json") end
		pos = pos + #num
		return tonumber(num)
	end
	return value()
end
MockJson = json

local HttpService = {}
function HttpService:JSONEncode(v) return json.encode(v) end
function HttpService:JSONDecode(s) return json.decode(s) end
function HttpService:UrlEncode(s) return (s:gsub("[^%w%-_%.~]", function(c) return string.format("%%%02X", c:byte()) end)) end
local guidN = 0
function HttpService:GenerateGUID()
	guidN = guidN + 1
	return string.format("%08x-aaaa-bbbb-cccc-%012x", guidN, guidN * 7919)
end

local TweenService = {}
function TweenService:Create(inst, info, props)
	return { Play = function() for k, v in pairs(props) do inst[k] = v end end }
end
UIS = { InputBegan = newSignal(), InputChanged = newSignal(), InputEnded = newSignal() }
Camera = { ViewportSize = Vector2.new(1280, 720), sig = newSignal() }
function Camera:GetPropertyChangedSignal() return self.sig end
workspace = { CurrentCamera = Camera }

local services = {
	Players = { LocalPlayer = LocalPlayer },
	HttpService = HttpService,
	TweenService = TweenService,
	UserInputService = UIS,
}
game = {
	GetService = function(self, name)
		if name == "CoreGui" then return CORE_GUI_OVERRIDE ~= false and CoreGuiMock or error("CoreGui denied") end
		return services[name] or error("no service " .. name)
	end,
}

-- scheduler ------------------------------------------------------------------------------------
local now, queue = 0, {}
THREAD_ERRORS = {}
local function resumeThread(co, ...)
	local ok, req = coroutine.resume(co, ...)
	if not ok then THREAD_ERRORS[#THREAD_ERRORS + 1] = tostring(req) return end
	if coroutine.status(co) ~= "dead" and type(req) == "table" and req.wake then table.insert(queue, { co = co, wake = req.wake }) end
end
task = {}
function task.spawn(f, ...)
	local co = coroutine.create(f)
	resumeThread(co, ...)
	return co
end
function task.wait(t)
	t = t or 0.03
	if coroutine.isyieldable() then coroutine.yield({ wake = now + t }) else now = now + t end
	return t
end
function task.delay(t, f, ...)
	local args = { ... }
	return task.spawn(function() task.wait(t) f(table.unpack(args)) end)
end
function SchedulerStep(dt)
	now = now + dt
	local due, rest = {}, {}
	for _, q in ipairs(queue) do if q.wake <= now then due[#due + 1] = q else rest[#rest + 1] = q end end
	queue = rest
	for _, q in ipairs(due) do resumeThread(q.co) end
end
function PendingThreads() return #queue end
