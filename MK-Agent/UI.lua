-- UI.lua
-- Glass UI frontend for MK-Agent. All visuals live here.
-- Sidebar, Chat Feed, Thinking Display, Tools Used tray, ask-user card,
-- File Attachment Picker, Multi-Agent Warning modal, Onboarding Guide,
-- resize controls, Settings views, provider cards, 3x3 indicator,
-- floating toggle pill with stacked badges, notifications and AI cursor.
-- This module returns a table and does nothing on load.

local UI = {}

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

UI._config = nil
UI._providers = nil
UI._tools = nil
UI._agent = nil
UI._cleanup = nil
UI._http = nil

UI._screenGui = nil
UI._window = nil
UI._sidebar = nil
UI._chatView = nil
UI._settingsView = nil
UI._feed = nil
UI._composerInput = nil
UI._sendBtn = nil
UI._pill = nil
UI._badgeBlue = nil
UI._badgeBlueLabel = nil
UI._badgeRed = nil
UI._badgeAmber = nil
UI._indicatorCells = {}
UI._indicatorMode = "idle"
UI._indicatorToken = 0
UI._responseCount = 0
UI._hasError = false
UI._isPending = false
UI._cursor = nil
UI._cursorTag = nil
UI._cursorPos = Vector2.new(400, 300)
UI._cursorVisible = false
UI._attachments = {}
UI._currentTab = "chat"
UI._providerCards = {}
UI._editingProviderId = nil
UI._theme = nil
UI._iconData = nil
UI._iconPack = "lucide"
UI._onboardingStep = 1
UI._askUserResolve = nil
UI._thinkingScroll = nil
UI._thinkingAuto = nil
UI._toolsTray = nil
UI._lastAssistantFrame = nil
UI._lastThinkingLabel = nil
UI._lastToolsLabel = nil
UI._chatList = nil
UI._fetchTokens = {}
UI._icons = {}

local THEMES = {
	dark = {
		id = "dark", name = "Dark",
		bg = Color3.fromRGB(14, 14, 18), bgAlpha = 0.12,
		sidebar = Color3.fromRGB(20, 20, 26), sidebarAlpha = 0.18,
		surface = Color3.fromRGB(28, 28, 36), surfaceAlpha = 0.16,
		surfaceAlt = Color3.fromRGB(36, 36, 46),
		border = Color3.fromRGB(90, 100, 120), borderAlpha = 0.82,
		sheen = Color3.fromRGB(255, 255, 255), text = Color3.fromRGB(240, 242, 245),
		muted = Color3.fromRGB(150, 158, 172), accent = Color3.fromRGB(96, 165, 250),
		accentSoft = Color3.fromRGB(30, 58, 95), userBubble = Color3.fromRGB(24, 40, 64),
		danger = Color3.fromRGB(248, 113, 113), success = Color3.fromRGB(74, 222, 128),
		warning = Color3.fromRGB(251, 191, 36),
	},
	light = {
		id = "light", name = "Light",
		bg = Color3.fromRGB(245, 246, 248), bgAlpha = 0.10,
		sidebar = Color3.fromRGB(255, 255, 255), sidebarAlpha = 0.14,
		surface = Color3.fromRGB(255, 255, 255), surfaceAlpha = 0.14,
		surfaceAlt = Color3.fromRGB(236, 238, 242),
		border = Color3.fromRGB(180, 188, 200), borderAlpha = 0.80,
		sheen = Color3.fromRGB(255, 255, 255), text = Color3.fromRGB(20, 24, 32),
		muted = Color3.fromRGB(100, 110, 125), accent = Color3.fromRGB(0, 102, 196),
		accentSoft = Color3.fromRGB(214, 228, 245), userBubble = Color3.fromRGB(214, 228, 245),
		danger = Color3.fromRGB(220, 38, 38), success = Color3.fromRGB(22, 163, 74),
		warning = Color3.fromRGB(217, 119, 6),
	},
	crimson = {
		id = "crimson", name = "Crimson",
		bg = Color3.fromRGB(24, 12, 14), bgAlpha = 0.14,
		sidebar = Color3.fromRGB(32, 16, 20), sidebarAlpha = 0.20,
		surface = Color3.fromRGB(42, 20, 26), surfaceAlpha = 0.18,
		surfaceAlt = Color3.fromRGB(54, 26, 34),
		border = Color3.fromRGB(140, 80, 90), borderAlpha = 0.84,
		sheen = Color3.fromRGB(255, 220, 220), text = Color3.fromRGB(250, 235, 235),
		muted = Color3.fromRGB(180, 140, 145), accent = Color3.fromRGB(244, 63, 94),
		accentSoft = Color3.fromRGB(80, 30, 40), userBubble = Color3.fromRGB(80, 30, 40),
		danger = Color3.fromRGB(248, 113, 113), success = Color3.fromRGB(74, 222, 128),
		warning = Color3.fromRGB(251, 191, 36),
	},
	sunrise = {
		id = "sunrise", name = "Sunrise",
		bg = Color3.fromRGB(28, 18, 12), bgAlpha = 0.14,
		sidebar = Color3.fromRGB(38, 24, 16), sidebarAlpha = 0.20,
		surface = Color3.fromRGB(48, 32, 20), surfaceAlpha = 0.18,
		surfaceAlt = Color3.fromRGB(62, 42, 26),
		border = Color3.fromRGB(160, 120, 80), borderAlpha = 0.84,
		sheen = Color3.fromRGB(255, 240, 220), text = Color3.fromRGB(252, 244, 232),
		muted = Color3.fromRGB(190, 160, 130), accent = Color3.fromRGB(251, 146, 60),
		accentSoft = Color3.fromRGB(90, 55, 25), userBubble = Color3.fromRGB(90, 55, 25),
		danger = Color3.fromRGB(248, 113, 113), success = Color3.fromRGB(74, 222, 128),
		warning = Color3.fromRGB(251, 191, 36),
	},
	moonlight = {
		id = "moonlight", name = "MoonLight",
		bg = Color3.fromRGB(16, 18, 30), bgAlpha = 0.12,
		sidebar = Color3.fromRGB(22, 24, 42), sidebarAlpha = 0.18,
		surface = Color3.fromRGB(30, 32, 54), surfaceAlpha = 0.16,
		surfaceAlt = Color3.fromRGB(40, 42, 70),
		border = Color3.fromRGB(100, 110, 160), borderAlpha = 0.82,
		sheen = Color3.fromRGB(220, 230, 255), text = Color3.fromRGB(232, 236, 250),
		muted = Color3.fromRGB(150, 158, 190), accent = Color3.fromRGB(165, 180, 252),
		accentSoft = Color3.fromRGB(45, 50, 90), userBubble = Color3.fromRGB(45, 50, 90),
		danger = Color3.fromRGB(248, 113, 113), success = Color3.fromRGB(74, 222, 128),
		warning = Color3.fromRGB(251, 191, 36),
	},
	midnight = {
		id = "midnight", name = "Midnight OLED",
		bg = Color3.fromRGB(0, 0, 0), bgAlpha = 0.08,
		sidebar = Color3.fromRGB(8, 8, 10), sidebarAlpha = 0.12,
		surface = Color3.fromRGB(14, 14, 18), surfaceAlpha = 0.12,
		surfaceAlt = Color3.fromRGB(22, 22, 28),
		border = Color3.fromRGB(60, 60, 70), borderAlpha = 0.86,
		sheen = Color3.fromRGB(255, 255, 255), text = Color3.fromRGB(245, 245, 245),
		muted = Color3.fromRGB(140, 140, 150), accent = Color3.fromRGB(96, 165, 250),
		accentSoft = Color3.fromRGB(20, 30, 50), userBubble = Color3.fromRGB(20, 30, 50),
		danger = Color3.fromRGB(248, 113, 113), success = Color3.fromRGB(74, 222, 128),
		warning = Color3.fromRGB(251, 191, 36),
	},
	ocean = {
		id = "ocean", name = "Ocean Glass",
		bg = Color3.fromRGB(8, 24, 34), bgAlpha = 0.14,
		sidebar = Color3.fromRGB(12, 34, 48), sidebarAlpha = 0.20,
		surface = Color3.fromRGB(16, 44, 62), surfaceAlpha = 0.18,
		surfaceAlt = Color3.fromRGB(22, 58, 80),
		border = Color3.fromRGB(70, 130, 160), borderAlpha = 0.84,
		sheen = Color3.fromRGB(200, 240, 255), text = Color3.fromRGB(230, 245, 250),
		muted = Color3.fromRGB(140, 180, 195), accent = Color3.fromRGB(34, 211, 238),
		accentSoft = Color3.fromRGB(20, 60, 80), userBubble = Color3.fromRGB(20, 60, 80),
		danger = Color3.fromRGB(248, 113, 113), success = Color3.fromRGB(74, 222, 128),
		warning = Color3.fromRGB(251, 191, 36),
	},
	emerald = {
		id = "emerald", name = "Emerald",
		bg = Color3.fromRGB(8, 24, 16), bgAlpha = 0.14,
		sidebar = Color3.fromRGB(12, 34, 24), sidebarAlpha = 0.20,
		surface = Color3.fromRGB(16, 44, 32), surfaceAlpha = 0.18,
		surfaceAlt = Color3.fromRGB(22, 58, 42),
		border = Color3.fromRGB(70, 140, 110), borderAlpha = 0.84,
		sheen = Color3.fromRGB(210, 255, 230), text = Color3.fromRGB(230, 250, 240),
		muted = Color3.fromRGB(140, 180, 160), accent = Color3.fromRGB(52, 211, 153),
		accentSoft = Color3.fromRGB(20, 60, 45), userBubble = Color3.fromRGB(20, 60, 45),
		danger = Color3.fromRGB(248, 113, 113), success = Color3.fromRGB(74, 222, 128),
		warning = Color3.fromRGB(251, 191, 36),
	},
	dracula = {
		id = "dracula", name = "Dracula",
		bg = Color3.fromRGB(24, 24, 36), bgAlpha = 0.14,
		sidebar = Color3.fromRGB(32, 32, 48), sidebarAlpha = 0.20,
		surface = Color3.fromRGB(40, 40, 58), surfaceAlpha = 0.18,
		surfaceAlt = Color3.fromRGB(52, 52, 74),
		border = Color3.fromRGB(120, 110, 160), borderAlpha = 0.84,
		sheen = Color3.fromRGB(240, 230, 255), text = Color3.fromRGB(248, 248, 242),
		muted = Color3.fromRGB(170, 165, 190), accent = Color3.fromRGB(255, 121, 198),
		accentSoft = Color3.fromRGB(60, 45, 80), userBubble = Color3.fromRGB(60, 45, 80),
		danger = Color3.fromRGB(255, 85, 85), success = Color3.fromRGB(80, 250, 123),
		warning = Color3.fromRGB(241, 250, 140),
	},
	nord = {
		id = "nord", name = "Nord",
		bg = Color3.fromRGB(22, 28, 38), bgAlpha = 0.14,
		sidebar = Color3.fromRGB(30, 38, 50), sidebarAlpha = 0.20,
		surface = Color3.fromRGB(38, 48, 62), surfaceAlpha = 0.18,
		surfaceAlt = Color3.fromRGB(48, 60, 78),
		border = Color3.fromRGB(100, 120, 150), borderAlpha = 0.84,
		sheen = Color3.fromRGB(220, 235, 255), text = Color3.fromRGB(236, 239, 244),
		muted = Color3.fromRGB(150, 165, 185), accent = Color3.fromRGB(136, 192, 208),
		accentSoft = Color3.fromRGB(45, 60, 80), userBubble = Color3.fromRGB(45, 60, 80),
		danger = Color3.fromRGB(248, 113, 113), success = Color3.fromRGB(74, 222, 128),
		warning = Color3.fromRGB(251, 191, 36),
	},
	rose = {
		id = "rose", name = "Rose Glass",
		bg = Color3.fromRGB(30, 16, 22), bgAlpha = 0.14,
		sidebar = Color3.fromRGB(42, 22, 32), sidebarAlpha = 0.20,
		surface = Color3.fromRGB(54, 30, 42), surfaceAlpha = 0.18,
		surfaceAlt = Color3.fromRGB(70, 40, 54),
		border = Color3.fromRGB(160, 100, 120), borderAlpha = 0.84,
		sheen = Color3.fromRGB(255, 220, 230), text = Color3.fromRGB(252, 238, 242),
		muted = Color3.fromRGB(190, 150, 160), accent = Color3.fromRGB(251, 113, 133),
		accentSoft = Color3.fromRGB(85, 40, 55), userBubble = Color3.fromRGB(85, 40, 55),
		danger = Color3.fromRGB(248, 113, 113), success = Color3.fromRGB(74, 222, 128),
		warning = Color3.fromRGB(251, 191, 36),
	},
	cyberpunk = {
		id = "cyberpunk", name = "Cyberpunk",
		bg = Color3.fromRGB(10, 10, 20), bgAlpha = 0.12,
		sidebar = Color3.fromRGB(16, 16, 32), sidebarAlpha = 0.18,
		surface = Color3.fromRGB(22, 22, 44), surfaceAlpha = 0.16,
		surfaceAlt = Color3.fromRGB(30, 30, 58),
		border = Color3.fromRGB(80, 220, 255), borderAlpha = 0.80,
		sheen = Color3.fromRGB(180, 255, 255), text = Color3.fromRGB(230, 255, 255),
		muted = Color3.fromRGB(130, 170, 180), accent = Color3.fromRGB(0, 229, 255),
		accentSoft = Color3.fromRGB(20, 50, 70), userBubble = Color3.fromRGB(20, 50, 70),
		danger = Color3.fromRGB(255, 45, 85), success = Color3.fromRGB(0, 255, 170),
		warning = Color3.fromRGB(255, 220, 0),
	},
}

local ICON_PACKS = { "lucide", "gravity", "geist", "solar", "craft", "sfsymbols" }

local ONBOARDING_STEPS = {
	{ title = "Welcome and Quick Controls", body = "Toggle with your keybind (default RightShift). The floating pill shows badges: blue count of unread responses, red for errors, amber for pending. Drag the top bar to move. Resize with Settings sliders or presets. Minimize to the pill, close to fully unload." },
	{ title = "Providers and API Keys", body = "Three locked defaults (OpenAI, Google DeepMind, Anthropic) plus one-click Presets and custom cards. Enter an API key, Fetch Models, pick a model. Thinking levels are auto-detected per model, never hardcoded. Custom cards use Pencil to edit and X to close. RPM, RPD and RPMonth limits are enforced." },
	{ title = "Themes and WindUI Icons", body = "Pick from 12 Glass themes. Icons come from WindUI Footagesus Icons (Main-v2) with 6 live-switchable packs: lucide, gravity, geist, solar, craft, sfsymbols. Icons are ImageLabels only, no text fallbacks." },
	{ title = "Chat and Thinking Modes", body = "Thinking Display Mode: Auto-Scroll Fixed Frame smoothly scrolls, or Auto-Sizing Text Frame grows with text. Attach workspace files with the paperclip button. History persists as JSON in workspace." },
	{ title = "Tools", body = "Custom .json tools load from MK-Agent/tools. The agent supports native JSON tool calls and inline TOOL_USE blocks in thinking or text, in parallel, with continuous or Unlimited loops. Includes ask-user, chat-compaction, DuckDuckGo search, Roblox Docs, and Computer-Use with a visible AI cursor." },
	{ title = "Multi-Agent Mode", body = "Enable Multi-Agent Orchestration (warning-gated). Agent A drafts, Agent B reviews and finalizes. They communicate directly, passing context, critiques and tool results. Works on one provider or across two." },
	{ title = "Cleanup and Optimization", body = "One-click Clean Up and Optimize Memory prunes dead connections, finished tweens and stale caches. Closing the UI or re-executing tears everything down via Cleanup:DestroyAll." },
}

local function trim(s)
	if type(s) ~= "string" then
		return ""
	end
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function hexToColor(hex)
	if type(hex) ~= "string" then
		return Color3.fromRGB(96, 165, 250)
	end
	local h = hex:gsub("#", "")
	local r, g, b = h:match("^(%x%x)(%x%x)(%x%x)$")
	if r == nil then
		return Color3.fromRGB(96, 165, 250)
	end
	return Color3.fromRGB(tonumber(r, 16), tonumber(g, 16), tonumber(b, 16))
end

local function make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props or {}) do
		inst[k] = v
	end
	if parent ~= nil then
		inst.Parent = parent
	end
	UI._cleanup.TrackInstance(inst)
	return inst
end

local function glassProps(theme, kind)
	if kind == "window" then
		return { BackgroundColor3 = theme.bg, BackgroundTransparency = theme.bgAlpha }
	elseif kind == "sidebar" then
		return { BackgroundColor3 = theme.sidebar, BackgroundTransparency = theme.sidebarAlpha }
	elseif kind == "surface" then
		return { BackgroundColor3 = theme.surface, BackgroundTransparency = theme.surfaceAlpha }
	elseif kind == "surfaceAlt" then
		return { BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10 }
	end
	return { BackgroundColor3 = theme.surface, BackgroundTransparency = theme.surfaceAlpha }
end

local function addStroke(parent, theme)
	local s = make("UIStroke", { Color = theme.border, Transparency = theme.borderAlpha, Thickness = 1 }, parent)
	return s
end

local function addCorner(parent, radius)
	return make("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function addPadding(parent, l, t, r, b)
	return make("UIPadding", {
		PaddingLeft = UDim.new(0, l or 8), PaddingTop = UDim.new(0, t or 8),
		PaddingRight = UDim.new(0, r or 8), PaddingBottom = UDim.new(0, b or 8),
	}, parent)
end

local function addGradient(parent, c1, c2)
	return make("UIGradient", { Color = ColorSequence.new(c1, c2), Rotation = 90 }, parent)
end

function UI.Init(config, providers, tools, agent, cleanup, http)
	UI._config = config
	UI._providers = providers
	UI._tools = tools
	UI._agent = agent
	UI._cleanup = cleanup
	UI._http = http
	local cfg = config.Get()
	UI._iconPack = cfg.iconPack or "lucide"
	UI._theme = THEMES[cfg.themeId] or THEMES.dark
	return UI
end

function UI.GetTheme()
	return UI._theme
end

function UI.LoadIcons()
	local pack = UI._iconPack or "lucide"
	local url = "https://raw.githubusercontent.com/Footagesus/Icons/main/" .. pack .. "/dist/Icons.lua"
	local ok, raw = pcall(function()
		if UI._http ~= nil and UI._http.Get ~= nil then
			local res = UI._http.Get(url, {})
			if type(res) == "table" and res.success then
				return res.body
			end
		end
		return game:HttpGet(url)
	end)
	if not ok or type(raw) ~= "string" or raw == "" then
		return false
	end
	local okLoad, chunk = pcall(function()
		return loadstring(raw)
	end)
	if not okLoad or type(chunk) ~= "function" then
		return false
	end
	local okCall, data = pcall(chunk)
	if not okCall or type(data) ~= "table" then
		return false
	end
	-- Pack files are direct name -> asset/sprite-table maps. Keep the
	-- pack wrapper so GetIconData also supports the aggregate Main-v2 shape.
	UI._iconData = { [pack] = data }
	UI.RebuildIcons()
	return true
end

local function iconVector(value, defaultX, defaultY)
	if typeof(value) == "Vector2" then
		return value
	end
	if type(value) == "table" then
		return Vector2.new(tonumber(value.X or value[1]) or defaultX, tonumber(value.Y or value[2]) or defaultY)
	end
	return Vector2.new(defaultX, defaultY)
end

local function normalizeIcon(entry)
	if type(entry) == "string" or type(entry) == "number" then
		return { Image = entry }
	end
	if type(entry) ~= "table" then
		return nil
	end
	local metadata = entry
	if entry[1] ~= nil then
		metadata = type(entry[2]) == "table" and entry[2] or {}
	end
	local image = entry.Image or entry.image or entry.assetId or entry.AssetId or entry.id or metadata.Image or metadata.image
	if image == nil and entry[1] ~= nil then
		image = entry[1]
	end
	if image == nil then
		return nil
	end
	return {
		Image = image,
		ImageRectSize = metadata.ImageRectSize or metadata.rectSize or metadata.size or entry.ImageRectSize,
		ImageRectPosition = metadata.ImageRectPosition or metadata.ImageRectOffset or metadata.rectOffset or metadata.offset or entry.ImageRectPosition,
	}
end

function UI.GetIconData(iconName)
	local data = UI._iconData
	if type(data) ~= "table" then
		return nil
	end
	local entry = nil
	local packData = type(data.Icons) == "table" and data.Icons[UI._iconPack] or nil
	if type(packData) == "table" then
		entry = type(packData.Icons) == "table" and packData.Icons[iconName] or packData[iconName]
	end
	if entry == nil and type(data[UI._iconPack]) == "table" then
		entry = data[UI._iconPack][iconName]
	end
	if entry == nil then
		entry = data[iconName]
	end
	if entry == nil and type(data.Icon) == "function" then
		local ok, result = pcall(function()
			return data.Icon(iconName, UI._iconPack, false)
		end)
		if ok then
			entry = result
		end
	end
	return normalizeIcon(entry)
end

function UI.SetIconImage(img, iconName)
	if img == nil then
		return
	end
	local data = UI.GetIconData(iconName)
	if data == nil then
		img.Image = ""
		return
	end
	local id = tostring(data.Image)
	if not id:match("^rbxassetid://") then
		id = "rbxassetid://" .. id
	end
	img.Image = id
	if data.ImageRectSize ~= nil then
		img.ImageRectSize = iconVector(data.ImageRectSize, 24, 24)
	end
	if data.ImageRectPosition ~= nil then
		img.ImageRectOffset = iconVector(data.ImageRectPosition, 0, 0)
	end
end

function UI.ChangeIcon(img, iconName)
	for _, entry in ipairs(UI._icons) do
		if entry.image == img then
			entry.name = iconName
		end
	end
	UI.SetIconImage(img, iconName)
end

function UI.CreateIcon(parent, iconName, size, color, zIndex)
	local img = make("ImageLabel", {
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		ImageTransparency = 0,
		ZIndex = zIndex or 5,
		Active = false,
		Selectable = false,
	}, parent)
	table.insert(UI._icons, { image = img, name = iconName, color = color })
	UI.SetIconImage(img, iconName)
	if color ~= nil then
		img.ImageColor3 = color
	end
	return img
end

function UI.ApplyTheme(themeId)
	local t = THEMES[themeId]
	if t == nil then
		return
	end
	UI._theme = t
	local cfg = UI._config.Get()
	cfg.themeId = themeId
	UI._config.Save()
	UI.RefreshTheme()
end

function UI.RefreshTheme()
	if UI._window == nil then
		return
	end
	local theme = UI._theme
	UI._window.BackgroundColor3 = theme.bg
	UI._window.BackgroundTransparency = theme.bgAlpha
	if UI._sidebar ~= nil then
		UI._sidebar.BackgroundColor3 = theme.sidebar
		UI._sidebar.BackgroundTransparency = theme.sidebarAlpha
	end
	UI.RefreshProviderCards()
end

function UI.ApplyIconPack(pack)
	UI._iconPack = pack
	local cfg = UI._config.Get()
	cfg.iconPack = pack
	UI._config.Save()
	UI._iconData = nil
	task.spawn(function()
		UI.LoadIcons()
	end)
end

function UI.RebuildIcons()
	for _, entry in ipairs(UI._icons) do
		if entry.image ~= nil and entry.image.Parent ~= nil then
			UI.SetIconImage(entry.image, entry.name)
			if entry.color ~= nil then
				entry.image.ImageColor3 = entry.color
			end
		end
	end
end

function UI.Notify(kind, title, msg)
	if UI._screenGui == nil then
		return
	end
	local theme = UI._theme
	local holder = UI._screenGui:FindFirstChild("Toasts")
	if holder == nil then
		return
	end
	local color = theme.accent
	if kind == "success" then
		color = theme.success
	elseif kind == "warning" then
		color = theme.warning
	elseif kind == "error" then
		color = theme.danger
	end
	local toast = make("Frame", {
		Size = UDim2.fromOffset(300, 72),
		BackgroundColor3 = theme.surface,
		BackgroundTransparency = theme.surfaceAlpha,
		BorderSizePixel = 0,
		Position = UDim2.new(1, 320, 0, 10),
		ZIndex = 200,
		Active = true,
	}, holder)
	addCorner(toast, 12)
	addStroke(toast, theme)
	addPadding(toast, 10, 8, 10, 8)
	local accentBar = make("Frame", { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = color, BackgroundTransparency = 0, BorderSizePixel = 0, ZIndex = 201 }, toast)
	addCorner(accentBar, 2)
	local titleLbl = make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 20), BackgroundTransparency = 1,
		Text = tostring(title or kind), TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 202,
	}, toast)
	local msgLbl = make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 36), BackgroundTransparency = 1,
		Text = tostring(msg or ""), TextColor3 = theme.muted,
		Font = Enum.Font.Gotham, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true,
		ZIndex = 202,
	}, toast)
	msgLbl.Position = UDim2.new(0, 8, 0, 24)
	local conn = toast.MouseButton1Click:Connect(function()
		toast:Destroy()
	end)
	UI._cleanup.TrackConnection(conn)
	local tw = TweenService:Create(toast, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.new(1, -310, 0, 10) })
	UI._cleanup.TrackTween(tw)
	tw:Play()
	task.delay(5, function()
		if toast.Parent ~= nil then
			local fade = TweenService:Create(toast, TweenInfo.new(0.3), { Position = UDim2.new(1, 320, 0, 10) })
			UI._cleanup.TrackTween(fade)
			fade:Play()
			fade.Completed:Wait()
			toast:Destroy()
		end
	end)
	if kind == "error" then
		UI.SetError(true)
	end
end

function UI.UpdateBadges()
	if UI._badgeBlue == nil then
		return
	end
	local showBlue = UI._responseCount > 0
	UI._badgeBlue.Visible = showBlue
	if showBlue then
		local n = UI._responseCount
		if n > 9 then
			UI._badgeBlueLabel.Text = "9+"
		else
			UI._badgeBlueLabel.Text = tostring(n)
		end
	end
	UI._badgeRed.Visible = UI._hasError
	UI._badgeAmber.Visible = UI._isPending
	local y = 0
	if showBlue then
		UI._badgeBlue.Position = UDim2.new(1, -26, 0, y)
		y = y + 22
	end
	if UI._hasError then
		UI._badgeRed.Position = UDim2.new(1, -20, 0, y)
		y = y + 18
	end
	if UI._isPending then
		UI._badgeAmber.Position = UDim2.new(1, -20, 0, y)
	end
end

function UI.IncrementResponseCount()
	UI._responseCount = UI._responseCount + 1
	UI.UpdateBadges()
end

function UI.ClearResponseCount()
	UI._responseCount = 0
	UI.UpdateBadges()
end

function UI.SetError(has)
	UI._hasError = has
	UI.UpdateBadges()
end

function UI.SetPending(pending)
	UI._isPending = pending
	UI.UpdateBadges()
end

function UI.SetSendState(pending)
	if UI._sendBtn == nil then
		return
	end
	UI._sendBtn.Text = pending and "Stop" or "Send"
	UI._sendBtn.BackgroundColor3 = pending and UI._theme.danger or UI._theme.accent
end

local TYPING_FRAMES = {
	{ 1 }, { 2, 4 }, { 3, 5, 7 }, { 6, 8 }, { 9 },
}
local THINKING_FRAMES = {
	{ 4 }, { 5 }, { 6 },
}

local function applyIndicatorFrame(cells, activeSet, theme)
	for i, cell in ipairs(cells) do
		local target = 0.82
		for _, a in ipairs(activeSet) do
			if a == i then
				target = 0.15
				break
			end
		end
		local tw = TweenService:Create(cell, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { BackgroundTransparency = target })
		UI._cleanup.TrackTween(tw)
		tw:Play()
	end
end

function UI.StartIndicator(mode)
	if UI._indicatorMode == mode then
		return
	end
	UI._indicatorMode = mode
	UI._indicatorToken = UI._indicatorToken + 1
	local token = UI._indicatorToken
	local cells = UI._indicatorCells
	if #cells == 0 then
		return
	end
	task.spawn(function()
		while UI._indicatorToken == token and UI._indicatorMode == mode do
			local frames = (mode == "typing") and TYPING_FRAMES or THINKING_FRAMES
			for _, frame in ipairs(frames) do
				if UI._indicatorToken ~= token or UI._indicatorMode ~= mode then
					break
				end
				applyIndicatorFrame(cells, frame, UI._theme)
				task.wait(0.25)
			end
			if UI._indicatorToken == token and UI._indicatorMode == mode then
				task.wait(0.5)
			end
		end
	end)
end

function UI.StopIndicator()
	UI._indicatorMode = "idle"
	UI._indicatorToken = UI._indicatorToken + 1
	for _, cell in ipairs(UI._indicatorCells) do
		local tw = TweenService:Create(cell, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { BackgroundTransparency = 0.82 })
		UI._cleanup.TrackTween(tw)
		tw:Play()
	end
end

function UI.SetTyping(on)
	if on then
		UI.StartIndicator("typing")
	else
		if UI._indicatorMode == "typing" then
			UI.StopIndicator()
		end
	end
end

function UI.SetThinking(on)
	if on then
		UI.StartIndicator("thinking")
	else
		if UI._indicatorMode == "thinking" then
			UI.StopIndicator()
		end
	end
end

function UI.SetCursorVisible(visible)
	UI._cursorVisible = visible
	if UI._cursor ~= nil then
		UI._cursor.Visible = visible
	end
	if UI._cursorTag ~= nil then
		UI._cursorTag.Visible = visible
	end
end

function UI.GetCursorPosition()
	return UI._cursorPos.X, UI._cursorPos.Y
end

function UI.MoveCursor(x, y, instant)
	UI._cursorPos = Vector2.new(x, y)
	if UI._cursor == nil then
		return
	end
	UI.SetCursorVisible(true)
	local target = UDim2.fromOffset(x, y)
	if instant then
		UI._cursor.Position = target
		if UI._cursorTag ~= nil then
			UI._cursorTag.Position = UDim2.fromOffset(x + 14, y + 14)
		end
	else
		local tw = TweenService:Create(UI._cursor, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = target })
		UI._cleanup.TrackTween(tw)
		tw:Play()
		if UI._cursorTag ~= nil then
			local tw2 = TweenService:Create(UI._cursorTag, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(x + 14, y + 14) })
			UI._cleanup.TrackTween(tw2)
			tw2:Play()
		end
	end
end

function UI.CursorClickRipple()
	if UI._cursor == nil or UI._screenGui == nil then
		return
	end
	local theme = UI._theme
	local ripple = make("Frame", {
		Size = UDim2.fromOffset(12, 12),
		Position = UDim2.fromOffset(UI._cursorPos.X - 6, UI._cursorPos.Y - 6),
		BackgroundColor3 = theme.accent,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		ZIndex = 999,
		Active = false,
	}, UI._screenGui)
	addCorner(ripple, 6)
	local tw = TweenService:Create(ripple, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(48, 48),
		Position = UDim2.fromOffset(UI._cursorPos.X - 24, UI._cursorPos.Y - 24),
		BackgroundTransparency = 1,
	})
	UI._cleanup.TrackTween(tw)
	tw:Play()
	tw.Completed:Connect(function()
		ripple:Destroy()
	end)
end

function UI.Mount()
	UI.BuildScreenGui()
	UI.BuildWindow()
	UI.BuildSidebar()
	UI.BuildChatView()
	UI.BuildSettingsView()
	UI.BuildPill()
	UI.BuildCursor()
	UI.BuildToasts()
	task.spawn(function()
		UI.LoadIcons()
	end)
	UI.ApplyTheme(UI._config.Get().themeId or "dark")
	UI.RefreshChatList()
	UI.RefreshProviderCards()
	UI.LoadHistoryIntoFeed()
	if UI._config.Get().hasCompletedOnboarding ~= true then
		UI.ShowOnboarding()
	end
	UI.BindToggleKey()
end

function UI.Destroy()
	UI.SaveAllDrafts()
	UI._cleanup.DestroyAll()
	if UI._screenGui ~= nil then
		pcall(function()
			UI._screenGui:Destroy()
		end)
	end
	UI._screenGui = nil
	UI._window = nil
	UI._icons = {}
end

function UI.BuildScreenGui()
	local old = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local gui = make("ScreenGui", {
		Name = "MKAgentGui",
		ResetOnSpawn = false,
		DisplayOrder = 100,
		IgnoreGuiInset = false,
	}, old)
	UI._screenGui = gui
end

function UI.BuildToasts()
	local holder = make("Frame", {
		Name = "Toasts",
		Size = UDim2.new(0, 320, 1, 0),
		Position = UDim2.new(1, -320, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 200,
	}, UI._screenGui)
	local layout = make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, holder)
	holder.Visible = true
end

function UI.BuildWindow()
	local cfg = UI._config.Get()
	local theme = UI._theme
	local w = cfg.window.width or 980
	local h = cfg.window.height or 640
	local win = make("Frame", {
		Name = "Window",
		Size = UDim2.fromOffset(w, h),
		Position = UDim2.new(0.5, -w / 2, 0.5, -h / 2),
		BackgroundColor3 = theme.bg,
		BackgroundTransparency = theme.bgAlpha,
		BorderSizePixel = 0,
		Active = true,
		ZIndex = 10,
	}, UI._screenGui)
	addCorner(win, 16)
	addStroke(win, theme)
	local sheen = make("Frame", { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = theme.sheen, BackgroundTransparency = 0.85, BorderSizePixel = 0, ZIndex = 11 }, win)
	UI._window = win
	UI.BuildTopbar()
	UI.MakeDraggable(win, win:FindFirstChild("Topbar"))
	UI.BuildResizeHandle()
end

function UI.BuildTopbar()
	local theme = UI._theme
	local top = make("Frame", {
		Name = "Topbar",
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = theme.surface,
		BackgroundTransparency = theme.surfaceAlpha,
		BorderSizePixel = 0,
		ZIndex = 12,
	}, UI._window)
	addCorner(top, 16)
	local brand = make("TextLabel", {
		Size = UDim2.new(0, 200, 1, 0), Position = UDim2.new(0, 12, 0, 0),
		BackgroundTransparency = 1, Text = "MK-Agent",
		TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 13,
	}, top)
	UI.CreateIcon(top, "sparkles", 22, theme.accent, 13).Position = UDim2.new(0, 100, 0.5, -11)
	local closeBtn = make("TextButton", {
		Size = UDim2.fromOffset(32, 32), Position = UDim2.new(1, -40, 0.5, -16),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "", TextColor3 = theme.danger, Font = Enum.Font.GothamBold, TextSize = 14,
		ZIndex = 13, AutoButtonColor = true,
	}, top)
	UI.CreateIcon(closeBtn, "x", 16, theme.danger, 14).Position = UDim2.new(0.5, -8, 0.5, -8)
	addCorner(closeBtn, 8)
	local minBtn = make("TextButton", {
		Size = UDim2.fromOffset(32, 32), Position = UDim2.new(1, -76, 0.5, -16),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "", TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 16,
		ZIndex = 13, AutoButtonColor = true,
	}, top)
	UI.CreateIcon(minBtn, "minus", 16, theme.text, 14).Position = UDim2.new(0.5, -8, 0.5, -8)
	addCorner(minBtn, 8)
	UI._cleanup.TrackConnection(closeBtn.MouseButton1Click:Connect(function()
		UI.SaveAllDrafts()
		UI.Destroy()
	end))
	UI._cleanup.TrackConnection(minBtn.MouseButton1Click:Connect(function()
		UI.SaveAllDrafts()
		UI.Minimize()
	end))
end

function UI.MakeDraggable(frame, handle)
	if handle == nil then
		return
	end
	local dragging = false
	local dragStart = Vector2.new(0, 0)
	local startPos = UDim2.new(0, 0, 0, 0)
	UI._cleanup.TrackConnection(handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = frame.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end))
	UI._cleanup.TrackConnection(UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end))
end

function UI.BuildResizeHandle()
	local theme = UI._theme
	local handle = make("TextButton", {
		Name = "ResizeHandle",
		Size = UDim2.fromOffset(20, 20), Position = UDim2.new(1, -20, 1, -20),
		BackgroundTransparency = 1, Text = "", ZIndex = 30,
	}, UI._window)
	local resizing = false
	local startSize = Vector2.new(0, 0)
	local startPos = Vector2.new(0, 0)
	UI._cleanup.TrackConnection(handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			resizing = true
			startSize = Vector2.new(UI._window.Size.X.Offset, UI._window.Size.Y.Offset)
			startPos = input.Position
		end
	end))
	UI._cleanup.TrackConnection(UserInputService.InputChanged:Connect(function(input)
		if resizing and input.UserInputType == Enum.UserInputType.MouseMovement then
			local delta = input.Position - startPos
			local nw = math.clamp(startSize.X + delta.X, 640, 1400)
			local nh = math.clamp(startSize.Y + delta.Y, 420, 900)
			UI._window.Size = UDim2.fromOffset(nw, nh)
		end
	end))
	UI._cleanup.TrackConnection(UserInputService.InputEnded:Connect(function(input)
		if resizing and input.UserInputType == Enum.UserInputType.MouseButton1 then
			resizing = false
			local cfg = UI._config.Get()
			cfg.window.width = UI._window.Size.X.Offset
			cfg.window.height = UI._window.Size.Y.Offset
			UI._config.Save()
		end
	end))
end

function UI.SetWindowSize(w, h)
	if UI._window == nil then
		return
	end
	UI._window.Size = UDim2.fromOffset(w, h)
	local cfg = UI._config.Get()
	cfg.window.width = w
	cfg.window.height = h
	UI._config.Save()
end

function UI.Minimize()
	if UI._window ~= nil then
		UI._window.Visible = false
	end
	if UI._pill ~= nil then
		UI._pill.Visible = true
	end
end

function UI.Restore()
	if UI._window ~= nil then
		UI._window.Visible = true
	end
	if UI._pill ~= nil then
		UI._pill.Visible = false
	end
	UI.ClearResponseCount()
	UI.SetError(false)
end

function UI.Toggle()
	if UI._window ~= nil and UI._window.Visible then
		UI.Minimize()
	else
		UI.Restore()
	end
end

function UI.BindToggleKey()
	UI._cleanup.TrackConnection(UserInputService.InputBegan:Connect(function(input, gpe)
		if gpe then
			return
		end
		local cfg = UI._config.Get()
		local keyName = cfg.toggleKey or "RightShift"
		local ok, keyCode = pcall(function()
			return Enum.KeyCode[keyName]
		end)
		if ok and input.KeyCode == keyCode then
			UI.Toggle()
		end
	end))
end

function UI.BuildSidebar()
	local theme = UI._theme
	local side = make("Frame", {
		Name = "Sidebar",
		Size = UDim2.new(0, 220, 1, -44),
		Position = UDim2.new(0, 0, 0, 44),
		BackgroundColor3 = theme.sidebar,
		BackgroundTransparency = theme.sidebarAlpha,
		BorderSizePixel = 0,
		ZIndex = 12,
	}, UI._window)
	UI._sidebar = side
	local newBtn = make("TextButton", {
		Size = UDim2.new(1, -16, 0, 36), Position = UDim2.new(0, 8, 0, 8),
		BackgroundColor3 = theme.accent, BackgroundTransparency = 0.10,
		Text = "New Chat", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 13, ZIndex = 13,
	}, side)
	addCorner(newBtn, 10)
	UI.CreateIcon(newBtn, "plus", 15, theme.text, 14).Position = UDim2.new(0, 10, 0.5, -7.5)
	UI._cleanup.TrackConnection(newBtn.MouseButton1Click:Connect(function()
		UI.SaveAllDrafts()
		UI._agent.NewChat()
		UI.ClearFeed()
		UI.RefreshChatList()
		UI.Notify("success", "New chat", "Started a new chat.")
	end))
	local list = make("ScrollingFrame", {
		Size = UDim2.new(1, -16, 1, -120), Position = UDim2.new(0, 8, 0, 52),
		BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 4, ZIndex = 13,
	}, side)
	UI._chatList = list
	local layout = make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local settingsBtn = make("TextButton", {
		Size = UDim2.new(1, -16, 0, 36), Position = UDim2.new(0, 8, 1, -44),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "Settings", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 13, ZIndex = 13,
	}, side)
	addCorner(settingsBtn, 10)
	UI.CreateIcon(settingsBtn, "settings", 18, theme.text, 14).Position = UDim2.new(0, 10, 0.5, -9)
	UI._cleanup.TrackConnection(settingsBtn.MouseButton1Click:Connect(function()
		UI.SaveAllDrafts()
		UI.ShowSettings()
	end))
end

function UI.RefreshChatList()
	if UI._chatList == nil then
		return
	end
	for _, child in ipairs(UI._chatList:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local cfg = UI._config.Get()
	local theme = UI._theme
	for _, chat in pairs(cfg.chats) do
		local btn = make("TextButton", {
			Size = UDim2.new(1, 0, 0, 32),
			BackgroundColor3 = theme.surface, BackgroundTransparency = theme.surfaceAlpha,
			Text = tostring(chat.title or "Chat"),
			TextColor3 = theme.text, Font = Enum.Font.Gotham, TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 14,
		}, UI._chatList)
		addCorner(btn, 8)
		addPadding(btn, 8, 4, 8, 4)
		local cid = chat.id
		UI._cleanup.TrackConnection(btn.MouseButton1Click:Connect(function()
			UI.SaveAllDrafts()
			UI._agent.LoadChat(cid)
			UI.ClearFeed()
			UI.LoadHistoryIntoFeed()
			UI.ShowChat()
		end))
	end
end

function UI.BuildChatView()
	local theme = UI._theme
	local view = make("Frame", {
		Name = "ChatView",
		Size = UDim2.new(1, -220, 1, -44),
		Position = UDim2.new(0, 220, 0, 44),
		BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 12,
	}, UI._window)
	UI._chatView = view
	UI.BuildFeed(view)
	UI.BuildComposer(view)
	UI.BuildIndicator(view)
end

function UI.BuildFeed(view)
	local theme = UI._theme
	local feed = make("ScrollingFrame", {
		Name = "Feed",
		Size = UDim2.new(1, -24, 1, -110),
		Position = UDim2.new(0, 12, 0, 8),
		BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 4, CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 13,
	}, view)
	UI._feed = feed
	make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, feed)
	addPadding(feed, 4, 4, 4, 4)
end

function UI.BuildIndicator(view)
	local theme = UI._theme
	local holder = make("Frame", {
		Name = "Indicator",
		Size = UDim2.fromOffset(60, 60),
		Position = UDim2.new(0, 12, 1, -170),
		BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 14,
	}, view)
	UI._indicatorCells = {}
	for i = 1, 9 do
		local col = (i - 1) % 3
		local row = math.floor((i - 1) / 3)
		local cell = make("Frame", {
			Size = UDim2.fromOffset(16, 16),
			Position = UDim2.fromOffset(col * 20, row * 20),
			BackgroundColor3 = theme.accent,
			BackgroundTransparency = 0.82,
			BorderSizePixel = 0, ZIndex = 15,
		}, holder)
		addCorner(cell, 4)
		UI._indicatorCells[i] = cell
	end
end

function UI.BuildComposer(view)
	local theme = UI._theme
	local bar = make("Frame", {
		Name = "Composer",
		Size = UDim2.new(1, -24, 0, 56),
		Position = UDim2.new(0, 12, 1, -64),
		BackgroundColor3 = theme.surface,
		BackgroundTransparency = theme.surfaceAlpha,
		BorderSizePixel = 0, ZIndex = 13,
	}, view)
	addCorner(bar, 14)
	addStroke(bar, theme)
	local attachBtn = make("TextButton", {
		Size = UDim2.fromOffset(36, 36), Position = UDim2.new(0, 8, 0.5, -18),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "", ZIndex = 14,
	}, bar)
	addCorner(attachBtn, 10)
	UI.CreateIcon(attachBtn, "paperclip", 20, theme.text, 15).Position = UDim2.new(0.5, -10, 0.5, -10)
	UI._cleanup.TrackConnection(attachBtn.MouseButton1Click:Connect(function()
		UI.ShowFilePicker()
	end))
	local input = make("TextBox", {
		Size = UDim2.new(1, -110, 1, -12), Position = UDim2.new(0, 52, 0, 6),
		BackgroundTransparency = 1, Text = "",
		TextColor3 = theme.text, Font = Enum.Font.Gotham, TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true, ClearTextOnFocus = false, MultiLine = true,
		PlaceholderText = "Message MK-Agent...", PlaceholderColor3 = theme.muted,
		ZIndex = 14,
	}, bar)
	UI._composerInput = input
	local sendBtn = make("TextButton", {
		Size = UDim2.fromOffset(44, 36), Position = UDim2.new(1, -52, 0.5, -18),
		BackgroundColor3 = theme.accent, BackgroundTransparency = 0.10,
		Text = "Send", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 13, ZIndex = 14,
	}, bar)
	addCorner(sendBtn, 10)
	UI._sendBtn = sendBtn
	UI._cleanup.TrackConnection(sendBtn.MouseButton1Click:Connect(function()
		UI.OnSendPressed()
	end))
	UI._cleanup.TrackConnection(input.FocusLost:Connect(function(enterPressed)
		if enterPressed and not UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then
			UI.OnSendPressed()
		end
	end))
	local chips = make("Frame", {
		Name = "Chips",
		Size = UDim2.new(1, -24, 0, 28),
		Position = UDim2.new(0, 12, 1, -96),
		BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 13,
	}, view)
	UI._chips = chips
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, FillDirection = Enum.FillDirection.Horizontal }, chips)
end

function UI.OnSendPressed()
	if UI._agent.IsRunning() then
		UI._agent.Stop()
		UI.Notify("info", "Stopping", "Stop requested.")
		return
	end
	local text = trim(UI._composerInput.Text)
	if text == "" and #UI._attachments == 0 then
		return
	end
	UI._composerInput.Text = ""
	local atts = UI._attachments
	UI._attachments = {}
	UI.RefreshChips()
	local cfg = UI._config.Get()
	if cfg.multiAgent.enabled then
		UI._agent.RunMultiAgent(text, atts)
	else
		UI._agent.SendMessage(text, atts)
	end
end

function UI.RefreshChips()
	if UI._chips == nil then
		return
	end
	for _, child in ipairs(UI._chips:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local theme = UI._theme
	for i, att in ipairs(UI._attachments) do
		local chip = make("TextButton", {
			Size = UDim2.fromOffset(140, 24),
			BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
			Text = tostring(att.name) .. "  X",
			TextColor3 = theme.text, Font = Enum.Font.Gotham, TextSize = 11, ZIndex = 14,
		}, UI._chips)
		addCorner(chip, 12)
		local idx = i
		UI._cleanup.TrackConnection(chip.MouseButton1Click:Connect(function()
			table.remove(UI._attachments, idx)
			UI.RefreshChips()
		end))
	end
end

function UI.ClearFeed()
	if UI._feed == nil then
		return
	end
	for _, child in ipairs(UI._feed:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	UI._lastAssistantFrame = nil
	UI._lastThinkingLabel = nil
	UI._lastToolsLabel = nil
end

function UI.LoadHistoryIntoFeed()
	local history = UI._agent.GetHistory()
	for _, m in ipairs(history) do
		if m.role == "user" then
			UI.AddUserMessage(tostring(m.content or ""), true)
		elseif m.role == "assistant" then
			UI.AddAssistantMessage(tostring(m.content or ""), "", nil, true)
		end
	end
end

function UI.AddUserMessage(text, silent)
	if UI._feed == nil then
		return
	end
	local theme = UI._theme
	local bubble = make("Frame", {
		Size = UDim2.new(0.7, 0, 0, 0),
		Position = UDim2.new(1, 0, 0, 0),
		BackgroundColor3 = theme.userBubble,
		BackgroundTransparency = 0.10,
		BorderSizePixel = 0, ZIndex = 14,
		AutomaticSize = Enum.AutomaticSize.Y,
	}, UI._feed)
	addCorner(bubble, 12)
	addPadding(bubble, 10, 8, 10, 8)
	make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, bubble)
	local lbl = make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1, Text = tostring(text),
		TextColor3 = theme.text, Font = Enum.Font.Gotham, TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 15, LayoutOrder = 1,
	}, bubble)
	UI.ScrollFeedToBottom()
	if not silent then
		UI.SetError(false)
	end
end

function UI.AddAssistantMessage(text, thinking, agentLabel, silent)
	if UI._feed == nil then
		return
	end
	local theme = UI._theme
	local frame = make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundColor3 = theme.surface,
		BackgroundTransparency = theme.surfaceAlpha,
		BorderSizePixel = 0, ZIndex = 14,
		AutomaticSize = Enum.AutomaticSize.Y,
	}, UI._feed)
	addCorner(frame, 12)
	addStroke(frame, theme)
	addPadding(frame, 10, 8, 10, 8)
	make("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, frame)
	local header = make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1, Text = tostring(agentLabel or "Assistant"),
		TextColor3 = theme.muted, Font = Enum.Font.GothamBold, TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 15, LayoutOrder = 1,
	}, frame)
	local body = make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 2,
		BackgroundTransparency = 1, Text = tostring(text or ""),
		TextColor3 = theme.text, Font = Enum.Font.Gotham, TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 15,
	}, frame)
	UI._lastAssistantFrame = frame
	UI._lastThinkingLabel = nil
	UI._lastThinkingFrame = nil
	UI._lastToolsLabel = nil
	UI._lastToolsDetail = nil
	UI._lastToolsExpanded = false
	if thinking ~= nil and trim(thinking) ~= "" then
		UI.AppendThinking(thinking)
	end
	UI.ScrollFeedToBottom()
end

function UI.AppendThinking(text)
	if UI._lastAssistantFrame == nil then
		return
	end
	local theme = UI._theme
	local cfg = UI._config.Get()
	if UI._lastThinkingLabel == nil then
		local thinkFrame = make("Frame", {
			Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 3,
			BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
			BorderSizePixel = 0, ZIndex = 15, AutomaticSize = Enum.AutomaticSize.Y,
		}, UI._lastAssistantFrame)
		addCorner(thinkFrame, 8)
		addPadding(thinkFrame, 8, 6, 8, 6)
		make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, thinkFrame)
		local lbl = make("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			BackgroundTransparency = 1, Text = "",
			TextColor3 = theme.muted, Font = Enum.Font.Code, TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
			TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 16,
		}, thinkFrame)
		UI._lastThinkingLabel = lbl
		UI._lastThinkingFrame = thinkFrame
	end
	UI._lastThinkingLabel.Text = UI._lastThinkingLabel.Text .. tostring(text) .. "\n"
	if cfg.thinkingDisplayMode == "autoscroll" and UI._feed ~= nil then
		UI.ScrollFeedToBottom()
	end
end

function UI.AddToolCalls(calls)
	if UI._lastAssistantFrame == nil then
		return
	end
	local theme = UI._theme
	if UI._lastToolsLabel == nil then
		local tray = make("TextButton", {
			Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 4,
			BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
			Text = "Tools Used (0)", TextColor3 = theme.text,
			Font = Enum.Font.GothamBold, TextSize = 11, ZIndex = 15,
		}, UI._lastAssistantFrame)
		addCorner(tray, 8)
		UI._lastToolsLabel = tray
		UI._lastToolsExpanded = false
		UI._cleanup.TrackConnection(tray.MouseButton1Click:Connect(function()
			UI._lastToolsExpanded = not UI._lastToolsExpanded
			if UI._lastToolsDetail ~= nil then
				UI._lastToolsDetail.Visible = UI._lastToolsExpanded
			end
		end))
	end
	UI._lastToolsLabel.Text = "Tools Used (" .. tostring(#calls) .. ")"
	local detail = UI._lastToolsDetail
	if detail == nil or detail.Parent ~= UI._lastAssistantFrame then
		detail = make("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 5,
			BackgroundTransparency = 1, Text = "",
			TextColor3 = theme.muted, Font = Enum.Font.Code, TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
			TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Visible = false, ZIndex = 15,
		}, UI._lastAssistantFrame)
		UI._lastToolsDetail = detail
	end
	local lines = {}
	for _, c in ipairs(calls) do
		local ok, raw = pcall(function()
			return HttpService:JSONEncode(c.args or {})
		end)
		table.insert(lines, tostring(c.name) .. " " .. (ok and raw or "{}"))
	end
	detail.Text = table.concat(lines, "\n")
end

function UI.UpdateToolResults(results)
	if UI._lastToolsDetail == nil then
		return
	end
	local lines = {}
	for _, r in ipairs(results) do
		table.insert(lines, tostring(r.name) .. ": " .. tostring(r.result):sub(1, 500))
	end
	UI._lastToolsDetail.Text = table.concat(lines, "\n")
	UI._lastToolsDetail.Visible = true
	UI._lastToolsExpanded = true
end

function UI.ScrollFeedToBottom()
	if UI._feed == nil then
		return
	end
	task.defer(function()
		if UI._feed ~= nil then
			local canvas = UI._feed.AbsoluteCanvasSize
			local window = UI._feed.AbsoluteWindowSize
			local canvasY = canvas ~= nil and canvas.Y or 0
			local windowY = window ~= nil and window.Y or 0
			UI._feed.CanvasPosition = Vector2.new(0, math.max(0, canvasY - windowY))
		end
	end)
end

function UI.AskUser(question, options)
	UI.SetPending(true)
	if UI._feed == nil then
		UI.SetPending(false)
		return "UI is not ready."
	end
	local theme = UI._theme
	local card = make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundColor3 = theme.surface,
		BackgroundTransparency = theme.surfaceAlpha,
		BorderSizePixel = 0, ZIndex = 16, AutomaticSize = Enum.AutomaticSize.Y,
	}, UI._feed)
	addCorner(card, 12)
	addStroke(card, theme)
	addPadding(card, 10, 8, 10, 8)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, card)
	local q = make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1, Text = tostring(question),
		TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 17, LayoutOrder = 1,
	}, card)
	local btnHolder = make("Frame", {
		Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 2,
		BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 17,
		AutomaticSize = Enum.AutomaticSize.Y,
	}, card)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, btnHolder)
	local answered = false
	local co = coroutine.running()
	local result = nil
	local function finish(val)
		if answered then
			return
		end
		answered = true
		result = val
		UI.SetPending(false)
		card:Destroy()
		if co ~= nil and coroutine.status(co) == "suspended" then
			coroutine.resume(co, val)
		end
	end
	for _, opt in ipairs(options or {}) do
		local optStr = tostring(opt)
		local btn = make("TextButton", {
			Size = UDim2.new(1, 0, 0, 30),
			BackgroundColor3 = theme.accentSoft, BackgroundTransparency = 0.10,
			Text = optStr, TextColor3 = theme.text,
			Font = Enum.Font.Gotham, TextSize = 12, ZIndex = 18,
		}, btnHolder)
		addCorner(btn, 8)
		UI._cleanup.TrackConnection(btn.MouseButton1Click:Connect(function()
			finish(optStr)
		end))
	end
	local answerRow = make("Frame", {
		Size = UDim2.new(1, 0, 0, 32), LayoutOrder = 3,
		BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 17,
	}, card)
	make("UIListLayout", {
		Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
	}, answerRow)
	local custom = make("TextBox", {
		Size = UDim2.new(1, -70, 1, 0), LayoutOrder = 1,
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "", TextColor3 = theme.text,
		Font = Enum.Font.Gotham, TextSize = 12, PlaceholderText = "Custom answer...",
		PlaceholderColor3 = theme.muted, ClearTextOnFocus = false, ZIndex = 18,
	}, answerRow)
	addCorner(custom, 8)
	local submit = make("TextButton", {
		Size = UDim2.fromOffset(62, 32), LayoutOrder = 2,
		BackgroundColor3 = theme.accent, BackgroundTransparency = 0.10,
		Text = "Submit", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 18,
	}, answerRow)
	addCorner(submit, 8)
	UI._cleanup.TrackConnection(submit.MouseButton1Click:Connect(function()
		finish(custom.Text)
	end))
	UI._cleanup.TrackConnection(custom.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			finish(custom.Text)
		end
	end))
	UI.ScrollFeedToBottom()
	if answered then
		return result or ""
	end
	-- Tools run in spawned threads. If a direct caller cannot yield, fail
	-- cleanly instead of leaving a pending card and a stuck agent loop.
	local okYield, yieldErr = pcall(function()
		coroutine.yield()
	end)
	if not okYield then
		if not answered then
			answered = true
			card:Destroy()
			UI.SetPending(false)
		end
		return "ask_user could not wait for an answer: " .. tostring(yieldErr)
	end
	return result or ""
end

function UI.BuildPill()
	local theme = UI._theme
	local pill = make("TextButton", {
		Name = "Pill",
		Size = UDim2.fromOffset(64, 64),
		Position = UDim2.new(1, -80, 1, -80),
		BackgroundColor3 = theme.accent,
		BackgroundTransparency = 0.10,
		Text = "AI",
		TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 18,
		ZIndex = 150, Visible = false,
	}, UI._screenGui)
	addCorner(pill, 32)
	addStroke(pill, theme)
	UI._pill = pill
	UI._cleanup.TrackConnection(pill.MouseButton1Click:Connect(function()
		UI.Restore()
	end))
	local blue = make("Frame", {
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = Color3.fromRGB(59, 130, 246),
		BackgroundTransparency = 0, BorderSizePixel = 0, ZIndex = 151, Visible = false,
	}, pill)
	addCorner(blue, 11)
	UI._badgeBlue = blue
	local blueLbl = make("TextLabel", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1, Text = "1",
		TextColor3 = Color3.fromRGB(255, 255, 255), Font = Enum.Font.GothamBold, TextSize = 11,
		ZIndex = 152,
	}, blue)
	UI._badgeBlueLabel = blueLbl
	local red = make("Frame", {
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Color3.fromRGB(239, 68, 68),
		BackgroundTransparency = 0, BorderSizePixel = 0, ZIndex = 151, Visible = false,
	}, pill)
	addCorner(red, 7)
	UI._badgeRed = red
	local amber = make("Frame", {
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Color3.fromRGB(245, 158, 11),
		BackgroundTransparency = 0, BorderSizePixel = 0, ZIndex = 151, Visible = false,
	}, pill)
	addCorner(amber, 7)
	UI._badgeAmber = amber
	UI.UpdateBadges()
end

function UI.BuildCursor()
	local theme = UI._theme
	local cursor = UI.CreateIcon(UI._screenGui, "mouse-pointer", 28, theme.text, 1000)
	cursor.Name = "AICursor"
	cursor.Position = UDim2.fromOffset(UI._cursorPos.X, UI._cursorPos.Y)
	cursor.Active = false
	cursor.Selectable = false
	cursor.Visible = false
	UI._cursor = cursor
	local tag = make("TextLabel", {
		Name = "AICursorTag",
		Size = UDim2.fromOffset(24, 16),
		Position = UDim2.fromOffset(UI._cursorPos.X + 14, UI._cursorPos.Y + 14),
		BackgroundColor3 = theme.accent, BackgroundTransparency = 0.10,
		Text = "AI", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 10,
		ZIndex = 1001, Visible = false,
		Active = false, Selectable = false,
	}, UI._screenGui)
	addCorner(tag, 6)
	UI._cursorTag = tag
end

function UI.ShowChat()
	UI._currentTab = "chat"
	if UI._chatView ~= nil then
		UI._chatView.Visible = true
	end
	if UI._settingsView ~= nil then
		UI._settingsView.Visible = false
	end
end

function UI.ShowSettings()
	UI._currentTab = "settings"
	if UI._chatView ~= nil then
		UI._chatView.Visible = false
	end
	if UI._settingsView ~= nil then
		UI._settingsView.Visible = true
	end
end

function UI.BuildSettingsView()
	local theme = UI._theme
	local view = make("Frame", {
		Name = "SettingsView",
		Size = UDim2.new(1, -220, 1, -44),
		Position = UDim2.new(0, 220, 0, 44),
		BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 12, Visible = false,
	}, UI._window)
	UI._settingsView = view
	UI.BuildSettingsTabs(view)
	UI.BuildProvidersTab(view)
	UI.BuildMultiAgentTab(view)
	UI.BuildPresetsTab(view)
	UI.BuildConfigTab(view)
	UI.BuildThemesTab(view)
	UI.BuildToolsTab(view)
end

function UI.BuildSettingsTabs(view)
	local theme = UI._theme
	local tabs = { "Providers", "Multi-Agent", "Agent Presets", "Configuration", "Themes", "Tools (.json)" }
	local holder = make("Frame", {
		Size = UDim2.new(1, -16, 0, 36), Position = UDim2.new(0, 8, 0, 8),
		BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 13,
	}, view)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, FillDirection = Enum.FillDirection.Horizontal }, holder)
	UI._tabButtons = {}
	for _, tab in ipairs(tabs) do
		local btn = make("TextButton", {
			Size = UDim2.fromOffset(110, 32),
			BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
			Text = tab, TextColor3 = theme.text,
			Font = Enum.Font.GothamBold, TextSize = 11, ZIndex = 14,
		}, holder)
		addCorner(btn, 8)
		UI._tabButtons[tab] = btn
		local tabName = tab
		UI._cleanup.TrackConnection(btn.MouseButton1Click:Connect(function()
			UI.SaveAllDrafts()
			UI.SwitchSettingsTab(tabName)
		end))
	end
	UI._settingsTab = "Providers"
end

function UI.SwitchSettingsTab(tab)
	UI._settingsTab = tab
	local pages = {
		["Providers"] = UI._providersPage,
		["Multi-Agent"] = UI._multiPage,
		["Agent Presets"] = UI._presetsPage,
		["Configuration"] = UI._configPage,
		["Themes"] = UI._themesPage,
		["Tools (.json)"] = UI._toolsPage,
	}
	for name, page in pairs(pages) do
		if page ~= nil then
			page.Visible = (name == tab)
		end
	end
	if tab == "Providers" then
		UI.RefreshProviderCards()
	end
	if tab == "Tools (.json)" then
		UI.RefreshToolsList()
	end
end

local function makeSettingsPage(view, name)
	local theme = UI._theme
	local page = make("ScrollingFrame", {
		Name = name,
		Size = UDim2.new(1, -16, 1, -56),
		Position = UDim2.new(0, 8, 0, 52),
		BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 4, AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ZIndex = 13, Visible = false,
	}, view)
	make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, page)
	addPadding(page, 4, 4, 4, 4)
	return page
end

function UI.BuildProvidersTab(view)
	UI._providersPage = makeSettingsPage(view, "ProvidersPage")
	UI._providersPage.Visible = true
	local theme = UI._theme
	local presetBtn = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = theme.accent, BackgroundTransparency = 0.10,
		Text = "Provider Presets", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 13, ZIndex = 14,
	}, UI._providersPage)
	addCorner(presetBtn, 10)
	UI._cleanup.TrackConnection(presetBtn.MouseButton1Click:Connect(function()
		UI.SaveAllDrafts()
		UI.ShowPresetPicker()
	end))
	local grid = make("Frame", {
		Name = "ProviderGrid",
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 13,
		AutomaticSize = Enum.AutomaticSize.Y,
	}, UI._providersPage)
	UI._providerGrid = grid
	make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, FillDirection = Enum.FillDirection.Horizontal }, grid)
end

local PROVIDER_FORMAT_ORDER = { "openai", "gemini", "anthropic" }

local function providerError(state, text)
	if state.errorLabel ~= nil then
		state.errorLabel.Text = tostring(text or "")
		state.errorLabel.Visible = text ~= nil and text ~= ""
	end
end

local function providerDraftValue(state, key)
	if key == "rpm" or key == "rpd" or key == "rpmonth" then
		return state.draft.rateLimits and state.draft.rateLimits[key] or nil
	end
	return state.draft[key]
end

local function commitProviderField(state, key, value)
	local p = UI._providers.Get(state.providerId)
	if p == nil then
		return false
	end
	local text = value == nil and "" or tostring(value)
	local identity = key == "name" or key == "baseUrl" or key == "apiFormat" or key == "accentHex"
	if identity and not (p.isCustom == true and state.editing == true) then
		return true
	end
	local normalized = text
	if key == "name" or key == "baseUrl" or key == "apiFormat" or key == "accentHex" or key == "model" or key == "thinkingChoice" then
		normalized = trim(text)
	end
	if key == "name" and normalized == "" then
		providerError(state, "Name cannot be blank.")
		return false
	elseif key == "baseUrl" and not (normalized:match("^https://.+") or normalized:match("^http://.+")) then
		providerError(state, "Base URL must start with http:// or https:// and include a host.")
		return false
	elseif key == "apiFormat" then
		local valid = false
		for _, format in ipairs(PROVIDER_FORMAT_ORDER) do
			if format == normalized then
				valid = true
				break
			end
		end
		if not valid then
			providerError(state, "Format must be openai, gemini or anthropic.")
			return false
		end
	elseif key == "accentHex" then
		local bare = normalized:gsub("^#", "")
		if not bare:match("^%x%x%x%x%x%x$") then
			providerError(state, "Accent must be a six-digit hex color.")
			return false
		end
		normalized = "#" .. bare
	elseif key == "rpm" or key == "rpd" or key == "rpmonth" then
		local n = tonumber(text)
		if n == nil or n < 0 then
			providerError(state, "Rate limits must be non-negative numbers.")
			return false
		end
		normalized = tostring(math.floor(n))
	elseif key == "thinkingChoice" then
		if normalized == "" then
			normalized = "default"
		end
		if normalized ~= "default" then
			local ok, supported = pcall(function()
				return UI._providers.IsThinkingSupported(p, p.model, normalized)
			end)
			if not ok or not supported then
				providerError(state, "That thinking value is not supported by this model.")
				return false
			end
		end
	end
	local patch = {}
	if key == "rpm" or key == "rpd" or key == "rpmonth" then
		local current = p.rateLimits or {}
		patch.rateLimits = {
			rpm = tonumber(current.rpm) or 60,
			rpd = tonumber(current.rpd) or 1000,
			rpmonth = tonumber(current.rpmonth) or 10000,
		}
		patch.rateLimits[key] = tonumber(normalized)
		state.draft.rateLimits[key] = tonumber(normalized)
	elseif key == "model" then
		local byModel = type(p.thinkingByModel) == "table" and p.thinkingByModel or {}
		local choice = "default"
		local saved = byModel[normalized]
		if saved ~= nil then
			local ok, supported = pcall(function()
				return UI._providers.IsThinkingSupported(p, normalized, saved)
			end)
			if ok and supported then
				choice = tostring(saved)
			end
		end
		byModel[normalized] = choice
		patch.model = normalized
		patch.thinkingChoice = choice
		patch.thinkingLevel = choice
		patch.thinkingByModel = byModel
		state.draft.thinkingChoice = choice
		state.dirty.thinkingChoice = false
	elseif key == "thinkingChoice" then
		local byModel = type(p.thinkingByModel) == "table" and p.thinkingByModel or {}
		byModel[p.model] = normalized
		patch.thinkingChoice = normalized
		patch.thinkingLevel = normalized
		patch.thinkingByModel = byModel
		state.thinkingTouched = false
	else
		patch[key] = normalized
	end
	local updated = UI._providers.Update(state.providerId, patch)
	if updated == nil then
		providerError(state, "Provider could not be updated.")
		return false
	end
	if key ~= "rpm" and key ~= "rpd" and key ~= "rpmonth" then
		state.draft[key] = normalized
	end
	state.dirty[key] = false
	providerError(state, "")
	if state.footerTag ~= nil then
		state.footerTag.Text = tostring(updated.apiFormat) .. " / " .. tostring(updated.thinkingChoice or "default")
	end
	return true
end

function UI.CommitProviderDraft(state)
	if state == nil or state.frame == nil or state.frame.Parent == nil then
		return true
	end
	local p = UI._providers.Get(state.providerId)
	if p == nil then
		return true
	end
	local valid = true
	for _, key in ipairs(state.fieldOrder or {}) do
		local current = p[key]
		local draft = state.draft[key]
		if key == "rpm" or key == "rpd" or key == "rpmonth" then
			current = p.rateLimits and p.rateLimits[key] or nil
			draft = state.draft.rateLimits and state.draft.rateLimits[key] or nil
		end
		if draft ~= nil and tostring(draft) ~= tostring(current) then
			if not commitProviderField(state, key, draft) then
				valid = false
			end
		end
	end
	return valid
end

function UI.SaveAllDrafts()
	if UI._providerCards == nil then
		return
	end
	for _, state in pairs(UI._providerCards) do
		UI.CommitProviderDraft(state)
	end
end

local function trackProviderField(state, box, key, password)
	UI._cleanup.TrackConnection(box:GetPropertyChangedSignal("Text"):Connect(function()
		if state.updating then
			return
		end
		state.revision = (state.revision or 0) + 1
		state.dirty[key] = true
		if password then
			if state.revealed or box.Text ~= "" then
				state.draft.apiKey = box.Text
				state.keyTouched = true
			end
		elseif key == "rpm" or key == "rpd" or key == "rpmonth" then
			state.draft.rateLimits[key] = box.Text
		else
			state.draft[key] = box.Text
		end
	end))
	UI._cleanup.TrackConnection(box.FocusLost:Connect(function()
		if state.updating then
			return
		end
		if password and not state.revealed and box.Text == "" then
			return
		end
		if commitProviderField(state, key, box.Text) then
			state.updating = true
			if password and not state.revealed then
				box.Text = ""
			else
				box.Text = tostring(providerDraftValue(state, key) or "")
			end
			state.updating = false
		end
	end))
end

local function addProviderField(state, parent, key, label, initial, locked, password)
	local row = make("Frame", {
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 16,
	}, parent)
	make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 15),
		BackgroundTransparency = 1,
		Text = label,
		TextColor3 = UI._theme.muted,
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 17,
	}, row)
	local box = make("TextBox", {
		Size = password and UDim2.new(1, -38, 0, 30) or UDim2.new(1, 0, 0, 30),
		Position = UDim2.new(0, 0, 0, 17),
		BackgroundColor3 = UI._theme.surfaceAlt,
		BackgroundTransparency = 0.10,
		Text = password and not state.revealed and "" or tostring(initial or ""),
		TextColor3 = UI._theme.text,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		ClearTextOnFocus = false,
		TextEditable = not locked,
		PlaceholderText = password and "API key (hidden)" or label,
		PlaceholderColor3 = UI._theme.muted,
		ZIndex = 17,
	}, row)
	addCorner(box, 8)
	state.fields[key] = box
	table.insert(state.fieldOrder, key)
	if password then
		state.draft.apiKey = initial or ""
	elseif key == "rpm" or key == "rpd" or key == "rpmonth" then
		state.draft.rateLimits[key] = initial or 0
	else
		state.draft[key] = initial or ""
	end
	if password then
		local eyeBtn = make("TextButton", {
			Size = UDim2.fromOffset(28, 28),
			Position = UDim2.new(1, -32, 0, 18),
			BackgroundTransparency = 1,
			Text = "",
			ZIndex = 18,
		}, row)
		addCorner(eyeBtn, 8)
		local eyeIcon = UI.CreateIcon(eyeBtn, "eye", 16, UI._theme.muted, 18)
		eyeIcon.Position = UDim2.new(0.5, -8, 0.5, -8)
		UI._cleanup.TrackConnection(eyeBtn.MouseButton1Click:Connect(function()
			if state.revealed and box.Text ~= "" then
				state.draft.apiKey = box.Text
			end
			state.revealed = not state.revealed
			state.updating = true
			box.Text = state.revealed and (state.draft.apiKey or "") or ""
			box.PlaceholderText = state.revealed and "" or "API key (hidden)"
			state.updating = false
			UI.ChangeIcon(eyeIcon, state.revealed and "eye-off" or "eye")
		end))
	end
	trackProviderField(state, box, key, password)
	return box
end

local function addProviderModelField(state, parent, p)
	local row = make("Frame", {
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 16,
	}, parent)
	make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 15),
		BackgroundTransparency = 1,
		Text = "Model",
		TextColor3 = UI._theme.muted,
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 17,
	}, row)
	local box = make("TextBox", {
		Size = UDim2.new(1, -150, 0, 30),
		Position = UDim2.new(0, 0, 0, 17),
		BackgroundColor3 = UI._theme.surfaceAlt,
		BackgroundTransparency = 0.10,
		Text = tostring(p.model or ""),
		TextColor3 = UI._theme.text,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		ClearTextOnFocus = false,
		PlaceholderText = "Model ID",
		PlaceholderColor3 = UI._theme.muted,
		ZIndex = 17,
	}, row)
	addCorner(box, 8)
	state.fields.model = box
	state.modelBox = box
	table.insert(state.fieldOrder, "model")
	state.draft.model = p.model or ""
	trackProviderField(state, box, "model", false)
	local nextBtn = make("TextButton", {
		Size = UDim2.fromOffset(42, 30),
		Position = UDim2.new(1, -142, 0, 17),
		BackgroundColor3 = UI._theme.surfaceAlt,
		BackgroundTransparency = 0.10,
		Text = "Next",
		TextColor3 = UI._theme.text,
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		ZIndex = 18,
	}, row)
	addCorner(nextBtn, 8)
	UI._cleanup.TrackConnection(nextBtn.MouseButton1Click:Connect(function()
		if not UI.CommitProviderDraft(state) then
			return
		end
		if #state.modelList == 0 then
			UI.Notify("info", "No models", "Fetch models first or enter a model ID.")
			return
		end
		local current = UI._providers.Get(state.providerId)
		local index = 1
		for i, model in ipairs(state.modelList) do
			if type(model) == "table" and model.id == current.model then
				index = i
				break
			end
		end
		local nextModel = state.modelList[(index % #state.modelList) + 1].id
		state.updating = true
		box.Text = nextModel
		state.updating = false
		state.dirty.model = true
		commitProviderField(state, "model", nextModel)
		UI.RefreshThinkingControl(state)
	end))
	local fetchBtn = make("TextButton", {
		Size = UDim2.fromOffset(90, 30),
		Position = UDim2.new(1, -96, 0, 17),
		BackgroundColor3 = UI._theme.accent,
		BackgroundTransparency = 0.10,
		Text = "Fetch",
		TextColor3 = UI._theme.text,
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		ZIndex = 18,
	}, row)
	addCorner(fetchBtn, 8)
	state.fetchBtn = fetchBtn
	UI._cleanup.TrackConnection(fetchBtn.MouseButton1Click:Connect(function()
		UI.FetchProviderModels(state)
	end))
end

function UI.RefreshThinkingControl(state)
	if state == nil or state.thinkingBox == nil then
		return
	end
	local p = UI._providers.Get(state.providerId)
	if p == nil then
		return
	end
	local options = UI._providers.GetThinkingOptions(p, p.model)
	local placeholder = "Model default"
	if options.kind == "budget" then
		placeholder = tostring(options.min or 0) .. " to " .. tostring(options.max or 999999)
	elseif options.kind == "effort" then
		placeholder = table.concat(options.values or {}, ", ")
	elseif options.kind == "toggle" then
		placeholder = "default, on, off"
	end
	state.updating = true
	state.thinkingBox.PlaceholderText = placeholder
	state.thinkingBox.TextEditable = options.kind ~= "default"
	if not state.dirty.thinkingChoice then
		state.thinkingBox.Text = tostring(p.thinkingChoice or "default")
		state.draft.thinkingChoice = p.thinkingChoice or "default"
	end
	state.updating = false
end

local function addProviderThinkingField(state, parent, p)
	local row = make("Frame", {
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 16,
	}, parent)
	make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 15),
		BackgroundTransparency = 1,
		Text = "Thinking Level",
		TextColor3 = UI._theme.muted,
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 17,
	}, row)
	local box = make("TextBox", {
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.new(0, 0, 0, 17),
		BackgroundColor3 = UI._theme.surfaceAlt,
		BackgroundTransparency = 0.10,
		Text = tostring(p.thinkingChoice or "default"),
		TextColor3 = UI._theme.text,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		ClearTextOnFocus = false,
		PlaceholderText = "Model default",
		PlaceholderColor3 = UI._theme.muted,
		ZIndex = 17,
	}, row)
	addCorner(box, 8)
	state.fields.thinkingChoice = box
	state.thinkingBox = box
	table.insert(state.fieldOrder, "thinkingChoice")
	state.draft.thinkingChoice = p.thinkingChoice or "default"
	trackProviderField(state, box, "thinkingChoice", false)
end

local function addProviderLimitField(state, parent, key, label, initial)
	return addProviderField(state, parent, key, label, initial, false, false)
end

function UI.BuildCardFields(card, p, state)
	local content = make("ScrollingFrame", {
		Size = UDim2.new(1, -20, 1, -220),
		Position = UDim2.new(0, 10, 0, 64),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ZIndex = 16,
	}, card)
	make("UIListLayout", {
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, content)
	addPadding(content, 2, 2, 2, 2)
	state.errorLabel = make("TextLabel", {
		Size = UDim2.new(1, -20, 0, 28),
		Position = UDim2.new(0, 10, 1, -126),
		BackgroundTransparency = 1,
		Text = "",
		TextColor3 = UI._theme.danger,
		Font = Enum.Font.Gotham,
		TextSize = 10,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 20,
	}, card)
	state.errorLabel.Visible = false
	local identityLocked = not (p.isCustom == true and state.editing)
	addProviderField(state, content, "name", "Name", p.name, identityLocked, false)
	addProviderField(state, content, "baseUrl", "Base URL", p.baseUrl, identityLocked, false)
	addProviderField(state, content, "apiFormat", "API Format", p.apiFormat, identityLocked, false)
	addProviderField(state, content, "accentHex", "Accent Hex", p.accentHex, identityLocked, false)
	addProviderField(state, content, "apiKey", "API Key", p.apiKey, false, true)
	addProviderModelField(state, content, p)
	addProviderThinkingField(state, content, p)
	local limits = p.rateLimits or {}
	addProviderLimitField(state, content, "rpm", "RPM", limits.rpm or 60)
	addProviderLimitField(state, content, "rpd", "RPD", limits.rpd or 1000)
	addProviderLimitField(state, content, "rpmonth", "RPMonth", limits.rpmonth or 10000)
	local usageRow = make("Frame", {
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 16,
	}, content)
	state.usageLabel = make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
		Text = "",
		TextColor3 = UI._theme.muted,
		Font = Enum.Font.Gotham,
		TextSize = 9,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 17,
	}, usageRow)
	if p.isCustom then
		state.deleteBtn = make("TextButton", {
			Size = UDim2.new(1, 0, 0, 34),
			BackgroundColor3 = UI._theme.danger,
			BackgroundTransparency = 0.10,
			Text = "Delete Provider",
			TextColor3 = UI._theme.text,
			Font = Enum.Font.GothamBold,
			TextSize = 11,
			Visible = state.editing,
			ZIndex = 18,
		}, content)
		addCorner(state.deleteBtn, 8)
		UI._cleanup.TrackConnection(state.deleteBtn.MouseButton1Click:Connect(function()
			UI.SaveAllDrafts()
			UI._providers.Remove(state.providerId)
			UI._editingProviderId = nil
			UI.RefreshProviderCards()
			UI.Notify("success", "Removed", "Provider deleted.")
		end))
	end
	UI.RefreshProviderUsage(state)
	UI.RefreshThinkingControl(state)
end

function UI.RefreshProviderUsage(state)
	if state == nil or state.usageLabel == nil then
		return
	end
	local usage = UI._providers.GetUsage(state.providerId)
	state.usageLabel.Text = "Usage: " .. tostring(usage.rpmUsed) .. "/" .. tostring(usage.rpmLimit) .. " RPM | " .. tostring(usage.rpdUsed) .. "/" .. tostring(usage.rpdLimit) .. " RPD | " .. tostring(usage.rpmonthUsed) .. "/" .. tostring(usage.rpmonthLimit) .. " /mo"
end

function UI.BuildCardFooter(card, p, state)
	local footer = make("Frame", {
		Size = UDim2.new(1, -20, 0, 36),
		Position = UDim2.new(0, 10, 1, -46),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 16,
	}, card)
	state.footerTag = make("TextLabel", {
		Size = UDim2.new(0.55, -4, 1, 0),
		BackgroundTransparency = 1,
		Text = tostring(p.apiFormat) .. " / " .. tostring(p.thinkingChoice or "default"),
		TextColor3 = UI._theme.muted,
		Font = Enum.Font.Gotham,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 17,
	}, footer)
	local active = UI._config.Get().activeProviderId == p.id
	state.footerButton = make("TextButton", {
		Size = UDim2.new(0.45, -4, 1, 0),
		Position = UDim2.new(0.55, 4, 0, 0),
		BackgroundColor3 = active and UI._theme.success or UI._theme.accent,
		BackgroundTransparency = 0.10,
		Text = active and "ACTIVE" or "SET ACTIVE",
		TextColor3 = UI._theme.text,
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		ZIndex = 17,
	}, footer)
	addCorner(state.footerButton, 8)
	UI._cleanup.TrackConnection(state.footerButton.MouseButton1Click:Connect(function()
		if not UI.CommitProviderDraft(state) then
			return
		end
		UI._providers.SetActive(state.providerId)
		UI.RefreshProviderCards()
		UI.Notify("success", "Active provider", tostring(p.name) .. " is now active.")
	end))
end

function UI.CreateProviderCard(p)
	local state = {
		providerId = p.id,
		draft = {
			name = p.name,
			baseUrl = p.baseUrl,
			apiFormat = p.apiFormat,
			accentHex = p.accentHex,
			apiKey = p.apiKey or "",
			model = p.model or "",
			thinkingChoice = p.thinkingChoice or "default",
			rateLimits = {
				rpm = p.rateLimits and p.rateLimits.rpm or 60,
				rpd = p.rateLimits and p.rateLimits.rpd or 1000,
				rpmonth = p.rateLimits and p.rateLimits.rpmonth or 10000,
			},
		},
		fields = {},
		fieldOrder = {},
		modelList = {},
		dirty = {},
		revealed = false,
		editing = p.isCustom == true and UI._editingProviderId == p.id,
		revision = 0,
		updating = false,
		keyTouched = false,
		thinkingTouched = false,
	}
	local card = make("Frame", {
		Size = UDim2.fromOffset(280, 700),
		BackgroundColor3 = UI._theme.surface,
		BackgroundTransparency = UI._theme.surfaceAlpha,
		BorderSizePixel = 0,
		ZIndex = 14,
	}, UI._providerGrid)
	state.frame = card
	addCorner(card, 16)
	addStroke(card, UI._theme)
	local foil = make("Frame", {
		Size = UDim2.new(1, 0, 0, 56),
		BackgroundColor3 = hexToColor(p.accentHex),
		BackgroundTransparency = 0.10,
		BorderSizePixel = 0,
		ZIndex = 15,
	}, card)
	addCorner(foil, 16)
	addGradient(foil, hexToColor(p.accentHex), UI._theme.surfaceAlt)
	state.nameLabel = make("TextLabel", {
		Size = UDim2.new(1, -70, 0, 24),
		Position = UDim2.new(0, 10, 0, 6),
		BackgroundTransparency = 1,
		Text = tostring(p.name),
		TextColor3 = UI._theme.text,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 16,
	}, foil)
	state.badgeLabel = make("TextLabel", {
		Size = UDim2.fromOffset(64, 18),
		Position = UDim2.new(0, 10, 0, 32),
		BackgroundColor3 = UI._theme.surfaceAlt,
		BackgroundTransparency = 0.10,
		Text = p.isDefault and "DEFAULT" or (p.isPreset and "PRESET" or "CUSTOM"),
		TextColor3 = UI._theme.text,
		Font = Enum.Font.GothamBold,
		TextSize = 9,
		ZIndex = 16,
	}, foil)
	addCorner(state.badgeLabel, 6)
	if p.isCustom then
		local editBtn = make("TextButton", {
			Size = UDim2.fromOffset(32, 32),
			Position = UDim2.new(1, -40, 0, 12),
			BackgroundColor3 = UI._theme.surfaceAlt,
			BackgroundTransparency = 0.10,
			Text = "",
			ZIndex = 17,
		}, card)
		addCorner(editBtn, 8)
		state.editIcon = UI.CreateIcon(editBtn, state.editing and "x" or "pencil", 18, state.editing and UI._theme.danger or UI._theme.text, 18)
		state.editIcon.Position = UDim2.new(0.5, -9, 0.5, -9)
		UI._cleanup.TrackConnection(editBtn.MouseButton1Click:Connect(function()
			UI.CommitProviderDraft(state)
			if UI._editingProviderId == p.id then
				UI._editingProviderId = nil
			else
				UI._editingProviderId = p.id
			end
			UI.RefreshProviderCards()
		end))
	end
	UI._providerCards[p.id] = state
	UI.BuildCardFields(card, p, state)
	UI.BuildCardFooter(card, p, state)
	UI.UpdateProviderCardState(state)
	return card
end

function UI.UpdateProviderCardState(state)
	local p = UI._providers.Get(state.providerId)
	if p == nil or state.frame == nil then
		return
	end
	state.editing = p.isCustom == true and UI._editingProviderId == state.providerId
	if state.nameLabel ~= nil then
		state.nameLabel.Text = tostring(p.name)
	end
	if state.badgeLabel ~= nil then
		state.badgeLabel.Text = p.isDefault and "DEFAULT" or (p.isPreset and "PRESET" or "CUSTOM")
		if state.editing then
			state.badgeLabel.Text = "EDITING"
		end
	end
	local identityLocked = not (p.isCustom == true and state.editing)
	for _, key in ipairs({ "name", "baseUrl", "apiFormat", "accentHex" }) do
		local box = state.fields[key]
		if box ~= nil then
			box.TextEditable = not identityLocked
		end
	end
	if state.editIcon ~= nil then
		UI.ChangeIcon(state.editIcon, state.editing and "x" or "pencil")
	end
	if state.deleteBtn ~= nil then
		state.deleteBtn.Visible = state.editing
	end
	if state.modelBox ~= nil and not state.dirty.model then
		state.updating = true
		state.modelBox.Text = tostring(p.model or "")
		state.updating = false
		state.draft.model = p.model or ""
	end
	if state.footerButton ~= nil then
		local active = UI._config.Get().activeProviderId == state.providerId
		state.footerButton.Text = active and "ACTIVE" or "SET ACTIVE"
		state.footerButton.BackgroundColor3 = active and UI._theme.success or UI._theme.accent
	end
	if state.footerTag ~= nil then
		state.footerTag.Text = tostring(p.apiFormat) .. " / " .. tostring(p.thinkingChoice or "default")
	end
	UI.RefreshProviderUsage(state)
end

function UI.RefreshProviderCards()
	if UI._providerGrid == nil then
		return
	end
	local seen = {}
	local providers = UI._providers.List()
	for index, p in ipairs(providers) do
		seen[p.id] = true
		local state = UI._providerCards[p.id]
		if state ~= nil and state.frame ~= nil and state.frame.Parent ~= nil then
			state.frame.LayoutOrder = index
			UI.UpdateProviderCardState(state)
		else
			UI.CreateProviderCard(p)
		end
		local created = UI._providerCards[p.id]
		if created ~= nil and created.frame ~= nil then
			created.frame.LayoutOrder = index
		end
	end
	for id, state in pairs(UI._providerCards) do
		if not seen[id] then
			if state.frame ~= nil and state.frame.Parent ~= nil then
				state.frame:Destroy()
			end
			UI._providerCards[id] = nil
		end
	end
	if UI._addCustomCard == nil or UI._addCustomCard.Parent == nil then
		UI.CreateAddCustomCard()
	end
	if UI._addCustomCard ~= nil then
		UI._addCustomCard.LayoutOrder = #providers + 1
	end
end

function UI.FetchProviderModels(state)
	if state == nil or state.frame == nil or state.frame.Parent == nil then
		return
	end
	if not UI.CommitProviderDraft(state) then
		return
	end
	local p = UI._providers.Get(state.providerId)
	if p == nil then
		return
	end
	state.fetchToken = (state.fetchToken or 0) + 1
	local token = state.fetchToken
	local revision = state.revision or 0
	if state.fetchBtn ~= nil then
		state.fetchBtn.Text = "Loading"
	end
	task.spawn(function()
		local callOk, ok, result = pcall(function()
			return UI._providers.FetchModels(state.providerId)
		end)
		if state.fetchToken ~= token or state.frame.Parent == nil then
			return
		end
		if state.fetchBtn ~= nil then
			state.fetchBtn.Text = "Fetch"
		end
		if not callOk or not ok then
			UI.Notify("error", "Fetch failed", tostring(callOk and result or ok))
			return
		end
		state.modelList = type(result) == "table" and result or {}
		local current = UI._providers.Get(state.providerId)
		if current == nil then
			return
		end
		local canSelect = revision == (state.revision or 0) and not state.dirty.model
		if canSelect and trim(current.model) == "" and #state.modelList > 0 then
			local first = state.modelList[1]
			if type(first) == "table" and first.id ~= nil then
				state.updating = true
				state.modelBox.Text = tostring(first.id)
				state.updating = false
				state.dirty.model = true
				commitProviderField(state, "model", first.id)
			end
		end
		if not state.dirty.thinkingChoice then
			UI.RefreshThinkingControl(state)
		end
		UI.RefreshProviderUsage(state)
		UI.Notify("success", "Models fetched", tostring(#state.modelList) .. " models available.")
	end)
end

function UI.CreateAddCustomCard()
	if UI._addCustomCard ~= nil and UI._addCustomCard.Parent ~= nil then
		return UI._addCustomCard
	end
	local card = make("TextButton", {
		Size = UDim2.fromOffset(280, 700),
		BackgroundColor3 = UI._theme.surface,
		BackgroundTransparency = UI._theme.surfaceAlpha,
		Text = "",
		ZIndex = 14,
	}, UI._providerGrid)
	UI._addCustomCard = card
	addCorner(card, 16)
	addStroke(card, UI._theme)
	UI.CreateIcon(card, "plus", 48, UI._theme.text, 15).Position = UDim2.new(0.5, -24, 0.35, -24)
	make("TextLabel", {
		Size = UDim2.new(1, -20, 0, 40),
		Position = UDim2.new(0, 10, 0.55, 0),
		BackgroundTransparency = 1,
		Text = "Add Custom Provider",
		TextColor3 = UI._theme.muted,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextWrapped = true,
		ZIndex = 15,
	}, card)
	UI._cleanup.TrackConnection(card.MouseButton1Click:Connect(function()
		UI.SaveAllDrafts()
		local p = UI._providers.AddCustom({ name = "Custom Provider", baseUrl = "", apiFormat = "openai" })
		if p == nil then
			return
		end
		UI._editingProviderId = p.id
		UI.RefreshProviderCards()
		UI.Notify("info", "Custom provider", "New card opened in edit mode.")
	end))
	return card
end

function UI.ShowPresetPicker()
	local theme = UI._theme
	local modal = make("Frame", {
		Name = "PresetModal",
		Size = UDim2.fromOffset(420, 380),
		Position = UDim2.new(0.5, -210, 0.5, -190),
		BackgroundColor3 = theme.surface,
		BackgroundTransparency = theme.surfaceAlpha,
		BorderSizePixel = 0, ZIndex = 300,
	}, UI._screenGui)
	addCorner(modal, 16)
	addStroke(modal, theme)
	local title = make("TextLabel", {
		Size = UDim2.new(1, -20, 0, 28), Position = UDim2.new(0, 10, 0, 10),
		BackgroundTransparency = 1, Text = "Provider Presets",
		TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 301,
	}, modal)
	local list = make("ScrollingFrame", {
		Size = UDim2.new(1, -20, 1, -90), Position = UDim2.new(0, 10, 0, 44),
		BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 4, AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 301,
	}, modal)
	make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	for _, preset in ipairs(UI._providers.GetPresets()) do
		local row = make("TextButton", {
			Size = UDim2.new(1, 0, 0, 44),
			BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
			Text = tostring(preset.name) .. "  -  " .. tostring(preset.baseUrl),
			TextColor3 = theme.text, Font = Enum.Font.Gotham, TextSize = 11, ZIndex = 302,
		}, list)
		addCorner(row, 10)
		local pid = preset.id
		UI._cleanup.TrackConnection(row.MouseButton1Click:Connect(function()
			UI.SaveAllDrafts()
			local p = UI._providers.AddPreset(pid)
			modal:Destroy()
			UI.RefreshProviderCards()
			UI.Notify("success", "Preset added", tostring(p.name) .. " card added. Enter your API key.")
			task.spawn(function()
				task.wait(0.3)
				if trim(p.apiKey) ~= "" then
					local ok, models = UI._providers.FetchModels(p.id)
					if ok and #models > 0 then
						UI._providers.Update(p.id, { model = models[1].id })
						UI.RefreshProviderCards()
					end
				end
			end)
		end))
	end
	local closeBtn = make("TextButton", {
		Size = UDim2.new(1, -20, 0, 32), Position = UDim2.new(0, 10, 1, -42),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "Close", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 301,
	}, modal)
	addCorner(closeBtn, 8)
	UI._cleanup.TrackConnection(closeBtn.MouseButton1Click:Connect(function()
		modal:Destroy()
	end))
end

function UI.BuildMultiAgentTab(view)
	UI._multiPage = makeSettingsPage(view, "MultiPage")
	local theme = UI._theme
	local cfg = UI._config.Get()
	local toggle = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "Multi-Agent Orchestration: " .. (cfg.multiAgent.enabled and "ON" or "OFF"),
		TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 13, ZIndex = 14,
	}, UI._multiPage)
	addCorner(toggle, 10)
	UI._cleanup.TrackConnection(toggle.MouseButton1Click:Connect(function()
		if cfg.multiAgent.enabled then
			cfg.multiAgent.enabled = false
			UI._config.Save()
			toggle.Text = "Multi-Agent Orchestration: OFF"
		else
			UI.ShowMultiAgentWarning(function()
				cfg.multiAgent.enabled = true
				UI._config.Save()
				toggle.Text = "Multi-Agent Orchestration: ON"
				UI.Notify("success", "Multi-Agent enabled", "Draft and Refine collaboration is on.")
			end)
		end
	end))
	local info = make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 60),
		BackgroundTransparency = 1,
		Text = "Agent A (Primary / Draft) and Agent B (Reviewer / Final) communicate directly, passing context, critiques and tool results. Works on one provider or across two.",
		TextColor3 = theme.muted, Font = Enum.Font.Gotham, TextSize = 12,
		TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 14,
	}, UI._multiPage)
	local function addAgentRow(labelText, providerKey, modelKey)
		local lbl = make("TextLabel", {
			Size = UDim2.new(1, 0, 0, 20),
			BackgroundTransparency = 1, Text = labelText,
			TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 14,
		}, UI._multiPage)
		local provBtn = make("TextButton", {
			Size = UDim2.new(0.5, -4, 0, 34),
			BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
			Text = tostring(cfg.multiAgent[providerKey] or ""),
			TextColor3 = theme.text, Font = Enum.Font.Gotham, TextSize = 11, ZIndex = 14,
		}, UI._multiPage)
		addCorner(provBtn, 8)
		local modelBox = make("TextBox", {
			Size = UDim2.new(0.5, -4, 0, 34), Position = UDim2.new(0.5, 4, 0, 0),
			BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
			Text = tostring(cfg.multiAgent[modelKey] or ""),
			TextColor3 = theme.text, Font = Enum.Font.Gotham, TextSize = 11,
			ClearTextOnFocus = false, PlaceholderText = "Model ID", PlaceholderColor3 = theme.muted, ZIndex = 14,
		}, UI._multiPage)
		addCorner(modelBox, 8)
		UI._cleanup.TrackConnection(provBtn.MouseButton1Click:Connect(function()
			local list = UI._providers.List()
			local idx = 1
			for i, p in ipairs(list) do
				if p.id == cfg.multiAgent[providerKey] then
					idx = i
					break
				end
			end
			local nextP = list[(idx % #list) + 1]
			cfg.multiAgent[providerKey] = nextP.id
			UI._config.Save()
			provBtn.Text = nextP.id
		end))
		UI._cleanup.TrackConnection(modelBox.FocusLost:Connect(function()
			cfg.multiAgent[modelKey] = modelBox.Text
			UI._config.Save()
		end))
	end
	addAgentRow("Agent A (Primary / Draft)", "agentAProviderId", "agentAModel")
	addAgentRow("Agent B (Reviewer / Final)", "agentBProviderId", "agentBModel")
end

function UI.ShowMultiAgentWarning(onConfirm)
	local theme = UI._theme
	local modal = make("Frame", {
		Name = "MultiWarning",
		Size = UDim2.fromOffset(440, 240),
		Position = UDim2.new(0.5, -220, 0.5, -120),
		BackgroundColor3 = theme.surface,
		BackgroundTransparency = theme.surfaceAlpha,
		BorderSizePixel = 0, ZIndex = 300,
	}, UI._screenGui)
	addCorner(modal, 16)
	addStroke(modal, theme)
	local title = make("TextLabel", {
		Size = UDim2.new(1, -20, 0, 28), Position = UDim2.new(0, 10, 0, 12),
		BackgroundTransparency = 1, Text = "Enable Multi-Agent Orchestration?",
		TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 301,
	}, modal)
	local body = make("TextLabel", {
		Size = UDim2.new(1, -20, 0, 90), Position = UDim2.new(0, 10, 0, 46),
		BackgroundTransparency = 1,
		Text = "This mode allows two or more AI models, either from the same provider or across different providers, to collaborate sequentially on each request (e.g., Draft and Refine). It may increase response latency and API token usage.",
		TextColor3 = theme.muted, Font = Enum.Font.Gotham, TextSize = 12,
		TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 301,
	}, modal)
	local cancelBtn = make("TextButton", {
		Size = UDim2.new(0.5, -14, 0, 36), Position = UDim2.new(0, 10, 1, -48),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "Cancel", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 301,
	}, modal)
	addCorner(cancelBtn, 10)
	local enableBtn = make("TextButton", {
		Size = UDim2.new(0.5, -14, 0, 36), Position = UDim2.new(0.5, 4, 1, -48),
		BackgroundColor3 = theme.accent, BackgroundTransparency = 0.10,
		Text = "Enable Multi-Agent", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 301,
	}, modal)
	addCorner(enableBtn, 10)
	UI._cleanup.TrackConnection(cancelBtn.MouseButton1Click:Connect(function()
		modal:Destroy()
	end))
	UI._cleanup.TrackConnection(enableBtn.MouseButton1Click:Connect(function()
		modal:Destroy()
		if onConfirm ~= nil then
			onConfirm()
		end
	end))
end

function UI.BuildPresetsTab(view)
	UI._presetsPage = makeSettingsPage(view, "PresetsPage")
	local theme = UI._theme
	local presets = {
		{ id = "default", name = "Default Agent" },
		{ id = "luau", name = "Roblox Luau Architect" },
		{ id = "researcher", name = "DuckDuckGo Researcher" },
		{ id = "device", name = "Device / Computer-Use Agent" },
		{ id = "math", name = "Math and Logic Solver" },
	}
	for _, preset in ipairs(presets) do
		local btn = make("TextButton", {
			Size = UDim2.new(1, 0, 0, 40),
			BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
			Text = preset.name, TextColor3 = theme.text,
			Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 14,
		}, UI._presetsPage)
		addCorner(btn, 10)
		local pid = preset.id
		UI._cleanup.TrackConnection(btn.MouseButton1Click:Connect(function()
			UI._agent.ApplyPreset(pid)
			UI.Notify("success", "Preset applied", preset.name .. " applied. Thinking level unchanged.")
		end))
	end
	local note = make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		Text = "Presets apply system prompt, temperature, max tokens and tools toggle. They never set a fixed thinking level.",
		TextColor3 = theme.muted, Font = Enum.Font.Gotham, TextSize = 11,
		TextWrapped = true, ZIndex = 14,
	}, UI._presetsPage)
end

function UI.BuildConfigTab(view)
	UI._configPage = makeSettingsPage(view, "ConfigPage")
	local theme = UI._theme
	local cfg = UI._config.Get()
	local function addTextField(labelText, initial, onCommit, multi)
		local lbl = make("TextLabel", {
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundTransparency = 1, Text = labelText,
			TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 14,
		}, UI._configPage)
		local box = make("TextBox", {
			Size = UDim2.new(1, 0, 0, multi and 80 or 34),
			BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
			Text = tostring(initial or ""), TextColor3 = theme.text,
			Font = Enum.Font.Gotham, TextSize = 12, ClearTextOnFocus = false,
			TextWrapped = true, MultiLine = multi == true, ZIndex = 14,
		}, UI._configPage)
		addCorner(box, 8)
		UI._cleanup.TrackConnection(box.FocusLost:Connect(function()
			onCommit(box.Text)
		end))
		return box
	end
	addTextField("System Prompt", cfg.systemPrompt, function(val)
		cfg.systemPrompt = val
		UI._config.Save()
	end, true)
	addTextField("Temperature", tostring(cfg.temperature), function(val)
		local n = tonumber(val)
		if n == nil then
			UI.Notify("warning", "Invalid temperature", "Must be a number.")
			return
		end
		cfg.temperature = math.clamp(n, 0, 2)
		UI._config.Save()
	end, false)
	addTextField("Max Tokens", tostring(cfg.maxTokens), function(val)
		local n = tonumber(val)
		if n == nil then
			UI.Notify("warning", "Invalid tokens", "Must be a number.")
			return
		end
		cfg.maxTokens = math.floor(n)
		UI._config.Save()
	end, false)
	addTextField("Max Agent Loop Steps", tostring(cfg.maxToolSteps), function(val)
		local n = tonumber(val)
		if n == nil then
			UI.Notify("warning", "Invalid steps", "Must be a number.")
			return
		end
		cfg.maxToolSteps = math.floor(n)
		UI._config.Save()
	end, false)
	local infBtn = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "Unlimited Steps (inf): " .. (cfg.unlimitedSteps and "ON" or "OFF"),
		TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 14,
	}, UI._configPage)
	addCorner(infBtn, 10)
	UI._cleanup.TrackConnection(infBtn.MouseButton1Click:Connect(function()
		cfg.unlimitedSteps = not cfg.unlimitedSteps
		UI._config.Save()
		infBtn.Text = "Unlimited Steps (inf): " .. (cfg.unlimitedSteps and "ON" or "OFF")
	end))
	local modeBtn = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "Thinking Display: " .. (cfg.thinkingDisplayMode == "autoscroll" and "Auto-Scroll Fixed Frame" or "Auto-Sizing Text Frame"),
		TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 14,
	}, UI._configPage)
	addCorner(modeBtn, 10)
	UI._cleanup.TrackConnection(modeBtn.MouseButton1Click:Connect(function()
		if cfg.thinkingDisplayMode == "autoscroll" then
			cfg.thinkingDisplayMode = "autosize"
			modeBtn.Text = "Thinking Display: Auto-Sizing Text Frame"
		else
			cfg.thinkingDisplayMode = "autoscroll"
			modeBtn.Text = "Thinking Display: Auto-Scroll Fixed Frame"
		end
		UI._config.Save()
	end))
	local wBox = addTextField("Window Width", tostring(cfg.window.width), function(val)
		local n = tonumber(val)
		if n ~= nil then
			UI.SetWindowSize(math.clamp(math.floor(n), 640, 1400), cfg.window.height)
		end
	end, false)
	local hBox = addTextField("Window Height", tostring(cfg.window.height), function(val)
		local n = tonumber(val)
		if n ~= nil then
			UI.SetWindowSize(cfg.window.width, math.clamp(math.floor(n), 420, 900))
		end
	end, false)
	local function addSizePreset(labelText, w, h)
		local btn = make("TextButton", {
			Size = UDim2.new(0.33, -4, 0, 32),
			BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
			Text = labelText, TextColor3 = theme.text,
			Font = Enum.Font.GothamBold, TextSize = 11, ZIndex = 14,
		}, UI._configPage)
		addCorner(btn, 8)
		UI._cleanup.TrackConnection(btn.MouseButton1Click:Connect(function()
			UI.SetWindowSize(w, h)
			wBox.Text = tostring(w)
			hBox.Text = tostring(h)
		end))
	end
	addSizePreset("Compact", 720, 480)
	addSizePreset("Default", 980, 640)
	addSizePreset("Wide", 1200, 760)
	local keyBtn = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "Toggle Key: " .. tostring(cfg.toggleKey),
		TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 14,
	}, UI._configPage)
	addCorner(keyBtn, 10)
	UI._cleanup.TrackConnection(keyBtn.MouseButton1Click:Connect(function()
		local options = { "RightShift", "RightControl", "Insert", "Home", "F9" }
		local idx = 1
		for i, v in ipairs(options) do
			if v == cfg.toggleKey then
				idx = i
				break
			end
		end
		local nextKey = options[(idx % #options) + 1]
		cfg.toggleKey = nextKey
		UI._config.Save()
		keyBtn.Text = "Toggle Key: " .. nextKey
	end))
	local replayBtn = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = theme.accent, BackgroundTransparency = 0.10,
		Text = "Replay Onboarding Guide", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 14,
	}, UI._configPage)
	addCorner(replayBtn, 10)
	UI._cleanup.TrackConnection(replayBtn.MouseButton1Click:Connect(function()
		UI.ShowOnboarding()
	end))
	local cleanBtn = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = theme.success, BackgroundTransparency = 0.10,
		Text = "Clean Up and Optimize Memory (Remove Unused Refs)", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 14,
	}, UI._configPage)
	addCorner(cleanBtn, 10)
	UI._cleanup.TrackConnection(cleanBtn.MouseButton1Click:Connect(function()
		local stats = UI._cleanup.Optimize()
		UI.Notify("success", "Cleanup complete", "Cleared " .. tostring(stats.connections) .. " connections, " .. tostring(stats.tweens) .. " tweens, " .. tostring(stats.refs) .. " refs, " .. tostring(stats.caches) .. " caches.")
	end))
	local compactBtn = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "Compact Chat History", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 14,
	}, UI._configPage)
	addCorner(compactBtn, 10)
	UI._cleanup.TrackConnection(compactBtn.MouseButton1Click:Connect(function()
		UI._agent.CompactHistory(true)
	end))
end

function UI.BuildThemesTab(view)
	UI._themesPage = makeSettingsPage(view, "ThemesPage")
	local theme = UI._theme
	local grid = make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 13,
		AutomaticSize = Enum.AutomaticSize.Y,
	}, UI._themesPage)
	make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, FillDirection = Enum.FillDirection.Horizontal }, grid)
	for _, t in pairs(THEMES) do
		local btn = make("TextButton", {
			Size = UDim2.fromOffset(150, 56),
			BackgroundColor3 = t.surface, BackgroundTransparency = t.surfaceAlpha,
			Text = t.name, TextColor3 = t.text,
			Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 14,
		}, grid)
		addCorner(btn, 10)
		addStroke(btn, t)
		local tid = t.id
		UI._cleanup.TrackConnection(btn.MouseButton1Click:Connect(function()
			UI.ApplyTheme(tid)
			UI.Notify("success", "Theme applied", t.name)
		end))
	end
	local packLbl = make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 22),
		BackgroundTransparency = 1, Text = "WindUI Icon Pack",
		TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 13, ZIndex = 14,
	}, UI._themesPage)
	local packGrid = make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 13,
		AutomaticSize = Enum.AutomaticSize.Y,
	}, UI._themesPage)
	make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, FillDirection = Enum.FillDirection.Horizontal }, packGrid)
	for _, pack in ipairs(ICON_PACKS) do
		local btn = make("TextButton", {
			Size = UDim2.fromOffset(110, 40),
			BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
			Text = pack, TextColor3 = theme.text,
			Font = Enum.Font.GothamBold, TextSize = 11, ZIndex = 14,
		}, packGrid)
		addCorner(btn, 8)
		local packName = pack
		UI._cleanup.TrackConnection(btn.MouseButton1Click:Connect(function()
			UI.ApplyIconPack(packName)
			UI.Notify("success", "Icon pack", packName)
		end))
	end
end

function UI.BuildToolsTab(view)
	UI._toolsPage = makeSettingsPage(view, "ToolsPage")
	local theme = UI._theme
	local cfg = UI._config.Get()
	local globalBtn = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "Tools: " .. (cfg.toolsEnabled and "ON" or "OFF"),
		TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 14,
	}, UI._toolsPage)
	addCorner(globalBtn, 10)
	UI._globalToolsBtn = globalBtn
	UI._cleanup.TrackConnection(globalBtn.MouseButton1Click:Connect(function()
		local c = UI._config.Get()
		UI._tools.SetGlobalEnabled(not c.toolsEnabled)
		globalBtn.Text = "Tools: " .. (c.toolsEnabled and "ON" or "OFF")
		UI.RefreshToolsList()
	end))
	local reloadBtn = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = theme.accent, BackgroundTransparency = 0.10,
		Text = "Reload .json Tools from MK-Agent/tools", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 14,
	}, UI._toolsPage)
	addCorner(reloadBtn, 10)
	UI._cleanup.TrackConnection(reloadBtn.MouseButton1Click:Connect(function()
		UI._tools.ReloadJsonSchemas()
		UI.RefreshToolsList()
		UI.Notify("success", "Tools reloaded", "Custom .json tools reloaded.")
	end))
	local list = make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 13,
		AutomaticSize = Enum.AutomaticSize.Y,
	}, UI._toolsPage)
	UI._toolsList = list
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	UI.RefreshToolsList()
end

function UI.RefreshToolsList()
	if UI._toolsList == nil then
		return
	end
	for _, child in ipairs(UI._toolsList:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local theme = UI._theme
	for _, def in ipairs(UI._tools.List()) do
		local enabled = UI._tools.IsEnabled(def.name)
		local btn = make("TextButton", {
			Size = UDim2.new(1, 0, 0, 34),
			BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
			Text = tostring(def.name) .. ": " .. (enabled and "ON" or "OFF"),
			TextColor3 = theme.text, Font = Enum.Font.Gotham, TextSize = 11, ZIndex = 14,
		}, UI._toolsList)
		addCorner(btn, 8)
		local toolName = def.name
		UI._cleanup.TrackConnection(btn.MouseButton1Click:Connect(function()
			local cur = UI._tools.IsEnabled(toolName)
			UI._tools.SetEnabled(toolName, not cur)
			btn.Text = tostring(toolName) .. ": " .. (not cur and "ON" or "OFF")
		end))
	end
end

function UI.ShowOnboarding()
	UI._onboardingStep = 1
	local theme = UI._theme
	local modal = make("Frame", {
		Name = "Onboarding",
		Size = UDim2.fromOffset(480, 360),
		Position = UDim2.new(0.5, -240, 0.5, -180),
		BackgroundColor3 = theme.surface,
		BackgroundTransparency = theme.surfaceAlpha,
		BorderSizePixel = 0, ZIndex = 400,
	}, UI._screenGui)
	addCorner(modal, 16)
	addStroke(modal, theme)
	local title = make("TextLabel", {
		Size = UDim2.new(1, -20, 0, 28), Position = UDim2.new(0, 10, 0, 12),
		BackgroundTransparency = 1, Text = "",
		TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 401,
	}, modal)
	local body = make("TextLabel", {
		Size = UDim2.new(1, -20, 0, 200), Position = UDim2.new(0, 10, 0, 48),
		BackgroundTransparency = 1, Text = "",
		TextColor3 = theme.muted, Font = Enum.Font.Gotham, TextSize = 13,
		TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 401,
	}, modal)
	local stepLbl = make("TextLabel", {
		Size = UDim2.new(1, -20, 0, 20), Position = UDim2.new(0, 10, 0, 252),
		BackgroundTransparency = 1, Text = "",
		TextColor3 = theme.muted, Font = Enum.Font.Gotham, TextSize = 11, ZIndex = 401,
	}, modal)
	local function render()
		local step = ONBOARDING_STEPS[UI._onboardingStep]
		title.Text = step.title
		body.Text = step.body
		stepLbl.Text = "Step " .. tostring(UI._onboardingStep) .. " of " .. tostring(#ONBOARDING_STEPS)
	end
	render()
	local backBtn = make("TextButton", {
		Size = UDim2.fromOffset(90, 36), Position = UDim2.new(0, 10, 1, -48),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "Back", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 401,
	}, modal)
	addCorner(backBtn, 10)
	local skipBtn = make("TextButton", {
		Size = UDim2.fromOffset(90, 36), Position = UDim2.new(0.5, -95, 1, -48),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "Skip", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 401,
	}, modal)
	addCorner(skipBtn, 10)
	local nextBtn = make("TextButton", {
		Size = UDim2.fromOffset(90, 36), Position = UDim2.new(1, -100, 1, -48),
		BackgroundColor3 = theme.accent, BackgroundTransparency = 0.10,
		Text = "Next", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 401,
	}, modal)
	addCorner(nextBtn, 10)
	local function finish()
		local cfg = UI._config.Get()
		cfg.hasCompletedOnboarding = true
		UI._config.Save()
		modal:Destroy()
	end
	UI._cleanup.TrackConnection(backBtn.MouseButton1Click:Connect(function()
		if UI._onboardingStep > 1 then
			UI._onboardingStep = UI._onboardingStep - 1
			render()
		end
	end))
	UI._cleanup.TrackConnection(skipBtn.MouseButton1Click:Connect(function()
		finish()
	end))
	UI._cleanup.TrackConnection(nextBtn.MouseButton1Click:Connect(function()
		if UI._onboardingStep >= #ONBOARDING_STEPS then
			nextBtn.Text = "Finish"
			finish()
		else
			UI._onboardingStep = UI._onboardingStep + 1
			if UI._onboardingStep >= #ONBOARDING_STEPS then
				nextBtn.Text = "Finish"
			end
			render()
		end
	end))
end

function UI.ShowFilePicker()
	local theme = UI._theme
	local modal = make("Frame", {
		Name = "FilePicker",
		Size = UDim2.fromOffset(460, 420),
		Position = UDim2.new(0.5, -230, 0.5, -210),
		BackgroundColor3 = theme.surface,
		BackgroundTransparency = theme.surfaceAlpha,
		BorderSizePixel = 0, ZIndex = 300,
	}, UI._screenGui)
	addCorner(modal, 16)
	addStroke(modal, theme)
	local title = make("TextLabel", {
		Size = UDim2.new(1, -20, 0, 28), Position = UDim2.new(0, 10, 0, 10),
		BackgroundTransparency = 1, Text = "Attach Workspace File",
		TextColor3 = theme.text, Font = Enum.Font.GothamBold, TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 301,
	}, modal)
	local note = make("TextLabel", {
		Size = UDim2.new(1, -20, 0, 36), Position = UDim2.new(0, 10, 0, 40),
		BackgroundTransparency = 1,
		Text = "Roblox executors sandbox filesystem access to workspace/. Only files under workspace/ are visible.",
		TextColor3 = theme.muted, Font = Enum.Font.Gotham, TextSize = 11,
		TextWrapped = true, ZIndex = 301,
	}, modal)
	local pathLbl = make("TextLabel", {
		Size = UDim2.new(1, -20, 0, 20), Position = UDim2.new(0, 10, 0, 80),
		BackgroundTransparency = 1, Text = "workspace",
		TextColor3 = theme.text, Font = Enum.Font.Code, TextSize = 11, ZIndex = 301,
	}, modal)
	local list = make("ScrollingFrame", {
		Size = UDim2.new(1, -20, 1, -170), Position = UDim2.new(0, 10, 0, 106),
		BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 4, AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 301,
	}, modal)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local manual = make("TextBox", {
		Size = UDim2.new(1, -90, 0, 32), Position = UDim2.new(0, 10, 1, -76),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "", TextColor3 = theme.text,
		Font = Enum.Font.Code, TextSize = 11, ClearTextOnFocus = false,
		PlaceholderText = "Manual path...", PlaceholderColor3 = theme.muted, ZIndex = 301,
	}, modal)
	addCorner(manual, 8)
	local attachBtn = make("TextButton", {
		Size = UDim2.fromOffset(72, 32), Position = UDim2.new(1, -82, 1, -76),
		BackgroundColor3 = theme.accent, BackgroundTransparency = 0.10,
		Text = "Attach", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 11, ZIndex = 301,
	}, modal)
	addCorner(attachBtn, 8)
	local closeBtn = make("TextButton", {
		Size = UDim2.new(1, -20, 0, 28), Position = UDim2.new(0, 10, 1, -36),
		BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
		Text = "Close", TextColor3 = theme.text,
		Font = Enum.Font.GothamBold, TextSize = 11, ZIndex = 301,
	}, modal)
	addCorner(closeBtn, 8)
	local currentPath = "workspace"
	local function refresh()
		pathLbl.Text = currentPath
		for _, child in ipairs(list:GetChildren()) do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
		if type(listfiles) ~= "function" then
			local lbl = make("TextLabel", {
				Size = UDim2.new(1, 0, 0, 30),
				BackgroundTransparency = 1, Text = "listfiles is unavailable in this executor.",
				TextColor3 = theme.muted, Font = Enum.Font.Gotham, TextSize = 12, ZIndex = 302,
			}, list)
			return
		end
		local ok, files = pcall(function()
			return listfiles(currentPath)
		end)
		if not ok or type(files) ~= "table" then
			local lbl = make("TextLabel", {
				Size = UDim2.new(1, 0, 0, 30),
				BackgroundTransparency = 1, Text = "Could not list: " .. tostring(files),
				TextColor3 = theme.danger, Font = Enum.Font.Gotham, TextSize = 12, ZIndex = 302,
			}, list)
			return
		end
		if currentPath ~= "workspace" then
			local up = make("TextButton", {
				Size = UDim2.new(1, 0, 0, 30),
				BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
				Text = ".. (up)", TextColor3 = theme.text,
				Font = Enum.Font.Gotham, TextSize = 12, ZIndex = 302,
			}, list)
			addCorner(up, 8)
			UI._cleanup.TrackConnection(up.MouseButton1Click:Connect(function()
				local parent = currentPath:match("^(.*)/[^/]+$")
				if parent == nil or parent == "" then
					currentPath = "workspace"
				else
					currentPath = parent
				end
				refresh()
			end))
		end
		for _, f in ipairs(files) do
			local fname = tostring(f):match("([^/]+)$") or tostring(f)
			local btn = make("TextButton", {
				Size = UDim2.new(1, 0, 0, 30),
				BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 0.10,
				Text = fname, TextColor3 = theme.text,
				Font = Enum.Font.Gotham, TextSize = 11, ZIndex = 302,
			}, list)
			addCorner(btn, 8)
			local fullPath = tostring(f)
			UI._cleanup.TrackConnection(btn.MouseButton1Click:Connect(function()
				local okFile, isF = pcall(function()
					if type(isfile) == "function" then
						return isfile(fullPath)
					end
					return false
				end)
				if okFile and isF then
					if type(readfile) ~= "function" then
						UI.Notify("error", "Read failed", "readfile unavailable.")
						return
					end
					local okRead, content = pcall(function()
						return readfile(fullPath)
					end)
					if not okRead then
						UI.Notify("error", "Read failed", tostring(content))
						return
					end
					table.insert(UI._attachments, { name = fname, content = tostring(content) })
					UI.RefreshChips()
					UI.Notify("success", "Attached", fname)
				else
					currentPath = fullPath
					refresh()
				end
			end))
		end
	end
	refresh()
	UI._cleanup.TrackConnection(attachBtn.MouseButton1Click:Connect(function()
		local path = trim(manual.Text)
		if path == "" then
			UI.Notify("warning", "Empty path", "Enter a path first.")
			return
		end
		if type(readfile) ~= "function" then
			UI.Notify("error", "Read failed", "readfile unavailable.")
			return
		end
		local okRead, content = pcall(function()
			return readfile(path)
		end)
		if not okRead then
			UI.Notify("error", "Read failed", tostring(content))
			return
		end
		local fname = path:match("([^/]+)$") or path
		table.insert(UI._attachments, { name = fname, content = tostring(content) })
		UI.RefreshChips()
		UI.Notify("success", "Attached", fname)
	end))
	UI._cleanup.TrackConnection(closeBtn.MouseButton1Click:Connect(function()
		modal:Destroy()
	end))
end

return UI
