-- The look of the film player: title, timeline with preview pictures, buttons, menus.
-- Follows the theme switcher. Loaded by mpv from ~/.config/mpv/scripts (needs osc=no in mpv.conf).
local mp, utils, assdraw = require "mp", require "mp.utils", require "mp.assdraw"

-- ---- Things you may want to change ----
local HIDE_AFTER = 1.8          -- seconds without moving the mouse
local JUMP = 10                 -- seconds, for the two arrows
local FONT, ICONS = "Outfit", "Symbols Nerd Font"
local SPEEDS = { 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2 }

local HOME = os.getenv("HOME")
local THEME = HOME .. "/.config/theme/current.json"
local LIBRARY = (os.getenv("MOVIES_DATA") or HOME .. "/.local/share/movies") .. "/library.json"

local function glyph(c)
    return string.char(0xF0 + math.floor(c / 2 ^ 18), 0x80 + math.floor(c / 2 ^ 12) % 64, 0x80 + math.floor(c / 64) % 64, 0x80 + c % 64)
end
local ICON = { play = 0xf040a, pause = 0xf03e4, back = 0xf0d2a, forward = 0xf0d71, previous = 0xf04ae, next = 0xf04ad,
    loud = 0xf057e, medium = 0xf0580, low = 0xf057f, mute = 0xf0581, subtitles = 0xf0a16, audio = 0xf0c5, episodes = 0xf0411,
    full = 0xf0293, window = 0xf0294, check = 0xf012c, film = 0xf0381, close = 0xf0156, replay = 0xf0459 }
ICON.audio = 0xf05cb
for k, v in pairs(ICON) do ICON[k] = glyph(v) end

-- ---- State ----
local W, H, S = 1280, 720, 1        -- the window in our own units, and pixels per unit
local mouse = { x = -1, y = -1, inside = false }
local vis, aim = 0, 0               -- how visible the controls are, and should be
local hot, pressed, drag = nil, nil, nil
local areas = {}
local menu
local pulse, toast, level           -- short-lived: the big play sign, a message, the volume
local film = { title = "", over = "" }
local p = {}                        -- mpv's properties
local lifted = 0
local colour = { bg = "1a1b26", text = "c6d0f5", muted = "8f93b3", accent = "99d1db" }
local shade, face, front = mp.create_osd_overlay("ass-events"), mp.create_osd_overlay("ass-events"), mp.create_osd_overlay("ass-events")
shade.z, face.z, front.z = 1, 2, 3
local draw, wake, close_menu

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
local function clock(s, long)
    s = math.max(0, math.floor(s + 0.001))
    if s >= 3600 or long then return string.format("%d:%02d:%02d", math.floor(s / 3600), math.floor(s / 60) % 60, s % 60) end
    return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

-- ---- Theme ----
local theme_time
local function read_theme()
    local info = utils.file_info(THEME)
    if not info or info.mtime == theme_time then return end
    local f = io.open(THEME)
    if not f then return end
    local t = utils.parse_json(f:read("*a"))
    f:close()
    if type(t) ~= "table" or type(t.colors) ~= "table" then return end
    theme_time = info.mtime
    for k in pairs(colour) do
        local c = type(t.colors[k]) == "string" and t.colors[k]:match("^#(%x%x%x%x%x%x)")
        if c then colour[k] = c end
    end
    mp.set_property("osd-selected-color", "#" .. colour.accent)
    return true
end

-- ---- Drawing ----
local out = {}
local fade = 1                      -- everything drawn is multiplied by this
local function tint(c) return c:sub(5, 6) .. c:sub(3, 4) .. c:sub(1, 2) end
local function alpha(o) return string.format("&H%02X&", 255 - math.floor(clamp(o * fade, 0, 1) * 255 + 0.5)) end
local function shape(c, o, path, extra)
    out[#out + 1] = "{\\an7\\pos(0,0)\\bord0\\shad0\\1c&H" .. tint(c) .. "&\\1a" .. alpha(o) .. (extra or "") .. "\\p4}" .. path
end
local function round(x1, y1, x2, y2, r)
    local a = assdraw.ass_new()
    if r and r > 0 then a:round_rect_cw(x1, y1, x2, y2, math.min(r, (x2 - x1) / 2, (y2 - y1) / 2)) else a:rect_cw(x1, y1, x2, y2) end
    return a.text
end
local function box(c, o, x1, y1, x2, y2, r, extra) shape(c, o, round(x1, y1, x2, y2, r), extra) end
local function circle(c, o, x, y, r, extra) box(c, o, x - r, y - r, x + r, y + r, r, extra) end
local function safe(s) return (s:gsub("\\", "\\\239\187\191"):gsub("{", "\\{"):gsub("\n", " ")) end
local function text(x, y, an, size, s, c, o, weight, extra)
    out[#out + 1] = string.format("{\\an%d\\pos(%.2f,%.2f)\\q2\\bord0\\shad0\\fn%s\\fs%.1f\\b%d\\1c&H%s&\\1a%s%s}%s",
        an, x, y, FONT, size, weight or 400, tint(c or "ffffff"), alpha(o or 1), extra or "", safe(s))
end
local function icon(x, y, size, name, c, o, extra)
    out[#out + 1] = string.format("{\\an5\\pos(%.2f,%.2f)\\bord0\\shad0\\fn%s\\fs%.1f\\b0\\1c&H%s&\\1a%s%s}%s",
        x, y, ICONS, size, tint(c or "ffffff"), alpha(o or 1), extra or "", ICON[name])
end
local ruler, widths = mp.create_osd_overlay("ass-events"), {}
ruler.hidden, ruler.compute_bounds = true, true
local function width(s, size, weight)
    local key = size .. "|" .. (weight or 400) .. "|" .. s
    if not widths[key] then
        ruler.res_x, ruler.res_y = 4000, 720
        ruler.data = string.format("{\\an7\\pos(0,0)\\q2\\bord0\\shad0\\fn%s\\fs%.1f\\b%d}%s", FONT, size, weight or 400, safe(s))
        local r = ruler:update()
        widths[key] = r and r.x1 and math.max(0, r.x1) or #s * size * 0.45
    end
    return widths[key]
end
local function fit(s, size, weight, room)       -- shortened with … when it is too long
    if width(s, size, weight) <= room then return s end
    local ends = {}
    for i in s:gmatch("()[%z\1-\127\194-\244][\128-\191]*") do ends[#ends + 1] = i - 1 end
    local a, b = 1, #ends
    while a < b do
        local m = math.ceil((a + b) / 2)
        if width(s:sub(1, ends[m]) .. "…", size, weight) <= room then a = m else b = m - 1 end
    end
    return s:sub(1, ends[a]):gsub("%s+$", "") .. "…"
end
local drawn = {}                    -- what each layer was last sent
local function show(layer)
    layer.res_x, layer.res_y = W, H
    local data = table.concat(out, "\n")
    out = {}
    local mark = W .. "x" .. H .. data
    if drawn[layer] == mark then return end
    drawn[layer], layer.data = mark, data
    if data == "" then layer:remove() else layer:update() end
end
local function area(id, x1, y1, x2, y2, act)
    areas[#areas + 1] = { id = id, x1 = x1, y1 = y1, x2 = x2, y2 = y2, act = act }
    return hot == id
end
local function at(x, y)
    for i = #areas, 1, -1 do
        local a = areas[i]
        if x >= a.x1 and x <= a.x2 and y >= a.y1 and y <= a.y2 then return a end
    end
end

-- ---- What is playing ----
local episodes, here = {}, nil      -- the whole series, and where we are in it
local function open_episode(i)
    local e = episodes[i]
    if not e then return end
    close_menu()
    mp.commandv("loadfile", e.path, "replace")
    mp.set_property_bool("pause", false)
end
local function step(by)
    if here and episodes[here + by] then return open_episode(here + by) end
    if (p["playlist-count"] or 1) > 1 then mp.commandv(by > 0 and "playlist-next" or "playlist-prev", "weak") end
end
local function can_step(by)
    if here then return episodes[here + by] ~= nil end
    local i = (p["playlist-pos"] or 0) + by
    return i >= 0 and i < (p["playlist-count"] or 1)
end
local function find_film()
    episodes, here = {}, nil
    local path = mp.get_property("path", "")
    if not path:find("^%a[%w+.-]*://") then path = mp.command_native({ "normalize-path", path }) or path end
    film = { path = path, title = mp.get_property("filename/no-ext", ""), over = "" }
    if path:find("^%a[%w+.-]*://") then film.title = mp.get_property("media-title", film.title) end
    local f = io.open(LIBRARY)
    local list = f and utils.parse_json(f:read("*a"))
    if f then f:close() end
    for _, t in ipairs(type(list) == "table" and list or {}) do
        for i, x in ipairs(t.items) do
            if x.path == path then
                if t.series then
                    film.over = t.name .. "  ·  Season " .. x.season .. ", episode " .. x.number
                    film.title = x.title ~= "" and x.title or "Episode " .. x.number
                    for k, e in ipairs(t.items) do
                        if not e.missing then
                            episodes[#episodes + 1] = e
                            if k == i then here = #episodes end
                        end
                    end
                else
                    film.title, film.over = t.name, t.year and tostring(t.year) or ""
                end
                return
            end
        end
    end
    if not film.title:find(" ") then film.title = film.title:gsub("[._]", " ") end
end

-- ---- Preview pictures on the timeline ----
local shots, shot_dir, shooting = {}, nil, false
local TW, TH = 224, 126
local shown_shot
local function hide_shot()
    if shown_shot then mp.commandv("overlay-remove", 7); shown_shot = nil end
end
local function soften(file, w, h)       -- rounds the corners of the picture
    local f = io.open(file, "rb")
    local d = f and f:read("*a")
    if f then f:close() end
    if not d or #d ~= w * h * 4 then return false end
    local r, rows = math.floor(9 * S + 0.5), {}
    for y = 0, h - 1 do
        local row = d:sub(y * w * 4 + 1, (y + 1) * w * 4)
        local dy = math.max(r - y - 0.5, y + 0.5 - (h - r), 0)
        if dy > 0 then
            local left, right = {}, {}
            for x = 0, r - 1 do
                local k = clamp(r + 0.5 - math.sqrt(dy * dy + (r - x - 0.5) ^ 2), 0, 1)
                local function dim(i) local b, g, q = row:byte(i, i + 2); return string.char(math.floor(b * k), math.floor(g * k), math.floor(q * k), math.floor(255 * k)) end
                left[x + 1], right[r - x] = dim(x * 4 + 1), dim((w - 1 - x) * 4 + 1)
            end
            row = table.concat(left) .. row:sub(r * 4 + 1, (w - r) * 4) .. table.concat(right)
        end
        rows[#rows + 1] = row
    end
    f = io.open(file, "wb")
    if not f then return false end
    f:write(table.concat(rows))
    f:close()
    return true
end
local function shot_slot(t) return math.floor(t / math.max(5, (p.duration or 0) / 240)) end
local function shoot(t)
    if shooting or not film.path or film.path:find("^%a[%w+.-]*://") or not p.duration or not p["video-out-params"] then return end
    local slot, w, h = shot_slot(t), math.floor(TW * S + 0.5), math.floor(TH * S + 0.5)
    local key = film.path .. "|" .. slot .. "|" .. w
    if shots[key] ~= nil then return end
    if not shot_dir then
        shot_dir = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/mpv-previews-" .. utils.getpid()
        utils.subprocess({ args = { "mkdir", "-p", "-m", "700", shot_dir }, playback_only = false })
    end
    shooting = true
    local file = shot_dir .. "/" .. mp.get_time() .. ".bgra"
    mp.command_native_async({ name = "subprocess", playback_only = false, capture_stderr = true, args = { "ffmpeg", "-v", "error", "-y", "-nostdin",
        "-skip_frame", "nokey", "-ss", tostring(slot * math.max(5, p.duration / 240)), "-i", film.path, "-an", "-sn", "-frames:v", "1",
        "-vf", string.format("scale=%d:%d:force_original_aspect_ratio=increase,crop=%d:%d,format=bgra", w, h, w, h), "-f", "rawvideo", file } },
        function(ok, r)
            shooting = false
            shots[key] = ok and r.status == 0 and soften(file, w, h) and { file = file, w = w, h = h } or false
            if vis > 0 then draw() end
        end)
end
local function place_shot(t, x, y)      -- true when there is a picture to show
    local w = math.floor(TW * S + 0.5)
    local s = shots[film.path .. "|" .. shot_slot(t) .. "|" .. w]
    if s == nil then shoot(t) end
    if not s then return shown_shot ~= nil and s == nil and shown_shot.film == film.path and (function()
        s = shown_shot.s
        mp.commandv("overlay-add", 7, math.floor(x * S), math.floor(y * S), s.file, 0, "bgra", s.w, s.h, s.w * 4)
        return true end)() end
    local id = s.file .. math.floor(x * S) .. "," .. math.floor(y * S)
    if not shown_shot or shown_shot.id ~= id then
        mp.commandv("overlay-add", 7, math.floor(x * S), math.floor(y * S), s.file, 0, "bgra", s.w, s.h, s.w * 4)
        shown_shot = { id = id, s = s, film = film.path }
    end
    return true
end

-- ---- Menus ----
local LANG = { eng = "English", en = "English", amh = "Amharic", am = "Amharic", fre = "French", fra = "French", fr = "French", ger = "German", deu = "German", de = "German",
    spa = "Spanish", es = "Spanish", ita = "Italian", it = "Italian", por = "Portuguese", pt = "Portuguese", ara = "Arabic", ar = "Arabic", rus = "Russian", ru = "Russian",
    jpn = "Japanese", ja = "Japanese", kor = "Korean", ko = "Korean", chi = "Chinese", zho = "Chinese", zh = "Chinese", hin = "Hindi", hi = "Hindi", tur = "Turkish", tr = "Turkish",
    dut = "Dutch", nld = "Dutch", nl = "Dutch", swe = "Swedish", sv = "Swedish", nor = "Norwegian", dan = "Danish", fin = "Finnish", pol = "Polish", pl = "Polish", gre = "Greek", ell = "Greek", heb = "Hebrew" }
local function tracks(kind)
    local list, n = {}, 0
    for _, t in ipairs(mp.get_property_native("track-list", {})) do
        if t.type == kind and not t.image then
            n = n + 1
            local name = LANG[t.lang or ""] or (t.lang and t.lang:upper())
            local title = t.title and t.title ~= "" and t.title ~= name and t.title or nil
            local hint = title and name and title or ""
            if t.forced and not hint:lower():find("forced") then hint = hint .. (hint ~= "" and ", " or "") .. "forced" end
            if kind == "audio" and hint == "" and t["demux-channel-count"] then
                hint = ({ "Mono", "Stereo", [6] = "5.1", [8] = "7.1" })[t["demux-channel-count"]] or t["demux-channel-count"] .. " channels"
            end
            list[#list + 1] = { label = name or title or "Track " .. n, hint = hint, on = t.selected and (kind ~= "sub" or p["sub-visibility"] ~= false),
                act = function()
                    mp.set_property(kind == "sub" and "sid" or "aid", t.id)
                    if kind == "sub" then mp.set_property_bool("sub-visibility", true) end
                end }
        end
    end
    return list
end
local MENUS = {}
function MENUS.subtitles()
    local list = tracks("sub")
    local off = true
    for _, x in ipairs(list) do if x.on then off = false end end
    table.insert(list, 1, { label = "Off", on = off, act = function() mp.set_property("sid", "no") end })
    return { title = #list > 1 and "Subtitles" or "This film has no subtitles", items = list, wide = 290 }
end
function MENUS.audio()
    local list = tracks("audio")
    return { title = #list > 0 and "Sound" or "This film has no sound", items = list, wide = 290 }
end
function MENUS.speed()
    local list = {}
    for _, v in ipairs(SPEEDS) do
        list[#list + 1] = { label = v == 1 and "Normal" or v .. "×", on = math.abs((p.speed or 1) - v) < 0.001, act = function() mp.set_property_number("speed", v) end }
    end
    return { title = "Speed", items = list, wide = 180 }
end
function MENUS.episodes()
    local list = {}
    for i, e in ipairs(episodes) do
        list[i] = { label = e.title ~= "" and e.title or "Episode " .. e.number, lead = e.season .. "." .. string.format("%02d", e.number), on = i == here,
            hint = i ~= here and e.finished and "watched" or i ~= here and e.pos and clock(e.pos) or "", act = function() if i ~= here then open_episode(i) end end }
    end
    return { title = film.over:match("^(.-)  ·") or "Episodes", items = list, wide = 400 }
end
local ROW, ROWS = 38, 8
local function menu_move(by)
    if not menu then return end
    menu.pick = clamp((menu.pick or 0) + by, 1, #menu.items)
    menu.from = clamp(menu.from, menu.pick - ROWS + 1, menu.pick)
    draw()
end
local function menu_scroll(by)
    menu.from = clamp(menu.from + by, 1, math.max(1, #menu.items - ROWS + 1))
    menu.pick = nil
    draw()
end
local function choose(i)
    local x = menu and menu.items[i]
    if not x then return end
    close_menu()
    x.act()
end
local MENU_KEYS = { ESC = function() close_menu() end, UP = function() menu_move(-1) end, DOWN = function() menu_move(1) end,
    ENTER = function() choose(menu.pick or 0) end, KP_ENTER = function() choose(menu.pick or 0) end }
function close_menu()
    if not menu then return end
    menu = nil
    for k in pairs(MENU_KEYS) do mp.remove_key_binding("player-menu-" .. k) end
    wake()
end
local function open_menu(kind, x)
    local same = menu and menu.kind == kind
    close_menu()
    if same then return end
    menu = MENUS[kind]()
    menu.kind, menu.x, menu.from = kind, x, 1
    for i, item in ipairs(menu.items) do if item.on then menu.pick = i; menu.from = clamp(i - 3, 1, math.max(1, #menu.items - ROWS + 1)) end end
    for k, f in pairs(MENU_KEYS) do mp.add_forced_key_binding(k, "player-menu-" .. k, f, { repeatable = true }) end
    wake()
end
local function draw_menu()
    local n = math.min(#menu.items, ROWS)
    local w, h = menu.wide, 46 + n * ROW + (n > 0 and 8 or 0)
    local x2 = clamp(menu.x + w / 2, w + 24, W - 24)
    local x1, y2 = x2 - w, H - 98
    local y1 = y2 - h
    box("000000", 0.5, x1, y1 + 8, x2, y2 + 8, 18, "\\blur16")
    box(colour.text, 0.16, x1 - 1, y1 - 1, x2 + 1, y2 + 1, 19)
    box(colour.bg, 1, x1, y1, x2, y2, 18)
    area("menu", x1, y1, x2, y2)
    text(x1 + 22, y1 + 25, 4, 15, menu.title, colour.muted, 1, 500)
    for k = 1, n do
        local i = menu.from + k - 1
        local item, y = menu.items[i], y1 + 46 + (k - 1) * ROW
        local over = area("row" .. i, x1 + 8, y, x2 - 8, y + ROW - 1, function() choose(i) end)
        if over or menu.pick == i and not (hot or ""):find("^row") then box(colour.text, 0.11, x1 + 8, y, x2 - 8, y + ROW, 11) end
        local left, right = x1 + 22, x2 - 24
        if item.lead then text(left, y + ROW / 2, 4, 15, item.lead, colour.muted, 1, 500); left = left + 46 end
        if item.on then icon(right - 6, y + ROW / 2, 19, "check", colour.accent); right = right - 28
        elseif item.hint and item.hint ~= "" then
            local hint = fit(item.hint, 14, 400, w * 0.45)
            text(right, y + ROW / 2, 6, 14, hint, colour.muted)
            right = right - width(hint, 14) - 14
        end
        text(left, y + ROW / 2, 4, 17, fit(item.label, 17, item.on and 600 or 500, right - left), item.on and colour.accent or colour.text, 1, item.on and 600 or 500)
    end
    if #menu.items > ROWS then
        local track = n * ROW - 8
        local size = math.max(26, track * ROWS / #menu.items)
        local y = y1 + 50 + (track - size) * (menu.from - 1) / (#menu.items - ROWS)
        box(colour.text, 0.25, x2 - 6, y, x2 - 3, y + size, 1.5)
    end
end

-- ---- The controls ----
local M = 32                        -- margin
local function button(id, name, x, y, size, act, on, enabled)
    if enabled == false then icon(x, y, size, name, "ffffff", 0.28) return end
    local over = area(id, x - 20, y - 20, x + 20, y + 20, act)
    if over then circle("ffffff", pressed == id and 0.24 or 0.15, x, y, 20) end
    icon(x, y, size, name, on and colour.accent or "ffffff", (over or on) and 1 or 0.88)
end
local function bar_time(x) return clamp((x - M) / (W - 2 * M), 0, 1) * (p.duration or 0) end
local function set_volume(x)
    mp.set_property_bool("mute", false)
    mp.set_property_number("volume", math.floor(clamp((x - drag.x1) / (drag.x2 - drag.x1), 0, 1) * 100 + 0.5))
end
local function volume_icon()
    local v = p.volume or 100
    return (p.mute or v < 1) and "mute" or v < 34 and "low" or v < 67 and "medium" or "loud"
end

local function draw_controls()
    local y, bar = H - 44, H - 88
    local length, now = p.duration or 0, p["time-pos"] or 0
    -- Name
    if film.over ~= "" then text(M, 28, 7, 17, film.over, "ffffff", 0.78, 500) end
    text(M, film.over ~= "" and 49 or 30, 7, 27, fit(film.title, 27, 600, W - 2 * M - 60), "ffffff", 1, 600)

    -- Timeline
    if length > 0 then
        local over = area("bar", M - 8, bar - 13, W - M + 8, bar + 13) or drag == "bar"
        local t = drag == "bar" and bar_time(mouse.x) or now
        local x, r = M + (W - 2 * M) * clamp(t / length, 0, 1), over and 3.5 or 2
        box("000000", 0.5, M - 1, bar - r - 1, W - M + 1, bar + r + 1, r + 1, "\\blur2")
        box("ffffff", 0.3, M, bar - r, W - M, bar + r, r)
        for _, range in ipairs((p["demuxer-cache-state"] or {})["seekable-ranges"] or {}) do
            if range["end"] > now and range.start <= now + 1 then
                box("ffffff", 0.2, M, bar - r, M + (W - 2 * M) * clamp(range["end"] / length, 0, 1), bar + r, r)
            end
        end
        if x > M + 1 then box(colour.accent, 1, M, bar - r, math.max(x, M + 2 * r), bar + r, r) end
        for _, c in ipairs(p["chapter-list"] or {}) do
            local cx = M + (W - 2 * M) * c.time / length
            if c.time > 1 and c.time < length then box("000000", 0.65, cx - 1, bar - r, cx + 1, bar + r) end
        end
        if over then
            circle("000000", 0.35, x, bar + 1, 9, "\\blur3")
            circle("ffffff", 1, x, bar, 8)
            local hx = clamp(mouse.x, M, W - M)
            local ht = bar_time(hx)
            local label, name = clock(ht), nil
            for _, c in ipairs(p["chapter-list"] or {}) do if c.time <= ht and (c.title or "") ~= "" then name = c.title end end
            local cx = clamp(hx, M + TW / 2, W - M - TW / 2)
            local ty = bar - 24 - 28
            if place_shot(ht, cx - TW / 2, ty - 8 - TH) then
                local px, py = math.floor((cx - TW / 2) * S) / S, math.floor((ty - 8 - TH) * S) / S
                box("000000", 0.6, px, py + 6, px + TW, py + TH + 6, 10, "\\blur12")
                box("ffffff", 0.3, px - 1.5, py - 1.5, px + TW + 1.5, py + TH + 1.5, 10.5)
            else
                cx = hx
            end
            if name then label = label .. "  ·  " .. fit(name, 16, 600, 200) end
            local w = width(label, 16, 600) + 24
            cx = clamp(cx, M + w / 2, W - M - w / 2)
            box(colour.bg, 0.96, cx - w / 2, ty, cx + w / 2, ty + 28, 14)
            text(cx, ty + 14, 5, 16, label, colour.text, 1, 600)
        else
            hide_shot()
        end
    end

    -- Left
    local x = M + 23
    local over = area("play", x - 24, y - 24, x + 24, y + 24, function() mp.commandv("cycle", "pause") end)
    circle(colour.accent, 1, x, y, pressed == "play" and 22 or over and 24.5 or 23)
    icon(x, y, 28, p["eof-reached"] and "replay" or p.pause and "play" or "pause", colour.bg)
    x = x + 54
    local steps, roomy = (here ~= nil or (p["playlist-count"] or 1) > 1) and W > 640, W > 840
    if steps then button("previous", "previous", x, y, 25, function() step(-1) end, false, can_step(-1)); x = x + 44 end
    button("back", "back", x, y, 25, function() mp.commandv("seek", -JUMP, "relative+exact") end); x = x + 44
    button("forward", "forward", x, y, 25, function() mp.commandv("seek", JUMP, "relative+exact") end); x = x + 44
    if steps then button("next", "next", x, y, 25, function() step(1) end, false, can_step(1)); x = x + 44 end
    button("mute", volume_icon(), x, y, 25, function() mp.commandv("cycle", "mute") end)
    x = x + 26
    local v, vw = p.mute and 0 or clamp((p.volume or 100) / 100, 0, 1), 78
    if roomy then
    local vol = area("volume", x - 4, y - 14, x + vw + 8, y + 14) or type(drag) == "table"
    areas[#areas].x1v, areas[#areas].x2v = x, x + vw
    local r = vol and 2.5 or 1.75
    box("ffffff", 0.26, x, y - r, x + vw, y + r, r)
    if v > 0 then box("ffffff", 0.95, x, y - r, x + math.max(2 * r, vw * v), y + r, r) end
    if vol then circle("ffffff", 1, x + vw * v, y, 6) end
    x = x + vw + 24
    end
    local left = x
    if length > 0 then
        local a = clock(now, length >= 3600)
        text(x, y, 4, 18, a, "ffffff", 1, 600)
        -- Every digit has the same room, so nothing shakes while the seconds run
        text(x + width(a:gsub("%d", "0"), 18, 600) + 8, y, 4, 18, "/  " .. clock(length), "ffffff", 0.62, 400)
        left = x + width(a:gsub("%d", "0") .. "  /  " .. clock(length), 18, 600) + 8
    end

    -- Right
    x = W - M - 16
    button("full", p.fullscreen and "window" or "full", x, y, 28, function() mp.commandv("cycle", "fullscreen") end); x = x - 44
    if #episodes > 1 then local cx = x; button("episodes", "episodes", x, y, 27, function() open_menu("episodes", cx) end, menu and menu.kind == "episodes"); x = x - 44 end
    if W > 640 then
    local sx, on = x, menu and menu.kind == "speed" or math.abs((p.speed or 1) - 1) > 0.001
    if area("speed", x - 22, y - 20, x + 22, y + 20, function() open_menu("speed", sx) end) then box("ffffff", 0.15, x - 23, y - 17, x + 23, y + 17, 17) end
    text(x, y, 5, 17, (string.format("%.2f", p.speed or 1):gsub("%.?0+$", "")) .. "×", on and colour.accent or "ffffff", 0.92, 600); x = x - 46
    local ax = x
    button("audio", "audio", x, y, 24, function() open_menu("audio", ax) end, menu and menu.kind == "audio"); x = x - 44
    end
    local cx = x
    button("subtitles", "subtitles", x, y, 25, function() open_menu("subtitles", cx) end, menu and menu.kind == "subtitles"); x = x - 32
    if length > 0 and not p.pause and x - 100 > left + 16 then
        text(x, y, 6, 15, "Ends at " .. os.date("%H:%M", os.time() + math.floor((length - now) / (p.speed or 1))), "ffffff", 0.62)
    end
    if menu then draw_menu() end
end

local function up_next()            -- in the last moments of an episode
    local e = here and episodes[here + 1]
    local left = p.duration and p["time-pos"] and p.duration - p["time-pos"]
    if not e or not left or left > 45 or p.duration < 300 or p["eof-reached"] then return end
    return e
end
local function draw_next(e)
    local name = e.title ~= "" and e.title or "Episode " .. e.number
    name = fit(name, 18, 600, 260)
    local w = math.max(width(name, 18, 600), width("Next episode", 14, 500)) + 96
    local y2 = H - 32 - 78 * vis
    local x1, y1, x2 = W - M - w, y2 - 62, W - M
    local over = area("upnext", x1, y1, x2, y2, function() step(1) end)
    box("000000", 0.45, x1, y1 + 6, x2, y2 + 6, 18, "\\blur12")
    box(colour.text, over and 0.4 or 0.16, x1 - 1, y1 - 1, x2 + 1, y2 + 1, 19)
    box(colour.bg, 0.97, x1, y1, x2, y2, 18)
    circle(colour.accent, 1, x1 + 33, y1 + 31, 18)
    icon(x1 + 33, y1 + 31, 22, "next", colour.bg)
    text(x1 + 64, y1 + 21, 4, 14, "Next episode", colour.muted, 1, 500)
    text(x1 + 64, y1 + 41, 4, 18, name, colour.text, 1, 600)
end

local function ease(t) return 1 - (1 - clamp(t, 0, 1)) ^ 3 end
local function life(x, now, long)       -- fades a short-lived thing in and out
    return clamp((now - x.at) / 0.12, 0, 1) * clamp((x.at + long - now) / 0.25, 0, 1)
end
function draw()
    areas = {}
    local now = mp.get_time()
    if p["idle-active"] then
        fade = 1
        circle(colour.accent, 0.14, W / 2, H / 2 - 48, 46)
        icon(W / 2, H / 2 - 48, 46, "film", colour.accent)
        text(W / 2, H / 2 + 28, 5, 28, "Nothing playing", colour.text, 1, 600)
        text(W / 2, H / 2 + 60, 5, 17, "Drop a film here, or press Super + F", colour.muted)
        show(face)
        shade:remove(); front:remove()
        drawn[shade], drawn[front] = nil, nil
        return
    end
    fade = vis
    if vis > 0 then
        box("000000", 0.8, -200, H - 104, W + 200, H + 200, 0, "\\blur42")
        box("000000", 0.5, -200, -200, W + 200, 62, 0, "\\blur34")
    end
    show(shade)
    if vis > 0 then draw_controls() else hide_shot() end
    fade = 1
    local e = up_next()
    if e then draw_next(e) end
    show(face)

    if pulse then
        local t = (now - pulse.at) / 0.55
        if t >= 1 then pulse = nil else
            fade = (1 - t) ^ 1.3
            local k = 0.86 + 0.34 * ease(t)
            circle("000000", 0.55, W / 2, H / 2, 44 * k)
            icon(W / 2, H / 2, 50 * k, pulse.icon)
        end
    end
    if level then
        if now > level.at + 1.3 then level = nil else
            fade = life(level, now, 1.3)
            local v, x1, x2 = p.mute and 0 or (p.volume or 0), W / 2 - 122, W / 2 + 122
            box("000000", 0.4, x1, 34, x2, 74, 20, "\\blur10")
            box(colour.bg, 0.96, x1, 28, x2, 70, 21)
            icon(x1 + 25, 49, 22, volume_icon(), colour.accent)
            box(colour.text, 0.18, x1 + 48, 47, x2 - 58, 51, 2)
            if v > 0 then box(colour.accent, 1, x1 + 48, 47, x1 + 48 + math.max(4, (x2 - x1 - 106) * math.min(1, v / 100)), 51, 2) end
            text(x2 - 20, 49, 6, 16, p.mute and "Off" or math.floor(v + 0.5) .. "%", colour.text, 1, 600)
        end
    end
    if toast then
        if now > toast.at + toast.long then toast = nil else
            fade = life(toast, now, toast.long)
            local a, b = width(toast.text, 17, 600), toast.more and width(toast.more, 15) + 18 or 0
            local x, y = W / 2 - (a + b) / 2, level and 82 or 28
            box("000000", 0.4, x - 22, y + 6, x + a + b + 22, y + 46, 20, "\\blur10")
            box(colour.bg, 0.96, x - 22, y, x + a + b + 22, y + 42, 21)
            text(x, y + 21, 4, 17, toast.text, colour.text, 1, 600)
            if toast.more then text(x + a + 18, y + 21, 4, 15, toast.more, colour.muted) end
        end
    end
    fade = 1
    show(front)
end

-- ---- Showing and hiding ----
local last_move, runner = -10, nil
local function lift()               -- subtitles make room for the controls
    local want = vis > 0 and aim == 1 and 15 or 0
    if want ~= lifted then
        mp.set_property_number("sub-pos", clamp((mp.get_property_number("sub-pos") or 100) + lifted - want, 0, 150))
        lifted = want
    end
end
local function tick()
    local before = vis
    vis = aim > vis and math.min(aim, vis + 1 / 9) or math.max(aim, vis - 1 / 13)
    if vis ~= before or pulse or level or toast then draw() else runner:kill() end
    lift()
end
runner = mp.add_periodic_timer(1 / 60, tick)
runner:kill()
local function run() if not runner:is_enabled() then runner:resume() end end
local hider
local function rest()
    local busy = menu or drag or (hot and hot ~= "upnext")
    local left = last_move + HIDE_AFTER - mp.get_time()
    if busy then hider.timeout = 0.5; hider:kill(); hider:resume() return end
    if left > 0.02 then hider.timeout = left; hider:kill(); hider:resume() return end
    aim = 0
    run()
end
hider = mp.add_timeout(HIDE_AFTER, rest)
hider:kill()
function wake()
    if p["idle-active"] then draw() return end
    last_move = mp.get_time()
    if aim == 0 then read_theme() end
    aim = 1
    hider.timeout = HIDE_AFTER; hider:kill(); hider:resume()
    run()
    draw()
end
local function say(text_, more, long)
    toast = { text = text_, more = more, at = mp.get_time(), long = long or 2 }
    run()
end
mp.register_script_message("player-say", function(a, b, long) say(a, b ~= "" and b or nil, tonumber(long)) end)

-- ---- Mouse ----
local function console_open() return mp.get_property_native("user-data/mpv/console/open") == true end
mp.observe_property("mouse-pos", "native", function(_, m)
    if not m then return end
    local x, y = m.x / S, m.y / S
    if not m.hover then
        mouse.inside, hot = false, nil
        if not menu and not drag then last_move = -10; rest() end
        return
    end
    if mouse.inside and math.abs(x - mouse.x) < 0.5 and math.abs(y - mouse.y) < 0.5 then return end
    mouse.x, mouse.y, mouse.inside = x, y, true
    if console_open() then return end
    local a = at(x, y)
    hot = a and a.id
    if type(drag) == "table" then set_volume(x) end
    wake()
    a = at(x, y)                    -- the controls may only just have appeared under it
    if hot ~= (a and a.id) then hot = a and a.id; draw() end
end)
local waiting, double
mp.add_forced_key_binding("MBTN_LEFT", "player-click", function(e)
    if e.event == "down" or e.event == "press" then
        double = false
        local a = at(mouse.x, mouse.y)
        pressed = a and a.id
        if menu and not (pressed or ""):find("^row") and pressed ~= "menu" and pressed ~= menu.kind then close_menu(); pressed = "menu" return end
        if pressed == "bar" then drag = "bar" end
        if pressed == "volume" then drag = { x1 = a.x1v, x2 = a.x2v }; set_volume(mouse.x) end
        if pressed then wake() end
    end
    if e.event == "up" or e.event == "press" then
        local a, was = at(mouse.x, mouse.y), pressed
        if drag == "bar" then mp.commandv("seek", bar_time(mouse.x), "absolute+keyframes") end
        if drag then p["time-pos"] = drag == "bar" and bar_time(mouse.x) or p["time-pos"]; drag, pressed = nil, nil; wake() return end
        pressed = nil
        if was then
            if a and a.id == was and a.act then a.act() end
            wake()
        elseif not double and not p["idle-active"] then     -- on the picture: pause, unless it becomes a double click
            if waiting then waiting:kill() end
            waiting = mp.add_timeout(0.24, function() waiting = nil; mp.commandv("cycle", "pause") end)
        end
    end
end, { complex = true })
mp.add_forced_key_binding("MBTN_LEFT_DBL", "player-double", function()
    if at(mouse.x, mouse.y) or menu then return end
    double = true
    if waiting then waiting:kill(); waiting = nil end
    mp.commandv("cycle", "fullscreen")
end)

-- ---- Keys ----
local function louder(by)
    return function()
        if menu then menu_scroll(by > 0 and -1 or 1) return end
        if by > 0 then mp.set_property_bool("mute", false) end
        mp.set_property_number("volume", clamp((p.volume or 100) + by, 0, math.max(100, p.volume or 0)))
        level = { at = level and mp.get_time() - 0.12 or mp.get_time() }
        run()
    end
end
local function key(k, name, f) mp.add_key_binding(k, name, f, { repeatable = true }) end
for i, k in ipairs({ "0", "*", "KP_MULTIPLY", "VOLUME_UP" }) do key(k, "player-louder" .. i, louder(5)) end
for i, k in ipairs({ "9", "/", "KP_DIVIDE", "VOLUME_DOWN" }) do key(k, "player-quieter" .. i, louder(-5)) end
key("WHEEL_UP", "player-wheel-up", louder(2))
key("WHEEL_DOWN", "player-wheel-down", louder(-2))
for i, k in ipairs({ "m", "MUTE" }) do
    mp.add_key_binding(k, "player-mute" .. i, function() mp.commandv("cycle", "mute"); level = { at = mp.get_time() }; run() end)
end
mp.add_key_binding(">", "player-next", function() step(1) end)
mp.add_key_binding("<", "player-previous", function() step(-1) end)

-- ---- Following mpv ----
for name, kind in pairs({ ["time-pos"] = "number", duration = "number", pause = "bool", mute = "bool", volume = "number", speed = "number", fullscreen = "bool",
    ["eof-reached"] = "bool", ["playlist-count"] = "number", ["playlist-pos"] = "number", ["chapter-list"] = "native", ["idle-active"] = "bool",
    ["sub-visibility"] = "bool", ["demuxer-cache-state"] = "native", ["video-out-params"] = "native" }) do
    mp.observe_property(name, kind, function(_, v)
        local old = p[name]
        if name == "time-pos" and (drag == "bar" or v and old and math.floor(v * 4) == math.floor(old * 4)) then return end
        p[name] = v
        if name == "pause" and old ~= nil and old ~= v and film.loaded then
            pulse = { icon = v and "pause" or "play", at = mp.get_time() }
            run()
        end
        if vis > 0 or name == "idle-active" or up_next() or #(face.data or "") > 0 then draw() end
    end)
end
mp.observe_property("osd-dimensions", "native", function(_, d)
    if not d or (d.w or 0) < 1 or d.h < 1 then return end
    S = clamp(math.min(d.h / 720, d.w / 900), 0.6, 4)
    W, H = d.w / S, d.h / S
    hide_shot()
    draw()
end)
mp.register_event("start-file", function() film.loaded = false; close_menu(); find_film(); hide_shot() end)
mp.register_event("file-loaded", function() find_film(); film.loaded = true; read_theme(); draw() end)
mp.register_event("seek", function()
    if film.loaded and (p["time-pos"] or 0) > 0 and not p["idle-active"] and mp.get_time() - (film.since or 0) > 1 then wake() end
end)
mp.register_event("playback-restart", function() film.since = film.since or mp.get_time() end)
mp.add_periodic_timer(3, function() if (vis > 0 or p["idle-active"]) and read_theme() then draw() end end)
mp.register_event("shutdown", function()
    if lifted > 0 then mp.set_property_number("sub-pos", (mp.get_property_number("sub-pos") or 100) + lifted) end
    if shot_dir then os.execute("rm -rf '" .. shot_dir .. "'") end
end)
mp.set_property_native("user-data/player-ui", true)
read_theme()
