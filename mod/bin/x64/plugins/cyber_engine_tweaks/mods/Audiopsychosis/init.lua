-- Audiopsychosis 0.9.1 - link between the game and the helper program.
-- Requests go out through request.json, answers come back through response.json, and
-- state.txt says whether Spotify should be heard right now. All inside this mod's folder.

local POPUP = "VehicleRadioPopupGameController"
local session, seq, delivered, queue = nil, 0, 0, {}

local function log(message)
    print("[Audiopsychosis] " .. tostring(message))
end

local function writeRequest()
    local file = io.open("request.json", "w")
    if not file then return false end
    file:write(json.encode({ session = session, commands = queue }))
    file:close()
    return true
end

local function readResponse()
    local file = io.open("response.json", "r")
    if not file then return nil end
    local text = file:read("*a")
    file:close()
    if not text or text == "" then return nil end
    local ok, data = pcall(json.decode, text)
    if ok and type(data) == "table" and data.session == session then return data end
    return nil
end

local function onRequest(popup, command, a, b)
    seq = seq + 1
    queue[#queue + 1] = { seq = seq, command = tostring(command), a = tostring(a), b = tostring(b) }
    while #queue > 8 do table.remove(queue, 1) end
    if writeRequest() then popup:NsrAssign(seq) end
end

local function deliver(popup, reply)
    if reply.type == "list" then
        popup:NsrListBegin(reply.seq)
        for _, row in ipairs(reply.rows or {}) do
            popup:NsrListRow(row.kind, row.id or "", row.title or "", row.subtitle or "", row.extra or "", row.position or 0)
        end
        popup:NsrListEnd(reply.seq, reply.error or "")
    else
popup:NsrNow(reply.seq, reply.error or "")
    end
end

local function onPoll(popup)
    local data = readResponse()
    if not data then return end
    popup:NsrAck(data.ack or 0)
    for _, reply in ipairs(data.replies or {}) do
        if reply.seq > delivered then
            delivered = reply.seq
            deliver(popup, reply)
        end
    end
end

-- An error here must never reach the game's own radio code.
local function guarded(name, fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then log(name .. " failed: " .. tostring(err)) end
    end
end

-- ------------------------------------------------------------------ state.txt

local stateFile, counter, lastLine, nextTick, errors = nil, 0, nil, 0, 0
local wasActive, wasPaused = false, false

-- Fixed length, one write, file kept open: cheap enough to do ten times a second.
local function writeState(values)
    if values == "0 0 0 0" and lastLine == values then return end
    lastLine = values
    stateFile = stateFile or io.open("state.txt", "w")
    if not stateFile then return end
    counter = (counter + 1) % 1000000
    local line = string.format("nsr1 %s %d %d %s end", session, seq, counter, values)
    stateFile:seek("set", 0)
    stateFile:write(line .. string.rep(" ", math.max(0, 118 - #line)) .. "\n")
    stateFile:flush()
end

-- ------------------------------------------------------------------ now.json

local lastNow, nextNow = "", 0

-- The current song: title, colors, shard, what comes next. Only read while Spotify is the radio.
local function deliverSong(player)
    local now = os.clock()
    if now < nextNow then return end
    nextNow = now + 0.4
    local file = io.open("now.json", "r")
    if not file then return end
    local text = file:read("*a")
    file:close()
    if not text or text == "" or text == lastNow then return end
    local ok, song = pcall(json.decode, text)
    if not ok or type(song) ~= "table" then return end
    lastNow = text
    player:NsrSongBegin(song.uri, song.title, song.artist, song.album, song.label, song.code)
    for _, color in ipairs(song.colors) do player:NsrSongColor(color[1], color[2], color[3]) end
    for _, line in ipairs(song.next) do player:NsrSongNext(line) end
    local late = math.max(0, math.min(os.time() - song.at, 5))
    player:NsrSongEnd(song.glyph, song.duration, song.position + late)
end

local function update()
    if Game.GetSystemRequestsHandler():IsPreGame() then
        wasActive, wasPaused = false, false
        writeState("0 0 0 0")
        return
    end
    local player = Game.GetPlayer()
    if not player then
        -- Loading or fast travel: quiet for now, carry on afterwards.
        writeState(wasActive and "1 0 0 0" or "0 0 0 0")
        return
    end
    if not player:NsrIsKnown() then
        player:NsrRestore(wasActive, wasPaused)
        lastNow = "" -- the new player object has no song yet
    end
    writeState(player:NsrUpdate())
    wasActive, wasPaused = player:NsrIsActive(), player:NsrIsPaused()
    if wasActive then deliverSong(player) else lastNow = "" end
end

local function onCommand(_, command)
    seq = seq + 1
    queue[#queue + 1] = { seq = seq, command = tostring(command), a = "", b = "" }
    while #queue > 8 do table.remove(queue, 1) end
    writeRequest()
end

registerForEvent("onInit", function()
    math.randomseed(os.time())
    session = tostring(os.time()) .. "-" .. tostring(math.random(100000, 999999))
    Observe(POPUP, "NsrRequest", guarded("request", onRequest))
    Observe(POPUP, "NsrPoll", guarded("poll", onPoll))
    Observe("PlayerPuppet", "NsrCommand", guarded("command", onCommand))
    log("ready")
end)

registerForEvent("onUpdate", function()
    if not session or errors >= 20 then return end
    local now = os.clock()
    if now < nextTick then return end
    nextTick = now + 0.1
    local ok, err = pcall(update)
    if ok then
        errors = 0
    else
        errors = errors + 1
        if errors == 1 or errors == 20 then log("update failed: " .. tostring(err)) end
    end
end)

registerForEvent("onShutdown", function()
    if session then pcall(writeState, "0 0 0 0") end
    if stateFile then stateFile:close() end
end)
