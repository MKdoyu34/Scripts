--[[ MK-Agent / ui.lua
	Glass interface. Views are drawn from state (chats, runs, config), so the window can
	be rebuilt at any time, for example when the theme changes in the middle of a run.
]]

local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

local UI = {
	view = "chat", -- "chat" or a settings tab id
	visible = true,
	chats = {},
	currentChat = nil,
	runs = {}, -- chat id -> run
	asks = {}, -- assistant message -> list of open or answered prompts
	views = {}, -- message or segment -> live view
	open = {}, -- expandable rows the user opened
	editing = {}, -- provider id -> true
	revealed = {}, -- provider id -> true while the API key is shown
	attachments = {},
	draft = "",
	sidebarOpen = false,
	pillPosition = nil,
}

local TABS = {
	{ id = "providers", name = "Providers", icon = "key" },
	{ id = "multiagent", name = "Multi-Agent", icon = "users" },
	{ id = "presets", name = "Presets", icon = "layers" },
	{ id = "configuration", name = "Configuration", icon = "sliders" },
	{ id = "themes", name = "Themes", icon = "palette" },
	{ id = "tools", name = "Tools (.json)", icon = "tools" },
}

local BLUE = Color3.fromRGB(59, 130, 246)
local RED = Color3.fromRGB(239, 68, 68)
local AMBER = Color3.fromRGB(245, 158, 11)

local MIN_WIDTH, MAX_WIDTH, MIN_HEIGHT, MAX_HEIGHT = 420, 1400, 340, 900
local NARROW = 660
local SIDEBAR = 208
local MAX_ATTACHMENT = 60000

local FAST = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SMOOTH = TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local ctx, theme

--------------------------------------------------------------------------------
-- Building blocks
--------------------------------------------------------------------------------

local order = 0

-- Elements keep the order they are created in unless LayoutOrder is given.
local function new(class, properties, parent)
	local instance = Instance.new(class)
	if instance:IsA("GuiObject") then
		order += 1
		instance.LayoutOrder = order
		instance.BorderSizePixel = 0
	end
	for key, value in pairs(properties or {}) do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function connect(signal, callback)
	return ctx.Cleanup:Connect(signal, callback)
end

local function tween(instance, info, properties)
	return ctx.Cleanup:Tween(instance, info, properties)
end

local function corner(parent, radius)
	return new("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function stroke(parent, color, transparency)
	return new("UIStroke", {
		Color = color or theme.border,
		Transparency = transparency or theme.borderAlpha,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function pad(parent, top, right, bottom, left)
	right = right or top
	return new("UIPadding", {
		PaddingTop = UDim.new(0, top),
		PaddingRight = UDim.new(0, right),
		PaddingBottom = UDim.new(0, bottom or top),
		PaddingLeft = UDim.new(0, left or right),
	}, parent)
end

local function list(parent, gap, horizontal, properties)
	local layout = new("UIListLayout", {
		Padding = UDim.new(0, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = horizontal and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical,
		VerticalAlignment = horizontal and Enum.VerticalAlignment.Center or Enum.VerticalAlignment.Top,
	}, parent)
	for key, value in pairs(properties or {}) do
		layout[key] = value
	end
	return layout
end

-- Transparent container. height nil means it grows with its content.
local function box(parent, height, properties)
	local frame = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, height or 0),
		AutomaticSize = height and Enum.AutomaticSize.None or Enum.AutomaticSize.Y,
	}, nil)
	for key, value in pairs(properties or {}) do
		frame[key] = value
	end
	frame.Parent = parent
	return frame
end

local function sheen(parent)
	new("Frame", {
		Name = "Sheen",
		BackgroundColor3 = theme.sheen,
		BackgroundTransparency = theme.dark and 0.82 or 0.3,
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -28, 0, 1),
		ZIndex = 3,
	}, parent)
end

local function glass(parent, properties, radius)
	local frame = new("Frame", {
		BackgroundColor3 = theme.surface,
		BackgroundTransparency = theme.surfaceAlpha,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, nil)
	for key, value in pairs(properties or {}) do
		frame[key] = value
	end
	corner(frame, radius or 12)
	stroke(frame)
	frame.Parent = parent
	return frame
end

-- Roblox measures TextSize as line height, so glyphs come out about 15% smaller than the
-- same number in a design tool. Sizes in this file are design sizes.
local function fontSize(size)
	return math.round(size * 1.15)
end

local function text(parent, content, size, properties)
	local label = new("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = fontSize(size or 13),
		TextColor3 = theme.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		Text = content,
	}, nil)
	for key, value in pairs(properties or {}) do
		label[key] = value
	end
	label.Parent = parent
	return label
end

-- One line of text that is cut with an ellipsis when it does not fit.
local function line(parent, content, size, properties)
	local merged = {
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AutomaticSize = Enum.AutomaticSize.None,
		TextYAlignment = Enum.TextYAlignment.Center,
		Size = UDim2.new(1, 0, 0, fontSize(size or 13) + 4),
	}
	for key, value in pairs(properties or {}) do
		merged[key] = value
	end
	return text(parent, content, size, merged)
end

local function textWidth(content, size, font)
	return TextService:GetTextSize(content, fontSize(size), font, Vector2.new(4000, 4000)).X
end

local function hover(button, normal, over)
	connect(button.MouseEnter, function()
		tween(button, FAST, { BackgroundTransparency = over })
	end)
	connect(button.MouseLeave, function()
		tween(button, FAST, { BackgroundTransparency = normal })
	end)
end

-- kind: "primary", "secondary" (default), "danger". Returns the button and a setter for its text.
local function button(parent, label, options)
	options = options or {}
	local kind = options.kind or "secondary"
	local fill = kind == "primary" and theme.accent or kind == "danger" and theme.danger or theme.surfaceAlt
	local color = kind == "primary" and theme.onAccent or kind == "danger" and theme.danger or theme.text
	local alpha = kind == "primary" and 0 or kind == "danger" and 0.86 or theme.surfaceAltAlpha + 0.2
	local width = textWidth(label, 13, Enum.Font.GothamMedium) + (options.icon and 22 or 0) + 28

	local instance = new("TextButton", {
		Name = "Button",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = fill,
		BackgroundTransparency = alpha,
		Size = options.size or UDim2.fromOffset(width, 34),
	}, nil)
	corner(instance, 9)
	if kind ~= "primary" then
		stroke(instance)
	end
	list(instance, 7, true, { HorizontalAlignment = Enum.HorizontalAlignment.Center })
	if options.icon then
		ctx.Icons:Create(options.icon, 15, color, instance).LayoutOrder = 1
	end
	local caption = new("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = fontSize(13),
		TextColor3 = color,
		Text = label,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 1, 0),
		LayoutOrder = 2,
	}, instance)
	hover(instance, alpha, kind == "primary" and 0.14 or math.max(0, alpha - 0.16))
	if options.onClick then
		connect(instance.Activated, options.onClick)
	end
	instance.Parent = parent
	return instance, function(value)
		caption.Text = value
	end
end

local function iconButton(parent, icon, onClick, options)
	options = options or {}
	local size = options.size or 32
	local alpha = options.fill and 0 or 1
	local instance = new("TextButton", {
		Name = "IconButton",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = options.fill or theme.surfaceAlt,
		BackgroundTransparency = alpha,
		Size = UDim2.fromOffset(size, size),
	}, nil)
	for key, value in pairs(options.properties or {}) do
		instance[key] = value
	end
	corner(instance, 9)
	local image = ctx.Icons:Create(icon, options.iconSize or 17, options.color or theme.muted, instance)
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	hover(instance, alpha, options.fill and 0.14 or 0.4)
	connect(instance.Activated, onClick)
	instance.Parent = parent
	return instance, image
end

local function input(parent, options)
	local holder = new("Frame", {
		Name = "Input",
		BackgroundColor3 = theme.bg,
		BackgroundTransparency = 0.35,
		Size = options.size or UDim2.new(1, 0, 0, 34),
		AutomaticSize = options.multiline and Enum.AutomaticSize.Y or Enum.AutomaticSize.None,
	}, nil)
	corner(holder, 9)
	local outline = stroke(holder)
	pad(holder, options.multiline and 9 or 0, options.rightInset or 11, options.multiline and 9 or 0, 11)
	local field = new("TextBox", {
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		ClipsDescendants = true,
		Font = options.font or Enum.Font.Gotham,
		TextSize = fontSize(13),
		TextColor3 = theme.text,
		PlaceholderColor3 = theme.muted,
		PlaceholderText = options.placeholder or "",
		Text = options.text or "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = options.multiline and Enum.TextYAlignment.Top or Enum.TextYAlignment.Center,
		TextWrapped = options.multiline or false,
		MultiLine = options.multiline or false,
		Size = options.multiline and UDim2.new(1, 0, 0, options.minHeight or 60) or UDim2.fromScale(1, 1),
		AutomaticSize = options.multiline and Enum.AutomaticSize.Y or Enum.AutomaticSize.None,
	}, holder)
	connect(field.Focused, function()
		tween(outline, FAST, { Color = theme.accent, Transparency = 0.25 })
	end)
	connect(field.FocusLost, function(enterPressed)
		tween(outline, FAST, { Color = theme.border, Transparency = theme.borderAlpha })
		if options.onCommit then
			options.onCommit(field.Text, field, enterPressed)
		end
	end)
	holder.Parent = parent
	return field, holder
end

local function numberInput(parent, value, minimum, maximum, onChange, options)
	options = options or {}
	return input(parent, {
		text = tostring(value),
		placeholder = options.placeholder,
		size = options.size or UDim2.fromOffset(86, 34),
		onCommit = function(raw, field)
			local parsed = tonumber(raw)
			if raw:match("^%s*$") and options.emptyValue then
				parsed = options.emptyValue
			end
			if parsed then
				value = math.clamp(options.decimals and parsed or math.floor(parsed), minimum, maximum)
				onChange(value)
			end
			field.Text = options.format and options.format(value) or tostring(value)
		end,
	})
end

local function toggle(parent, value, onChange)
	local instance = new("TextButton", {
		Name = "Toggle",
		AutoButtonColor = false,
		Text = "",
		Size = UDim2.fromOffset(42, 24),
		BackgroundColor3 = value and theme.accent or theme.surfaceAlt,
		BackgroundTransparency = value and 0 or 0.1,
	}, nil)
	corner(instance, 12)
	stroke(instance)
	local knob = new("Frame", {
		Size = UDim2.fromOffset(18, 18),
		Position = UDim2.fromOffset(value and 21 or 3, 3),
		BackgroundColor3 = value and theme.onAccent or theme.muted,
	}, instance)
	corner(knob, 9)

	local function set(state)
		value = state
		tween(instance, FAST, { BackgroundColor3 = value and theme.accent or theme.surfaceAlt, BackgroundTransparency = value and 0 or 0.1 })
		tween(knob, FAST, { Position = UDim2.fromOffset(value and 21 or 3, 3), BackgroundColor3 = value and theme.onAccent or theme.muted })
	end
	connect(instance.Activated, function()
		-- onChange can return false to keep the old value, for example until a warning is accepted.
		if onChange(not value) ~= false then
			set(not value)
		end
	end)
	instance.Parent = parent
	return instance, set
end

-- items: strings, or { value, label }. The popup is drawn above everything else.
local function dropdown(parent, items, value, onSelect, options)
	options = options or {}
	local function labelFor(current)
		for _, item in ipairs(items) do
			if type(item) == "table" and item.value == current then
				return item.label
			end
		end
		return current ~= nil and current ~= "" and tostring(current) or options.placeholder or "Select"
	end

	local instance = new("TextButton", {
		Name = "Dropdown",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = theme.bg,
		BackgroundTransparency = 0.35,
		Size = options.size or UDim2.new(1, 0, 0, 34),
	}, nil)
	corner(instance, 9)
	stroke(instance)
	local caption = line(instance, labelFor(value), 13, {
		Position = UDim2.fromOffset(11, 0),
		Size = UDim2.new(1, -38, 1, 0),
	})
	local chevron = ctx.Icons:Create("chevron-down", 14, theme.muted, instance)
	chevron.AnchorPoint = Vector2.new(1, 0.5)
	chevron.Position = UDim2.new(1, -10, 0.5, 0)
	hover(instance, 0.35, 0.2)

	connect(instance.Activated, function()
		local entries = type(options.getItems) == "function" and options.getItems() or items
		items = entries
		if #entries == 0 then
			ctx.Notifications:Notify("info", options.emptyTitle or "Nothing to choose yet", options.emptyText)
			return
		end
		UI:Popup(instance, entries, value, function(selected)
			value = selected
			caption.Text = labelFor(selected)
			onSelect(selected)
		end)
	end)
	instance.Parent = parent
	return instance
end

local function slider(parent, value, minimum, maximum, step, onChange, onRelease)
	local holder = new("TextButton", {
		Name = "Slider",
		AutoButtonColor = false,
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 28),
	}, nil)
	local track = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 0, 4),
		BackgroundColor3 = theme.surfaceAlt,
	}, holder)
	corner(track, 2)
	local fraction = (value - minimum) / (maximum - minimum)
	local fill = new("Frame", { Size = UDim2.fromScale(fraction, 1), BackgroundColor3 = theme.accent }, track)
	corner(fill, 2)
	local knob = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(fraction, 0.5),
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = theme.accent,
		ZIndex = 2,
	}, track)
	corner(knob, 8)
	stroke(knob, theme.bg, 0.2)

	local function set(newValue)
		value = newValue
		local portion = (value - minimum) / (maximum - minimum)
		fill.Size = UDim2.fromScale(portion, 1)
		knob.Position = UDim2.fromScale(portion, 0.5)
	end
	local function fromPosition(position)
		local portion = math.clamp((position.X - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
		local snapped = minimum + math.round(portion * (maximum - minimum) / step) * step
		set(math.clamp(snapped, minimum, maximum))
		onChange(value)
	end
	connect(holder.InputBegan, function(event)
		if event.UserInputType == Enum.UserInputType.MouseButton1 or event.UserInputType == Enum.UserInputType.Touch then
			fromPosition(event.Position)
			UI.drag = fromPosition
			UI.dragEnd = function()
				if onRelease then
					onRelease(value)
				end
			end
		end
	end)
	holder.Parent = parent
	return holder, set
end

local function scroller(parent, properties)
	local frame = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = theme.muted,
		ScrollBarImageTransparency = 0.5,
	}, nil)
	for key, value in pairs(properties or {}) do
		frame[key] = value
	end
	frame.Parent = parent
	return frame
end

-- Card with a heading, and a row builder for "label on the left, control on the right".
local function section(parent, title, description)
	local card = glass(parent, { Name = title })
	pad(card, 16)
	list(card, 14)
	local head = box(card)
	list(head, 4)
	text(head, title, 14, { Font = Enum.Font.GothamBold })
	if description then
		text(head, description, 12, { TextColor3 = theme.muted })
	end
	return card
end

local function row(parent, title, description, controlWidth)
	local holder = box(parent, nil, { Name = title })
	local left = box(holder, nil, { Size = UDim2.new(1, -(controlWidth + 14), 0, 0) })
	list(left, 3)
	text(left, title, 13, { Font = Enum.Font.GothamMedium })
	if description then
		text(left, description, 12, { TextColor3 = theme.muted })
	end
	local right = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(controlWidth, 34),
	}, holder)
	list(right, 8, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
	return right
end

local function clear(frame)
	for _, child in ipairs(frame:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function hexColor(code)
	local ok, color = pcall(Color3.fromHex, code)
	return ok and color or theme.accent
end

local function compactNumber(value)
	return value >= 1000 and ("%.1fk"):format(value / 1000) or tostring(value)
end

--------------------------------------------------------------------------------
-- 3x3 status grid
--------------------------------------------------------------------------------

local GRID_FRAMES = {
	typing = {
		{ cells = { 1 }, wait = 0.25 },
		{ cells = { 2, 4 }, wait = 0.25 },
		{ cells = { 3, 5, 7 }, wait = 0.25 },
		{ cells = { 6, 8 }, wait = 0.25 },
		{ cells = { 9 }, wait = 0.25 },
		{ cells = {}, wait = 0.5 },
	},
	thinking = {
		{ cells = { 4 }, wait = 0.5 },
		{ cells = { 5 }, wait = 0.5 },
		{ cells = { 6 }, wait = 0.5 },
		{ cells = {}, wait = 0.5 },
	},
}
UI.GridFrames = GRID_FRAMES

local CELL_IDLE, CELL_ACTIVE = 0.88, 0
local CELL_FADE = TweenInfo.new(0.22, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

local function statusGrid(parent)
	local holder = new("Frame", { Name = "StatusGrid", BackgroundTransparency = 1, Size = UDim2.fromOffset(20, 20) }, parent)
	local cells, lit = {}, {}
	for index = 1, 9 do
		local cell = new("Frame", {
			Name = "Cell" .. index,
			BackgroundColor3 = BLUE,
			BackgroundTransparency = CELL_IDLE,
			Position = UDim2.fromOffset((index - 1) % 3 * 7, math.floor((index - 1) / 3) * 7),
			Size = UDim2.fromOffset(6, 6),
		}, holder)
		corner(cell, 2)
		cells[index] = cell
	end

	local grid, generation = {}, 0
	function grid.SetMode(mode)
		if grid.mode == mode then
			return
		end
		grid.mode = mode
		generation += 1
		local mine = generation
		ctx.Cleanup:Spawn(function()
			local frames, step = GRID_FRAMES[mode], 1
			while mine == generation and holder.Parent do
				local active = {}
				for _, index in ipairs(frames[step].cells) do
					active[index] = true
				end
				-- Only cells that change are tweened: new ones fade in while old ones fade out.
				for index, cell in ipairs(cells) do
					if (active[index] or false) ~= (lit[index] or false) then
						lit[index] = active[index]
						tween(cell, CELL_FADE, { BackgroundTransparency = active[index] and CELL_ACTIVE or CELL_IDLE })
					end
				end
				task.wait(frames[step].wait)
				step = step % #frames + 1
			end
		end)
	end
	return grid
end

--------------------------------------------------------------------------------
-- Popup and modal layers
--------------------------------------------------------------------------------

function UI:ClosePopup()
	if self.popup then
		self.popup:Destroy()
		self.popup = nil
	end
end

function UI:Popup(anchor, items, selected, onSelect)
	self:ClosePopup()
	local layer = new("TextButton", {
		Name = "Popup",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 60,
	}, self.gui)
	self.popup = layer
	connect(layer.Activated, function()
		self:ClosePopup()
	end)

	local searchable = #items > 9
	local rowHeight = 32
	local width = math.max(anchor.AbsoluteSize.X, 180)
	local height = math.min(#items * rowHeight + 10, 250) + (searchable and 42 or 0)
	local origin = anchor.AbsolutePosition - self.gui.AbsolutePosition
	local bounds = self.gui.AbsoluteSize
	local y = origin.Y + anchor.AbsoluteSize.Y + 4
	if y + height > bounds.Y - 8 then
		y = math.max(8, origin.Y - height - 4)
	end
	local panel = new("TextButton", {
		Name = "Menu",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = theme.surface,
		BackgroundTransparency = 0.03,
		Position = UDim2.fromOffset(math.clamp(origin.X, 8, math.max(8, bounds.X - width - 8)), y),
		Size = UDim2.fromOffset(width, height),
	}, layer)
	corner(panel, 10)
	stroke(panel)

	local menu = scroller(panel, {
		Position = UDim2.fromOffset(0, searchable and 42 or 0),
		Size = UDim2.new(1, 0, 1, searchable and -42 or 0),
	})
	pad(menu, 5)
	list(menu, 0)

	local function fill(filter)
		clear(menu)
		for _, item in ipairs(items) do
			local value = type(item) == "table" and item.value or item
			local label = type(item) == "table" and item.label or tostring(item)
			if filter == "" or label:lower():find(filter, 1, true) then
				local active = value == selected
				local option = new("TextButton", {
					AutoButtonColor = false,
					Text = "",
					BackgroundColor3 = active and theme.accentSoft or theme.surfaceAlt,
					BackgroundTransparency = active and 0.2 or 1,
					Size = UDim2.new(1, 0, 0, rowHeight),
				}, menu)
				corner(option, 7)
				line(option, label, 13, { Position = UDim2.fromOffset(9, 0), Size = UDim2.new(1, -18, 1, 0) })
				hover(option, active and 0.2 or 1, active and 0.1 or 0.4)
				connect(option.Activated, function()
					self:ClosePopup()
					onSelect(value)
				end)
			end
		end
	end
	if searchable then
		local field, holder = input(panel, {
			placeholder = "Search " .. #items .. " options",
			size = UDim2.new(1, -12, 0, 32),
		})
		holder.Position = UDim2.fromOffset(6, 6)
		connect(field:GetPropertyChangedSignal("Text"), function()
			fill(field.Text:lower())
		end)
	end
	fill("")
end

function UI:CloseModal()
	if self.modal then
		self.modal:Destroy()
		self.modal = nil
	end
end

-- build(body) fills a vertical list. The panel scrolls when the window is too short for it.
function UI:Modal(width, build)
	self:CloseModal()
	self:ClosePopup()
	local layer = new("TextButton", {
		Name = "Modal",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 30,
	}, self.window)
	corner(layer, 16)
	self.modal = layer
	tween(layer, SMOOTH, { BackgroundTransparency = 0.42 })

	local available = self.window.AbsoluteSize
	local panel = new("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 10),
		Size = UDim2.fromOffset(math.min(width, available.X - 24), 120),
		BackgroundColor3 = theme.surface,
		BackgroundTransparency = 0.04,
	}, layer)
	corner(panel, 16)
	stroke(panel)
	sheen(panel)
	tween(panel, SMOOTH, { Position = UDim2.fromScale(0.5, 0.5) })

	local body = scroller(panel)
	pad(body, 22)
	local layout = list(body, 14)
	local function fit()
		panel.Size = UDim2.fromOffset(panel.Size.X.Offset, math.min(layout.AbsoluteContentSize.Y + 44, self.window.AbsoluteSize.Y - 24))
	end
	connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), fit)
	build(body)
	fit()
	return body
end

--------------------------------------------------------------------------------
-- Chats
--------------------------------------------------------------------------------

function UI:SaveChats()
	if self.chatSavePending then
		return
	end
	self.chatSavePending = true
	task.delay(0.6, function()
		if self.chatSavePending then
			self.chatSavePending = false
			ctx.SaveJson("chats.json", self.chats)
		end
	end)
end

function UI:NewChat()
	-- Reuse an empty chat, so pressing the button twice does not fill the history.
	for _, chat in ipairs(self.chats) do
		if #chat.messages == 0 then
			self:OpenChat(chat)
			return chat
		end
	end
	local chat = { id = HttpService:GenerateGUID(false), title = "New chat", updated = os.time(), messages = {} }
	table.insert(self.chats, 1, chat)
	self:OpenChat(chat)
	return chat
end

function UI:OpenChat(chat)
	self.currentChat = chat
	self.view = "chat"
	self.sidebarOpen = false
	self:Render()
end

function UI:DeleteChat(chat)
	local run = self.runs[chat.id]
	if run then
		self:StopRun(run)
	end
	local index = table.find(self.chats, chat)
	if index then
		table.remove(self.chats, index)
	end
	if self.currentChat == chat then
		self.currentChat = self.chats[1]
	end
	self:SaveChats()
	if not self.currentChat then
		self:NewChat()
	else
		self:Render()
	end
end

-- Called by the chat-compaction tool, the toolbar button and the automatic check.
function UI:ChatCompacted(chat)
	self:SaveChats()
	if self.view == "chat" and self.currentChat == chat then
		self:RenderContent()
		self:UpdateTopbar()
	end
end

function UI:CompactCurrent()
	local chat = self.currentChat
	if self.runs[chat.id] then
		ctx.Notifications:Notify("info", "Wait for the reply to finish", "The agent can also compact the chat itself.")
		return
	end
	if self.compacting then
		return
	end
	self.compacting = true
	ctx.Notifications:PushPending()
	ctx.Cleanup:Spawn(function()
		local called, ok, info = pcall(ctx.Providers.CompactChat, ctx.Providers, chat, nil)
		self.compacting = false
		ctx.Notifications:PopPending()
		if called and ok then
			ctx.Notifications:Notify("success", "Chat compacted", ("%d messages summarized. Context went from about %s to %s tokens."):format(
				info.compacted_messages, compactNumber(info.tokens_before), compactNumber(info.tokens_after)))
			self:ChatCompacted(chat)
		else
			local reason = tostring(called and info or ok)
			local tooShort = reason:find("not enough", 1, true) ~= nil
			ctx.Notifications:Notify(tooShort and "info" or "error", "Chat was not compacted", reason)
		end
	end)
end

--------------------------------------------------------------------------------
-- Running the agent
--------------------------------------------------------------------------------

function UI:IsViewing(chat)
	return self.visible and self.view == "chat" and self.currentChat == chat
end

function UI:FinishRun(run, failure)
	if run.done then
		return
	end
	run.done = true
	local message = run.message
	local kept = {}
	for _, segment in ipairs(message.segments) do
		if (segment.text or "") ~= "" or (segment.thinking or "") ~= "" or segment.tools or segment.note then
			table.insert(kept, segment)
		end
	end
	message.segments = kept
	message.stopped = run.cancelled or nil
	if failure and not run.cancelled then
		message.error = failure
		ctx.Notifications:Notify("error", "The request failed", failure:sub(1, 220))
	end
	self.runs[run.chat.id] = nil
	run.chat.updated = os.time()
	ctx.Notifications:PopPending()
	if not run.cancelled and not self:IsViewing(run.chat) then
		ctx.Notifications:AddUnread(1)
	end
	self:SaveChats()
	if self.gui then
		self:RefreshMessage(message)
		self:UpdateComposer()
		self:RenderSidebar()
		self:UpdateTopbar()
	end
end

function UI:StopRun(run)
	run.cancelled = true
	self:FinishRun(run)
end

-- Executors return whole responses, so new text is played back in small steps.
local function playback(run, full, seconds, show)
	local position, total = 0, #full
	local started = os.clock()
	while position < total and not run.cancelled do
		position = math.min(total, math.ceil(total * (os.clock() - started + 0.03) / seconds))
		while position < total and full:byte(position + 1) >= 0x80 and full:byte(position + 1) < 0xC0 do
			position += 1
		end
		show(full:sub(1, position))
		task.wait(0.03)
	end
	show(full)
end

function UI:MakeCallbacks(run)
	local message = run.message
	local callbacks = {}
	function callbacks.segment(label)
		local segment = { label = label }
		if not run.cancelled then
			table.insert(message.segments, segment)
			self:AppendSegment(message, segment)
		end
		return segment
	end
	function callbacks.status(mode)
		run.mode = mode
		run.statusText = nil
		self:UpdateLive(message)
	end
	function callbacks.thinking(segment, full)
		segment.thinking = full
		callbacks.status("thinking")
		playback(run, full, math.clamp(#full / 900, 0.4, 4), function(shown)
			local view = self.views[segment]
			if view then
				view.ShowThinking(shown)
			end
		end)
	end
	function callbacks.text(segment, full)
		segment.text = full
		callbacks.status("typing")
		playback(run, full, math.clamp(#full / 700, 0.3, 3.5), function(shown)
			local view = self.views[segment]
			if view then
				view.ShowText(shown, shown == full)
			end
		end)
	end
	function callbacks.tools(segment)
		local view = self.views[segment]
		if view and not run.done then
			view.ShowTools()
		end
	end
	function callbacks.wait(seconds, reason)
		run.statusText = ("Waiting %d s for the rate limit"):format(seconds)
		self:UpdateLive(message)
		ctx.Notifications:Notify("warning", "Rate limit reached", ("%s The request continues in %d seconds."):format(reason, seconds))
	end
	return callbacks
end

function UI:StartRun(chat)
	local setup = ctx.Config.multiAgent
	local message = { role = "assistant", segments = {}, multiAgent = setup.enabled or nil }
	table.insert(chat.messages, message)
	local run = { chat = chat, message = message, cancelled = false, mode = "thinking" }
	self.runs[chat.id] = run
	chat.updated = os.time()
	ctx.Notifications:PushPending()
	self.stick = true
	self:Render()
	self:SaveChats()

	-- Compaction and trimming can move the message, so its index is looked up every time.
	local function lastIndex()
		return (table.find(chat.messages, message) or #chat.messages) - 1
	end
	ctx.Cleanup:Spawn(function()
		local ok, reply, failure = pcall(function()
			if ctx.Config.autoCompact and ctx.Providers:EstimateTokens(chat) > ctx.Config.compactThreshold then
				run.statusText = "Compacting older messages"
				self:UpdateLive(message)
				if ctx.Providers:CompactChat(chat, run) then
					self:ChatCompacted(chat)
				end
				run.statusText = nil
			end
			local runner = setup.enabled and ctx.Providers.RunMulti or ctx.Providers.RunSingle
			return runner(ctx.Providers, chat, lastIndex, run, self:MakeCallbacks(run))
		end)
		if not ok then
			self:FinishRun(run, "Internal error: " .. tostring(reply))
		else
			self:FinishRun(run, reply == nil and (failure or "No reply") or nil)
		end
	end)
end

function UI:Send()
	local chat = self.currentChat
	if not chat or self.runs[chat.id] then
		return
	end
	local content = self.draft:match("^%s*(.-)%s*$")
	if content == "" and #self.attachments == 0 then
		return
	end
	if #chat.messages == 0 then
		local title = (content ~= "" and content or self.attachments[1].name):gsub("%s+", " ")
		chat.title = #title > 42 and ctx.Tools.Truncate(title, 40):match("^[^\n]*") .. "..." or title
	end
	table.insert(chat.messages, {
		role = "user",
		content = content ~= "" and content or "Please look at the attached files.",
		attachments = #self.attachments > 0 and self.attachments or nil,
	})
	-- The most recent chat stays on top of the history.
	table.remove(self.chats, table.find(self.chats, chat))
	table.insert(self.chats, 1, chat)
	self.attachments, self.draft = {}, ""
	self:StartRun(chat)
end

function UI:Retry(chat, message)
	local index = table.find(chat.messages, message)
	if index and index == #chat.messages and not self.runs[chat.id] then
		table.remove(chat.messages, index)
		self:StartRun(chat)
	end
end

-- Shows a prompt inside the chat and pauses the calling tool until it is answered.
function UI:Prompt(run, prompt)
	local message = run.message
	self.asks[message] = self.asks[message] or {}
	table.insert(self.asks[message], prompt)
	ctx.Notifications:PushPending()
	run.statusText = "Waiting for you"
	self:UpdateLive(message)
	self:RenderAsks(message)
	if not self:IsViewing(run.chat) then
		ctx.Notifications:Notify("warning", "Your input is needed", prompt.question, 8)
	end
	while prompt.answer == nil and not run.cancelled do
		task.wait(0.05)
	end
	run.statusText = nil
	ctx.Notifications:PopPending()
	self:UpdateLive(message)
	return prompt.answer
end

function UI:AskUser(run, question, options)
	return self:Prompt(run, { kind = "ask", question = question, options = options })
end

function UI:AskApproval(run, name, argsText)
	return self:Prompt(run, { kind = "approval", question = "Allow " .. name .. "?", details = argsText, tool = name })
end

-- True when a screen point is over the MK-Agent window or its toggle button.
function UI:OwnsPoint(x, y)
	if not self.gui then
		return false
	end
	local origin = self.gui.AbsolutePosition
	for _, frame in ipairs({ self.pill, self.window }) do
		local position, size = frame.AbsolutePosition - origin, frame.AbsoluteSize
		if frame.Visible and x >= position.X and x <= position.X + size.X and y >= position.Y and y <= position.Y + size.Y then
			return true
		end
	end
	return false
end

--------------------------------------------------------------------------------
-- Message rendering
--------------------------------------------------------------------------------

local function toRichText(source)
	source = source:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
	local codes = {}
	source = source:gsub("`([^`\n]+)`", function(code)
		table.insert(codes, code)
		return "\1" .. #codes .. "\1"
	end)
	source = source:gsub("%*%*([^\n]-)%*%*", "<b>%1</b>")
	source = ("\n" .. source):gsub("\n#+%s+([^\n]+)", "\n<b>%1</b>"):gsub("\n(%s*)%*%s+", "\n%1- "):sub(2)
	return (source:gsub("\1(%d+)\1", function(index)
		return '<font face="Code">' .. codes[tonumber(index)] .. "</font>"
	end))
end
UI.ToRichText = toRichText

local function copyText(content)
	if type(setclipboard) == "function" then
		pcall(setclipboard, content)
		ctx.Notifications:Notify("success", "Copied", nil, 2)
	else
		ctx.Notifications:Notify("warning", "Copy is unavailable", "This executor has no clipboard access.")
	end
end

local function codeBlock(parent, language, source)
	local card = new("Frame", {
		Name = "Code",
		BackgroundColor3 = theme.sidebar,
		BackgroundTransparency = 0.1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, parent)
	corner(card, 10)
	stroke(card)
	list(card, 0)
	local head = box(card, 32)
	line(head, language ~= "" and language or "code", 12, {
		TextColor3 = theme.muted, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -56, 1, 0),
	})
	iconButton(head, "copy", function()
		copyText(source)
	end, { size = 26, iconSize = 14, properties = { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0) } })
	local body = box(card)
	pad(body, 0, 12, 12, 12)
	text(body, source, 12, { Font = Enum.Font.Code })
end

local function renderMarkdown(parent, source)
	clear(parent)
	local position = 1
	local function prose(chunk)
		chunk = chunk:match("^%s*(.-)%s*$")
		if chunk ~= "" then
			text(parent, toRichText(chunk), 14, { RichText = true, LineHeight = 1.18 })
		end
	end
	while true do
		local first, last, language, code = source:find("```([^\n`]*)\n(.-)\n?```", position)
		if not first then
			break
		end
		prose(source:sub(position, first - 1))
		codeBlock(parent, language:match("^%s*(.-)%s*$"), code)
		position = last + 1
	end
	prose(source:sub(position))
end

function UI:RenderUserMessage(parent, message)
	local holder = box(parent, nil, { Name = "User" })
	list(holder, 6, false, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
	local limit = math.max(180, self.content.AbsoluteSize.X * 0.74)
	if message.attachments then
		for _, file in ipairs(message.attachments) do
			self:Chip(holder, file)
		end
	end
	local size = TextService:GetTextSize(message.content, fontSize(14), Enum.Font.Gotham, Vector2.new(limit - 28, 100000))
	local bubble = new("Frame", {
		Name = "Bubble",
		BackgroundColor3 = theme.userBubble,
		BackgroundTransparency = 0.14,
		Size = UDim2.fromOffset(math.min(limit, math.ceil(size.X) + 32), 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, holder)
	corner(bubble, 14)
	stroke(bubble)
	pad(bubble, 10, 14)
	text(bubble, message.content, 14, { LineHeight = 1.15 })
end

function UI:Chip(parent, file, onRemove)
	local width = math.min(240, textWidth(file.name, 12, Enum.Font.GothamMedium) + (onRemove and 66 or 40))
	local chip = new("Frame", {
		Name = "Chip",
		BackgroundColor3 = theme.surfaceAlt,
		BackgroundTransparency = theme.surfaceAltAlpha,
		Size = UDim2.fromOffset(width, 28),
	}, parent)
	corner(chip, 8)
	stroke(chip)
	local icon = ctx.Icons:Create("file", 14, theme.muted, chip)
	icon.Position = UDim2.fromOffset(9, 7)
	line(chip, file.name, 12, {
		Font = Enum.Font.GothamMedium, Position = UDim2.fromOffset(29, 0), Size = UDim2.new(1, onRemove and -56 or -38, 1, 0),
	})
	if onRemove then
		iconButton(chip, "x", onRemove, {
			size = 22, iconSize = 12, properties = { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -3, 0.5, 0) },
		})
	end
	return chip
end

local STATUS_LOOK = {
	running = { icon = "refresh", color = "accent", label = "Running" },
	pending = { icon = "help", color = "warning", label = "Needs approval" },
	done = { icon = "success", color = "success", label = "Done" },
	error = { icon = "error", color = "danger", label = "Failed" },
	denied = { icon = "error", color = "danger", label = "Not allowed" },
}

-- Header button that expands a body below it.
function UI:Disclosure(parent, icon, label, isOpen, onToggle)
	local head = new("TextButton", {
		Name = "Disclosure",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = theme.surfaceAlt,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 32),
	}, parent)
	corner(head, 9)
	hover(head, 1, 0.6)
	local image = ctx.Icons:Create(icon, 15, theme.muted, head)
	image.Position = UDim2.fromOffset(10, 8)
	line(head, label, 12, {
		Font = Enum.Font.GothamMedium, TextColor3 = theme.muted, Position = UDim2.fromOffset(33, 0), Size = UDim2.new(1, -64, 1, 0),
	})
	local chevron = ctx.Icons:Create(isOpen and "chevron-down" or "chevron-right", 14, theme.muted, head)
	chevron.AnchorPoint = Vector2.new(1, 0.5)
	chevron.Position = UDim2.new(1, -10, 0.5, 0)
	connect(head.Activated, onToggle)
	return head
end

function UI:RenderTools(holder, segment, isLive)
	clear(holder)
	local entries = segment.tools or {}
	if #entries > 0 then
		local isOpen = self.open[entries]
		if isOpen == nil then
			isOpen = isLive
		end
		local card = glass(holder, { Name = "ToolsUsed", BackgroundTransparency = theme.surfaceAlpha + 0.2 }, 10)
		list(card, 0)
		self:Disclosure(card, "tools", ("Tools Used (%d)"):format(#entries), isOpen, function()
			self.open[entries] = not isOpen
			self:RenderTools(holder, segment, isLive)
		end)
		for _, entry in ipairs(isOpen and entries or {}) do
			local look = STATUS_LOOK[entry.status] or STATUS_LOOK.done
			local item = new("TextButton", {
				Name = entry.name,
				AutoButtonColor = false,
				Text = "",
				BackgroundColor3 = theme.surfaceAlt,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 30),
			}, card)
			hover(item, 1, 0.6)
			local icon = ctx.Icons:Create(look.icon, 14, theme[look.color], item)
			icon.Position = UDim2.fromOffset(11, 8)
			line(item, entry.name, 12, { Font = Enum.Font.Code, Position = UDim2.fromOffset(33, 0), Size = UDim2.new(1, -150, 1, 0) })
			line(item, look.label, 12, {
				TextColor3 = theme[look.color], TextXAlignment = Enum.TextXAlignment.Right,
				AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -30, 0, 0), Size = UDim2.new(0, 110, 1, 0),
			})
			local chevron = ctx.Icons:Create(self.open[entry] and "chevron-down" or "chevron-right", 12, theme.muted, item)
			chevron.AnchorPoint = Vector2.new(1, 0.5)
			chevron.Position = UDim2.new(1, -11, 0.5, 0)
			connect(item.Activated, function()
				self.open[entry] = not self.open[entry]
				self:RenderTools(holder, segment, isLive)
			end)
			if self.open[entry] then
				local details = box(card)
				pad(details, 4, 14, 12, 33)
				list(details, 6)
				if entry.argsText ~= "" then
					text(details, "Arguments", 11, { TextColor3 = theme.muted, Font = Enum.Font.GothamMedium })
					text(details, entry.argsText, 12, { Font = Enum.Font.Code })
				end
				text(details, "Result", 11, { TextColor3 = theme.muted, Font = Enum.Font.GothamMedium })
				text(details, entry.result and ctx.Tools.Truncate(entry.result, 3000) or "Waiting for the result", 12, { Font = Enum.Font.Code })
			end
		end
	end
	if segment.note then
		text(holder, segment.note, 12, { TextColor3 = theme.warning })
	end
end

function UI:RenderThinking(holder, segment, isLive, initial)
	clear(holder)
	local isOpen = self.open[segment]
	if isOpen == nil then
		isOpen = isLive
	end
	local card = glass(holder, { Name = "Thinking", BackgroundTransparency = theme.surfaceAlpha + 0.2 }, 10)
	list(card, 0)
	self:Disclosure(card, "brain", "Thinking", isOpen, function()
		self.open[segment] = not isOpen
		self:RenderThinking(holder, segment, isLive, segment.thinking)
	end)
	if not isOpen then
		return function() end
	end

	if ctx.Config.thinkingDisplay == "auto" then
		local body = box(card, nil, { Name = "AutoSize" })
		pad(body, 0, 14, 12, 33)
		local label = text(body, initial, 13, { TextColor3 = theme.muted, LineHeight = 1.15 })
		return function(shown)
			label.Text = shown
		end
	end

	local frame = scroller(card, { Name = "FixedFrame", Size = UDim2.new(1, 0, 0, 128) })
	pad(frame, 0, 14, 12, 33)
	local label = text(frame, initial, 13, { TextColor3 = theme.muted, LineHeight = 1.15 })
	if isLive then
		connect(frame:GetPropertyChangedSignal("AbsoluteCanvasSize"), function()
			local bottom = math.max(0, frame.AbsoluteCanvasSize.Y - frame.AbsoluteSize.Y)
			tween(frame, FAST, { CanvasPosition = Vector2.new(0, bottom) })
		end)
	end
	return function(shown)
		label.Text = shown
	end
end

function UI:AppendSegment(message, segment)
	local parentView = self.views[message]
	if not parentView then
		return
	end
	local run = self:RunFor(message)
	local isLive = run ~= nil
	local holder = box(parentView.segments, nil, { Name = "Segment" })
	list(holder, 8)
	if segment.label then
		text(holder, segment.label, 12, { Font = Enum.Font.GothamBold, TextColor3 = theme.accent })
	end
	local thinkingHolder = box(holder)
	list(thinkingHolder, 0)
	local textHolder = box(holder, nil, { Name = "Text" })
	list(textHolder, 10)
	local toolsHolder = box(holder)
	list(toolsHolder, 6)

	local setThinking, liveLabel
	local view = {}
	function view.ShowThinking(shown)
		if not setThinking then
			setThinking = self:RenderThinking(thinkingHolder, segment, isLive, shown)
		else
			setThinking(shown)
		end
	end
	function view.ShowText(shown, complete)
		if complete then
			liveLabel = nil
			renderMarkdown(textHolder, shown)
			return
		end
		if not liveLabel then
			clear(textHolder)
			liveLabel = text(textHolder, "", 14, { LineHeight = 1.18 })
		end
		liveLabel.Text = shown
	end
	function view.ShowTools()
		self:RenderTools(toolsHolder, segment, isLive)
	end
	self.views[segment] = view

	if segment.thinking then
		view.ShowThinking(segment.thinking)
	end
	if segment.text then
		view.ShowText(segment.text, true)
	end
	if segment.tools or segment.note then
		view.ShowTools()
	end
end

function UI:RunFor(message)
	for _, run in pairs(self.runs) do
		if run.message == message then
			return run
		end
	end
	return nil
end

function UI:RenderAsks(message)
	local view = self.views[message]
	if not view then
		return
	end
	clear(view.asks)
	for _, prompt in ipairs(self.asks[message] or {}) do
		local isAnswered = prompt.answer ~= nil
		local isApproval = prompt.kind == "approval"
		local card = glass(view.asks, { Name = "AskUser" })
		pad(card, 14)
		list(card, 10)
		local head = box(card)
		local icon = ctx.Icons:Create(isApproval and "warning" or "help", 17, isAnswered and theme.muted or theme.warning, head)
		icon.Position = UDim2.fromOffset(0, 0)
		text(head, prompt.question, 14, {
			Font = Enum.Font.GothamMedium, Position = UDim2.fromOffset(26, 0), Size = UDim2.new(1, -26, 0, 0),
		})
		if prompt.details and prompt.details ~= "" and not isAnswered then
			text(card, ctx.Tools.Truncate(prompt.details, 900), 12, { Font = Enum.Font.Code, TextColor3 = theme.muted })
		end

		local function answer(value)
			if prompt.answer == nil then
				prompt.answer = value
				self:RenderAsks(message)
			end
		end
		if isAnswered then
			local labels = { allow = "Allowed once", always = "Allowed for this session", deny = "Not allowed" }
			text(card, isApproval and labels[prompt.answer] or prompt.answer, 13, { TextColor3 = theme.muted })
		elseif isApproval then
			local actions = box(card, nil)
			list(actions, 8, true, { Wraps = true })
			button(actions, "Allow once", { kind = "primary", onClick = function() answer("allow") end })
			button(actions, "Allow for this session", { onClick = function() answer("always") end })
			button(actions, "Don't allow", { onClick = function() answer("deny") end })
		else
			for _, option in ipairs(prompt.options) do
				local choice = new("TextButton", {
					Name = "Option",
					AutoButtonColor = false,
					Text = "",
					BackgroundColor3 = theme.surfaceAlt,
					BackgroundTransparency = theme.surfaceAltAlpha + 0.2,
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
				}, card)
				corner(choice, 9)
				stroke(choice)
				pad(choice, 10, 12)
				text(choice, option, 13)
				hover(choice, theme.surfaceAltAlpha + 0.2, theme.surfaceAltAlpha)
				connect(choice.Activated, function()
					answer(option)
				end)
			end
			local custom = box(card, 34)
			local field = nil
			local function submit()
				local value = field.Text:match("^%s*(.-)%s*$")
				if value ~= "" then
					answer(value)
				end
			end
			field = input(custom, {
				placeholder = "Or type your own answer",
				size = UDim2.new(1, -92, 0, 34),
				onCommit = function(_, _, enterPressed)
					if enterPressed then
						submit()
					end
				end,
			})
			local send = button(custom, "Submit", { kind = "primary", size = UDim2.fromOffset(84, 34), onClick = submit })
			send.AnchorPoint = Vector2.new(1, 0)
			send.Position = UDim2.fromScale(1, 0)
		end
	end
end

function UI:UpdateLive(message)
	local view = self.views[message]
	local run = self:RunFor(message)
	if view and run and view.grid then
		view.grid.SetMode(run.mode or "thinking")
		view.status.Text = run.statusText or (run.mode == "typing" and "Typing" or "Thinking")
	end
end

function UI:RenderAssistantMessage(parent, message)
	local run = self:RunFor(message)
	local holder = box(parent, nil, { Name = "Assistant" })
	list(holder, 10)
	local head = box(holder, 20)
	ctx.Icons:Create("brand", 16, theme.accent, head).Position = UDim2.fromOffset(0, 2)
	line(head, message.multiAgent and "MK-Agent team" or "MK-Agent", 13, {
		Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(24, 0), Size = UDim2.new(1, -24, 1, 0),
	})
	local view = { segments = box(holder, nil, { Name = "Segments" }) }
	list(view.segments, 14)
	view.asks = box(holder, nil, { Name = "Asks" })
	list(view.asks, 8)
	self.views[message] = view

	for _, segment in ipairs(message.segments) do
		self:AppendSegment(message, segment)
	end
	self:RenderAsks(message)

	if run then
		local live = box(holder, 22, { Name = "Live" })
		view.grid = statusGrid(live)
		view.status = line(live, "Thinking", 12, {
			TextColor3 = theme.muted, Position = UDim2.fromOffset(30, 0), Size = UDim2.new(1, -30, 1, 0),
		})
		self:UpdateLive(message)
		return holder
	end

	if message.error then
		local card = glass(holder, { Name = "Error" })
		stroke(card, theme.danger, 0.6)
		pad(card, 12, 14)
		list(card, 10)
		text(card, message.error, 13, { TextColor3 = theme.danger })
		local actions = box(card, 34)
		list(actions, 8, true)
		button(actions, "Try again", { icon = "refresh", onClick = function()
			self:Retry(self.currentChat, message)
		end })
		if message.error:find("Settings > ", 1, true) then
			button(actions, "Open settings", { icon = "settings", onClick = function()
				self:OpenSettings(message.error:find("Multi-Agent", 1, true) and "multiagent" or "providers")
			end })
		end
	elseif message.stopped then
		text(holder, "Stopped", 12, { TextColor3 = theme.muted })
	end
	local answer = ctx.Providers:AnswerText(message)
	if answer ~= "" then
		iconButton(holder, "copy", function()
			copyText(answer)
		end, { size = 28, iconSize = 14 })
	end
	return holder
end

-- Redraws one message in place, keeping its position in the feed.
function UI:RefreshMessage(message)
	local slot = self.slots and self.slots[message]
	if slot and slot.Parent then
		clear(slot)
		self:RenderAssistantMessage(slot, message)
	end
end

--------------------------------------------------------------------------------
-- Chat view
--------------------------------------------------------------------------------

function UI:RenderEmptyChat(feed)
	local holder = box(feed, nil, { Name = "Empty" })
	pad(holder, 36, 0, 0)
	list(holder, 10, false, { HorizontalAlignment = Enum.HorizontalAlignment.Center })
	ctx.Icons:Create("brand", 34, theme.accent, holder)
	text(holder, "What should we work on?", 20, { Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center })
	local provider = ctx.Providers:Active()
	local needsKey = provider.apiKey == "" and provider.locked
	if needsKey or provider.model == "" then
		text(holder, needsKey and ("Add an API key for %s, or set up another provider, to start chatting."):format(provider.name)
			or ("Choose a model for %s to start chatting."):format(provider.name), 13,
			{ TextColor3 = theme.muted, TextXAlignment = Enum.TextXAlignment.Center })
		button(holder, "Open Providers", { kind = "primary", icon = "key", onClick = function()
			self:OpenSettings("providers")
		end })
		return
	end
	for _, suggestion in ipairs({
		"Find every RemoteEvent in this game and group them by folder",
		"Check my FPS and ping, then suggest what to turn down",
		"Look up how UIListLayout wrapping works in the Roblox docs",
	}) do
		local prompt = new("TextButton", {
			AutoButtonColor = false, Text = "", BackgroundColor3 = theme.surface, BackgroundTransparency = theme.surfaceAlpha,
			Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		}, holder)
		new("UISizeConstraint", { MaxSize = Vector2.new(460, math.huge) }, prompt)
		corner(prompt, 10)
		stroke(prompt)
		pad(prompt, 11, 14)
		text(prompt, suggestion, 13)
		hover(prompt, theme.surfaceAlpha, 0.05)
		connect(prompt.Activated, function()
			self.draft = suggestion
			self:Send()
		end)
	end
end

function UI:RenderChat()
	local chat = self.currentChat
	local feed = scroller(self.content, { Name = "Feed", Size = UDim2.new(1, 0, 1, -74) })
	self.feed = feed
	pad(feed, 10, 18, 18, 14)
	list(feed, 22)
	self.slots = {}

	if #chat.messages == 0 then
		self:RenderEmptyChat(feed)
	end
	for index, message in ipairs(chat.messages) do
		local slot = box(feed, nil, { Name = "Message" })
		self.slots[message] = slot
		if message.role == "user" then
			self:RenderUserMessage(slot, message)
		else
			self:RenderAssistantMessage(slot, message)
		end
		if index == chat.compactedUpTo then
			local card = glass(feed, { Name = "Summary", BackgroundTransparency = theme.surfaceAlpha + 0.2 }, 10)
			list(card, 0)
			local isOpen = self.open[chat] or false
			self:Disclosure(card, "compact", ("%d earlier messages are sent to the AI as a summary"):format(chat.compactedCount or index), isOpen, function()
				self.open[chat] = not isOpen
				self:RenderContent()
			end)
			if isOpen then
				local body = box(card)
				pad(body, 0, 14, 12, 33)
				text(body, chat.summary, 12, { TextColor3 = theme.muted })
			end
		end
	end

	-- Follow new content unless the user has scrolled up.
	local function atBottom()
		return feed.CanvasPosition.Y >= feed.AbsoluteCanvasSize.Y - feed.AbsoluteSize.Y - 48
	end
	local function follow()
		if self.stick then
			feed.CanvasPosition = Vector2.new(0, math.max(0, feed.AbsoluteCanvasSize.Y - feed.AbsoluteSize.Y))
		end
	end
	self.stick = true
	connect(feed:GetPropertyChangedSignal("CanvasPosition"), function()
		self.stick = atBottom()
	end)
	connect(feed:GetPropertyChangedSignal("AbsoluteCanvasSize"), follow)
	connect(feed:GetPropertyChangedSignal("AbsoluteSize"), follow)
	task.defer(follow)

	self:RenderComposer()
end

function UI:RenderComposer()
	local composer = glass(self.content, {
		Name = "Composer",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -14),
		Size = UDim2.new(1, -32, 0, 0),
	}, 14)
	sheen(composer)
	local body = box(composer)
	pad(body, 8)
	list(body, 8)
	self.composer = composer
	self.chips = box(body, nil, { Name = "Chips" })
	list(self.chips, 6, true, { Wraps = true })

	local bar = box(body)
	iconButton(bar, "paperclip", function()
		self:OpenFilePicker()
	end, { size = 34, iconSize = 18, properties = { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1) } })

	local field = new("TextBox", {
		Name = "Message",
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		ClipsDescendants = true,
		MultiLine = true,
		TextWrapped = true,
		Font = Enum.Font.Gotham,
		TextSize = fontSize(14),
		TextColor3 = theme.text,
		PlaceholderText = "Message MK-Agent",
		PlaceholderColor3 = theme.muted,
		Text = self.draft,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Position = UDim2.fromOffset(42, 0),
		Size = UDim2.new(1, -84, 0, 34),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, bar)
	new("UISizeConstraint", { MaxSize = Vector2.new(math.huge, 150) }, field)
	self.field = field
	connect(field:GetPropertyChangedSignal("Text"), function()
		self.draft = field.Text
	end)

	self.sendSlot = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(34, 34),
	}, bar)
	self:UpdateComposer()

	local function resize()
		self.feed.Size = UDim2.new(1, 0, 1, -(composer.AbsoluteSize.Y + 20))
	end
	connect(composer:GetPropertyChangedSignal("AbsoluteSize"), resize)
	resize()
end

function UI:UpdateComposer()
	if self.view ~= "chat" or not self.sendSlot or not self.sendSlot.Parent then
		return
	end
	clear(self.sendSlot)
	local run = self.runs[self.currentChat.id]
	if run then
		iconButton(self.sendSlot, "stop", function()
			self:StopRun(run)
		end, { size = 34, iconSize = 15, fill = theme.danger, color = theme.bg })
	else
		iconButton(self.sendSlot, "send", function()
			self:Send()
		end, { size = 34, iconSize = 18, fill = theme.accent, color = theme.onAccent })
	end

	clear(self.chips)
	self.chips.Visible = #self.attachments > 0
	for index, file in ipairs(self.attachments) do
		self:Chip(self.chips, file, function()
			table.remove(self.attachments, index)
			self:UpdateComposer()
		end)
	end
end

--------------------------------------------------------------------------------
-- File picker
--------------------------------------------------------------------------------

function UI:AttachFile(path)
	local clean, failure = ctx.Tools:CleanPath(path)
	if not clean then
		ctx.Notifications:Notify("warning", "File not attached", failure)
		return false
	end
	for _, file in ipairs(self.attachments) do
		if file.path == clean then
			return true
		end
	end
	if not ctx.FS.available or not ctx.FS.isFile(clean) then
		ctx.Notifications:Notify("warning", "File not found", clean .. " is not in the workspace folder.")
		return false
	end
	local ok, content = pcall(ctx.FS.read, clean)
	if not ok then
		ctx.Notifications:Notify("error", "File could not be read", tostring(content))
		return false
	end
	if not utf8.len(content) then
		ctx.Notifications:Notify("warning", "File not attached", "Only text files can be attached.")
		return false
	end
	if #content > MAX_ATTACHMENT then
		ctx.Notifications:Notify("warning", "Large file shortened", ("Only the first %d characters of %s are sent."):format(MAX_ATTACHMENT, clean))
	end
	table.insert(self.attachments, {
		name = clean:match("([^/]+)$"), path = clean, content = ctx.Tools.Truncate(content, MAX_ATTACHMENT),
	})
	self:UpdateComposer()
	return true
end

function UI:OpenFilePicker()
	self:Modal(480, function(body)
		local current = ""
		text(body, "Attach a file", 17, { Font = Enum.Font.GothamBold })
		text(body, "Roblox executors only allow access to their own workspace folder. Copy a file there to attach it.", 12, { TextColor3 = theme.muted })

		local bar = box(body, 34)
		local open
		iconButton(bar, "back", function()
			open(current:match("^(.*)/[^/]+$") or "")
		end, { size = 34 })
		local field, holder = input(bar, {
			placeholder = "Type a folder or file path",
			size = UDim2.new(1, -42, 0, 34),
			onCommit = function(value, _, enterPressed)
				if not enterPressed then
					return
				end
				local clean = ctx.Tools:CleanPath(value)
				if clean and clean ~= "" and ctx.FS.available and ctx.FS.isFile(clean) then
					if self:AttachFile(clean) then
						self:CloseModal()
					end
				else
					open(value)
				end
			end,
		})
		holder.Position = UDim2.fromOffset(42, 0)

		local frame = scroller(body, { Size = UDim2.new(1, 0, 0, 236) })
		list(frame, 2)

		function open(path)
			local clean, failure = ctx.Tools:CleanPath(path)
			if clean and clean ~= "" and not (ctx.FS.available and ctx.FS.isFolder(clean)) then
				clean, failure = nil, "There is no file or folder at that path."
			end
			if not clean then
				ctx.Notifications:Notify("warning", "Cannot open this path", failure)
				return
			end
			current = clean
			field.Text = clean
			clear(frame)
			local folders, files = ctx.Tools:ListFolder(clean)
			if not folders then
				text(frame, files, 13, { TextColor3 = theme.muted })
				return
			end
			for _, group in ipairs({ folders, files }) do
				for _, entry in ipairs(group) do
					if entry.path ~= ctx.Root then
						local item = new("TextButton", {
							AutoButtonColor = false, Text = "", BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = 1,
							Size = UDim2.new(1, -6, 0, 34),
						}, frame)
						corner(item, 8)
						hover(item, 1, 0.5)
						local icon = ctx.Icons:Create(entry.folder and "folder" or "file", 16, entry.folder and theme.accent or theme.muted, item)
						icon.Position = UDim2.fromOffset(9, 9)
						line(item, entry.name, 13, { Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -44, 1, 0) })
						connect(item.Activated, function()
							if entry.folder then
								open(entry.path)
							elseif self:AttachFile(entry.path) then
								self:CloseModal()
							end
						end)
					end
				end
			end
			if #folders + #files == 0 then
				text(frame, "This folder is empty.", 13, { TextColor3 = theme.muted })
			end
		end
		open("")

		local actions = box(body, 34)
		list(actions, 8, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
		button(actions, "Close", { onClick = function()
			self:CloseModal()
		end })
	end)
end

--------------------------------------------------------------------------------
-- Settings: Providers
--------------------------------------------------------------------------------

function UI:LoadModels(provider)
	ctx.Cleanup:Spawn(function()
		local called, models, failure = pcall(ctx.Providers.FetchModels, ctx.Providers, ctx.Http, provider)
		if not called or not models then
			ctx.Notifications:Notify("error", "Models did not load", tostring(called and failure or models))
			return
		end
		ctx.Notifications:Notify("success", provider.name, #models .. " models loaded.")
		if self.view == "providers" then
			self:RenderContent()
		end
	end)
end

local function caption(parent, label)
	return line(parent, label, 11, { TextColor3 = theme.muted, Font = Enum.Font.GothamMedium })
end

function UI:RenderProviderCard(grid, provider)
	local accent = hexColor(provider.accentHex)
	local isActive = ctx.Config.activeProvider == provider.id
	local isEditing = not provider.locked and self.editing[provider.id] or false
	local function save()
		ctx.SaveConfig()
	end
	local function refresh()
		save()
		self:RenderContent()
	end

	local card = new("Frame", {
		Name = provider.name,
		BackgroundColor3 = theme.surface,
		BackgroundTransparency = theme.surfaceAlpha - 0.08,
	}, grid)
	corner(card, 16)
	stroke(card, isActive and accent or theme.border, isActive and 0.25 or theme.borderAlpha)

	-- Foil header
	local foil = new("Frame", {
		Name = "Foil", BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -16, 0, 84),
	}, card)
	corner(foil, 11)
	local white = Color3.new(1, 1, 1)
	new("UIGradient", {
		Rotation = 24,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, accent:Lerp(Color3.new(0, 0, 0), 0.5)),
			ColorSequenceKeypoint.new(0.42, accent:Lerp(Color3.new(0, 0, 0), 0.28)),
			ColorSequenceKeypoint.new(0.52, accent:Lerp(white, 0.12)),
			ColorSequenceKeypoint.new(0.62, accent:Lerp(Color3.new(0, 0, 0), 0.28)),
			ColorSequenceKeypoint.new(1, accent:Lerp(Color3.new(0, 0, 0), 0.55)),
		}),
	}, foil)
	local badge = isEditing and "EDITING" or provider.locked and "DEFAULT" or "CUSTOM"
	local badgeLabel = new("TextLabel", {
		Name = "Rarity", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, TextColor3 = white,
		Font = Enum.Font.GothamBold, TextSize = fontSize(10), Text = badge,
		Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(textWidth(badge, 10, Enum.Font.GothamBold) + 16, 20),
	}, foil)
	corner(badgeLabel, 6)
	line(foil, provider.name, 17, {
		Font = Enum.Font.GothamBold, TextColor3 = white, Position = UDim2.fromOffset(12, 52), Size = UDim2.new(1, -24, 0, 24),
	})
	if not provider.locked then
		iconButton(foil, isEditing and "x" or "pencil", function()
			self.editing[provider.id] = not isEditing or nil
			self:RenderContent()
		end, {
			size = 28, iconSize = 14, color = white, fill = isEditing and Color3.fromRGB(185, 28, 28) or Color3.fromRGB(24, 24, 28),
			properties = { Name = "EditToggle", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8) },
		})
	end

	local body = scroller(card, { Position = UDim2.fromOffset(0, 98), Size = UDim2.new(1, 0, 1, -150), ScrollBarThickness = 3 })
	pad(body, 2, 14, 8, 14)
	list(body, 6)

	if isEditing then
		caption(body, "Name")
		input(body, { text = provider.name, onCommit = function(value)
			provider.name = value:match("%S") and value or provider.name
			save()
		end })
		caption(body, "Base URL")
		input(body, { text = provider.baseUrl, placeholder = "https://host/v1", onCommit = function(value)
			provider.baseUrl = value:match("^%s*(.-)%s*$")
			provider.models = {}
			save()
		end })
		caption(body, "API format")
		dropdown(body, ctx.Providers.Formats, provider.apiFormat, function(value)
			provider.apiFormat = value
			provider.models = {}
			save()
		end)
		caption(body, "Accent hex")
		input(body, { text = provider.accentHex, onCommit = function(value, field)
			if pcall(Color3.fromHex, value) then
				provider.accentHex = value
				refresh()
			else
				field.Text = provider.accentHex
			end
		end })
	end

	-- API key: hidden as asterisks until the eye button is pressed.
	caption(body, "API key")
	local shown = self.revealed[provider.id]
	local mask = provider.apiKey ~= "" and ("*"):rep(math.min(24, #provider.apiKey)) or ""
	local keyRow = box(body, 34)
	local keyField = input(keyRow, {
		text = shown and provider.apiKey or mask,
		placeholder = provider.locked and "Paste your API key" or "Optional for local servers",
		rightInset = 38,
		onCommit = function(value, field)
			value = value:match("^%s*(.-)%s*$")
			if not shown and (value == "" or value == mask) then
				field.Text = mask
				return
			end
			local changed = value ~= provider.apiKey
			provider.apiKey = value
			refresh()
			if changed and value ~= "" and provider.autoFetch then
				self:LoadModels(provider)
			end
		end,
	})
	connect(keyField.Focused, function()
		if not shown then
			keyField.Text = ""
		end
	end)
	iconButton(keyRow, shown and "eye-off" or "eye", function()
		self.revealed[provider.id] = not shown or nil
		self:RenderContent()
	end, { size = 28, iconSize = 15, properties = { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0) } })

	caption(body, "Model")
	local modelRow = box(body, 34)
	dropdown(modelRow, provider.models, provider.model, function(value)
		provider.model = value
		save()
		self:UpdateTopbar()
	end, {
		size = UDim2.new(1, -40, 0, 34),
		placeholder = "Choose a model",
		emptyTitle = "No models loaded",
		emptyText = "Add an API key, then press the refresh button.",
	})
	iconButton(modelRow, "refresh", function()
		self:LoadModels(provider)
	end, { size = 34, iconSize = 15, properties = { Name = "FetchModels", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0) } })

	-- Typing a name covers servers that do not list their models.
	if not provider.locked then
		input(body, { text = provider.model, placeholder = "Or type a model name", onCommit = function(value)
			value = value:match("^%s*(.-)%s*$")
			if value ~= provider.model then
				provider.model = value
				refresh()
			end
		end })
	end

	local autoRow = box(body, 26)
	line(autoRow, "Auto-fetch models", 12, { Size = UDim2.new(1, -50, 1, 0) })
	local autoToggle = toggle(autoRow, provider.autoFetch, function(value)
		provider.autoFetch = value
		save()
	end)
	autoToggle.AnchorPoint = Vector2.new(1, 0.5)
	autoToggle.Position = UDim2.fromScale(1, 0.5)

	caption(body, "Thinking")
	dropdown(body, ctx.Providers.ThinkingTypes, provider.thinking, function(value)
		provider.thinking = value
		refresh()
	end)

	caption(body, "Request limits")
	local usage = ctx.Providers:Usage(provider)
	local limits = box(body)
	list(limits, 6, true)
	for _, limit in ipairs({ { "rpm", "RPM" }, { "rpd", "RPD" }, { "rpmonth", "RPMonth" } }) do
		local key, label = limit[1], limit[2]
		local column = box(limits, nil, { Size = UDim2.new(1 / 3, -4, 0, 0) })
		list(column, 3)
		line(column, label, 10, { TextColor3 = theme.muted })
		local value = provider.limits[key]
		local function show(number)
			return number > 0 and tostring(number) or ""
		end
		local field = numberInput(column, value, 0, 100000000, function(number)
			provider.limits[key] = number
			refresh()
		end, { size = UDim2.new(1, 0, 0, 32), emptyValue = 0, format = show, placeholder = "None" })
		field.Text = show(value)
		local isFull = value > 0 and usage[key] >= value
		line(column, value > 0 and ("%d of %s"):format(usage[key], compactNumber(value)) or ("%d used"):format(usage[key]), 10, {
			TextColor3 = isFull and theme.danger or theme.muted,
		})
	end

	if isEditing then
		button(body, "Delete provider", { kind = "danger", icon = "trash", size = UDim2.new(1, 0, 0, 34), onClick = function()
			self:Confirm("Delete " .. provider.name .. "?", "Its API key, model list and usage counters are removed from this device.", "Delete provider", function()
				ctx.Providers:Remove(provider.id)
				self:Render()
			end, "danger")
		end })
	end

	-- Footer
	local footer = new("Frame", {
		Name = "Footer", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -10), Size = UDim2.new(1, -28, 0, 34),
	}, card)
	line(footer, provider.apiFormat, 11, { Font = Enum.Font.GothamMedium, Size = UDim2.new(1, -106, 0, 17) })
	line(footer, provider.thinking == "None" and "Thinking off" or provider.thinking .. " thinking", 10, {
		TextColor3 = theme.muted, Position = UDim2.fromOffset(0, 17), Size = UDim2.new(1, -106, 0, 16),
	})
	local active = button(footer, isActive and "ACTIVE" or "SET ACTIVE", {
		kind = isActive and "primary" or "secondary",
		size = UDim2.fromOffset(100, 32),
		onClick = function()
			ctx.Config.activeProvider = provider.id
			refresh()
			self:UpdateTopbar()
		end,
	})
	active.AnchorPoint = Vector2.new(1, 0.5)
	active.Position = UDim2.fromScale(1, 0.5)
end

function UI:RenderProviders(page)
	local grid = box(page)
	-- Fill the row with as many cards as fit, without letting a single card get too wide.
	local gap, available = 14, self.content.AbsoluteSize.X - 34
	local columns = math.max(1, math.floor((available + gap) / (226 + gap)))
	local width = math.floor((available - gap * (columns - 1)) / columns)
	width = columns > 1 and math.min(300, width) or width
	new("UIGridLayout", {
		CellSize = UDim2.fromOffset(width, 476),
		CellPadding = UDim2.fromOffset(gap, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	for _, provider in ipairs(ctx.Config.providers) do
		self:RenderProviderCard(grid, provider)
	end

	local add = new("TextButton", {
		Name = "AddCustomProvider", AutoButtonColor = false, Text = "",
		BackgroundColor3 = theme.surface, BackgroundTransparency = 0.6,
	}, grid)
	corner(add, 16)
	stroke(add)
	hover(add, 0.6, 0.3)
	list(add, 14, false, { HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center })
	ctx.Icons:Create("plus", 54, theme.accent, add)
	line(add, "Add Custom Provider", 14, { Font = Enum.Font.GothamMedium, TextXAlignment = Enum.TextXAlignment.Center })
	connect(add.Activated, function()
		local provider = ctx.Providers:AddCustom()
		self.editing[provider.id] = true
		self:RenderContent()
		-- The new card is last in the grid, so bring it into view once the layout is known.
		local current = self.pageFrame
		task.delay(0.05, function()
			if current.Parent then
				current.CanvasPosition = Vector2.new(0, math.max(0, current.AbsoluteCanvasSize.Y - current.AbsoluteSize.Y))
			end
		end)
	end)
end

function UI:Confirm(title, message, action, onConfirm, kind, onCancel)
	self:Modal(440, function(body)
		text(body, title, 17, { Font = Enum.Font.GothamBold })
		text(body, message, 13, { TextColor3 = theme.muted, LineHeight = 1.2 })
		local actions = box(body, 34)
		list(actions, 8, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
		button(actions, "Cancel", { onClick = function()
			self:CloseModal()
			if onCancel then
				onCancel()
			end
		end })
		button(actions, action, { kind = kind or "primary", onClick = function()
			self:CloseModal()
			onConfirm()
		end })
	end)
end

--------------------------------------------------------------------------------
-- Settings: Multi-Agent
--------------------------------------------------------------------------------

function UI:RenderMultiAgent(page)
	local setup = ctx.Config.multiAgent
	while #setup.agents < 2 do
		local provider = ctx.Providers:Active()
		table.insert(setup.agents, { provider = provider.id, model = provider.model })
	end

	local card = section(page, "Multi-Agent Orchestration", "Two or more agents work on each request and can message each other directly.")
	local control = row(card, "Use multiple agents", "The first agent drafts, the last one reviews and writes the final answer.", 60)
	local set
	_, set = toggle(control, setup.enabled, function(value)
		if not value then
			setup.enabled = false
			ctx.SaveConfig()
			self:UpdateTopbar()
			return true
		end
		self:Confirm("Enable Multi-Agent Orchestration?",
			"This mode allows two or more AI models\u{2014}either from the same provider or across different providers\u{2014}to collaborate sequentially on each request (e.g., Draft & Refine). It may increase response latency and API token usage.",
			"Enable Multi-Agent", function()
				setup.enabled = true
				ctx.SaveConfig()
				set(true)
				self:UpdateTopbar()
			end)
		return false
	end)
	local rounds = row(card, "Maximum rounds", "How often the final agent may send the draft back, from 1 to 5.", 86)
	numberInput(rounds, setup.rounds, 1, 5, function(value)
		setup.rounds = value
		ctx.SaveConfig()
	end)

	local providers = {}
	for _, provider in ipairs(ctx.Config.providers) do
		table.insert(providers, { value = provider.id, label = provider.name })
	end
	for index, agent in ipairs(setup.agents) do
		local isLast = index == #setup.agents
		local role = index == 1 and "Primary / Draft" or isLast and "Reviewer / Final" or "Reviewer"
		local agentCard = section(page, ("Agent %s (%s)"):format(string.char(64 + index), role))
		dropdown(row(agentCard, "Provider", nil, 220), providers, agent.provider, function(value)
			agent.provider = value
			agent.model = ctx.Providers:Get(value).model
			ctx.SaveConfig()
			self:RenderContent()
		end, { placeholder = "Choose a provider" })
		dropdown(row(agentCard, "Model", "Load the list in Providers first.", 220), {}, agent.model, function(value)
			agent.model = value
			ctx.SaveConfig()
		end, {
			placeholder = "Provider default",
			getItems = function()
				local provider = ctx.Providers:Get(agent.provider)
				return provider and provider.models or {}
			end,
			emptyTitle = "No models loaded",
			emptyText = "Open Providers and fetch the models for this provider.",
		})
		if index > 2 then
			button(agentCard, "Remove agent", { kind = "danger", icon = "trash", onClick = function()
				table.remove(setup.agents, index)
				ctx.SaveConfig()
				self:RenderContent()
			end })
		end
	end
	if #setup.agents < 5 then
		button(page, "Add another agent", { icon = "plus", onClick = function()
			local provider = ctx.Providers:Active()
			table.insert(setup.agents, { provider = provider.id, model = provider.model })
			ctx.SaveConfig()
			self:RenderContent()
		end })
	end
end

--------------------------------------------------------------------------------
-- Settings: Presets, Configuration, Themes, Tools
--------------------------------------------------------------------------------

function UI:RenderPresets(page)
	for _, preset in ipairs(ctx.Providers.Presets) do
		local isActive = ctx.Config.preset == preset.id
		local card = glass(page, { Name = preset.name })
		pad(card, 16)
		local icon = ctx.Icons:Create(preset.icon, 22, theme.accent, card)
		icon.Position = UDim2.fromOffset(0, 2)
		local body = box(card, nil, { Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -138, 0, 0) })
		list(body, 4)
		text(body, preset.name, 14, { Font = Enum.Font.GothamBold })
		text(body, preset.description, 13, { TextColor3 = theme.muted })
		text(body, ("Temperature %s, %d tokens, %s thinking"):format(preset.temperature, preset.maxTokens, preset.thinking:lower()), 12, { TextColor3 = theme.muted })
		local apply = button(card, isActive and "In use" or "Apply", {
			kind = isActive and "primary" or "secondary", size = UDim2.fromOffset(84, 34),
			onClick = function()
				local config = ctx.Config
				config.preset = preset.id
				config.systemPrompt = preset.systemPrompt
				config.temperature = preset.temperature
				config.maxTokens = preset.maxTokens
				config.toolsEnabled = preset.tools
				ctx.Providers:Active().thinking = preset.thinking
				ctx.SaveConfig()
				self:RenderContent()
				ctx.Notifications:Notify("success", preset.name .. " applied")
			end,
		})
		apply.AnchorPoint = Vector2.new(1, 0)
		apply.Position = UDim2.fromScale(1, 0)
	end
end

function UI:RenderConfiguration(page)
	local config = ctx.Config
	local save = ctx.SaveConfig

	local model = section(page, "Model behavior")
	text(model, "System prompt", 13, { Font = Enum.Font.GothamMedium })
	input(model, { text = config.systemPrompt, multiline = true, minHeight = 90, onCommit = function(value)
		config.systemPrompt = value
		save()
	end })
	local function temperatureText(value)
		return ("%.2g"):format(value)
	end
	local temperatureField
	local temperatureRow = row(model, "Temperature", "Lower is steadier, higher is more varied. Some reasoning models ignore it.", 230)
	local sliderHolder = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(154, 28) }, temperatureRow)
	local _, setTemperature = slider(sliderHolder, config.temperature, 0, 2, 0.05, function(value)
		config.temperature = math.round(value * 100) / 100
		temperatureField.Text = temperatureText(config.temperature)
		save()
	end)
	temperatureField = numberInput(temperatureRow, config.temperature, 0, 2, function(value)
		config.temperature = value
		setTemperature(value)
		save()
	end, { size = UDim2.fromOffset(64, 34), decimals = true, format = temperatureText })
	numberInput(row(model, "Max tokens", "Length of each reply. Thinking gets extra room on top.", 100), config.maxTokens, 256, 128000, function(value)
		config.maxTokens = value
		save()
	end, { size = UDim2.fromOffset(100, 34) })

	local agent = section(page, "Agent loop")
	numberInput(row(agent, "Max loop steps", "Tool rounds allowed per request.", 86), config.maxToolSteps, 1, 1000, function(value)
		config.maxToolSteps = value
		save()
	end)
	toggle(row(agent, "Unlimited steps (inf)", "The agent keeps going until it is done or you press Stop.", 60), config.unlimitedSteps, function(value)
		config.unlimitedSteps = value
		save()
	end)
	toggle(row(agent, "Compact long chats automatically", "Summarizes older messages near the threshold below.", 60), config.autoCompact, function(value)
		config.autoCompact = value
		save()
	end)
	numberInput(row(agent, "Compaction threshold", "Estimated tokens.", 100), config.compactThreshold, 2000, 1000000, function(value)
		config.compactThreshold = value
		save()
	end, { size = UDim2.fromOffset(100, 34) })
	button(agent, "Compact this chat now", { icon = "compact", onClick = function()
		self:CompactCurrent()
	end })

	local display = section(page, "Display")
	dropdown(row(display, "Thinking display", "How live thinking is shown.", 220), {
		{ value = "scroll", label = "Auto-Scroll Fixed Frame" },
		{ value = "auto", label = "Auto-Sizing Text Frame" },
	}, config.thinkingDisplay, function(value)
		config.thinkingDisplay = value
		save()
	end)

	local setters, fields = {}, {}
	local function resize(width, height, final)
		config.windowWidth, config.windowHeight = width, height
		setters.width(width)
		setters.height(height)
		fields.width.Text, fields.height.Text = tostring(width), tostring(height)
		self:ApplySize(final)
		save()
	end
	local sizes = {
		{ key = "width", title = "Window width", minimum = MIN_WIDTH, maximum = MAX_WIDTH, config = "windowWidth" },
		{ key = "height", title = "Window height", minimum = MIN_HEIGHT, maximum = MAX_HEIGHT, config = "windowHeight" },
	}
	for _, size in ipairs(sizes) do
		local control = row(display, size.title, nil, 230)
		local holder = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(146, 28) }, control)
		local function apply(value, final)
			if size.key == "width" then
				resize(value, config.windowHeight, final)
			else
				resize(config.windowWidth, value, final)
			end
		end
		local _, set = slider(holder, config[size.config], size.minimum, size.maximum, 10, function(value)
			apply(value, false)
		end, function(value)
			apply(value, true)
		end)
		setters[size.key] = set
		fields[size.key] = numberInput(control, config[size.config], size.minimum, size.maximum, function(value)
			apply(value, true)
		end, { size = UDim2.fromOffset(72, 34) })
	end
	local presets = box(display, nil)
	list(presets, 8, true, { Wraps = true })
	for _, preset in ipairs({ { "Compact", 640, 440 }, { "Default", 980, 600 }, { "Wide", 1200, 700 } }) do
		button(presets, preset[1], { onClick = function()
			resize(preset[2], preset[3], true)
		end })
	end

	local bindRow = row(display, "Show or hide key", "Press the button, then the new key.", 150)
	local setBind
	_, setBind = button(bindRow, config.toggleKey, { size = UDim2.fromOffset(150, 34), onClick = function()
		setBind("Press a key")
		self.captureKey = function(key)
			config.toggleKey = key.Name
			setBind(key.Name)
			save()
		end
	end })

	local upkeep = section(page, "Help and maintenance")
	local actions = box(upkeep, nil)
	list(actions, 8, true, { Wraps = true })
	button(actions, "Replay Onboarding Guide", { icon = "book", onClick = function()
		self:ShowOnboarding()
	end })
	button(actions, "Clean Up & Optimize Memory (Remove Unused Refs)", { icon = "refresh", onClick = function()
		local report = ctx.Cleanup:Optimize(ctx.Icons, self.chats, config.maxMessagesPerChat)
		self:PruneState()
		self:SaveChats()
		ctx.Notifications:Notify("success", "Memory optimized", ("Cleared %d connections, %d tweens, %d icon and instance refs, %d cache entries and %d old messages. Freed about %d KB."):format(
			report.connections, report.tweens, report.icons + report.instances, report.caches, report.messages, report.freedKB), 7)
	end })
	text(upkeep, ("Optimizing also keeps only the newest %d messages in each chat."):format(config.maxMessagesPerChat), 12, { TextColor3 = theme.muted })
end

-- Drops UI state that belongs to deleted messages.
function UI:PruneState()
	local alive = {}
	for _, chat in ipairs(self.chats) do
		alive[chat] = true
		for _, message in ipairs(chat.messages) do
			alive[message] = true
			for _, segment in ipairs(message.segments or {}) do
				alive[segment] = true
				for _, entry in ipairs(segment.tools or {}) do
					alive[entry] = true
				end
				if segment.tools then
					alive[segment.tools] = true
				end
			end
		end
	end
	for _, store in ipairs({ self.views, self.asks, self.open }) do
		for key in pairs(store) do
			if not alive[key] then
				store[key] = nil
			end
		end
	end
end

function UI:RenderThemes(page)
	local card = section(page, "Glass theme")
	local grid = box(card)
	new("UIGridLayout", {
		CellSize = UDim2.fromOffset(148, 92), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	for _, name in ipairs(ctx.Themes.Order) do
		local sample = ctx.Themes.Get(name)
		local isActive = ctx.Config.theme == name
		local tile = new("TextButton", {
			Name = name, AutoButtonColor = false, Text = "", BackgroundColor3 = sample.bg, BackgroundTransparency = 0.04,
		}, grid)
		corner(tile, 12)
		stroke(tile, isActive and theme.accent or theme.border, isActive and 0 or theme.borderAlpha)
		local bubble = new("Frame", {
			BackgroundColor3 = sample.accent, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12), Size = UDim2.fromOffset(52, 13),
		}, tile)
		corner(bubble, 6)
		for index, width in ipairs({ 84, 60 }) do
			local bar = new("Frame", {
				BackgroundColor3 = sample.surfaceAlt, Position = UDim2.fromOffset(12, 20 + index * 13), Size = UDim2.fromOffset(width, 7),
			}, tile)
			corner(bar, 3)
		end
		line(tile, name, 12, {
			Font = Enum.Font.GothamMedium, TextColor3 = sample.text, Position = UDim2.new(0, 12, 1, -27), Size = UDim2.new(1, -20, 0, 18),
		})
		connect(tile.Activated, function()
			ctx.Config.theme = name
			ctx.Theme = sample
			ctx.SaveConfig()
			self:Build()
		end)
	end

	local packs = section(page, "Icon pack", "Icons come from the WindUI icon repository. A pack that lacks an icon uses the lucide drawing.")
	local packGrid = box(packs)
	new("UIGridLayout", {
		CellSize = UDim2.fromOffset(148, 72), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder,
	}, packGrid)
	for _, pack in ipairs(ctx.Icons.Packs) do
		local isActive = ctx.Config.iconPack == pack
		local tile = new("TextButton", {
			Name = pack, AutoButtonColor = false, Text = "", BackgroundColor3 = theme.surfaceAlt, BackgroundTransparency = theme.surfaceAltAlpha + 0.2,
		}, packGrid)
		corner(tile, 12)
		stroke(tile, isActive and theme.accent or theme.border, isActive and 0 or theme.borderAlpha)
		-- Preview icons are drawn once from the pack they advertise, whichever pack is active.
		local current = ctx.Icons.Pack
		ctx.Icons.Pack = pack
		for index, icon in ipairs({ "settings", "search", "folder" }) do
			local sprite = ctx.Icons:Resolve(icon)
			if sprite then
				new("ImageLabel", {
					BackgroundTransparency = 1, Image = sprite.image, ImageColor3 = theme.text,
					ImageRectSize = sprite.data.ImageRectSize or Vector2.new(0, 0),
					ImageRectOffset = sprite.data.ImageRectPosition or Vector2.new(0, 0),
					Position = UDim2.fromOffset(12 + (index - 1) * 28, 12), Size = UDim2.fromOffset(18, 18),
				}, tile)
			end
		end
		ctx.Icons.Pack = current
		line(tile, pack, 12, {
			Font = Enum.Font.GothamMedium, Position = UDim2.new(0, 12, 1, -28), Size = UDim2.new(1, -20, 0, 18),
		})
		connect(tile.Activated, function()
			ctx.Config.iconPack = pack
			ctx.SaveConfig()
			ctx.Icons:SetPack(pack)
			self:RenderContent()
		end)
	end
end

function UI:RenderTools_Page(page)
	local config = ctx.Config
	local general = section(page, "Tools", ("%d tools are loaded from %s/tools. Add your own .json files there."):format(#ctx.Tools.List, ctx.Root))
	toggle(row(general, "Tools: ON/OFF", "Turns every tool on or off.", 60), config.toolsEnabled, function(value)
		config.toolsEnabled = value
		ctx.SaveConfig()
	end)
	toggle(row(general, "Ask before risky tools", "Running code, changing or deleting files, and mouse or keyboard input wait for your approval.", 60), config.approveRiskyTools, function(value)
		config.approveRiskyTools = value
		ctx.SaveConfig()
	end)
	button(general, "Reload .json tools", { icon = "refresh", onClick = function()
		local report = ctx.Tools:Reload()
		self:RenderContent()
		if #report.errors > 0 then
			ctx.Notifications:Notify("error", "Some tool files were skipped", table.concat(report.errors, "\n"):sub(1, 400))
		else
			ctx.Notifications:Notify("success", "Tools reloaded", ("%d tools, %d custom."):format(report.total, report.custom))
		end
	end })

	for _, category in ipairs(ctx.Tools.Categories) do
		local members = {}
		for _, definition in ipairs(ctx.Tools.List) do
			if definition.category == category.id then
				table.insert(members, definition)
			end
		end
		if #members > 0 then
			local card = section(page, category.name)
			for _, definition in ipairs(members) do
				local control = row(card, definition.name, definition.description, 60)
				toggle(control, ctx.Tools:IsEnabled(definition.name), function(value)
					ctx.Tools:SetEnabled(definition.name, value)
				end)
			end
		end
	end
end

local PAGES = {
	providers = UI.RenderProviders,
	multiagent = UI.RenderMultiAgent,
	presets = UI.RenderPresets,
	configuration = UI.RenderConfiguration,
	themes = UI.RenderThemes,
	tools = UI.RenderTools_Page,
}

function UI:OpenSettings(tab)
	self.view = tab or "providers"
	self.sidebarOpen = false
	self:Render()
end

--------------------------------------------------------------------------------
-- Onboarding
--------------------------------------------------------------------------------

local GUIDE = {
	{ icon = "brand", title = "Welcome to MK-Agent", points = {
		{ "keyboard", "Press %KEY% to show or hide the window. You can change the key in Configuration." },
		{ "message", "The floating button shows a blue count for new replies, a red dot for errors and an amber dot while something is waiting." },
		{ "sliders", "Drag the top bar to move the window. Set its width and height in Configuration." },
	} },
	{ icon = "key", title = "Providers and API keys", points = {
		{ "key", "Each provider is a card. Paste an API key, fetch the models, choose one and press SET ACTIVE." },
		{ "pencil", "OpenAI, Google DeepMind and Anthropic are locked. Use the + card for any other service, and the pencil to edit it." },
		{ "gauge", "Set limits per minute, day and month. MK-Agent counts requests and stops before it goes over." },
	} },
	{ icon = "palette", title = "Themes and icons", points = {
		{ "palette", "Choose from 12 glass themes. The change applies right away." },
		{ "layers", "Switch between six WindUI icon packs: lucide, gravity, geist, solar, craft and sfsymbols." },
	} },
	{ icon = "message", title = "Chat and thinking", points = {
		{ "brain", "Thinking can stay in a fixed frame that scrolls by itself, or grow with the text." },
		{ "paperclip", "The paperclip attaches text files from your executor's workspace folder." },
		{ "stop", "The send button turns into Stop while the agent works." },
	} },
	{ icon = "tools", title = "Tools", points = {
		{ "code", "Tools are .json files. Models can call them natively or with inline <TOOL_USE> blocks, several at once." },
		{ "help", "ask-user lets the agent ask you a question. chat-compaction shortens long chats." },
		{ "globe", "The agent can search DuckDuckGo and the Roblox docs." },
		{ "mouse", "Computer-use moves a visible AI cursor. Risky tools ask for your approval first." },
	} },
	{ icon = "users", title = "Multi-agent mode", points = {
		{ "users", "One agent drafts and another reviews. They can question each other directly." },
		{ "layers", "Use one provider for all agents, or mix several." },
		{ "warning", "It is slower and uses more tokens, so you confirm a warning before it turns on." },
	} },
	{ icon = "refresh", title = "Cleanup and optimization", points = {
		{ "refresh", "One button in Configuration removes unused connections, tweens and icon references." },
		{ "x", "Closing the window removes everything MK-Agent created. Run the loader again to reopen it." },
		{ "book", "You can replay this guide from Configuration at any time." },
	} },
}

function UI:FinishOnboarding()
	ctx.Config.hasCompletedOnboarding = true
	ctx.SaveConfig()
	self:CloseModal()
end

function UI:ShowOnboarding(step)
	step = step or 1
	local page = GUIDE[step]
	self:Modal(500, function(body)
		local head = box(body, 30)
		ctx.Icons:Create(page.icon, 24, theme.accent, head).Position = UDim2.fromOffset(0, 3)
		line(head, page.title, 18, { Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -90, 1, 0) })
		line(head, step .. " of " .. #GUIDE, 12, {
			TextColor3 = theme.muted, TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 54, 1, 0),
		})
		local track = new("Frame", { BackgroundColor3 = theme.surfaceAlt, Size = UDim2.new(1, 0, 0, 3) }, body)
		corner(track, 2)
		local fill = new("Frame", { BackgroundColor3 = theme.accent, Size = UDim2.fromScale((step - 1) / #GUIDE, 1) }, track)
		corner(fill, 2)
		tween(fill, SMOOTH, { Size = UDim2.fromScale(step / #GUIDE, 1) })
		for _, point in ipairs(page.points) do
			local item = box(body)
			ctx.Icons:Create(point[1], 17, theme.muted, item).Position = UDim2.fromOffset(2, 1)
			local content = point[2]:gsub("%%KEY%%", ctx.Config.toggleKey)
			text(item, content, 13, { Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -36, 0, 0), LineHeight = 1.2 })
		end
		local actions = box(body, 34)
		if step < #GUIDE then
			button(actions, "Skip", { onClick = function()
				self:FinishOnboarding()
			end })
		end
		local right = new("Frame", {
			BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(1, -80, 1, 0),
		}, actions)
		list(right, 8, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
		if step > 1 then
			button(right, "Back", { onClick = function()
				self:ShowOnboarding(step - 1)
			end })
		end
		button(right, step == #GUIDE and "Finish" or "Next", { kind = "primary", onClick = function()
			if step == #GUIDE then
				self:FinishOnboarding()
			else
				self:ShowOnboarding(step + 1)
			end
		end })
	end)
end

--------------------------------------------------------------------------------
-- Window, sidebar, toggle button
--------------------------------------------------------------------------------

local function isPress(event)
	return event.UserInputType == Enum.UserInputType.MouseButton1 or event.UserInputType == Enum.UserInputType.Touch
end

-- Moves target while handle is held. onClick fires when the pointer barely moved.
function UI:MakeDraggable(handle, target, onMoved, onClick)
	connect(handle.InputBegan, function(event)
		if not isPress(event) then
			return
		end
		local origin, start, moved = event.Position, target.Position, false
		self.drag = function(position)
			local delta = position - origin
			if moved or math.abs(delta.X) + math.abs(delta.Y) > 5 then
				moved = true
				target.Position = UDim2.new(start.X.Scale, start.X.Offset + delta.X, start.Y.Scale, start.Y.Offset + delta.Y)
			end
		end
		self.dragEnd = function()
			if moved then
				onMoved(target.Position)
			elseif onClick then
				onClick()
			end
		end
	end)
end

function UI:RenderSidebar()
	local sidebar = self.sidebar
	clear(sidebar)
	sheen(sidebar)
	local brand = new("TextButton", {
		Name = "Brand", AutoButtonColor = false, Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 50),
	}, sidebar)
	ctx.Icons:Create("brand", 20, theme.accent, brand).Position = UDim2.fromOffset(16, 15)
	line(brand, "MK-Agent", 15, { Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(46, 0), Size = UDim2.new(1, -56, 1, 0) })
	self:MakeDraggable(brand, self.window, function(position)
		self.windowPosition = position
	end)

	local inSettings = self.view ~= "chat"
	local top = 54
	if not inSettings then
		local create = button(sidebar, "New Chat", { icon = "plus", size = UDim2.new(1, -20, 0, 36), onClick = function()
			self:NewChat()
		end })
		create.Position = UDim2.fromOffset(10, 52)
		top = 98
	end
	local menu = scroller(sidebar, { Position = UDim2.fromOffset(0, top), Size = UDim2.new(1, 0, 1, -(top + 56)), ScrollBarThickness = 3 })
	pad(menu, 2, 10)
	list(menu, 2)

	local function item(label, icon, isActive, onClick)
		local entry = new("TextButton", {
			Name = label, AutoButtonColor = false, Text = "", BackgroundColor3 = isActive and theme.accentSoft or theme.surfaceAlt,
			BackgroundTransparency = isActive and 0.2 or 1, Size = UDim2.new(1, 0, 0, 34),
		}, menu)
		corner(entry, 9)
		hover(entry, isActive and 0.2 or 1, isActive and 0.2 or 0.55)
		if icon then
			ctx.Icons:Create(icon, 16, isActive and theme.accent or theme.muted, entry).Position = UDim2.fromOffset(10, 9)
		end
		line(entry, label, 13, {
			TextColor3 = isActive and theme.text or theme.muted,
			Font = isActive and Enum.Font.GothamMedium or Enum.Font.Gotham,
			Position = UDim2.fromOffset(icon and 36 or 11, 0), Size = UDim2.new(1, icon and -44 or -42, 1, 0),
		})
		connect(entry.Activated, onClick)
		return entry
	end

	if inSettings then
		for _, tab in ipairs(TABS) do
			item(tab.name, tab.icon, self.view == tab.id, function()
				self:OpenSettings(tab.id)
			end)
		end
	else
		for _, chat in ipairs(self.chats) do
			local isActive = chat == self.currentChat
			local entry = item(chat.title, nil, isActive, function()
				self:OpenChat(chat)
			end)
			if self.runs[chat.id] then
				local dot = new("Frame", {
					Name = "Running", BackgroundColor3 = AMBER, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(8, 8),
				}, entry)
				corner(dot, 4)
			elseif #chat.messages > 0 then
				iconButton(entry, "trash", function()
					self:Confirm("Delete this chat?", ("\"%s\" is removed from this device. This cannot be undone."):format(chat.title), "Delete chat", function()
						self:DeleteChat(chat)
					end, "danger")
				end, { size = 26, iconSize = 13, properties = { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0) } })
			end
		end
	end

	local bottom = button(sidebar, inSettings and "Back to Chat" or "Settings", {
		icon = inSettings and "back" or "settings", size = UDim2.new(1, -20, 0, 36),
		onClick = function()
			if self.view ~= "chat" then
				self:OpenChat(self.currentChat)
			else
				self:OpenSettings("providers")
			end
		end,
	})
	bottom.AnchorPoint = Vector2.new(0, 1)
	bottom.Position = UDim2.new(0, 10, 1, -10)
end

function UI:UpdateTopbar()
	if not self.titleLabel or not self.titleLabel.Parent then
		return
	end
	if self.view == "chat" then
		self.titleLabel.Text = self.currentChat.title
		local setup = ctx.Config.multiAgent
		local provider = ctx.Providers:Active()
		local tokens = ("about %s tokens in context"):format(compactNumber(ctx.Providers:EstimateTokens(self.currentChat)))
		if setup.enabled then
			self.subtitleLabel.Text = ("%d agents, %s"):format(#setup.agents, tokens)
		else
			self.subtitleLabel.Text = ("%s, %s"):format(provider.model ~= "" and provider.model or provider.name, tokens)
		end
	else
		for _, tab in ipairs(TABS) do
			if tab.id == self.view then
				self.titleLabel.Text = tab.name
			end
		end
		self.subtitleLabel.Text = "Settings"
	end
end

function UI:RenderTopbar()
	local bar = self.topbar
	clear(bar)
	local isNarrow = self.isNarrow
	if isNarrow then
		iconButton(bar, "list", function()
			self.sidebarOpen = not self.sidebarOpen
			self:Layout()
		end, { properties = { Position = UDim2.fromOffset(8, 9) } })
	end
	local handle = new("TextButton", {
		Name = "DragHandle", AutoButtonColor = false, Text = "", BackgroundTransparency = 1,
		Position = UDim2.fromOffset(isNarrow and 46 or 14, 0), Size = UDim2.new(1, isNarrow and -164 or -132, 1, 0),
	}, bar)
	self.titleLabel = line(handle, "", 14, { Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(0, 8) })
	self.subtitleLabel = line(handle, "", 11, { TextColor3 = theme.muted, Position = UDim2.fromOffset(0, 26) })
	self:MakeDraggable(handle, self.window, function(position)
		self.windowPosition = position
	end)

	local actions = new("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 9), Size = UDim2.fromOffset(104, 32),
	}, bar)
	list(actions, 4, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
	if self.view == "chat" then
		iconButton(actions, "compact", function()
			self:CompactCurrent()
		end, { iconSize = 16, properties = { Name = "CompactChat" } })
	end
	iconButton(actions, "minus", function()
		self:SetVisible(false)
	end, { properties = { Name = "Minimize" } })
	iconButton(actions, "x", function()
		if next(self.runs) then
			self:Confirm("Close MK-Agent?", "The agent is still working and will be stopped. Your chats are saved.", "Close", function()
				ctx.Shutdown()
			end, "danger")
		else
			ctx.Shutdown()
		end
	end, { properties = { Name = "Close" } })
	self:UpdateTopbar()
end

function UI:RenderContent()
	self:ClosePopup()
	-- Settings pages redraw after every change, so the scroll position is carried over.
	local previous = self.pageFrame
	local keepScroll = previous and previous.Parent and self.pageView == self.view and previous.CanvasPosition or nil
	clear(self.content)
	self.views, self.slots, self.pageFrame = {}, {}, nil

	if self.view == "chat" then
		self:RenderChat()
		return
	end
	local page = scroller(self.content, { Name = "Page" })
	pad(page, 6, 18, 18, 14)
	list(page, 14)
	self.pageFrame, self.pageView = page, self.view
	PAGES[self.view](self, page)
	if keepScroll then
		page.CanvasPosition = keepScroll
		task.defer(function()
			if page.Parent then
				page.CanvasPosition = keepScroll
			end
		end)
	end
end

function UI:Render()
	self:RenderSidebar()
	self:RenderTopbar()
	self:Layout()
	self:RenderContent()
	if self:IsViewing(self.currentChat) then
		ctx.Notifications:ClearUnread()
	end
end

-- Below NARROW the sidebar becomes a drawer over the content.
function UI:Layout()
	local isNarrow = self.isNarrow
	self.sidebar.Visible = not isNarrow or self.sidebarOpen
	self.sidebar.BackgroundTransparency = isNarrow and 0.03 or theme.sidebarAlpha
	self.sidebar.ZIndex = isNarrow and 10 or 1
	self.sidebar.Position = UDim2.fromOffset(8, isNarrow and 54 or 8)
	self.sidebar.Size = UDim2.new(0, SIDEBAR, 1, isNarrow and -62 or -16)
	self.main.Position = UDim2.fromOffset(isNarrow and 0 or SIDEBAR + 8, 0)
	self.main.Size = UDim2.new(1, isNarrow and 0 or -(SIDEBAR + 8), 1, 0)
end

function UI:WindowSize()
	local viewport = workspace.CurrentCamera.ViewportSize
	return math.min(ctx.Config.windowWidth, viewport.X - 16), math.min(ctx.Config.windowHeight, viewport.Y - 16)
end

function UI:ApplySize(final)
	local width, height = self:WindowSize()
	self.window.Size = UDim2.fromOffset(width, height)
	self:UpdatePill()
	local isNarrow = width < NARROW
	if isNarrow ~= self.isNarrow then
		self.isNarrow = isNarrow
		self:RenderTopbar()
		self:Layout()
	end
	if final and (self.view == "chat" or self.view == "providers") then
		self:RenderContent()
	end
end

-- On small screens the button would cover the window, so it only shows while the window is hidden.
function UI:UpdatePill()
	local free = workspace.CurrentCamera.ViewportSize.X - self:WindowSize()
	self.pill.Visible = not self.visible or free > 140
end

function UI:SetVisible(visible)
	self.visible = visible
	self:UpdatePill()
	self:ClosePopup()
	self.window.Visible = visible
	if visible then
		local width, height = self:WindowSize()
		self.window.Size = UDim2.fromOffset(width * 0.97, height * 0.97)
		tween(self.window, SMOOTH, { Size = UDim2.fromOffset(width, height) })
		if self.view == "chat" then
			ctx.Notifications:ClearUnread()
		end
	end
end

function UI:RenderPill()
	local pill = new("TextButton", {
		Name = "TogglePill",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = theme.surface,
		BackgroundTransparency = 0.1,
		Position = self.pillPosition or UDim2.new(0, 18, 0.5, -24),
		Size = UDim2.fromOffset(48, 48),
		ZIndex = 40,
	}, self.gui)
	corner(pill, 24)
	stroke(pill)
	local icon = ctx.Icons:Create("brand", 22, theme.accent, pill)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	self.pill = pill
	self:UpdatePill()
	self:MakeDraggable(pill, pill, function(position)
		self.pillPosition = position
	end, function()
		self:SetVisible(not self.visible)
	end)

	-- Count, error and pending stack downwards. Hidden badges take no space.
	local stack = new("Frame", {
		Name = "Badges", BackgroundTransparency = 1, Position = UDim2.new(1, -13, 0, -5), Size = UDim2.fromOffset(20, 56), ZIndex = 41,
	}, pill)
	list(stack, 3, false, { HorizontalAlignment = Enum.HorizontalAlignment.Center })
	local count = new("TextLabel", {
		Name = "Unread", BackgroundColor3 = BLUE, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = fontSize(10),
		Size = UDim2.fromOffset(20, 20), LayoutOrder = 1, ZIndex = 42,
	}, stack)
	corner(count, 10)
	local dots = {}
	for index, dot in ipairs({ { "Error", RED }, { "Pending", AMBER } }) do
		dots[dot[1]] = new("Frame", {
			Name = dot[1], BackgroundColor3 = dot[2], Size = UDim2.fromOffset(12, 12), LayoutOrder = index + 1, ZIndex = 42,
		}, stack)
		corner(dots[dot[1]], 6)
	end
	local function update(badges)
		count.Visible = badges.unread > 0
		count.Text = badges.unread > 9 and "9+" or tostring(badges.unread)
		dots.Error.Visible = badges.errors
		dots.Pending.Visible = badges.pending > 0
	end
	ctx.Notifications.OnBadgesChanged = update
	update(ctx.Notifications.Badges)
end

-- Creates the whole interface from state. Also used when the theme changes.
function UI:Build()
	theme = ctx.Theme
	if self.gui then
		self.gui:Destroy()
	end
	self.popup, self.modal, self.drag, self.dragEnd = nil, nil, nil, nil

	self.gui = new("ScreenGui", {
		Name = "MKAgent", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 1000, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, ctx.GuiParent)
	ctx.Cleanup:Track(self.gui)

	local width, height = self:WindowSize()
	self.isNarrow = width < NARROW
	self.window = new("Frame", {
		Name = "Window",
		Active = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = self.windowPosition or UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = theme.bg,
		BackgroundTransparency = theme.bgAlpha,
		ClipsDescendants = true,
		Visible = self.visible,
	}, self.gui)
	corner(self.window, 16)
	stroke(self.window)
	sheen(self.window)

	self.main = new("Frame", { Name = "Main", BackgroundTransparency = 1 }, self.window)
	self.topbar = new("Frame", { Name = "Topbar", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 50) }, self.main)
	self.content = new("Frame", {
		Name = "Content", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 1, -50),
	}, self.main)
	self.sidebar = new("Frame", {
		Name = "Sidebar", BackgroundColor3 = theme.sidebar, BackgroundTransparency = theme.sidebarAlpha, Active = true,
	}, self.window)
	corner(self.sidebar, 12)
	stroke(self.sidebar)

	self:RenderPill()
	self:Render()
end

function UI:ConnectInput()
	connect(UserInputService.InputChanged, function(event)
		if self.drag and (event.UserInputType == Enum.UserInputType.MouseMovement or event.UserInputType == Enum.UserInputType.Touch) then
			self.drag(event.Position)
		end
	end)
	connect(UserInputService.InputEnded, function(event)
		if self.drag and isPress(event) then
			local finish = self.dragEnd
			self.drag, self.dragEnd = nil, nil
			if finish then
				finish()
			end
		end
	end)
	connect(UserInputService.InputBegan, function(event)
		if event.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		if self.captureKey then
			local capture = self.captureKey
			self.captureKey = nil
			capture(event.KeyCode)
			return
		end
		local focused = UserInputService:GetFocusedTextBox()
		if focused and focused == self.field and event.KeyCode == Enum.KeyCode.Return then
			local isShift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
			if not isShift then
				-- The text box adds its line break first; Send trims it.
				task.defer(function()
					self:Send()
				end)
			end
		elseif not focused and event.KeyCode.Name == ctx.Config.toggleKey then
			self:SetVisible(not self.visible)
		end
	end)
	connect(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"), function()
		self:ApplySize(true)
	end)
end

local function guiParent()
	if type(gethui) == "function" then
		local ok, container = pcall(gethui)
		if ok and typeof(container) == "Instance" then
			return container
		end
	end
	local ok, core = pcall(function()
		local service = game:GetService("CoreGui")
		local probe = Instance.new("Folder")
		probe.Parent = service
		probe:Destroy()
		return service
	end)
	return ok and core or Players.LocalPlayer:WaitForChild("PlayerGui")
end

function UI:Mount(context)
	ctx = context
	theme = ctx.Theme
	ctx.GuiParent = guiParent()

	-- Toasts live in their own layer, so rebuilding the window does not remove them.
	local toasts = new("ScreenGui", {
		Name = "MKAgentToasts", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 1001, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, ctx.GuiParent)
	ctx.Cleanup:Track(toasts)
	ctx.Notifications:Init(ctx, toasts)

	for _, chat in ipairs(ctx.LoadJson("chats.json") or {}) do
		if type(chat) == "table" and type(chat.id) == "string" and type(chat.messages) == "table" then
			table.insert(self.chats, chat)
		end
	end
	ctx.Cleanup:OnDestroy(function()
		for _, run in pairs(self.runs) do
			run.cancelled = true
		end
		ctx.SaveJson("chats.json", self.chats)
		self.gui = nil
	end)

	self.currentChat = self.chats[1]
	if not self.currentChat then
		self.currentChat = { id = HttpService:GenerateGUID(false), title = "New chat", updated = os.time(), messages = {} }
		table.insert(self.chats, self.currentChat)
	end
	self:Build()
	self:ConnectInput()
	if not ctx.Config.hasCompletedOnboarding then
		self:ShowOnboarding()
	end
	for _, problem in ipairs(ctx.Tools.LoadReport.errors) do
		ctx.Notifications:Notify("warning", "Tool file skipped", problem)
	end
end

return UI
