-- Tab system. Pages are built lazily ONCE and then only shown/hidden, so switching tabs never
-- rebuilds the UI, never restarts music and never creates a second player.
local TweenService = game:GetService("TweenService")
local Theme = require("Theme")
local Signal = require("Signal")
local C, F = Theme.Colors, Theme.Fonts

local Navigation = {}
Navigation.__index = Navigation

function Navigation.new(U, sidebar, pagesHost)
	return setmetatable({ U = U, sidebar = sidebar, host = pagesHost, defs = {}, items = {}, pages = {}, controllers = {}, current = nil, Changed = Signal.new() }, Navigation)
end

-- def: { id, label, glyph, build = function(pageFrame) -> controller|nil, badge }
function Navigation:Register(def)
	local U = self.U
	table.insert(self.defs, def)
	local btn = U.new("TextButton", { Name = "Tab_" .. def.id, Text = "", Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = C.Elevated, BackgroundTransparency = 1, LayoutOrder = #self.defs }, self.sidebar)
	U.corner(btn, 8)
	local chip = U.frame(btn, { name = "Chip", size = UDim2.new(0, 24, 0, 24), position = UDim2.new(0, 8, 0.5, -12), color = C.Elevated, radius = 7 })
	local glyph = U.label(chip, def.glyph, { textSize = 12, font = F.Bold, color = C.TextDim, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
	local activeRail = U.frame(btn, { name = "ActiveRail", size = UDim2.new(0, 3, 0, 18), position = UDim2.new(0, 0, 0.5, -9), color = C.Accent, radius = 2, transparency = 1 })
	local text = U.label(btn, def.label, { color = C.TextDim, font = F.Medium, position = UDim2.new(0, 42, 0, 0), size = UDim2.new(1, -48, 1, 0) })
	local badge
	if def.badge then
		badge = U.pill(btn, def.badge, C.Accent, { textColor = C.Accent })
		badge.Frame.AnchorPoint = Vector2.new(1, 0.5)
		badge.Frame.Position = UDim2.new(1, -8, 0.5, 0)
	end
	btn.MouseEnter:Connect(function()
		if self.current ~= def.id then U.tween(btn, { BackgroundTransparency = 0.6 }) end
	end)
	btn.MouseLeave:Connect(function()
		if self.current ~= def.id then U.tween(btn, { BackgroundTransparency = 1 }) end
	end)
	btn.Activated:Connect(function() self:Go(def.id) end)
	self.items[def.id] = { btn = btn, chip = chip, glyph = glyph, text = text, rail = activeRail }
end

function Navigation:_paint(id, active)
	local it = self.items[id]
	local U = self.U
	U.tween(it.btn, { BackgroundTransparency = active and 0 or 1 })
	U.tween(it.chip, { BackgroundColor3 = active and C.Accent or C.Elevated })
	U.tween(it.glyph, { TextColor3 = active and C.Text or C.TextDim })
	U.tween(it.text, { TextColor3 = active and C.Text or C.TextDim })
	U.tween(it.rail, { BackgroundTransparency = active and 0 or 1, Size = active and UDim2.new(0, 3, 0, 24) or UDim2.new(0, 3, 0, 18) })
end

function Navigation:Go(id)
	local def
	for _, d in ipairs(self.defs) do
		if d.id == id then def = d end
	end
	if not def then return end
	if self.current == id then return end
	if self.current then
		self:_paint(self.current, false)
		local prevCtl = self.controllers[self.current]
		if prevCtl and prevCtl.OnHide then pcall(prevCtl.OnHide) end
		self.pages[self.current].Visible = false
	end
	if not self.pages[id] then
		local page = self.U.frame(self.host, { name = "Page_" .. id, size = UDim2.new(1, 0, 1, 0), transparency = 1 })
		self.pages[id] = page
		local ok, ctl = pcall(def.build, page)
		if not ok then
			warn("[DiploPiano] page '" .. id .. "' failed: " .. tostring(ctl))
			self.U.empty(page, "Não foi possível abrir esta seção", tostring(ctl))
		else
			self.controllers[id] = ctl
		end
	end
	self.current = id
	local activePage = self.pages[id]
	activePage.Visible = true
	activePage.Position = UDim2.new(0, 7, 0, 0)
	TweenService:Create(activePage, TweenInfo.new(0.18, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = UDim2.new(0, 0, 0, 0) }):Play()
	self:_paint(id, true)
	local ctl = self.controllers[id]
	if ctl and ctl.OnShow then
		task.spawn(function() pcall(ctl.OnShow) end)
	end
	self.Changed:Fire(id)
end

return Navigation
