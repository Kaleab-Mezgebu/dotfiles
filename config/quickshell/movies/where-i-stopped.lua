-- Remembers where you stopped in every film and episode, while you watch, so even a crash or a
-- power cut loses only the last moments. The Movies panel (Super+F) reads what is written here.
-- Every film has its own small file in ~/.local/share/movies/places; the last line is the place.
local mp, utils = require "mp", require "mp.utils"
local o = { from = "" }        -- seconds, or "start"; given by the panel
require("mp.options").read_options(o, "where-i-stopped")

local EVERY = 10        -- seconds between saves
local SHORTEST = 120    -- shorter clips are not remembered
local GLANCE = 10       -- opening a film for less than this doesn't move your place
local STEP_BACK = 5     -- continue a little earlier, to get back into it

local folder = (os.getenv("MOVIES_DATA") or os.getenv("HOME") .. "/.local/share/movies") .. "/places"
local path, file, size, before, pos, length, played, saved, words, video

local function place_file(p)        -- the same name as in library.py
    local h = 5381
    for i = 1, #p do h = (h * 33 + p:byte(i)) % 2 ^ 47 end
    return folder .. "/" .. p:match("[^/]*$"):gsub("[^%w]+", "-"):sub(1, 60) .. "-" .. string.format("%.0f", h) .. ".jsonl"
end

local function last_place(name)
    local f = io.open(name, "r")
    if not f then return end
    local place
    for line in f:lines() do
        local t = utils.parse_json(line)
        if type(t) == "table" and t.pos then place = t end      -- a half-written line is skipped
    end
    f:close()
    return place
end

local function write(place)
    local line = utils.format_json(place)
    local f = line and io.open(file, "a")
    if f then f:write("\n", line, "\n"); f:close() end
end

local function save(ended, finished)
    if not (path and pos and length and video and length >= SHORTEST) then return end
    if not finished and (before and played or pos) < GLANCE then return end
    if saved == pos and not ended then return end
    saved = pos
    local heard = {}
    for _, w in ipairs(words) do if w.at <= pos + 1 and pos - w.at < 90 then heard[#heard + 1] = w.text end end
    write({ path = path, size = size, pos = pos, length = length, at = os.time(), finished = finished or false,
        words = #heard > 0 and heard or nil, pid = not ended and utils.getpid() or nil })
end

mp.add_hook("on_load", 50, function()
    path = nil
    local p = mp.get_property("path", "")
    if p == "" or p:find("^%a[%w+.-]*://") or p == "-" then return end
    p = mp.command_native({ "normalize-path", p }) or p
    local info = utils.file_info(p)
    if not (info and info.is_file) then return end
    path, size, file = p, info.size, place_file(p)
    before, pos, length, played, saved, words, video = last_place(file), nil, nil, 0, nil, {}, false
    local from = o.from
    o.from = ""                             -- only for the first film
    if from == "start" then
        from = 0
    elseif tonumber(from) then
        from = tonumber(from)
    elseif before then
        -- closed during the credits counts as finished, as in library.py
        local over = before.finished or before.length - before.pos <= math.max(90, before.length * 0.04)
        from = over and 0 or before.pos
    else
        return                              -- nothing known: mpv's own memory decides
    end
    mp.set_property("file-local-options/start", tostring(from > 30 and from - STEP_BACK or 0))
end)

mp.register_event("file-loaded", function()
    if not path then return end
    length = mp.get_property_number("duration")
    video = mp.get_property("current-tracks/video/codec") ~= nil and not mp.get_property_bool("current-tracks/video/image")
    if before and video then            -- tells the panel at once that it is open; the place stays
        before.path, before.size, before.pid = path, size, utils.getpid()
        write(before)
    end
    local at = mp.get_property_number("time-pos", 0)
    if video and at > 30 then
        at = math.floor(at)
        local clock = at >= 3600 and string.format("%d:%02d:%02d", at / 3600, at / 60 % 60, at % 60) or string.format("%d:%02d", at / 60, at % 60)
        if mp.get_property_native("user-data/player-ui") then       -- player.lua shows it in its own style
            mp.commandv("script-message", "player-say", "Continuing from " .. clock, "Home key: from the beginning", "5")
        else
            mp.osd_message("Continuing from " .. clock .. "\nHome: start from the beginning", 5)
        end
    end
end)

mp.observe_property("time-pos", "number", function(_, now)
    if not (now and path) then return end
    if pos and now > pos and now - pos < 2 then played = played + now - pos end
    pos = now
end)
mp.observe_property("sub-text", "string", function(_, text)
    if not (text and path and pos) then return end
    text = text:gsub("{[^}]*}", ""):gsub("<[^>]*>", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if text == "" or (words[#words] and words[#words].text == text) then return end
    words[#words + 1] = { at = mp.get_property_number("time-pos", pos), text = text }
    if #words > 3 then table.remove(words, 1) end
end)
mp.observe_property("pause", "bool", function(_, paused) if paused then save() end end)
mp.add_periodic_timer(EVERY, function() save() end)
mp.add_hook("on_unload", 50, function()     -- mpv waits for this one, even when it is quitting
    save(true, mp.get_property_bool("eof-reached") or (pos and length and length - pos < 1))
    path = nil
end)
utils.subprocess({ args = { "mkdir", "-p", folder }, playback_only = false })
