local lines = {}
local function writeAll()
    pcall(writefile, "matrix_result.txt", table.concat(lines, "\n"))
end
local function add(s)
    lines[#lines + 1] = tostring(s)
    writeAll()
end

local okAll, errAll = pcall(function()
    local plr = game:GetService("Players").LocalPlayer
    local cfgText = (pcall(readfile, "matrix_cfg.txt") and readfile("matrix_cfg.txt")) or ""
    local function cfgVal(key, default)
        local v = cfgText:match(key .. "=([^\n]+)")
        return v or default
    end
    local tag = cfgVal("tag", "test")
    local modes = {}
    for m in string.gmatch(cfgVal("modes", "Walk,Tween Path,TweenPathAlignPos,TweenPathGliderSpeed"), "[^,]+") do
        modes[#modes + 1] = m
    end
    local fpss = {}
    for f in string.gmatch(cfgVal("fpss", "60,10"), "[^,]+") do
        fpss[#fpss + 1] = tonumber(f) or 60
    end
    local dirs = {}
    for d in string.gmatch(cfgVal("dirs", "fwd,rev"), "[^,]+") do
        dirs[#dirs + 1] = d
    end
    local routes = {}
    for r in string.gmatch(cfgVal("routes", "Clover Field"), "[^,]+") do
        routes[#routes + 1] = r
    end
    local maxCases = tonumber(cfgVal("maxcases", "9999")) or 9999

    local waitStart = os.clock()
    while os.clock() - waitStart < 150 do
        local hc = plr:FindFirstChild("Honeycomb")
        if workspace:FindFirstChild("FlowerZones") and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            and hc and hc.Value and hc.Value:FindFirstChild("patharrow")
            and type(WallahiGoTo) == "function" and type(WallahiHiveApproach) == "function"
            and type(WallahiFindPath) == "function" and type(WallahiSetMovementMode) == "function" then
            break
        end
        task.wait(1)
    end
    task.wait(2)
    writeAll = function()
        pcall(writefile, "matrix_result.txt", table.concat(lines, "\n"))
    end

    local function rootPos()
        local c = plr.Character
        local r = c and c:FindFirstChild("HumanoidRootPart")
        return r and r.Position or nil
    end
    local hub = WallahiHiveApproach()
    local function destination(name)
        if name == "hive" or name == "Hub" or name == "hub" then
            return WallahiHiveApproach()
        end
        local fz = workspace:FindFirstChild("FlowerZones")
        if fz then
            local f = fz:FindFirstChild(name)
            if f and f.Position then return f.Position end
        end
        for _, rootName in ipairs({ "Shops", "Toys", "Platforms", "Map", "Decorations" }) do
            local root = workspace:FindFirstChild(rootName)
            if root then
                local o = root:FindFirstChild(name, true)
                if o then
                    if o:IsA("BasePart") then return o.Position end
                    if o:IsA("Model") then return o:GetPivot().Position end
                end
            end
        end
        return nil
    end

    local hb = game:GetService("RunService").Heartbeat
    local caseIndex = 0
    local doneCases = 0

    add(string.format("MATRIX START tag=%s routes=%s modes=%s fpss=%s dirs=%s hub=(%.1f,%.1f,%.1f)",
        tag, table.concat(routes, "|"), table.concat(modes, "|"), table.concat(fpss, "|"), table.concat(dirs, "|"),
        hub.X, hub.Y, hub.Z))

    for _, routeName in ipairs(routes) do
        local dest = destination(routeName)
        if not dest then
            add("ROUTE_MISSING " .. routeName)
        else
            add(string.format("ROUTE %s dest=(%.1f,%.1f,%.1f)", routeName, dest.X, dest.Y, dest.Z))
            for _, dir in ipairs(dirs) do
                for _, mode in ipairs(modes) do
                    for _, fps in ipairs(fpss) do
                        if doneCases >= maxCases then break end
                        caseIndex += 1
                        local startPos = dir == "fwd" and hub or dest
                        local finishPos = dir == "fwd" and dest or hub
                        pcall(function() WallahiSetMovementMode(mode) end)
                        if setfpscap then pcall(setfpscap, fps) end
                        task.wait(0.25)
                        local prepTime = 0
                        local prepOk = true
                        local prepRes = ""
                        local rp = rootPos()
                        if not rp or (rp - startPos).Magnitude > 8 then
                            local t0 = os.clock()
                            local done = false
                            local co = task.spawn(function()
                                local ok, r = pcall(function() return WallahiGoTo(startPos, "Prep") end)
                                prepOk = ok
                                prepRes = tostring(r)
                                done = true
                            end)
                            local dl = t0 + (tonumber(cfgVal("preptimeout", "75")) or 75)
                            while not done and os.clock() < dl do task.wait(0.1) end
                            if not done then
                                pcall(task.cancel, co)
                                local c = plr.Character
                                local h = c and c:FindFirstChild("Humanoid")
                                local r = c and c:FindFirstChild("HumanoidRootPart")
                                if h and r then pcall(function() h:MoveTo(r.Position) end) end
                                prepOk = false
                                prepRes = "TIMEOUT"
                            end
                            prepTime = os.clock() - t0
                        end
                        task.wait(0.35)
                        if not prepOk then
                            add(string.format("CASE n=%d tag=%s route=%s dir=%s mode=%s fps=%d ok=false res=PREP_FAIL prepTime=%.2f prepRes=%s",
                                caseIndex, tag, routeName, dir, mode, fps, prepTime, prepRes))
                        else
                            local frames = 0
                            local sumDt = 0
                            local lastBeat = os.clock()
                            local lastPos = rootPos()
                            local stillSince = nil
                            local stillPos = lastPos
                            local maxStill = 0
                            local stalls = 0
                            local maxGap = 0
                            local maxGapAt = ""
                            local gapStalls = 0
                            local maxY = lastPos and lastPos.Y or 0
                            local backMove = 0
                            local backEvents = 0
                            local backDetails = {}
                            local backActive = false
                            local pendingReport = _G.AtlasWalkReport
                            local measuredReport = pendingReport
                            local stallDetails = {}
                            local t0 = os.clock()
                            local lastFpsCap = 0
                            local conn = hb:Connect(function()
                                local now = os.clock()
                                if setfpscap and now - lastFpsCap >= 1 then
                                    pcall(setfpscap, fps)
                                    lastFpsCap = now
                                end
                                local dt = now - lastBeat
                                lastBeat = now
                                frames += 1
                                if dt > 0 and dt < 5 then sumDt += dt end
                                local gapPos = rootPos()
                                if dt > maxGap then
                                    maxGap = dt
                                    local rp0 = _G.AtlasWalkReport
                                    maxGapAt = string.format("@(%.1f,%.1f,%.1f)ph=%s", gapPos and gapPos.X or 0, gapPos and gapPos.Y or 0, gapPos and gapPos.Z or 0, tostring(type(rp0) == "table" and rp0.Phase))
                                end
                                if dt > 0.25 then
                                    gapStalls += 1
                                    if #stallDetails < 12 then
                                        local pp = rootPos()
                                        stallDetails[#stallDetails + 1] = string.format("G%.2f@(%.1f,%.1f,%.1f)", dt, pp and pp.X or 0, pp and pp.Y or 0, pp and pp.Z or 0)
                                    end
                                end
                                local c = plr.Character
                                local r = c and c:FindFirstChild("HumanoidRootPart")
                                if not r then return end
                                local p = r.Position
                                if p.Y > maxY then maxY = p.Y end
                                local delta = p - lastPos
                                local moved = delta.Magnitude
                                if moved > 0.02 then
                                    if stillSince then
                                        local dur = now - stillSince
                                        if dur > maxStill then maxStill = dur end
                                        local threshold = math.max(0.08, (1 / fps) * 1.5)
                                        if dur >= threshold then
                                            stalls += 1
                                            if #stallDetails < 12 then
                                                local rep = _G.AtlasWalkReport
                                                stallDetails[#stallDetails + 1] = string.format("S%.2f@(%.1f,%.1f,%.1f)%s",
                                                    dur, stillPos.X, stillPos.Y, stillPos.Z,
                                                    type(rep) == "table" and ("wp" .. tostring(rep.Waypoint) .. "/" .. tostring(rep.WaypointTarget)) or "")
                                            end
                                        end
                                        stillSince = nil
                                    end
                                    local rep = _G.AtlasWalkReport
                                    if rep == pendingReport then rep = nil end
                                    if rep ~= measuredReport then measuredReport = rep; backActive = false end
                                    if type(rep) == "table" and (rep.SteerTarget or rep.WaypointTarget) then
                                        local target = nil
                                        local okv, parsed = pcall(function()
                                            local x, y, z = tostring(rep.SteerTarget or rep.WaypointTarget):match("([%-%d%.]+), ([%-%d%.]+), ([%-%d%.]+)")
                                            if x then return Vector3.new(tonumber(x), tonumber(y), tonumber(z)) end
                                        end)
                                        target = okv and parsed or nil
                                        if target then
                                            local toT = Vector3.new(target.X - p.X, 0, target.Z - p.Z)
                                            local dh = Vector3.new(delta.X, 0, delta.Z)
                                            local movedLen = moved
                                            if toT.Magnitude > 0.5 and dh.Magnitude > 0.1 and dh.Magnitude >= movedLen * 0.35 then
                                                local dot = dh:Dot(toT) / (dh.Magnitude * toT.Magnitude)
                                                if dot < -0.35 then
                                                    backMove += dh.Magnitude
                                                    if not backActive then
                                                        backEvents += 1
                                                        backActive = true
                                                        if #backDetails < 8 then
                                                            backDetails[#backDetails + 1] = string.format("B%.2f@(%.1f,%.1f,%.1f)d=(%.2f,%.2f,%.2f)t=(%.1f,%.1f,%.1f)", os.clock() - t0, p.X, p.Y, p.Z, delta.X, delta.Y, delta.Z, target.X, target.Y, target.Z)
                                                        end
                                                    end
                                                else
                                                    backActive = false
                                                end
                                            end
                                        end
                                    end
                                    lastPos = p
                                else
                                    if not stillSince then
                                        stillSince = now - dt
                                        stillPos = lastPos
                                    end
                                end
                            end)

                            local t0 = os.clock()
                            local done = false
                            local result = { false, "NOT_RUN" }
                            local co = task.spawn(function()
                                local ok, r = pcall(function() return WallahiGoTo(finishPos, "Matrix") end)
                                result = { ok, r }
                                done = true
                            end)
                            local dl = t0 + (tonumber(cfgVal("timeout", "80")) or 80)
                            while not done and os.clock() < dl do task.wait(0.1) end
                            local timedOut = false
                            if not done then
                                timedOut = true
                                pcall(task.cancel, co)
                                local c = plr.Character
                                local h = c and c:FindFirstChild("Humanoid")
                                local r = c and c:FindFirstChild("HumanoidRootPart")
                                if h and r then pcall(function() h:MoveTo(r.Position) end) end
                            end
                            if stillSince then
                                local dur = os.clock() - stillSince
                                if dur > maxStill then maxStill = dur end
                            end
                            conn:Disconnect()
                            local p = rootPos()
                            local rep = _G.AtlasWalkReport
                            local method = type(rep) == "table" and tostring(rep.Method or "") or ""
                            local state = type(rep) == "table" and tostring(rep.State or "") or ""
                            local expectedOk = (mode == "Walk" and method == "Walk")
                                or (mode == "Tween Path" and method:find("Tween Path", 1, true) ~= nil)
                                or (mode == "TweenPathAlignPos" and method == "TweenPathAlignPos")
                                or (mode == "TweenPathGliderSpeed" and method == "TweenPathGliderSpeed")
                            local elapsed = os.clock() - t0
                            local avgFPS = sumDt > 0 and frames / sumDt or 0
                            local endDist = p and (p - finishPos).Magnitude or -1
                            local ok = (not timedOut) and result[1] == true
                            add(string.format("CASE n=%d tag=%s route=%s dir=%s mode=%s fps=%d ok=%s res=%s elapsed=%.2f maxStill=%.3f stalls=%d maxGap=%.3f gapStalls=%d maxGapAt=%s backMove=%.2f backEvents=%d avgFPS=%.1f method=%s methodOk=%s endDist=%.2f endY=%.2f maxY=%.2f prepTime=%.2f enter=%s find=%s plan=%s %s %s",
                                caseIndex, tag, routeName, dir, mode, fps, tostring(ok),
                                tostring(timedOut and "TIMEOUT" or result[2]), elapsed, maxStill, stalls,
                                maxGap, gapStalls, maxGapAt, backMove, backEvents, avgFPS, method, tostring(expectedOk), endDist,
                                p and p.Y or -1, maxY, prepTime, tostring(rep and rep.EnterSeconds), tostring(rep and rep.FindSeconds), tostring(rep and rep.TweenPlanSeconds), table.concat(stallDetails, " "), table.concat(backDetails, " ")))
                        end
                        doneCases += 1
                        if doneCases >= maxCases then break end
                    end
                    if doneCases >= maxCases then break end
                end
                if doneCases >= maxCases then break end
            end
        end
        if doneCases >= maxCases then break end
    end
    add("MATRIX DONE cases=" .. doneCases)
end)
if not okAll then
    add("FATAL " .. tostring(errAll))
end
add("END")


