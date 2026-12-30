-- Standalone Atlas loader. Never clears a half-loaded session or stacks Atlas.
local env=(type(getgenv)=="function"and getgenv())or _G
if env.WallahiLoaderActive then
    warn("[wallahi] This loader is already active; inspect WallahiLoader/WallahiStartup")
    return
end
assert(not _G.loading,"[wallahi] Atlas is already loading or a previous startup was interrupted. Use a clean session; another copy was not launched.")
assert(not _G.atlas,"[wallahi] Atlas is already present. Unload it normally or use a clean session before switching builds.")
local record={Build="visible-walk-117-slim-fast",State="downloading",StartedAt=os.clock()}
env.WallahiLoader=record
env.WallahiLoaderActive=true
local ok,why=pcall(function()
    local compiler=loadstring or load
    assert(type(compiler)=="function","Executor does not expose a Luau compiler")
    local source=game:HttpGet("https://raw.githubusercontent.com/AttackerDestiny/wallahi-rewrite/main/script.lua?reload="..tostring(os.time()),true)
    assert(type(source)=="string"and (source:find("Wallahi cooperative startup scheduler",1,true) or source:find("wallahiStartupCheckpoint",1,true)),"Downloaded source is missing the cooperative startup build")
    record.State="compiling"
    local chunk=assert(compiler(source))
    task.wait()
    record.State="executing"
    chunk()
    local progress=env.WallahiStartup or _G.WallahiStartup
    record.State=progress and progress.Complete and"ready"or"returned-before-ready"
    if record.State~="ready"then
        warn("[wallahi] Atlas returned before startup completed. Inspect WallahiStartup and the console; access checks remain unchanged.")
    end
end)
env.WallahiLoaderActive=nil
if not ok then
    record.State="failed"
    record.Error=tostring(why)
    error("[wallahi] Startup failed: "..tostring(why),0)
end


