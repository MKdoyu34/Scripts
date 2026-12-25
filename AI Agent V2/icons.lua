--[[ MK-Agent / icons.lua
	Icon manager backed by WindUI's icon repository (Footagesus/Icons).
	Icons are drawn as ImageLabels only. When a pack has no drawing for a semantic
	name, the lucide drawing is used, so an icon is never replaced by text.
]]

local V2_URL = "https://raw.githubusercontent.com/Footagesus/Icons/main/Main-v2.lua"
local V1_URL = "https://raw.githubusercontent.com/Footagesus/Icons/main/Main.lua"

-- Main-v2 checks a global named `request` and waits on ReplicatedStorage without it.
local V2_PRELUDE = "local request = request or http_request or true; "
-- Main.lua calls parseIconString without defining it.
local V1_PRELUDE = [[local function parseIconString(s)
	if type(s) == "string" then
		local i = s:find(":", 1, true)
		if i then return s:sub(1, i - 1), s:sub(i + 1) end
	end
	return nil, s
end
]]

local Icons = {
	Packs = { "lucide", "gravity", "geist", "solar", "craft", "sfsymbols" },
	Pack = "lucide",
	Refs = {},
	Module = nil,
	Error = nil,
}

-- semantic name = { lucide, gravity, geist, solar, craft, sfsymbols }; false falls back to lucide.
local MAP = {
	brand = { "sparkles", "sparkles", "sparkles", "magic-stick-linear", "sparkle-01-stroke", "sparkles" },
	bot = { "bot", "face-robot", "robot", false, "robot-stroke", false },
	plus = { "plus", "plus", "plus", "add-circle-linear", "add-plus-stroke", "plus" },
	settings = { "settings", "gear", "settings-gear", "settings-linear", "cog-settings-01-stroke", "gearshape" },
	back = { "arrow-left", "arrow-left", "arrow-left", "arrow-left-linear", "left-chevron-stroke", "arrowLeft" },
	send = { "arrow-up", "arrow-up", "arrow-up", "arrow-up-linear", "up-chevron-stroke", "arrowUp" },
	stop = { "square", "stop-fill", "stop-fill", "stop-linear", "stop-stroke", "stop" },
	paperclip = { "paperclip", "paperclip", "paperclip", "paperclip-linear", "attachment-paperclip-stroke", "paperclip" },
	x = { "x", "xmark", "cross", "close-circle-linear", "cross-multiply-stroke", "xmark" },
	pencil = { "pencil", "pencil", "pencil", "pen-linear", "edit-pencil-01-stroke", "pencil" },
	eye = { "eye", "eye", "eye", "eye-linear", "eye-view-stroke", "eye" },
	["eye-off"] = { "eye-off", "eye-slash", "eye-off", "eye-closed-linear", "eye-close-stroke", "eyeSlash" },
	["chevron-down"] = { "chevron-down", "chevron-down", "chevron-down", "alt-arrow-down-linear", "down-chevron-stroke", "chevronDown" },
	["chevron-right"] = { "chevron-right", "chevron-right", "chevron-right", "alt-arrow-right-linear", "right-chevron-stroke", "chevronRight" },
	trash = { "trash-2", "trash-bin", "trash", "trash-bin-trash-linear", "delete-bin-01-stroke", "trash" },
	check = { "check", "check", "check", "check-read-linear", "check-stroke", "checkmark" },
	warning = { "triangle-alert", "triangle-exclamation", "warning", "danger-triangle-linear", "alert-triangle-stroke", "exclamationmarkTriangle" },
	info = { "info", "circle-info", "information", "info-circle-linear", "info-circle-stroke", "infoCircle" },
	success = { "circle-check", "circle-check", "check-circle", "check-circle-linear", "radio-check-circle-01-stroke", "checkmarkCircle" },
	error = { "circle-x", "circle-xmark", "cross-circle", "close-circle-linear", "cross-circle-stroke", "xmarkCircle" },
	tools = { "wrench", "wrench", "wrench", "sledgehammer-linear", false, "hammer" },
	brain = { "brain", "bulb", false, "lightbulb-linear", "lightbulb-idea-01-stroke", "brain" },
	palette = { "palette", "palette", false, "palette-linear", "color-palette-01-stroke", "paintpalette" },
	users = { "users", "persons", "users", "users-group-rounded-linear", "people-group-01-stroke", "person2" },
	sliders = { "sliders-horizontal", "sliders", "settings-sliders", "slider-horizontal-linear", "tune-music-01-stroke", "sliderHorizontal3" },
	layers = { "layers", "layers", "layers", "layers-linear", "three-layer-stroke", "square2Layers3d" },
	minus = { "minus", "minus", "minus", "minus-circle-linear", "subtract-minus-stroke", "minus" },
	folder = { "folder", "folder", "folder-closed", "folder-linear", "folder-stroke", "folder" },
	file = { "file", "file", "file", "file-linear", false, "document" },
	message = { "message-square", false, "message", "chat-line-linear", "message-stroke", "message" },
	search = { "search", "magnifier", "magnifying-glass", "magnifer-linear", "search-stroke", "magnifyingglass" },
	globe = { "globe", "globe", "globe", "planet-linear", "globe-web-01-stroke", "globe" },
	book = { "book-open", "book-open", "book-open", "book-linear", "book-01-stroke", "book" },
	code = { "code", "code", "code", "code-linear", "code-01-stroke", "curlybraces" },
	calculator = { "calculator", "calculator", "calculator", "calculator-linear", "calculator-stroke", "function" },
	mouse = { "mouse-pointer", false, "cursor", "cursor-linear", "mouse-stroke", "pointerArrow" },
	keyboard = { "keyboard", "keyboard", false, "keyboard-linear", "keyboard-stroke", "keyboard" },
	cpu = { "cpu", "cpu", "cpu", "cpu-linear", "cpu-chip-stroke", "cpu" },
	refresh = { "refresh-cw", "arrow-rotate-right", "refresh-clockwise", "refresh-linear", "rotate-cw-01-stroke", "arrowClockwise" },
	key = { "key", "key", "key", "key-linear", "key-stroke", "key" },
	help = { "circle-question-mark", "circle-question", "question", "question-circle-linear", "question-help-circle-stroke", "questionmarkCircle" },
	copy = { "copy", "copy", "copy", "copy-linear", "copy-01-stroke", "clipboard" },
	gauge = { "gauge", "speedometer", "gauge", "spedometer-middle-linear", "speedmeter-01-stroke", "gaugeOpen" },
	compact = { "archive", "archive", "archive", "archive-linear", "box-stroke", "archivebox" },
	list = { "list", "list-ul", "list-unordered", "list-linear", false, "listBullet" },
	game = { "gamepad-2", false, false, "gamepad-linear", false, "gamecontroller" },
}
Icons.Map = MAP

local function fetchModule(url, prelude, compile)
	local okGet, source = pcall(function()
		return game:HttpGet(url)
	end)
	if not okGet or type(source) ~= "string" or #source < 100 then
		return nil, "download failed: " .. tostring(source):sub(1, 160)
	end
	local chunk, compileError = compile(prelude .. source)
	if not chunk then
		return nil, "compile failed: " .. tostring(compileError)
	end
	local okRun, result = pcall(chunk)
	if not okRun or type(result) ~= "table" or type(result.Icon) ~= "function" then
		return nil, "module failed: " .. tostring(result):sub(1, 160)
	end
	return result
end

function Icons:Load(pack)
	local module, v2Error = fetchModule(V2_URL, V2_PRELUDE, loadstring)
	if not module then
		local v1Error
		module, v1Error = fetchModule(V1_URL, V1_PRELUDE, loadstring)
		if not module then
			self.Error = ("Main-v2: %s | Main: %s"):format(tostring(v2Error), tostring(v1Error))
		end
	end
	self.Module = module
	if pack and table.find(self.Packs, pack) then
		self.Pack = pack
	end
	return module ~= nil, self.Error
end

local function lookup(self, name, pack)
	local ok, found = pcall(self.Module.Icon, name, pack)
	if ok and type(found) == "table" and type(found[1]) == "string" then
		return { image = found[1], data = found[2] or {} }
	end
	return nil
end

-- Returns the sprite for a semantic name in the current pack, or lucide's version of it.
function Icons:Resolve(name)
	if not self.Module then
		return nil
	end
	local entry = MAP[name]
	local column = table.find(self.Packs, self.Pack) or 1
	if entry and entry[column] then
		local found = lookup(self, entry[column], self.Pack)
		if found then
			return found, self.Pack
		end
	end
	return lookup(self, entry and entry[1] or name, "lucide"), "lucide"
end

local function paint(self, ref)
	local label = ref.label
	for _, part in ipairs(label:GetChildren()) do
		if part:IsA("ImageLabel") then
			part:Destroy()
		end
	end
	local sprite, pack = self:Resolve(ref.name)
	if not sprite then
		label.Image = ""
		return
	end
	label.Image = sprite.image
	label.ImageRectSize = sprite.data.ImageRectSize or Vector2.new(0, 0)
	label.ImageRectOffset = sprite.data.ImageRectPosition or Vector2.new(0, 0)

	-- Duotone packs ship extra layers that sit on top of the base sprite.
	for _, partName in ipairs(sprite.data.Parts or {}) do
		local part = lookup(self, partName, pack)
		if part then
			local layer = Instance.new("ImageLabel")
			layer.Name = "Layer"
			layer.BackgroundTransparency = 1
			layer.Size = UDim2.fromScale(1, 1)
			layer.ImageColor3 = label.ImageColor3
			layer.Image = part.image
			layer.ImageRectSize = part.data.ImageRectSize or Vector2.new(0, 0)
			layer.ImageRectOffset = part.data.ImageRectPosition or Vector2.new(0, 0)
			layer.Parent = label
		end
	end
end

function Icons:Create(name, size, color, parent)
	local label = Instance.new("ImageLabel")
	label.Name = "Icon_" .. name
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromOffset(size, size)
	label.ImageColor3 = color
	label.ScaleType = Enum.ScaleType.Fit
	local ref = { label = label, name = name }
	self.Refs[label] = ref
	paint(self, ref)
	label.Parent = parent
	return label
end

function Icons:SetIcon(label, name)
	local ref = self.Refs[label]
	if ref then
		ref.name = name
		paint(self, ref)
	end
end

function Icons:SetColor(label, color)
	label.ImageColor3 = color
	for _, layer in ipairs(label:GetChildren()) do
		if layer:IsA("ImageLabel") then
			layer.ImageColor3 = color
		end
	end
end

-- Drops references to icons that are no longer in the UI tree.
function Icons:Prune()
	local removed = 0
	for label in pairs(self.Refs) do
		if label.Parent == nil or not label:IsDescendantOf(game) then
			self.Refs[label] = nil
			removed += 1
		end
	end
	return removed
end

function Icons:SetPack(pack)
	if not table.find(self.Packs, pack) then
		return false
	end
	self.Pack = pack
	self:Prune()
	for _, ref in pairs(self.Refs) do
		paint(self, ref)
	end
	return true
end

function Icons:Clear()
	self.Refs = {}
	self.Module = nil
end

return Icons
