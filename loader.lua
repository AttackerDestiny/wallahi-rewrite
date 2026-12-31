-- Standalone Wallahi loader. Safe to execute again: downloads/compiles the new
-- build first, then unloads the previous UI/session and starts the new one.
local env = (type(getgenv) == "function" and getgenv()) or _G
local root = _G
local function setroot(key, value)
    env[key] = value
    pcall(function() root[key] = value end)
end

if env.WallahiLoaderActive then
    warn("[wallahi] An update is already in progress; wait for WallahiStartup.Complete")
    return
end

local existing = env.atlas or root.atlas
local record = {
    Build = "live-main",
    State = "downloading",
    StartedAt = os.clock(),
    Reload = existing ~= nil,
}
env.WallahiLoader = record
setroot("WallahiLoader", record)
env.WallahiLoaderActive = true

local okLoad, whyLoad = pcall(function()
    local compiler = loadstring or load
    assert(type(compiler) == "function", "Executor does not expose a Luau compiler")
    assert(not (env.loading or root.loading), "A previous startup is still loading; wait for WallahiStartup.Complete before updating")

    local function withTicket(url)
        local separator = url:find("?", 1, true) and "&" or "?"
        return url .. separator .. "t=" .. tostring(os.time()) .. tostring(math.random(100000, 999999))
    end

    local urls = {}
    if type(env.WallahiScriptUrl) == "string" and env.WallahiScriptUrl ~= "" then
        urls[#urls + 1] = env.WallahiScriptUrl
    end
    urls[#urls + 1] = "https://raw.githubusercontent.com/AttackerDestiny/wallahi-rewrite/main/script.lua"
    urls[#urls + 1] = "https://cdn.jsdelivr.net/gh/AttackerDestiny/wallahi-rewrite@main/script.lua"

    local source, lastError
    for _, url in ipairs(urls) do
        local okGet, result = pcall(function()
            return game:HttpGet(withTicket(url), true)
        end)
        if okGet and type(result) == "string" and #result > 1000 then
            source = result
            record.Source = url
            break
        end
        lastError = result
    end
    assert(type(source) == "string" and #source > 1000, "Downloaded source is empty: " .. tostring(lastError))

    record.State = "compiling"
    local chunk = assert(compiler(source))

    task.wait()
    record.State = "reloading"
    local oldUi = env.atlas or root.atlas
    if oldUi and typeof(oldUi) == "Instance" then
        pcall(function() oldUi:Destroy() end)
    end
    local deadline = os.clock() + 3
    while (env.atlas or root.atlas) and os.clock() < deadline do
        task.wait()
    end

    env.loading = nil
    pcall(function() root.loading = nil end)
    env.WallahiStartup = nil
    pcall(function() root.WallahiStartup = nil end)
    pcall(function() root.AtlasWalkReport = nil end)
    setroot("WallahiPrefetchedPath", nil)
    setroot("WallahiPathDebug", nil)

    task.wait()
    record.State = "executing"
    chunk()

    local progress = env.WallahiStartup or root.WallahiStartup
    record.State = (progress and progress.Complete) and "ready" or "returned-before-ready"
    if record.State ~= "ready" then
        warn("[wallahi] Atlas returned before startup completed. Inspect WallahiStartup and the console.")
    end
end)

env.WallahiLoaderActive = nil
if not okLoad then
    record.State = "failed"
    record.Error = tostring(whyLoad)
    error("[wallahi] Startup failed: " .. tostring(whyLoad), 0)
end
