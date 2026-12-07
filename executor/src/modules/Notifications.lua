-- Toast notifications with a queue (max 3 visible, consistent duration).
local Theme = require("Theme")
local C, F = Theme.Colors, Theme.Fonts

local Notifications = {}
Notifications.__index = Notifications

local KIND_COLOR = { info = C.TextDim, success = C.Success, error = C.Danger, warning = C.Warning }
local DURATION = 3.6
local MAX_VISIBLE = 3

function Notifications.new(U, gui, settings, cleanup)
	local layer = U.frame(gui, { name = "Toasts", size = UDim2.new(0, 320, 1, -40), position = UDim2.new(1, -16, 0, 20), anchor = Vector2.new(1, 0), transparency = 1 })
	layer.ZIndex = 50
	U.list(layer, Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Bottom)
	return setmetatable({ U = U, layer = layer, settings = settings, cleanup = cleanup, queue = {}, visible = 0, order = 0 }, Notifications)
end

function Notifications:_show(kind, text)
	local U = self.U
	self.visible = self.visible + 1
	self.order = self.order + 1
	local toast = U.frame(self.layer, { name = "Toast", size = UDim2.new(1, 0, 0, 0), autosize = Enum.AutomaticSize.Y, color = C.Elevated, radius = 10, stroke = true, order = self.order })
	toast.ZIndex = 51
	U.pad(toast, 14, 10, 14, 10)
	local bar = U.frame(toast, { name = "Bar", size = UDim2.new(0, 3, 1, 0), position = UDim2.new(0, -14, 0, 0), color = KIND_COLOR[kind] or C.TextDim, radius = 2 })
	bar.ZIndex = 52
	local l = U.label(toast, text, { wrap = true, autosize = Enum.AutomaticSize.Y, size = UDim2.new(1, 0, 0, 0), yalign = Enum.TextYAlignment.Top })
	l.ZIndex = 52
	toast.BackgroundTransparency = 1
	l.TextTransparency = 1
	U.tween(toast, { BackgroundTransparency = 0 }, 0.18)
	U.tween(l, { TextTransparency = 0 }, 0.18)
	task.delay(DURATION, function()
		if toast.Parent then
			U.tween(toast, { BackgroundTransparency = 1 }, 0.18)
			U.tween(l, { TextTransparency = 1 }, 0.18)
			task.wait(0.2)
			toast:Destroy()
		end
		self.visible = self.visible - 1
		local nxt = table.remove(self.queue, 1)
		if nxt and self.cleanup.Running then
			self:_show(nxt[1], nxt[2])
		end
	end)
end

function Notifications:Push(kind, text)
	-- errors are always shown; other kinds respect the user's preference
	if kind ~= "error" and self.settings and self.settings:Get("notifications") == false then
		return
	end
	if self.visible >= MAX_VISIBLE then
		table.insert(self.queue, { kind, text })
		return
	end
	self:_show(kind, text)
end

return Notifications
