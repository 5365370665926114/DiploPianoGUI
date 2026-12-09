-- Main window, license gate, persistent player bar, floating re-open button, confirm dialogs.
-- Everything is created at runtime with Instance.new. No Studio objects are required.
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Config = require("config")
local Theme = require("Theme")
local Components = require("Components")
local Notifications = require("Notifications")
local Navigation = require("Navigation")
local RuntimeCapabilities = require("RuntimeCapabilities")

local C, F = Theme.Colors, Theme.Fonts

local Interface = {}
Interface.__index = Interface

function Interface.new(caps, cleanup, settings)
	local self = setmetatable({ caps = caps, cleanup = cleanup, settings = settings, scales = {}, OnClose = nil }, Interface)
	self.U = Components.new()

	local gui = Instance.new("ScreenGui")
	gui.Name = Config.GuiName
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 999
	pcall(function() gui.ResetOnSpawn = false end)
	if not RuntimeCapabilities.Mount(gui, caps) then
		gui:Destroy()
		return nil, "Não foi possível anexar a interface (gethui, CoreGui e PlayerGui falharam)."
	end
	cleanup:Add(gui)
	self.Gui = gui
	self.Notify = Notifications.new(self.U, gui, settings, cleanup)

	local camera = workspace.CurrentCamera
	if camera then
		cleanup:Connect(camera:GetPropertyChangedSignal("ViewportSize"), function() self:_rescale() end)
	end
	cleanup:Add(settings.Changed:Connect(function(key)
		if key == "uiScale" then self:_rescale() end
	end))

	cleanup:Connect(UserInputService.InputBegan, function(input, processed)
		if processed then return end
		local ok, key = pcall(function() return Enum.KeyCode[Config.ToggleKey] end)
		if ok and input.KeyCode == key and self.Window then
			self:ToggleVisible()
		end
	end)
	return self
end

function Interface:_viewport()
	local cam = workspace.CurrentCamera
	return cam and cam.ViewportSize or Vector2.new(1280, 720)
end

function Interface:_rescale()
	local vp = self:_viewport()
	local base = math.min(vp.X / (Config.WindowSize[1] + 40), vp.Y / (Config.WindowSize[2] + 60), 1)
	local s = math.max(base, Config.MinScale) * (self.settings:Get("uiScale") or 1)
	for _, sc in ipairs(self.scales) do
		sc.Scale = s
	end
end

function Interface:_addScale(frame)
	local sc = self.U.new("UIScale", { Scale = 1 }, frame)
	table.insert(self.scales, sc)
	self:_rescale()
	return sc
end

function Interface:CopyToClipboard(text, what)
	if self.caps.Clipboard then
		local ok = pcall(self.caps.Clipboard, text)
		if ok then
			self.Notify:Push("success", (what or "Texto") .. " copiado.")
			return true
		end
	end
	self.Notify:Push("warning", "Sem área de transferência neste executor. Selecione e copie manualmente: " .. text)
	return false
end

-- Modal confirmation ------------------------------------------------------------
function Interface:Confirm(title, body, okText, onYes, danger)
	local U = self.U
	local overlay = U.frame(self.Gui, { name = "Modal", color = Color3.new(0, 0, 0), transparency = 0.45 })
	overlay.ZIndex = 80
	overlay.Active = true -- swallow clicks behind the dialog
	local card = U.card(overlay, { size = UDim2.new(0, 380, 0, 172), position = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0.5, 0.5), color = C.Elevated })
	card.ZIndex = 81
	self:_addScale(card)
	U.pad(card, 20)
	local t = U.label(card, title, { textSize = Theme.Text.H2, font = F.Bold, size = UDim2.new(1, 0, 0, 22) })
	local b = U.label(card, body, { color = C.TextDim, wrap = true, yalign = Enum.TextYAlignment.Top, position = UDim2.new(0, 0, 0, 32), size = UDim2.new(1, 0, 0, 56) })
	local function close() overlay:Destroy() end
	U.button(card, { text = "Cancelar", variant = "ghost", size = UDim2.new(0, 110, 0, 34), position = UDim2.new(1, -230, 1, 0), anchor = Vector2.new(0, 1), onClick = close })
	U.button(card, { text = okText or "Confirmar", variant = danger and "danger" or "primary", size = UDim2.new(0, 110, 0, 34), position = UDim2.new(1, 0, 1, 0), anchor = Vector2.new(1, 1), onClick = function()
		close()
		if onYes then onYes() end
	end })
	for _, d in ipairs({ t, b }) do d.ZIndex = 82 end
	for _, d in ipairs(card:GetDescendants()) do
		if d:IsA("GuiObject") then d.ZIndex = 82 end
	end
end

-- License gate -------------------------------------------------------------------
-- opts: { portalUrl, blocked = "reason" | nil, message, onSubmit = function(key) -> ok, message }
function Interface:ShowGate(opts)
	local U = self.U
	self:HideGate()
	local card = U.card(self.Gui, { name = "Gate", size = UDim2.new(0, 460, 0, 360), position = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0.5, 0.5), color = C.Bg2, radius = Theme.Radius.Lg })
	self.Gate = card
	self:_addScale(card)
	U.pad(card, 28)
	local logo = U.frame(card, { name = "Logo", size = UDim2.new(0, 36, 0, 36), color = C.Accent, radius = 10 })
	U.label(logo, "D", { font = F.Bold, textSize = 18, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
	U.label(card, "DiploPiano", { font = F.Bold, textSize = Theme.Text.Title, position = UDim2.new(0, 48, 0, -2), size = UDim2.new(1, -48, 0, 28) })
	U.label(card, "Versão " .. Config.Version, { color = C.TextMuted, textSize = Theme.Text.Small, position = UDim2.new(0, 48, 0, 24), size = UDim2.new(1, -48, 0, 14) })
	U.label(card, "Insira sua chave de licença", { font = F.Medium, textSize = Theme.Text.H2, position = UDim2.new(0, 0, 0, 62), size = UDim2.new(1, 0, 0, 22) })

	local input = U.input(card, { placeholder = "DPL-FREE-XXXX-XXXX-...", position = UDim2.new(0, 0, 0, 94), size = UDim2.new(1, 0, 0, 40) })
	local msg = U.label(card, opts.blocked or opts.message or "", { color = opts.blocked and C.Danger or C.TextDim, wrap = true, yalign = Enum.TextYAlignment.Top, position = UDim2.new(0, 0, 0, 142), size = UDim2.new(1, 0, 0, 36) })
	local submit
	local function try()
		if opts.blocked then return end
		local key = string.gsub(input.Box.Text, "%s+", "")
		if #key < 20 then
			msg.Text, msg.TextColor3 = "Cole a chave completa.", C.Warning
			return
		end
		submit.SetLoading(true, "Validando...")
		msg.Text, msg.TextColor3 = "", C.TextDim
		local ok, text = opts.onSubmit(key)
		if card.Parent then
			submit.SetLoading(false)
			if not ok then
				msg.Text, msg.TextColor3 = text or "Falha na validação.", C.Danger
			end
		end
	end
	submit = U.button(card, { text = "Validar licença", variant = "primary", size = UDim2.new(1, 0, 0, 40), position = UDim2.new(0, 0, 0, 184), onClick = try })
	if opts.blocked then submit.SetDisabled(true) end
	input.Box.FocusLost:Connect(function(enter) if enter then try() end end)

	U.label(card, "Ainda não tem uma chave? Gere no portal:", { color = C.TextDim, textSize = Theme.Text.Small, position = UDim2.new(0, 0, 0, 238), size = UDim2.new(1, 0, 0, 16) })
	local url = U.input(card, { text = opts.portalUrl or "", position = UDim2.new(0, 0, 0, 258), size = UDim2.new(1, -108, 0, 32) })
	url.Box.TextEditable = false
	if self.caps.Clipboard then
		U.button(card, { text = "Copiar", variant = "secondary", size = UDim2.new(0, 98, 0, 32), position = UDim2.new(1, 0, 0, 258), anchor = Vector2.new(1, 0), onClick = function()
			self:CopyToClipboard(opts.portalUrl or "", "Link do portal")
		end })
	end
	U.button(card, { text = "×", variant = "ghost", size = UDim2.new(0, 28, 0, 28), position = UDim2.new(1, 14, 0, -14), anchor = Vector2.new(1, 0), textSize = 18, onClick = function()
		if self.OnClose then self.OnClose() end
	end })
	return card
end

function Interface:HideGate()
	if self.Gate then
		self.Gate:Destroy()
		self.Gate = nil
	end
end

-- Main window -----------------------------------------------------------------------
local function statusText(state)
	return ({ stopped = "Parado", loading = "Carregando...", playing = "Reproduzindo", paused = "Pausado" })[state] or state
end

function Interface:BuildMain(S, buildPages)
	local U = self.U
	local W, H = Config.WindowSize[1], Config.WindowSize[2]
	local win = U.frame(self.Gui, { name = "Window", size = UDim2.new(0, W, 0, H), position = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0.5, 0.5), color = C.Bg, radius = Theme.Radius.Lg, stroke = true, clip = true })
	self.Window = win
	local scale = self:_addScale(win)
	win.BackgroundTransparency = 0.12
	scale.Scale = 0.965
	U.tween(win, { BackgroundTransparency = 0 }, 0.22)
	TweenService:Create(scale, TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	-- top bar ----------------------------------------------------------------
	local top = U.frame(win, { name = "TopBar", size = UDim2.new(1, 0, 0, 50), color = C.Bg2 })
	U.new("UIGradient", { Rotation = 0, Color = ColorSequence.new(C.Bg2, C.Surface) }, top)
	local logo = U.frame(top, { name = "Logo", size = UDim2.new(0, 26, 0, 26), position = UDim2.new(0, 14, 0.5, -13), color = C.Accent, radius = 8 })
	U.label(logo, "D", { font = F.Bold, textSize = 14, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
	U.label(top, "DiploPiano", { font = F.Bold, textSize = 15, position = UDim2.new(0, 48, 0, 0), size = UDim2.new(0, 110, 1, 0) })
	local pills = U.frame(top, { name = "Pills", size = UDim2.new(0, 300, 0, 22), position = UDim2.new(0, 160, 0.5, -11), transparency = 1 })
	U.list(pills, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	local statusPill = U.pill(pills, "Conectado", C.Success, { dot = true, order = 1 })
	local planPill = U.pill(pills, "FREE", C.TextDim, { order = 2 })
	U.frame(top, { name = "Line", size = UDim2.new(1, 0, 0, 1), position = UDim2.new(0, 0, 1, -1), color = C.Border })

	U.button(top, { text = "–", variant = "ghost", size = UDim2.new(0, 30, 0, 28), position = UDim2.new(1, -78, 0.5, -14), textSize = 16, onClick = function() self:Minimize() end })
	U.button(top, { text = "×", variant = "ghost", size = UDim2.new(0, 30, 0, 28), position = UDim2.new(1, -42, 0.5, -14), textSize = 18, onClick = function()
		self:Confirm("Fechar o DiploPiano?", "A música será parada e a interface removida. Você poderá executar o script de novo quando quiser.", "Fechar", function()
			if self.OnClose then self.OnClose() end
		end, true)
	end })

	-- drag (explicit input handling; GuiObject.Draggable is deprecated) -------------
	local dragging, dragStart, startPos = false, nil, nil
	top.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, dragStart, startPos = true, input.Position, win.Position
		end
	end)
	self.cleanup:Connect(UserInputService.InputChanged, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - dragStart
			local vp = self:_viewport()
			local x = math.clamp(startPos.X.Offset + d.X, -vp.X / 2 + 80, vp.X / 2 - 80)
			local y = math.clamp(startPos.Y.Offset + d.Y, -vp.Y / 2 + 40, vp.Y / 2 - 40)
			win.Position = UDim2.new(startPos.X.Scale, x, startPos.Y.Scale, y)
		end
	end)
	self.cleanup:Connect(UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	-- body: sidebar + pages -------------------------------------------------------
	local body = U.frame(win, { name = "Body", size = UDim2.new(1, 0, 1, -50 - 82), position = UDim2.new(0, 0, 0, 50), transparency = 1 })
	local sidebar = U.frame(body, { name = "Sidebar", size = UDim2.new(0, 190, 1, 0), color = C.Bg2 })
	U.pad(sidebar, 10, 12, 10, 10)
	U.list(sidebar, Enum.FillDirection.Vertical, 5)
	U.label(sidebar, "DIPLO  /  STUDIO", { font = F.Bold, textSize = 10, color = C.TextMuted, size = UDim2.new(1, 0, 0, 15), order = -3 })
	U.label(sidebar, "MUSIC HUB", { font = F.Bold, textSize = 17, color = C.Text, size = UDim2.new(1, 0, 0, 26), order = -2 })
	U.label(sidebar, "NAVEGAÇÃO", { font = F.Medium, textSize = 9, color = C.TextMuted, size = UDim2.new(1, 0, 0, 14), order = 0 })
	U.frame(sidebar, { name = "SidebarAccent", size = UDim2.new(0, 42, 0, 2), color = C.Accent, radius = 1, order = -1 })
	U.frame(body, { name = "SideLine", size = UDim2.new(0, 1, 1, 0), position = UDim2.new(0, 190, 0, 0), color = C.Border })
	local host = U.frame(body, { name = "Pages", size = UDim2.new(1, -191, 1, 0), position = UDim2.new(0, 191, 0, 0), transparency = 1, clip = true })
	self.Nav = Navigation.new(U, sidebar, host)

	-- player bar --------------------------------------------------------------------
	local bar = U.frame(win, { name = "PlayerBar", size = UDim2.new(1, 0, 0, 82), position = UDim2.new(0, 0, 1, -82), color = C.Bg2 })
	U.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(C.Surface, C.Bg2) }, bar)
	U.frame(bar, { name = "Line", size = UDim2.new(1, 0, 0, 1), color = C.Border })
	local cover = U.frame(bar, { name = "Cover", size = UDim2.new(0, 50, 0, 50), position = UDim2.new(0, 16, 0.5, -25), color = C.Elevated, radius = 8, stroke = true })
	local coverGlyph = U.label(cover, "♪", { textSize = 20, color = C.TextMuted, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
	local title = U.label(bar, "Nada tocando", { font = F.Bold, textSize = 14, truncate = true, position = UDim2.new(0, 78, 0, 19), size = UDim2.new(0, 230, 0, 18) })
	local artist = U.label(bar, "Escolha uma música na biblioteca", { color = C.TextDim, textSize = Theme.Text.Small + 1, truncate = true, position = UDim2.new(0, 78, 0, 40), size = UDim2.new(0, 230, 0, 16) })

	local controls = U.frame(bar, { name = "Controls", size = UDim2.new(0, 220, 0, 38), position = UDim2.new(0.5, 0, 0, 10), anchor = Vector2.new(0.5, 0), transparency = 1 })
	U.list(controls, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	local P = S.Player
	local prev = U.button(controls, { text = "|◀", variant = "ghost", size = UDim2.new(0, 38, 0, 34), order = 1, onClick = function() P:Previous() end })
	local play = U.button(controls, { text = "▶", variant = "primary", size = UDim2.new(0, 48, 0, 36), order = 2, radius = 18, onClick = function() P:Toggle() end })
	local stop = U.button(controls, { text = "■", variant = "ghost", size = UDim2.new(0, 38, 0, 34), order = 3, onClick = function() P:Stop() end })
	local nxt = U.button(controls, { text = "▶|", variant = "ghost", size = UDim2.new(0, 38, 0, 34), order = 4, onClick = function() P:Next() end })
	local stateLabel = U.label(bar, "Parado", { color = C.TextMuted, textSize = Theme.Text.Small, xalign = Enum.TextXAlignment.Center, position = UDim2.new(0.5, -110, 0, 52), size = UDim2.new(0, 220, 0, 14) })
	local progress = U.progress(bar, { size = UDim2.new(0, 260, 0, 4), position = UDim2.new(0.5, -130, 0, 62) })
	progress.Track.Visible = false

	U.button(bar, { text = "Abrir player", variant = "ghost", size = UDim2.new(0, 104, 0, 34), position = UDim2.new(1, -16, 0.5, -17), anchor = Vector2.new(1, 0), onClick = function() self.Nav:Go("player") end })

	local function refreshBar()
		local st = P.State
		local caps = P:Capabilities()
		title.Text = st.song and st.song.title or "Nada tocando"
		artist.Text = st.song and (st.song.artist or "Artista desconhecido") or (caps.engine and "Escolha uma música na biblioteca" or "Motor de piano não conectado")
		coverGlyph.Text = st.song and string.upper(string.sub(st.song.title or "?", 1, 1)) or "♪"
		coverGlyph.TextColor3 = st.song and C.Text or C.TextMuted
		play.SetText(st.status == "playing" and "||" or "▶")
		play.SetLoading(st.status == "loading", "...")
		play.SetDisabled(not caps.engine or (st.status == "stopped" and not st.song))
		stop.SetDisabled(st.status == "stopped")
		prev.SetDisabled(not (caps.queue and P.queueIndex > 1))
		nxt.SetDisabled(not (caps.queue and P.queueIndex < #P.queue))
		stateLabel.Text = statusText(st.status)
		local showProgress = st.duration ~= nil and st.position ~= nil
		progress.Track.Visible = showProgress -- only with REAL data from the engine
		stateLabel.Visible = not showProgress
		if showProgress then progress.Set(st.position / st.duration) end
	end
	P.Changed:Connect(refreshBar)
	refreshBar()

	-- top bar status reacts to license / API state -----------------------------------
	local function refreshTop()
		local L = S.License.State
		planPill.Label.Text = string.upper(L.plan or "free")
		planPill.Label.TextColor3 = L.plan == "premium" and C.Accent or C.TextDim
		local online = S.Api.Online ~= false and L.valid
		statusPill.Label.Text = online and "Conectado" or "Sem conexão"
		statusPill.Label.TextColor3 = online and C.Success or C.Danger
		statusPill.Dot.BackgroundColor3 = online and C.Success or C.Danger
	end
	S.License.Changed:Connect(refreshTop)
	S.Api.StatusChanged:Connect(refreshTop)
	refreshTop()

	-- floating re-open button -------------------------------------------------------
	local fab = U.new("TextButton", { Name = "Reopen", Text = "D", Font = F.Bold, TextSize = 18, TextColor3 = C.Text, Size = UDim2.new(0, 44, 0, 44), Position = UDim2.new(0, 18, 1, -62), BackgroundColor3 = C.Accent, Visible = false }, self.Gui)
	U.corner(fab, 22)
	U.stroke(fab, C.AccentHover, 1, 0.5)
	fab.MouseEnter:Connect(function() U.tween(fab, { BackgroundColor3 = C.AccentHover }) end)
	fab.MouseLeave:Connect(function() U.tween(fab, { BackgroundColor3 = C.Accent }) end)
	fab.Activated:Connect(function() self:Restore() end)
	self.Fab = fab

	buildPages(self.Nav)
	return win
end

function Interface:Minimize()
	if self.Window then
		self.Window.Visible = false
		self.Fab.Visible = true
	end
end

function Interface:Restore()
	if self.Window then
		self.Window.Visible = true
		self.Fab.Visible = false
	end
end

function Interface:ToggleVisible()
	if self.Window.Visible then self:Minimize() else self:Restore() end
end

function Interface:HideMain()
	if self.Window then
		self.Window:Destroy()
		self.Window = nil
	end
	if self.Fab then
		self.Fab:Destroy()
		self.Fab = nil
	end
	self.Nav = nil
end

return Interface
