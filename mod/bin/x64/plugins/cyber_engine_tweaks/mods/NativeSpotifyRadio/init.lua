-- Native Spotify Radio 0.3 - link between the radio popup and the companion program.
-- Requests go out through request.json, answers come back through response.json,
-- both inside this mod's own folder. Nothing runs unless the popup asks for something.

local POPUP = "VehicleRadioPopupGameController"
local session, seq, delivered, queue = nil, 0, 0, {}

local function log(message)
    print("[NativeSpotifyRadio] " .. tostring(message))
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
            popup:NsrListRow(row.kind, row.id or "", row.title or "", row.subtitle or "")
        end
        popup:NsrListEnd(reply.seq, reply.error or "")
    else
        popup:NsrNow(reply.seq, reply.uri or "", reply.title or "", reply.artist or "", reply.playing == true, reply.error or "")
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

registerForEvent("onInit", function()
    math.randomseed(os.time())
    session = tostring(os.time()) .. "-" .. tostring(math.random(100000, 999999))
    Observe(POPUP, "NsrRequest", guarded("request", onRequest))
    Observe(POPUP, "NsrPoll", guarded("poll", onPoll))
    log("ready")
end)
