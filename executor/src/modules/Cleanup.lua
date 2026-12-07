-- Tracks every connection / instance / callback created by DiploPianoGUI so that
-- closing (or re-executing) leaves nothing behind. `Running` is checked by all background loops.
local Cleanup = {}
Cleanup.__index = Cleanup

function Cleanup.new()
	return setmetatable({ items = {}, Running = true }, Cleanup)
end

function Cleanup:Add(obj)
	if obj ~= nil then
		table.insert(self.items, obj)
	end
	return obj
end

-- Connect to a GLOBAL signal (UserInputService, Camera, ...). Instance-level events are released
-- automatically when the instance is destroyed, so they do not need to be tracked.
function Cleanup:Connect(signal, fn)
	local c = signal:Connect(fn)
	self:Add(c)
	return c
end

function Cleanup:Run()
	if not self.Running then
		return
	end
	self.Running = false
	for i = #self.items, 1, -1 do
		local o = self.items[i]
		pcall(function()
			local t = typeof(o)
			if t == "RBXScriptConnection" then
				o:Disconnect()
			elseif t == "Instance" then
				o:Destroy()
			elseif t == "function" then
				o()
			elseif t == "table" then
				if o.Destroy then
					o:Destroy()
				elseif o.Disconnect then
					o:Disconnect()
				elseif o.Cleanup then
					o:Cleanup()
				end
			end
		end)
	end
	self.items = {}
end

return Cleanup
