--====================================================================
-- OpenCode AI v2 • ui.lua
-- Glass UI Interface • File Attachment Picker • Multi-Agent Warning
-- Pokemon-Card Providers • WindUI Icons (No Fallbacks) • Cleanup Hook
--====================================================================

local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")

local UI = {}

function UI.Mount(deps)
    local Themes = deps.Themes
    local IconManager = deps.IconManager
    local Tools = deps.Tools
    local Providers = deps.Providers
    local Cleanup = deps.Cleanup
    local httpRequest = deps.httpRequest
    local fs = deps.fs or {}

    local ROOT_FOLDER = "OpenCodeAI"
    local CHATS_FOLDER = ROOT_FOLDER .. "/chats"
    local CONFIG_PATH = ROOT_FOLDER .. "/config.json"

    local function deepCopy(t)
        if type(t) ~= "table" then return t end
        local c = {}
        for k, v in pairs(t) do c[k] = deepCopy(v) end
        return c
    end

    local function hexToColor(hex)
        if type(hex) ~= "string" then return Color3.fromRGB(99, 102, 241) end
        hex = hex:gsub("#", "")
        if #hex == 6 then
            return Color3.fromRGB(
                tonumber(hex:sub(1, 2), 16) or 99,
                tonumber(hex:sub(3, 4), 16) or 102,
                tonumber(hex:sub(5, 6), 16) or 241
            )
        end
        return Color3.fromRGB(99, 102, 241)
    end

    local function getGuiParent()
        local ok, p = pcall(function()
            if typeof(gethui) == "function" then return gethui() end
            return CoreGui
        end)
        if ok and p then return p end
        return Players.LocalPlayer:WaitForChild("PlayerGui")
    end

    local GUI_NAME = "OpenCodeAI_GlassUI_v2"
    local old = getGuiParent():FindFirstChild(GUI_NAME)
    if old then old:Destroy() end

    -- State
    local State = {
        config = {
            theme = Themes.Default or "Dark",
            iconPack = "lucide",
            activeProviderId = "openai",
            activePresetId = "default_agent",
            systemPrompt = Providers.Presets[1].systemPrompt,
            temperature = 0.7,
            maxTokens = 2048,
            maxToolSteps = 8,
            toolsEnabled = true,
            autoSaveChats = true,
            workspaceRoot = ROOT_FOLDER .. "/workspace",
            multiAgentEnabled = false,
            subAgentAProviderId = "openai",
            subAgentAModel = "",
            subAgentBProviderId = "google_deepmind",
            subAgentBModel = "",
            providers = deepCopy(Providers.Defaults),
            presets = deepCopy(Providers.Presets),
            disabledTools = {},
        },
        chats = {},
        activeChatId = nil,
        attachments = {}, -- { { name, path, content } }
        isBusy = false,
        stopRequested = false,
        inSettings = false,
        activeSettingsTab = "Providers",
        customEditModes = {},
    }

    local function getTheme()
        return Themes.Get(State.config.theme)
    end

    local function getProvider(id)
        for _, p in ipairs(State.config.providers) do
            if p.id == id then return p end
        end
        return State.config.providers[1]
    end

    local function ensureFolder(path)
        if fs.isfolder and fs.makefolder and not fs.isfolder(path) then
            pcall(fs.makefolder, path)
        end
    end

    local function saveConfig()
        ensureFolder(ROOT_FOLDER)
        if not fs.writefile then return end
        pcall(function() fs.writefile(CONFIG_PATH, HttpService:JSONEncode(State.config)) end)
    end

    local function loadConfig()
        ensureFolder(ROOT_FOLDER)
        ensureFolder(CHATS_FOLDER)
        ensureFolder(State.config.workspaceRoot)
        if fs.isfile and fs.readfile and fs.isfile(CONFIG_PATH) then
            local ok, data = pcall(function() return HttpService:JSONDecode(fs.readfile(CONFIG_PATH)) end)
            if ok and type(data) == "table" then
                for k, v in pairs(data) do
                    if k ~= "providers" and k ~= "presets" then State.config[k] = v end
                end
                if type(data.providers) == "table" then
                    local byId = {}
                    for _, p in ipairs(data.providers) do
                        if p.id then byId[p.id] = p end
                    end
                    local merged = {}
                    for _, def in ipairs(Providers.Defaults) do
                        local copy = deepCopy(def)
                        local s = byId[def.id]
                        if s then
                            copy.apiKey = s.apiKey or ""
                            copy.model = s.model or copy.model
                            copy.models = (type(s.models) == "table" and #s.models > 0) and s.models or copy.models
                            copy.thinkingType = s.thinkingType or copy.thinkingType
                        end
                        table.insert(merged, copy)
                        byId[def.id] = nil
                    end
                    for _, p in ipairs(data.providers) do
                        if p.id and byId[p.id] and not p.isDefault then
                            p.isDefault = false
                            table.insert(merged, p)
                        end
                    end
                    State.config.providers = merged
                end
                if type(data.presets) == "table" and #data.presets > 0 then
                    State.config.presets = data.presets
                end
            end
        end
    end

    local function newChat(title)
        local id = "chat_" .. tostring(os.time()) .. "_" .. tostring(math.random(100, 999))
        local chat = { id = id, title = title or "New Chat", messages = {}, createdAt = os.time() }
        table.insert(State.chats, 1, chat)
        State.activeChatId = id
        return chat
    end

    local function getActiveChat()
        for _, c in ipairs(State.chats) do
            if c.id == State.activeChatId then return c end
        end
        return newChat("New Chat")
    end

    local function saveChat(chat)
        if not State.config.autoSaveChats or not fs.writefile or not chat then return end
        ensureFolder(CHATS_FOLDER)
        pcall(function() fs.writefile(CHATS_FOLDER .. "/" .. chat.id .. ".json", HttpService:JSONEncode(chat)) end)
    end

    local function loadChats()
        ensureFolder(CHATS_FOLDER)
        if not fs.listfiles or not fs.readfile then return end
        local ok, files = pcall(fs.listfiles, CHATS_FOLDER)
        if not ok or type(files) ~= "table" then return end
        for _, f in ipairs(files) do
            if tostring(f):sub(-5):lower() == ".json" then
                local okR, data = pcall(function() return HttpService:JSONDecode(fs.readfile(f)) end)
                if okR and type(data) == "table" and data.id and type(data.messages) == "table" then
                    table.insert(State.chats, data)
                end
            end
        end
        table.sort(State.chats, function(a, b) return (a.createdAt or 0) > (b.createdAt or 0) end)
        if #State.chats > 0 then State.activeChatId = State.chats[1].id end
    end

    -- Initialize state & modules
    loadConfig()
    Tools:Configure({
        httpRequest = httpRequest,
        fs = fs,
        rootFolder = ROOT_FOLDER,
        workspaceRoot = State.config.workspaceRoot,
    })
    Tools:LoadFromDisk()
    loadChats()
    if #State.chats == 0 then newChat("New Chat") end
    IconManager:SetPack(State.config.iconPack)
    task.spawn(function() IconManager:Init(State.config.iconPack) end)

    local ScreenGui = Instance.new("ScreenGui")
    ScreenGui.Name = GUI_NAME
    ScreenGui.ResetOnSpawn = false
    ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    ScreenGui.Parent = getGuiParent()
    Cleanup:TrackObject(ScreenGui)
    Tools:AttachCursorGui(ScreenGui)

    -- UI Style Helpers (Glass UI)
    local function corner(obj, r)
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, r or 10)
        c.Parent = obj
        return c
    end

    local function stroke(obj, color, thickness, trans)
        local s = Instance.new("UIStroke")
        s.Color = color
        s.Thickness = thickness or 1
        s.Transparency = trans or 0.85
        s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        s.Parent = obj
        return s
    end

    local function padding(obj, l, r, t, b)
        local p = Instance.new("UIPadding")
        p.PaddingLeft = UDim2.new(0, l or 8)
        p.PaddingRight = UDim2.new(0, r or l or 8)
        p.PaddingTop = UDim2.new(0, t or 8)
        p.PaddingBottom = UDim2.new(0, b or t or 8)
        p.Parent = obj
        return p
    end

    local function listLayout(obj, dir, pad, hAlign)
        local l = Instance.new("UIListLayout")
        l.FillDirection = dir or Enum.FillDirection.Vertical
        l.Padding = UDim.new(0, pad or 6)
        l.SortOrder = Enum.SortOrder.LayoutOrder
        if hAlign then l.HorizontalAlignment = hAlign end
        l.Parent = obj
        return l
    end

    local function addGlassSheen(frame, theme)
        local sheen = Instance.new("Frame")
        sheen.Size = UDim2.new(1, -24, 0, 1)
        sheen.Position = UDim2.fromOffset(12, 0)
        sheen.BackgroundColor3 = theme.sheen or Color3.fromRGB(255, 255, 255)
        sheen.BackgroundTransparency = 0.72
        sheen.BorderSizePixel = 0
        sheen.ZIndex = frame.ZIndex + 1
        sheen.Parent = frame
    end

    local function makeDraggable(frame, handle)
        local dragging, dragInput, dragStart, startPos
        Cleanup:TrackConnection(handle.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = frame.Position
                local c
                c = input.Changed:Connect(function()
                    if input.UserInputState == Enum.UserInputState.End then
                        dragging = false
                        if c then c:Disconnect() end
                    end
                end)
            end
        end))
        Cleanup:TrackConnection(handle.InputChanged:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                dragInput = input
            end
        end))
        Cleanup:TrackConnection(UserInputService.InputChanged:Connect(function(input)
            if input == dragInput and dragging then
                local delta = input.Position - dragStart
                frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            end
        end))
    end

    local function showToast(msg, color)
        local theme = getTheme()
        local toast = Instance.new("Frame")
        toast.AnchorPoint = Vector2.new(0.5, 1)
        toast.Position = UDim2.new(0.5, 0, 1, -26)
        toast.Size = UDim2.fromOffset(0, 34)
        toast.AutomaticSize = Enum.AutomaticSize.X
        toast.BackgroundColor3 = theme.surface
        toast.BackgroundTransparency = 0.08
        toast.ZIndex = 200
        toast.Parent = ScreenGui
        corner(toast, 10)
        stroke(toast, color or theme.accent, 1.2, 0.25)
        padding(toast, 14, 14, 0, 0)

        local lbl = Instance.new("TextLabel")
        lbl.AutomaticSize = Enum.AutomaticSize.X
        lbl.Size = UDim2.new(0, 0, 1, 0)
        lbl.BackgroundTransparency = 1
        lbl.Font = Enum.Font.GothamMedium
        lbl.TextSize = 12
        lbl.TextColor3 = theme.text
        lbl.Text = tostring(msg)
        lbl.ZIndex = 201
        lbl.Parent = toast

        task.delay(2.4, function()
            if toast and toast.Parent then
                Cleanup:TrackTween(TweenService:Create(toast, TweenInfo.new(0.25), { BackgroundTransparency = 1 })):Play()
                Cleanup:TrackTween(TweenService:Create(lbl, TweenInfo.new(0.25), { TextTransparency = 1 })):Play()
                task.wait(0.27)
                if toast and toast.Parent then toast:Destroy() end
            end
        end)
    end

    local function createDropdown(parent, label, options, currentValue, onSelect, theme)
        local wrap = Instance.new("Frame")
        wrap.Size = UDim2.new(1, 0, 0, (label and label ~= "") and 48 or 32)
        wrap.BackgroundTransparency = 1
        wrap.ZIndex = 4
        wrap.Parent = parent

        if label and label ~= "" then
            local lbl = Instance.new("TextLabel")
            lbl.Size = UDim2.new(1, 0, 0, 14)
            lbl.BackgroundTransparency = 1
            lbl.Font = Enum.Font.GothamMedium
            lbl.TextSize = 10
            lbl.TextColor3 = theme.muted
            lbl.TextXAlignment = Enum.TextXAlignment.Left
            lbl.Text = label
            lbl.Parent = wrap
        end

        local btnY = (label and label ~= "") and 16 or 0
        local btn = Instance.new("TextButton")
        btn.Position = UDim2.fromOffset(0, btnY)
        btn.Size = UDim2.new(1, 0, 0, 30)
        btn.BackgroundColor3 = theme.surfaceAlt
        btn.BackgroundTransparency = 0.2
        btn.Font = Enum.Font.Gotham
        btn.TextSize = 12
        btn.TextColor3 = theme.text
        btn.TextXAlignment = Enum.TextXAlignment.Left
        btn.TextTruncate = Enum.TextTruncate.AtEnd
        btn.Text = "  " .. tostring(currentValue or "Select...")
        btn.Parent = wrap
        corner(btn, 7)
        stroke(btn, theme.border, 1, theme.borderAlpha or 0.85)

        local chev = IconManager:Create(btn, "chevron-down", 13, theme.muted)
        chev.AnchorPoint = Vector2.new(1, 0.5)
        chev.Position = UDim2.new(1, -8, 0.5, 0)

        local listHolder = Instance.new("ScrollingFrame")
        listHolder.Visible = false
        listHolder.Position = UDim2.fromOffset(0, btnY + 32)
        listHolder.Size = UDim2.new(1, 0, 0, math.min(132, math.max(1, #options) * 26 + 6))
        listHolder.BackgroundColor3 = theme.surface
        listHolder.BackgroundTransparency = 0.06
        listHolder.BorderSizePixel = 0
        listHolder.ScrollBarThickness = 4
        listHolder.AutomaticCanvasSize = Enum.AutomaticSize.Y
        listHolder.CanvasSize = UDim2.new(0, 0, 0, 0)
        listHolder.ZIndex = 30
        listHolder.Parent = wrap
        corner(listHolder, 7)
        stroke(listHolder, theme.accent, 1, 0.3)
        padding(listHolder, 4, 4, 4, 4)
        listLayout(listHolder, Enum.FillDirection.Vertical, 2)

        local function populate(opts)
            for _, ch in ipairs(listHolder:GetChildren()) do
                if ch:IsA("TextButton") then ch:Destroy() end
            end
            for _, opt in ipairs(opts) do
                local item = Instance.new("TextButton")
                item.Size = UDim2.new(1, 0, 0, 24)
                item.BackgroundColor3 = (opt == currentValue) and theme.accentSoft or theme.surface
                item.Font = Enum.Font.Gotham
                item.TextSize = 11
                item.TextColor3 = theme.text
                item.TextXAlignment = Enum.TextXAlignment.Left
                item.TextTruncate = Enum.TextTruncate.AtEnd
                item.Text = "  " .. tostring(opt)
                item.ZIndex = 31
                item.Parent = listHolder
                corner(item, 5)
                item.MouseButton1Click:Connect(function()
                    currentValue = opt
                    btn.Text = "  " .. tostring(opt)
                    listHolder.Visible = false
                    wrap.Size = UDim2.new(1, 0, 0, btnY + 30)
                    IconManager:SetIcon(chev, "chevron-down")
                    if onSelect then onSelect(opt) end
                end)
            end
            listHolder.Size = UDim2.new(1, 0, 0, math.min(132, math.max(1, #opts) * 26 + 6))
        end

        populate(options)
        btn.MouseButton1Click:Connect(function()
            local open = not listHolder.Visible
            listHolder.Visible = open
            IconManager:SetIcon(chev, open and "chevron-up" or "chevron-down")
            wrap.Size = UDim2.new(1, 0, 0, open and (btnY + 34 + listHolder.Size.Y.Offset) or (btnY + 30))
        end)
        return wrap, populate, btn
    end

    local function createPill(parent, text, iconName, bgColor, textColor, h, onClick)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 0, 0, h or 30)
        btn.AutomaticSize = Enum.AutomaticSize.X
        btn.BackgroundColor3 = bgColor
        btn.Text = ""
        btn.Parent = parent
        corner(btn, 8)

        local row = Instance.new("Frame")
        row.Size = UDim2.new(0, 0, 1, 0)
        row.AutomaticSize = Enum.AutomaticSize.X
        row.BackgroundTransparency = 1
        row.Parent = btn
        padding(row, 10, 10, 0, 0)
        local lay = listLayout(row, Enum.FillDirection.Horizontal, 6)
        lay.VerticalAlignment = Enum.VerticalAlignment.Center
        if iconName then IconManager:Create(row, iconName, 14, textColor) end
        if text and text ~= "" then
            local lbl = Instance.new("TextLabel")
            lbl.AutomaticSize = Enum.AutomaticSize.X
            lbl.Size = UDim2.new(0, 0, 1, 0)
            lbl.BackgroundTransparency = 1
            lbl.Font = Enum.Font.GothamMedium
            lbl.TextSize = 12
            lbl.TextColor3 = textColor
            lbl.Text = text
            lbl.Parent = row
        end
        btn.MouseButton1Click:Connect(function() if onClick then onClick() end end)
        return btn
    end

    -- Forward declarations
    local MainFrame, SidebarList, ChatScroll, SettingsContainer, AttachStrip, SendIcon, rebuildUI, renderChat, renderSidebar, renderSettingsContent

    --// Professional Multi-Agent Warning Modal
    local function showMultiAgentWarning(onConfirm)
        local theme = getTheme()
        local overlay = Instance.new("Frame")
        overlay.Size = UDim2.fromScale(1, 1)
        overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        overlay.BackgroundTransparency = 0.45
        overlay.ZIndex = 120
        overlay.Parent = ScreenGui

        local modal = Instance.new("Frame")
        modal.AnchorPoint = Vector2.new(0.5, 0.5)
        modal.Position = UDim2.fromScale(0.5, 0.5)
        modal.Size = UDim2.fromOffset(420, 210)
        modal.BackgroundColor3 = theme.surface
        modal.BackgroundTransparency = 0.04
        modal.ZIndex = 121
        modal.Parent = overlay
        corner(modal, 16)
        stroke(modal, theme.warning, 1.5, 0.3)
        padding(modal, 22, 22, 18, 18)
        addGlassSheen(modal, theme)

        local title = Instance.new("TextLabel")
        title.Size = UDim2.new(1, 0, 0, 24)
        title.BackgroundTransparency = 1
        title.Font = Enum.Font.GothamBold
        title.TextSize = 16
        title.TextColor3 = theme.text
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.Text = "Enable Multi-Agent Orchestration?"
        title.ZIndex = 122
        title.Parent = modal

        local desc = Instance.new("TextLabel")
        desc.Position = UDim2.fromOffset(0, 34)
        desc.Size = UDim2.new(1, 0, 0, 96)
        desc.BackgroundTransparency = 1
        desc.Font = Enum.Font.Gotham
        desc.TextSize = 12
        desc.TextColor3 = theme.muted
        desc.TextWrapped = true
        desc.TextXAlignment = Enum.TextXAlignment.Left
        desc.TextYAlignment = Enum.TextYAlignment.Top
        desc.Text = "This mode allows two or more AI models—either from the same provider or across different providers—to collaborate sequentially on each request (e.g., Draft & Refine). It may increase response latency and API token usage."
        desc.ZIndex = 122
        desc.Parent = modal

        local btnRow = Instance.new("Frame")
        btnRow.AnchorPoint = Vector2.new(1, 1)
        btnRow.Position = UDim2.new(1, 0, 1, 0)
        btnRow.Size = UDim2.new(1, 0, 0, 36)
        btnRow.BackgroundTransparency = 1
        btnRow.ZIndex = 122
        btnRow.Parent = modal
        local bl = listLayout(btnRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right)
        bl.VerticalAlignment = Enum.VerticalAlignment.Center

        local cancel = Instance.new("TextButton")
        cancel.Size = UDim2.fromOffset(92, 34)
        cancel.BackgroundColor3 = theme.surfaceAlt
        cancel.Font = Enum.Font.GothamMedium
        cancel.TextSize = 12
        cancel.TextColor3 = theme.text
        cancel.Text = "Cancel"
        cancel.ZIndex = 123
        cancel.Parent = btnRow
        corner(cancel, 8)
        cancel.MouseButton1Click:Connect(function() overlay:Destroy() end)

        local confirm = Instance.new("TextButton")
        confirm.Size = UDim2.fromOffset(146, 34)
        confirm.BackgroundColor3 = theme.warning
        confirm.Font = Enum.Font.GothamBold
        confirm.TextSize = 12
        confirm.TextColor3 = Color3.fromRGB(20, 16, 10)
        confirm.Text = "Enable Multi-Agent"
        confirm.ZIndex = 123
        confirm.Parent = btnRow
        corner(confirm, 8)
        confirm.MouseButton1Click:Connect(function()
            overlay:Destroy()
            if onConfirm then onConfirm() end
        end)
    end

    --// Glass File Attachment Picker (browse executor workspace files)
    local function openFilePicker()
        local theme = getTheme()
        local currentDir = ""

        local overlay = Instance.new("Frame")
        overlay.Size = UDim2.fromScale(1, 1)
        overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        overlay.BackgroundTransparency = 0.45
        overlay.ZIndex = 120
        overlay.Parent = ScreenGui

        local modal = Instance.new("Frame")
        modal.AnchorPoint = Vector2.new(0.5, 0.5)
        modal.Position = UDim2.fromScale(0.5, 0.5)
        modal.Size = UDim2.fromOffset(480, 380)
        modal.BackgroundColor3 = theme.surface
        modal.BackgroundTransparency = 0.04
        modal.ZIndex = 121
        modal.Parent = overlay
        corner(modal, 16)
        stroke(modal, theme.border, 1.2, 0.65)
        padding(modal, 16, 16, 14, 14)
        addGlassSheen(modal, theme)

        local hdr = Instance.new("TextLabel")
        hdr.Size = UDim2.new(1, -34, 0, 22)
        hdr.BackgroundTransparency = 1
        hdr.Font = Enum.Font.GothamBold
        hdr.TextSize = 14
        hdr.TextColor3 = theme.text
        hdr.TextXAlignment = Enum.TextXAlignment.Left
        hdr.Text = "Attach File (Executor Workspace)"
        hdr.ZIndex = 122
        hdr.Parent = modal

        local closeBtn = Instance.new("TextButton")
        closeBtn.AnchorPoint = Vector2.new(1, 0)
        closeBtn.Position = UDim2.new(1, 0, 0, 0)
        closeBtn.Size = UDim2.fromOffset(24, 24)
        closeBtn.BackgroundColor3 = theme.surfaceAlt
        closeBtn.Text = ""
        closeBtn.ZIndex = 122
        closeBtn.Parent = modal
        corner(closeBtn, 6)
        local cIc = IconManager:Create(closeBtn, "x", 12, theme.text)
        cIc.AnchorPoint = Vector2.new(0.5, 0.5)
        cIc.Position = UDim2.fromScale(0.5, 0.5)
        closeBtn.MouseButton1Click:Connect(function() overlay:Destroy() end)

        local note = Instance.new("TextLabel")
        note.Position = UDim2.fromOffset(0, 24)
        note.Size = UDim2.new(1, 0, 0, 16)
        note.BackgroundTransparency = 1
        note.Font = Enum.Font.Gotham
        note.TextSize = 10
        note.TextColor3 = theme.muted
        note.TextXAlignment = Enum.TextXAlignment.Left
        note.Text = "Roblox executors sandbox file access to the executor workspace/ folder."
        note.ZIndex = 122
        note.Parent = modal

        local pathBox = Instance.new("TextBox")
        pathBox.Position = UDim2.fromOffset(0, 46)
        pathBox.Size = UDim2.new(1, -84, 0, 28)
        pathBox.BackgroundColor3 = theme.surfaceAlt
        pathBox.Font = Enum.Font.Code
        pathBox.TextSize = 11
        pathBox.TextColor3 = theme.text
        pathBox.PlaceholderText = "Relative path (e.g. OpenCodeAI/workspace/test.lua)"
        pathBox.TextXAlignment = Enum.TextXAlignment.Left
        pathBox.ClearTextOnFocus = false
        pathBox.Text = ""
        pathBox.ZIndex = 122
        pathBox.Parent = modal
        corner(pathBox, 6)
        padding(pathBox, 8, 8, 0, 0)

        local listScroll = Instance.new("ScrollingFrame")
        listScroll.Position = UDim2.fromOffset(0, 82)
        listScroll.Size = UDim2.new(1, 0, 1, -90)
        listScroll.BackgroundColor3 = theme.bg
        listScroll.BackgroundTransparency = 0.25
        listScroll.BorderSizePixel = 0
        listScroll.ScrollBarThickness = 4
        listScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
        listScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
        listScroll.ZIndex = 122
        listScroll.Parent = modal
        corner(listScroll, 8)
        padding(listScroll, 6, 6, 6, 6)
        listLayout(listScroll, Enum.FillDirection.Vertical, 4)

        local function attachFile(fullPath)
            if not fs.readfile or not fs.isfile or not fs.isfile(fullPath) then
                showToast("Cannot read file: " .. tostring(fullPath), theme.danger)
                return
            end
            local ok, content = pcall(fs.readfile, fullPath)
            if not ok then showToast("Read error", theme.danger); return end
            local name = tostring(fullPath):gsub("\\", "/"):match("([^/]+)$") or fullPath
            table.insert(State.attachments, { name = name, path = fullPath, content = tostring(content):sub(1, 12000) })
            overlay:Destroy()
            rebuildUI()
            showToast("Attached: " .. name, theme.success)
        end

        local attachManual = Instance.new("TextButton")
        attachManual.AnchorPoint = Vector2.new(1, 0)
        attachManual.Position = UDim2.new(1, 0, 0, 46)
        attachManual.Size = UDim2.fromOffset(76, 28)
        attachManual.BackgroundColor3 = theme.accent
        attachManual.Font = Enum.Font.GothamBold
        attachManual.TextSize = 11
        attachManual.TextColor3 = Color3.fromRGB(255, 255, 255)
        attachManual.Text = "Attach"
        attachManual.ZIndex = 122
        attachManual.Parent = modal
        corner(attachManual, 6)
        attachManual.MouseButton1Click:Connect(function()
            if pathBox.Text ~= "" then attachFile(pathBox.Text) end
        end)

        local function browse(dir)
            currentDir = dir
            for _, ch in ipairs(listScroll:GetChildren()) do
                if ch:IsA("TextButton") then ch:Destroy() end
            end
            if dir ~= "" then
                local upBtn = Instance.new("TextButton")
                upBtn.Size = UDim2.new(1, 0, 0, 28)
                upBtn.BackgroundColor3 = theme.surfaceAlt
                upBtn.Font = Enum.Font.GothamBold
                upBtn.TextSize = 11
                upBtn.TextColor3 = theme.text
                upBtn.TextXAlignment = Enum.TextXAlignment.Left
                upBtn.Text = "  .. (Up)"
                upBtn.ZIndex = 123
                upBtn.Parent = listScroll
                corner(upBtn, 6)
                upBtn.MouseButton1Click:Connect(function()
                    local parent = dir:match("^(.*)/[^/]+$") or ""
                    browse(parent)
                end)
            end
            if not fs.listfiles then return end
            local ok, items = pcall(fs.listfiles, dir)
            if not ok or type(items) ~= "table" then return end
            for _, item in ipairs(items) do
                local norm = tostring(item):gsub("\\", "/")
                local isDir = fs.isfolder and fs.isfolder(item)
                local row = Instance.new("TextButton")
                row.Size = UDim2.new(1, 0, 0, 28)
                row.BackgroundColor3 = theme.surface
                row.Font = Enum.Font.Gotham
                row.TextSize = 11
                row.TextColor3 = isDir and theme.accent or theme.text
                row.TextXAlignment = Enum.TextXAlignment.Left
                row.TextTruncate = Enum.TextTruncate.AtEnd
                row.Text = (isDir and "  [DIR] " or "  ") .. norm
                row.ZIndex = 123
                row.Parent = listScroll
                corner(row, 6)
                row.MouseButton1Click:Connect(function()
                    if isDir then browse(norm) else attachFile(norm) end
                end)
            end
        end
        browse("")
    end

    --// Pokemon-Style Provider Card
    local function buildProviderCard(parent, provider, theme)
        local accent = hexToColor(provider.accentHex or "#6366F1")
        local isCustom = not provider.isDefault
        local isEdit = isCustom and (State.customEditModes[provider.id] == true)
        local isActive = (State.config.activeProviderId == provider.id)

        local card = Instance.new("Frame")
        card.Size = UDim2.fromOffset(248, 376)
        card.BackgroundColor3 = theme.surface
        card.BackgroundTransparency = theme.surfaceAlpha or 0.22
        card.Parent = parent
        corner(card, 14)
        stroke(card, isActive and accent or theme.border, isActive and 2.2 or 1.2, isActive and 0.1 or (theme.borderAlpha or 0.85))

        local header = Instance.new("Frame")
        header.Size = UDim2.new(1, -12, 0, 62)
        header.Position = UDim2.fromOffset(6, 6)
        header.BackgroundColor3 = accent
        header.Parent = card
        corner(header, 10)
        local grad = Instance.new("UIGradient")
        grad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, accent),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(18, 20, 28)),
        })
        grad.Rotation = 35
        grad.Parent = header

        local badge = Instance.new("TextLabel")
        badge.Position = UDim2.fromOffset(10, 8)
        badge.Size = UDim2.fromOffset(82, 16)
        badge.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        badge.BackgroundTransparency = 0.45
        badge.Font = Enum.Font.GothamBold
        badge.TextSize = 9
        badge.TextColor3 = Color3.fromRGB(255, 255, 255)
        badge.Text = isCustom and (isEdit and "EDITING" or "CUSTOM") or "DEFAULT"
        badge.Parent = header
        corner(badge, 4)

        if isCustom then
            local editBtn = Instance.new("TextButton")
            editBtn.AnchorPoint = Vector2.new(1, 0)
            editBtn.Position = UDim2.new(1, -8, 0, 7)
            editBtn.Size = UDim2.fromOffset(26, 26)
            editBtn.BackgroundColor3 = isEdit and theme.danger or Color3.fromRGB(0, 0, 0)
            editBtn.BackgroundTransparency = isEdit and 0.1 or 0.45
            editBtn.Text = ""
            editBtn.Parent = header
            corner(editBtn, 6)
            local ei = IconManager:Create(editBtn, isEdit and "x" or "pencil", 13, Color3.fromRGB(255, 255, 255))
            ei.AnchorPoint = Vector2.new(0.5, 0.5)
            ei.Position = UDim2.fromScale(0.5, 0.5)
            editBtn.MouseButton1Click:Connect(function()
                State.customEditModes[provider.id] = not isEdit
                saveConfig()
                renderSettingsContent()
            end)
        else
            local lockFrame = Instance.new("Frame")
            lockFrame.AnchorPoint = Vector2.new(1, 0)
            lockFrame.Position = UDim2.new(1, -8, 0, 7)
            lockFrame.Size = UDim2.fromOffset(24, 24)
            lockFrame.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
            lockFrame.BackgroundTransparency = 0.55
            lockFrame.Parent = header
            corner(lockFrame, 6)
            local li = IconManager:Create(lockFrame, "lock", 12, Color3.fromRGB(220, 224, 232))
            li.AnchorPoint = Vector2.new(0.5, 0.5)
            li.Position = UDim2.fromScale(0.5, 0.5)
        end

        if isEdit then
            local nb = Instance.new("TextBox")
            nb.Position = UDim2.fromOffset(10, 29)
            nb.Size = UDim2.new(1, -48, 0, 24)
            nb.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
            nb.BackgroundTransparency = 0.4
            nb.Font = Enum.Font.GothamBold
            nb.TextSize = 13
            nb.TextColor3 = Color3.fromRGB(255, 255, 255)
            nb.ClearTextOnFocus = false
            nb.Text = provider.name
            nb.Parent = header
            corner(nb, 5)
            padding(nb, 6, 6, 0, 0)
            nb.FocusLost:Connect(function()
                if nb.Text ~= "" then provider.name = nb.Text; saveConfig() end
            end)
        else
            local nl = Instance.new("TextLabel")
            nl.Position = UDim2.fromOffset(10, 29)
            nl.Size = UDim2.new(1, -20, 0, 24)
            nl.BackgroundTransparency = 1
            nl.Font = Enum.Font.GothamBold
            nl.TextSize = 15
            nl.TextColor3 = Color3.fromRGB(255, 255, 255)
            nl.TextXAlignment = Enum.TextXAlignment.Left
            nl.TextTruncate = Enum.TextTruncate.AtEnd
            nl.Text = provider.name
            nl.Parent = header
        end

        local body = Instance.new("ScrollingFrame")
        body.Position = UDim2.fromOffset(10, 74)
        body.Size = UDim2.new(1, -20, 1, -124)
        body.BackgroundTransparency = 1
        body.BorderSizePixel = 0
        body.ScrollBarThickness = 3
        body.AutomaticCanvasSize = Enum.AutomaticSize.Y
        body.CanvasSize = UDim2.new(0, 0, 0, 0)
        body.Parent = card
        listLayout(body, Enum.FillDirection.Vertical, 7)

        -- Base URL
        local urlLbl = Instance.new("TextLabel")
        urlLbl.Size = UDim2.new(1, 0, 0, 13)
        urlLbl.BackgroundTransparency = 1
        urlLbl.Font = Enum.Font.GothamMedium
        urlLbl.TextSize = 10
        urlLbl.TextColor3 = theme.muted
        urlLbl.TextXAlignment = Enum.TextXAlignment.Left
        urlLbl.Text = isEdit and "BASE URL" or "BASE URL (LOCKED)"
        urlLbl.Parent = body

        if isEdit then
            local ub = Instance.new("TextBox")
            ub.Size = UDim2.new(1, 0, 0, 26)
            ub.BackgroundColor3 = theme.surfaceAlt
            ub.Font = Enum.Font.Code
            ub.TextSize = 11
            ub.TextColor3 = theme.text
            ub.ClearTextOnFocus = false
            ub.Text = provider.baseUrl
            ub.Parent = body
            corner(ub, 5)
            padding(ub, 6, 6, 0, 0)
            ub.FocusLost:Connect(function() provider.baseUrl = ub.Text; saveConfig() end)

            createDropdown(body, "API FORMAT", Providers.API_FORMATS, provider.apiFormat, function(v)
                provider.apiFormat = v
                saveConfig()
            end, theme)
        else
            local uv = Instance.new("TextLabel")
            uv.Size = UDim2.new(1, 0, 0, 24)
            uv.BackgroundColor3 = theme.bg
            uv.Font = Enum.Font.Code
            uv.TextSize = 10
            uv.TextColor3 = theme.muted
            uv.TextXAlignment = Enum.TextXAlignment.Left
            uv.TextTruncate = Enum.TextTruncate.AtEnd
            uv.Text = "  " .. provider.baseUrl
            uv.Parent = body
            corner(uv, 5)
        end

        -- API Key (always unlocked)
        local kl = Instance.new("TextLabel")
        kl.Size = UDim2.new(1, 0, 0, 13)
        kl.BackgroundTransparency = 1
        kl.Font = Enum.Font.GothamMedium
        kl.TextSize = 10
        kl.TextColor3 = theme.muted
        kl.TextXAlignment = Enum.TextXAlignment.Left
        kl.Text = "API KEY"
        kl.Parent = body

        local kRow = Instance.new("Frame")
        kRow.Size = UDim2.new(1, 0, 0, 28)
        kRow.BackgroundColor3 = theme.surfaceAlt
        kRow.Parent = body
        corner(kRow, 6)

        local masked = true
        local kb = Instance.new("TextBox")
        kb.Size = UDim2.new(1, -28, 1, 0)
        kb.BackgroundTransparency = 1
        kb.Font = Enum.Font.Code
        kb.TextSize = 11
        kb.TextColor3 = theme.text
        kb.PlaceholderText = "Paste API key..."
        kb.ClearTextOnFocus = false
        kb.Text = (#provider.apiKey > 0) and string.rep("*", math.min(18, #provider.apiKey)) or ""
        kb.Parent = kRow
        padding(kb, 6, 4, 0, 0)
        kb.Focused:Connect(function() if masked then kb.Text = provider.apiKey end end)
        kb.FocusLost:Connect(function()
            provider.apiKey = kb.Text
            saveConfig()
            if masked and #provider.apiKey > 0 then
                kb.Text = string.rep("*", math.min(18, #provider.apiKey))
            end
        end)

        local eye = Instance.new("TextButton")
        eye.AnchorPoint = Vector2.new(1, 0.5)
        eye.Position = UDim2.new(1, -4, 0.5, 0)
        eye.Size = UDim2.fromOffset(22, 22)
        eye.BackgroundTransparency = 1
        eye.Text = ""
        eye.Parent = kRow
        local eIc = IconManager:Create(eye, "eye-off", 13, theme.muted)
        eIc.AnchorPoint = Vector2.new(0.5, 0.5)
        eIc.Position = UDim2.fromScale(0.5, 0.5)
        eye.MouseButton1Click:Connect(function()
            masked = not masked
            IconManager:SetIcon(eIc, masked and "eye-off" or "eye")
            kb.Text = masked and ((#provider.apiKey > 0) and string.rep("*", math.min(18, #provider.apiKey)) or "") or provider.apiKey
        end)

        -- Model dropdown + Auto Fetch
        local mHdr = Instance.new("Frame")
        mHdr.Size = UDim2.new(1, 0, 0, 18)
        mHdr.BackgroundTransparency = 1
        mHdr.Parent = body
        local mLbl = Instance.new("TextLabel")
        mLbl.Size = UDim2.new(0.55, 0, 1, 0)
        mLbl.BackgroundTransparency = 1
        mLbl.Font = Enum.Font.GothamMedium
        mLbl.TextSize = 10
        mLbl.TextColor3 = theme.muted
        mLbl.TextXAlignment = Enum.TextXAlignment.Left
        mLbl.Text = "MODEL SELECTION"
        mLbl.Parent = mHdr

        local fetchBtn = Instance.new("TextButton")
        fetchBtn.AnchorPoint = Vector2.new(1, 0.5)
        fetchBtn.Position = UDim2.new(1, 0, 0.5, 0)
        fetchBtn.Size = UDim2.fromOffset(80, 18)
        fetchBtn.BackgroundColor3 = theme.accentSoft
        fetchBtn.Font = Enum.Font.GothamBold
        fetchBtn.TextSize = 9
        fetchBtn.TextColor3 = theme.text
        fetchBtn.Text = "Fetch Models"
        fetchBtn.Parent = mHdr
        corner(fetchBtn, 4)

        local _, popModels, modelBtn = createDropdown(body, "", provider.models or { provider.model }, provider.model, function(v)
            provider.model = v
            saveConfig()
        end, theme)

        fetchBtn.MouseButton1Click:Connect(function()
            fetchBtn.Text = "Fetching..."
            task.spawn(function()
                local list, err = Providers.FetchModels(httpRequest, provider)
                if list then
                    provider.models = list
                    if not table.find(list, provider.model) then
                        provider.model = list[1]
                        modelBtn.Text = "  " .. tostring(provider.model)
                    end
                    popModels(list)
                    saveConfig()
                    showToast("Fetched " .. #list .. " models", theme.success)
                else
                    showToast("Fetch failed: " .. tostring(err), theme.danger)
                end
                if fetchBtn and fetchBtn.Parent then fetchBtn.Text = "Fetch Models" end
            end)
        end)

        -- Thinking Type
        createDropdown(body, "THINKING TYPE", Providers.THINKING_TYPES, provider.thinkingType or "Medium", function(v)
            provider.thinkingType = v
            saveConfig()
        end, theme)

        if isEdit then
            local del = Instance.new("TextButton")
            del.Size = UDim2.new(1, 0, 0, 26)
            del.BackgroundColor3 = theme.danger
            del.Font = Enum.Font.GothamBold
            del.TextSize = 11
            del.TextColor3 = Color3.fromRGB(255, 255, 255)
            del.Text = "Delete Custom Provider"
            del.Parent = body
            corner(del, 6)
            del.MouseButton1Click:Connect(function()
                for i, p in ipairs(State.config.providers) do
                    if p.id == provider.id then table.remove(State.config.providers, i); break end
                end
                if State.config.activeProviderId == provider.id then
                    State.config.activeProviderId = State.config.providers[1].id
                end
                saveConfig()
                renderSettingsContent()
            end)
        end

        -- Footer
        local footer = Instance.new("Frame")
        footer.AnchorPoint = Vector2.new(0, 1)
        footer.Position = UDim2.new(0, 8, 1, -8)
        footer.Size = UDim2.new(1, -16, 0, 36)
        footer.BackgroundColor3 = theme.bg
        footer.BackgroundTransparency = 0.25
        footer.Parent = card
        corner(footer, 8)
        stroke(footer, theme.border, 1, 0.86)

        local tag = Instance.new("TextLabel")
        tag.Position = UDim2.fromOffset(8, 0)
        tag.Size = UDim2.new(0.55, 0, 1, 0)
        tag.BackgroundTransparency = 1
        tag.Font = Enum.Font.GothamBold
        tag.TextSize = 9
        tag.TextColor3 = accent
        tag.TextXAlignment = Enum.TextXAlignment.Left
        tag.Text = (provider.apiFormat or "openai"):upper() .. " • " .. (provider.thinkingType or "MED"):upper()
        tag.Parent = footer

        local useBtn = Instance.new("TextButton")
        useBtn.AnchorPoint = Vector2.new(1, 0.5)
        useBtn.Position = UDim2.new(1, -6, 0.5, 0)
        useBtn.Size = UDim2.fromOffset(82, 24)
        useBtn.BackgroundColor3 = isActive and theme.success or accent
        useBtn.Font = Enum.Font.GothamBold
        useBtn.TextSize = 10
        useBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        useBtn.Text = isActive and "ACTIVE" or "SET ACTIVE"
        useBtn.Parent = footer
        corner(useBtn, 6)
        useBtn.MouseButton1Click:Connect(function()
            State.config.activeProviderId = provider.id
            saveConfig()
            renderSettingsContent()
        end)
    end

    local function buildAddProviderCard(parent, theme)
        local card = Instance.new("TextButton")
        card.Size = UDim2.fromOffset(248, 376)
        card.BackgroundColor3 = theme.surface
        card.BackgroundTransparency = theme.surfaceAlpha or 0.25
        card.Text = ""
        card.Parent = parent
        corner(card, 14)
        stroke(card, theme.border, 1.4, theme.borderAlpha or 0.82)

        local plus = Instance.new("TextLabel")
        plus.AnchorPoint = Vector2.new(0.5, 0.5)
        plus.Position = UDim2.new(0.5, 0, 0.5, -14)
        plus.Size = UDim2.fromOffset(80, 74)
        plus.BackgroundTransparency = 1
        plus.Font = Enum.Font.GothamLight
        plus.TextSize = 68
        plus.TextColor3 = theme.muted
        plus.Text = "+"
        plus.Parent = card

        local lbl = Instance.new("TextLabel")
        lbl.AnchorPoint = Vector2.new(0.5, 0.5)
        lbl.Position = UDim2.new(0.5, 0, 0.5, 34)
        lbl.Size = UDim2.new(1, -24, 0, 22)
        lbl.BackgroundTransparency = 1
        lbl.Font = Enum.Font.GothamMedium
        lbl.TextSize = 12
        lbl.TextColor3 = theme.muted
        lbl.Text = "Add Custom Provider"
        lbl.Parent = card

        card.MouseButton1Click:Connect(function()
            local id = "custom_" .. tostring(os.time()) .. "_" .. tostring(math.random(10, 99))
            table.insert(State.config.providers, {
                id = id,
                name = "Custom Provider",
                baseUrl = "https://openrouter.ai/api/v1",
                apiFormat = "openai",
                apiKey = "",
                model = "openai/gpt-4o-mini",
                models = { "openai/gpt-4o-mini", "anthropic/claude-3.5-sonnet" },
                thinkingType = "Medium",
                isDefault = false,
                badge = "CUSTOM",
                accentHex = "#8B5CF6",
            })
            State.customEditModes[id] = true
            saveConfig()
            renderSettingsContent()
        end)
    end

    --// Chat Rendering
    renderChat = function()
        if not ChatScroll then return end
        local theme = getTheme()
        for _, ch in ipairs(ChatScroll:GetChildren()) do
            if ch:IsA("Frame") then ch:Destroy() end
        end
        local chat = getActiveChat()
        if #chat.messages == 0 then
            local empty = Instance.new("Frame")
            empty.Size = UDim2.new(1, 0, 0, 190)
            empty.BackgroundTransparency = 1
            empty.Parent = ChatScroll
            local l = listLayout(empty, Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center)
            l.VerticalAlignment = Enum.VerticalAlignment.Center
            IconManager:Create(empty, "sparkles", 32, theme.accent)
            local t = Instance.new("TextLabel")
            t.Size = UDim2.new(1, 0, 0, 26)
            t.BackgroundTransparency = 1
            t.Font = Enum.Font.GothamBold
            t.TextSize = 18
            t.TextColor3 = theme.text
            t.Text = "How can I help today?"
            t.Parent = empty
            local s = Instance.new("TextLabel")
            s.Size = UDim2.new(1, -40, 0, 20)
            s.BackgroundTransparency = 1
            s.Font = Enum.Font.Gotham
            s.TextSize = 12
            s.TextColor3 = theme.muted
            s.Text = #Tools.Loaded .. " JSON tools ready • DuckDuckGo • Roblox Docs • Virtual Mouse"
            s.Parent = empty
            return
        end

        for _, msg in ipairs(chat.messages) do
            local isUser = msg.role == "user"
            local isTool = msg.role == "tool"
            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, 0, 0, 0)
            row.AutomaticSize = Enum.AutomaticSize.Y
            row.BackgroundTransparency = 1
            row.Parent = ChatScroll

            if isTool then
                local card = Instance.new("Frame")
                card.Size = UDim2.new(1, -10, 0, 0)
                card.AutomaticSize = Enum.AutomaticSize.Y
                card.BackgroundColor3 = theme.surface
                card.BackgroundTransparency = 0.25
                card.Parent = row
                corner(card, 10)
                stroke(card, theme.border, 1, 0.85)
                padding(card, 10, 10, 8, 8)
                listLayout(card, Enum.FillDirection.Vertical, 4)

                local hdr = Instance.new("TextLabel")
                hdr.Size = UDim2.new(1, 0, 0, 15)
                hdr.BackgroundTransparency = 1
                hdr.Font = Enum.Font.GothamBold
                hdr.TextSize = 10
                hdr.TextColor3 = theme.accent
                hdr.TextXAlignment = Enum.TextXAlignment.Left
                hdr.Text = "TOOL • " .. tostring(msg.toolName)
                hdr.Parent = card

                local body = Instance.new("TextLabel")
                body.Size = UDim2.new(1, 0, 0, 0)
                body.AutomaticSize = Enum.AutomaticSize.Y
                body.BackgroundTransparency = 1
                body.Font = Enum.Font.Code
                body.TextSize = 11
                body.TextColor3 = theme.muted
                body.TextWrapped = true
                body.TextXAlignment = Enum.TextXAlignment.Left
                local raw = HttpService:JSONEncode(msg.result or {})
                body.Text = (#raw > 600) and (raw:sub(1, 600) .. " ...") or raw
                body.Parent = card
            else
                local bubble = Instance.new("Frame")
                bubble.Size = isUser and UDim2.new(0.84, 0, 0, 0) or UDim2.new(1, -8, 0, 0)
                bubble.AutomaticSize = Enum.AutomaticSize.Y
                bubble.AnchorPoint = isUser and Vector2.new(1, 0) or Vector2.new(0, 0)
                bubble.Position = isUser and UDim2.new(1, -6, 0, 0) or UDim2.new(0, 0, 0, 0)
                bubble.BackgroundColor3 = isUser and theme.userBubble or theme.surface
                bubble.BackgroundTransparency = isUser and 0.15 or 0.45
                bubble.Parent = row
                corner(bubble, 12)
                stroke(bubble, theme.border, 1, isUser and 0.78 or 0.88)
                padding(bubble, 12, 12, 9, 9)
                listLayout(bubble, Enum.FillDirection.Vertical, 5)

                if not isUser then
                    local rh = Instance.new("Frame")
                    rh.Size = UDim2.new(1, 0, 0, 16)
                    rh.BackgroundTransparency = 1
                    rh.Parent = bubble
                    local rl = listLayout(rh, Enum.FillDirection.Horizontal, 6)
                    rl.VerticalAlignment = Enum.VerticalAlignment.Center
                    IconManager:Create(rh, "sparkles", 12, theme.accent)
                    local nm = Instance.new("TextLabel")
                    nm.AutomaticSize = Enum.AutomaticSize.X
                    nm.Size = UDim2.new(0, 0, 1, 0)
                    nm.BackgroundTransparency = 1
                    nm.Font = Enum.Font.GothamBold
                    nm.TextSize = 11
                    nm.TextColor3 = theme.text
                    nm.Text = msg.agentLabel or "OpenCode AI"
                    nm.Parent = rh
                end

                if msg.thinking and msg.thinking ~= "" then
                    local th = Instance.new("TextLabel")
                    th.Size = UDim2.new(1, 0, 0, 0)
                    th.AutomaticSize = Enum.AutomaticSize.Y
                    th.BackgroundColor3 = theme.bg
                    th.BackgroundTransparency = 0.35
                    th.Font = Enum.Font.Gotham
                    th.TextSize = 11
                    th.TextColor3 = theme.muted
                    th.TextWrapped = true
                    th.TextXAlignment = Enum.TextXAlignment.Left
                    th.Text = "Thinking: " .. msg.thinking
                    th.Parent = bubble
                    corner(th, 6)
                    padding(th, 8, 8, 5, 5)
                end

                if msg.content and msg.content ~= "" then
                    local tx = Instance.new("TextLabel")
                    tx.Size = UDim2.new(1, 0, 0, 0)
                    tx.AutomaticSize = Enum.AutomaticSize.Y
                    tx.BackgroundTransparency = 1
                    tx.Font = Enum.Font.Gotham
                    tx.TextSize = 13
                    tx.TextColor3 = theme.text
                    tx.TextWrapped = true
                    tx.TextXAlignment = Enum.TextXAlignment.Left
                    tx.Text = tostring(msg.content)
                    tx.Parent = bubble
                end
            end
        end

        task.defer(function()
            if ChatScroll and ChatScroll.Parent then
                ChatScroll.CanvasPosition = Vector2.new(0, ChatScroll.AbsoluteCanvasSize.Y)
            end
        end)
    end

    renderSidebar = function()
        if not SidebarList then return end
        local theme = getTheme()
        for _, ch in ipairs(SidebarList:GetChildren()) do
            if ch:IsA("TextButton") then ch:Destroy() end
        end
        for _, chat in ipairs(State.chats) do
            local sel = (not State.inSettings) and (chat.id == State.activeChatId)
            local btn = Instance.new("TextButton")
            btn.Size = UDim2.new(1, 0, 0, 32)
            btn.BackgroundColor3 = sel and theme.surfaceAlt or theme.sidebar
            btn.BackgroundTransparency = sel and 0.25 or 1
            btn.Font = Enum.Font.Gotham
            btn.TextSize = 12
            btn.TextColor3 = sel and theme.text or theme.muted
            btn.TextXAlignment = Enum.TextXAlignment.Left
            btn.TextTruncate = Enum.TextTruncate.AtEnd
            btn.Text = "  " .. tostring(chat.title)
            btn.Parent = SidebarList
            corner(btn, 7)
            btn.MouseButton1Click:Connect(function()
                State.activeChatId = chat.id
                State.inSettings = false
                rebuildUI()
            end)
        end
    end

    --// Send Message + Single / Multi-Agent Collaboration Loop
    local function getActiveToolSchemas()
        if not State.config.toolsEnabled then return {} end
        local out = {}
        for _, t in ipairs(Tools.Loaded) do
            if not State.config.disabledTools[t.name] then table.insert(out, t) end
        end
        return out
    end

    local function runAgentLoop(provider, modelOverride, messages, tools, agentLabel)
        local maxSteps = tonumber(State.config.maxToolSteps) or 8
        local lastText = ""
        for _ = 1, maxSteps do
            if State.stopRequested then break end
            local res, err = Providers.CallLLM(httpRequest, provider, modelOverride, State.config, messages, tools)
            if err then
                table.insert(messages, { role = "assistant", content = "Error: " .. tostring(err), agentLabel = agentLabel })
                renderChat()
                return "Error: " .. tostring(err)
            end
            lastText = res.text or ""
            table.insert(messages, {
                role = "assistant",
                content = res.text,
                thinking = res.thinking,
                toolCalls = res.toolCalls,
                agentLabel = agentLabel,
            })
            renderChat()
            if not res.toolCalls or #res.toolCalls == 0 then break end
            for _, tc in ipairs(res.toolCalls) do
                if State.stopRequested then break end
                local out = Tools:Execute(tc.name, tc.args)
                table.insert(messages, { role = "tool", toolCallId = tc.id, toolName = tc.name, result = out })
                renderChat()
            end
        end
        return lastText
    end

    local function sendUserMessage(rawText)
        if State.isBusy or rawText:gsub("%s+", "") == "" then return end
        local fullText = rawText
        if #State.attachments > 0 then
            local parts = { rawText, "\n\n--- ATTACHED FILES ---" }
            for _, att in ipairs(State.attachments) do
                table.insert(parts, "\n[File: " .. att.name .. "]\n" .. att.content)
            end
            fullText = table.concat(parts, "\n")
            table.clear(State.attachments)
        end

        local chat = getActiveChat()
        if #chat.messages == 0 then chat.title = rawText:sub(1, 30) end
        table.insert(chat.messages, { role = "user", content = fullText })
        saveChat(chat)
        renderSidebar()
        renderChat()

        State.isBusy = true
        State.stopRequested = false
        if SendIcon then IconManager:SetIcon(SendIcon, "square") end

        task.spawn(function()
            local tools = getActiveToolSchemas()
            if State.config.multiAgentEnabled then
                local pA = getProvider(State.config.subAgentAProviderId)
                local pB = getProvider(State.config.subAgentBProviderId)
                local draft = runAgentLoop(pA, State.config.subAgentAModel, chat.messages, tools, "Agent A • " .. pA.name)
                if not State.stopRequested and pB then
                    table.insert(chat.messages, {
                        role = "user",
                        content = "Review, improve, and verify Agent A's response above. Produce the final polished answer:\n\n" .. tostring(draft),
                    })
                    runAgentLoop(pB, State.config.subAgentBModel, chat.messages, tools, "Agent B (Final) • " .. pB.name)
                end
            else
                local prov = getProvider(State.config.activeProviderId)
                runAgentLoop(prov, nil, chat.messages, tools, prov.name .. " • " .. prov.model)
            end
            saveChat(chat)
            State.isBusy = false
            State.stopRequested = false
            if SendIcon then IconManager:SetIcon(SendIcon, "send") end
        end)
    end

    --// Settings View
    renderSettingsContent = function()
        if not SettingsContainer then return end
        local theme = getTheme()
        for _, ch in ipairs(SettingsContainer:GetChildren()) do ch:Destroy() end

        local tabBar = Instance.new("Frame")
        tabBar.Size = UDim2.new(1, 0, 0, 34)
        tabBar.BackgroundTransparency = 1
        tabBar.Parent = SettingsContainer
        local tl = listLayout(tabBar, Enum.FillDirection.Horizontal, 6)
        tl.VerticalAlignment = Enum.VerticalAlignment.Center

        for _, tName in ipairs({ "Providers", "Multi-Agent", "Presets", "Configuration", "Themes", "Tools (.json)" }) do
            local active = (State.activeSettingsTab == tName)
            createPill(
                tabBar,
                tName,
                nil,
                active and theme.accent or theme.surfaceAlt,
                active and Color3.fromRGB(255, 255, 255) or theme.text,
                30,
                function()
                    State.activeSettingsTab = tName
                    renderSettingsContent()
                end
            )
        end

        local scroll = Instance.new("ScrollingFrame")
        scroll.Position = UDim2.fromOffset(0, 42)
        scroll.Size = UDim2.new(1, 0, 1, -42)
        scroll.BackgroundTransparency = 1
        scroll.BorderSizePixel = 0
        scroll.ScrollBarThickness = 5
        scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
        scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
        scroll.Parent = SettingsContainer

        local tab = State.activeSettingsTab
        if tab == "Providers" then
            padding(scroll, 4, 4, 4, 12)
            local grid = Instance.new("UIGridLayout")
            grid.CellSize = UDim2.fromOffset(248, 376)
            grid.CellPadding = UDim2.fromOffset(12, 12)
            grid.Parent = scroll
            for _, p in ipairs(State.config.providers) do buildProviderCard(scroll, p, theme) end
            buildAddProviderCard(scroll, theme)

        elseif tab == "Multi-Agent" then
            padding(scroll, 4, 10, 4, 12)
            listLayout(scroll, Enum.FillDirection.Vertical, 10)
            local toggleBtn = Instance.new("TextButton")
            toggleBtn.Size = UDim2.new(1, 0, 0, 42)
            toggleBtn.BackgroundColor3 = State.config.multiAgentEnabled and theme.success or theme.surfaceAlt
            toggleBtn.Font = Enum.Font.GothamBold
            toggleBtn.TextSize = 13
            toggleBtn.TextColor3 = State.config.multiAgentEnabled and Color3.fromRGB(255, 255, 255) or theme.text
            toggleBtn.Text = State.config.multiAgentEnabled and "Multi-Agent Orchestration: ON (Click to Disable)" or "Multi-Agent Orchestration: OFF (Click to Enable)"
            toggleBtn.Parent = scroll
            corner(toggleBtn, 10)
            toggleBtn.MouseButton1Click:Connect(function()
                if State.config.multiAgentEnabled then
                    State.config.multiAgentEnabled = false
                    saveConfig()
                    renderSettingsContent()
                else
                    showMultiAgentWarning(function()
                        State.config.multiAgentEnabled = true
                        saveConfig()
                        renderSettingsContent()
                        showToast("Multi-Agent mode enabled!", theme.success)
                    end)
                end
            end)

            local provNames = {}
            for _, p in ipairs(State.config.providers) do table.insert(provNames, p.name) end
            createDropdown(scroll, "AGENT A (PRIMARY / DRAFT) PROVIDER", provNames, getProvider(State.config.subAgentAProviderId).name, function(sel)
                for _, p in ipairs(State.config.providers) do
                    if p.name == sel then State.config.subAgentAProviderId = p.id; saveConfig(); break end
                end
            end, theme)
            createDropdown(scroll, "AGENT B (REVIEWER / FINAL) PROVIDER", provNames, getProvider(State.config.subAgentBProviderId).name, function(sel)
                for _, p in ipairs(State.config.providers) do
                    if p.name == sel then State.config.subAgentBProviderId = p.id; saveConfig(); break end
                end
            end, theme)

        elseif tab == "Presets" then
            padding(scroll, 4, 10, 4, 12)
            listLayout(scroll, Enum.FillDirection.Vertical, 8)
            for _, pr in ipairs(State.config.presets) do
                local active = (State.config.activePresetId == pr.id)
                local c = Instance.new("Frame")
                c.Size = UDim2.new(1, 0, 0, 72)
                c.BackgroundColor3 = theme.surface
                c.BackgroundTransparency = theme.surfaceAlpha or 0.22
                c.Parent = scroll
                corner(c, 10)
                stroke(c, active and theme.accent or theme.border, active and 1.8 or 1, active and 0.2 or 0.85)
                padding(c, 12, 12, 10, 10)

                local t = Instance.new("TextLabel")
                t.Size = UDim2.new(0.7, 0, 0, 18)
                t.BackgroundTransparency = 1
                t.Font = Enum.Font.GothamBold
                t.TextSize = 13
                t.TextColor3 = theme.text
                t.TextXAlignment = Enum.TextXAlignment.Left
                t.Text = pr.name
                t.Parent = c

                local d = Instance.new("TextLabel")
                d.Position = UDim2.fromOffset(0, 22)
                d.Size = UDim2.new(0.74, 0, 0, 28)
                d.BackgroundTransparency = 1
                d.Font = Enum.Font.Gotham
                d.TextSize = 11
                d.TextColor3 = theme.muted
                d.TextWrapped = true
                d.TextXAlignment = Enum.TextXAlignment.Left
                d.Text = pr.description or ""
                d.Parent = c

                local ap = Instance.new("TextButton")
                ap.AnchorPoint = Vector2.new(1, 0.5)
                ap.Position = UDim2.new(1, 0, 0.5, 0)
                ap.Size = UDim2.fromOffset(92, 30)
                ap.BackgroundColor3 = active and theme.success or theme.accent
                ap.Font = Enum.Font.GothamBold
                ap.TextSize = 11
                ap.TextColor3 = Color3.fromRGB(255, 255, 255)
                ap.Text = active and "Applied" or "Apply"
                ap.Parent = c
                corner(ap, 7)
                ap.MouseButton1Click:Connect(function()
                    State.config.activePresetId = pr.id
                    State.config.systemPrompt = pr.systemPrompt
                    State.config.temperature = pr.temperature
                    State.config.maxTokens = pr.maxTokens
                    State.config.toolsEnabled = pr.toolsEnabled
                    saveConfig()
                    renderSettingsContent()
                    showToast("Applied preset: " .. pr.name, theme.success)
                end)
            end

        elseif tab == "Configuration" then
            padding(scroll, 4, 10, 4, 12)
            listLayout(scroll, Enum.FillDirection.Vertical, 10)
            local function field(title, val, h, onSave)
                local wrap = Instance.new("Frame")
                wrap.Size = UDim2.new(1, 0, 0, h + 18)
                wrap.BackgroundTransparency = 1
                wrap.Parent = scroll
                local lbl = Instance.new("TextLabel")
                lbl.Size = UDim2.new(1, 0, 0, 14)
                lbl.BackgroundTransparency = 1
                lbl.Font = Enum.Font.GothamBold
                lbl.TextSize = 10
                lbl.TextColor3 = theme.muted
                lbl.TextXAlignment = Enum.TextXAlignment.Left
                lbl.Text = title
                lbl.Parent = wrap
                local tb = Instance.new("TextBox")
                tb.Position = UDim2.fromOffset(0, 16)
                tb.Size = UDim2.new(1, 0, 0, h)
                tb.BackgroundColor3 = theme.surface
                tb.BackgroundTransparency = 0.2
                tb.Font = Enum.Font.Gotham
                tb.TextSize = 12
                tb.TextColor3 = theme.text
                tb.TextWrapped = true
                tb.MultiLine = h > 40
                tb.TextXAlignment = Enum.TextXAlignment.Left
                tb.ClearTextOnFocus = false
                tb.Text = tostring(val)
                tb.Parent = wrap
                corner(tb, 8)
                stroke(tb, theme.border, 1, 0.85)
                padding(tb, 10, 10, 6, 6)
                tb.FocusLost:Connect(function() onSave(tb.Text); saveConfig() end)
            end
            field("SYSTEM PROMPT", State.config.systemPrompt, 80, function(v) State.config.systemPrompt = v end)
            field("TEMPERATURE", State.config.temperature, 32, function(v) State.config.temperature = tonumber(v) or 0.7 end)
            field("MAX TOKENS", State.config.maxTokens, 32, function(v) State.config.maxTokens = tonumber(v) or 2048 end)
            field("MAX TOOL STEPS", State.config.maxToolSteps, 32, function(v) State.config.maxToolSteps = tonumber(v) or 8 end)

            local optBtn = Instance.new("TextButton")
            optBtn.Size = UDim2.new(1, 0, 0, 38)
            optBtn.BackgroundColor3 = theme.accentSoft
            optBtn.Font = Enum.Font.GothamBold
            optBtn.TextSize = 12
            optBtn.TextColor3 = theme.text
            optBtn.Text = "Clean Up & Optimize Memory (Remove Unused Refs)"
            optBtn.Parent = scroll
            corner(optBtn, 8)
            optBtn.MouseButton1Click:Connect(function()
                local s = Cleanup:Optimize(IconManager, State.chats, 80)
                showToast("Cleaned: " .. s.connectionsCleared .. " conns, " .. s.tweensCleared .. " tweens, " .. s.cachesPruned .. " refs", theme.success)
            end)

        elseif tab == "Themes" then
            padding(scroll, 4, 10, 4, 12)
            listLayout(scroll, Enum.FillDirection.Vertical, 12)
            local h1 = Instance.new("TextLabel")
            h1.Size = UDim2.new(1, 0, 0, 18)
            h1.BackgroundTransparency = 1
            h1.Font = Enum.Font.GothamBold
            h1.TextSize = 12
            h1.TextColor3 = theme.text
            h1.TextXAlignment = Enum.TextXAlignment.Left
            h1.Text = "Glass Theme (" .. #Themes.Order .. " Built-In)"
            h1.Parent = scroll

            local tGrid = Instance.new("Frame")
            tGrid.Size = UDim2.new(1, 0, 0, 146)
            tGrid.BackgroundTransparency = 1
            tGrid.Parent = scroll
            local gl = Instance.new("UIGridLayout")
            gl.CellSize = UDim2.fromOffset(156, 38)
            gl.CellPadding = UDim2.fromOffset(8, 8)
            gl.Parent = tGrid
            for _, tName in ipairs(Themes.Order) do
                local pal = Themes.Get(tName)
                local act = (State.config.theme == tName)
                local b = Instance.new("TextButton")
                b.BackgroundColor3 = pal.surface
                b.Font = Enum.Font.GothamMedium
                b.TextSize = 12
                b.TextColor3 = pal.text
                b.Text = tName
                b.Parent = tGrid
                corner(b, 8)
                stroke(b, act and pal.accent or pal.border, act and 2 or 1, act and 0.1 or 0.7)
                b.MouseButton1Click:Connect(function()
                    State.config.theme = tName
                    saveConfig()
                    rebuildUI()
                end)
            end

            local h2 = Instance.new("TextLabel")
            h2.Size = UDim2.new(1, 0, 0, 18)
            h2.BackgroundTransparency = 1
            h2.Font = Enum.Font.GothamBold
            h2.TextSize = 12
            h2.TextColor3 = theme.text
            h2.TextXAlignment = Enum.TextXAlignment.Left
            h2.Text = "WindUI Icon Pack (No Fallbacks)"
            h2.Parent = scroll

            local iGrid = Instance.new("Frame")
            iGrid.Size = UDim2.new(1, 0, 0, 88)
            iGrid.BackgroundTransparency = 1
            iGrid.Parent = scroll
            local igl = Instance.new("UIGridLayout")
            igl.CellSize = UDim2.fromOffset(120, 36)
            igl.CellPadding = UDim2.fromOffset(8, 8)
            igl.Parent = iGrid
            for _, pack in ipairs({ "lucide", "gravity", "geist", "solar", "craft", "sfsymbols" }) do
                local act = (State.config.iconPack == pack)
                local b = Instance.new("TextButton")
                b.BackgroundColor3 = act and theme.accent or theme.surface
                b.Font = Enum.Font.GothamBold
                b.TextSize = 11
                b.TextColor3 = act and Color3.fromRGB(255, 255, 255) or theme.text
                b.Text = pack:upper()
                b.Parent = iGrid
                corner(b, 8)
                b.MouseButton1Click:Connect(function()
                    State.config.iconPack = pack
                    IconManager:SetPack(pack)
                    saveConfig()
                    renderSettingsContent()
                    showToast("Icon pack: " .. pack, theme.accent)
                end)
            end

        elseif tab == "Tools (.json)" then
            padding(scroll, 4, 10, 4, 12)
            listLayout(scroll, Enum.FillDirection.Vertical, 7)
            local top = Instance.new("Frame")
            top.Size = UDim2.new(1, 0, 0, 32)
            top.BackgroundTransparency = 1
            top.Parent = scroll
            listLayout(top, Enum.FillDirection.Horizontal, 8)
            createPill(top, "Reload .json Tools", "refresh-cw", theme.accentSoft, theme.text, 28, function()
                Tools:LoadFromDisk()
                renderSettingsContent()
                showToast("Loaded " .. #Tools.Loaded .. " JSON tools", theme.success)
            end)
            createPill(top, State.config.toolsEnabled and "Tools: ON" or "Tools: OFF", "zap", State.config.toolsEnabled and theme.success or theme.danger, Color3.fromRGB(255, 255, 255), 28, function()
                State.config.toolsEnabled = not State.config.toolsEnabled
                saveConfig()
                renderSettingsContent()
            end)

            for _, t in ipairs(Tools.Loaded) do
                local en = not State.config.disabledTools[t.name]
                local row = Instance.new("Frame")
                row.Size = UDim2.new(1, 0, 0, 50)
                row.BackgroundColor3 = theme.surface
                row.BackgroundTransparency = 0.22
                row.Parent = scroll
                corner(row, 8)
                stroke(row, theme.border, 1, 0.85)
                padding(row, 10, 10, 7, 7)

                local nm = Instance.new("TextLabel")
                nm.Size = UDim2.new(0.75, 0, 0, 16)
                nm.BackgroundTransparency = 1
                nm.Font = Enum.Font.Code
                nm.TextSize = 11
                nm.TextColor3 = theme.text
                nm.TextXAlignment = Enum.TextXAlignment.Left
                nm.Text = t.name .. "  [" .. tostring(t.category or "custom"):upper() .. "]"
                nm.Parent = row

                local ds = Instance.new("TextLabel")
                ds.Position = UDim2.fromOffset(0, 18)
                ds.Size = UDim2.new(0.78, 0, 0, 18)
                ds.BackgroundTransparency = 1
                ds.Font = Enum.Font.Gotham
                ds.TextSize = 10
                ds.TextColor3 = theme.muted
                ds.TextTruncate = Enum.TextTruncate.AtEnd
                ds.TextXAlignment = Enum.TextXAlignment.Left
                ds.Text = t.description or ""
                ds.Parent = row

                local tg = Instance.new("TextButton")
                tg.AnchorPoint = Vector2.new(1, 0.5)
                tg.Position = UDim2.new(1, 0, 0.5, 0)
                tg.Size = UDim2.fromOffset(58, 24)
                tg.BackgroundColor3 = en and theme.success or theme.surfaceAlt
                tg.Font = Enum.Font.GothamBold
                tg.TextSize = 10
                tg.TextColor3 = en and Color3.fromRGB(255, 255, 255) or theme.muted
                tg.Text = en and "ON" or "OFF"
                tg.Parent = row
                corner(tg, 6)
                tg.MouseButton1Click:Connect(function()
                    State.config.disabledTools[t.name] = en and true or nil
                    saveConfig()
                    renderSettingsContent()
                end)
            end
        end
    end

    --// Main Glass Window Builder
    rebuildUI = function()
        local oldPos = MainFrame and MainFrame.Position or UDim2.new(0.5, -460, 0.5, -285)
        if MainFrame then MainFrame:Destroy() end
        Cleanup:Optimize(IconManager, nil, nil)
        IconManager:ClearRefs()

        local theme = getTheme()

        MainFrame = Instance.new("Frame")
        MainFrame.Name = "GlassWindow"
        MainFrame.Size = UDim2.fromOffset(920, 570)
        MainFrame.Position = oldPos
        MainFrame.BackgroundColor3 = theme.bg
        MainFrame.BackgroundTransparency = theme.bgAlpha or 0.14
        MainFrame.BorderSizePixel = 0
        MainFrame.Parent = ScreenGui
        corner(MainFrame, 16)
        stroke(MainFrame, theme.border, 1.2, theme.borderAlpha or 0.85)
        addGlassSheen(MainFrame, theme)

        -- Sidebar
        local sidebar = Instance.new("Frame")
        sidebar.Size = UDim2.new(0, 214, 1, 0)
        sidebar.BackgroundColor3 = theme.sidebar
        sidebar.BackgroundTransparency = theme.sidebarAlpha or 0.18
        sidebar.BorderSizePixel = 0
        sidebar.Parent = MainFrame
        corner(sidebar, 16)

        local brand = Instance.new("Frame")
        brand.Size = UDim2.new(1, 0, 0, 48)
        brand.BackgroundTransparency = 1
        brand.Parent = sidebar
        makeDraggable(MainFrame, brand)
        local brRow = Instance.new("Frame")
        brRow.Position = UDim2.fromOffset(14, 0)
        brRow.Size = UDim2.new(1, -20, 1, 0)
        brRow.BackgroundTransparency = 1
        brRow.Parent = brand
        local brl = listLayout(brRow, Enum.FillDirection.Horizontal, 8)
        brl.VerticalAlignment = Enum.VerticalAlignment.Center
        IconManager:Create(brRow, "sparkles", 18, theme.accent)
        local bLbl = Instance.new("TextLabel")
        bLbl.AutomaticSize = Enum.AutomaticSize.X
        bLbl.Size = UDim2.new(0, 0, 1, 0)
        bLbl.BackgroundTransparency = 1
        bLbl.Font = Enum.Font.GothamBold
        bLbl.TextSize = 14
        bLbl.TextColor3 = theme.text
        bLbl.Text = "OpenCode AI"
        bLbl.Parent = brRow

        local newBtn = Instance.new("TextButton")
        newBtn.Position = UDim2.fromOffset(10, 52)
        newBtn.Size = UDim2.new(1, -20, 0, 34)
        newBtn.BackgroundColor3 = theme.surfaceAlt
        newBtn.BackgroundTransparency = 0.25
        newBtn.Font = Enum.Font.GothamMedium
        newBtn.TextSize = 12
        newBtn.TextColor3 = theme.text
        newBtn.Text = "+  New Chat"
        newBtn.Parent = sidebar
        corner(newBtn, 9)
        stroke(newBtn, theme.border, 1, 0.85)
        newBtn.MouseButton1Click:Connect(function()
            newChat("New Chat")
            State.inSettings = false
            rebuildUI()
        end)

        SidebarList = Instance.new("ScrollingFrame")
        SidebarList.Position = UDim2.fromOffset(10, 96)
        SidebarList.Size = UDim2.new(1, -20, 1, -158)
        SidebarList.BackgroundTransparency = 1
        SidebarList.BorderSizePixel = 0
        SidebarList.ScrollBarThickness = 3
        SidebarList.AutomaticCanvasSize = Enum.AutomaticSize.Y
        SidebarList.CanvasSize = UDim2.new(0, 0, 0, 0)
        SidebarList.Parent = sidebar
        listLayout(SidebarList, Enum.FillDirection.Vertical, 4)

        local setBtn = Instance.new("TextButton")
        setBtn.AnchorPoint = Vector2.new(0, 1)
        setBtn.Position = UDim2.new(0, 10, 1, -12)
        setBtn.Size = UDim2.new(1, -20, 0, 38)
        setBtn.BackgroundColor3 = State.inSettings and theme.accent or theme.surface
        setBtn.BackgroundTransparency = State.inSettings and 0.1 or 0.25
        setBtn.Font = Enum.Font.GothamMedium
        setBtn.TextSize = 12
        setBtn.TextColor3 = State.inSettings and Color3.fromRGB(255, 255, 255) or theme.text
        setBtn.Text = State.inSettings and "Back to Chat" or "Settings"
        setBtn.Parent = sidebar
        corner(setBtn, 9)
        stroke(setBtn, theme.border, 1, 0.85)
        setBtn.MouseButton1Click:Connect(function()
            State.inSettings = not State.inSettings
            rebuildUI()
        end)

        -- Right Main Area
        local mainArea = Instance.new("Frame")
        mainArea.Position = UDim2.fromOffset(214, 0)
        mainArea.Size = UDim2.new(1, -214, 1, 0)
        mainArea.BackgroundTransparency = 1
        mainArea.Parent = MainFrame

        local topbar = Instance.new("Frame")
        topbar.Size = UDim2.new(1, 0, 0, 48)
        topbar.BackgroundTransparency = 1
        topbar.Parent = mainArea
        makeDraggable(MainFrame, topbar)

        local title = Instance.new("TextLabel")
        title.Position = UDim2.fromOffset(16, 0)
        title.Size = UDim2.new(0.42, 0, 1, 0)
        title.BackgroundTransparency = 1
        title.Font = Enum.Font.GothamBold
        title.TextSize = 13
        title.TextColor3 = theme.text
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.TextTruncate = Enum.TextTruncate.AtEnd
        title.Text = State.inSettings and "Settings" or getActiveChat().title
        title.Parent = topbar

        local minBtn = Instance.new("TextButton")
        minBtn.AnchorPoint = Vector2.new(1, 0.5)
        minBtn.Position = UDim2.new(1, -44, 0.5, 0)
        minBtn.Size = UDim2.fromOffset(26, 26)
        minBtn.BackgroundColor3 = theme.surfaceAlt
        minBtn.BackgroundTransparency = 0.25
        minBtn.Text = ""
        minBtn.Parent = topbar
        corner(minBtn, 7)
        local mi = IconManager:Create(minBtn, "minus", 13, theme.text)
        mi.AnchorPoint = Vector2.new(0.5, 0.5)
        mi.Position = UDim2.fromScale(0.5, 0.5)
        minBtn.MouseButton1Click:Connect(function() MainFrame.Visible = false end)

        local closeBtn = Instance.new("TextButton")
        closeBtn.AnchorPoint = Vector2.new(1, 0.5)
        closeBtn.Position = UDim2.new(1, -12, 0.5, 0)
        closeBtn.Size = UDim2.fromOffset(26, 26)
        closeBtn.BackgroundColor3 = theme.danger
        closeBtn.Text = ""
        closeBtn.Parent = topbar
        corner(closeBtn, 7)
        local ci = IconManager:Create(closeBtn, "x", 13, Color3.fromRGB(255, 255, 255))
        ci.AnchorPoint = Vector2.new(0.5, 0.5)
        ci.Position = UDim2.fromScale(0.5, 0.5)
        closeBtn.MouseButton1Click:Connect(function()
            Cleanup:DestroyAll(IconManager)
        end)

        if State.inSettings then
            SettingsContainer = Instance.new("Frame")
            SettingsContainer.Position = UDim2.fromOffset(14, 56)
            SettingsContainer.Size = UDim2.new(1, -28, 1, -68)
            SettingsContainer.BackgroundTransparency = 1
            SettingsContainer.Parent = mainArea
            renderSettingsContent()
        else
            ChatScroll = Instance.new("ScrollingFrame")
            ChatScroll.Position = UDim2.fromOffset(14, 54)
            ChatScroll.Size = UDim2.new(1, -28, 1, -142)
            ChatScroll.BackgroundTransparency = 1
            ChatScroll.BorderSizePixel = 0
            ChatScroll.ScrollBarThickness = 5
            ChatScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
            ChatScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
            ChatScroll.Parent = mainArea
            listLayout(ChatScroll, Enum.FillDirection.Vertical, 10)

            -- Attached files strip
            if #State.attachments > 0 then
                AttachStrip = Instance.new("Frame")
                AttachStrip.AnchorPoint = Vector2.new(0, 1)
                AttachStrip.Position = UDim2.new(0, 16, 1, -78)
                AttachStrip.Size = UDim2.new(1, -32, 0, 22)
                AttachStrip.BackgroundTransparency = 1
                AttachStrip.Parent = mainArea
                listLayout(AttachStrip, Enum.FillDirection.Horizontal, 6)
                for i, att in ipairs(State.attachments) do
                    local chip = Instance.new("TextButton")
                    chip.Size = UDim2.fromOffset(0, 20)
                    chip.AutomaticSize = Enum.AutomaticSize.X
                    chip.BackgroundColor3 = theme.accentSoft
                    chip.Font = Enum.Font.GothamMedium
                    chip.TextSize = 10
                    chip.TextColor3 = theme.text
                    chip.Text = "  " .. att.name .. "  ×  "
                    chip.Parent = AttachStrip
                    corner(chip, 5)
                    chip.MouseButton1Click:Connect(function()
                        table.remove(State.attachments, i)
                        rebuildUI()
                    end)
                end
            end

            -- Bottom Glass Composer Bar with far-left + / Clip Attachment Button
            local comp = Instance.new("Frame")
            comp.AnchorPoint = Vector2.new(0, 1)
            comp.Position = UDim2.new(0, 16, 1, -14)
            comp.Size = UDim2.new(1, -32, 0, 58)
            comp.BackgroundColor3 = theme.surface
            comp.BackgroundTransparency = 0.16
            comp.Parent = mainArea
            corner(comp, 14)
            stroke(comp, theme.border, 1.2, theme.borderAlpha or 0.85)
            addGlassSheen(comp, theme)

            local clipBtn = Instance.new("TextButton")
            clipBtn.Name = "AttachFileBtn"
            clipBtn.AnchorPoint = Vector2.new(0, 0.5)
            clipBtn.Position = UDim2.new(0, 10, 0.5, 0)
            clipBtn.Size = UDim2.fromOffset(36, 36)
            clipBtn.BackgroundColor3 = theme.surfaceAlt
            clipBtn.BackgroundTransparency = 0.25
            clipBtn.Text = ""
            clipBtn.Parent = comp
            corner(clipBtn, 10)
            local clipIc = IconManager:Create(clipBtn, "paperclip", 16, theme.text)
            clipIc.AnchorPoint = Vector2.new(0.5, 0.5)
            clipIc.Position = UDim2.fromScale(0.5, 0.5)
            clipBtn.MouseButton1Click:Connect(openFilePicker)

            local box = Instance.new("TextBox")
            box.Position = UDim2.fromOffset(56, 8)
            box.Size = UDim2.new(1, -114, 1, -16)
            box.BackgroundTransparency = 1
            box.Font = Enum.Font.Gotham
            box.TextSize = 13
            box.TextColor3 = theme.text
            box.PlaceholderText = "Message OpenCode AI... (Attach files on left)"
            box.PlaceholderColor3 = theme.muted
            box.TextWrapped = true
            box.TextXAlignment = Enum.TextXAlignment.Left
            box.ClearTextOnFocus = false
            box.Text = ""
            box.Parent = comp

            local sendBtn = Instance.new("TextButton")
            sendBtn.AnchorPoint = Vector2.new(1, 0.5)
            sendBtn.Position = UDim2.new(1, -10, 0.5, 0)
            sendBtn.Size = UDim2.fromOffset(38, 38)
            sendBtn.BackgroundColor3 = theme.accent
            sendBtn.Text = ""
            sendBtn.Parent = comp
            corner(sendBtn, 10)
            SendIcon = IconManager:Create(sendBtn, State.isBusy and "square" or "send", 16, Color3.fromRGB(255, 255, 255))
            SendIcon.AnchorPoint = Vector2.new(0.5, 0.5)
            SendIcon.Position = UDim2.fromScale(0.5, 0.5)

            local function fire()
                if State.isBusy then State.stopRequested = true; return end
                local t = box.Text
                if t:gsub("%s+", "") ~= "" then box.Text = ""; sendUserMessage(t) end
            end
            sendBtn.MouseButton1Click:Connect(fire)
            box.FocusLost:Connect(function(enter) if enter then fire() end end)

            renderChat()
        end
        renderSidebar()
    end

    -- Floating Toggle Button + RightShift
    local pill = Instance.new("TextButton")
    pill.Position = UDim2.new(0, 18, 0.5, -20)
    pill.Size = UDim2.fromOffset(42, 42)
    pill.BackgroundColor3 = getTheme().accent
    pill.Text = ""
    pill.Parent = ScreenGui
    corner(pill, 12)
    stroke(pill, Color3.fromRGB(255, 255, 255), 1, 0.65)
    local pIc = IconManager:Create(pill, "sparkles", 18, Color3.fromRGB(255, 255, 255))
    pIc.AnchorPoint = Vector2.new(0.5, 0.5)
    pIc.Position = UDim2.fromScale(0.5, 0.5)
    makeDraggable(pill, pill)
    pill.MouseButton1Click:Connect(function()
        if MainFrame then MainFrame.Visible = not MainFrame.Visible end
    end)

    Cleanup:TrackConnection(UserInputService.InputBegan:Connect(function(input, gp)
        if not gp and input.KeyCode == Enum.KeyCode.RightShift and MainFrame then
            MainFrame.Visible = not MainFrame.Visible
        end
    end))

    rebuildUI()
    showToast("OpenCode AI v2 (Glass UI) loaded! Press RightShift to toggle.", getTheme().accent)
end

return UI
