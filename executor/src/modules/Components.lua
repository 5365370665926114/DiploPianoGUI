-- Reusable UI primitives built with Instance.new (no Studio assets, no remote libraries).
-- Instance-level events are released automatically when the instance is destroyed.
local TweenService = game:GetService("TweenService")
local Theme = require("Theme")

local C, F, R = Theme.Colors, Theme.Fonts, Theme.Radius

local Components = {}

local BORDERLESS = { Frame = true, TextButton = true, TextLabel = true, TextBox = true, ScrollingFrame = true, ImageLabel = true, ImageButton = true }

function Components.new()
	local U = {}

	function U.tween(inst, props, t)
		local info = TweenInfo.new(t or Theme.Anim.Fast, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local tw = TweenService:Create(inst, info, props)
		tw:Play()
		return tw
	end

	function U.new(class, props, parent)
		local inst = Instance.new(class)
		if BORDERLESS[class] then
			inst.BorderSizePixel = 0
		end
		if class == "TextLabel" or class == "TextButton" or class == "TextBox" then
			inst.Font = F.Regular
			inst.TextSize = Theme.Text.Body
			inst.TextColor3 = C.Text
		end
		if class == "TextLabel" then
			inst.BackgroundTransparency = 1
		end
		if class == "TextButton" then
			inst.AutoButtonColor = false
		end
		for k, v in pairs(props or {}) do
			inst[k] = v
		end
		if parent then
			inst.Parent = parent
		end
		return inst
	end

	function U.corner(inst, r)
		return U.new("UICorner", { CornerRadius = UDim.new(0, r or R.Md) }, inst)
	end

	function U.stroke(inst, color, thickness, transparency)
		return U.new("UIStroke", {
			Color = color or C.Border,
			Thickness = thickness or 1,
			Transparency = transparency or 0,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}, inst)
	end

	function U.pad(inst, l, t, r, b)
		return U.new("UIPadding", {
			PaddingLeft = UDim.new(0, l or 0),
			PaddingTop = UDim.new(0, t or l or 0),
			PaddingRight = UDim.new(0, r or l or 0),
			PaddingBottom = UDim.new(0, b or t or l or 0),
		}, inst)
	end

	function U.list(inst, dir, gap, halign, valign)
		return U.new("UIListLayout", {
			FillDirection = dir or Enum.FillDirection.Vertical,
			Padding = UDim.new(0, gap or 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = halign or Enum.HorizontalAlignment.Left,
			VerticalAlignment = valign or Enum.VerticalAlignment.Top,
		}, inst)
	end

	function U.frame(parent, o)
		o = o or {}
		local f = U.new("Frame", {
			Name = o.name or "Frame",
			Size = o.size or UDim2.new(1, 0, 1, 0),
			Position = o.position or UDim2.new(0, 0, 0, 0),
			AnchorPoint = o.anchor or Vector2.new(0, 0),
			BackgroundColor3 = o.color or C.Surface,
			BackgroundTransparency = o.transparency or 0,
			AutomaticSize = o.autosize or Enum.AutomaticSize.None,
			ClipsDescendants = o.clip or false,
			LayoutOrder = o.order or 0,
			Visible = o.visible ~= false,
		}, parent)
		if o.radius then
			U.corner(f, o.radius)
		end
		if o.stroke then
			U.stroke(f, o.stroke == true and C.Border or o.stroke)
		end
		return f
	end

	function U.label(parent, text, o)
		o = o or {}
		return U.new("TextLabel", {
			Name = o.name or "Label",
			Text = text or "",
			Size = o.size or UDim2.new(1, 0, 0, (o.textSize or Theme.Text.Body) + 4),
			Position = o.position or UDim2.new(0, 0, 0, 0),
			AnchorPoint = o.anchor or Vector2.new(0, 0),
			TextSize = o.textSize or Theme.Text.Body,
			TextColor3 = o.color or C.Text,
			Font = o.font or F.Regular,
			TextXAlignment = o.xalign or Enum.TextXAlignment.Left,
			TextYAlignment = o.yalign or Enum.TextYAlignment.Center,
			TextWrapped = o.wrap or false,
			TextTruncate = o.truncate and Enum.TextTruncate.AtEnd or Enum.TextTruncate.None,
			AutomaticSize = o.autosize or Enum.AutomaticSize.None,
			RichText = false,
			LayoutOrder = o.order or 0,
		}, parent)
	end

	local PALETTE = {
		primary = { bg = C.Accent, hover = C.AccentHover, press = C.AccentPress, text = C.Text },
		secondary = { bg = C.Elevated, hover = C.Border, press = C.Surface, text = C.Text },
		ghost = { bg = C.Surface, hover = C.Elevated, press = C.Bg2, text = C.TextDim },
		danger = { bg = C.Danger, hover = C.Danger, press = C.AccentPress, text = C.Text },
	}

	-- opts: text, variant, size, position, onClick, order, name, textSize, radius
	function U.button(parent, o)
		local pal = PALETTE[o.variant or "secondary"]
		local btn = U.new("TextButton", {
			Name = o.name or "Button",
			Size = o.size or UDim2.new(0, 120, 0, 34),
			Position = o.position or UDim2.new(0, 0, 0, 0),
			AnchorPoint = o.anchor or Vector2.new(0, 0),
			BackgroundColor3 = pal.bg,
			Text = o.text or "",
			TextColor3 = pal.text,
			Font = F.Medium,
			TextSize = o.textSize or Theme.Text.Body,
			LayoutOrder = o.order or 0,
			Visible = o.visible ~= false,
		}, parent)
		U.corner(btn, o.radius or R.Sm)
		local focus = U.stroke(btn, C.Accent, 1, 1)
		local st = { hover = false, down = false, disabled = false, loading = false, text = o.text or "" }
		local api = { Instance = btn }

		local function paint()
			local col = pal.bg
			if st.disabled or st.loading then
				col = C.Elevated
			elseif st.down then
				col = pal.press
			elseif st.hover then
				col = pal.hover
			end
			U.tween(btn, { BackgroundColor3 = col, TextTransparency = (st.disabled and not st.loading) and 0.55 or 0 }, 0.1)
		end
		btn.MouseEnter:Connect(function() st.hover = true paint() end)
		btn.MouseLeave:Connect(function() st.hover, st.down = false, false paint() end)
		btn.MouseButton1Down:Connect(function() st.down = true paint() end)
		btn.MouseButton1Up:Connect(function() st.down = false paint() end)
		btn.SelectionGained:Connect(function() focus.Transparency = 0 end)
		btn.SelectionLost:Connect(function() focus.Transparency = 1 end)
		btn.Activated:Connect(function()
			if st.disabled or st.loading or not o.onClick then
				return
			end
			local ok, err = pcall(o.onClick)
			if not ok then
				warn("[DiploPiano] button error: " .. tostring(err))
			end
		end)

		function api.SetText(t) st.text = t btn.Text = t end
		function api.SetDisabled(b) st.disabled = b and true or false paint() end
		function api.SetLoading(b, text)
			st.loading = b and true or false
			btn.Text = st.loading and (text or "Aguarde...") or st.text
			paint()
		end
		function api.SetVisible(b) btn.Visible = b end
		return api
	end

	-- opts: placeholder, size, position, onChanged, onSubmit, text
	function U.input(parent, o)
		local holder = U.frame(parent, { name = o.name or "Input", size = o.size or UDim2.new(1, 0, 0, 36), position = o.position, color = C.Bg2, radius = R.Sm, order = o.order })
		local stroke = U.stroke(holder, C.Border)
		local box = U.new("TextBox", {
			Name = "Box",
			Size = UDim2.new(1, -20, 1, 0),
			Position = UDim2.new(0, 10, 0, 0),
			BackgroundTransparency = 1,
			Text = o.text or "",
			PlaceholderText = o.placeholder or "",
			PlaceholderColor3 = C.TextMuted,
			TextColor3 = C.Text,
			Font = F.Regular,
			TextSize = Theme.Text.Body,
			TextXAlignment = Enum.TextXAlignment.Left,
			ClearTextOnFocus = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, holder)
		box.Focused:Connect(function() U.tween(stroke, { Color = C.Accent }) end)
		box.FocusLost:Connect(function(enter)
			U.tween(stroke, { Color = C.Border })
			if enter and o.onSubmit then
				o.onSubmit(box.Text)
			end
		end)
		if o.onChanged then
			box:GetPropertyChangedSignal("Text"):Connect(function() o.onChanged(box.Text) end)
		end
		return { Frame = holder, Box = box }
	end

	function U.card(parent, o)
		o = o or {}
		o.color = o.color or C.Surface
		o.radius = o.radius or R.Md
		o.stroke = true
		return U.frame(parent, o)
	end

	function U.scroll(parent, o)
		o = o or {}
		local s = U.new("ScrollingFrame", {
			Name = o.name or "Scroll",
			Size = o.size or UDim2.new(1, 0, 1, 0),
			Position = o.position or UDim2.new(0, 0, 0, 0),
			BackgroundTransparency = 1,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = C.Border,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ElasticBehavior = Enum.ElasticBehavior.Never,
			Visible = o.visible ~= false,
			LayoutOrder = o.order or 0,
		}, parent)
		return s
	end

	function U.progress(parent, o)
		o = o or {}
		local track = U.frame(parent, { name = "Progress", size = o.size or UDim2.new(1, 0, 0, 4), position = o.position, color = C.Elevated, radius = 2, order = o.order })
		local fill = U.frame(track, { name = "Fill", size = UDim2.new(0, 0, 1, 0), color = o.color or C.Accent, radius = 2 })
		return {
			Track = track,
			Set = function(ratio)
				ratio = math.clamp(ratio or 0, 0, 1)
				U.tween(fill, { Size = UDim2.new(ratio, 0, 1, 0) }, 0.2)
			end,
		}
	end

	function U.pill(parent, text, color, o)
		o = o or {}
		local p = U.frame(parent, { name = "Pill", size = UDim2.new(0, 0, 0, 20), autosize = Enum.AutomaticSize.X, color = C.Elevated, radius = 10, order = o.order })
		U.pad(p, 8, 0, 8, 0)
		local dot = o.dot and U.frame(p, { name = "Dot", size = UDim2.new(0, 6, 0, 6), position = UDim2.new(0, 0, 0.5, -3), color = color or C.TextDim, radius = 3 })
		local l = U.label(p, text, { textSize = Theme.Text.Small, color = o.textColor or color or C.TextDim, font = F.Medium, size = UDim2.new(0, 0, 1, 0), autosize = Enum.AutomaticSize.X, position = UDim2.new(0, dot and 12 or 0, 0, 0) })
		return { Frame = p, Label = l, Dot = dot }
	end

	function U.toggle(parent, o)
		local value = o.value and true or false
		local track = U.new("TextButton", {
			Name = "Toggle", Text = "", Size = UDim2.new(0, 40, 0, 22), BackgroundColor3 = value and C.Accent or C.Border,
			Position = o.position or UDim2.new(0, 0, 0, 0), AnchorPoint = o.anchor or Vector2.new(0, 0),
		}, parent)
		U.corner(track, 11)
		local knob = U.frame(track, { name = "Knob", size = UDim2.new(0, 16, 0, 16), position = value and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8), color = C.Text, radius = 8 })
		local function paint()
			U.tween(track, { BackgroundColor3 = value and C.Accent or C.Border })
			U.tween(knob, { Position = value and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8) })
		end
		track.Activated:Connect(function()
			value = not value
			paint()
			if o.onChanged then o.onChanged(value) end
		end)
		return { Instance = track, Set = function(v) value = v and true or false paint() end }
	end

	function U.skeleton(parent, size, order)
		local s = U.frame(parent, { name = "Skeleton", size = size, color = C.Elevated, radius = R.Sm, order = order })
		TweenService:Create(s, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.65 }):Play()
		return s
	end

	function U.empty(parent, title, subtitle, o)
		o = o or {}
		local card = U.card(parent, { name = "Empty", size = UDim2.new(1, 0, 0, o.height or 150), order = o.order })
		U.label(card, title, { textSize = Theme.Text.H2, font = F.Bold, xalign = Enum.TextXAlignment.Center, position = UDim2.new(0, 0, 0.5, -28), size = UDim2.new(1, 0, 0, 22) })
		U.label(card, subtitle or "", { color = C.TextDim, xalign = Enum.TextXAlignment.Center, wrap = true, yalign = Enum.TextYAlignment.Top, position = UDim2.new(0.1, 0, 0.5, -2), size = UDim2.new(0.8, 0, 0, 44) })
		return card
	end

	return U
end

return Components
