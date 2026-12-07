-- Minimal event emitter used for internal state changes (no Roblox dependency).
local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ _h = {} }, Signal)
end

function Signal:Connect(fn)
	local h = { fn = fn, on = true }
	table.insert(self._h, h)
	return {
		Disconnect = function()
			h.on = false
		end,
	}
end

function Signal:Fire(...)
	local list = self._h
	for i = #list, 1, -1 do
		if not list[i].on then
			table.remove(list, i)
		end
	end
	local snapshot = {}
	for i, h in ipairs(list) do
		snapshot[i] = h
	end
	for _, h in ipairs(snapshot) do
		if h.on then
			local ok, err = pcall(h.fn, ...)
			if not ok then
				warn("[DiploPiano] handler error: " .. tostring(err))
			end
		end
	end
end

function Signal:Destroy()
	self._h = {}
end

return Signal
