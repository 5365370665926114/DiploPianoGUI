-- Detects, at runtime and with pcall, what the current executor really supports.
-- Nothing is assumed: every capability is probed and has a fallback or an explicit message.
local Players = game:GetService("Players")

local M = {}

local function safe(fn, ...)
	local ok, a = pcall(fn, ...)
	if ok then
		return a
	end
	return nil
end

function M.Detect(opts)
	opts = opts or {}
	local disabled = {}
	for _, n in ipairs(opts.disable or {}) do
		disabled[n] = true
	end
	local caps = { Disabled = disabled }

	caps.Executor = safe(function()
		if identifyexecutor then
			return tostring((identifyexecutor()))
		end
	end) or "desconhecido"

	-- gethui
	if not disabled.gethui and type(gethui) == "function" then
		local root = safe(gethui)
		if typeof(root) == "Instance" then
			caps.GetHui = gethui
		end
	end

	-- CoreGui (probe parenting permission with a harmless Folder)
	if not disabled.CoreGui then
		caps.CoreGui = pcall(function()
			local probe = Instance.new("Folder")
			probe.Name = "DiploProbe"
			probe.Parent = game:GetService("CoreGui")
			probe:Destroy()
		end)
	end

	-- protect_gui (only used when the GUI goes to CoreGui)
	if not disabled.protect_gui and syn and type(syn.protect_gui) == "function" then
		caps.ProtectGui = syn.protect_gui
	end

	-- HTTP
	local candidates = {
		{ "request", function() return type(request) == "function" and request or nil end },
		{ "http_request", function() return type(http_request) == "function" and http_request or nil end },
		{ "syn.request", function() return syn and type(syn.request) == "function" and syn.request or nil end },
		{ "http.request", function() return http and type(http.request) == "function" and http.request or nil end },
		{ "fluxus.request", function() return fluxus and type(fluxus.request) == "function" and fluxus.request or nil end },
	}
	if not disabled.http then
		for _, c in ipairs(candidates) do
			local fn = safe(c[2])
			if fn then
				caps.Http, caps.HttpName = fn, c[1]
				break
			end
		end
	end

	-- Clipboard
	if not disabled.clipboard then
		if type(setclipboard) == "function" then
			caps.Clipboard = setclipboard
		elseif type(toclipboard) == "function" then
			caps.Clipboard = toclipboard
		elseif type(set_clipboard) == "function" then
			caps.Clipboard = set_clipboard
		elseif Clipboard and type(Clipboard.set) == "function" then
			caps.Clipboard = Clipboard.set
		end
	end

	-- File IO (settings only; never used for license keys)
	if not disabled.fileio and type(readfile) == "function" and type(writefile) == "function" and type(isfile) == "function" then
		caps.FileIO = { read = readfile, write = writefile, exists = isfile }
	end

	caps.Player = Players.LocalPlayer
	return caps
end

-- Parent a ScreenGui using the best available root: gethui -> CoreGui -> PlayerGui.
function M.Mount(gui, caps)
	if caps.GetHui and pcall(function() gui.Parent = caps.GetHui() end) and gui.Parent then
		caps.UiRoot = "gethui"
		return true
	end
	if caps.CoreGui then
		if caps.ProtectGui then
			pcall(caps.ProtectGui, gui)
		end
		if pcall(function() gui.Parent = game:GetService("CoreGui") end) and gui.Parent then
			caps.UiRoot = "CoreGui"
			return true
		end
	end
	local player = caps.Player or Players.LocalPlayer
	local pg = player and (player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 10))
	if pg and pcall(function() gui.Parent = pg end) then
		caps.UiRoot = "PlayerGui"
		return true
	end
	return false
end

-- Removes ONLY leftovers that carry this project's exclusive GUI name.
function M.RemoveStale(caps, guiName)
	local roots = {}
	if caps.GetHui then
		table.insert(roots, safe(caps.GetHui))
	end
	table.insert(roots, safe(function() return game:GetService("CoreGui") end))
	local player = caps.Player or Players.LocalPlayer
	table.insert(roots, player and player:FindFirstChildOfClass("PlayerGui"))
	for _, root in ipairs(roots) do
		if typeof(root) == "Instance" then
			pcall(function()
				for _, child in ipairs(root:GetChildren()) do
					if child.Name == guiName then
						child:Destroy()
					end
				end
			end)
		end
	end
end

function M.Summary(caps)
	return {
		{ "Executor", tostring(caps.Executor) },
		{ "Interface em", tostring(caps.UiRoot or "-") },
		{ "HTTP", caps.HttpName or "indisponível" },
		{ "Área de transferência", caps.Clipboard and "disponível" or "indisponível" },
		{ "Arquivos (config.)", caps.FileIO and "disponível" or "indisponível" },
	}
end

return M
