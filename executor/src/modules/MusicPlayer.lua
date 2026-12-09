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
		bpm = ticket.song.bpm or song.bpm,
		source_url = ticket.song.source_url or song.source_url,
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
