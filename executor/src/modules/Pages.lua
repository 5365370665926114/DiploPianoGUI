-- The eight tabs. Each page is built once (lazily) and only shown/hidden afterwards.
-- No data is invented: empty states are shown when the server returns nothing.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Theme = require("Theme")
local RuntimeCapabilities = require("RuntimeCapabilities")

local C, F, R = Theme.Colors, Theme.Fonts, Theme.Radius
local H, V = Enum.FillDirection.Horizontal, Enum.FillDirection.Vertical

local Pages = {}

-- helpers -------------------------------------------------------------------------
local function coverColor(id)
	local sum = 0
	for i = 1, #id do
		sum = (sum + string.byte(id, i) * i) % 360
	end
	return Color3.fromHSV(sum / 360, 0.42, 0.36)
end

local function fmtTime(iso)
	local ok, res = pcall(function()
		return DateTime.fromIsoDate(iso):FormatLocalTime("DD/MM HH:mm", "pt-br")
	end)
	if ok and res then
		return res
	end
	return string.sub(tostring(iso or ""), 1, 16)
end

local function clear(container)
	for _, ch in ipairs(container:GetChildren()) do
		if not ch:IsA("UIListLayout") and not ch:IsA("UIGridLayout") and not ch:IsA("UIPadding") then
			ch:Destroy()
		end
	end
end

local function drawCover(U, parent, song, size, radius)
	local box = U.frame(parent, { name = "Cover", size = size, color = coverColor(song.id or "x"), radius = radius or R.Sm })
	local url = song.cover_url
	-- Roblox can only render rbxassetid/rbxasset images; external https covers are not loadable here.
	if type(url) == "string" and (string.match(url, "^rbxassetid://") or string.match(url, "^rbxasset://")) then
		U.new("ImageLabel", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Image = url, ScaleType = Enum.ScaleType.Crop }, box)
		U.corner(box:FindFirstChildOfClass("ImageLabel"), radius or R.Sm)
	else
		U.label(box, string.upper(string.sub(song.title or "?", 1, 1)), { font = F.Bold, textSize = 22, color = C.Text, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
	end
	return box
end

-- Song list (cards / rows) -------------------------------------------------------
local function buildSongList(U, parent, S, opts)
	opts = opts or {}
	local scroll = U.scroll(parent, { size = opts.size, position = opts.position })
	U.pad(scroll, 0, 0, 8, 12)
	U.list(scroll, V, 10)
	local holder = U.frame(scroll, { name = "Holder", size = UDim2.new(1, 0, 0, 0), autosize = Enum.AutomaticSize.Y, transparency = 1, order = 1 })
	local more = U.frame(scroll, { name = "More", size = UDim2.new(1, 0, 0, 0), autosize = Enum.AutomaticSize.Y, transparency = 1, order = 2 })
	local obj = { mode = opts.mode or "list", items = {}, rows = {} }

	local function paintRow(ref)
		local fav = S.Favorites:IsFav(ref.song.id)
		ref.star.SetText(fav and "★" or "☆")
		ref.star.Instance.TextColor3 = fav and C.Accent or C.TextDim
		local current = S.Player.State.song
		ref.title.TextColor3 = (current and current.id == ref.song.id and S.Player.State.status ~= "stopped") and C.Accent or C.Text
	end
	local function paintAll()
		for _, ref in ipairs(obj.rows) do
			paintRow(ref)
		end
	end
	S.Favorites.Changed:Connect(paintAll)
	S.Player.Changed:Connect(paintAll)

	local function playAt(i)
		S.Player:SetQueue(obj.items, i)
		S.Player:Play(obj.items[i])
	end
	local function toggleFav(song)
		local ok, msg = S.Favorites:Toggle(song)
		if not ok then
			S.Notify:Push("error", tostring(msg))
		end
	end

	function obj.Clear()
		obj.rows = {}
		clear(holder)
		for _, l in ipairs(holder:GetChildren()) do l:Destroy() end
	end

	function obj.ShowLoading()
		obj.Clear()
		U.list(holder, V, 8)
		for i = 1, 6 do
			U.skeleton(holder, UDim2.new(1, 0, 0, 58), i)
		end
		more:ClearAllChildren()
	end

	function obj.ShowMessage(title, sub)
		obj.Clear()
		U.list(holder, V, 8)
		U.empty(holder, title, sub)
		more:ClearAllChildren()
	end

	function obj.Render()
		obj.Clear()
		if obj.mode == "grid" then
			U.new("UIGridLayout", { CellSize = UDim2.new(0, 212, 0, 198), CellPadding = UDim2.new(0, 12, 0, 12), SortOrder = Enum.SortOrder.LayoutOrder }, holder)
		else
			U.list(holder, V, 8)
		end
		for i, song in ipairs(obj.items) do
			local ref = { song = song }
			if obj.mode == "grid" then
				local card = U.card(holder, { name = "SongCard", size = UDim2.new(0, 212, 0, 198), order = i, clip = true, color = C.Surface })
				local stroke = card:FindFirstChildOfClass("UIStroke")
				if stroke then stroke.Color, stroke.Transparency = C.Border, 0.12 end
				local scale = U.new("UIScale", { Scale = 0.94 }, card)
				local cover = drawCover(U, card, song, UDim2.new(1, 0, 0, 104), 0)
				cover.BackgroundTransparency = 0.08
				U.new("UIGradient", { Rotation = 18, Color = ColorSequence.new(coverColor(song.id or song.title or "diplo"), C.Bg2) }, cover)
				local topLine = U.frame(card, { name = "AccentLine", size = UDim2.new(0, 34, 0, 3), position = UDim2.new(0, 12, 0, 110), color = C.Accent, radius = 2 })
				ref.title = U.label(card, song.title, { font = F.Bold, textSize = 13, truncate = true, position = UDim2.new(0, 12, 0, 120), size = UDim2.new(1, -24, 0, 18) })
				U.label(card, song.artist or "Artista desconhecido", { color = C.TextDim, textSize = Theme.Text.Small + 1, truncate = true, position = UDim2.new(0, 12, 0, 140), size = UDim2.new(1, -24, 0, 15) })
				local meta = song.bpm and ("BPM " .. tostring(song.bpm)) or (song.category or song.meta or "PIANO TRACK")
				U.label(card, string.upper(tostring(meta)), { color = C.TextMuted, textSize = 9, font = F.Medium, truncate = true, position = UDim2.new(0, 12, 0, 160), size = UDim2.new(1, -24, 0, 12) })
				local origin = song.source or song.source_name or song.origin
				if origin then
					local badge = U.button(card, { text = string.upper(tostring(origin)), variant = "ghost", size = UDim2.new(0, 104, 0, 22), position = UDim2.new(0, 12, 1, -10), anchor = Vector2.new(0, 1), textSize = 9, radius = 10, onClick = function()
						if song.source_url then S.Interface:CopyToClipboard(song.source_url, "Link original TALENTLESS") end
					end })
				end
				U.button(card, { text = "▶", variant = "primary", size = UDim2.new(0, 42, 0, 30), position = UDim2.new(1, -12, 1, -10), anchor = Vector2.new(1, 1), radius = 10, onClick = function() playAt(i) end })
				ref.star = U.button(card, { text = "☆", variant = "ghost", size = UDim2.new(0, 32, 0, 28), position = UDim2.new(1, -60, 1, -10), anchor = Vector2.new(1, 1), textSize = 16, onClick = function() toggleFav(song) end })
				card.MouseEnter:Connect(function()
					U.tween(scale, { Scale = 1.025 }, 0.16)
					if stroke then U.tween(stroke, { Color = C.Accent, Transparency = 0.04 }, 0.16) end
					U.tween(topLine, { Size = UDim2.new(0, 58, 0, 3) }, 0.16)
				end)
				card.MouseLeave:Connect(function()
					U.tween(scale, { Scale = 1 }, 0.16)
					if stroke then U.tween(stroke, { Color = C.Border, Transparency = 0.12 }, 0.16) end
					U.tween(topLine, { Size = UDim2.new(0, 34, 0, 3) }, 0.16)
				end)
				task.delay(math.min(i * 0.018, 0.24), function()
					if card.Parent then TweenService:Create(scale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play() end
				end)
			else
				local row = U.card(holder, { name = "Song", size = UDim2.new(1, 0, 0, 58), order = i })
				drawCover(U, row, song, UDim2.new(0, 42, 0, 42), R.Sm).Position = UDim2.new(0, 8, 0.5, -21)
				ref.title = U.label(row, song.title, { font = F.Medium, truncate = true, position = UDim2.new(0, 60, 0, 10), size = UDim2.new(1, -330, 0, 18) })
				U.label(row, song.artist or "Artista desconhecido", { color = C.TextDim, textSize = Theme.Text.Small + 1, truncate = true, position = UDim2.new(0, 60, 0, 30), size = UDim2.new(1, -330, 0, 16) })
				local meta = song.bpm and ("BPM " .. tostring(song.bpm)) or song.meta or song.category
				if song.source then meta = (meta and (meta .. " • ") or "") .. tostring(song.source) end
				if meta then
					U.label(row, meta, { color = C.TextMuted, textSize = Theme.Text.Small, xalign = Enum.TextXAlignment.Right, position = UDim2.new(1, -250, 0, 0), size = UDim2.new(0, 110, 1, 0), truncate = true })
				end
				ref.star = U.button(row, { text = "☆", variant = "ghost", size = UDim2.new(0, 34, 0, 30), position = UDim2.new(1, -136, 0.5, -15), textSize = 16, onClick = function() toggleFav(song) end })
				U.button(row, { text = "Tocar", variant = "primary", size = UDim2.new(0, 74, 0, 30), position = UDim2.new(1, -86, 0.5, -15), onClick = function() playAt(i) end })
			end
			table.insert(obj.rows, ref)
			paintRow(ref)
		end
	end

	function obj.SetItems(items)
		obj.items = items
		obj.Render()
	end

	function obj.SetMode(mode)
		obj.mode = mode
		if #obj.items > 0 then
			obj.Render()
		end
	end

	function obj.SetMore(can, onMore)
		more:ClearAllChildren()
		if can then
			local b
			b = U.button(more, { text = "Carregar mais", variant = "secondary", size = UDim2.new(1, 0, 0, 36), onClick = function()
				b.SetLoading(true, "Carregando...")
				onMore()
			end })
		end
	end
	return obj
end

-- Library / Community browser ----------------------------------------------------
local function songBrowser(U, parent, S, cfg)
	local root = U.frame(parent, { name = "Browser", transparency = 1 })
	U.pad(root, 20, 18, 12, 0)
	local eyebrow = U.pill(root, "DIPLO  /  MUSIC DISCOVERY", C.Accent, { dot = true, textColor = C.Accent })
	eyebrow.Frame.Position = UDim2.new(0, 0, 0, 0)
	U.label(root, cfg.title, { font = F.Bold, textSize = 24, size = UDim2.new(1, 0, 0, 30), position = UDim2.new(0, 0, 0, 26) })
	U.label(root, cfg.subtitle, { color = C.TextDim, position = UDim2.new(0, 0, 0, 57), size = UDim2.new(1, 0, 0, 18) })
	local headerAccent = U.frame(root, { name = "HeaderAccent", size = UDim2.new(0, 3, 0, 64), position = UDim2.new(1, -3, 0, 0), color = C.Accent, radius = 2 })

	local st = { q = "", category = nil, page = 1, total = 0, items = {}, token = 0, loaded = false, debounce = 0, cats = "" }
	local list
	local chips = U.new("ScrollingFrame", { Name = "Chips", Size = UDim2.new(1, -8, 0, 30), Position = UDim2.new(0, 0, 0, 132), BackgroundTransparency = 1, ScrollBarThickness = 0, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X }, root)
	U.list(chips, H, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local load
	local function drawChips(cats)
		local key = table.concat(cats, "|") .. "#" .. tostring(st.category)
		if key == st.cats then return end
		st.cats = key
		clear(chips)
		local function chip(label, value, order)
			local active = st.category == value
			U.button(chips, { text = label, variant = active and "primary" or "secondary", size = UDim2.new(0, math.max(64, #label * 8 + 24), 0, 26), order = order, textSize = Theme.Text.Small + 1, radius = 13, onClick = function()
				st.category = value
				load(true)
			end })
		end
		chip("Todas", nil, 0)
		for i, c in ipairs(cats) do chip(c, c, i) end
	end

	load = function(reset)
		if reset then
			st.page, st.items = 1, {}
			list.ShowLoading()
		end
		st.token = st.token + 1
		local my = st.token
		local ok, r = S.Catalog:Search({ q = st.q, category = st.category, catalog = cfg.catalog, page = st.page, page_size = 18, sort = "title" })
		if my ~= st.token then return end
		if not ok then
			list.ShowMessage("Não foi possível carregar a biblioteca", tostring(r))
			S.Notify:Push("error", tostring(r))
			return
		end
		for _, s in ipairs(r.items) do table.insert(st.items, s) end
		st.total = r.total
		drawChips(r.categories or {})
		if #st.items == 0 then
			if st.q ~= "" or st.category then
				list.ShowMessage("Nenhum resultado", "Tente outro termo ou remova o filtro de categoria.")
			else
				list.ShowMessage("Biblioteca vazia", "Ainda não há músicas neste catálogo. O administrador pode cadastrá-las pelo painel do portal.")
			end
		else
			list.SetItems(st.items)
			list.SetMore(#st.items < st.total, function()
				st.page = st.page + 1
				load(false)
			end)
		end
	end

	local searchInput = U.input(root, { placeholder = "Buscar por nome ou artista...", position = UDim2.new(0, 0, 0, 86), size = UDim2.new(1, -188, 0, 38), onChanged = function(text)
		st.q = string.gsub(text, "^%s*(.-)%s*$", "%1")
		st.debounce = st.debounce + 1
		local my = st.debounce
		task.delay(0.35, function()
			if my == st.debounce and st.loaded then load(true) end
		end)
	end })
	local gridBtn, listBtn
	local function paintMode()
		local m = S.Settings:Get("viewMode")
		gridBtn.Instance.BackgroundColor3 = m == "grid" and C.Accent or C.Elevated
		listBtn.Instance.BackgroundColor3 = m == "list" and C.Accent or C.Elevated
	end
	gridBtn = U.button(root, { text = "Cards", size = UDim2.new(0, 84, 0, 36), position = UDim2.new(1, -176, 0, 86), onClick = function() S.Settings:Set("viewMode", "grid") list.SetMode("grid") paintMode() end })
	listBtn = U.button(root, { text = "Lista", size = UDim2.new(0, 84, 0, 36), position = UDim2.new(1, -88, 0, 86), onClick = function() S.Settings:Set("viewMode", "list") list.SetMode("list") paintMode() end })

	list = buildSongList(U, root, S, { size = UDim2.new(1, 0, 1, -174), position = UDim2.new(0, 0, 0, 174), mode = S.Settings:Get("viewMode") })
	paintMode()
	return {
		Frame = root,
		OnShow = function()
			if not st.loaded then
				st.loaded = true
				load(true)
			end
		end,
		Reload = function() if st.loaded then load(true) end end,
	}
end

-- Pages --------------------------------------------------------------------------------
local function libraryPage(page, S)
	local b = songBrowser(S.U, page, S, { title = "Script Hub", subtitle = "Descubra, organize e toque sua próxima música.", catalog = "official" })
	b.Frame.Size = UDim2.new(1, 0, 1, 0)
	return b
end

local function communityPage(page, S)
	local U = S.U
	local locked = U.frame(page, { name = "Locked", transparency = 1 })
	local card = U.card(locked, { size = UDim2.new(0, 460, 0, 220), position = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0.5, 0.5) })
	U.pill(card, "PREMIUM", C.Accent, { textColor = C.Accent }).Frame.Position = UDim2.new(0.5, -34, 0, 24)
	U.label(card, "Biblioteca da comunidade", { font = F.Bold, textSize = 20, xalign = Enum.TextXAlignment.Center, position = UDim2.new(0, 0, 0, 62), size = UDim2.new(1, 0, 0, 26) })
	U.label(card, "Exclusiva do plano PREMIUM. Seu plano atual não inclui acesso, e o servidor também bloqueia estas músicas.", { color = C.TextDim, wrap = true, xalign = Enum.TextXAlignment.Center, yalign = Enum.TextYAlignment.Top, position = UDim2.new(0.1, 0, 0, 98), size = UDim2.new(0.8, 0, 0, 44) })
	U.button(card, { text = "Copiar link do portal", variant = "primary", size = UDim2.new(0, 190, 0, 36), position = UDim2.new(0.5, -95, 0, 160), onClick = function() S.Interface:CopyToClipboard(S.Api:PortalUrl(), "Link do portal") end })
	local host = U.frame(page, { name = "Community", transparency = 1 })
	local browser = songBrowser(U, host, S, { title = "Comunidade", subtitle = "Músicas da comunidade e do TALENTLESS — créditos: hellohellohell012321.", catalog = "community" })
	local function apply()
		local prem = S.License:IsPremium()
		locked.Visible, host.Visible = not prem, prem
		return prem
	end
	S.License.Changed:Connect(apply)
	return {
		OnShow = function()
			if apply() then browser.OnShow() end -- FREE never sends a community request
		end,
	}
end

local function favoritesPage(page, S)
	local U = S.U
	local root = U.frame(page, { transparency = 1 })
	U.pad(root, 20, 18, 12, 0)
	U.label(root, "Favoritos", { font = F.Bold, textSize = 22, size = UDim2.new(1, 0, 0, 28) })
	local sub = U.label(root, "", { color = C.TextDim, position = UDim2.new(0, 0, 0, 30), size = UDim2.new(1, 0, 0, 18) })
	local list = buildSongList(U, root, S, { size = UDim2.new(1, 0, 1, -64), position = UDim2.new(0, 0, 0, 64), mode = "list" })
	local function render()
		local items = S.Favorites.Items
		sub.Text = S.Favorites.Limit and (#items .. " de " .. S.Favorites.Limit .. " favoritos") or ""
		if #items == 0 then
			list.ShowMessage("Nenhum favorito ainda", "Toque na estrela de uma música na biblioteca para guardá-la aqui.")
		else
			list.SetItems(items)
		end
	end
	local pending = false
	S.Favorites.Changed:Connect(function()
		if page.Visible and S.Favorites.Loaded then render() end
	end)
	return {
		OnShow = function()
			if not S.Favorites.Loaded then list.ShowLoading() S.Favorites:Refresh() end
			render()
		end,
	}
end

local function historyPage(page, S)
	local U = S.U
	local root = U.frame(page, { transparency = 1 })
	U.pad(root, 20, 18, 12, 0)
	U.label(root, "Histórico", { font = F.Bold, textSize = 22, size = UDim2.new(1, 0, 0, 28) })
	local sub = U.label(root, "", { color = C.TextDim, position = UDim2.new(0, 0, 0, 30), size = UDim2.new(1, -170, 0, 18) })
	local clearBtn = U.button(root, { text = "Limpar histórico", variant = "secondary", size = UDim2.new(0, 150, 0, 32), position = UDim2.new(1, -150, 0, 6), onClick = function()
		S.Interface:Confirm("Limpar histórico?", "Todas as entradas do seu histórico serão apagadas no servidor. Esta ação não pode ser desfeita.", "Limpar", function()
			local ok, msg = S.History:Clear()
			S.Notify:Push(ok and "success" or "error", ok and "Histórico limpo." or tostring(msg))
		end, true)
	end })
	local list = buildSongList(U, root, S, { size = UDim2.new(1, 0, 1, -64), position = UDim2.new(0, 0, 0, 64), mode = "list" })
	local function render()
		local items = {}
		for _, h in ipairs(S.History.Items) do
			table.insert(items, { id = h.song_id, title = h.title, artist = h.artist, cover_url = h.cover_url, meta = fmtTime(h.played_at) })
		end
		sub.Text = S.History.Limit and ("Últimas " .. S.History.Limit .. " músicas do seu plano") or ""
		clearBtn.SetDisabled(#items == 0)
		if #items == 0 then
			list.ShowMessage("Sem histórico", "As músicas aparecem aqui depois que você iniciar a reprodução.")
		else
			list.SetItems(items)
		end
	end
	S.History.Changed:Connect(function() if page.Visible then render() end end)
	return {
		OnShow = function()
			if not S.History.Loaded then list.ShowLoading() S.History:Refresh() end
			render()
		end,
	}
end

local function homePage(page, S)
	local U = S.U
	local scroll = U.scroll(page)
	U.pad(scroll, 20, 18, 14, 18)
	U.list(scroll, V, 14)
	local player = Players.LocalPlayer
	U.label(scroll, "Olá, " .. (player and player.DisplayName or "músico"), { color = C.TextDim, size = UDim2.new(1, 0, 0, 18), order = 1 })
	U.label(scroll, "Seu espaço musical", { font = F.Bold, textSize = Theme.Text.Title, size = UDim2.new(1, 0, 0, 32), order = 2 })

	local row = U.frame(scroll, { size = UDim2.new(1, 0, 0, 150), transparency = 1, order = 3 })
	local last = U.card(row, { size = UDim2.new(0.58, -7, 1, 0) })
	U.pad(last, 16)
	U.label(last, "ÚLTIMA MÚSICA", { textSize = Theme.Text.Small, color = C.TextMuted, font = F.Medium, size = UDim2.new(1, 0, 0, 14) })
	local lastTitle = U.label(last, "", { font = F.Bold, textSize = 18, truncate = true, position = UDim2.new(0, 0, 0, 26), size = UDim2.new(1, 0, 0, 24) })
	local lastSub = U.label(last, "", { color = C.TextDim, wrap = true, yalign = Enum.TextYAlignment.Top, position = UDim2.new(0, 0, 0, 52), size = UDim2.new(1, 0, 0, 36) })
	local lastBtn = U.button(last, { text = "Tocar novamente", variant = "primary", size = UDim2.new(0, 150, 0, 34), position = UDim2.new(0, 0, 1, 0), anchor = Vector2.new(0, 1), onClick = function()
		local h = S.History.Items[1]
		if h then S.Player:SetQueue({}, 0) S.Player:Play({ id = h.song_id, title = h.title, artist = h.artist }) end
	end })

	local plan = U.card(row, { size = UDim2.new(0.42, -7, 1, 0), position = UDim2.new(0.58, 7, 0, 0) })
	U.pad(plan, 16)
	U.label(plan, "SEU PLANO", { textSize = Theme.Text.Small, color = C.TextMuted, font = F.Medium, size = UDim2.new(1, 0, 0, 14) })
	local planName = U.label(plan, "", { font = F.Bold, textSize = 18, position = UDim2.new(0, 0, 0, 24), size = UDim2.new(1, 0, 0, 24) })
	local usageText = U.label(plan, "", { color = C.TextDim, position = UDim2.new(0, 0, 0, 56), size = UDim2.new(1, 0, 0, 18) })
	local usageBar = U.progress(plan, { position = UDim2.new(0, 0, 0, 82), size = UDim2.new(1, 0, 0, 6) })
	local expText = U.label(plan, "", { color = C.TextMuted, textSize = Theme.Text.Small, position = UDim2.new(0, 0, 1, -16), size = UDim2.new(1, 0, 0, 16) })

	local actions = U.frame(scroll, { size = UDim2.new(1, 0, 0, 36), transparency = 1, order = 4 })
	U.list(actions, H, 10)
	U.button(actions, { text = "Abrir biblioteca", variant = "primary", size = UDim2.new(0, 150, 0, 36), order = 1, onClick = function() S.Nav:Go("library") end })
	U.button(actions, { text = "Ver favoritos", variant = "secondary", size = UDim2.new(0, 130, 0, 36), order = 2, onClick = function() S.Nav:Go("favorites") end })

	local lists = U.frame(scroll, { size = UDim2.new(1, 0, 0, 236), transparency = 1, order = 5 })
	local function miniCard(x, title)
		local card = U.card(lists, { size = UDim2.new(0.5, -7, 1, 0), position = UDim2.new(x, x == 0 and 0 or 7, 0, 0) })
		U.pad(card, 16, 14, 16, 12)
		U.label(card, title, { font = F.Bold, textSize = Theme.Text.H2 - 1, size = UDim2.new(1, 0, 0, 20) })
		local body = U.frame(card, { size = UDim2.new(1, 0, 1, -28), position = UDim2.new(0, 0, 0, 28), transparency = 1 })
		U.list(body, V, 4)
		return body
	end
	local recentBody = miniCard(0, "Recentes")
	local favBody = miniCard(0.5, "Favoritos recentes")
	local function fill(body, items, emptyText, mapper)
		clear(body)
		if #items == 0 then
			U.label(body, emptyText, { color = C.TextMuted, wrap = true, yalign = Enum.TextYAlignment.Top, size = UDim2.new(1, 0, 0, 40) })
			return
		end
		for i = 1, math.min(5, #items) do
			local s = mapper(items[i])
			local b = U.new("TextButton", { Text = "", Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = C.Elevated, BackgroundTransparency = 1, LayoutOrder = i }, body)
			U.corner(b, 6)
			U.label(b, s.title, { truncate = true, font = F.Medium, position = UDim2.new(0, 8, 0, 0), size = UDim2.new(0.62, -8, 1, 0) })
			U.label(b, s.artist or "", { truncate = true, color = C.TextDim, textSize = Theme.Text.Small + 1, xalign = Enum.TextXAlignment.Right, position = UDim2.new(0.62, 0, 0, 0), size = UDim2.new(0.38, -8, 1, 0) })
			b.MouseEnter:Connect(function() U.tween(b, { BackgroundTransparency = 0 }) end)
			b.MouseLeave:Connect(function() U.tween(b, { BackgroundTransparency = 1 }) end)
			b.Activated:Connect(function() S.Player:SetQueue({}, 0) S.Player:Play(s) end)
		end
	end

	local function refresh()
		local L = S.License.State
		planName.Text = L.plan == "premium" and "PREMIUM" or "FREE"
		planName.TextColor3 = L.plan == "premium" and C.Accent or C.Text
		local u = L.usage
		if u and u.limit then
			usageText.Text = tostring(u.used or 0) .. "/" .. tostring(u.limit) .. " músicas hoje"
			usageBar.Track.Visible = true
			usageBar.Set((u.used or 0) / u.limit)
		else
			usageText.Text = "Sem limite diário de músicas"
			usageBar.Track.Visible = false
		end
		expText.Text = L.expiresAt and ("Licença válida até " .. fmtTime(L.expiresAt)) or "Licença sem data de expiração fixa"
		local h = S.History.Items[1]
		if h then
			lastTitle.Text, lastSub.Text = h.title, (h.artist or "Artista desconhecido") .. "  •  " .. fmtTime(h.played_at)
			lastBtn.SetVisible(true)
		else
			lastTitle.Text = "Nada por aqui ainda"
			lastSub.Text = "Escolha uma música na biblioteca. Sua última execução aparecerá aqui."
			lastBtn.SetVisible(false)
		end
		fill(recentBody, S.History.Items, "Sem músicas recentes.", function(x) return { id = x.song_id, title = x.title, artist = x.artist } end)
		fill(favBody, S.Favorites.Items, "Você ainda não favoritou nenhuma música.", function(x) return x end)
	end
	S.License.Changed:Connect(refresh)
	S.History.Changed:Connect(refresh)
	S.Favorites.Changed:Connect(refresh)
	refresh()
	return {
		OnShow = function()
			if not S.History.Loaded then S.History:Refresh() end
			if not S.Favorites.Loaded then S.Favorites:Refresh() end
		end,
	}
end

-- Expanded player + real-note piano visualisation ----------------------------------------
local WHITE = { "C", "D", "E", "F", "G", "A", "B" }
local BLACK_AFTER = { C = true, D = true, F = true, G = true, A = true }

local function playerPage(page, S)
	local U = S.U
	local P = S.Player
	local root = U.frame(page, { transparency = 1 })
	U.pad(root, 20, 18, 20, 12)
	U.label(root, "Player", { font = F.Bold, textSize = 22, size = UDim2.new(1, 0, 0, 28) })

	local coverHolder = U.frame(root, { name = "CoverHolder", size = UDim2.new(0, 190, 0, 190), position = UDim2.new(0, 0, 0, 44), transparency = 1 })
	local function drawBigCover(song)
		clear(coverHolder)
		if song then
			drawCover(U, coverHolder, song, UDim2.new(1, 0, 1, 0), R.Md)
		else
			local ph = U.frame(coverHolder, { size = UDim2.new(1, 0, 1, 0), color = C.Elevated, radius = R.Md, stroke = true })
			U.label(ph, "♪", { textSize = 54, color = C.TextMuted, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, 0, 1, 0) })
		end
	end
	drawBigCover(nil)

	local title = U.label(root, "Nada tocando", { font = F.Bold, textSize = 24, truncate = true, position = UDim2.new(0, 214, 0, 52), size = UDim2.new(1, -214, 0, 30) })
	local artist = U.label(root, "", { color = C.TextDim, textSize = 14, truncate = true, position = UDim2.new(0, 214, 0, 84), size = UDim2.new(1, -214, 0, 20) })
	local statePill = U.pill(root, "Parado", C.TextDim, { dot = true })
	statePill.Frame.Position = UDim2.new(0, 214, 0, 114)

	local ctl = U.frame(root, { size = UDim2.new(1, -214, 0, 44), position = UDim2.new(0, 214, 0, 146), transparency = 1 })
	U.list(ctl, H, 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	local prev = U.button(ctl, { text = "|◀", variant = "secondary", size = UDim2.new(0, 46, 0, 40), order = 1, onClick = function() P:Previous() end })
	local play = U.button(ctl, { text = "▶", variant = "primary", size = UDim2.new(0, 64, 0, 40), order = 2, radius = 20, onClick = function() P:Toggle() end })
	local stop = U.button(ctl, { text = "■", variant = "secondary", size = UDim2.new(0, 46, 0, 40), order = 3, onClick = function() P:Stop() end })
	local nxt = U.button(ctl, { text = "▶|", variant = "secondary", size = UDim2.new(0, 46, 0, 40), order = 4, onClick = function() P:Next() end })
	local volDown = U.button(ctl, { text = "Vol −", variant = "ghost", size = UDim2.new(0, 56, 0, 34), order = 5, onClick = function() end })
	local volUp = U.button(ctl, { text = "Vol +", variant = "ghost", size = UDim2.new(0, 56, 0, 34), order = 6, onClick = function() end })
	local volume = 1
	local function setVolume(v)
		volume = math.clamp(v, 0, 1)
		pcall(P.engine.SetVolume, P.engine, volume)
	end
	volDown.Instance.Activated:Connect(function() setVolume(volume - 0.1) end)
	volUp.Instance.Activated:Connect(function() setVolume(volume + 0.1) end)

	local prog = U.progress(root, { position = UDim2.new(0, 214, 0, 202), size = UDim2.new(1, -214, 0, 5) })
	local progLabel = U.label(root, "", { color = C.TextMuted, textSize = Theme.Text.Small, position = UDim2.new(0, 214, 0, 212), size = UDim2.new(1, -214, 0, 14) })

	-- keyboard: C3..B5, highlighted only by notes the engine actually reports
	local kb = U.card(root, { name = "Keys", size = UDim2.new(1, 0, 0, 132), position = UDim2.new(0, 0, 0, 244), color = C.Bg2, clip = true })
	local keys = {}
	local OCT0, NOCT = 3, 3
	local total = NOCT * 7
	local keyArea = U.frame(kb, { size = UDim2.new(1, -16, 1, -34), position = UDim2.new(0, 8, 0, 8), transparency = 1 })
	for i = 0, total - 1 do
		local name, oct = WHITE[(i % 7) + 1], OCT0 + math.floor(i / 7)
		local k = U.frame(keyArea, { name = name .. oct, size = UDim2.new(1 / total, -2, 1, 0), position = UDim2.new(i / total, 1, 0, 0), color = C.Text, radius = 3 })
		keys[name .. oct] = { frame = k, base = C.Text }
		if BLACK_AFTER[name] and i < total - 1 then
			local b = U.frame(keyArea, { name = name .. "#" .. oct, size = UDim2.new(0.6 / total, 0, 0.62, 0), position = UDim2.new((i + 1) / total - 0.3 / total, 0, 0, 0), color = C.Bg, radius = 2, stroke = true })
			b.ZIndex = 3
			keys[name .. "#" .. oct] = { frame = b, base = C.Bg }
		end
	end
	local noteInfo = U.label(kb, "", { color = C.TextDim, textSize = Theme.Text.Small, position = UDim2.new(0, 10, 1, -22), size = UDim2.new(1, -20, 0, 16) })
	local unavailable = U.label(kb, "O motor de piano conectado não informa as notas, então a visualização fica indisponível (nada é simulado).", { color = C.TextMuted, wrap = true, xalign = Enum.TextXAlignment.Center, size = UDim2.new(1, -40, 0, 40), position = UDim2.new(0, 20, 0.5, -26) })
	unavailable.ZIndex = 10
	unavailable.BackgroundTransparency = 0.1
	unavailable.BackgroundColor3 = C.Bg2

	P.NoteFired:Connect(function(n)
		local raw = type(n) == "table" and (n.note or n.name or n.key) or n
		local name = tostring(raw)
		noteInfo.Text = "Última nota: " .. name
		local k = keys[name]
		if k then
			k.frame.BackgroundColor3 = C.Accent
			U.tween(k.frame, { BackgroundColor3 = k.base }, 0.35)
		end
	end)

	local function fmtClock(sec)
		sec = math.max(0, math.floor(sec))
		return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
	end
	local function refresh()
		local st, caps = P.State, P:Capabilities()
		title.Text = st.song and st.song.title or "Nada tocando"
		artist.Text = st.song and (st.song.artist or "Artista desconhecido") or (caps.engine and "Escolha uma música na biblioteca" or "Motor de piano não conectado")
		if (st.song and st.song.id) ~= root:GetAttribute("coverId") then
			root:SetAttribute("coverId", st.song and st.song.id or "")
			drawBigCover(st.song)
		end
		local label = ({ stopped = "Parado", loading = "Carregando", playing = "Reproduzindo", paused = "Pausado" })[st.status]
		statePill.Label.Text = label
		local col = st.status == "playing" and C.Success or (st.status == "paused" and C.Warning or C.TextDim)
		statePill.Label.TextColor3, statePill.Dot.BackgroundColor3 = col, col
		play.SetText(st.status == "playing" and "||" or "▶")
		play.SetLoading(st.status == "loading", "...")
		play.SetDisabled(not caps.engine or (st.status == "stopped" and not st.song))
		stop.SetDisabled(st.status == "stopped")
		prev.SetDisabled(not (caps.queue and P.queueIndex > 1))
		nxt.SetDisabled(not (caps.queue and P.queueIndex < #P.queue))
		volDown.SetVisible(caps.volume)
		volUp.SetVisible(caps.volume)
		local hasProg = st.duration ~= nil and st.position ~= nil
		prog.Track.Visible, progLabel.Visible = hasProg, hasProg
		if hasProg then
			prog.Set(st.position / st.duration)
			progLabel.Text = fmtClock(st.position) .. " / " .. fmtClock(st.duration)
		end
		unavailable.Visible = not caps.notes
	end
	P.Changed:Connect(refresh)
	refresh()
	return { OnShow = refresh }
end

local function settingsPage(page, S)
	local U = S.U
	local scroll = U.scroll(page)
	U.pad(scroll, 20, 18, 14, 18)
	U.list(scroll, V, 12)
	U.label(scroll, "Configurações", { font = F.Bold, textSize = 22, size = UDim2.new(1, 0, 0, 28), order = 1 })
	local order = 1
	local function row(title, desc)
		order = order + 1
		local card = U.card(scroll, { size = UDim2.new(1, 0, 0, 64), order = order })
		U.label(card, title, { font = F.Medium, position = UDim2.new(0, 16, 0, 12), size = UDim2.new(1, -150, 0, 18) })
		U.label(card, desc, { color = C.TextDim, textSize = Theme.Text.Small + 1, position = UDim2.new(0, 16, 0, 34), size = UDim2.new(1, -150, 0, 16), truncate = true })
		return card
	end
	local c1 = row("Notificações", "Mostrar avisos rápidos (erros sempre aparecem).")
	U.toggle(c1, { value = S.Settings:Get("notifications"), position = UDim2.new(1, -16, 0.5, -11), anchor = Vector2.new(1, 0), onChanged = function(v) S.Settings:Set("notifications", v) end })
	local c2 = row("Confirmar antes de tocar", "Pede confirmação a cada música iniciada.")
	U.toggle(c2, { value = S.Settings:Get("confirmBeforePlay"), position = UDim2.new(1, -16, 0.5, -11), anchor = Vector2.new(1, 0), onChanged = function(v) S.Settings:Set("confirmBeforePlay", v) end })
	local c3 = row("Tamanho da interface", "Escala adicional sobre o ajuste automático da tela.")
	local scaleBtns = {}
	local function paintScale()
		local cur = S.Settings:Get("uiScale")
		for v, b in pairs(scaleBtns) do b.Instance.BackgroundColor3 = math.abs(cur - v) < 0.01 and C.Accent or C.Elevated end
	end
	for i, v in ipairs({ 0.85, 1, 1.1 }) do
		scaleBtns[v] = U.button(c3, { text = math.floor(v * 100 + 0.5) .. "%", size = UDim2.new(0, 54, 0, 30), position = UDim2.new(1, -16 - (3 - i) * 60, 0.5, -15), anchor = Vector2.new(1, 0), onClick = function() S.Settings:Set("uiScale", v) paintScale() end })
	end
	paintScale()
	local c4 = row("Atalho da janela", "Tecla para minimizar/reabrir: " .. require("config").ToggleKey)
	local c5 = row("Encerrar DiploPiano", "Para a música e remove toda a interface.")
	U.button(c5, { text = "Encerrar", variant = "danger", size = UDim2.new(0, 100, 0, 32), position = UDim2.new(1, -16, 0.5, -16), anchor = Vector2.new(1, 0), onClick = function()
		S.Interface:Confirm("Encerrar o DiploPiano?", "A música será parada e a interface removida.", "Encerrar", function() S.Shutdown() end, true)
	end })
	if not S.Caps.FileIO then
		U.label(scroll, "Seu executor não oferece acesso a arquivos: as preferências valem apenas nesta sessão.", { color = C.TextMuted, textSize = Theme.Text.Small + 1, wrap = true, size = UDim2.new(1, 0, 0, 30), order = 99 })
	end
	return {}
end

local function licensePage(page, S)
	local U = S.U
	local scroll = U.scroll(page)
	U.pad(scroll, 20, 18, 14, 18)
	U.list(scroll, V, 12)
	U.label(scroll, "Licença", { font = F.Bold, textSize = 22, size = UDim2.new(1, 0, 0, 28), order = 1 })

	local card = U.card(scroll, { size = UDim2.new(1, 0, 0, 176), order = 2 })
	U.pad(card, 18)
	local planLabel = U.label(card, "", { font = F.Bold, textSize = 20, size = UDim2.new(1, 0, 0, 26) })
	local lines = {}
	for i = 1, 4 do
		lines[i] = U.label(card, "", { color = C.TextDim, position = UDim2.new(0, 0, 0, 32 + (i - 1) * 22), size = UDim2.new(1, 0, 0, 18) })
	end
	local btns = U.frame(card, { size = UDim2.new(1, 0, 0, 34), position = UDim2.new(0, 0, 1, 0), anchor = Vector2.new(0, 1), transparency = 1 })
	U.list(btns, H, 10)
	local revalidate
	revalidate = U.button(btns, { text = "Revalidar agora", variant = "primary", size = UDim2.new(0, 140, 0, 34), order = 1, onClick = function()
		revalidate.SetLoading(true, "Validando...")
		local ok = S.License:Refresh()
		revalidate.SetLoading(false)
		S.Notify:Push(ok and "success" or "error", ok and "Licença revalidada." or "Não foi possível revalidar agora.")
	end })
	U.button(btns, { text = "Trocar chave", variant = "secondary", size = UDim2.new(0, 120, 0, 34), order = 2, onClick = function()
		S.Interface:Confirm("Trocar a chave?", "A música será parada e você precisará informar uma chave novamente.", "Trocar", function() S.SignOut() end)
	end })
	U.button(btns, { text = "Copiar link do portal", variant = "ghost", size = UDim2.new(0, 160, 0, 34), order = 3, onClick = function() S.Interface:CopyToClipboard(S.Api:PortalUrl(), "Link do portal") end })

	local env = U.card(scroll, { size = UDim2.new(1, 0, 0, 20 + 5 * 22), order = 3 })
	U.pad(env, 18, 14, 18, 14)
	U.label(env, "Ambiente do executor", { font = F.Medium, size = UDim2.new(1, 0, 0, 18) })
	for i, kv in ipairs(RuntimeCapabilities.Summary(S.Caps)) do
		U.label(env, kv[1] .. ": " .. kv[2], { color = C.TextDim, position = UDim2.new(0, 0, 0, 22 + (i - 1) * 20), size = UDim2.new(1, 0, 0, 18) })
	end
	U.label(scroll, "Nota: executores não permitem provar a identidade do jogador pelo cliente. A chave é validada pelo servidor e vinculada ao UserId informado, o que reduz o compartilhamento casual, mas não é autenticação forte.", { color = C.TextMuted, textSize = Theme.Text.Small + 1, wrap = true, yalign = Enum.TextYAlignment.Top, size = UDim2.new(1, 0, 0, 52), order = 4 })

	local function refresh()
		local L = S.License.State
		planLabel.Text = L.plan == "premium" and "Plano PREMIUM" or "Plano FREE"
		planLabel.TextColor3 = L.plan == "premium" and C.Accent or C.Text
		lines[1].Text = "Chave: " .. tostring(L.prefix or "-") .. "-••••  (salva localmente para reconexão automática)"
		lines[2].Text = L.expiresAt and ("Validade: " .. fmtTime(L.expiresAt)) or "Validade: sem data de expiração fixa"
		local u = L.usage
		lines[3].Text = (u and u.limit) and ("Uso hoje: " .. tostring(u.used or 0) .. "/" .. tostring(u.limit) .. " músicas") or "Uso hoje: sem limite diário"
		lines[4].Text = "Biblioteca da comunidade: " .. ((L.permissions and L.permissions.community) and "liberada" or "indisponível no seu plano")
	end
	S.License.Changed:Connect(refresh)
	refresh()
	return { OnShow = refresh }
end

function Pages.Register(nav, S)
	local U = S.U
	local function wrap(fn)
		return function(page) return fn(page, S) end
	end
	nav:Register({ id = "home", label = "Início", glyph = "I", build = wrap(homePage) })
	nav:Register({ id = "library", label = "Script Hub", glyph = "D", build = wrap(libraryPage) })
	nav:Register({ id = "community", label = "Comunidade", glyph = "C", badge = "PRO", build = wrap(communityPage) })
	nav:Register({ id = "favorites", label = "Favoritos", glyph = "F", build = wrap(favoritesPage) })
	nav:Register({ id = "history", label = "Histórico", glyph = "H", build = wrap(historyPage) })
	nav:Register({ id = "player", label = "Player", glyph = "P", build = wrap(playerPage) })
	nav:Register({ id = "settings", label = "Configurações", glyph = "S", build = wrap(settingsPage) })
	nav:Register({ id = "license", label = "Licença", glyph = "L", build = wrap(licensePage) })
	S.Nav = nav
end

return Pages
