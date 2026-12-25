--[[ MK-Agent / notifications.lua
	Toast queue plus the badge state shown on the floating toggle button.
]]

local Notifications = {
	Badges = { unread = 0, errors = false, pending = 0 },
	OnBadgesChanged = nil,
	Queue = {},
	Visible = 0,
}

local MAX_VISIBLE = 4
local WIDTH = 300
local FADE = TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local ICONS = { info = "info", success = "success", warning = "warning", error = "error" }

local ctx, holder

function Notifications:Init(context, screenGui)
	ctx = context
	self.Queue, self.Visible = {}, 0

	holder = Instance.new("Frame")
	holder.Name = "Notifications"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(1, 1)
	holder.Position = UDim2.new(1, -16, 1, -16)
	holder.Size = UDim2.new(0, WIDTH, 1, -32)
	holder.ZIndex = 900
	holder.Parent = screenGui

	local layout = Instance.new("UIListLayout")
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = holder
end

local function fireBadges(self)
	if self.OnBadgesChanged then
		self.OnBadgesChanged(self.Badges)
	end
end

function Notifications:AddUnread(amount)
	self.Badges.unread += amount or 1
	fireBadges(self)
end

function Notifications:ClearUnread()
	self.Badges.unread = 0
	self.Badges.errors = false
	fireBadges(self)
end

function Notifications:SetError(active)
	self.Badges.errors = active and true or false
	fireBadges(self)
end

-- Pending is counted because several waits can overlap (a response and an approval).
function Notifications:PushPending()
	self.Badges.pending += 1
	fireBadges(self)
end

function Notifications:PopPending()
	self.Badges.pending = math.max(0, self.Badges.pending - 1)
	fireBadges(self)
end

local order = 0

local function show(self, item)
	self.Visible += 1
	order += 1
	local theme = ctx.Theme
	local color = item.kind == "info" and theme.accent
		or item.kind == "success" and theme.success
		or item.kind == "warning" and theme.warning
		or theme.danger

	-- The slot keeps its place in the list while the card slides inside it.
	local slot = Instance.new("Frame")
	slot.Name = "Toast"
	slot.BackgroundTransparency = 1
	slot.Size = UDim2.new(1, 0, 0, 0)
	slot.AutomaticSize = Enum.AutomaticSize.Y
	slot.LayoutOrder = order
	slot.Parent = holder

	local card = Instance.new("CanvasGroup")
	card.Name = "Card"
	card.BackgroundColor3 = theme.surface
	card.BackgroundTransparency = 0.1
	card.GroupTransparency = 1
	card.Position = UDim2.fromOffset(36, 0)
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.Parent = slot

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = card

	local stroke = Instance.new("UIStroke")
	stroke.Color = theme.border
	stroke.Transparency = theme.borderAlpha
	stroke.Parent = card

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 12)
	padding.PaddingBottom = UDim.new(0, 12)
	padding.PaddingLeft = UDim.new(0, 40)
	padding.PaddingRight = UDim.new(0, 14)
	padding.Parent = card

	local icon = ctx.Icons:Create(ICONS[item.kind], 18, color, card)
	icon.Position = UDim2.fromOffset(-27, 0)

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.Parent = card

	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 3)
	list.Parent = body

	local function line(text, font, size, textColor, index)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.new(1, 0, 0, 0)
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.Font = font
		label.TextSize = size
		label.TextColor3 = textColor
		label.TextWrapped = true
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Text = text
		label.LayoutOrder = index
		label.Parent = body
	end
	line(item.title, Enum.Font.GothamBold, 15, theme.text, 1)
	if item.text and item.text ~= "" then
		line(item.text, Enum.Font.Gotham, 14, theme.muted, 2)
	end

	local hit = Instance.new("TextButton")
	hit.Name = "Dismiss"
	hit.BackgroundTransparency = 1
	hit.Text = ""
	hit.Size = UDim2.fromScale(1, 1)
	hit.ZIndex = 5
	hit.Parent = slot

	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		local tween = ctx.Cleanup:Tween(card, FADE, {
			GroupTransparency = 1,
			Position = UDim2.fromOffset(36, 0),
		})
		tween.Completed:Once(function()
			slot:Destroy()
			self.Visible = math.max(0, self.Visible - 1)
			local nextItem = table.remove(self.Queue, 1)
			if nextItem then
				show(self, nextItem)
			end
		end)
	end

	ctx.Cleanup:Connect(hit.Activated, close)
	ctx.Cleanup:Tween(card, FADE, { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) })
	task.delay(item.duration, function()
		if slot.Parent then
			close()
		end
	end)
end

function Notifications:Notify(kind, title, text, duration)
	if not holder or not holder.Parent then
		return
	end
	local item = {
		kind = ICONS[kind] and kind or "info",
		title = title,
		text = text,
		duration = duration or (kind == "error" and 8 or 4.5),
	}
	if item.kind == "error" then
		self:SetError(true)
	end
	if self.Visible >= MAX_VISIBLE then
		table.insert(self.Queue, item)
	else
		show(self, item)
	end
end

return Notifications
