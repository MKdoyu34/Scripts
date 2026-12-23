--====================================================================
-- OpenCode AI v2 • loader.lua (MAIN LOADER)
-- Connect your hosted GitHub/Pastebin raw URLs below.
-- If USE_LOCAL_IF_AVAILABLE is true, it will first try loading from
-- your executor workspace folder ("OpenCodeAI_v2/<file>.lua").
--====================================================================

local USE_LOCAL_IF_AVAILABLE = true
local LOCAL_FOLDER = "OpenCodeAI_v2"

-- Replace these placeholder URLs with your own raw GitHub / CDN links
local MODULES = {
    themes    = "https://raw.githubusercontent.com/YOUR_USER/YOUR_REPO/main/themes.lua",
    icons     = "https://raw.githubusercontent.com/YOUR_USER/YOUR_REPO/main/icons.lua",
    cleanup   = "https://raw.githubusercontent.com/YOUR_USER/YOUR_REPO/main/cleanup.lua",
    tools     = "https://raw.githubusercontent.com/YOUR_USER/YOUR_REPO/main/tools.lua",
    providers = "https://raw.githubusercontent.com/YOUR_USER/YOUR_REPO/main/providers.lua",
    ui        = "https://raw.githubusercontent.com/YOUR_USER/YOUR_REPO/main/ui.lua",
}

-- Safe Executor Bridges
local httpRequest = (syn and syn.request)
    or (http and http.request)
    or http_request
    or (fluxus and fluxus.request)
    or request

local fs = {
    writefile  = typeof(writefile) == "function" and writefile or nil,
    readfile   = typeof(readfile) == "function" and readfile or nil,
    appendfile = typeof(appendfile) == "function" and appendfile or nil,
    delfile    = typeof(delfile) == "function" and delfile or nil,
    isfile     = typeof(isfile) == "function" and isfile or nil,
    isfolder   = typeof(isfolder) == "function" and isfolder or nil,
    makefolder = typeof(makefolder) == "function" and makefolder or nil,
    delfolder  = typeof(delfolder) == "function" and delfolder or nil,
    listfiles  = typeof(listfiles) == "function" and listfiles or nil,
}

-- Clean up any previous running instance stored globally
if getgenv and getgenv().OpenCodeAI_Cleanup then
    pcall(function()
        getgenv().OpenCodeAI_Cleanup:DestroyAll(getgenv().OpenCodeAI_Icons)
    end)
end

local function loadModule(name)
    -- 1. Try local executor workspace file first
    if USE_LOCAL_IF_AVAILABLE and fs.isfile and fs.readfile then
        local localPath = LOCAL_FOLDER .. "/" .. name .. ".lua"
        if fs.isfile(localPath) then
            local src = fs.readfile(localPath)
            local fn, err = loadstring(src, localPath)
            assert(fn, "[OpenCodeAI] Compile error in " .. localPath .. ": " .. tostring(err))
            return fn()
        end
    end

    -- 2. Otherwise fetch via remote loadstring URL
    local url = MODULES[name]
    assert(url and url ~= "", "[OpenCodeAI] Missing URL for module: " .. tostring(name))
    local src = game:HttpGet(url)
    local fn, err = loadstring(src, name .. ".lua")
    assert(fn, "[OpenCodeAI] Compile error in " .. name .. ": " .. tostring(err))
    return fn()
end

-- Load modules in dependency order
local Themes      = loadModule("themes")
local IconManager = loadModule("icons")
local Cleanup     = loadModule("cleanup")
local Tools       = loadModule("tools")
local Providers   = loadModule("providers")
local UI          = loadModule("ui")

-- Expose Cleanup handle globally so re-executing loader.lua stays lag-free
if getgenv then
    getgenv().OpenCodeAI_Cleanup = Cleanup
    getgenv().OpenCodeAI_Icons = IconManager
end

-- Mount Glass UI
UI.Mount({
    Themes      = Themes,
    IconManager = IconManager,
    Tools       = Tools,
    Providers   = Providers,
    Cleanup     = Cleanup,
    httpRequest = httpRequest,
    fs          = fs,
})
