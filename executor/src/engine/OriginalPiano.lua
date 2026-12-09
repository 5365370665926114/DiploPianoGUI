-- TALENTLESS-compatible piano engine.
-- The server converts the author's Lua song files into a strict JSON event list;
-- this client never executes downloaded Lua and never uses loadstring.
local HttpService = game:GetService("HttpService")

local OriginalPiano = {}

local DIGITS = {
	["0"] = "Zero", ["1"] = "One", ["2"] = "Two", ["3"] = "Three", ["4"] = "Four",
	["5"] = "Five", ["6"] = "Six", ["7"] = "Seven", ["8"] = "Eight", ["9"] = "Nine",
}
local SHIFTED = {
	["!"] = "One", ["@"] = "Two", ["#"] = "Three", ["$"] = "Four", ["%"] = "Five",
	["^"] = "Six", ["&"] = "Seven", ["*"] = "Eight", ["("] = "Nine", [")"] = "Zero",
}

local function resolveKey(char)
	if SHIFTED[char] then return Enum.KeyCode[SHIFTED[char]], true end
	if DIGITS[char] then return Enum.KeyCode[DIGITS[char]], false end
	if string.match(char, "^[A-Z]$") then return Enum.KeyCode[char], true end
	if string.match(char, "^[a-z]$") then return Enum.KeyCode[string.upper(char)], false end
	return nil, false
end

function OriginalPiano.Create()
	local ok, virtualInput = pcall(function()
		return game:GetService("VirtualInputManager")
	end)
	if not ok or not virtualInput then
		return nil
	end

	local engine = {
		_loaded = nil,
		_token = 0,
		_paused = false,
		_state = "stopped",
		_startedAt = 0,
		_position = 0,
		_duration = 0,
		_held = {},
		_noteListeners = {},
		_pedal = false,
	}
	local function send(code, down)
		if not code then return end
		pcall(function()
			virtualInput:SendKeyEvent(down, code, false, game)
		end)
	end
	local function hold(code)
		if not code then return end
		local name = code.Name
		engine._held[name] = (engine._held[name] or 0) + 1
		if engine._held[name] == 1 then send(code, true) end
	end
	local function release(code)
		if not code then return end
		local name = code.Name
		local count = engine._held[name] or 0
		if count <= 1 then
			engine._held[name] = nil
			send(code, false)
		else
			engine._held[name] = count - 1
		end
	end
	local function releaseAll()
		for name in pairs(engine._held) do
			local code = Enum.KeyCode[name]
			if code then send(code, false) end
		end
		engine._held = {}
	end
	local function waitSeconds(seconds, token)
		local remaining = math.max(0, seconds)
		while remaining > 0 and token == engine._token do
			if engine._paused then
				task.wait(0.05)
			else
				local step = math.min(0.05, remaining)
				task.wait(step)
				remaining = remaining - step
			end
		end
		return token == engine._token
	end
	local function fireNote(name)
		for _, callback in pairs(engine._noteListeners) do
			pcall(callback, name)
		end
	end
	local function playKeys(keys, seconds, token)
		local ctrl = false
		if string.sub(keys, 1, 5) == "Ctrl+" then
			ctrl = true
			keys = string.sub(keys, 6)
		end
		local pressed = {}
		if ctrl then
			hold(Enum.KeyCode.LeftControl)
			table.insert(pressed, Enum.KeyCode.LeftControl)
		end
		for i = 1, #keys do
			local char = string.sub(keys, i, i)
			local code, shifted = resolveKey(char)
			if code then
				if shifted then
					hold(Enum.KeyCode.LeftShift)
					table.insert(pressed, Enum.KeyCode.LeftShift)
				end
				hold(code)
				table.insert(pressed, code)
				fireNote(char)
			end
		end
		waitSeconds(seconds, token)
		for i = #pressed, 1, -1 do release(pressed[i]) end
	end

	function engine:LoadSong(song)
		if type(song) ~= "table" or song.payload_format ~= "diplo_talentless_v1" or type(song.payload) ~= "string" then
			return false, "Formato de música TALENTLESS incompatível."
		end
		local success, decoded = pcall(HttpService.JSONDecode, HttpService, song.payload)
		if not success or type(decoded) ~= "table" or decoded.version ~= 1 or type(decoded.actions) ~= "table" then
			return false, "Dados da música inválidos."
		end
		local bpm = tonumber(song.bpm or decoded.bpm) or 100
		if bpm < 20 or bpm > 300 or #decoded.actions > 120000 then
			return false, "BPM ou quantidade de notas inválida."
		end
		for _, action in ipairs(decoded.actions) do
			if type(action) ~= "table" or type(action.type) ~= "string" then
				return false, "Evento musical inválido."
			end
		end
		self:Stop()
		self._loaded = { actions = decoded.actions, bpm = bpm, title = song.title }
		self._duration = 0
		for _, action in ipairs(decoded.actions) do
			if action.type == "rest" and type(action.beats) == "number" then
				self._duration = self._duration + (action.beats * 60 / bpm)
			end
		end
		return true
	end

	function engine:Play()
		if not self._loaded then return false, "Nenhuma música carregada." end
		self:Stop()
		self._token = self._token + 1
		local token = self._token
		self._paused = false
		self._state = "playing"
		self._startedAt = os.clock()
		self._position = 0
		task.spawn(function()
			local bpm = self._loaded.bpm
			for _, action in ipairs(self._loaded.actions) do
				if token ~= self._token then break end
				while self._paused and token == self._token do task.wait(0.05) end
				if token ~= self._token then break end
				if action.type == "keypress" then
					local beats = action.beats
					local holdTime = beats == "short" and 0.06 or math.max(0.015, (tonumber(beats) or 0.1) * 60 / bpm * 0.82)
					task.spawn(playKeys, action.keys or "", holdTime, token)
				elseif action.type == "rest" then
					local beats = math.max(0, tonumber(action.beats) or 0)
					local duration = beats * 60 / bpm
					if not waitSeconds(duration, token) then break end
					self._position = math.min(self._duration, self._position + duration)
				elseif action.type == "adjustVelocity" then
					local velocity = math.clamp(tonumber(action.velocity) or 0.64, 0, 1)
					local velocityMap = "58qrupdhl"
					local index = math.clamp(math.floor(velocity * (#velocityMap - 1)) + 1, 1, #velocityMap)
					local code = resolveKey(string.sub(velocityMap, index, index))
					hold(Enum.KeyCode.LeftAlt)
					if code then hold(code) release(code) end
					release(Enum.KeyCode.LeftAlt)
				elseif action.type == "pedalDown" then
					if not self._pedal then hold(Enum.KeyCode.Space) self._pedal = true end
				elseif action.type == "pedalUp" then
					if self._pedal then release(Enum.KeyCode.Space) self._pedal = false end
				elseif action.type == "finishedSong" then
					break
				else
					self:Stop()
					return
				end
			end
			if token == self._token then
				self._state = "finished"
				self._position = self._duration
				if self._pedal then release(Enum.KeyCode.Space) self._pedal = false end
				releaseAll()
			end
		end)
		return true
	end

	function engine:Pause()
		if self._state == "playing" then self._paused = true self._state = "paused" end
	end
	function engine:Resume()
		if self._state == "paused" then self._paused = false self._state = "playing" end
	end
	function engine:Stop()
		self._token = self._token + 1
		self._paused = false
		self._state = "stopped"
		self._position = 0
		if self._pedal then release(Enum.KeyCode.Space) self._pedal = false end
		releaseAll()
	end
	function engine:GetPlaybackState()
		return { state = self._state, position = self._position, duration = self._duration }
	end
	function engine:OnNote(callback)
		local id = tostring(#self._noteListeners + 1) .. ":" .. tostring(os.clock())
		self._noteListeners[id] = callback
		return function() self._noteListeners[id] = nil end
	end
	function engine:Cleanup()
		self:Stop()
		self._noteListeners = {}
	end

	return engine
end

return OriginalPiano
