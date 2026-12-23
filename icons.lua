--====================================================================
-- OpenCode AI v2 • icons.lua
-- WindUI / Footagesus/Icons loader (NO Unicode/text fallbacks)
-- Supported packs: lucide, gravity, geist, solar, craft, sfsymbols
--====================================================================

local IconManager = {
    Lib = nil,
    ActivePack = "lucide",
    ImageRefs = {},
}

function IconManager:Init(packName)
    if packName then
        self.ActivePack = packName
    end
    local ok, lib = pcall(function()
        local src = game:HttpGet("https://raw.githubusercontent.com/Footagesus/Icons/main/Main-v2.lua")
        return loadstring(src)()
    end)
    if not ok or type(lib) ~= "table" then
        ok, lib = pcall(function()
            local src = game:HttpGet("https://raw.githubusercontent.com/Footagesus/Icons/main/Main.lua")
            return loadstring(src)()
        end)
    end
    if ok and type(lib) == "table" then
        self.Lib = lib
        self:SetPack(self.ActivePack)
        return true
    end
    return false
end

function IconManager:SetPack(packName)
    self.ActivePack = packName or "lucide"
    if self.Lib and type(self.Lib.SetIconsType) == "function" then
        pcall(function()
            self.Lib.SetIconsType(self.ActivePack)
        end)
    end
    for i = #self.ImageRefs, 1, -1 do
        local entry = self.ImageRefs[i]
        if entry.obj and entry.obj.Parent then
            self:ApplyToObject(entry.obj, entry.name)
        else
            table.remove(self.ImageRefs, i)
        end
    end
end

function IconManager:Resolve(iconName)
    if not self.Lib or not iconName then
        return nil, nil
    end
    local res = nil
    pcall(function()
        if type(self.Lib.Icon) == "function" then
            res = self.Lib.Icon(iconName, self.ActivePack)
        elseif type(self.Lib.GetIcon) == "function" then
            res = self.Lib.GetIcon(iconName)
        end
    end)
    if type(res) == "table" and res[1] then
        return res[1], res[2]
    elseif type(res) == "string" and res ~= "" then
        return res, nil
    end
    return nil, nil
end

function IconManager:ApplyToObject(img, iconName)
    local assetId, rectData = self:Resolve(iconName)
    if assetId then
        img.Image = assetId
        img.ImageTransparency = 0
        if type(rectData) == "table" then
            img.ImageRectSize = rectData.ImageRectSize or Vector2.new(0, 0)
            img.ImageRectOffset = rectData.ImageRectOffset or Vector2.new(0, 0)
        else
            img.ImageRectSize = Vector2.new(0, 0)
            img.ImageRectOffset = Vector2.new(0, 0)
        end
    else
        img.Image = ""
        img.ImageTransparency = 1
    end
end

function IconManager:Create(parent, iconName, size, color)
    size = size or 16
    color = color or Color3.fromRGB(225, 230, 240)

    local img = Instance.new("ImageLabel")
    img.Name = "Icon_" .. tostring(iconName)
    img.Size = UDim2.fromOffset(size, size)
    img.BackgroundTransparency = 1
    img.ImageColor3 = color
    img.ScaleType = Enum.ScaleType.Fit
    img.Parent = parent

    self:ApplyToObject(img, iconName)
    table.insert(self.ImageRefs, { obj = img, name = iconName })
    return img
end

function IconManager:SetIcon(img, iconName)
    if not img then return end
    for _, entry in ipairs(self.ImageRefs) do
        if entry.obj == img then
            entry.name = iconName
            break
        end
    end
    self:ApplyToObject(img, iconName)
end

function IconManager:ClearRefs()
    table.clear(self.ImageRefs)
end

return IconManager
